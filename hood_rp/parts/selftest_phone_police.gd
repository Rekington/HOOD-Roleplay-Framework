extends Node
## Tester checks for the Police app, the police jobs and the EMS pages on the phone kit, and for dispatch mode (J55), run
## by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/police.md "The app's screens".
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The walk draws every screen from made up answers with very long texts and taps no action; the views get their own data
## back after. phonepolice_desk turns the tester's own dispatch mode on and off.
##
## Checks (CHECKS, officer mode, on duty at the bank):
##   phonepolice_walk   every screen of views/police.gd, police_jobs.gd and ems.gd shows, with its main controls; nothing is
##                      wider than the screen, every text is inside its button and whole; the phone's Back goes one screen
##                      back each time.
##   phonepolice_order  home: the duty button is first, the station (car, gear, the bank) last; a citizen sees only their own
##                      rows; Dispatch shows from Sergeant up and not below; a redraw without a change draws nothing.
##   phonepolice_rules  op test_desk: the server's own answers on who may turn dispatch mode on and what ends it.
##   phonepolice_desk   dispatch mode on: police_dispatch is on for everybody and our own call is refused (we are the only
##                      one); off duty: it is off again and a call says nobody is on.

const CHECKS := ["phonepolice_walk", "phonepolice_order", "phonepolice_rules", "phonepolice_desk"]
const SELFTEST_ARG := "--hood-rp-selftest="
const POLICE_APP := "hood_rp_police"
const SCREEN := Vector2(320, 426)
const GAP := 0.5
const LONG := "Report a stolen delivery vehicle to the dispatcher at once"
const NAME := "Maximilian Featherstonehaugh of Brookhatten"
## The views' vars the walk fills in, and puts back.
const POLICE_VARS := ["_state", "_state_ms", "_mode", "_status", "_group", "_section_id", "_nearby", "_found", "_target",
	"_offence", "_roster", "_roster_chief", "_roster_lead", "_roster_rank", "_roster_teams", "_team_max", "_team", "_team_cards", "_picked",
	"_promo", "_warrant_rows", "_radio_rows", "_incident_target", "_incident_text", "_bodycam_key", "_desk_kind",
	"_desk_cards", "_desk_teams", "_list_ms", "_list_why"]
const JOBS_VARS := ["_state", "_order_kind", "_order_cards", "_order_teams"]
const EMS_VARS := ["_state", "_roster"]

