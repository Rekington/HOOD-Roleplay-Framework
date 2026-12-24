extends Node
## Tester checks for gang territory (J30 to J32: server modules/territory.gd, views/territory.gd), run by
## parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/territory.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The switch is off by default, so the screens are drawn with it switched on in this client only, from made-up answers,
## and put back after. Nothing that does something is tapped.
##
## Checks (CHECKS, normal mode, in game with RP on):
##   turf_server    territory_selftest: the server's checks on scratch gangs (SERVER_CHECKS), also with the switch off. One
##                  of them, turf_secret, reads every message of the others: only gang members are told about turf.
##   turf_screens   every Territory screen with the longest names: header, rows, buttons, no cut text, Back one at a time. A
##                  place nobody asked at reads "Not known" and names no gang, also when an answer carries one.
##   turf_hidden    switch off: Territory waits as Coming soon and no screen opens; a police phone and somebody else's
##                  phone show none of it.
##   turf_bar       the line and bar of a timed step: on screen, with a size, gone after.
##   turf_refused   the real server tells the tester, who is in no gang, nothing: no territory, no claim; and nothing the
##                  server shares with everybody is about turf.
##   turf_map_kinds   parts/territory_map.gd: from a made-up answer every kind of holder has its colour, words and border on the
##                  game's map, neighbours of one holder are one region, two gangs side by side differ, the key fits.
##   turf_map_hidden  who may know nothing: names only and a line why; an officer also the Harbour Boys calls; off: not ours.
##   turf_homes_page  the switch turf_homes_map: a territory by building, floor and door, each screen whole, Back one at a time;
##                  a place or door nobody asked at says "Not known" and names no gang, also when an answer carries one.
##   turf_map_marks   parts/turf_marks.gd on the real map: a mark for each place, near ones gather in one, a click opens a
##                  block (patches/territory_map_click.gd is live) and beside it closes it, nothing without an answer.
##   turf_map_window  the real map window: our drawing runs in place of the game's, the key is on screen and not on the bar,
##                  it changes with a new answer, and with the switch off the game draws its own again.

const CHECKS := ["turf_server", "turf_screens", "turf_hidden", "turf_bar", "turf_refused", "turf_map_kinds", "turf_map_hidden",
	"turf_map_window", "turf_homes_page", "turf_map_marks"]
const SERVER_CHECKS := ["turf_borders", "turf_rules", "turf_money", "turf_homes", "turf_takeover", "turf_known", "turf_map", "turf_marks", "turf_harbour",
	"turf_sleep", "turf_secret", "turf_repairs", "turf_owner", "turf_errand", "turf_errand_city"]
const SELFTEST_ARG := "--hood-rp-selftest="
const CONTACTS := "hood_rp_contacts"
const ANSWER_WAIT := 8.0
const NAME24 := "WWWWWWWWWWWWWWWWWWWWWWWW"
const CONTACTS_STATE := [&"_gang", &"_people", &"_recent", &"_recent_asked", &"_recent_reason", &"_friends", &"_kastel",
	&"_firmware", &"_directory", &"_file", &"_file_from", &"_confirm", &"_status"]
const TURF_STATE := [&"_state", &"_gang_id", &"_area", &"_area_from", &"_group", &"_site", &"_site_from",
	&"_layout", &"_building", &"_building_from", &"_floor"]
## [id, name, who, held, open]: the longest names the city has, one of every group.
const AREAS := [["market_street", "Market Street", "mine", true, true], ["industrial_park", "Industrial Park", "gang", true, true],
	["the_tenements", "The Tenements", "free", false, true], ["scrap_hill", "Scrap Hill", "harbour", false, true],
	["kastel_row", "Kastel Row", "gang", false, false], ["deck_street", "Deck Street", "harbour", false, false],
	["rust_lane", "Rust Lane", "free", false, false], ["pier_street", "Pier Street", "neutral", false, false]]
