extends Node
## Tester checks for gang pacts, the temporary boss and gang history (J34, J30, J92: server modules/gang_diplomacy.gd,
## views/gang_deals.gd), run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/gangs.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The switches are off by default, so the screens are drawn with them switched on in this client only, from made-up
## answers, and put back after. Nothing that sends a deal gets its YES.
##
## Checks (CHECKS, normal mode, in game with RP on):
##   gangdeals_engine   gang_deals_selftest: the server's checks on scratch gangs (SERVER_CHECKS), also with the switches off.
##   gangdeals_screens  every Rivals and History screen with the longest names the server allows: header, rows, buttons, no
##                      cut text, Back one screen at a time; breaking a pact asks ARE YOU SURE? on a screen of its own.
##   gangdeals_hidden   switches off, a police phone and somebody else's phone show none of it; a member gets no deal
##                      buttons and a temporary boss no button to break a pact.
##   gangdeals_refused  the real server refuses the tester, who is in no gang: no list, no history, no deal.

const CHECKS := ["gangdeals_engine", "gangdeals_screens", "gangdeals_hidden", "gangdeals_refused"]
const SERVER_CHECKS := ["deals_intro_says_nothing", "deals_intro_only_boss", "deals_intro_limits", "deals_intro_no_is_silent",
	"deals_meet", "deals_intro_expires", "deals_not_in_touch", "deals_offer", "deals_refused_then_rest", "deals_offer_expires",
	"deals_allied_7_days", "deals_truce_7_days", "deals_break_marks", "deals_break_24_hours", "deals_cancel_marked_free", "deals_partner_turf",
	"deals_war_one_peace_both", "deals_disbanded",
	"harbour_starts_neutral", "harbour_real_boss_only", "harbour_war_declared", "harbour_war_for_good", "harbour_war_joined",
	"harbour_war_disbanded", "lead_offline_keeps", "lead_rank_order", "lead_limits",
	"lead_nobody_left", "lead_release", "history_rows", "history_private", "history_cap_restart", "history_gone_with_gang"]
const SELFTEST_ARG := "--hood-rp-selftest="
const CONTACTS := "hood_rp_contacts"
const ANSWER_WAIT := 6.0
const NAME24 := "WWWWWWWWWWWWWWWWWWWWWWWW"
const NICK20 := "WWWWWWWWWWWWWWWWWWWW"
const NUMBER := "555-0142"
const SWITCHES := ["gangs", "gang_pacts", "gang_history"]
const CONTACTS_STATE := [&"_gang", &"_people", &"_recent", &"_recent_asked", &"_recent_reason", &"_friends", &"_kastel",
	&"_firmware", &"_directory", &"_file", &"_file_from", &"_confirm", &"_status"]
const DEALS_STATE := [&"_state", &"_log", &"_gang_id", &"_rival", &"_status_in", &"_group"]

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
	for channel: String in ["gang_deals", "gang_deals_result", "gang_log", "gang_deals_selftest_result"]:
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
	if check == "gangdeals_engine":
		return await _check_engine()
	if check == "gangdeals_refused":
		return await _check_refused()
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
	var held := [_hold(view, CONTACTS_STATE), _hold(deals, DEALS_STATE)]
	var features: Dictionary = (shared as Dictionary)["features"]
	_switch(true)
	# parts/selftest_contactsapp.gd has the made-up Contacts data and the look at a screen; its own copy, never set up
	var kit: Node = (load((get_script() as Script).resource_path.get_base_dir().path_join("selftest_contactsapp.gd")) as GDScript).new()
	layout.call(&"clear_came_from")
	layout.call(&"open_app", phone, CONTACTS)
	await _wait(1.5)   # opening the app asks the real server: its answers first, then ours
	var bad: Array[String] = []
	var detail := ""
	if check == "gangdeals_screens":
		detail = await _walk_screens(view, deals, phone, kit, bad)
	else:
		detail = await _walk_hidden(view, deals, layout, kit, bad)
	kit.free()
	(net.get(&"_shared") as Dictionary)["features"] = features
	_give_back(view, held[0])
	_give_back(deals, held[1])
	view.set(&"_mode", "home")
	view.call(&"_refresh")
	layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return _fail("; ".join(PackedStringArray(bad.slice(0, 12)))) if not bad.is_empty() else _pass(detail)


# ------------------------------------------------------------------ checks

func _check_engine() -> Dictionary:
	var got := await _ask("gang_deals_selftest", {}, "gang_deals_selftest_result")
	if got.is_empty():
		return _fail("no gang_deals_selftest_result (old server?)")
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
	var state := await _ask("gang_deals", {"op": "state"}, "gang_deals")
	if state.is_empty() or bool(state.get("ok", true)) or state.has("gangs"):
		bad.append("the list answers %s" % str(state))
	var history := await _ask("gang_log", {}, "gang_log")
	if history.is_empty() or bool(history.get("ok", true)) or not (history.get("rows", [1]) as Array).is_empty():
		bad.append("the history answers %s" % str(history))
	for op: String in ["introduce", "break"]:
		await _wait(1.2)
		var deal := await _ask("gang_deals", {"op": op, "gang": "g1", "to": NUMBER, "sure": true}, "gang_deals_result")
		if deal.is_empty() or bool(deal.get("ok", true)):
			bad.append("%s answers %s" % [op, str(deal)])
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)))
	return _pass("refused: %s" % String(state.get("reason", "")))


