extends Node
## Tester checks for police investigations (J39), run by parts/selftest.gd. Copyright (c) 2026 Rekington.
## Docs: docs/investigations.md "Checks".
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Works with the `investigations` switch off too: the server's checks run on scratch data, the screens on made up answers.
##
## Checks (CHECKS):
##   invest_server  investigations_selftest: the server's own checks all pass (SERVER_CHECKS), among them that no message
##                  holds who did it, and that the right name gets the same answers as the wrong one.
##   invest_ask     the witness's window: the words, YES and NO are there, have a size and are on the screen.
##   invest_bar     the line and bar of a step: shows, has a size, is on the screen, fills up, goes.
##   invest_walk    (officer mode, on duty) every screen of views/investigations.gd in the Police app shows with its main
##                  controls, nothing is wider than the screen or cut, and Back goes one screen back. Uses the ruler of
##                  parts/selftest_phone_police.gd (_fits). No action is tapped.
##   invest_spots   who is told what about a spot: an officer collects, who left it is told and clears, a passer-by is
##                  told nothing but INTERACT offers it. Nothing is sent.
##   invest_leave   the window to leave something at a scene: every thing, its button and "clean it up" are on the screen.
##                  Nothing is pressed.

const CHECKS := ["invest_server", "invest_ask", "invest_bar", "invest_walk", "invest_spots", "invest_leave"]
const SERVER_CHECKS := ["invest_rules", "invest_custody", "invest_limits", "invest_statements", "invest_warrants",
	"invest_expiry", "invest_restart", "invest_sources", "invest_counterplay", "invest_cid", "invest_bad_police",
	"invest_planted", "invest_planted_gun", "invest_planted_police",
	"invest_no_culprit", "invest_no_hint", "invest_guard"]
const SELFTEST_ARG := "--hood-rp-selftest="
const POLICE_APP := "hood_rp_police"
const ASK_WINDOW := &"hood_rp_invest_ask"
const LEAVE_WINDOW := &"hood_rp_invest_leave"
const WAIT := 30.0
const LONG := "Paint on a knocked lamp, from a dark green delivery van"
const NAME := "Maximilian Featherstonehaugh of Brookhatten"
## The views' vars the walk fills in, and puts back.
const VIEW_VARS := ["_list", "_file", "_file_id", "_part", "_piece", "_piece_back", "_people", "_form", "_text", "_text_mode", "_sign",
	"_sure", "_sure_ms", "test_on"]
const POLICE_VARS := ["_state", "_state_ms", "_mode", "_status", "_group", "_section_id"]

var hood
var net: Node
var _on := false
var _engine: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("investigations_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if check == "invest_server":
		return await _check_server()
	var view := _meta(&"hood_rp_investigations_view")
	if view == null:
		return _fail("views/investigations.gd is not running")
	match check:
		"invest_ask":
			return await _check_ask(view)
		"invest_bar":
			return await _check_bar(view)
		"invest_walk":
			return await _check_walk(view)
		"invest_spots":
			return _check_spots(view)
		"invest_leave":
			return await _check_leave(view)
	return _fail("no check named %s" % check)


func _check_server() -> Dictionary:
	var from := _engine.size()
	net.request("investigations_selftest", {})
	var end := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while _engine.size() <= from and Time.get_ticks_msec() < end:
		await get_tree().create_timer(0.25).timeout
	if _engine.size() <= from:
		return _fail("no investigations_selftest_result within %.0f s (server without modules/investigations.gd?)" % WAIT)
	var d: Dictionary = _engine.back()
	var names: Array = []
	var bad := PackedStringArray()
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			names.append(String((r as Dictionary).get("name", "")))
			if not bool((r as Dictionary).get("ok", false)):
				bad.append("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")])
	for want: String in SERVER_CHECKS:
		if not names.has(want):
			bad.append("the server ran no %s check" % want)
	if not bad.is_empty():
		return _fail("; ".join(bad), d)
	return _pass("server: %s all pass" % ", ".join(PackedStringArray(names)), d)