var hood
var net: Node
var _on := false
var _states: Array = []      # every police_state, in order
var _results: Array = []     # every police_result, in order
var _tests: Array = []       # every police_test, in order


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	for row: Array in [["police_state", _states], ["police_result", _results], ["police_test", _tests]]:
		var into: Array = row[1]
		net.on(String(row[0]), func(d: Variant) -> void:
			if d is Dictionary:
				into.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active or not net.feature_on("police"):
		return _skip("RP or the police feature is off")
	match check:
		"phonepolice_rules":
			return await _check_rules()
		"phonepolice_desk":
			return await _check_desk()
	var view := _meta(&"hood_rp_police_view")
	var phone := _phone()
	var layout := _meta(&"hood_rp_phone")
	if view == null or phone == null or layout == null or _meta(&"hood_rp_police_jobs_view") == null or _meta(&"hood_rp_ems_view") == null:
		return _fail("no phone window, or the police, police jobs or EMS view is not running")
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
	var kept := _keep()
	var out := {}
	if check == "phonepolice_walk":
		out = await _check_walk(view, phone)
	else:
		out = await _check_order(view)
	_put_back(kept)
	view.call(&"go", "home")
	phone.call(&"show_page", &"menu")
	net.request("police", {"op": "state"})
	if not was_open:
		UIManager.close(&"phone")
	return out


# ------------------------------------------------------------------ the walk

## [mode, {police view var: value}, texts that must show, the mode after Back ("" = not tried)]. Data the rows need is in _fake.
func _screens() -> Array:
	var officer := {"card": "T1", "name": NAME, "rank": "cadet", "rank_name": "Cadet", "eligible": "officer"}
	var team := {"id": "t1", "name": "Nightingale", "members": [officer, officer.duplicate()]}
	return [
		["home", {}, ["Go off duty", "Ticket", "Arrest", "Search", "Incident log", "Warrants", "Missing radios",
			"Dispatch", "Job listings", "Bodycam", "My career", "My tickets", "My record", "Police car", "Department gear", "The bank"], ""],
		["ticket", {}, ["Players near you", NAME], "home"],
		["arrest", {}, ["Players near you", NAME], "home"],
		["search", {}, ["Search the nearest vehicle", NAME], "home"],
		["offence", {"_target": {"peer": 0, "name": NAME}}, [LONG], "ticket"],
		["fine", {"_target": {"peer": 0, "name": NAME}, "_offence": {"id": "x", "name": LONG, "min": 100, "max": 900}},
			[LONG, "Give a ticket of"], "offence"],
		["found", {"_found": {"id": 0, "who": NAME, "rows": [
			{"row": 0, "name": LONG, "count": 12, "where": "Left front pocket", "why": LONG, "can_seize": true},
			{"row": 1, "name": "Bread", "count": 1, "where": "Pocket", "why": "Food", "can_seize": false},
			{"row": 2, "name": "Knife", "count": 1, "where": "Pocket", "why": "Illegal", "seized": true}]}},
			["Seize", "Legal", "Seized"], "home"],
		["incident", {}, ["Nobody, or don't know", "Your incident logs", NAME], "home"],
		["incident_text", {"_incident_target": {"peer": 0, "name": NAME}, "_incident_text": LONG + ". " + LONG}, ["Log it"], "incident"],
		["incident_logs", {}, [LONG], "incident"],
		["warrants", {"_warrant_rows": _many(9, {"offence": LONG, "owed": 123456, "ago": 90000}, "online")},
			["In the city now", "Not in the city"], "home"],
		["warrants", {"_warrant_rows": _many(9, {"offence": LONG, "owed": 123456, "ago": 90000}, "online"), "_group": "In the city now"},
			[NAME, "$123456"], "warrants"],
		["warrants", {"_list_ms": 1 << 40}, ["Asking..."], "home"],   # asked, refused, no answer, none
		["warrants", {"_list_why": "Go on duty first."}, ["Go on duty first."], "home"],
		["warrants", {"_list_ms": 1}, ["Information unavailable."], "home"],
		["warrants", {}, ["No open warrants."], "home"],
		["radios", {"_list_ms": 1}, ["Information unavailable."], "home"],
		["radios", {"_radio_rows": [{"serial": 999999, "kind": "police", "name": NAME, "ago": 7200, "cut": true},
			{"serial": 999998, "kind": "ems", "name": NAME, "ago": 60, "cut": false}]}, ["New radio frequency", "Kill"], "home"],
		["mine", {}, [LONG, "$4321"], "home"],
		["section", {"_section_id": "record"}, [LONG], "home"],
		["section", {"_section_id": "bodycam"}, [LONG, "-$750"], "home"],
		["bodycam", {"_bodycam_key": "1700000000|prop"}, ["The fine", "Avoiding it"], "section"],
		["section", {"_section_id": "jobs"}, ["Give orders", "Dispatch calls", "Your fireteam", "Fireteams", "List completed jobs"], "home"],
		["jobs_done", {}, [LONG + " in Midtown"], "section"],
		["orders", {}, ["Which job?", "City patrol"], "section"],
		["orders_pick", {}, ["Send orders (1 of 4)", "Picked"], "orders"],
		["teams", {"_roster_teams": [team]}, ["New fireteam", "Fireteam Nightingale"], "section"],
		["team", {"_team": team}, ["Change members", "Next call sign", "Disband"], "teams"],
		["team_pick", {"_team": team, "_team_cards": ["T1"]}, ["Save (1 of 4)"], "teams"],
		["section", {"_section_id": "career"}, ["Ranks", "Promotions", "Officers", "Wage", "Leave the police"], "home"],
		["ranks", {}, ["Hours on duty", "Sergeant", "Chief"], "section"],
		["roster", {}, ["Cadet", "Sergeant"], "section"],
		["roster", {"_roster_rank": "cadet"}, [NAME], "roster"],
		["promote", {"_picked": officer}, ["Officer", "Captain"], "roster"],
		["promos", {}, [NAME, "Sign"], "section"],
		["promo", {"_promo": {"key": "", "name": NAME, "to_name": "Officer", "can_sign": true}}, ["Approve", "No reason given"], "promos"],
		["section", {"_section_id": "dispatch"}, ["Turn dispatch mode off", NAME, "Send officers", "Done with this caller"], "home"],
		["desk_kind", {}, ["Robbery", "Someone is hurt"], "section"],
		["desk_who", {"_desk_kind": {"id": "robbery", "name": "Robbery"}}, ["Send everyone on duty", "Fireteams", "Officer"], "desk_kind"],
		["desk_who", {"_desk_kind": {"id": "robbery", "name": "Robbery"}, "_desk_cards": ["T1"], "_group": "Officer"},
			["Send those picked (1)", "Picked"], "desk_who"],
		["ems", {}, ["Go off EMS duty", NAME + " is down", "Jobs", "Ranks", "Medics", "Past work", "Leave EMS", "EMS car"], "home"],
		["ems_ranks", {}, ["Paramedic"], "ems"],
		["ems_roster", {}, [NAME + " (you)"], "ems"],
		["ems_done", {}, [LONG], "ems"],
	]


func _check_walk(view: Object, phone: Object) -> Dictionary:
	var bad: Array[String] = []
	var walked: Array = []
	for row: Array in _screens():
		var what := String(row[0])
		if what.begins_with("ems") and not net.feature_on("ems"):
			continue
		var extra: Dictionary = row[1]
		if what == "section":
			what = "section " + String(extra["_section_id"])
		walked.append(what)
		if not await _show(view, String(row[0]), extra):
			bad.append("%s: real answers kept replacing the made up ones" % what)
			continue
		_fits(view, what, row[2], bad)
		if String(row[3]) == "":
			continue
		phone.call(&"_back_step")   # answers at once; waiting would let a real answer in
		if String(view.get(&"_mode")) != String(row[3]):
			bad.append("Back on %s goes to '%s', want '%s'" % [what, view.get(&"_mode"), row[3]])
	var data := {"walked": walked}
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)), data)
	return _pass("%d screens show, fit and go back one at a time" % walked.size(), data)


