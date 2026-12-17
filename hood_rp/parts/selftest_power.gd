extends Node
## Tester checks for the power grid (server modules/power_grid.gd, client parts/power_lines.gd), run by
## parts/selftest.gd. Copyright (c) 2026 Rekington. All rights reserved (private test build, see LICENSE). Design: docs/research/jobs_rework/1-electrician.md,
## rules: docs/power_grid.md. Same shape as parts/selftest_calls.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). The server needs feature `power_grid` on (and `police` for power_duty_refused_officer).
##
## Checks (CHECKS):
##   power_state                    (normal) `power_grid` {op: state} answers `power_grid_state` with feature true.
##   power_repair_refused_off_duty  (normal) off duty, {op: repair} is refused (refused text set, on false).
##   power_lamps_seen               (normal) parts/power_lines.gd sees street lamps in the game's knockable grid and
##                                  its lamp internals are there; every shared outage is held down here.
##   power_duty_toggle              (normal) duty on answers on true (or a refusal naming the licence, then skip),
##                                  duty off answers on false.
##   power_fix_prompt               (normal, J14) on Maintenance duty, parts/power_lines.gd has one fix prompt (a game
##                                  Interactable at the pole) per shared outage; off duty again, none. Skips when duty
##                                  needs a licence this account lacks.
##   power_faults_engine            (normal, J40) the server's own checks of the grid faults (modules/power_grid.gd
##                                  run_selftest, made up plans and spots): FAULT_CHECKS all ran and passed.
##   power_duty_refused_officer     (officer) on police duty, Maintenance duty is refused; police duty off again.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["power_state", "power_repair_refused_off_duty", "power_lamps_seen", "power_duty_toggle",
	"power_fix_prompt", "power_faults_engine", "power_duty_refused_officer"]
