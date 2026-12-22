extends Node
## Tester checks for the people a gang hires (F8.5; server modules/gang_people.gd, parts/gang_people.gd,
## docs/gang_people.md), run by parts/selftest.gd. MIT, by Rekington. Same shape as parts/selftest_territory.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The switch is off by default: the server's checks use made-up gangs and spawn nobody, the screens are drawn with the
## switch on in this client only, from made-up answers, and put back after. Nothing that does something is tapped.
##
## Files these cover: hood_rp_server/modules/gang_people.gd, hood_rp_server/modules/heist_npcs.gd (`answers`),
## hood_rp_server/modules/gangs.gd (the right `crew`), hood_rp/parts/gang_people.gd, hood_rp/views/contacts.gd.
##
## Checks:
##   hired_engine    gang_people_selftest: the rule table, whom they fight back, wages, hiring, posts, who is gone, that only
##                   members are told, and the game pieces it leans on.
##   hired_screens   every screen with few, many and nobody, with and without the right, there and away: header, rows, no cut
##                   text, Back one at a time; many places are split by district; the button to hire only at the headquarters.
##   hired_hidden    switched off: no row on the gang's page and no screen; none on somebody else's or a police phone.
##   hired_clothes   the six colours: the Harbour Boys' two pieces with our tint, all different, none of them their blue.
##                   How it looks on a body in the street is a hand check.
##   hired_refused   the real server tells the tester, who is in no gang, nothing but why.

const CHECKS := ["hired_engine", "hired_screens", "hired_hidden", "hired_clothes", "hired_refused"]
const SERVER_CHECKS := ["people_rule", "people_answers", "people_wages", "people_hire", "people_posts", "people_gone",
	"people_secret", "people_game"]
const SELFTEST_ARG := "--hood-rp-selftest="
const CONTACTS := "hood_rp_contacts"
const ANSWER_WAIT := 8.0
const NAME20 := "WWWWWWWWWWWWWWWWWWWW"
const CONTACTS_STATE := [&"_gang", &"_people", &"_recent", &"_recent_asked", &"_recent_reason", &"_friends", &"_kastel",
	&"_firmware", &"_directory", &"_file", &"_file_from", &"_confirm", &"_status"]