## Put the made up answers in, open the screen and let it lay out. A real answer may come in between: then again.
func _show(view: Object, mode: String, extra: Dictionary) -> bool:
	for _try in 5:
		_fake(view)
		for key: String in extra:
			view.set(StringName(key), _copy(extra[key]))
		view.set(&"_mode", mode)
		view.call(&"_refresh")
		await _frames(4)
		if _is_fake(view) and String(view.get(&"_mode")) == mode:
			return true
	return false


func _is_fake(view: Object) -> bool:
	var jobs: Dictionary = _meta(&"hood_rp_police_jobs_view").get(&"_state")
	return (view.get(&"_nearby") as Array).size() == 2 and (view.get(&"_roster") as Array).size() == 8 \
		and (view.get(&"_state") as Dictionary).has("fake") and (_meta(&"hood_rp_ems_view").get(&"_state") as Dictionary).has("fake") \
		and (jobs.get("police", {}) as Dictionary).has("fake") and (jobs.get("ems", {}) as Dictionary).has("fake")


## Every row of the open screen has a size and is inside the phone, every text is whole and inside its button, and the
## wanted texts are there.
func _fits(view: Object, what: String, wants: Array, bad: Array[String]) -> void:
	var entry := _entry(view)
	if entry.is_empty():
		bad.append("%s: the Police app is not on the screen" % what)
		return
	var list := entry["list"] as Control
	var scroll := list.get_parent().get_parent() as Control
	if scroll.size.y < 100.0 or scroll.get_global_rect().end.y > SCREEN.y + 0.5:
		bad.append("%s: the list is %s at %s" % [what, scroll.size, scroll.global_position])
	var head := entry["title"] as Label
	if not head.is_visible_in_tree() or head.text == "" or head.get_global_rect().end.x > SCREEN.x + 0.5:
		bad.append("%s: no header on the screen" % what)
	var texts: Array = []
	for row: Node in list.get_children():
		var c := row as Control
		if c == null:
			continue
		if not c.is_visible_in_tree() or c.size.x < 100.0 or c.size.y < 10.0:
			bad.append("%s: %s is %s" % [what, c.name, c.size])
		for btn: Node in ([c] if c is Button else c.find_children("*", "Button", true, false)):
			var room := (btn as Control).get_global_rect().grow(0.5)
			if room.size.y < 30.0 or room.size.x < 60.0 or room.end.x > SCREEN.x + 1.0:
				bad.append("%s: button %s is %s" % [what, btn.name, room])
			for l: Node in btn.find_children("*", "Label", true, false):
				if not room.encloses((l as Control).get_global_rect()):
					bad.append("%s: '%s' is outside its button" % [what, (l as Label).text])
		for l: Node in ([c] if c is Label else c.find_children("*", "Label", true, false)):
			var label := l as Label
			texts.append(label.text)
			if label.get_global_rect().end.x > SCREEN.x + 0.5:
				bad.append("%s: '%s' is wider than the screen" % [what, label.text])
			if label.get_visible_line_count() < label.get_line_count():
				bad.append("%s: '%s' is cut" % [what, label.text])
	for want: String in wants:
		if not texts.has(hood.t(want)) and not texts.has(want):
			bad.append("%s: no '%s'" % [what, want])