## The map checks: [id, who, owner, tint, rel, open] and [kind, words] it has to become. Old Brook and Pizza Row are
## neighbours, so are The Square and Midtown; Tower Row is next to Midtown and has its colour with another border.
const ON_MAP := [["old_brook", "mine", "Zebra", 0, "", true, "mine", "ZEBRA"], ["pizza_row", "mine", "Zebra", 0, "", true, "mine", "ZEBRA"],
	["the_square", "gang", "Yak", 1, "", true, "gang", "YAK"], ["midtown", "gang", "Yak", 1, "", true, "gang", "YAK"],
	["tower_row", "gang", NAME24, 7, "", false, "gang", NAME24], ["market_street", "gang", "Xen", 2, "allied", false, "ally", "XEN, ALLIED"],
	["kastel_row", "gang", "Vole", 3, "truce", false, "ally", "VOLE, TRUCE"], ["scrap_hill", "gang", "Wolf", 4, "war", true, "war", "WOLF, AT WAR"],
	["bank_plaza", "harbour", "the Harbour Boys", 0, "", true, "harbour", "THE HARBOUR BOYS"],
	["eastgate", "neutral", "", 0, "", false, "neutral", "NOBODY'S"], ["lockup_row", "free", "", 0, "", true, "open", "FREE"],
	["deck_street", "free", "", 0, "", true, "asleep", "YOURS, ASLEEP"], ["the_quay", "free", "", 0, "", false, "free", "FREE"]]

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
		"turf_map_kinds", "turf_map_hidden", "turf_map_window", "turf_map_marks":
			return await _check_map(check)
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
	elif check == "turf_homes_page":
		detail = await _walk_homes(view, turf, phone, kit, bad)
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
		turf.call(&"_on_step", {"on": true, "seconds": 2, "label": "Making sure nobody collects", "gun": gun})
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
		if not line.text.contains("gun away" if gun else "walk off"):
			bad.append("the line says '%s'" % line.text)
		turf.call(&"_on_step", {"on": false})
		await _frames(2)
		if hud.visible:
			bad.append("the bar stays")
	return _fail("; ".join(PackedStringArray(bad))) if not bad.is_empty() else _pass("shown, fills, gone after")


# ------------------------------------------------------------------ the game's map

func _check_map(check: String) -> Dictionary:
	var map := _meta(&"hood_rp_turf_map")
	var turf := _meta(&"hood_rp_territory")
	if map == null or turf == null:
		return _fail("parts/territory_map.gd or views/territory.gd is not running")
	var shared: Variant = net.get(&"_shared")
	if not shared is Dictionary or not (shared as Dictionary).get("features") is Dictionary:
		return _skip("the switch can't be set in this client")
	var features: Dictionary = (shared as Dictionary)["features"]
	var held := _hold(turf, TURF_STATE)
	var calls: Dictionary = (map.get(&"_calls") as Dictionary).duplicate()
	var bad: Array[String] = []
	var detail := ""
	_switch(true)
	match check:
		"turf_map_kinds":
			detail = _map_kinds(map, turf, bad)
		"turf_map_hidden":
			detail = _map_hidden(map, turf, bad)
		"turf_map_window":
			detail = await _map_window(map, turf, bad)
		"turf_map_marks":
			detail = await _map_marks(map, turf, bad)
	(net.get(&"_shared") as Dictionary)["features"] = features
	_give_back(turf, held)
	map.set(&"_calls", calls)
	if detail == "":
		return _skip("the map window does not open here")
	return _fail("; ".join(PackedStringArray(bad.slice(0, 12)))) if not bad.is_empty() else _pass(detail)


## The answer of a server whose city looks like ON_MAP.
func _map_state() -> Dictionary:
	var areas: Array = []
	for row: Array in ON_MAP:
		var area := {"id": row[0], "name": String(row[0]).capitalize(), "who": row[1], "owner": row[2], "open": row[5], "held": false}
		if String(row[1]) == "gang":
			area["tint"] = row[3]
			area["rel"] = row[4]
		areas.append(area)
	return {"ok": true, "reason": "", "gang": "g1", "areas": areas, "mine": [{"id": "c0", "area": "deck_street", "asleep": true},
		{"id": "c1", "area": "pizza_row", "asleep": false}], "base": {"name": "Flat A", "area": "pizza_row"}}