# ------------------------------------------------------------------ windows

func _check_ask(view: Object) -> Dictionary:
	view.call(&"_on_ask", {"ask": 999999999, "by": NAME, "saw": "Which way they went", "how": "Heard it",
		"text": (LONG + ". ").repeat(3).left(160), "seconds": 20})
	await _wait(0.5)
	var bad: Array[String] = []
	var w: Object = UIManager.find_window(ASK_WINDOW)
	if w == null or not bool(w.get(&"is_open")):
		bad.append("the window does not open")
	else:
		var box := view.get(&"_ask_box") as Control
		var screen := get_viewport().get_visible_rect()
		var buttons := box.find_children("*", "Button", true, false)
		if buttons.size() < 2:
			bad.append("%d buttons, want YES and NO" % buttons.size())
		for c: Node in buttons + box.find_children("Line*", "Label", true, false):
			_on_screen(c as Control, screen, bad)
		if box.find_children("Line*", "Label", true, false).size() != 3:
			bad.append("who asks, what and the words are not all there")
	view.set(&"_ask", {})   # nothing to answer: the server never asked
	hood.ui.close(ASK_WINDOW)
	return _pass("the words, YES and NO are on the screen") if bad.is_empty() else _fail("; ".join(PackedStringArray(bad)))


func _check_leave(view: Object) -> Dictionary:
	var kept: Variant = view.get(&"_leave")
	var things: Array = []
	for i in 4:   # as many as the server offers at once
		things.append({"id": "t%d" % i, "text": "%d: %s" % [i, LONG]})
	view.set(&"_leave", things)
	hood.ui.open(LEAVE_WINDOW)
	await _wait(0.5)
	var bad: Array[String] = []
	var w: Object = UIManager.find_window(LEAVE_WINDOW)
	if w == null or not bool(w.get(&"is_open")):
		bad.append("the window does not open")
	else:
		var box := view.get(&"_leave_box") as Control
		var screen := get_viewport().get_visible_rect()
		var buttons := box.find_children("*", "Button", true, false)
		var lines := box.find_children("Thing*", "Label", true, false)
		if buttons.size() != 5 or lines.size() != 4:
			bad.append("%d buttons for %d things, want 5 for 4" % [buttons.size(), lines.size()])
		for c: Node in buttons + lines:
			_on_screen(c as Control, screen, bad)
	hood.ui.close(LEAVE_WINDOW)
	view.set(&"_leave", kept)
	return _pass("clean up, and a button for each thing, on the screen") if bad.is_empty() else _fail("; ".join(PackedStringArray(bad)))


func _check_bar(view: Object) -> Dictionary:
	var bad: Array[String] = []
	view.call(&"_set_step", {"on": true, "seconds": 2.0, "label": "Collecting evidence"})
	await _wait(0.5)
	var hud := view.get(&"_hud") as Control
	if hud == null or not is_instance_valid(hud):
		bad.append("there is no bar on the HUD")
	else:
		var screen := get_viewport().get_visible_rect()
		var fill := view.get(&"_hud_fill") as Control
		_on_screen(view.get(&"_hud_label") as Control, screen, bad)
		_on_screen(view.get(&"_hud_back") as Control, screen, bad)
		var was := fill.size.x
		await _wait(0.5)
		if fill.size.x <= was:
			bad.append("the bar does not fill (%.0f, then %.0f)" % [was, fill.size.x])
	view.call(&"_set_step", {})
	if hud != null and is_instance_valid(hud) and hud.visible:
		bad.append("the bar stays")
	return _pass("shows, fills and goes") if bad.is_empty() else _fail("; ".join(PackedStringArray(bad)))