func _entry(view: Object) -> Dictionary:
	for entry: Dictionary in view.get(&"_pages"):
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return entry
	return {}


# ------------------------------------------------------------------ the order of home

func _check_order(view: Object) -> Dictionary:
	var bad: Array[String] = []
	if not await _show(view, "home", {}):
		return _fail("real answers kept replacing the made up ones")
	var plan: Array = view.call(&"home_plan")
	var ids: Array = plan.map(func(s: Dictionary) -> String: return String(s["id"]))
	if ids.front() != "duty" or ids.back() != "station":
		bad.append("home runs %s, want duty first and station last" % str(ids))
	for s: Dictionary in plan:   # views/phone_search.gd reads the categories this way
		if bool(s.get("drill", false)) and String(((s["rows"] as Array)[0] as Dictionary).get("title", "")) == "":
			bad.append("category %s has no name for the search" % s["id"])
	var list := _entry(view).get("list") as Node
	var first := list.get_child(0)
	view.call(&"_refresh")
	if _is_fake(view) and list.get_child(0) != first:
		bad.append("home is drawn again although nothing changed")
	var state: Dictionary = view.get(&"_state")
	for row: Array in [["officer", false], ["sergeant", true]]:
		state["rank"] = row[0]
		state["desk"] = {"can": row[1], "on": false}
		var has: bool = (view.call(&"home_plan") as Array).any(func(s: Dictionary) -> bool: return String(s["id"]) == "dispatch")
		if has != bool(row[1]):
			bad.append("Dispatch %s for %s" % ["shows" if has else "is missing", row[0]])
	state["on_duty"] = false
	ids = (view.call(&"home_plan") as Array).map(func(s: Dictionary) -> String: return String(s["id"]))
	for id: String in ["report", "database", "dispatch"]:
		if ids.has(id):
			bad.append("%s shows off duty" % id)
	state["officer"] = false
	ids = (view.call(&"home_plan") as Array).map(func(s: Dictionary) -> String: return String(s["id"]))
	ids.erase("service_record")   # F12.3: everyone sees the officers' public record (switch first_hours)
	if ids != ["mine"]:
		bad.append("a citizen sees %s" % str(ids))
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)))
	return _pass("duty on top, the station at the bottom, Dispatch from Sergeant up, a citizen sees only their own rows")


