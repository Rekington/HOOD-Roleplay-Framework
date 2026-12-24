extends Node
## Tester checks for the KASTEL questlines and the Guide (server modules/questlines.gd, views/contacts.gd), run by
## parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Inert for players: it only answers run_check() in a game
## started with --hood-rp-selftest.
##
##   quest_engine    the server's own checks on scratch data (data/questline_checks.gd): every stage of every path is ticked off
##                   by what happened and by nothing else, $1,000 a path once, the two friends rule, the police never see the
##                   Criminal path
##   quest_refused   the real server: a path or a question that is not open is refused, with `questlines` on or off
##   quest_call      the real server: KASTEL called back rings as our own call, picks up, says words and hangs up; a second call
##                   right after is refused. Skipped with the switch off, where the call must be refused too
##   quest_screen    Contacts with made-up threads (no server): the goal, the answers, Call, the rows and the questions are
##                   shown, have a size and are on the screen; Back steps up; no key token is left in the words
##   quest_officer   the same on a police phone: only the Desk Sergeant is there, nothing of KASTEL, the Guide or the firmware
##   quest_migrated  the server's own checks on a character saved before v0.3.1 (data/questline_checks.gd _migrated and the
##                   three after it): an old Entrepreneur step "1" with the first hours on starts the first hours, shows the
##                   right stage and pay after load and after each thing the player does, picks Enterprise again where the
##                   player's flat and cables already count, pays no dollar twice and is repaired once; a v0.3.0 save keeps its
##                   stage; cables a saved setup put back count; a save with the new ids waits while the first hours are off.
##                   Also at_once and tour_no_gate: every step is done in the frame the player does it, with a call still
##                   ringing and no word sent, and the tour is open and paid with nobody answering
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["quest_engine", "quest_refused", "quest_call", "quest_screen", "quest_officer", "quest_migrated"]
## The server checks quest_migrated wants, each present and passed (data/questline_checks.gd, modules/questlines.gd _repair_ids).
const MIGRATED := ["migrated_path", "migrated_v030", "setup_cables", "named_while_off", "met_before", "choosing", "at_once", "tour_no_gate"]
const SELFTEST_GAP := 2.1   # the server answers quest_selftest once in 2 s
const SELFTEST_ARG := "--hood-rp-selftest="
const CONTACTS := "hood_rp_contacts"
const WAIT := 8.0
const GAP := 1.3   # longer than the server's own limit on answers
## What the checks overwrite in views/contacts.gd.
const HELD := [&"_kastel", &"_guide", &"_desk", &"_quest_rows", &"_kastel_menu", &"_recent", &"_friends"]

var hood
var net: Node
var _on := false
var _results: Array = []
var _guides: Array = []
var _threads: Array = []
var _calls: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("quest_selftest_result", _keep.bind(_results))
	net.on("quest_guide", _keep.bind(_guides))
	net.on("kastel_thread", _keep.bind(_threads))
	net.on("call_state", _keep.bind(_calls))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _result("skip", "not a selftest run")
	if not net.active:
		return _result("skip", "RP is not active")
	match check:
		"quest_engine":
			return await _check_engine()
		"quest_refused":
			return await _check_refused()
		"quest_call":
			return await _check_call()
		"quest_screen", "quest_officer":
			return await _on_the_phone(check)
		"quest_migrated":
			return await _check_migrated()
	return _result("fail", "no questlines check named " + check)


# ------------------------------------------------------------------ the server

func _check_engine() -> Dictionary:
	var got := await _ask("quest_selftest", {}, _results)
	if got.is_empty():
		return _result("fail", "no quest_selftest_result (old server?)")
	var problems: Array = []
	var names: Array = []
	for r: Variant in got.get("results", []):
		if r is Dictionary:
			names.append(String(r.get("name", "")))
			if not bool(r.get("ok", false)):
				problems.append("%s: %s" % [r.get("name", ""), r.get("detail", "")])
	if names.size() < 30:   # a check that broke off halfway leaves its results out
		problems.append("only %d results" % names.size())
	return _verdict(problems, "server checks passed: " + ", ".join(PackedStringArray(names)), got)


