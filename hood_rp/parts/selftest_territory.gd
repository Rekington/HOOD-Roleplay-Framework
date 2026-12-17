extends Node
## Tester checks for gang territory (J30 to J32: server modules/territory.gd, views/territory.gd), run by
## parts/selftest.gd. Copyright (c) 2026 Rekington. Docs: docs/territory.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The switch is off by default, so the screens are drawn with it switched on in this client only, from made-up answers,
## and put back after. Nothing that does something is tapped.
##
## Checks (CHECKS, normal mode, in game with RP on):
##   turf_server    territory_selftest: the server's checks on scratch gangs (SERVER_CHECKS), also with the switch off. One
##                  of them, turf_secret, reads every message of the others: only gang members are told about turf.
##   turf_screens   every Territory screen with the longest names: header, rows, buttons, no cut text, Back one at a time.
##   turf_hidden    switch off: Territory waits as Coming soon and no screen opens; a police phone and somebody else's
##                  phone show none of it.
##   turf_bar       the line and bar of a timed step: on screen, with a size, gone after.
##   turf_refused   the real server tells the tester, who is in no gang, nothing: no territory, no claim; and nothing the
##                  server shares with everybody is about turf.

const CHECKS := ["turf_server", "turf_screens", "turf_hidden", "turf_bar", "turf_refused"]
const SERVER_CHECKS := ["turf_borders", "turf_rules", "turf_money", "turf_homes", "turf_takeover", "turf_harbour", "turf_sleep",
	"turf_secret"]
const SELFTEST_ARG := "--hood-rp-selftest="
const CONTACTS := "hood_rp_contacts"
const ANSWER_WAIT := 8.0
const NAME24 := "WWWWWWWWWWWWWWWWWWWWWWWW"
const CONTACTS_STATE := [&"_gang", &"_people", &"_recent", &"_recent_asked", &"_recent_reason", &"_friends", &"_kastel",
	&"_firmware", &"_directory", &"_file", &"_file_from", &"_confirm", &"_status"]
const TURF_STATE := [&"_state", &"_gang_id", &"_area", &"_area_from", &"_group", &"_site", &"_site_from"]
## [id, name, who, held, open]: the longest names the city has, one of every group.
const AREAS := [["market_street", "Market Street", "mine", true, true], ["industrial_park", "Industrial Park", "gang", true, true],
	["the_tenements", "The Tenements", "free", false, true], ["scrap_hill", "Scrap Hill", "harbour", false, true],
	["kastel_row", "Kastel Row", "gang", false, false], ["deck_street", "Deck Street", "harbour", false, false],
	["rust_lane", "Rust Lane", "free", false, false], ["pier_street", "Pier Street", "neutral", false, false]]

var hood
var net: Node
var _on := false
var _answers := {}   # channel -> every answer on it


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	for channel: String in ["territory", "territory_selftest_result"]:
		_answers[channel] = []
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
		"turf_server":
			return await _check_server()
		"turf_refused":
			return await _check_refused()
		"turf_bar":
			return await _check_bar()
	var phone := _phone()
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
	var held := [_hold(view, CONTACTS_STATE), _hold(turf, TURF_STATE)]
	var features: Dictionary = (shared as Dictionary)["features"]
	_switch(true)
	# parts/selftest_contactsapp.gd has the made-up Contacts data and the look at a screen; its own copy, never set up
	var kit: Node = (load((get_script() as Script).resource_path.get_base_dir().path_join("selftest_contactsapp.gd")) as GDScript).new()
	layout.call(&"clear_came_from")
	layout.call(&"open_app", phone, CONTACTS)
	await _wait(1.5)   # opening the app asks the real server: its answers first, then ours
	var bad: Array[String] = []
	var detail := ""
	if check == "turf_screens":
		detail = await _walk_screens(view, turf, phone, kit, bad)
	else:
		detail = await _walk_hidden(view, turf, layout, kit, bad)
	kit.free()
	(net.get(&"_shared") as Dictionary)["features"] = features
	_give_back(view, held[0])
	_give_back(turf, held[1])
	view.set(&"_mode", "home")
	view.call(&"_refresh")
	layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return _fail("; ".join(PackedStringArray(bad.slice(0, 12)))) if not bad.is_empty() else _pass(detail)