func _map_kinds(map: Object, turf: Object, bad: Array[String]) -> String:
	turf.set(&"_state", _map_state())
	if not bool(map.call(&"on")):
		bad.append("switched on, the map is not ours")
	var looks: Dictionary = map.call(&"districts")
	if looks.size() != TurfCatalog.districts().size():
		bad.append("%d districts of %d" % [looks.size(), TurfCatalog.districts().size()])
	var color_of := {}
	for row: Array in ON_MAP:
		var look: Dictionary = looks.get(row[0], {})
		if String(look.get("kind", "")) != String(row[6]) or String(look.get("words", "")) != String(row[7]):
			bad.append("%s is %s" % [row[0], look])
			continue
		color_of[row[0]] = look["color"]
		if bool(look["base"]) != (String(row[0]) == "pizza_row"):
			bad.append("the headquarters' mark is wrong at %s" % row[0])
	if not bad.is_empty():
		return "wrong"
	if color_of["old_brook"] != TurfCatalog.COLOR_KASTEL or color_of["bank_plaza"] != TurfCatalog.COLOR_HARBOUR:
		bad.append("your own or the Harbour Boys don't have the game's colour")
	for pair: Array in [["old_brook", "the_square"], ["old_brook", "market_street"], ["old_brook", "scrap_hill"], ["the_square", "bank_plaza"],
			["market_street", "scrap_hill"], ["the_square", "lockup_row"], ["the_square", "kastel_row"], ["market_street", "the_square"]]:
		if color_of[pair[0]] == color_of[pair[1]]:
			bad.append("%s and %s have one colour" % pair)
	if map.call(&"_border_of", looks["midtown"]) == map.call(&"_border_of", looks["tower_row"]):
		bad.append("two gangs side by side look the same")
	var looks_seen := {}
	for tint in 24:
		var look: Dictionary = map.call(&"_look", "gang", "X", tint)
		looks_seen["%s %s" % [look["color"], map.call(&"_border_of", look)]] = true
	if looks_seen.size() != 24:
		bad.append("%d looks for 24 gangs" % looks_seen.size())
	# the regions: every district once, neighbours of one holder together
	var together := {}
	var count := 0
	for region: Dictionary in map.call(&"regions"):
		var names: Array = []
		for cell: Vector2i in region["cells"]:
			count += 1
			for row: Dictionary in TurfCatalog.districts():
				if Vector2i(int(row["col"]), int(row["row"])) == cell:
					names.append(String(row["id"]))
		for id: String in names:
			together[id] = names
	if count != looks.size():
		bad.append("%d districts in the regions" % count)
	for pair: Array in [["old_brook", "pizza_row", true], ["the_square", "midtown", true], ["midtown", "tower_row", false],
			["old_brook", "the_square", false], ["kastel_row", "market_street", false]]:
		if (together.get(pair[0], []) as Array).has(pair[1]) != bool(pair[2]):
			bad.append("%s and %s: one region is %s" % [pair[0], pair[1], not bool(pair[2])])
	var rows: Array = map.call(&"legend_rows")
	if rows.size() != 9 or not (map.call(&"legend_lines") as Array).is_empty():
		bad.append("the key has %d rows, %s" % [rows.size(), map.call(&"legend_lines")])
	# a border moved to its inside: smaller all round
	var moved: PackedVector2Array = map.call(&"inset", PackedVector2Array([Vector2(0, 0), Vector2(100, 0), Vector2(100, 80),
		Vector2(0, 80), Vector2(0, 0)]), 3.0)
	if moved != PackedVector2Array([Vector2(3, 3), Vector2(97, 3), Vector2(97, 77), Vector2(3, 77), Vector2(3, 3)]):
		bad.append("the inner border is %s" % moved)
	return "%d kinds of holder, merged, told apart" % rows.size()


