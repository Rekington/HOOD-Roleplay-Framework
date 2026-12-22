extends Node
## Tester checks for the city's own date (feature `city_date`; server modules/city_date.gd, this client's parts/city_date.gd and
## ../city_date.gd), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. Nothing is stored.
##
## Checks:
##   citydate_engine   city_date_selftest: the server's rules all pass on made-up settings (words, the 1989 calendar,
##                     speed, marks for old game days, the start, off).
##   citydate_shared   the shared value `city_date` is on exactly when the switch is, the client's helper holds it, and the
##                     game's two lines find it in Engine meta.
##   citydate_words    this client's copy of city_date.gd says the same as the server's on the same made-up settings, and a
##                     label with today's date has a size and fits on the screen.

const CHECKS := ["citydate_engine", "citydate_shared", "citydate_words"]
const ENGINE_CHECKS := ["citydate_words", "citydate_calendar", "citydate_speed", "citydate_speed_set", "citydate_marks",
	"citydate_next_mark", "citydate_start", "citydate_off", "citydate_live"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "city_date"
const META := &"hood_rp_city_date"
const WAIT := 8.0

var net: Node
var _on := false
var _engine: Array = []


func setup(_hood, net_in: Node) -> void:
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("city_date_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return {"status": "skip", "data": {}, "detail": "not a selftest run"}
	match check:
		"citydate_engine":
			return await _check_engine()
		"citydate_shared":
			return _check_shared()
		"citydate_words":
			return await _check_words()
	return _done(["no such check"], "")


## ../city_date.gd
func _cd() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))


func _wait(list: Array, since: int) -> bool:
	var waited := 0.0
	while list.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	return list.size() > since


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("city_date_selftest", {}):
		return _done(["could not ask (RP not active)"], "")
	if not await _wait(_engine, since):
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
	return _done(bad, "%d checks" % seen.size())


func _check_shared() -> Dictionary:
	var bad: Array = []
	var shared: Variant = net.shared("city_date", {})
	var want: bool = net.feature_on(FEATURE)
	var said: bool = shared is Dictionary and (shared as Dictionary).get("on", false) is bool and bool((shared as Dictionary)["on"])
	if said != want:
		bad.append("shared on is %s, the switch %s" % [said, want])
	if bool(_cd().on()) != said:
		bad.append("the helper is %s, the shared value %s" % [_cd().on(), said])
	if not Engine.has_meta(META) or Engine.get_meta(META) != _cd():
		bad.append("the game's lines can't find the helper in Engine meta")
	if said and ((shared as Dictionary).get("marks", []) as Array).is_empty():
		bad.append("on, but no mark yet")
	return _done(bad, ("on: today is %s" % _cd().today("")) if said else "the switch is off")


func _check_words() -> Dictionary:
	var bad: Array = []
	var cd := _cd()
	var held: Dictionary = cd.settings()
	cd.use({"on": true, "start": 1766275200, "year": 1989, "month": 12, "day": 4, "speed": 1.0, "marks": [[100, 0], [220, 1], [300, 5]]})
	if cd.day(220, "x") != "5 Dec 89" or cd.stamp(100, "14:05", "x") != "4 Dec 89, 14:05" or cd.store_stamp("DAY 300 09:30") != "9 Dec 89, 09:30":
		bad.append("this copy reads the marks differently from the server's")
	if cd.long_words(cd.dict_of(0)) != "Monday 4 December 1989" or cd.unix_day(1766275200 + 86400 * 28, "x") != "1 Jan 1990":
		bad.append("this copy's calendar is off: %s" % cd.long_words(cd.dict_of(0)))
	cd.use({"on": false})
	if cd.day(5, "Day 5") != "Day 5" or cd.now("x") != "x":
		bad.append("off, a screen does not read as before")
	cd.use({"on": true, "start": 1766275200, "year": 1989, "month": 12, "day": 4, "speed": 1.0, "marks": []})
	var layer := CanvasLayer.new()
	var label := Label.new()
	label.text = cd.now("")
	layer.add_child(label)
	get_tree().root.add_child(layer)
	cd.use(held)
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := label.get_viewport_rect()
	if not label.is_visible_in_tree():
		bad.append("the date's label is not visible")
	elif label.size.x < 40.0 or label.size.y < 8.0:
		bad.append("the date's label has the size %s" % label.size)
	elif not screen.encloses(label.get_global_rect()):
		bad.append("the date's label is off the screen: %s" % label.get_global_rect())
	var shown := label.text
	layer.queue_free()
	return _done(bad, shown)


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