func _check_migrated() -> Dictionary:
	await _wait(SELFTEST_GAP)
	var got := await _ask("quest_selftest", {}, _results)
	if got.is_empty():
		return _result("fail", "no quest_selftest_result (old server?)")
	var problems: Array = []
	var seen := {}
	for r: Variant in got.get("results", []):
		if r is Dictionary and MIGRATED.has(String((r as Dictionary).get("name", ""))):
			seen[String(r["name"])] = true
			if not bool((r as Dictionary).get("ok", false)):
				problems.append("%s: %s" % [r["name"], r.get("detail", "")])
	for want: String in MIGRATED:
		if not seen.has(want):
			problems.append("no result for " + want + " (old server?)")
	return _verdict(problems, "saves from before v0.3.1: " + ", ".join(PackedStringArray(MIGRATED)), got)


func _check_refused() -> Dictionary:
	var problems: Array = []
	var first := await _ask("quest_guide", {}, _guides)
	if first.is_empty():
		return _result("fail", "no answer to quest_guide (old server?)")
	if net.feature_on("questlines") != bool(first.get("ok", false)):
		problems.append("questlines is %s and the Guide's thread says %s" % [net.feature_on("questlines"), first])
	if not bool(first.get("ok", false)) and String(first.get("reason", "")) == "":
		problems.append("refused without a reason")
	await _wait(GAP)
	var asked := await _ask("quest_guide_reply", {"option": "hint:police:9:nothing"}, _guides)
	if bool(asked.get("ok", true)):
		problems.append("a made up question was not refused")
	if net.feature_on("kastel_network"):
		await _wait(GAP)
		for option: String in ["path:pick:nothing", "path:down:criminal"]:
			var refused := await _ask("kastel_reply", {"option": option}, _threads)
			if bool(refused.get("ok", true)):
				problems.append("'%s' was not refused" % option)
			await _wait(GAP)
	return _verdict(problems, "made up paths and questions are refused (%s)" % String(first.get("reason", "")), first)


## Every call_state until `last` comes or `seconds` are over, from entry `from` on.
func _until_state(from: int, last: Array, seconds: float) -> Dictionary:
	var left := seconds
	while left > 0.0:
		for i in range(from, _calls.size()):
			if last.has(String((_calls[i] as Dictionary).get("state", ""))):
				return _calls[i]
		await _wait(0.1)
		left -= 0.1
	return {}


func _check_call() -> Dictionary:
	var n := _calls.size()
	net.request("call_dial", {"to": "KASTEL"})
	var first := await _until_state(n, ["ringing", "refused"], WAIT)
	if not net.feature_on("questlines") or not net.feature_on("kastel_network"):
		if String(first.get("state", "")) != "refused":
			return _result("fail", "with the switch off the network took a call: %s" % first, first)
		return _result("skip", "questlines is off: the call is refused (%s)" % first.get("text", ""))
	var problems: Array = []
	if String(first.get("state", "")) != "ringing" or String(first.get("role", "")) != "caller" or String(first.get("with", "")) != "KASTEL":
		return _result("fail", "it does not ring: %s" % first, first)
	var live := await _until_state(n, ["live"], WAIT)
	if String(live.get("say", "")) == "" or bool(live.get("routed", false)):
		problems.append("it picks up wrong: %s" % live)
	var over := await _until_state(n, ["ended"], 30.0)
	if String(over.get("code", "")) != "guide":
		problems.append("it did not hang up by itself: %s" % over)
	await _wait(GAP)
	n = _calls.size()
	net.request("call_dial", {"to": "KASTEL"})
	var again := await _until_state(n, ["ringing", "refused"], WAIT)
	if String(again.get("state", "")) != "refused":
		problems.append("a second call right after is not refused: %s" % again)
		net.request("call_hangup", {"id": int(again.get("id", 0))})
	return _verdict(problems, "rang, said \"%s\" and hung up" % String(live.get("say", "")).left(50), live)


