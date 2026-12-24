extends Node
## Tester checks for police duty at the bank and city gear (server modules/police.gd), run by parts/selftest.gd in
## officer mode. MIT, by Rekington. Same shape as parts/selftest_plates.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Needs feature `police`, the tester's account on the roster as a Lieutenant (run_tester.py --officer:
## baton, pistol and ammo, body vest, shotgun and shells, helmet), rp_admin/gear_test.json naming the account (op
## test_own_item) and a run_tester.py token, so the "bring" admin step can move us to the bank (selftest.gd sets
## `step_fn` before each check).
##
## Checks (CHECKS), in this order, each leaving the next one its state:
##   police_car_refused_away  (2026-12-10) away from the car dealer and the bank, op car is refused with a reason
##                         naming both places (skipped when we spawn at either).
##   police_duty_bank      away from the bank, duty on is refused with "Go to the bank..." (skipped when we spawn at
##                         the bank); run_tester.py brings us to the bank (police_state duty_at); duty on then works.
##   police_gear_serials   on duty at the bank, Department gear (op gear) adds rows that all carry a city serial
##                         (row "uses" from FIRST_CITY_SERIAL up), one serial per item.
##   police_dispatch_place_only (J29, 2026-12-14) on duty, op test_dispatch: the server dispatches a call 30 m from us
##                         with us as follow_peer; its police_markers pin is at that point and still there 5 s later
##                         (a dispatch never follows a player).
##   police_shoplift_restock (J20, 2026-12-14) op test_restock: the server takes one grab off a default shop's shelf
##                         and returns it as a shoplift return does; the shelf is back to exactly what it had, and one
##                         grab more on a full shelf never goes above its capacity.
##   police_incident_logged (2026-12-10) on duty, op incident {target: 0, text} against nobody: police_state
##                         incidents then lists it (the server stored it; it also logs police_incident).
##   police_app_sections   (2026-12-10, drilldowns 2026-12-11, J55) the Police app's home_sections() are Reports, Lookups,
##                         Dispatch (Sergeant and up), Job listings, Bodycam, My career, EMS in that order, Ticket /
##                         Arrest / Incident log sit in the report section, Bodycam, Job listings and My career are each ONE
##                         category row on home (key `drill`) whose page (section_rows) is not empty, the player's
##                         record is one "My record" row, and no row title shows in two places (home or a page).
##                         G5: the Officers page's rank categories (roster_groups) hold every officer exactly once.
##   police_jobs_done_hidden (2026-12-10) the Job listings page (section_rows("jobs")) has no completed-job row
##                         (views/police_jobs.gd kind "history"); "List completed jobs" is there instead.
##   police_own_item_kept  a plain item of our armoury list (op test_own_item, no serial, as if bought) is still on us
##                         after going off duty at the bank. The server clears the plain copies earlier runs left first,
##                         and takes this one back at the end; skipped when other things still fill the pockets.
##   police_gear_taken     after that off duty no row with a city serial and no police radio is left on us.
##   police_hammer_no_superior (2026-12-11) on duty at the bank, APPLY Gang wipeout: when the crew went into a house
##                         (police_jobs_state current.door), op hammer with no superior on duty answers ok "No superior
##                         on duty..." and current.hammer is "granted"; then the job is dropped and we go off duty.
##                         Skipped when no free house was found or a superior is on duty (the request then waits).
##   police_car_gone_off_duty (2026-12-11) on duty at the bank, op car (police_state has_car), then off duty: within
##                         5 s police_state has_car is false (the car went back to the department).
##   police_held_here (2026-12-22) op test_held (modules/police.gd): arrested with no jail spot set, the cuffs go on, stay
##                         on past their own timeout, no car and no collecting; released, they come off; with a jail spot
##                         nobody is held in the street. And a ticket's time runs only for who is online.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["police_car_refused_away", "police_duty_bank", "police_gear_serials", "police_dispatch_place_only",
	"police_shoplift_restock", "police_incident_logged",
	"police_app_sections", "police_jobs_done_hidden", "police_own_item_kept", "police_gear_taken",
	"police_hammer_no_superior", "police_car_gone_off_duty", "police_held_here", "police_vault_cell"]