# ------------------------------------------------------------------ made up answers

func _fake(view: Object) -> void:
	var officers := _many(8, {"rank_name": "Cadet", "rank": "cadet", "online": true, "eligible": "officer"}, "on_duty")
	(officers[0] as Dictionary).merge({"rank": "sergeant", "rank_name": "Sergeant"}, true)
	var ranks: Array = []
	for id: String in ["cadet", "officer", "sergeant", "lieutenant", "captain", "chief"]:
		ranks.append({"id": id, "name": id.capitalize(), "gear": [LONG, "Pistol"], "needs": {"hours": 12.5, "ems_hours": 2.0, "jobs": 40}})
	var units := _many(7, {"rank_name": "Officer"}, "")
	view.set(&"_state_ms", Time.get_ticks_msec())
	view.set(&"_status", "")
	view.set(&"_group", "")
	view.set(&"_roster_rank", "")
	view.set(&"_warrant_rows", [])
	view.set(&"_radio_rows", [])
	view.set(&"_list_ms", -1)
	view.set(&"_list_why", "")
	view.set(&"_roster", officers)
	view.set(&"_roster_chief", true)
	view.set(&"_roster_lead", true)
	view.set(&"_team_max", 4)
	view.set(&"_desk_cards", [])
	view.set(&"_desk_teams", [])
	view.set(&"_nearby", _many(2, {"peer": 0, "distance": 2.0, "warrants": 1}, "officer"))
	view.set(&"_state", {"fake": true, "officer": true, "on_duty": true, "rank": "captain", "rank_name": "Captain", "ranks": ranks,
		"eligible": "chief", "next": {"name": "Chief", "missing": LONG}, "progress": {"hours": 12.5, "ems_hours": 3.0, "jobs": 14},
		"car_price": 2500, "has_car": true, "duty_at": [0, 0, 0], "lock_left": 400000, "lock_days": 7,
		"wage": {"pay": 1200, "hours": 6, "left": 9000},
		"offences": [{"id": "x", "name": LONG, "min": 100, "max": 900}],
		"tickets": [{"id": "", "offence": LONG, "owed": 4321, "state": "open", "left": 90000},
			{"id": "", "offence": "Speeding", "owed": 99, "state": "warrant", "left": 0}],
		"history": [{"kind": "ticket", "what": LONG, "state": "paid", "ago": 90000}],
		"incidents": [{"text": LONG, "name": NAME, "where": "Harbour District", "ago": 9000}],
		"fines": [{"what": LONG, "fine": 750, "taken": 300, "ago": 9000, "at": 1700000000, "kind": "prop", "detail": "car"}],
		"dispatch": [{"text": LONG, "ago": 600}],
		"team": {"name": "Nightingale", "mates": [{"name": NAME, "on_duty": true}]},
		"promos": {"police": {"next_name": "Chief", "eligible": true, "state": "none"},
			"ems": {"next_name": "Paramedic", "state": "wait", "wait_left": 600},
			"pool": [{"key": "", "name": NAME, "from_name": "Cadet", "to_name": "Officer", "hours": 12.5, "jobs": 9, "ago": 900,
				"can_sign": true, "service": "police"}]},
		"desk": {"can": true, "on": true, "rank_name": "Sergeant", "kinds": [{"id": "robbery", "name": "Robbery"},
				{"id": "hurt", "name": "Someone is hurt"}, {"id": "other", "name": "Officer wanted"}],
			"call": {"name": NAME, "area": "Harbour District", "live": false, "sent": "", "ago": 70}, "units": units,
			"teams": [{"id": "t1", "name": "Nightingale", "size": 3}]}})
	var jobs := _meta(&"hood_rp_police_jobs_view")
	var kind := {"id": "patrol", "name": "City patrol", "blurb": LONG, "pay": 12345, "wait": 0}
	var past := [{"name": LONG, "where": "Midtown", "result": "done", "crew": NAME, "ago": 900}]
	jobs.set(&"_state", {
		"police": {"fake": true, "on": true, "on_duty": true, "auto": true, "calls": true, "done": 4, "kinds": [kind,
				{"id": "doors", "name": "Door duty", "blurb": LONG, "pay": 1, "wait": 5000}], "history": past,
			"hammer_asks": [{"id": 0, "name": NAME, "job": LONG, "where": "Harbour District"}],
			"current": {"name": LONG, "how": "assigned", "step": LONG, "crew": NAME + ", " + NAME, "left": 900, "door": true},
			"orders": {"max": 4, "teams": [{"id": "t1", "name": "Nightingale", "size": 2, "names": NAME, "free": false}],
				"officers": [{"card": "T1", "name": NAME, "rank_name": "Officer", "free": true},
					{"card": "T2", "name": NAME, "rank_name": "Cadet", "free": false}]}},
		"ems": {"fake": true, "on": true, "kinds": [kind], "history": past}})
	jobs.set(&"_order_kind", kind)
	jobs.set(&"_order_cards", ["T1"])
	jobs.set(&"_order_teams", [])
	var ems := _meta(&"hood_rp_ems_view")
	ems.set(&"_state", {"fake": true, "member": true, "on_duty": true, "rank": "medic", "rank_name": "Medic", "hours": 12.5, "revives": 30,
		"calls": [{"name": NAME, "distance": 1234.0, "ago": 90}, {"kind": "bag", "distance": -1.0, "ago": 5}], "car_price": 0,
		"next": {"name": "Paramedic", "missing": LONG}, "revive_pay": 250, "pay_gap_minutes": 10,
		"ranks": [{"id": "medic", "name": "Medic", "hours": 0.0, "revives": 0}, {"id": "paramedic", "name": "Paramedic", "hours": 20.0, "revives": 50,
			"admin": true}], "history": [{"kind": "revive", "what": LONG, "paid": 250, "ago": 9000}, {"kind": "shift", "what": "Shift", "ago": 90000}]})
	ems.set(&"_roster", [{"name": NAME, "rank_name": "Paramedic", "on_duty": true, "online": true, "revives": 120, "me": true}])


