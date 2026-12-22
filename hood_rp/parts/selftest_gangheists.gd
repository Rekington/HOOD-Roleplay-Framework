extends Node
## Tester checks for gang headquarters and the heists that take them (J31: server modules/gang_heists.gd,
## views/gang_heists.gd), run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/gang_heists.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The switch is off by default, so windows and screens are drawn from made-up data (views/gang_heists.gd preview), which
## sends nothing, and put back after.
##
## Checks (CHECKS, normal mode, in game with RP on):
##   gangheist_engine   gang_hq_selftest: the server's checks on scratch gangs (SERVER_CHECKS), also with the switch off.
##   gangheist_refused  the real server refuses the tester, who is in no gang: no list, no start, no stash.
##   gangheist_window   the window of a free, a rival and an own building and the open stash: every button there, visible,
##                      with a size and on the screen; a heist and a war ask for a second press.
##   gangheist_hud      the clock of both sides in every phase, on the screen.
##   gangheist_phone    the Headquarters screens with the longest names: whole, Back one at a time, a question before war
##                      or give up.
##   gangheist_hidden   switched off, on a police phone and on somebody else's phone there is none of it.

const CHECKS := ["gangheist_engine", "gangheist_refused", "gangheist_window", "gangheist_hud", "gangheist_phone",
	"gangheist_hidden"]
const SERVER_CHECKS := ["hq_engine", "hq_engine_lost", "hq_engine_any_spot", "hq_start_rules", "hq_take_free", "hq_one_each",
	"hq_safe_72_hours", "hq_war_first", "hq_defenders_online", "hq_contested", "hq_rest_and_peace", "hq_taken_over", "hq_lease",
	"hq_one_record", "hq_called_off", "hq_two_defenders",
	"hq_stash_cash", "hq_stash_in_person", "hq_stash_refuses", "hq_give_up", "hq_disbanded", "hq_secret"]
const SELFTEST_ARG := "--hood-rp-selftest="
const CONTACTS := "hood_rp_contacts"
const WINDOW := &"hood_rp_gang_hq"
const ANSWER_WAIT := 6.0
const NAME24 := "WWWWWWWWWWWWWWWWWWWWWWWW"
const SWITCHES := ["gangs", "gang_pacts", "gang_heists"]
const CONTACTS_STATE := [&"_gang", &"_people", &"_recent", &"_recent_asked", &"_recent_reason", &"_friends", &"_kastel",
	&"_firmware", &"_directory", &"_file", &"_file_from", &"_confirm", &"_status"]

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
	for channel: String in ["gang_hq_state", "gang_hq_result", "gang_hq_selftest_result"]:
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
	if check == "gangheist_engine":
		return await _check_engine()
	var view := _meta(&"hood_rp_gang_heists")
	if view == null:
		return _fail("views/gang_heists.gd is not running")
	match check:
		"gangheist_refused":
			return await _check_refused()
		"gangheist_window":
			return await _check_window(view)
		"gangheist_hud":
			return await _check_hud(view)
	return await _check_phone(view, check == "gangheist_hidden")


# ------------------------------------------------------------------ the server

func _check_engine() -> Dictionary:
	var got := await _ask("gang_hq_selftest", {}, "gang_hq_selftest_result")
	if got.is_empty():
		return _fail("no gang_hq_selftest_result (old server?)")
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
	var state := await _ask("gang_hq", {"op": "state"}, "gang_hq_state")
	if state.is_empty() or bool(state.get("ok", true)) or state.has("sites") or state.has("near"):
		bad.append("the list answers %s" % str(state))
	for op: String in ["start", "war", "lease", "give_up", "lock", "stash", "put", "take", "cash"]:
		await _wait(0.6)
		var got := await _ask("gang_hq", {"op": op, "site": "harbour_den", "lease": "x", "sure": true, "slot": 0, "index": 0,
			"amount": 1}, "gang_hq_result")
		if got.is_empty() or bool(got.get("ok", true)):
			bad.append("%s answers %s" % [op, str(got)])
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)))
	return _pass("refused: %s" % String(state.get("reason", "")))


# ------------------------------------------------------------------ the window and the clock