## views/police.gd SECTIONS ids, in order.
const SECTION_ORDER := ["report", "database", "dispatch", "jobs", "bodycam", "career", "ems"]
## Of views/police.gd DRILL_SECTIONS, the ones every officer has: one category row on home each, the rest on their own page.
const DRILLS := ["bodycam", "jobs", "career"]
const DEALER_NEAR_M := 12.0            # closer than this to a car dealer counts as at the dealer (server: 8)
const SELFTEST_ARG := "--hood-rp-selftest="
const FIRST_CITY_SERIAL := 70001       # modules/police.gd FIRST_CITY_SERIAL
const CITY_KEY := "uses"               # modules/police.gd CITY_KEY
const RADIO := "hood_rp_radio_police"
const AWAY_M := 40.0                   # farther than this from the bank's point counts as away (BANK_FRONT is 12)
const GAP := 0.5                       # between two requests of one op (the server takes one per 400 ms)

var hood
var net: Node
var step_fn: Callable                  # set by parts/selftest.gd: _step(step, args) for run_tester.py
var has_token := false                 # set by parts/selftest.gd: run_tester.py acts on our steps
var _on := false
var _states: Array = []                # every police_state, in order
var _results: Array = []               # every police_result, in order
var _tests: Array = []                 # every police_test, in order
var _job_states: Array = []            # every police_jobs_state (service police), in order
var _job_results: Array = []           # every police_jobs_result, in order
var _markers: Array = []               # every police_markers markers list, in order
var _own_item := ""                    # the plain item police_own_item_kept got
var _off_seen := false                 # police_own_item_kept went off duty


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("police_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))
		net.on("police_result", func(d: Variant) -> void:
			if d is Dictionary:
				_results.append((d as Dictionary).duplicate(true)))
		net.on("police_test", func(d: Variant) -> void:
			if d is Dictionary:
				_tests.append((d as Dictionary).duplicate(true)))
		net.on("police_jobs_state", func(d: Variant) -> void:
			if d is Dictionary and String((d as Dictionary).get("service", "police")) == "police":
				_job_states.append((d as Dictionary).duplicate(true)))
		net.on("police_jobs_result", func(d: Variant) -> void:
			if d is Dictionary:
				_job_results.append((d as Dictionary).duplicate(true)))
		net.on("police_markers", func(d: Variant) -> void:
			if d is Dictionary:
				_markers.append(((d as Dictionary).get("markers", []) as Array).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if net == null or not net.active:
		return _fail("RP is not active")
	if not net.feature_on("police"):
		return _fail("the police feature is off on the server")
	match check:
		"police_car_refused_away":
			return await _check_car_refused_away()
		"police_dispatch_place_only":
			return await _check_dispatch_place_only()
		"police_held_here":
			return await _check_held_here()
		"police_vault_cell":
			return await _check_vault_cell()
		"police_shoplift_restock":
			return await _check_shoplift_restock()
		"police_incident_logged":
			return await _check_incident_logged()
		"police_app_sections":
			return await _check_app_sections()
		"police_jobs_done_hidden":
			return await _check_jobs_done_hidden()
		"police_duty_bank":
			return await _check_duty_bank()
		"police_gear_serials":
			return await _check_gear_serials()
		"police_own_item_kept":
			return await _check_own_item_kept()
		"police_gear_taken":
			return await _check_gear_taken()
		"police_hammer_no_superior":
			return await _check_hammer_no_superior()
		"police_car_gone_off_duty":
			return await _check_car_gone_off_duty()
	return _fail("no police check named " + check)


# ------------------------------------------------------------------ checks

func _check_duty_bank() -> Dictionary:
	var st := await _fresh_state()
	var data := {"state_seen": not st.is_empty()}
	if st.is_empty():
		return _fail("no police_state within 10 s", data)
	if not bool(st.get("officer", false)):
		return _fail("not an officer (run_tester.py --officer puts the account on the roster)", data)
	var at_v: Variant = st.get("duty_at", [])
	if not at_v is Array or (at_v as Array).size() != 3:
		return _fail("police_state has no duty_at point (is the economy module loaded?)", data)
	var bank := Vector3(float(at_v[0]), float(at_v[1]), float(at_v[2]))
	data["duty_at"] = str(bank)
	data["start_distance"] = snappedf(_flat_distance_to(bank), 0.1)
	var problems: Array[String] = []
	if bool(st.get("on_duty", false)):
		data["refusal"] = "skipped: already on duty at the start"
	elif bool(st.get("at_duty_place", false)) or _flat_distance_to(bank) < AWAY_M:
		data["refusal"] = "skipped: we spawned at the bank"
	else:
		var from := _results.size()
		await _wait(GAP)
		net.request("police", {"op": "duty", "on": true})
		var got := await _wait_for(func() -> bool: return _results.size() > from, 5.0)
		var answer: Dictionary = _results[from] if got else {}
		data["refusal"] = answer
		if answer.is_empty():
			problems.append("duty on away from the bank got no police_result (was it accepted?)")
		elif bool(answer.get("ok", true)) or not String(answer.get("reason", "")).contains("bank"):
			problems.append("duty on away from the bank: ok %s, reason \"%s\"; expected a refusal naming the bank" % [
				answer.get("ok"), answer.get("reason", "")])
		await _wait(1.0)
		if _latest_on_duty():
			problems.append("went on duty away from the bank")
			net.request("police", {"op": "duty", "on": false})
			return _fail("; ".join(problems), data)
	if not has_token or not step_fn.is_valid():
		data["bring"] = "no run_tester.py token"
		if not bool(st.get("at_duty_place", false)) and not bool(st.get("on_duty", false)):
			problems.append("needs run_tester.py to bring us to the bank")
			return _fail("; ".join(problems), data)
	elif not bool(st.get("on_duty", false)):
		step_fn.call("bring", "%.2f %.2f %.2f" % [bank.x, bank.y + 0.3, bank.z])
		var near := await _wait_for(func() -> bool: return _flat_distance_to(bank) < 3.0, 90.0)
		data["bring"] = "at the bank" if near else "not moved"
		if not near:
			problems.append("the bring file did not move us to the bank (now %.1f m away)" % _flat_distance_to(bank))
			return _fail("; ".join(problems), data)
		await _wait(1.0)
	if not await _duty(true):
		problems.append("duty on at the bank never showed on_duty")
		data["last_result"] = _results.back() if not _results.is_empty() else {}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("refused away from the bank (%s), on duty at the bank" % (data["refusal"] if data["refusal"] is String \
		else "\"%s\"" % (data["refusal"] as Dictionary).get("reason", "")), data)


func _check_gear_serials() -> Dictionary:
	if not await _duty(true):
		return _fail("could not go on duty (police_duty_bank must pass first)")
	var before := _rows()
	var from := _results.size()
	await _wait(GAP)
	net.request("police", {"op": "gear"})
	var base := _city_count_in(before)
	var grew := await _wait_for(func() -> bool: return _city_rows().size() > base or _results.size() > from, 10.0)
	await _wait(1.0)   # the rest of the rows
	var after := _rows()
	var city := _city_rows()
	var data := {"before": before, "after": after, "city_rows": city,
		"result": _results[from] if _results.size() > from else {}}
	if not grew or city.is_empty():
		return _fail("no row with a city serial after Department gear (%s)" % String((data["result"] as Dictionary).get(
			"reason", "no answer")), data)
	var problems: Array[String] = []
	var new_rows := _new_rows(before, after)
	data["new_rows"] = new_rows
	for row: Dictionary in new_rows:
		if int(row.get(CITY_KEY, 0)) < FIRST_CITY_SERIAL:
			problems.append("%s x%d came without a city serial" % [row.get("id", "?"), int(row.get("count", 0))])
	var by_serial := {}
	for row: Dictionary in city:
		var serial := int(row.get(CITY_KEY, 0))
		var id := String(row.get("id", ""))
		if by_serial.has(serial) and by_serial[serial] != id:
			problems.append("serial %d is on both %s and %s" % [serial, by_serial[serial], id])
		by_serial[serial] = id
	var ids: Array = []
	for row: Dictionary in city:
		ids.append("%s #%d" % [row.get("id", "?"), int(row.get(CITY_KEY, 0))])
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("%d city rows: %s" % [city.size(), ", ".join(PackedStringArray(ids))], data)


func _check_held_here() -> Dictionary:
	var answer := await _test_op("test_held")
	if not bool(answer.get("ok", false)):
		return _fail("%s" % answer.get("reason", "no police_test answer"), {"answer": answer})
	return _pass("held in cuffs where arrested, free again when released, and a ticket's time runs online only", {"answer": answer})


## The real thing: locked up in the bank's vault, still standing in the cell after some seconds, then out on the street.
func _check_vault_cell() -> Dictionary:
	var put := await _test_op("test_cell_in")
	if not bool(put.get("ok", false)):
		return _fail("%s" % put.get("reason", "no police_test answer"), {"in": put})
	await _wait(6.0)
	var there := await _test_op("test_cell_where")
	var gone := await _test_op("test_cell_out")
	await _wait(4.0)
	var after := await _test_op("test_cell_where")
	var data := {"in": put, "there": there, "out": gone, "after": after}
	if not bool(there.get("jailed", false)) or float(there.get("off", 99.0)) > 1.5:
		return _fail("not standing in the cell after 6 s: %s m from it" % there.get("off", "?"), data)
	if bool(after.get("jailed", true)) or float(after.get("off", 0.0)) < 12.0 or not bool(after.get("at_bank", false)):
		return _fail("released, but %s m from the cell and %s" % [after.get("off", "?"), "at the bank" if after.get("at_bank", false) else "not at the bank"], data)
	return _pass("stood %s m from the middle of the cell, then outside the bank" % there["off"], data)


func _check_dispatch_place_only() -> Dictionary:
	if not await _duty(true):
		return _fail("could not go on duty (police_duty_bank must pass first)")
	var answer := await _test_op("test_dispatch")
	var data := {"answer": answer}
	if not bool(answer.get("ok", false)):
		return _fail("no test dispatch: %s (rp_admin/gear_test.json must name this account)" % answer.get("reason",
			"no police_test answer"), data)
	var id := String(answer.get("id", ""))
	var want := _vec(answer.get("at", []))
	var first := await _wait_for(func() -> bool: return not _pin(id).is_empty(), 10.0)
	data["first"] = _pin(id)
	if not first:
		return _fail("the test dispatch's pin %s never came in police_markers" % id, data)
	var off := _vec((data["first"] as Dictionary).get("at", [])).distance_to(want)
	if off > 1.0:
		return _fail("the pin is %.1f m from the dispatch point (it should be the place, not us)" % off, data)
	await _wait(5.0)   # the server's tick used to move a followed pin onto the player every 2 s
	data["later"] = _pin(id)
	var later_off := _vec((data["later"] as Dictionary).get("at", [])).distance_to(want)
	if later_off > 1.0:
		return _fail("the pin moved %.1f m off the dispatch point: it followed a player" % later_off, data)
	return _pass("the dispatch pin stays at the place (%.1f m off after 5 s), it never follows us" % later_off, data)


func _check_shoplift_restock() -> Dictionary:
	var answer := await _test_op("test_restock")
	var data := {"answer": answer}
	if not bool(answer.get("ok", false)):
		var why := String(answer.get("reason", "no police_test answer"))
		if why.begins_with("no default shop shelf"):
			return _skip(why, data)
		return _fail("no test restock: %s" % why, data)
	var before := int(answer.get("before", -1))
	var took := int(answer.get("after_take", -1))
	var back := int(answer.get("after_return", -1))
	var cap := int(answer.get("capacity", 0))
	var extra := int(answer.get("after_extra", -1))
	var what := "%s at %s" % [answer.get("item", "?"), answer.get("shop", "?")]
	if took != before - 1:
		return _fail("taking one grab of %s left %d of %d (expected %d)" % [what, took, before, before - 1], data)
	if back != before:
		return _fail("after the return %s shows %d grabs, it had %d" % [what, back, before], data)
	if extra > cap:
		return _fail("one grab more put %s at %d, above its capacity %d" % [what, extra, cap], data)
	return _pass("%s: %d -> %d -> %d grabs, capacity %d kept" % [what, before, took, back, cap], data)


## Sends one tester op on the police channel and returns its police_test answer ({} after 10 s).
func _test_op(op: String) -> Dictionary:
	var from := _tests.size()
	await _wait(GAP)
	net.request("police", {"op": op})
	await _wait_for(func() -> bool: return not _test_answer(op, from).is_empty(), 10.0)
	return _test_answer(op, from)


## The first police_test answer for `op` from index `from` on, or {}.
func _test_answer(op: String, from: int) -> Dictionary:
	for i in range(from, _tests.size()):
		if String((_tests[i] as Dictionary).get("op", "")) == op:
			return _tests[i]
	return {}


## The newest police_markers pin with this id, or {}.
func _pin(id: String) -> Dictionary:
	if _markers.is_empty():
		return {}
	for row: Variant in (_markers.back() as Array):
		if row is Dictionary and String((row as Dictionary).get("id", "")) == id:
			return row
	return {}


func _vec(v: Variant) -> Vector3:
	if v is Array and (v as Array).size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.INF


func _check_own_item_kept() -> Dictionary:
	if not await _duty(true):
		return _fail("could not go on duty (police_duty_bank must pass first)")
	var answer := await _test_op("test_own_item")
	var data := {"answer": answer}
	if String(answer.get("reason", "")) == "pockets full":
		data["rows"] = _rows()
		return _skip("no room: the tester's pockets are full of other things (%d rows)" % _rows().size(), data)
	if not bool(answer.get("ok", false)):
		return _fail("no plain item: %s (rp_admin/gear_test.json must name this account)" % answer.get("reason",
			"no police_test answer"), data)
	_own_item = String(answer.get("item", ""))
	var out := await _own_item_after_duty(data)
	await _wait(GAP)
	net.request("police", {"op": "test_own_item", "done": true})   # nothing of ours stays in the pockets
	return out


func _own_item_after_duty(data: Dictionary) -> Dictionary:
	if not await _wait_for(func() -> bool: return _plain_count(_own_item) == 1, 5.0):
		return _fail("the plain %s never showed in the inventory" % _own_item, data)
	var plain_before := _plain_count(_own_item)
	data["plain_before"] = plain_before
	_off_seen = await _duty(false)
	await _wait(1.5)   # the take-back and the inventory sync
	data["off_duty"] = _off_seen
	data["plain_after"] = _plain_count(_own_item)
	data["rows_after"] = _rows()
	if not _off_seen:
		return _fail("going off duty at the bank never showed off duty", data)
	if _plain_count(_own_item) < plain_before:
		return _fail("off duty took our own %s (%d before, %d after)" % [_own_item, plain_before,
			_plain_count(_own_item)], data)
	return _pass("our own %s (no serial) is still on us after going off duty" % _own_item, data)


func _check_gear_taken() -> Dictionary:
	if not _off_seen:
		_off_seen = await _duty(false)
		await _wait(1.5)
	var city := _city_rows()
	var radios := _rows().filter(func(r: Dictionary) -> bool: return String(r.get("id", "")) == RADIO)
	var data := {"off_duty": _off_seen, "city_rows": city, "radios": radios, "rows": _rows()}
	if not _off_seen:
		return _fail("never went off duty", data)
	if not city.is_empty():
		return _fail("%d row(s) with a city serial still on us after going off duty" % city.size(), data)
	if not radios.is_empty():
		return _fail("a police radio is still on us after going off duty", data)
	return _pass("off duty: no city serial and no police radio left on us", data)


func _check_hammer_no_superior() -> Dictionary:
	if not await _duty(true):
		return _fail("could not go on duty (are we still at the bank?)")
	var from := _job_results.size()
	await _wait(GAP)
	net.request("police_jobs", {"op": "take", "job": "wipeout"})
	if not await _wait_for(func() -> bool: return _job_results.size() > from, 6.0):
		await _duty(false)
		return _fail("op take wipeout got no police_jobs_result")
	var taken: Dictionary = _job_results[from]
	var data := {"take": taken}
	if not bool(taken.get("ok", false)):
		await _duty(false)
		return _skip("no Gang wipeout for us: \"%s\"" % String(taken.get("reason", "")), data)
	var current := await _job_current()
	data["current"] = current
	if not bool(current.get("door", false)):
		await _job_drop()
		await _duty(false)
		return _skip("no free house was found: the crew is on the street (no door to breach)", data)
	from = _job_results.size()
	await _wait(GAP)
	net.request("police_jobs", {"op": "hammer"})
	var got := await _wait_for(func() -> bool: return _job_results.size() > from, 5.0)
	var answer: Dictionary = _job_results[from] if got else {}
	data["answer"] = answer
	current = await _job_current()
	data["after"] = current
	await _job_drop()
	await _duty(false)
	if answer.is_empty():
		return _fail("op hammer got no police_jobs_result", data)
	var reason := String(answer.get("reason", ""))
	if reason.contains("superiors on duty"):
		return _skip("a superior is on duty: the request waits for them (\"%s\")" % reason, data)
	if not bool(answer.get("ok", false)) or not reason.contains("No superior"):
		return _fail("op hammer with no superior on duty: ok %s, \"%s\"" % [answer.get("ok"), reason], data)
	if String(current.get("hammer", "")) != "granted":
		return _fail("the job's hammer state is \"%s\", expected granted" % String(current.get("hammer", "")), data)
	return _pass("no superior on duty: \"%s\"" % reason, data)


func _check_car_gone_off_duty() -> Dictionary:
	if not await _duty(true):
		return _fail("could not go on duty (are we still at the bank?)")
	var me := UIManager.local_player as Node3D
	if me != null and me.has_method(&"is_in_vehicle") and bool(me.call(&"is_in_vehicle")):
		await _duty(false)
		return _skip("we are in a vehicle (the car op refuses that first)")
	var from := _results.size()
	await _wait(GAP)
	net.request("police", {"op": "car"})
	var has_car := func() -> bool:
		return not _states.is_empty() and bool((_states.back() as Dictionary).get("has_car", false))
	var got := await _wait_for(has_car, 6.0)
	var data := {"answer": _results[from] if _results.size() > from else {}}
	if not got:
		await _fresh_state()
		got = bool(has_car.call())
	if not got:
		await _duty(false)
		return _skip("no police car came at the bank: %s" % str(data["answer"]), data)
	if not await _duty(false):
		return _fail("could not go off duty", data)
	var gone := false
	var end := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < end:
		var st := await _fresh_state()
		if not st.is_empty() and not bool(st.get("has_car", true)):
			gone = true
			break
		await _wait(1.0)
	data["last_state_has_car"] = bool(has_car.call())
	if not gone:
		return _fail("off duty, but police_state still says has_car after 5 s", data)
	return _pass("off duty: the police car went back to the department", data)


## The police job we are on (police_jobs_state current), fresh. {} when none.
func _job_current() -> Dictionary:
	var from := _job_states.size()
	await _wait(GAP)
	net.request("police_jobs", {"op": "state", "service": "police"})
	if not await _wait_for(func() -> bool: return _job_states.size() > from, 5.0):
		return {}
	return (_job_states.back() as Dictionary).get("current", {})


func _job_drop() -> void:
	await _wait(GAP)
	net.request("police_jobs", {"op": "drop"})
	await _wait(1.0)


func _check_car_refused_away() -> Dictionary:
	var st := await _fresh_state()
	var data := {"state_seen": not st.is_empty()}
	if st.is_empty():
		return _fail("no police_state within 10 s", data)
	if not bool(st.get("officer", false)):
		return _fail("not an officer (run_tester.py --officer puts the account on the roster)", data)
	if bool(st.get("at_duty_place", false)):
		return _skip("we spawned at the bank: nowhere to be refused", data)
	var dealer := _dealer_distance()
	data["dealer_distance"] = snappedf(dealer, 0.1)
	if dealer < DEALER_NEAR_M:
		return _skip("we spawned at the car dealer", data)
	var me := UIManager.local_player as Node3D
	if me != null and me.has_method(&"is_in_vehicle") and bool(me.call(&"is_in_vehicle")):
		return _skip("we are in a vehicle (the car op refuses that first)", data)
	var from := _results.size()
	await _wait(GAP)
	net.request("police", {"op": "car"})
	var got := await _wait_for(func() -> bool: return _results.size() > from, 5.0)
	var answer: Dictionary = _results[from] if got else {}
	data["answer"] = answer
	if answer.is_empty():
		return _fail("op car away from both places got no police_result (was a car handed out?)", data)
	var reason := String(answer.get("reason", ""))
	if bool(answer.get("ok", true)) or not reason.contains("car dealer") or not reason.contains("bank"):
		return _fail("op car away from both places: ok %s, reason \"%s\"; expected a refusal naming the car dealer and the bank" % [
			answer.get("ok"), reason], data)
	return _pass("refused: \"%s\"" % reason, data)


func _check_incident_logged() -> Dictionary:
	if not await _duty(true):
		return _fail("could not go on duty (police_duty_bank must pass first)")
	var text := "Tester incident %d" % Time.get_ticks_msec()
	var from_state := _states.size()
	var from_result := _results.size()
	await _wait(GAP)
	net.request("police", {"op": "incident", "target": 0, "text": text})
	var seen := func() -> bool:
		for i in range(from_state, _states.size()):
			for r: Variant in ((_states[i] as Dictionary).get("incidents", []) as Array):
				if r is Dictionary and String((r as Dictionary).get("text", "")) == text:
					return true
		return false
	var stored := await _wait_for(seen, 8.0)
	var data := {"text": text, "results": _results.slice(from_result),
		"incidents": (_states.back() as Dictionary).get("incidents", []) if not _states.is_empty() else []}
	if not stored:
		var why := "no answer"
		for r: Dictionary in _results.slice(from_result):
			if not bool(r.get("ok", true)):
				why = String(r.get("reason", ""))
		return _fail("the incident never showed in police_state incidents (%s)" % why, data)
	return _pass("logged against nobody and listed back: \"%s\"" % text, data)


func _check_app_sections() -> Dictionary:
	var view := _police_view()
	if view == null:
		return _fail("no Police app view (Engine meta hood_rp_police_view)")
	if not await _duty(true):
		return _fail("could not go on duty (police_duty_bank must pass first)")
	await _fresh_state()
	await _wait(0.3)   # the view's own police_state handler ran too
	var ids: Array = view.call(&"home_sections")
	var plan: Array = view.call(&"home_plan")
	var data := {"sections": ids, "plan": _plan_titles(plan)}
	var ours := ids.filter(func(id: Variant) -> bool: return SECTION_ORDER.has(String(id)))
	var desk: Dictionary = (view.get(&"_state") as Dictionary).get("desk", {})
	var want_ids := SECTION_ORDER.filter(func(id: String) -> bool:   # Dispatch is for Sergeant and up, EMS has its own switch
		return (id != "dispatch" or bool(desk.get("can", false))) and (id != "ems" or net.feature_on("ems")))
	if ours != want_ids:
		return _fail("sections %s, expected %s in that order" % [str(ours), str(want_ids)], data)
	var problems: Array[String] = []
	var report_titles: Array = (data["plan"] as Dictionary).get("report", [])
	for want: String in ["Ticket", "Arrest", "Incident log"]:
		if not report_titles.has(hood.t(want)):
			problems.append("Reports has no %s row (%s)" % [want, str(report_titles)])
	# each drilldown: one category row on home, its own page behind it
	var pages := {}
	for s: Dictionary in plan:
		var id := String(s.get("id", ""))
		if not DRILLS.has(id):
			continue
		var rows: Array = s.get("rows", [])
		if not bool(s.get("drill", false)) or rows.size() != 1 or String((rows[0] as Dictionary).get("drill", "")) != id:
			problems.append("%s is not one category row on home (%d rows)" % [id, rows.size()])
		var page: Array = view.call(&"section_rows", id)
		pages[id] = page.map(func(r: Dictionary) -> String: return String(r.get("title", "")))
		if page.is_empty():
			problems.append("the %s page is empty" % id)
	data["pages"] = pages
	# the Officers page: one category row per rank, every officer in exactly one (roster as the view last got it)
	var roster: Array = view.get(&"_roster") if view.get(&"_roster") is Array else []
	if view.has_method(&"roster_groups") and not roster.is_empty():
		var groups: Array = view.call(&"roster_groups")
		var total := 0
		var seen_ranks := {}
		for g: Dictionary in groups:
			total += int(g.get("count", 0))
			if seen_ranks.has(String(g.get("rank", ""))):
				problems.append("rank %s is two category rows on the Officers page" % String(g.get("rank", "")))
			seen_ranks[String(g.get("rank", ""))] = true
		if total != roster.size():
			problems.append("Officers categories hold %d officers, the roster has %d" % [total, roster.size()])
		data["roster_groups"] = groups.map(func(g: Dictionary) -> String: return "%s:%d" % [String(g.get("rank", "")), int(g.get("count", 0))])
	var mine: Array = []
	for s: Dictionary in plan:
		if String(s.get("id", "")) == "mine":
			mine = s.get("rows", [])
	var record := mine.filter(func(r: Dictionary) -> bool: return String(r.get("drill", "")) == "record")
	if record.size() != 1:
		problems.append("no single \"My record\" row at the bottom (%d)" % record.size())
	var where := {}
	var places: Dictionary = (data["plan"] as Dictionary).duplicate()
	for id: String in pages:
		places["page:" + id] = pages[id]
	for id: String in places:
		if id == "page:bodycam":
			continue   # bodycam rows are the officer's own fines: two of the same kind read the same
		for title: Variant in (places[id] as Array):
			var t := String(title)
			if where.has(t) and where[t] != id:
				problems.append("\"%s\" is in both %s and %s" % [t, where[t], id])
			where[t] = id
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("sections in order: %s; %s open their own page" % [", ".join(PackedStringArray(ids)),
		", ".join(PackedStringArray(DRILLS))], data)


func _check_jobs_done_hidden() -> Dictionary:
	var view := _police_view()
	var jobs: Object = Engine.get_meta(&"hood_rp_police_jobs_view") if Engine.has_meta(&"hood_rp_police_jobs_view") else null
	if view == null or jobs == null or not jobs.has_method(&"rows"):
		return _fail("no Police app view or police jobs view (rows)")
	if not await _duty(true):
		return _fail("could not go on duty (police_duty_bank must pass first)")
	var ready := func() -> bool:
		var rows: Array = jobs.call(&"rows", "police", false)
		return not rows.any(func(r: Dictionary) -> bool: return String(r.get("kind", "")) == "status")
	if not await _wait_for(ready, 12.0):
		return _fail("police_jobs_state never came (the jobs section still says Calling dispatch)")
	var done: Array = jobs.call(&"history_rows", "police")
	var rows: Array = view.call(&"section_rows", "jobs") if view.has_method(&"section_rows") else []
	var titles: Array = rows.map(func(r: Dictionary) -> String: return String(r.get("title", "")))
	var data := {"completed": done.size(), "jobs_rows": titles}
	if rows.is_empty():
		return _fail("the Job listings page is empty", data)
	var shown := rows.filter(func(r: Dictionary) -> bool: return String(r.get("kind", "")) == "history")
	if not shown.is_empty():
		return _fail("%d completed job(s) listed on the Job listings page" % shown.size(), data)
	if not titles.has(hood.t("List completed jobs")):
		return _fail("no \"List completed jobs\" row on the Job listings page", data)
	return _pass("Job listings hides %d completed job(s) behind \"List completed jobs\"" % done.size(), data)


func _police_view() -> Object:
	var v: Object = Engine.get_meta(&"hood_rp_police_view") if Engine.has_meta(&"hood_rp_police_view") else null
	return v if v != null and is_instance_valid(v) and v.has_method(&"home_plan") else null


## home_plan() as {section id: [row titles]}.
func _plan_titles(plan: Array) -> Dictionary:
	var out := {}
	for s: Dictionary in plan:
		var titles: Array = []
		for r: Dictionary in (s.get("rows", []) as Array):
			titles.append(String(r.get("title", "")))
		out[String(s.get("id", ""))] = titles
	return out


## Metres to the nearest living car dealer NPC, INF if none is loaded.
func _dealer_distance() -> float:
	var best := INF
	var me := UIManager.local_player as Node3D
	if me == null or not is_instance_valid(me):
		return best
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		if node is CarDealerNpc:
			best = minf(best, (node as Node3D).global_position.distance_to(me.global_position))
	return best


# ------------------------------------------------------------------ helpers

## Asks for police_state and returns the first one after the request ({} after 10 s).
func _fresh_state() -> Dictionary:
	var from := _states.size()
	await _wait(GAP)
	net.request("police", {"op": "state"})
	if not await _wait_for(func() -> bool: return _states.size() > from, 10.0):
		return {}
	return _states[from]


func _latest_on_duty() -> bool:
	return not _states.is_empty() and bool((_states.back() as Dictionary).get("on_duty", false))


## Asks for duty on or off (a few tries) and waits until police_state shows it.
func _duty(on: bool) -> bool:
	if _latest_on_duty() == on and not _states.is_empty():
		return true
	for _try in 3:
		var from := _states.size()
		await _wait(GAP)
		net.request("police", {"op": "duty", "on": on})
		var seen := func() -> bool:
			for i in range(from, _states.size()):
				if bool((_states[i] as Dictionary).get("on_duty", false)) == on:
					return true
			return false
		if await _wait_for(seen, 4.0):
			return true
	return false


## Our inventory rows: [{id, count, uses?}], empty slots left out.
func _rows() -> Array:
	var out: Array = []
	var me: Node = UIManager.local_player if UIManager != null else null
	var inv: Variant = me.get(&"inventory") if me != null else null
	var slots: Variant = (inv as Object).get(&"slots") if inv is Object else null
	if not slots is Array:
		return out
	for row: Variant in slots:
		if row is Dictionary and not (row as Dictionary).is_empty():
			var r := {"id": str((row as Dictionary).get("id", "")), "count": int((row as Dictionary).get("count", 0))}
			if (row as Dictionary).has(CITY_KEY):
				r[CITY_KEY] = int((row as Dictionary)[CITY_KEY])
			out.append(r)
	return out


func _city_rows() -> Array:
	return _rows().filter(func(r: Dictionary) -> bool: return int(r.get(CITY_KEY, 0)) >= FIRST_CITY_SERIAL)


func _city_count_in(rows: Array) -> int:
	return rows.filter(func(r: Dictionary) -> bool: return int(r.get(CITY_KEY, 0)) >= FIRST_CITY_SERIAL).size()


## How many of `id` we hold in rows without a city serial.
func _plain_count(id: String) -> int:
	var n := 0
	for r: Dictionary in _rows():
		if String(r.get("id", "")) == id and int(r.get(CITY_KEY, 0)) < FIRST_CITY_SERIAL:
			n += int(r.get("count", 0))
	return n


## Rows in `after` that were not in `before` (same id, count and serial), radios left out.
func _new_rows(before: Array, after: Array) -> Array:
	var left := before.duplicate(true)
	var out: Array = []
	for r: Dictionary in after:
		var i := left.find(r)
		if i >= 0:
			left.remove_at(i)
		elif String(r.get("id", "")) != RADIO:
			out.append(r)
	return out


func _flat_distance_to(to: Vector3) -> float:
	var b := UIManager.local_player as Node3D
	if b == null or not is_instance_valid(b):
		return INF
	return Vector2(b.global_position.x - to.x, b.global_position.z - to.z).length()


func _wait_for(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not bool(done.call()):
		if Time.get_ticks_msec() > end:
			return false
		await _wait(0.1)
	return true


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