func _check_spots(view: Object) -> Dictionary:
	var me := UIManager.local_player as Node3D
	if me == null:
		return _skip("not in the world")
	var kept := {}
	for key: String in ["_spots", "_told", "_reach", "_step", "test_on"]:
		kept[key] = view.get(StringName(key))
	var bad: Array[String] = []
	var at := [me.global_position.x, me.global_position.y, me.global_position.z]
	view.set(&"test_on", true)
	view.set(&"_step", {})
	for row: Array in [["an officer", {}, true], ["who left it", {"clear": true, "yours": true}, true],
			["a passer-by", {"clear": true, "yours": false}, false]]:
		view.set(&"_told", {})
		var spot: Dictionary = {"id": "t", "at": at}
		spot.merge(row[1] as Dictionary)
		view.call(&"_on_near", {"spots": [spot], "reach": 2.5})
		if (view.get(&"_told") as Dictionary).has("t") != bool(row[2]):
			bad.append("%s is told: %s" % [row[0], not bool(row[2])])
		if not bool(view.call(&"_can_collect")):
			bad.append("INTERACT offers %s nothing" % row[0])
		if bool((view.call(&"_spot_here") as Dictionary).get("clear", false)) != (row[1] as Dictionary).has("clear"):
			bad.append("%s would do the other thing" % row[0])
	for key: String in kept:
		view.set(StringName(key), kept[key])
	return _pass("officers collect, others clear, only who left it is told") if bad.is_empty() else _fail("; ".join(PackedStringArray(bad)))


func _on_screen(c: Control, screen: Rect2, bad: Array[String]) -> void:
	if c == null or not c.is_visible_in_tree():
		bad.append("%s is not visible" % (String(c.name) if c != null else "a control"))
	elif c.size.x < 8.0 or c.size.y < 4.0 or not screen.grow(1.0).encloses(c.get_global_rect()):
		bad.append("%s is %s on a screen of %s" % [c.name, c.get_global_rect(), screen.size])


# ------------------------------------------------------------------ the walk

func _check_walk(view: Object) -> Dictionary:
	var police := _meta(&"hood_rp_police_view")
	var ruler: Object = _piece("selftest_phone_police")
	var layout := _meta(&"hood_rp_phone")
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	if police == null or layout == null or phone == null or ruler == null or not ruler.has_method(&"_fits"):
		return _fail("no phone, Police app or selftest_phone_police")
	if not net.feature_on("police"):
		return _skip("the police feature is off")
	var was_open := bool(phone.get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(phone.get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	if layout.has_method(&"clear_came_from"):
		layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	await _wait(0.1)
	layout.call(&"open_app", phone, POLICE_APP)
	await _wait(0.8)
	var kept := {}
	for key: String in VIEW_VARS:
		kept[key] = view.get(StringName(key))
	var kept_police := {}
	for key: String in POLICE_VARS:
		kept_police[key] = police.get(StringName(key))
	var bad: Array[String] = []
	var walked: Array = []
	for on: bool in [false, true]:   # the way in shows only where the system is on
		view.set(&"test_on", on)
		var has: bool = (police.call(&"_database_rows") as Array).any(func(r: Dictionary) -> bool: return String(r.get("id", "")) == "Investigations")
		if has != bool(view.call(&"enabled")):
			bad.append("Investigations in the lookups: %s, switch %s" % [has, view.call(&"enabled")])
	for row: Array in _screens():
		var mode := String(row[0])
		var extra: Dictionary = row[1]
		var what := mode + (" " + String(extra["_part"]) if extra.has("_part") else "")
		walked.append(what)
		var shown := false
		for _try in 5:
			_fake(view, police)
			for key: String in extra:
				view.set(StringName(key), extra[key])
			if extra.has("_part"):
				(view.get(&"_file") as Dictionary).merge({"part": extra["_part"], "rows": _rows_of(String(extra["_part"]))}, true)
			police.set(&"_mode", mode)
			police.call(&"_refresh")
			await _frames(4)
			shown = String(police.get(&"_mode")) == mode and (view.get(&"_list") as Dictionary).has("fake")
			if shown:
				break
		if not shown:
			bad.append("%s: real answers kept replacing the made up ones" % what)
			continue
		ruler.call(&"_fits", police, what, row[2], bad)
		phone.call(&"_back_step")
		if String(police.get(&"_mode")) != String(row[3]):
			bad.append("Back on %s goes to '%s', want '%s'" % [what, police.get(&"_mode"), row[3]])
	for key: String in kept:
		view.set(StringName(key), kept[key])
	for key: String in kept_police:
		police.set(StringName(key), kept_police[key])
	police.call(&"go", "home")
	phone.call(&"show_page", &"menu")
	net.request("police", {"op": "state"})
	if not was_open:
		UIManager.close(&"phone")
	var data := {"walked": walked}
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)), data)
	return _pass("%d screens show, fit and go back one at a time" % walked.size(), data)