# ------------------------------------------------------------------ checks

func _check_server() -> Dictionary:
	var got := await _ask("territory_selftest", {}, "territory_selftest_result")
	if got.is_empty():
		return _fail("no territory_selftest_result (old server?)")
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
		return _fail("; ".join(PackedStringArray(bad.slice(0, 12))), got)
	return _pass("all %d pass" % names.size(), got)


func _check_refused() -> Dictionary:
	var contacts := _meta(&"hood_rp_contacts")
	var gang: Variant = contacts.get(&"_gang") if contacts != null else {}
	if gang is Dictionary and not ((gang as Dictionary).get("gang", {}) as Dictionary).is_empty():
		return _skip("the tester is in a gang")
	var bad: Array[String] = []
	await _wait(0.5)
	for data: Dictionary in [{"op": "state"}, {"op": "act", "act": "knock"}]:
		var got := await _ask("territory", data, "territory")
		if got.is_empty() or bool(got.get("ok", true)) or got.size() != 2:
			bad.append("%s answers %s" % [data["op"], str(got).left(200)])
		await _wait(0.6)
	var shared: Variant = net.get(&"_shared")
	if shared is Dictionary:
		for key: Variant in shared as Dictionary:
			if String(key).contains("turf") or String(key).contains("territor"):
				bad.append("the server shares %s with everybody" % key)
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)))
	return _pass("told nothing but why")


func _check_bar() -> Dictionary:
	var turf := _meta(&"hood_rp_territory")
	if turf == null:
		return _fail("views/territory.gd is not running")
	var bad: Array[String] = []
	for gun: bool in [false, true]:
		turf.call(&"_on_step", {"on": true, "seconds": 2, "label": "Keep the gun on them", "gun": gun})
		await _wait(0.6)
		var hud := turf.get(&"_hud") as Control
		if hud == null or not hud.is_inside_tree():
			return _skip("the HUD is not built")
		var line := turf.get(&"_hud_label") as Label
		var back := turf.get(&"_hud_back") as Control
		var screen := hud.get_viewport_rect()
		for part: Control in [line, back]:
			var rect := part.get_global_rect()
			if not part.visible or rect.size.x < 40.0 or rect.size.y < 6.0 or not screen.encloses(rect):
				bad.append("%s is at %s on %s" % [part.get_class(), rect, screen])
		if (turf.get(&"_hud_fill") as Control).size.x <= 0.0:
			bad.append("the bar does not fill")
		if not line.text.contains("gun to stop" if gun else "walk off"):
			bad.append("the line says '%s'" % line.text)
		turf.call(&"_on_step", {"on": false})
		await _frames(2)
		if hud.visible:
			bad.append("the bar stays")
	return _fail("; ".join(PackedStringArray(bad))) if not bad.is_empty() else _pass("shown, fills, gone after")