func _walk_screens(view: Object, deals: Object, phone: Object, kit: Node, bad: Array[String]) -> String:
	var walked: Array = []
	var few := _made_up(6)
	var many := _made_up(14)
	# [mode, the state, what to set on the view before it, the modes Back goes through]
	var walks := [["gang", many, {}, ["home"]], ["rivals", few, {}, ["gang"]], ["rivals", many, {}, ["gang"]],
		["rivals_in", many, {&"_status_in": "war"}, ["rivals", "gang"]], ["rival_ask", few, {&"_rival": "ask0"}, ["rivals"]],
		["rival_harbour", few, {}, ["rivals", "gang"]], ["rival_harbour", many, {}, ["rivals"]],
		["gang_log", many, {}, ["gang"]], ["gang_log_in", many, {&"_group": "deals"}, ["gang_log", "gang"]],
		["gang_log_in", many, {&"_group": "turf"}, ["gang_log"]]]
	for i in 8:
		walks.append(["rival", many, {&"_rival": "g%d" % i, &"_status_in": "war"}, ["rivals_in"]])
		walks.append(["rival", few, {&"_rival": "g%d" % mini(i, 5), &"_status_in": ""}, ["rivals"]])
	for walk: Array in walks:
		_set_up(view, deals, kit, walk[1])
		for key: StringName in walk[2]:
			deals.set(key, (walk[2] as Dictionary)[key])
		view.call(&"_go", walk[0])
		await _frames(4)
		kit.call(&"_look", view, walk[0], bad, walked)
		for want: String in walk[3]:
			phone.call(&"_back_step")
			await _frames(4)
			kit.call(&"_look", view, want, bad, walked)
	# a number's file, for whoever leads
	_set_up(view, deals, kit, few)
	view.set(&"_file", {"with": "555-0199", "name": NAME24, "saved": true})
	view.set(&"_file_from", "friends")
	view.call(&"_go", "number")
	await _frames(4)
	kit.call(&"_look", view, "number", bad, walked)
	if _button(kit, view, "Introduce your gang") == null:
		bad.append("a number's file has no Introduce your gang")
	# one tap never breaks a pact or starts a war: it opens the question
	for pick: Array in [["g1", "Break the pact"], ["g3", "Declare war"], ["g0", "Offer peace"], ["", "Declare war"]]:
		_set_up(view, deals, kit, few)
		var mode := "rival" if pick[0] != "" else "rival_harbour"
		deals.set(&"_rival", pick[0])
		view.call(&"_go", mode)
		await _frames(3)
		var btn := _button(kit, view, pick[1])
		if btn == null:
			bad.append("no button '%s'" % pick[1])
			continue
		btn.pressed.emit()
		await _frames(4)
		kit.call(&"_look", view, "sure", bad, walked)
		if _button(kit, view, "YES") == null or _button(kit, view, "NO") == null:
			bad.append("'%s' has no YES and NO" % pick[1])
		phone.call(&"_back_step")
		await _frames(3)
		if String(view.get(&"_mode")) != mode:
			bad.append("Back from the question of '%s' shows '%s'" % [pick[1], view.get(&"_mode")])
	return "%d screens whole, Back goes one at a time, breaking a pact asks first" % walked.size()