## [mode, {view var: value}, texts that must show, the mode after Back].
func _screens() -> Array:
	return [
		["invest", {}, ["Case file 12", "Open a case file", "All case files", "My evidence", "To sign", "Leave CID"], "home"],
		["invest_new", {}, ["Break in", "Shop robbery", "Kidnap", "Heist", "Something else"], "invest"],
		["invest_files", {}, ["Case file 12"], "invest"],
		["invest_held", {}, [LONG, "With you"], "invest"],
		["invest_sign", {}, ["Arrest: " + NAME], "invest"],
		["invest_sign_one", {"_sign": _warrant("waiting")}, ["Asked by", "Sign it", "Refuse it", "Read the case file"], "invest_sign"],
		["invest_file", {}, ["Work on it", "Evidence", "Statements", "Record checks", "People", "Leads", "Notes", "Warrants", "Log"], "invest"],
		["invest_state", {}, ["Close it", "Put it on hold"], "invest_file"],
		["invest_part", {"_part": "evidence"}, [LONG, "Locker"], "invest_file"],
		["invest_part", {"_part": "statements"}, ["Take a statement", NAME], "invest_file"],
		["invest_part", {"_part": "checks"}, ["Check a plate or serial", "Reported stolen"], "invest_file"],
		["invest_part", {"_part": "people"}, ["Add a person", NAME, "Ask the bank about them"], "invest_file"],
		["invest_part", {"_part": "leads"}, ["Add a lead", "Find the car"], "invest_file"],
		["invest_part", {"_part": "notes"}, ["Add a note", "Stories differ"], "invest_file"],
		["invest_part", {"_part": "warrants"}, ["Ask for a warrant", "Take it back", "Separate sources"], "invest_file"],
		["invest_part", {"_part": "log"}, ["Signed a warrant"], "invest_file"],
		["invest_piece", {"_piece_back": "invest_part"}, ["Hand it in", "Write it down", "Lose it", "Compare the prints", "Who had it",
			"Put in the locker", "Leave it at a scene", "Say they had it", "Look closer", "Doesn't fit. It counts for no warrant."], "invest_part"],
		["invest_piece", {"_piece_back": "invest_part", "_piece": _evidence(true).merged({"state": "lost"}, true)},
			["Lost", "Look for it"], "invest_part"],
		["invest_describe", {}, ["Write it down", LONG], "invest_piece"],
		["invest_take", {}, ["Look at it again", "Show it to someone"], "invest_piece"],
		["invest_note", {}, ["Went to the scene", "Note"], "invest_part"],
		["invest_lead", {}, ["Find the car", "Check the gun's serial"], "invest_part"],
		["invest_person", {}, ["Suspect", "Witness"], "invest_part"],
		["invest_check", {}, ["Check the plate", "Check the serial"], "invest_part"],
		["invest_say_who", {}, [NAME, "Look again"], "invest_part"],
		["invest_say", {"_form": {"peer": 0, "name": NAME, "saw": "way", "how": "saw"}},
			["A person", "Which way they went", "Guessing", "Ask them to confirm it"], "invest_say_who"],
		["invest_warrant", {"_form": {"kind": "search", "person": "3", "plate": "", "why": "goods"}},
			["Search", "Arrest", NAME, "Picked", "Ask for it"], "invest_part"],
	]


func _warrant(state: String) -> Dictionary:
	return {"id": "0", "file": "12", "kind": "arrest", "name": NAME, "why": "Illegal goods", "state": state, "by": NAME,
		"signed_by": NAME if state == "approved" else "", "ago": 90000, "left": 170000, "about": "Shooting", "sources": 2, "kinds": 2}