## n rows like `row`, each with a name and a card; `flag` is true on every second one.
func _many(n: int, row: Dictionary, flag: String) -> Array:
	var out: Array = []
	for i in n:
		var r := row.duplicate()
		r["name"] = NAME if i < 2 else "Officer %d" % i
		r["card"] = "T%d" % (i + 1)
		if flag != "":
			r[flag] = i % 2 == 0
		out.append(r)
	return out


func _copy(v: Variant) -> Variant:
	if v is Dictionary:
		return (v as Dictionary).duplicate(true)
	return (v as Array).duplicate(true) if v is Array else v


func _keep() -> Array:
	var out: Array = []
	for row: Array in [[&"hood_rp_police_view", POLICE_VARS], [&"hood_rp_police_jobs_view", JOBS_VARS], [&"hood_rp_ems_view", EMS_VARS]]:
		var view := _meta(row[0])
		for key: String in row[1]:
			out.append([view, StringName(key), view.get(StringName(key))])
	return out


func _put_back(kept: Array) -> void:
	for row: Array in kept:
		if is_instance_valid(row[0]):
			(row[0] as Object).set(row[1], row[2])


# ------------------------------------------------------------------ dispatch mode on the server

func _check_rules() -> Dictionary:
	var from := _tests.size()
	await _wait(GAP)
	net.request("police", {"op": "test_desk"})
	var mine := func() -> Array:
		return _tests.slice(from).filter(func(t: Dictionary) -> bool: return String(t.get("op", "")) == "test_desk")
	if not await _wait_for(func() -> bool: return not (mine.call() as Array).is_empty(), 10.0):
		return _fail("no police_test answer to test_desk")
	var answer: Dictionary = (mine.call() as Array)[0]
	var results: Array = answer.get("results", [])
	if results.is_empty():
		return _fail("no rules tested: %s (rp_admin/gear_test.json must name this account)" % answer.get("reason", ""), answer)
	var bad := PackedStringArray()
	for r: Dictionary in results:
		if not bool(r.get("ok", false)):
			bad.append("%s (%s)" % [r.get("name", "?"), r.get("detail", "")])
	if not bad.is_empty():
		return _fail("; ".join(bad), answer)
	return _pass("%d rules hold: Sergeant and up, on duty; ends off duty, in jail, on death, on leaving, on demotion" % results.size(), answer)