func _map_hidden(map: Object, turf: Object, bad: Array[String]) -> String:
	turf.set(&"_gang_id", "")
	var says := "You're not in a gang."
	for state: Dictionary in [{}, {"ok": false, "reason": says}]:
		turf.set(&"_state", state)
		map.set(&"_calls", {})
		for look: Dictionary in (map.call(&"districts") as Dictionary).values():
			if String(look["kind"]) != "hidden" or String(look["words"]) != "" or bool(look["base"]):
				bad.append("somebody who may not know sees %s" % look)
		if not (map.call(&"legend_rows") as Array).is_empty() or (map.call(&"legend_lines") as Array).is_empty():
			bad.append("the key says %s %s" % [map.call(&"legend_rows"), map.call(&"legend_lines")])
	# an officer's own calls: where the Harbour Boys moved in, nothing of the other call
	for row: Dictionary in TurfCatalog.districts():
		if String(row["id"]) in ["midtown", "old_brook"]:
			var mid := TurfCatalog.district_rect(row).get_center()
			map.call(&"_on_markers", {"markers": [{"id": "harbour:x" if String(row["id"]) == "midtown" else "robbery:x", "label": "x",
				"at": [mid.x, 0.0, mid.y]}]})
			var red: Array = []
			var looks: Dictionary = map.call(&"districts")
			for id: String in looks:
				if String(looks[id]["kind"]) == "harbour":
					red.append(id)
				elif String(looks[id]["kind"]) != "hidden":
					bad.append("an officer sees %s" % looks[id])
			if red != (["midtown"] if String(row["id"]) == "midtown" else []):
				bad.append("the call in %s shows %s" % [row["id"], red])
	map.call(&"_on_markers", {"markers": []})
	if not (map.get(&"_calls") as Dictionary).is_empty():
		bad.append("a call that ended stays on the map")
	_switch(false)
	if bool(map.call(&"on")):
		bad.append("switched off, the map is still ours")
	_switch(true)
	return "names and a line why; officers see the Harbour Boys calls; off: the game's own"


## "" when the map does not open here.
func _map_window(map: Object, turf: Object, bad: Array[String]) -> String:
	var win := UIManager.find_window(&"map") as Control if UIManager != null else null
	if win == null:
		return ""
	var was_on := bool(win.get(&"_show_territory"))
	win.set(&"_show_territory", true)
	UIManager.open(&"map")
	await _wait(1.0)
	if not bool(win.get(&"is_open")) or WorldMapRig.current == null or not WorldMapRig.current.is_active():
		win.set(&"_show_territory", was_on)
		UIManager.close(&"map")
		return ""
	map.set(&"_poll", 1000.0)   # no look at the real server while the made-up city stands
	turf.set(&"_state", _map_state())
	await _wait(0.3)
	# the game's own drawing empties this list each time: a mark in it stays only while ours runs in its place
	var mark := Vector2i(-9, -9)
	(win.get(&"_crest_cells") as Dictionary)[mark] = true
	await _wait(0.3)
	if not (win.get(&"_crest_cells") as Dictionary).has(mark):
		bad.append("the game draws its story over ours (patches/territory_map_draw.gd is not live)")
	var legend := map.get(&"_legend") as Control
	var bar := win.get(&"_panel") as Control
	if legend == null or not legend.is_visible_in_tree():
		bad.append("no key on the map")
	else:
		for state: Dictionary in [_map_state(), {"ok": false, "reason": "You're not in a gang."}]:
			turf.set(&"_state", state)
			await _wait(0.2)
			var rect := legend.get_global_rect()
			if rect.size.x < 60.0 or rect.size.y < 20.0 or not win.get_viewport_rect().encloses(rect):
				bad.append("the key is at %s on %s" % [rect, win.get_viewport_rect()])
			if bar != null and bar.size.y < win.size.y * 0.5 and bar.get_global_rect().intersects(rect):
				bad.append("the key lies on the map's bar")
			var labels := legend.find_children("*", "Label", true, false)
			if labels.size() != (9 if bool(state["ok"]) else 2):
				bad.append("the key has %d lines" % labels.size())
	_switch(false)
	(win.get(&"_crest_cells") as Dictionary)[mark] = true
	await _wait(0.3)
	if (win.get(&"_crest_cells") as Dictionary).has(mark):
		bad.append("switched off, the game does not draw its own map")
	if legend != null and legend.visible:
		bad.append("switched off, the key stays")
	win.set(&"_show_territory", was_on)
	win.call(&"_sync_territory_button")
	UIManager.close(&"map")
	await _wait(0.3)
	return "drawn in place of the game's, the key fits, off again"