func _rows_of(part: String) -> Array:
	match part:
		"evidence":
			return [_evidence(true), _evidence(false)]
		"statements":
			return [{"id": "0", "who": NAME, "saw": "Which way they went", "how": "Heard it", "text": (LONG + ". ").repeat(2), "by": NAME, "ago": 500,
				"counts": true}]
		"checks":
			return [{"id": "0", "what": "car", "key": "ABC 123", "text": "ABC 123, dark green delivery van", "lines": ["Registered to " + NAME,
				"Reported stolen"], "days": 30, "by": NAME, "ago": 9000}]
		"people":
			return [{"id": "3", "name": NAME, "role": "Suspect", "by": NAME}]
		"leads":
			return [{"text": "Find the car", "by": NAME, "ago": 60}, {"text": "ABC 123 looks like the car at the scene", "by": "", "ago": 60}]
		"notes":
			return [{"kind": "Stories differ", "text": (LONG + ". ").repeat(2), "by": NAME, "ago": 60}]
		"warrants":
			return [_warrant("waiting"), _warrant("approved"), _warrant("refused")]
	return [{"text": "Signed a warrant", "by": NAME, "ago": 60}]


func _evidence(logged: bool) -> Dictionary:
	return {"id": "0", "file": "12", "type": "From the scene", "text": LONG, "where": "Harbour District", "ago": 9000,
		"state": "locker" if logged else "held", "with": "" if logged else NAME, "logged": logged, "prints": true, "look": true, "plant": not logged, "doubt": not logged}


func _fake(view: Object, police: Object) -> void:
	var files: Array = []
	for i in 5:
		files.append({"id": str(12 - i), "kind": "Street robbery", "where": "Harbour District", "state": "open", "ago": 90000 * i, "lead": NAME,
			"mine": i % 2 == 0})
	var held := _evidence(false)
	var piece := held.duplicate()
	piece["custody"] = [{"act": "Collected at the scene", "by": NAME, "why": "", "ago": 9000}, {"act": "Put in the locker", "by": NAME, "why": "",
		"ago": 8000}, {"act": "Taken out", "by": NAME, "why": "Show it to someone", "ago": 100},
		{"act": "Wrote it down again, before it said", "by": NAME, "why": (LONG + ". ").repeat(3).left(160), "ago": 90}]
	view.set(&"test_on", true)
	view.set(&"_list", {"fake": true, "files": files, "working": "12", "held": [held], "to_sign": [_warrant("waiting")], "station": true,
		"cid": true})
	view.set(&"_file_id", "12")
	view.set(&"_part", "evidence")
	view.set(&"_file", {"id": "12", "kind": "Street robbery", "where": "Harbour District", "state": "open", "ago": 90000, "lead": NAME, "mine": true,
		"can_close": true, "working": false, "officers": [NAME, "Cora Copper"], "days": 30, "counts": {"evidence": 12, "statements": 3, "checks": 2,
		"people": 1, "notes": 4, "leads": 2, "warrants": 3}, "grounds": {"sources": 2, "kinds": 2}, "need": {"search": 2, "arrest": 2}, "hours": 48,
		"part": "evidence", "rows": [], "cid": true, "targets": [{"person": "3", "plate": "", "name": NAME}, {"person": "", "plate": "ABC 123",
		"name": "ABC 123, dark green delivery van"}]})
	view.set(&"_piece", piece)
	view.set(&"_people", [{"peer": 0, "name": NAME}])
	view.set(&"_text", LONG + " and more")
	view.set(&"_form", {})
	var state: Dictionary = (police.get(&"_state") as Dictionary).duplicate()
	state.merge({"officer": true, "on_duty": true}, true)
	police.set(&"_state", state)
	police.set(&"_status", "")
	police.set(&"_group", "")


# ------------------------------------------------------------------ helpers

func _piece(title: String) -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	return (views as Dictionary).get(title) if views is Dictionary else null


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