func _walk_screens(view: Object, turf: Object, phone: Object, kit: Node, bad: Array[String]) -> String:
	var walked: Array = []
	var few := _made_up(3)
	var many := _made_up(12)
	var none := _made_up(0)
	# [mode, the state, what to set on the view before it, the modes Back goes through]
	var walks := [["gang", many, {}, ["home"]], ["turf", none, {}, ["gang"]], ["turf", many, {}, ["gang"]],
		["turf_mine", few, {}, ["turf", "gang"]], ["turf_mine", many, {}, ["turf"]], ["turf_mine", none, {}, ["turf"]],
		["turf_city", many, {}, ["turf"]], ["turf_supply", many, {}, ["turf", "gang"]]]
	for i in 3:
		walks.append(["turf_claim", few, {&"_site": "c%d" % i, &"_site_from": "turf_mine"}, ["turf_mine", "turf"]])
	for group: String in ["held", "open", "gang", "harbour", "free", "neutral"]:
		walks.append(["turf_group", many, {&"_group": group}, ["turf_city"]])
	for area: Array in AREAS:
		walks.append(["turf_area", many, {&"_area": area[0], &"_area_from": "turf_group", &"_group": "held"}, ["turf_group", "turf_city"]])
	for walk: Array in walks:
		_set_up(view, turf, kit, walk[1])
		for key: StringName in walk[2]:
			turf.set(key, (walk[2] as Dictionary)[key])
		view.call(&"_go", walk[0])
		await _frames(4)
		kit.call(&"_look", view, walk[0], bad, walked)
		for want: String in walk[3]:
			phone.call(&"_back_step")
			await _frames(4)
			kit.call(&"_look", view, want, bad, walked)
	_set_up(view, turf, kit, many)
	view.call(&"_go", "turf")
	await _frames(4)
	for want: String in ["Knock and offer protection", "What pays you", "The city"]:
		if not _titles(kit, view).has(want):
			bad.append("the first screen has no '%s'" % want)
	return "%d screens whole, Back goes one at a time" % walked.size()


func _walk_hidden(view: Object, turf: Object, layout: Object, kit: Node, bad: Array[String]) -> String:
	var few := _made_up(3)
	_set_up(view, turf, kit, few)
	view.call(&"_go", "gang")
	await _frames(3)
	if not _titles(kit, view).has("Territory"):
		bad.append("switched on, the gang screen has no Territory button")
	for word: String in _words(kit, view):
		if word.to_lower() == "coming soon":
			bad.append("switched on, something still waits under Coming soon")
	# switched off: one plain Coming soon line, no button
	_switch(false)
	view.call(&"_go", "gang")
	await _frames(3)
	if _titles(kit, view).has("Territory"):
		bad.append("switched off, Territory is a button")
	if not _words(kit, view).has("Territory"):
		bad.append("switched off, Territory is not under Coming soon")
	for hidden: String in ["2 districts", "%s, %s" % [NAME24, NAME24]]:
		if _words(kit, view).has(hidden):
			bad.append("switched off, the gang screen says who is the biggest")
	view.call(&"_go", "turf")
	await _frames(3)
	if String(view.get(&"_mode")) != "gang":
		bad.append("switched off, the Territory screen opens")
	_switch(true)
	# somebody else's phone
	_set_up(view, turf, kit, few)
	(view.get(&"_gang") as Dictionary)["seized"] = true
	for mode: String in ["turf", "turf_mine", "turf_city"]:
		view.call(&"_go", mode)
		await _frames(3)
		if String(view.get(&"_mode")) != "gang" or _titles(kit, view).has("Territory"):
			bad.append("somebody else's phone shows %s" % mode)
	# a police phone
	var was := bool(layout.get(&"_police_phone"))
	layout.call(&"set_police_phone", true)
	await _frames(3)
	for mode: String in (turf.get_script() as Script).get_script_constant_map()["MODES"]:
		_set_up(view, turf, kit, few)
		view.call(&"_go", mode)
		await _frames(2)
		if String(view.get(&"_mode")) != "home":
			bad.append("a police phone opens %s" % mode)
	layout.call(&"set_police_phone", was)
	await _frames(3)
	return "Coming soon with the switch off; nothing on a police phone or on somebody else's"


# ------------------------------------------------------------------ made-up data

