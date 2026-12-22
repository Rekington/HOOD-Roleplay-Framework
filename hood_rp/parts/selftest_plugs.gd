extends Node
## Tester checks for the gang plugs and the biggest gang (J35, J30: server modules/gang_plugs.gd, views/territory.gd), run
## by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/gang_plugs.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The switch is off by default: the screens are drawn with `territory` switched on in this client only, from the made-up
## answers of parts/selftest_territory.gd, and put back after. Nothing is ordered.
##
## Checks (normal mode, in game with RP on):
##   plug_engine    plug_selftest: the server's checks on scratch gangs (SERVER_CHECKS), also with the switch off.
##                  plug_prices: no lot earns when it is sold on to anybody in the city. plug_secret: reads every message.
##   plug_screens   the Supply screen and the biggest gang's row: whole, on the screen, the right words, gone with no data.
##   plug_refused   the real server tells the tester, who is in no gang, nothing about either, and shares nothing;
##                  nor does the Lucky 14 cashier.

const CHECKS := ["plug_engine", "plug_screens", "plug_refused"]
const SERVER_CHECKS := ["plug_contact", "plug_order", "plug_lost", "plug_lines", "plug_prices", "plug_biggest", "plug_secret"]
const SELFTEST_ARG := "--hood-rp-selftest="
const CONTACTS := "hood_rp_contacts"
const ANSWER_WAIT := 8.0

var hood
var net: Node
var _on := false
var _answers := {"territory": [], "plug_selftest_result": [], "banker_lines_state": []}


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	for channel: String in _answers:
		net.on(channel, func(d: Variant) -> void:
			if d is Dictionary:
				(_answers[channel] as Array).append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	match check:
		"plug_engine":
			return await _check_engine()
		"plug_refused":
			return await _check_refused()
		"plug_screens":
			return await _check_screens()
	return _fail("no plug check named " + check)


func _check_engine() -> Dictionary:
	var got := await _ask("plug_selftest", {}, "plug_selftest_result")
	if got.is_empty():
		return _fail("no plug_selftest_result (old server?)")
	var names: Array = []
	var bad: Array[String] = []
	for row: Variant in got.get("results", []):
		if row is Dictionary:
			names.append(String((row as Dictionary).get("name", "")))
			if not bool((row as Dictionary).get("ok", false)):
				bad.append("%s: %s" % [(row as Dictionary).get("name"), (row as Dictionary).get("detail")])
	for want: String in SERVER_CHECKS:
		if not names.has(want):
			bad.append("the server did not run %s" % want)
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)), got)
	return _pass("all %d pass" % names.size(), got)


func _check_refused() -> Dictionary:
	var contacts := _meta(&"hood_rp_contacts")
	var gang: Variant = contacts.get(&"_gang") if contacts != null else {}
	if gang is Dictionary and not ((gang as Dictionary).get("gang", {}) as Dictionary).is_empty():
		return _skip("the tester is in a gang")
	var bad: Array[String] = []
	await _wait(0.5)
	var got := await _ask("territory", {"op": "state"}, "territory")
	if got.is_empty() or bool(got.get("ok", true)) or got.has("biggest") or got.has("plugs") or got.has("lines"):
		bad.append("the server answers %s" % str(got).left(200))
	var shared: Variant = net.get(&"_shared")
	if shared is Dictionary:
		for key: Variant in shared as Dictionary:
			if String(key).contains("plug") or String(key).contains("biggest"):
				bad.append("the server shares %s with everybody" % key)
	# the Lucky 14 cashier: no word of it for somebody in no gang
	var tree := await _ask("banker_lines", {"kind": "lucky14"}, "banker_lines_state")
	if not bool(tree.get("ok", false)):
		bad.append("no banker_lines_state for the Lucky 14")
	elif JSON.stringify(tree).to_lower().contains("biggest"):
		bad.append("the cashier offers the biggest gang to somebody in no gang")
	return _fail("; ".join(PackedStringArray(bad))) if not bad.is_empty() else _pass("told nothing but why")