func _check_window(view: Object) -> Dictionary:
	var bad: Array[String] = []
	var seen := 0
	var slots: Array = []
	for i in 30:
		slots.append({"index": i, "id": "no_such_item_%d" % i, "count": 999, "name": NAME24, "wear": 1.0, "missing": true})
	var stash := {"open": true, "slots": 30, "cash": 1234567, "rows": slots}
	# [the building, leads, the stash, the buttons that must be there]
	var steps := [["free", true, {}, ["START THE HEIST"]], ["war", true, {}, ["START THE HEIST"]],
		["theirs", true, {}, ["DECLARE WAR"]], ["theirs", false, {}, []], ["safe", true, {}, []],
		["ours", true, {}, ["UNLOCK THE DOORS", "OPEN THE STASH"]],
		["ours", true, stash, ["UNLOCK THE DOORS", "$100", "$1,000", "ALL"]]]
	view.call(&"preview", _made_up("free", true))
	hood.ui.open(WINDOW)
	await _wait(0.6)
	if not bool(view.call(&"_is_open")):
		view.call(&"preview", {})
		return _skip("the window does not open here")
	for step: Array in steps:
		view.call(&"preview", _made_up(step[0], step[1]), step[2])
		await _frames(5)
		var buttons := _buttons(view)
		for want: String in step[3]:
			if not buttons.has(want):
				bad.append("%s has no %s, only %s" % [step[0], want, str(buttons.keys())])
		if (step[3] as Array).is_empty() and not buttons.is_empty():
			bad.append("%s has the buttons %s, want none" % [step[0], str(buttons.keys())])
		for text: String in buttons:
			seen += 1
			_look(buttons[text], "%s '%s'" % [step[0], text], bad)
		var box := view.get(&"_box") as Control
		if not box.get_viewport_rect().grow(1.0).encloses(box.get_global_rect()):
			bad.append("%s: the window does not fit the screen: %s" % [step[0], box.get_global_rect()])
		for label: Node in box.find_children("*", "Label", true, false):
			if (label as Label).text.length() > 60 and (label as Label).get_line_count() > 5:
				bad.append("%s: a text of %d lines" % [step[0], (label as Label).get_line_count()])
	for pick: Array in [["free", "START THE HEIST"], ["theirs", "DECLARE WAR"]]:
		view.call(&"preview", _made_up(pick[0], true))
		await _frames(3)
		var btn := _buttons(view).get(pick[1]) as Button
		if btn == null:
			continue
		btn.pressed.emit()
		await _frames(3)
		if not _buttons(view).has("SURE? " + String(pick[1])):
			bad.append("one press on %s does not ask first" % pick[1])
	view.call(&"preview", {})
	view.call(&"_shut")
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad.slice(0, 12))))
	return _pass("%d buttons visible and on the screen; a heist and a war take two presses" % seen)


func _check_hud(view: Object) -> Dictionary:
	var bad: Array[String] = []
	var said := {}
	var runs: Array = []
	for side: String in ["attack", "defend"]:
		runs.append({"side": side, "phase": "warn", "inside": false, "contested": false})
		for inside: bool in [true, false]:
			for contested: bool in [true, false]:
				runs.append({"side": side, "phase": "hold", "inside": inside, "contested": contested})
	for run: Dictionary in runs:
		run.merge({"site": "x", "name": "Harbour Shipping Warehouse", "area": "The Quay", "left": 299, "total": 300,
			"at": [0.0, 0.0, 0.0]})
		view.call(&"preview", _made_up("free", true), {}, run)
		await _frames(3)
		var hud := view.get(&"_hud") as Control
		if hud == null or not hud.is_inside_tree():
			view.call(&"preview", {})
			return _skip("no HUD here")
		if not hud.visible:
			bad.append("no clock for %s" % str(run))
			continue
		if hud.is_visible_in_tree():
			for key: StringName in [&"_hud_label", &"_hud_sub"]:
				_look(view.get(key) as Control, "%s of %s %s" % [key, run["side"], run["phase"]], bad)
		if not (view.get(&"_hud_label") as Label).text.contains("4:59"):
			bad.append("the clock says '%s'" % (view.get(&"_hud_label") as Label).text)
		said[(view.get(&"_hud_sub") as Label).text] = true
	view.call(&"preview", {})
	await _frames(2)
	if (view.get(&"_hud") as Control).visible and (view.get(&"_run") as Dictionary).is_empty():
		bad.append("the clock stays when no heist runs")
	if said.size() < 6:
		bad.append("only %d different texts" % said.size())
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad.slice(0, 12))))
	return _pass("%d texts, all on the screen" % said.size())


# ------------------------------------------------------------------ the phone