## "" when the map does not open here. A block with three doors over each other where the map opens, two shops next to each
## other a street away.
func _map_marks(map: Object, turf: Object, bad: Array[String]) -> String:
	var marks := _meta(&"hood_rp_turf_marks")
	if marks == null:
		bad.append("parts/turf_marks.gd is not running")
		return "wrong"
	var win := UIManager.find_window(&"map") as Control if UIManager != null else null
	if win == null:
		return ""
	var rings: PackedVector2Array = marks.call(&"ring_spots", 60)
	for i in rings.size():
		for j in i:
			if rings[i].distance_to(rings[j]) < 24.0:
				bad.append("two opened marks lie on each other")
				return "wrong"
	var was_on := bool(win.get(&"_show_territory"))
	win.set(&"_show_territory", true)
	UIManager.open(&"map")
	await _wait(1.0)
	if not bool(win.get(&"is_open")) or WorldMapRig.current == null or not WorldMapRig.current.is_active():
		win.set(&"_show_territory", was_on)
		UIManager.close(&"map")
		return ""
	map.set(&"_poll", 1000.0)
	var middle: Vector3 = win.call(&"_focus_point")
	var rig := WorldMapRig.current
	var side := 7.0 if middle.x < (rig.bounds_min.x + rig.bounds_max.x) * 0.5 else -7.0   # it opens close: 13 m to each side at least
	var doors: Array = []
	for i in 3:
		doors.append({"door": "Door%d" % i, "name": "Door %d" % i, "floor": i, "at": [middle.x, middle.y + 4.0 * i, middle.z], "left": 7000})
	var state := _map_state()
	turf.set(&"_state", state)
	await _wait(0.3)
	if not (marks.get(&"_spots") as Array).is_empty():
		bad.append("marks without the server's word for them")
	state = state.duplicate(true)
	state["homes"] = true
	state["marks"] = [{"id": "b", "kind": "home", "name": "Square Corner Block", "what": "pays", "pot": 60, "at": [middle.x, middle.y, middle.z],
		"doors": doors}, {"id": "s1", "kind": "shop", "name": "Shop A", "what": "pays", "pot": 50, "at": [middle.x + side, middle.y, middle.z], "doors": []},
		{"id": "s2", "kind": "bar", "name": "Bar", "what": "harbour", "hours": 5, "at": [middle.x + side + 0.2, middle.y, middle.z], "doors": []}]
	turf.set(&"_state", state)
	await _wait(0.3)
	var spots: Array = marks.get(&"_spots")
	var sizes: Array = spots.map(func(s: Dictionary) -> int: return (s["marks"] as Array).size())
	sizes.sort()
	if sizes != [1, 2]:
		bad.append("a block and two shops side by side are marks of %s" % str(sizes))
	var block := {}
	for spot: Dictionary in spots:
		if not win.get_viewport_rect().has_point(spot["at"]):
			bad.append("a mark is at %s" % spot["at"])
		if (spot["marks"] as Array).size() == 1:
			block = spot
		elif (marks.call(&"tip_lines", spot["marks"]) as Array).size() != 3:
			bad.append("a gathered mark says %s" % str(marks.call(&"tip_lines", spot["marks"])))
	if block.is_empty() or String(block["marks"][0]["line"]) != String(hood.t("$%d waiting")) % 60:
		bad.append("the block does not say what waits there")
	else:
		# through the game's own function, as a click goes: the mark takes it and no marker is put on the map
		var before: Variant = MapWindow.marker_waypoint()
		if not bool(win.call(&"click_map", block["at"])) or (marks.get(&"_open") as Dictionary).is_empty():
			bad.append("a click on a mark goes to the game (patches/territory_map_click.gd is not live)")
		if MapWindow.marker_waypoint() != before:
			bad.append("opening a mark moved the player's marker")
		await _wait(0.3)
		spots = marks.get(&"_spots")
		if spots.filter(func(s: Dictionary) -> bool: return bool(s["fan"])).size() != 3:
			bad.append("the opened block does not show its 3 doors")
		if not bool(marks.call(&"tap", win, Vector2(-500, -500))) or not (marks.get(&"_open") as Dictionary).is_empty():
			bad.append("a click beside it does not close it")
	# the way is on this client only: the player's own marker would show it to the whole city
	var own: Variant = MapWindow.marker_position()
	var key := int((marks.get_script() as Script).get_script_constant_map()["WAY_KEY"])
	var far := middle + Vector3(40.0, 0.0, 0.0)
	marks.call(&"way", far, "Shop A")
	if MapWindow.peer_markers().get(key, Vector3.ZERO) != far or MapWindow.marker_position() != own:
		bad.append("the way is not a marker of this client alone")
	marks.call(&"way", far, "Shop A")
	if MapWindow.peer_markers().has(key):
		bad.append("the same place again does not take the mark off")
	if not (map.call(&"legend_lines") as Array).has("Click a mark for the way."):
		bad.append("the key does not say what a mark does")
	turf.set(&"_state", {"ok": false, "reason": "You're not in a gang."})
	await _wait(0.3)
	if not (marks.get(&"_spots") as Array).is_empty():
		bad.append("out of the gang the marks stay")
	marks.call(&"_clear")
	win.set(&"_show_territory", was_on)
	win.call(&"_sync_territory_button")
	UIManager.close(&"map")
	await _wait(0.3)
	return "one for each place, gathered, opened and closed"