# ------------------------------------------------------------------ the screens, on made-up threads

func _on_the_phone(check: String) -> Dictionary:
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	var view := _meta(&"hood_rp_contacts")
	var layout := _meta(&"hood_rp_phone")
	if phone == null or view == null or layout == null:
		return _result("fail", "no built phone, or views/phone_layout.gd or contacts.gd is not running")
	var shared: Variant = net.get(&"_shared")
	if not shared is Dictionary or not (shared as Dictionary).get("features") is Dictionary:
		return _result("skip", "the switch can't be set in this client")
	var opened := not bool(phone.get(&"is_open"))
	if opened:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(phone.get(&"is_open")):
		return _result("skip", "the phone does not open (no phone carried?)")
	var features: Dictionary = (shared as Dictionary)["features"]
	var police := bool(layout.get(&"_police_phone"))
	var held := {}
	for key: StringName in HELD:
		var value: Variant = view.get(key)
		held[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	layout.call(&"clear_came_from")
	layout.call(&"open_app", phone, CONTACTS)
	await _wait(1.5)   # opening the app asks the real server: its answers first, then ours
	var problems: Array = []
	if check == "quest_screen":
		layout.call(&"set_police_phone", false)
		await _walk(phone as Node, view, problems)
	else:
		await _walk_officer(phone as Node, view, layout, problems)
	net.get(&"_shared")["features"] = features
	layout.call(&"set_police_phone", police)
	for key: StringName in held:
		view.set(key, held[key])
	view.set(&"_mode", "home")
	view.call(&"_refresh")
	layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	if opened:
		UIManager.close(&"phone")
	return _verdict(problems, "every row, goal, answer and question is on the screen, Back goes one at a time" if check == "quest_screen"
		else "an officer has the Desk Sergeant and nothing of the network", {})


func _walk(root: Node, view: Object, problems: Array) -> void:
	_switch(false)
	if _rows(view).has("guide") or _rows(view).has("desk"):
		problems.append("the Guide's or the Desk Sergeant's row shows with the switch off")
	_switch(true)
	_fill(view)
	view.set(&"_quest_rows", {"desk": false, "call": false})
	if _rows(view).has("desk"):
		problems.append("the Desk Sergeant's row shows to somebody who has not got him")
	_fill(view)
	view.call(&"_go", "home")
	await _wait(0.3)
	await _pressable(_button(root, hood.t("The Guide")), problems, "the Guide's row")
	await _pressable(_button(root, hood.t("The Desk Sergeant")), problems, "the Desk Sergeant's row")
	view.call(&"_go", "kastel")
	await _wait(0.4)
	_fill(view)   # the server's own answer to the rows may have come in between
	view.call(&"_refresh", true)
	await _wait(0.2)
	await _pressable(_named(root, "QuestGoal_criminal"), problems, "the goal")
	await _pressable(_named(root, "QuestFirst"), problems, "why the others wait")
	await _pressable(_named(root, "KastelSettings"), problems, "KastelSettings")
	var calls := _meta(&"hood_rp_calls")
	if calls != null and bool(calls.call(&"available")):
		await _pressable(_named(root, "KastelCall"), problems, "Call")
		view.set(&"_quest_rows", {"desk": true, "call": false})
		view.call(&"_refresh", true)
		await _wait(0.2)
		if _named(root, "KastelCall") != null:
			problems.append("Call shows with nothing left to hear")
	await _pressable(_button(root, _long_pick()), problems, "an answer")
	_no_tokens(root, problems)
	view.call(&"_kastel_open_menu", "set")
	await _wait(0.3)
	await _pressable(_button(root, hood.t("Texts only, please")), problems, "the calls setting")
	view.call(&"_on_back", null, null)
	if String(view.get(&"_mode")) != "kastel" or String(view.get(&"_kastel_menu")) != "":
		problems.append("Back from the calls setting does not show the thread")
	view.call(&"_on_back", null, null)
	if String(view.get(&"_mode")) != "home":
		problems.append("Back from the thread does not show Contacts")
	view.call(&"_go", "desk")
	await _wait(0.4)
	await _pressable(_named(root, "QuestGoal_police"), problems, "the goal in the Desk Sergeant's thread")
	await _pressable(_named(root, "KastelSettings"), problems, "the Desk Sergeant's calls setting")
	if _named(root, "KastelCall") != null:
		problems.append("the Desk Sergeant can be called")
	view.call(&"_go", "guide")
	await _wait(0.4)
	await _pressable(_named(root, "QuestGoal_criminal"), problems, "the goal in the Guide's thread")
	if _named(root, "KastelCall") != null:
		problems.append("the Guide can be called")
	await _pressable(_named(root, "KastelAsk"), problems, "Ask a question")
	_no_tokens(root, problems)
	view.call(&"_kastel_open_menu", "ask")
	await _wait(0.3)
	await _pressable(_button(root, hood.t("The Price of Equipment")), problems, "a group of questions")
	view.call(&"_kastel_open_menu", "ask:criminal")
	await _wait(0.3)
	await _pressable(_button(root, hood.t("How do I use the radio?")), problems, "a question")
	for want: Array in [["ask", "guide"], ["", "guide"], ["", "home"]]:
		view.call(&"_on_back", null, null)
		if String(view.get(&"_kastel_menu")) != want[0] or String(view.get(&"_mode")) != want[1]:
			problems.append("Back shows '%s' '%s', want %s" % [view.get(&"_mode"), view.get(&"_kastel_menu"), want])


func _walk_officer(root: Node, view: Object, layout: Object, problems: Array) -> void:
	layout.call(&"set_police_phone", true)
	_switch(false)
	var without := _rows(view)
	_switch(true)
	_fill(view)
	var with := _rows(view)
	if without.has("kastel") or without.has("guide") or without.has("desk"):
		problems.append("with the switch off an officer sees %s" % [without])
	for bad: String in ["kastel", "guide", "firmware", "gang", "directory"]:
		if with.has(bad):
			problems.append("an officer's Contacts shows %s" % bad)
	if not with.has("desk"):
		problems.append("an officer's Contacts has no Desk Sergeant")
	for mode: String in ["kastel", "guide", "firmware", "gang"]:
		view.call(&"_go", mode)
		await _wait(0.2)
		if String(view.get(&"_mode")) == mode:
			problems.append("a police phone opens %s" % mode)
	view.call(&"_go", "desk")
	await _wait(0.4)
	if String(view.get(&"_mode")) != "desk":
		problems.append("the Desk Sergeant's screen does not open")
	await _pressable(_named(root, "QuestGoal_police"), problems, "the goal on an officer's phone")
	await _pressable(_named(root, "KastelAsk"), problems, "Ask a question")


func _fill(view: Object) -> void:
	var duty: Array = [
		{"path": "police", "title": "Police", "label": "join the police, go on duty, get your gear, talk on the radio",
			"n": 1, "of": 5, "pay": 100}]
	var goals: Array = [
		{"path": "criminal", "title": "Criminal", "label": "get a printer, a miner or a gun without papers home",
			"n": 3, "of": 6, "pay": 100}]
	var msgs: Array = [{"mine": false, "body": "Hold {key:radio_ptt} and talk. {key:radio_menu} opens the radio, if you want another channel.", "gt": 999999},
		{"mine": true, "body": "How do I use the radio?", "gt": 999999}]
	view.set(&"_kastel", {"ok": true, "owner": true, "unread": 2, "done": true, "msgs": msgs, "goal": {}, "goals": goals, "topics": [],
		"first": "Finish the one you're on first.",
		"options": [{"id": "path:pick:entrepreneur", "label": _long_pick()}],
		"settings": [{"id": "path:quiet:", "label": "Texts only, please"}]})
	view.set(&"_guide", {"ok": true, "owner": true, "unread": 1, "done": true, "msgs": msgs, "goal": {}, "goals": goals, "options": [],
		"settings": [], "topics": [{"id": "criminal", "label": "The Price of Equipment", "asks": [{"id": "hint:criminal:2:home",
			"label": "How do I use the radio?"}]}]})
	view.set(&"_desk", {"ok": true, "owner": true, "unread": 1, "done": true, "msgs": msgs, "goal": {}, "goals": duty, "options": [],
		"settings": [{"id": "path:quiet:", "label": "Texts only, please"}], "topics": [{"id": "police", "label": "A Provisional Authority",
		"asks": [{"id": "hint:police:0:radio", "label": "How do I use the radio?"}]}]})
	view.set(&"_quest_rows", {"desk": true, "call": true})


func _long_pick() -> String:
	return "Tell me about the others."


func _switch(on: bool) -> void:
	var shared: Dictionary = net.get(&"_shared")
	var features: Dictionary = (shared["features"] as Dictionary).duplicate()
	for feature: String in ["kastel_network", "messages", "gangs"]:
		features[feature] = true
	features["questlines"] = on
	shared["features"] = features


func _rows(view: Object) -> Array:
	var out: Array = []
	for row: Dictionary in view.call(&"_home_entries"):
		out.append(String(row["id"]))
	return out


func _no_tokens(root: Node, problems: Array) -> void:
	for l: Node in root.find_children("*", "Label", true, false):
		if (l as Label).is_visible_in_tree() and (l as Label).text.contains("{key:"):
			problems.append("a key token shows: " + (l as Label).text.left(60))


# ------------------------------------------------------------------ helpers

func _meta(key: StringName) -> Object:
	var found: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return found if found is Object and is_instance_valid(found) else null


func _keep(data: Variant, into: Array) -> void:
	if data is Dictionary:
		into.append((data as Dictionary).duplicate(true))


func _ask(channel: String, data: Dictionary, answers: Array) -> Dictionary:
	var n := answers.size()
	if not net.request(channel, data):
		return {}
	var left := WAIT
	while answers.size() <= n and left > 0.0:
		await _wait(0.1)
		left -= 0.1
	return answers[n] if answers.size() > n else {}


func _named(root: Node, node_name: String) -> Control:
	for n: Node in root.find_children(node_name, "Control", true, false):
		if (n as Control).is_visible_in_tree() and not n.is_queued_for_deletion():
			return n as Control
	return null


func _button(root: Node, text: String) -> Control:
	for n: Node in root.find_children("*", "Button", true, false):
		if not (n as Button).is_visible_in_tree() or n.is_queued_for_deletion():
			continue
		if (n as Button).text == text:
			return n as Control
		for l: Node in n.find_children("Title", "Label", true, false):
			if (l as Label).text == text:
				return n as Control
	return null


## Shown, with a size, and on the screen once its list is scrolled to it.
func _pressable(control: Control, problems: Array, what: String) -> void:
	if control == null:
		problems.append("%s is missing" % what)
		return
	var at: Node = control.get_parent()
	while at != null and not at is ScrollContainer:
		at = at.get_parent()
	if at is ScrollContainer:
		(at as ScrollContainer).ensure_control_visible(control)
		await get_tree().process_frame
		await get_tree().process_frame
	if not is_instance_valid(control) or not control.is_visible_in_tree():
		problems.append("%s is hidden" % what)
	elif control.size.x < 40.0 or control.size.y < 16.0:
		problems.append("%s is %s big" % [what, control.size])
	elif not control.get_viewport_rect().intersects(control.get_global_rect()):
		problems.append("%s is off the screen" % what)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _verdict(problems: Array, good: String, data: Variant) -> Dictionary:
	if not problems.is_empty():
		return _result("fail", "; ".join(PackedStringArray(problems)), data)
	return _result("pass", good, data)


func _result(status: String, detail: String, data: Variant = {}) -> Dictionary:
	return {"status": status, "detail": detail, "data": data}