## `count` claims in the two territories that pay us: collected, short of money and asleep, over and over.
func _made_up(count: int) -> Dictionary:
	var areas: Array = []
	for row: Array in AREAS:
		areas.append({"id": row[0], "name": row[1], "who": row[2], "held": row[3], "open": row[4],
			"owner": NAME24 if row[2] == "gang" else ("the Harbour Boys" if row[2] == "harbour" else "")})
	var mine: Array = []
	var places: Array = []
	for i in count:
		mine.append({"id": "c%d" % i, "name": ["Nova Gas & Go", "Tenements walk-up", "Pizza Row Pizzeria"][i % 3],
			"area": AREAS[i % 2][0], "kind": "home" if i % 3 == 1 else "shop", "pot": 4800, "cut": 100, "asleep": i % 3 == 2,
			"short": i % 3 == 0, "sleep_left": 1209599, "quiet_left": 259199 if i % 2 == 0 else 0, "wait_left": 3599 if i % 3 == 1 else 0,
			"errand": {"name": "Square Corner Block", "amount": 4800, "left": 1799} if i % 3 == 0 else {}})
	for i in 8:
		places.append({"id": "p%d" % i, "name": "Square Corner Block", "area": AREAS[i % 4][0], "kind": "home" if i % 2 == 0 else "shop",
			"owner": ["", NAME24, "the Harbour Boys"][i % 3], "won": i % 4, "need": 4})
	var plugs: Array = []
	for i in (4 if count > 3 else 0):
		plugs.append({"area": AREAS[i][0], "site": "c%d" % i, "name": ["Pizza Row Pizzeria", "Downtown Furniture"][i % 2],
			"state": ["open", "coming", "ready", "rest"][i], "item": ["", "Shotgun Shells", "Medium Body Vest", ""][i],
			"count": [0, 120, 4, 0][i], "left": [0, 2400, 259200, 86400][i]})
	return {"ok": true, "reason": "", "gang": "g1", "areas": areas, "mine": mine, "places": places, "plugs": plugs,
		"lines": {"need": 3, "have": 4 if count > 3 else 1, "guns": "yours" if count > 3 else "free", "drugs": "taken"},
		"biggest": {"names": [NAME24, NAME24], "districts": 2, "mine": false} if count > 0 else {},
		"here": {"site": "p0", "name": "Square Corner Block", "door": "Door7", "pid": "", "acts": [["knock", "Knock and offer protection"],
			["quiet", "Keep police away ($500)"]]} if count > 0 else {},
		"base": {"name": "The Crib above the old garage", "area": "market_street"} if count > 0 else {}, "members": 2 if count == 0 else 12,
		"price": 10000, "used": 4, "rules": {"members": 3, "districts": 4, "price": 10000, "days": 14}}


func _set_up(view: Object, turf: Object, kit: Node, state: Dictionary) -> void:
	kit.call(&"_fill_contacts", view)
	turf.set(&"_gang_id", "")   # no look at the real server while the made-up screen stands
	turf.set(&"_state", state.duplicate(true))


## The switch, in this client only.
func _switch(on: bool) -> void:
	var shared: Dictionary = net.get(&"_shared")
	var features: Dictionary = (shared["features"] as Dictionary).duplicate()
	features["gangs"] = true
	features["territory"] = on
	shared["features"] = features


# ------------------------------------------------------------------ helpers

## The titles of the buttons on the screen that shows.
func _titles(kit: Node, view: Object) -> Array:
	var out: Array = []
	var entry: Dictionary = kit.call(&"_entry", view)
	if entry.is_empty():
		return out
	for btn: Node in (entry["list"] as Node).find_children("*", "Button", true, false):
		var title := btn.find_child("Title", true, false) as Label
		if title != null and not btn.is_queued_for_deletion():
			out.append(title.text)
	return out


## Every text on the screen that shows.
func _words(kit: Node, view: Object) -> Array:
	var out: Array = []
	var entry: Dictionary = kit.call(&"_entry", view)
	if not entry.is_empty():
		for l: Node in (entry["list"] as Node).find_children("*", "Label", true, false):
			out.append((l as Label).text)
	return out


func _hold(view: Object, keys: Array) -> Dictionary:
	var held := {}
	for key: StringName in keys:
		var value: Variant = view.get(key)
		held[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	return held


func _give_back(view: Object, held: Dictionary) -> void:
	for key: StringName in held:
		view.set(key, held[key])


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


func _phone() -> Object:
	return UIManager.find_window(&"phone") if UIManager != null else null


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