func _walk_homes(view: Object, turf: Object, phone: Object, kit: Node, bad: Array[String]) -> String:
	var walked: Array = []
	var state := _made_up(3)
	state["homes"] = true
	state["marks"] = [{"id": "c0", "kind": "shop", "name": "Nova Gas & Go", "what": "pays", "pot": 50, "at": [1.0, 0.0, 1.0], "doors": []}]
	for area: Dictionary in state["areas"]:
		if String(area["who"]) == "harbour":
			area["hours"] = 71
	var area_id: String = AREAS[0][0]
	var layout := _made_layout(area_id)
	var other := _made_layout(AREAS[1][0])
	# [mode, what to set on the view before it, the modes Back goes through]
	var walks := [["turf_city", {}, ["turf"]], ["turf_group", {&"_group": "open"}, ["turf_city"]],
		["turf_area", {&"_area": area_id, &"_area_from": "turf_group", &"_group": "held"}, ["turf_group"]],
		["turf_area", {&"_area": AREAS[3][0], &"_area_from": "turf_group", &"_group": "open", &"_layout": {}}, ["turf_group"]],
		["turf_building", {&"_area": area_id, &"_building": "big", &"_building_from": "turf_area"}, ["turf_area"]],
		["turf_floor", {&"_area": area_id, &"_building": "big", &"_floor": 2, &"_building_from": "turf_area"}, ["turf_building", "turf_area"]],
		["turf_building", {&"_area": area_id, &"_building": "small", &"_building_from": "turf_area"}, ["turf_area"]],
		["turf_garages", {&"_area": area_id}, ["turf_area"]], ["turf_claim", {&"_site": "c0", &"_site_from": "turf_mine"}, ["turf_mine"]],
		["turf_building", {&"_area": AREAS[1][0], &"_building": "c1", &"_site": "c1", &"_building_from": "turf_claim", &"_layout": {}}, ["turf_claim"]],
		["turf_building", {&"_area": AREAS[1][0], &"_building": "c1", &"_site": "c1", &"_building_from": "turf_claim", &"_layout": other}, ["turf_claim"]]]
	for walk: Array in walks:
		_set_up(view, turf, kit, state)
		turf.set(&"_layout", layout.duplicate(true))
		for key: StringName in walk[1]:
			turf.set(key, (walk[1] as Dictionary)[key])
		view.call(&"_go", walk[0])
		await _frames(4)
		kit.call(&"_look", view, walk[0], bad, walked)
		for want: String in walk[2]:
			phone.call(&"_back_step")
			await _frames(4)
			kit.call(&"_look", view, want, bad, walked)
	# what it says: only what was found out
	_set_up(view, turf, kit, state)
	turf.set(&"_layout", layout.duplicate(true))
	turf.set(&"_area", area_id)
	view.call(&"_go", "turf_area")
	await _frames(4)
	_says(_words(kit, view), ["Homes", "Shops and bars", "Garages", "Not known", NAME24, "Asked 5 h ago"], "the territory", bad)
	turf.set(&"_building", "big")
	view.call(&"_go", "turf_building")
	await _frames(4)
	_says(_words(kit, view), ["Ground floor", "Floor 1", "Floor 4"], "the building", bad)
	turf.set(&"_building", "small")
	view.call(&"_go", "turf_building")
	await _frames(4)
	_says(_words(kit, view), ["Floor 1", "Floor 2", "Door 1", "Pays you", "Said no", "Not known"], "the small house", bad)
	# switched off on the server: the old page
	state = state.duplicate(true)
	state.erase("homes")
	turf.set(&"_state", state)
	view.call(&"_go", "turf_building")
	await _frames(4)
	if String(view.get(&"_mode")) != "turf_city":
		bad.append("without the server's switch the building opens")
	return "%d screens whole, only what was found out" % walked.size()