const STATE := [&"_state", &"_gang_id", &"_key", &"_area"]
const AREAS := ["Industrial Park", "The Tenements", "Market Street", "Kastel Row"]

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
	for channel: String in ["gang_people", "gang_people_selftest_result"]:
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
		"hired_engine":
			return await _check_server()
		"hired_clothes":
			return _check_clothes()
		"hired_refused":
			return await _check_refused()
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	var view := _meta(&"hood_rp_contacts")
	var ours := _meta(&"hood_rp_gang_people")
	var layout := _meta(&"hood_rp_phone")
	if phone == null or view == null or ours == null or layout == null:
		return _fail("no phone window, or views/phone_layout.gd, views/contacts.gd or parts/gang_people.gd is not running")
	var shared: Variant = net.get(&"_shared")
	if not shared is Dictionary or not (shared as Dictionary).get("features") is Dictionary:
		return _skip("the switch can't be set in this client")
	var was_open := bool(phone.get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(phone.get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var held := [_hold(view, CONTACTS_STATE), _hold(ours, STATE)]
	var features: Dictionary = (shared as Dictionary)["features"]
	_switch(true)
	# parts/selftest_contactsapp.gd has the made-up Contacts data and the look at a screen; its own copy, never set up
	var kit: Node = (load((get_script() as Script).resource_path.get_base_dir().path_join("selftest_contactsapp.gd")) as GDScript).new()
	layout.call(&"clear_came_from")
	layout.call(&"open_app", phone, CONTACTS)
	await _wait(1.5)   # opening the app asks the real server: its answers first, then ours
	var bad: Array[String] = []
	var detail := ""
	if check == "hired_screens":
		detail = await _walk_screens(view, ours, phone, kit, bad)
	else:
		detail = await _walk_hidden(view, ours, layout, kit, bad)
	kit.free()
	(shared as Dictionary)["features"] = features
	_give_back(view, held[0])
	_give_back(ours, held[1])
	view.set(&"_mode", "home")
	view.call(&"_refresh")
	layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return _fail("; ".join(PackedStringArray(bad.slice(0, 12)))) if not bad.is_empty() else _pass(detail)


# ------------------------------------------------------------------ checks

func _check_server() -> Dictionary:
	var got := await _ask("gang_people_selftest", {}, "gang_people_selftest_result")
	if got.is_empty():
		return _fail("no gang_people_selftest_result (old server?)")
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
	for data: Dictionary in [{"op": "state"}, {"op": "hire"}, {"op": "post", "key": "1", "site": "hq"}]:
		var got := await _ask("gang_people", data, "gang_people")
		if got.is_empty() or bool(got.get("ok", true)) or got.size() != 2:
			bad.append("%s answers %s" % [data["op"], str(got).left(200)])
		await _wait(0.6)
	return _fail("; ".join(PackedStringArray(bad))) if not bad.is_empty() else _pass("told nothing but why")


func _check_clothes() -> Dictionary:
	var ours := _meta(&"hood_rp_gang_people")
	if ours == null:
		return _fail("parts/gang_people.gd is not running")
	var bad: Array[String] = []
	var harbour: Array = GangCatalog.member_worn_pieces(&"harbour")
	if harbour.size() != 2:
		bad.append("the Harbour Boys wear %d pieces, not a bandana and a jacket" % harbour.size())
	var tints := {}
	for colour in 6:
		var pieces: Array = ours.call(&"pieces", colour)
		if pieces.size() != harbour.size():
			bad.append("colour %d has %d pieces" % [colour, pieces.size()])
			continue
		for i in pieces.size():
			var piece: Dictionary = pieces[i]
			if piece.get("scene") == null or not bool(piece.get("grey", false)):
				bad.append("colour %d, piece %d has no model or no grey cloth" % [colour, i])
			if (piece["tint"] as Color).is_equal_approx((harbour[i] as Dictionary)["tint"]):
				bad.append("colour %d is the Harbour Boys' own" % colour)
			tints[piece["tint"]] = true
	if tints.size() != 6:
		bad.append("%d different colours, not 6" % tints.size())
	if not (GangCatalog.member_worn_pieces(&"harbour")[0]["tint"] as Color).is_equal_approx((harbour[0] as Dictionary)["tint"]):
		bad.append("the Harbour Boys' own colour changed")
	var scene := load(GangCatalog.member_model(&"harbour")) as PackedScene
	if scene == null:
		bad.append("no crew body in the game")
	return _fail("; ".join(PackedStringArray(bad.slice(0, 12)))) if not bad.is_empty() else _pass("six colours, two pieces each")


func _walk_screens(view: Object, ours: Object, phone: Object, kit: Node, bad: Array[String]) -> String:
	var walked: Array = []
	var here := _made_up(3, 3, true, true)
	var full := _made_up(6, 12, true, true)
	var away := _made_up(6, 12, true, false)
	var none := _made_up(0, 0, true, true)
	var looks := _made_up(3, 3, false, false)
	# [mode, the state, the modes Back goes through]
	for walk: Array in [["gang", full, ["home"]], ["hired", none, ["gang"]], ["hired", here, ["gang"]], ["hired", full, ["gang"]],
			["hired", away, ["gang"]], ["hired", looks, ["gang"]], ["hired_pay", full, ["hired", "gang"]], ["hired_pay", away, ["hired"]],
			["hired_one", full, ["hired"]], ["hired_one", looks, ["hired"]], ["hired_where", here, ["hired_one", "hired"]],
			["hired_where", full, ["hired_one"]], ["hired_area", full, ["hired_where", "hired_one", "hired", "gang"]]]:
		_set_up(view, ours, kit, walk[1])
		view.call(&"_go", walk[0])
		await _frames(4)
		kit.call(&"_look", view, walk[0], bad, walked)
		for want: String in walk[2]:
			phone.call(&"_back_step")
			await _frames(4)
			kit.call(&"_look", view, want, bad, walked)
	for row: Array in [[here, true, "at the headquarters"], [away, false, "away from it"], [looks, false, "without the right"],
			[full, false, "with nobody more allowed"]]:
		_set_up(view, ours, kit, row[0])
		view.call(&"_go", "hired")
		await _frames(4)
		var can := false
		for called: String in _titles(kit, view):
			can = can or called.begins_with("Hire somebody")
		if can != bool(row[1]):
			bad.append("%s the button to hire is %s" % [row[2], "there" if can else "missing"])
	_set_up(view, ours, kit, full)
	view.call(&"_go", "hired_where")
	await _frames(4)
	var titles := _titles(kit, view)
	if not titles.has(AREAS[0]) or titles.has("Square Corner Block"):
		bad.append("12 places are not split by district: %s" % str(titles).left(120))
	return "%d screens whole, Back goes one at a time" % walked.size()


func _walk_hidden(view: Object, ours: Object, layout: Object, kit: Node, bad: Array[String]) -> String:
	var modes: Array = (ours.get_script() as Script).get_script_constant_map()["MODES"]
	var state := _made_up(3, 3, true, true)
	_set_up(view, ours, kit, state)
	view.call(&"_go", "gang")
	await _frames(3)
	if not _titles(kit, view).has("Hired people"):
		bad.append("switched on, the gang's page has no Hired people row")
	_switch(false)
	for mode: String in ["gang"] + modes:
		view.call(&"_go", mode)
		await _frames(3)
		if String(view.get(&"_mode")) != "gang" or _titles(kit, view).has("Hired people"):
			bad.append("switched off, %s shows it" % mode)
	_switch(true)
	_set_up(view, ours, kit, state)
	(view.get(&"_gang") as Dictionary)["seized"] = true
	for mode: String in ["gang"] + modes:
		view.call(&"_go", mode)
		await _frames(3)
		if String(view.get(&"_mode")) != "gang" or _titles(kit, view).has("Hired people"):
			bad.append("somebody else's phone shows %s" % mode)
	var was := bool(layout.get(&"_police_phone"))
	layout.call(&"set_police_phone", true)
	await _frames(3)
	for mode: String in modes:
		_set_up(view, ours, kit, state)
		view.call(&"_go", mode)
		await _frames(2)
		if String(view.get(&"_mode")) != "home":
			bad.append("a police phone opens %s" % mode)
	layout.call(&"set_police_phone", was)
	await _frames(3)
	return "nothing with the switch off, on somebody else's phone or on a police phone"


# ------------------------------------------------------------------ made-up data

func _made_up(count: int, spots: int, may: bool, here: bool) -> Dictionary:
	var people: Array = []
	var places: Array = []
	for i in spots:
		places.append({"id": "s%d" % i, "name": ["Square Corner Block", "Pizza Row Pizzeria", "Downtown Furniture"][i % 3],
			"area": AREAS[i % AREAS.size()], "there": i % 3})
	for i in count:
		people.append({"key": str(i), "name": NAME20 if i % 2 == 0 else "Vince", "post": "hq" if i % 3 == 0 else "s0",
			"place": "Square Corner Block", "left": [604800, 82800, 172800][i % 3]})
	return {"ok": true, "reason": "", "people": people, "places": places, "max": 6, "post_max": 2, "price": 1500, "hire_days": 2,
		"wage": 250, "days": 7, "day_cost": 125 * count, "all_cost": 1750 * count, "may": may, "home": "your headquarters", "here": here}


func _set_up(view: Object, ours: Object, kit: Node, state: Dictionary) -> void:
	kit.call(&"_fill_contacts", view)
	ours.set(&"_gang_id", "gtest")   # the made-up gang: no look at the real server
	ours.set(&"_state", state.duplicate(true))
	ours.set(&"_key", "0")
	ours.set(&"_area", AREAS[0])


## The switch, in this client only.
func _switch(on: bool) -> void:
	var shared: Dictionary = net.get(&"_shared")
	var features: Dictionary = (shared["features"] as Dictionary).duplicate()
	features["gangs"] = true
	features["gang_people"] = on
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


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