func _check_screens() -> Dictionary:
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	var view := _meta(&"hood_rp_contacts")
	var turf := _meta(&"hood_rp_territory")
	var layout := _meta(&"hood_rp_phone")
	if phone == null or view == null or turf == null or layout == null:
		return _fail("no phone window, or views/phone_layout.gd, contacts.gd or territory.gd is not running")
	var shared: Variant = net.get(&"_shared")
	if not shared is Dictionary or not (shared as Dictionary).get("features") is Dictionary:
		return _skip("the switch can't be set in this client")
	var was_open := bool(phone.get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(phone.get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	# the made-up answers and the look at a screen: copies of the other pieces, never set up
	var folder: String = (get_script() as Script).resource_path.get_base_dir()
	var made: Node = (load(folder.path_join("selftest_territory.gd")) as GDScript).new()
	var kit: Node = (load(folder.path_join("selftest_contactsapp.gd")) as GDScript).new()
	made.set(&"net", net)
	var keys: Dictionary = (made.get_script() as Script).get_script_constant_map()
	var held_view: Dictionary = made.call(&"_hold", view, keys["CONTACTS_STATE"])
	var held_turf: Dictionary = made.call(&"_hold", turf, keys["TURF_STATE"])
	var features: Dictionary = (shared as Dictionary)["features"]
	made.call(&"_switch", true)
	layout.call(&"clear_came_from")
	layout.call(&"open_app", phone, CONTACTS)
	await _wait(1.5)   # opening the app asks the real server: its answers first, then ours
	var bad: Array[String] = []
	await _walk(made, kit, view, turf, phone, bad)
	(net.get(&"_shared") as Dictionary)["features"] = features
	made.call(&"_give_back", view, held_view)
	made.call(&"_give_back", turf, held_turf)
	made.free()
	kit.free()
	view.set(&"_mode", "home")
	view.call(&"_refresh")
	layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return _fail("; ".join(PackedStringArray(bad.slice(0, 12)))) if not bad.is_empty() \
		else _pass("the Supply screen and the biggest gang are whole")


func _walk(made: Node, kit: Node, view: Object, turf: Object, phone: Object, bad: Array[String]) -> void:
	var walked: Array = []
	var many: Dictionary = made.call(&"_made_up", 12)
	made.call(&"_set_up", view, turf, kit, many)
	view.call(&"_go", "gang")
	await _frames(4)
	kit.call(&"_look", view, "gang", bad, walked)
	var words: Array = made.call(&"_words", kit, view)
	if not words.has("The biggest gang") or not words.has("2 districts"):
		bad.append("the gang screen has no biggest gang")
	view.call(&"_go", "turf")
	await _frames(4)
	if not (made.call(&"_titles", kit, view) as Array).has("Supply"):
		bad.append("the Territory screen has no Supply button")
	view.call(&"_go", "turf_supply")
	await _frames(4)
	kit.call(&"_look", view, "turf_supply", bad, walked)
	words = made.call(&"_words", kit, view)
	for want: String in ["Ready to order", "Pick up", "Again in 24 h", "40 min", "Yours", "Taken"]:
		if not words.has(want):
			bad.append("the Supply screen doesn't say '%s'" % want)
	phone.call(&"_back_step")
	await _frames(4)
	kit.call(&"_look", view, "turf", bad, walked)
	# too few districts: both lines stand there, and what it takes
	var few: Dictionary = made.call(&"_made_up", 3)
	made.call(&"_set_up", view, turf, kit, few)
	view.call(&"_go", "turf_supply")
	await _frames(4)
	kit.call(&"_look", view, "turf_supply", bad, walked)
	words = made.call(&"_words", kit, view)
	if not words.has("Free") or not words.has("Hold 3 districts to bring goods in."):
		bad.append("the Supply screen doesn't say what a line takes")
	# big enough, no line yet: the contacts stand there without an order
	few["lines"] = {"need": 3, "have": 3, "guns": "free", "drugs": "taken"}
	few["plugs"] = [{"area": "market_street", "site": "c0", "name": "Pizza Row Pizzeria", "state": "none", "item": "", "count": 0, "left": 0}]
	made.call(&"_set_up", view, turf, kit, few)
	view.call(&"_go", "turf_supply")
	await _frames(4)
	kit.call(&"_look", view, "turf_supply", bad, walked)
	if not (made.call(&"_words", kit, view) as Array).has("Your boss asks one of these for a free line."):
		bad.append("the Supply screen doesn't say how to take a line")
	# plugs switched off on the server, and nobody holds anything
	var none: Dictionary = made.call(&"_made_up", 0)
	none["lines"] = {}
	made.call(&"_set_up", view, turf, kit, none)
	view.call(&"_go", "turf_supply")
	await _frames(4)
	if String(view.get(&"_mode")) != "turf" or (made.call(&"_titles", kit, view) as Array).has("Supply"):
		bad.append("Supply shows while plugs are switched off")
	view.call(&"_go", "gang")
	await _frames(4)
	if not (made.call(&"_words", kit, view) as Array).has("Nobody yet"):
		bad.append("the biggest gang doesn't say 'Nobody yet'")


# ------------------------------------------------------------------ helpers

func _ask(channel: String, data: Dictionary, answer_on: String) -> Dictionary:
	var got: Array = _answers[answer_on]
	var n := got.size()
	net.request(channel, data)
	var left := ANSWER_WAIT
	while got.size() <= n and left > 0.0:
		await _wait(0.1)
		left -= 0.1
	return got[-1] if got.size() > n else {}


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