func _check_phone(hq: Object, hidden: bool) -> Dictionary:
	var phone := _phone()
	var view := _meta(&"hood_rp_contacts")
	var deals := _meta(&"hood_rp_gang_deals")
	var layout := _meta(&"hood_rp_phone")
	if phone == null or view == null or deals == null or layout == null:
		return _fail("no phone window, or views/phone_layout.gd, contacts.gd or gang_deals.gd is not running")
	var shared: Variant = net.get(&"_shared")
	if not shared is Dictionary or not (shared as Dictionary).get("features") is Dictionary:
		return _skip("the switches can't be set in this client")
	var was_open := bool(phone.get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(phone.get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var held := {}
	for key: StringName in CONTACTS_STATE:
		var value: Variant = view.get(key)
		held[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	var features: Dictionary = (shared as Dictionary)["features"]
	_switch(true)
	var kit: Node = (load((get_script() as Script).resource_path.get_base_dir().path_join("selftest_contactsapp.gd")) as GDScript).new()
	layout.call(&"clear_came_from")
	layout.call(&"open_app", phone, CONTACTS)
	await _wait(1.5)   # opening the app asks the real server: its answers first, then ours
	var bad: Array[String] = []
	var detail := ""
	if hidden:
		detail = await _walk_hidden(view, hq, layout, kit, bad)
	else:
		detail = await _walk_screens(view, hq, phone, kit, bad)
	kit.free()
	(net.get(&"_shared") as Dictionary)["features"] = features
	for key: StringName in held:
		view.set(key, held[key])
	hq.call(&"preview", {})
	view.set(&"_mode", "home")
	view.call(&"_refresh")
	layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return _fail("; ".join(PackedStringArray(bad.slice(0, 12)))) if not bad.is_empty() else _pass(detail)


func _walk_screens(view: Object, hq: Object, phone: Object, kit: Node, bad: Array[String]) -> String:
	var walked: Array = []
	# [mode, the building, the state, the modes Back goes through]
	var walks := [["gang", "", "free", ["home"]], ["hqs", "", "free", ["gang", "home"]], ["hqs", "", "ours", ["gang"]],
		["hqs", "", "lease", ["gang"]], ["hq_lease", "", "lease", ["hqs", "gang"]]]
	for kind: String in ["free", "war", "theirs", "safe", "ours"]:
		walks.append(["hq_site", "here", kind, ["hqs"]])
	for walk: Array in walks:
		_set_up(view, hq, kit, _made_up(walk[2], true))
		hq.set(&"_site", walk[1])
		view.call(&"_go", walk[0])
		await _frames(4)
		kit.call(&"_look", view, walk[0], bad, walked)
		for want: String in walk[3]:
			phone.call(&"_back_step")
			await _frames(4)
			kit.call(&"_look", view, want, bad, walked)
	for pick: Array in [["hq_site", "theirs", "Declare war"], ["hqs", "ours", "Give it up"]]:
		_set_up(view, hq, kit, _made_up(pick[1], true))
		hq.set(&"_site", "here")
		view.call(&"_go", pick[0])
		await _frames(3)
		var btn := _row(kit, view, pick[2])
		if btn == null:
			bad.append("no button '%s'" % pick[2])
			continue
		btn.pressed.emit()
		await _frames(4)
		kit.call(&"_look", view, "sure", bad, walked)
		if _row(kit, view, "YES") == null or _row(kit, view, "NO") == null:
			bad.append("'%s' does not ask first" % pick[2])
		phone.call(&"_back_step")
		await _frames(3)
		if String(view.get(&"_mode")) != String(pick[0]):
			bad.append("Back from the question of '%s' shows '%s'" % [pick[2], view.get(&"_mode")])
	_set_up(view, hq, kit, _made_up("theirs", false))
	hq.set(&"_site", "here")
	view.call(&"_go", "hq_site")
	await _frames(3)
	if _row(kit, view, "Declare war") != null:
		bad.append("a member who doesn't lead gets Declare war")
	return "%d screens whole, Back goes one at a time, war and giving up ask first" % walked.size()


func _walk_hidden(view: Object, hq: Object, layout: Object, kit: Node, bad: Array[String]) -> String:
	_set_up(view, hq, kit, _made_up("free", true))
	view.call(&"_go", "gang")
	await _frames(3)
	if _row(kit, view, "Headquarters") == null:
		bad.append("switched on, Your Gang has no Headquarters")
	_switch(false)
	if bool(hq.call(&"is_near")):
		bad.append("switched off, the quick menu still has GANG HQ")
	for mode: String in ["gang", "hqs"]:
		view.call(&"_go", mode)
		await _frames(3)
		if String(view.get(&"_mode")) != "gang" or _row(kit, view, "Headquarters") != null:
			bad.append("switched off, %s still shows it" % mode)
	_switch(true)
	_set_up(view, hq, kit, _made_up("free", true))
	(view.get(&"_gang") as Dictionary)["seized"] = true
	view.call(&"_go", "hqs")
	await _frames(3)
	if String(view.get(&"_mode")) != "gang" or _row(kit, view, "Headquarters") != null:
		bad.append("somebody else's phone shows it")
	var was := bool(layout.get(&"_police_phone"))
	layout.call(&"set_police_phone", true)
	await _frames(3)
	for mode: String in ["hqs", "hq_site", "hq_lease"]:
		_set_up(view, hq, kit, _made_up("lease", true))
		hq.set(&"_site", "here")
		view.call(&"_go", mode)
		await _frames(2)
		if String(view.get(&"_mode")) != "home":
			bad.append("a police phone opens %s" % mode)
	layout.call(&"set_police_phone", was)
	await _frames(3)
	return "nothing with the switch off, on a police phone or on somebody else's"


# ------------------------------------------------------------------ made-up data

## The state of a gang that stands at the building "here": free, theirs, war (theirs and at war), safe (and nobody may
## try), ours, or lease (the gang uses a lease, "here" is free).
func _made_up(kind: String, lead: bool) -> Dictionary:
	var sites: Array = []
	for i in 4:
		sites.append({"id": "here" if i == 0 else "s%d" % i, "name": "Harbour Shipping Warehouse", "area": "The Tenements",
			"held": "theirs", "gang": NAME24, "safe_left": 259200 if i % 2 == 1 else 0, "war": i == 2, "busy": i == 3})
	var here: Dictionary = sites[0]
	var mine := {}
	match kind:
		"free", "lease":
			here["held"] = "free"
			here["gang"] = ""
		"war":
			here["war"] = true
		"safe":
			here["war"] = true
			here["safe_left"] = 259200
		"ours":
			here["held"] = "ours"
			here["gang"] = ""
			mine = {"id": "here", "name": here["name"], "area": here["area"], "lease": false, "at": [0.0, 0.0, 0.0],
				"locked": true, "safe_left": 259200}
	var leases: Array = []
	if kind == "lease":
		mine = {"id": "lease:x", "name": NAME24, "area": "", "lease": true, "at": [], "locked": true, "safe_left": 0}
		leases = [{"id": "x", "name": NAME24}, {"id": "y", "name": "Narrows Garage 2"}]
	return {"ok": true, "reason": "", "lead": lead, "boss": lead, "near": "here", "rest_left": 0, "mine": mine,
		"leases": leases, "sites": sites, "rules": {"warn": 60, "hold": 300, "crew": 2, "safe_hours": 72}}


func _set_up(view: Object, hq: Object, kit: Node, state: Dictionary) -> void:
	kit.call(&"_fill_contacts", view)
	hq.call(&"preview", state)


## The switches, in this client only.
func _switch(on: bool) -> void:
	var shared: Dictionary = net.get(&"_shared")
	var features: Dictionary = (shared["features"] as Dictionary).duplicate()
	for key: String in SWITCHES:
		features[key] = on or key == "gangs"
	shared["features"] = features


# ------------------------------------------------------------------ helpers

## The window's buttons: {text: button}.
func _buttons(view: Object) -> Dictionary:
	var out := {}
	var box := view.get(&"_box") as Node
	if box == null:
		return out
	for btn: Node in box.find_children("*", "Button", true, false):
		if not btn.is_queued_for_deletion() and (btn as Button).text != "":
			out[(btn as Button).text] = btn
	return out


## Visible, with a size, on the screen.
func _look(c: Control, what: String, bad: Array[String]) -> void:
	if c == null or not c.is_visible_in_tree():
		bad.append("%s is not visible" % what)
		return
	var rect := c.get_global_rect()
	if rect.size.x < 20.0 or rect.size.y < 12.0:
		bad.append("%s has the size %s" % [what, rect.size])
	if not c.get_viewport_rect().grow(1.0).encloses(rect):
		bad.append("%s is off the screen at %s" % [what, rect])


## A button on the phone screen by its title.
func _row(kit: Node, view: Object, text: String) -> Button:
	var entry: Dictionary = kit.call(&"_entry", view)
	if entry.is_empty():
		return null
	for btn: Node in (entry["list"] as Node).find_children("*", "Button", true, false):
		var title := btn.find_child("Title", true, false) as Label
		if title != null and title.text == text and not btn.is_queued_for_deletion():
			return btn as Button
	return null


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