func _walk_hidden(view: Object, deals: Object, layout: Object, kit: Node, bad: Array[String]) -> String:
	var few := _made_up(6)
	# a member who doesn't lead
	var member: Dictionary = few.duplicate(true)
	member["deal"] = false
	member["break"] = false
	for i in 6:
		_set_up(view, deals, kit, member)
		deals.set(&"_rival", "g%d" % i)
		view.call(&"_go", "rival")
		await _frames(3)
		if not _buttons(kit, view).is_empty():
			bad.append("a member who doesn't lead gets buttons: %s" % str(_buttons(kit, view).keys()))
	# the Harbour Boys: only the real boss may, at war nobody has a button, an older server or the switch off shows no row
	for harbour: Dictionary in [{"war": false, "may": false}, {"war": true, "may": false}, {}]:
		var state: Dictionary = few.duplicate(true)
		state["harbour"] = harbour
		if harbour.is_empty():
			state.erase("harbour")
		_set_up(view, deals, kit, state)
		view.call(&"_go", "rivals")
		await _frames(3)
		if (_button(kit, view, "Harbour Boys") == null) != harbour.is_empty():
			bad.append("Rivals with %s: the Harbour Boys row is wrong" % str(harbour))
		view.call(&"_go", "rival_harbour")
		await _frames(3)
		if String(view.get(&"_mode")) != ("rivals" if harbour.is_empty() else "rival_harbour"):
			bad.append("the Harbour Boys with %s show '%s'" % [str(harbour), view.get(&"_mode")])
		elif not harbour.is_empty() and _button(kit, view, "Declare war") != null:
			bad.append("the Harbour Boys with %s have a button" % str(harbour))
	# a temporary boss
	var temp: Dictionary = few.duplicate(true)
	temp["break"] = false
	_set_up(view, deals, kit, temp)
	deals.set(&"_rival", "g1")
	view.call(&"_go", "rival")
	await _frames(3)
	if _button(kit, view, "Break the pact") != null:
		bad.append("a temporary boss gets Break the pact")
	# switched off
	_set_up(view, deals, kit, few)
	_switch(false)
	view.call(&"_go", "gang")
	await _frames(3)
	for title: String in ["Rivals", "History"]:
		if _button(kit, view, title) != null:
			bad.append("switched off, the gang screen has %s" % title)
	view.call(&"_go", "rivals")
	await _frames(3)
	if String(view.get(&"_mode")) != "gang":
		bad.append("switched off, Rivals still opens")
	_switch(true)
	# somebody else's phone
	_set_up(view, deals, kit, few)
	(view.get(&"_gang") as Dictionary)["seized"] = true
	for mode: String in ["rivals", "gang_log"]:
		view.call(&"_go", mode)
		await _frames(3)
		if String(view.get(&"_mode")) != "gang" or _button(kit, view, "Rivals") != null or _button(kit, view, "History") != null:
			bad.append("somebody else's phone shows %s" % mode)
	# a police phone
	var was := bool(layout.get(&"_police_phone"))
	layout.call(&"set_police_phone", true)
	await _frames(3)
	for mode: String in (deals.get_script() as Script).get_script_constant_map()["MODES"]:
		_set_up(view, deals, kit, few)
		view.call(&"_go", mode)
		await _frames(2)
		if String(view.get(&"_mode")) != "home":
			bad.append("a police phone opens %s" % mode)
	layout.call(&"set_police_phone", was)
	await _frames(3)
	return "nothing with the switches off, on a police phone or on somebody else's; only the real boss can break a pact"


# ------------------------------------------------------------------ made-up data

## `count` gangs: at war, non-aggression, allied and marked, neutral, then with offers both ways, over and over.
func _made_up(count: int) -> Dictionary:
	var kinds := [["war", {}], ["truce", {}], ["allied", {}], ["neutral", {}],
		["neutral", {"mine": false, "kind": "truce", "left": 86400}], ["war", {"mine": false, "kind": "peace", "left": 86400}],
		["neutral", {"mine": true, "kind": "allied", "left": 86400}], ["war", {"mine": true, "kind": "peace", "left": 60}]]
	var gangs: Array = []
	for i in count:
		var kind: Array = kinds[i % kinds.size()]
		gangs.append({"id": "g%d" % i, "name": NAME24, "status": kind[0], "left": 604799, "offer": kind[1],
			"marked_left": 604799 if i % 8 == 2 else 0})
	var asks: Array = []
	var sent: Array = []
	for i in 5:
		asks.append({"gang": "ask%d" % i, "name": NAME24, "left": 86399})
		sent.append({"number": "555-014%d" % i, "left": 86399})
	return {"ok": true, "reason": "", "deal": true, "break": true, "blocked_left": 0 if count <= 6 else 86399,
		"gangs": gangs, "asks": asks, "sent": sent, "harbour": {"war": count > 6, "may": count <= 6}}


func _set_up(view: Object, deals: Object, kit: Node, state: Dictionary) -> void:
	kit.call(&"_fill_contacts", view)
	(view.get(&"_gang") as Dictionary)["acting"] = {"name": NICK20, "me": true}
	deals.set(&"_state", state.duplicate(true))
	var rows: Array = []
	for i in 60:
		rows.append({"ago": i * 40000, "group": ["people", "jail", "deals", "turf"][i % 4], "text": [NICK20 + " was removed",
			"%s leads while %s is in jail" % [NICK20, NICK20],
			"%s cancelled the non-aggression pact with %s, marked traitorous" % [NICK20, NAME24], "Took the docks"][i % 4]})
	deals.set(&"_log", {"ok": true, "reason": "", "rows": rows})


## The three switches, in this client only.
func _switch(on: bool) -> void:
	var shared: Dictionary = net.get(&"_shared")
	var features: Dictionary = (shared["features"] as Dictionary).duplicate()
	for key: String in SWITCHES:
		features[key] = on or key == "gangs"
	shared["features"] = features


# ------------------------------------------------------------------ helpers

## The buttons on the screen that shows: {title: button}.
func _buttons(kit: Node, view: Object) -> Dictionary:
	var out := {}
	var entry: Dictionary = kit.call(&"_entry", view)
	if entry.is_empty():
		return out
	for btn: Node in (entry["list"] as Node).find_children("*", "Button", true, false):
		var title := btn.find_child("Title", true, false) as Label
		if title != null and not btn.is_queued_for_deletion():
			out[title.text] = btn
	return out


func _button(kit: Node, view: Object, text: String) -> Button:
	return _buttons(kit, view).get(text) as Button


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
