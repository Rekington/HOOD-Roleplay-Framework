extends Node
## Tester checks for the first hours (F12.3; server modules/first_hours.gd, data/first_hours_steps.gd, modules/questlines.gd;
## client parts/first_hours.gd, patches/first_hours_rows.gd, the service record in views/police.gd), run by parts/selftest.gd.
## MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. Nothing is paid, nobody is promoted.
##
## Checks:
##   firsthours_engine  first_hours_selftest: the server's own checks all pass (the stages' pay and words, the service record,
##                      the promotion rules, the Kastel's pictures and the training's order).
##   firsthours_rows    a made up state puts its rows in QuestLog.tracker_quests (the patch is live) in the game's shape; the
##                      real state comes back after.
##   firsthours_pins    a made up pin is in QuestLog.capture_pins, yellow, at its place, and gone again after; pins of others stay.
##   firsthours_record  the Police app has the Service record section, public, and asks the server for it.

const CHECKS := ["firsthours_engine", "firsthours_rows", "firsthours_pins", "firsthours_record"]
const ENGINE_CHECKS := ["first_hours_steps", "first_hours_record", "first_hours_promotions", "first_hours_exposure"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0
const FAKE := {"on": true, "quests": [{"id": "rp_first_test", "title": "Test: a step  1/2", "description": "Words.",
	"objectives": [{"id": "a", "text": "Do a thing", "done": false}, {"id": "b", "text": "Done thing", "done": true}]}],
	"pins": [{"id": "rp_first_test_pin", "label": "Here", "at": [1.0, 2.0, 3.0]}], "drill": {}}

var net: Node
var _on := false
var _engine: Array = []
var _records: Array = []


func setup(_hood, net_in: Node) -> void:
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("first_hours_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))
		net.on("service_record_state", func(d: Variant) -> void:
			if d is Dictionary:
				_records.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"firsthours_engine":
			return await _check_engine()
		"firsthours_rows":
			return _check_rows()
		"firsthours_pins":
			return _check_pins()
		"firsthours_record":
			return await _check_record()
	return _done(["no such check"], "")


func _part() -> Object:
	return Engine.get_meta(&"hood_rp_first_hours") if Engine.has_meta(&"hood_rp_first_hours") else null


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("first_hours_selftest", {}):
		return _done(["could not ask (RP not active)"], "")
	var waited := 0.0
	while _engine.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.size() <= since:
		return _done(["no answer within %.0f s" % WAIT], "")
	var bad: Array = []
	var seen: Array = []
	for r: Dictionary in _engine[since].get("results", []):
		seen.append(String(r["name"]))
		if not bool(r["ok"]):
			bad.append("%s: %s" % [r["name"], r["detail"]])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d server checks" % seen.size())


func _check_rows() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/first_hours.gd is not loaded"], "")
	var was: Dictionary = part.get(&"_state")
	part.call(&"_on_state", FAKE.duplicate(true))
	var bad: Array = []
	var found := {}
	for entry: Dictionary in QuestLog.tracker_quests():
		if String(entry.get("id", "")) == "rp_first_test":
			found = entry
	if found.is_empty():
		bad.append("the quest list has no row of ours (patches/first_hours_rows.gd not live?)")
	else:
		var rows: Array = found.get("objectives", [])
		if String(found.get("title", "")) != "Test: a step  1/2" or rows.size() != 2:
			bad.append("title or rows wrong: %s" % str(found))
		elif bool((rows[0] as Dictionary).get("done", true)) or not bool((rows[1] as Dictionary).get("done", false)):
			bad.append("done flags wrong")
		elif not (found.get("id") is StringName):
			bad.append("the id is not a StringName as the game's are")
	part.call(&"_on_state", was)
	for entry: Dictionary in QuestLog.tracker_quests():
		if String(entry.get("id", "")) == "rp_first_test":
			bad.append("the made up row stayed")
	return _done(bad, "the row shows and goes")


func _check_pins() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/first_hours.gd is not loaded"], "")
	var was: Dictionary = part.get(&"_state")
	var other := {"id": &"selftest_other_pin", "label": "x", "world": Vector3(9, 9, 9), "color": Color.WHITE}
	var before: Array[Dictionary] = []
	before.assign(QuestLog.capture_pins)
	var with_other: Array[Dictionary] = []
	with_other.assign(before)
	with_other.append(other)
	QuestLog.capture_pins = with_other
	part.call(&"_on_state", FAKE.duplicate(true))
	var bad: Array = []
	var mine := {}
	var kept := false
	for pin: Dictionary in QuestLog.capture_pins:
		if String(pin.get("id", "")) == "rp_first_test_pin":
			mine = pin
		kept = kept or String(pin.get("id", "")) == "selftest_other_pin"
	if mine.is_empty():
		bad.append("no pin of ours")
	elif mine.get("world") != Vector3(1, 2, 3) or mine.get("color") != QuestLog.WAYPOINT_YELLOW:
		bad.append("pin wrong: %s" % str(mine))
	if not kept:
		bad.append("another pin was taken away")
	part.call(&"_on_state", was)
	for pin: Dictionary in QuestLog.capture_pins:
		if String(pin.get("id", "")) == "rp_first_test_pin":
			bad.append("the made up pin stayed")
	QuestLog.capture_pins = before
	part.call(&"_apply")
	return _done(bad, "the pin shows and goes")


func _check_record() -> Dictionary:
	var police: Variant = Engine.get_meta(&"hood_rp_police_view") if Engine.has_meta(&"hood_rp_police_view") else null
	if not police is Object:
		return _done(["the Police app is not loaded"], "")
	var hooks: Variant = (police as Object).get(&"_hooks")
	var hook := {}
	var list: Array = hooks if hooks is Array else []
	for h: Variant in list:
		if h is Dictionary and String((h as Dictionary).get("id", "")) == "service_record":
			hook = h
	var bad: Array = []
	if hook.is_empty():
		bad.append("no Service record section")
	elif not bool(hook.get("public", false)):
		bad.append("the section is not public")
	var since := _records.size()
	if not net.request("service_record", {}):
		return _done(["could not ask (RP not active)"], "")
	var waited := 0.0
	while _records.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _records.size() <= since:
		bad.append("no service_record_state within %.0f s" % WAIT)
	elif bool((_records[since] as Dictionary).get("on", false)) and not (_records[since] as Dictionary).get("force") is Array:
		bad.append("no force list")
	return _done(bad, "the section is there and the server answers")


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