func _check_desk() -> Dictionary:
	if not await _set_duty(true):
		return _fail("could not go on duty (police_duty_bank must pass first)")
	var data := {}
	if not await _ask_desk(true):
		return _fail("dispatch mode did not turn on", {"results": _results.slice(-3), "desk": _desk()})
	if not await _wait_for(func() -> bool: return _shared_on(), 5.0):
		return _fail("police_dispatch is not shared as on")
	data["own_call"] = await _call_dispatch()
	if not String(data["own_call"]).contains("only dispatcher"):
		return _fail("a dispatcher's own call got '%s'" % data["own_call"], data)
	if not await _set_duty(false):
		return _fail("could not go off duty", data)
	if not await _wait_for(func() -> bool: return not _shared_on(), 5.0):
		return _fail("police_dispatch is still on after going off duty", data)
	data["nobody"] = await _call_dispatch()
	var back := await _set_duty(true)
	if not String(data["nobody"]).contains("No dispatcher is on"):
		return _fail("with nobody on, a call got '%s'" % data["nobody"], data)
	if not back:
		return _fail("could not go back on duty", data)
	if bool(_desk().get("on", false)) or _shared_on():
		return _fail("dispatch mode came back by itself with the next shift", data)
	return _pass("on for everybody while the dispatcher is on duty, off with the shift, and a caller is told why nobody answers", data)


func _ask_desk(on: bool) -> bool:
	await _wait(GAP)
	net.request("police", {"op": "dispatch_mode", "on": on})
	return await _wait_for(func() -> bool: return bool(_desk().get("on", false)) == on, 6.0)


## The reason police_result gives for op call_dispatch, "" when none came.
func _call_dispatch() -> String:
	var from := _results.size()
	await _wait(GAP)
	net.request("police", {"op": "call_dispatch"})
	await _wait_for(func() -> bool: return _results.size() > from, 6.0)
	return String((_results[from] as Dictionary).get("reason", "")) if _results.size() > from else ""


func _set_duty(on: bool) -> bool:
	for _try in 3:
		await _wait(GAP)
		net.request("police", {"op": "state"})
		await _wait(GAP)
		if not _states.is_empty() and bool((_states.back() as Dictionary).get("on_duty", false)) == on:
			return true
		net.request("police", {"op": "duty", "on": on})
		await _wait_for(func() -> bool: return bool((_states.back() as Dictionary).get("on_duty", false)) == on if not _states.is_empty() else false, 4.0)
	return not _states.is_empty() and bool((_states.back() as Dictionary).get("on_duty", false)) == on


func _desk() -> Dictionary:
	return (_states.back() as Dictionary).get("desk", {}) if not _states.is_empty() else {}


func _shared_on() -> bool:
	var v: Variant = net.shared("police_dispatch", {})
	return v is Dictionary and bool((v as Dictionary).get("on", false))


# ------------------------------------------------------------------ helpers

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait_for(ready: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if bool(ready.call()):
			return true
		await _wait(0.1)
	return bool(ready.call())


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