func _says(words: Array, wants: Array, where: String, bad: Array[String]) -> void:
	for want: String in wants:
		if not words.has(want):
			bad.append("%s does not say '%s'" % [where, want])
	if "\n".join(PackedStringArray(words)).contains("Leaked"):
		bad.append("%s names a gang nobody was told of" % where)


## `territory_area` of a server: a tower, a small house, two shops, a bar, garages, and what pays us there.
func _made_layout(area: String) -> Dictionary:
	var at := [1.0, 0.0, 1.0]
	var tower: Array = []
	for i in 22:
		tower.append({"door": "Door%d" % (i + 4), "name": "Door %d" % (i + 4), "floor": floori(i / 5.0), "at": at, "what": ["", "asked", "no", "pays"][i % 4],
			"owner": ["Leaked", NAME24, NAME24, ""][i % 4], "hours": 71, "left": 7199})
	var house := [{"door": "Door1", "name": "Door 1", "floor": 1, "at": at, "what": "pays", "left": 86399},
		{"door": "Door2", "name": "Door 2", "floor": 2, "at": at, "what": "no", "left": 60, "owner": NAME24, "hours": 0},
		{"door": "Door3", "name": "Door 3", "floor": 2, "at": at, "what": "", "owner": "Leaked"}]
	var places: Array = [{"id": "big", "kind": "home", "name": "Depot Lane Tower", "at": at, "what": "asked", "owner": NAME24, "hours": 71, "need": 4, "doors": tower},
		{"id": "small", "kind": "home", "name": "Market Street House", "at": at, "what": "", "owner": "Leaked", "need": 2, "doors": house},
		{"id": "s1", "kind": "shop", "name": "Spin Cycle Laundromat", "at": at, "what": "asked", "owner": NAME24, "hours": 5},
		{"id": "s2", "kind": "shop", "name": "Save-Rite Market", "at": at, "what": "", "owner": "Leaked"},
		{"id": "s3", "kind": "bar", "name": "Corner bar", "at": at, "what": "asked", "owner": "", "hours": 0},
		{"id": "c0", "kind": "shop", "name": "Nova Gas & Go", "at": at, "what": "pays"},
		{"id": "c1", "kind": "home", "name": "Tenements walk-up", "at": at, "what": "pays", "need": 3, "doors": [house[0].duplicate(), house[0].duplicate()]}]
	return {"ok": true, "area": area, "places": places, "garages": [{"name": "Industrial Park Workshop", "at": at}, {"name": "Garage 1", "at": at}]}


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
	for walk: Array in [["turf_mine", few], ["turf_mine", many], ["turf_claim", few]]:   # what is owed: who, where, and a tap marks it
		_set_up(view, turf, kit, walk[1])
		turf.set(&"_site", "c0")
		view.call(&"_go", walk[0])
		await _frames(4)
		_says(_words(kit, view), ["%s, Square Corner Block, floor 2, Door 12" % NAME24], walk[0], bad)
		if not _titles(kit, view).has(String(hood.t("Pick up $%d")) % 4800):
			bad.append("%s: the pick up can't be tapped" % walk[0])
	await _look_known(view, turf, kit, bad)
	_set_up(view, turf, kit, many)
	view.call(&"_go", "turf")
	await _frames(4)
	for want: String in ["Knock and offer protection", "What pays you", "The city"]:
		if not _titles(kit, view).has(want):
			bad.append("the first screen has no '%s'" % want)
	return "%d screens whole, Back goes one at a time" % walked.size()