const FAULT_CHECKS := ["faults_config", "faults_plan", "faults_day", "faults_empty_city", "faults_spots", "faults_paid",
	"faults_lamps"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "power_grid"
const GAP := 0.5                      # between two requests of one op (the server takes one per 400 ms)

var hood
var net: Node
var _on := false
var _states: Array = []               # every power_grid_state, in order
var _fault_answers: Array = []        # every power_faults_selftest_result
var _police_states: Array = []        # every police_state, in order


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("power_grid_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))
		net.on("power_faults_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_fault_answers.append((d as Dictionary).duplicate(true)))
		net.on("police_state", func(d: Variant) -> void:
			if d is Dictionary:
				_police_states.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"power_state":
			return await _check_state()
		"power_repair_refused_off_duty":
			return await _check_repair_refused()
		"power_lamps_seen":
			return await _check_lamps()
		"power_duty_toggle":
			return await _check_duty()
		"power_fix_prompt":
			return await _check_fix_prompt()
		"power_faults_engine":
			return await _check_faults()
		"power_duty_refused_officer":
			return await _check_officer()
	return _fail("no power check named " + check)


# ------------------------------------------------------------------ checks

func _check_state() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	var got := await _ask({"op": "state"})
	if got.is_empty():
		return _fail("no power_grid_state within 10 s")
	if not bool(got.get("feature", false)):
		return _fail("power_grid_state says the feature is off", got)
	return _pass("on duty %s, %d light(s) down: %s" % [got.get("on"), int(got.get("pins", 0)), got.get("text", "")], got)


func _check_repair_refused() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	await _ask({"op": "duty", "on": false})
	await _wait(GAP)
	var got := await _ask({"op": "repair"})
	if got.is_empty():
		return _fail("no power_grid_state within 10 s")
	if bool(got.get("on", false)):
		return _fail("still on duty after duty off", got)
	if String(got.get("refused", "")) == "":
		return _fail("repair off duty was not refused", got)
	return _pass("refused: %s" % got.get("refused", ""), got)


func _check_lamps() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	var lines := _part()
	if lines == null:
		return _fail("parts/power_lines.gd is not loaded")
	await _wait(2.5)   # one hold pass after the latest share
	var count := int(lines.call(&"lamps_known"))
	var report: Dictionary = lines.call(&"hold_report")
	var data := {"lamps": count, "report": report}
	if count <= 0:
		return _fail("no street lamps in the game's knockable grid (Knockable._cells moved or the world is not loaded)",
			data)
	if int(report.get("internals", -1)) == 0:
		return _fail("the game's street lamp members changed: lamps follow the game (60 s)", data)
	if not (report.get("missing", []) as Array).is_empty() or not (report.get("standing", []) as Array).is_empty():
		return _fail("outages not held down here: missing %s, standing %s" % [report.get("missing"),
			report.get("standing")], data)
	return _pass("%d street lamps seen, %d outage(s) listed and held" % [count, int(report.get("listed", 0))], data)


func _check_duty() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	var on := await _ask({"op": "duty", "on": true})
	if on.is_empty():
		return _fail("no power_grid_state within 10 s after duty on")
	if not bool(on.get("on", false)):
		var why := String(on.get("refused", on.get("need", "")))
		if why.to_lower().contains("licence"):
			return _skip("duty needs a licence this account lacks: %s" % why, on)
		return _fail("duty on refused: %s" % why, on)
	await _wait(GAP)
	var from := _states.size()
	net.request("power_grid", {"op": "duty", "on": false})
	var off_seen := func() -> bool:
		for i in range(from, _states.size()):
			if not bool((_states[i] as Dictionary).get("on", true)):
				return true
		return false
	await _wait_for(off_seen, 10.0)
	var off_state: Dictionary = _states[_states.size() - 1] if _states.size() > from else {}
	if off_state.is_empty() or bool(off_state.get("on", true)):
		return _fail("duty off did not answer on false", {"on": on, "off": off_state})
	return _pass("on duty (%s), then off again" % on.get("text", ""), {"on": on, "off": off_state})


func _check_fix_prompt() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	var lines := _part()
	if lines == null or not lines.has_method(&"fix_report"):
		return _fail("parts/power_lines.gd has no fix_report (the J14 fix prompt is missing)")
	await _wait(1.5)   # power_grid drops a second duty request inside REQUEST_GAP_MS (power_duty_toggle just ran)
	var on := await _ask({"op": "duty", "on": true})
	if on.is_empty():
		return _fail("no power_grid_state within 10 s after duty on")
	if not bool(on.get("on", false)):
		var why := String(on.get("refused", on.get("need", "")))
		if why.to_lower().contains("licence"):
			return _skip("duty needs a licence this account lacks: %s" % why, on)
		return _fail("duty on refused: %s" % why, on)
	await _wait(2.5)   # one check pass of power_lines
	var on_report: Dictionary = lines.call(&"fix_report")
	await _wait(1.5)
	await _ask({"op": "duty", "on": false})
	await _wait(0.5)
	var off_report: Dictionary = lines.call(&"fix_report")
	var data := {"on": on_report, "off": off_report}
	if not bool(on_report.get("duty", false)):
		return _fail("power_lines did not see the duty on", data)
	if int(on_report.get("spots", -1)) != int(on_report.get("listed", -2)):
		return _fail("%d fix prompt(s) for %d outage(s) on duty" % [int(on_report.get("spots", 0)),
			int(on_report.get("listed", 0))], data)
	if bool(off_report.get("duty", true)) or int(off_report.get("spots", -1)) != 0:
		return _fail("fix prompts still up off duty", data)
	return _pass("on duty %d fix prompt(s) for %d outage(s), none off duty" % [int(on_report.get("spots", 0)),
		int(on_report.get("listed", 0))], data)


func _check_faults() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	var from := _fault_answers.size()
	net.request("power_faults_selftest", {})
	if not await _wait_for(func() -> bool: return _fault_answers.size() > from, 10.0):
		return _fail("no power_faults_selftest_result within 10 s")
	var d: Dictionary = _fault_answers[from]
	var seen := {}
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			seen[String((r as Dictionary).get("name", ""))] = r
	for want: String in FAULT_CHECKS:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
		if not bool((seen[want] as Dictionary).get("ok", false)):
			return _fail("%s: %s" % [want, (seen[want] as Dictionary).get("detail", "")], d)
	return _pass("all pass: %s" % ", ".join(PackedStringArray(FAULT_CHECKS)), d)


func _check_officer() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	if not net.feature_on("police"):
		return _fail("police is off on the server")
	var from := _police_states.size()
	net.request("police", {"op": "duty", "on": true})
	var duty_seen := func() -> bool:
		for i in range(from, _police_states.size()):
			if bool((_police_states[i] as Dictionary).get("on_duty", false)):
				return true
		return false
	if not await _wait_for(duty_seen, 15.0):
		net.request("police", {"op": "duty", "on": false})
		return _fail("never went on police duty (is the account police? run_tester.py --officer)")
	await _wait(GAP)
	var got := await _ask({"op": "duty", "on": true})
	net.request("police", {"op": "duty", "on": false})
	if got.is_empty():
		return _fail("no power_grid_state within 10 s")
	if bool(got.get("on", false)):
		await _wait(GAP)
		await _ask({"op": "duty", "on": false})
		return _fail("an officer on duty went on Maintenance duty", got)
	if String(got.get("refused", "")) == "":
		return _fail("Maintenance duty was not refused with a reason", got)
	return _pass("refused on police duty: %s" % got.get("refused", ""), got)


# ------------------------------------------------------------------ helpers

func _off_reason() -> String:
	if net == null or not net.active:
		return "RP is not active"
	if not net.feature_on(FEATURE):
		return "feature power_grid is off on the server (rp_admin/features.json)"
	return ""


## Sends a power_grid request; the first power_grid_state after it, or {} after 10 s.
func _ask(data: Dictionary) -> Dictionary:
	var from := _states.size()
	net.request("power_grid", data)
	if not await _wait_for(func() -> bool: return _states.size() > from, 10.0):
		return {}
	return _states[from]


func _part() -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	return (views as Dictionary).get("power_lines") if views is Dictionary else null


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