## One free district with three places: one not asked at, one that pays a gang, one that pays nobody.
func _look_known(view: Object, turf: Object, kit: Node, bad: Array[String]) -> void:
	var state := _made_up(1)
	state["places"] = [{"id": "p0", "name": "Shop A", "area": "the_tenements", "kind": "shop", "known": false, "owner": "Leaked"},
		{"id": "p1", "name": "Shop B", "area": "the_tenements", "kind": "shop", "known": true, "owner": "Yak", "days": 3},
		{"id": "p2", "name": "Shop C", "area": "the_tenements", "kind": "shop", "known": true, "owner": "", "days": 0}]
	_set_up(view, turf, kit, state)
	turf.set(&"_area", "the_tenements")
	view.call(&"_go", "turf_area")
	await _frames(4)
	var words := _words(kit, view)
	for want: String in ["Not known", "Yak", "Asked 3 d ago", "Asked today", "Ask at the shop or the flat door who they pay."]:
		if not words.has(want):
			bad.append("the area does not say '%s'" % want)
	if "\n".join(PackedStringArray(words)).contains("Leaked"):
		bad.append("a place nobody asked at names a gang")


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
			"deal": ["", "", "owner", "ask", "", ""][i % 6], "took": [{"nick": NAME24, "amount": 4800, "ago": 3600},
				{"nick": "Somebody who left", "amount": 120, "ago": 172800}] if i % 3 != 1 else [],
			"errand": {"name": NAME24, "place": "Square Corner Block, floor 2, Door 12", "amount": 4800, "left": 1799,
				"at": [1.0, 0.0, 1.0]} if i % 3 == 0 else {}})
	for i in 8:
		places.append({"id": "p%d" % i, "name": "Square Corner Block", "area": AREAS[i % 4][0], "kind": "home" if i % 2 == 0 else "shop",
			"known": i < 6, "days": i, "owner": ["", NAME24, "the Harbour Boys"][i % 3], "won": i % 4 if i < 4 else 0, "need": 4})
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
		"used": 4, "rules": {"members": 3, "districts": 4, "days": 14}}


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
