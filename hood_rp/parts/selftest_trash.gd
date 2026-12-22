extends Node
## Tester checks for the trash shift (server modules/trash_shift.gd, docs/trash_shift.md), run by parts/selftest.gd
## through its has_check and run_check. MIT, by Rekington. Same shape as parts/selftest_calls.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Nothing here changes the world: a shift the tester clocks on is clocked off again at once.
##
## Checks (CHECKS):
##   trash_state            `trash_shift` {op: "state"} answers `trash_shift_state` with on, pins, bags and text
##                          (feature off: {on: false, feature: false} still counts as an answer).
##   trash_shift_clock      normal mode. Clocking on is either refused with a reason (need, the tester has no Trash
##                          Collector level) or works, and then clocking off brings on back to false. Skipped while
##                          the feature is off.
##   trash_officer_refused  officer mode. The check goes on police duty itself (police_state on_duty seen), then
##                          asks to clock on: it must be refused for the police duty ("Police on duty ..."), which the
##                          server checks before the Trash Collector level and licence, so the tester needs no trash
##                          licence. Goes off police duty again. Skipped while the feature is off.
##   trash_bin_refused      normal mode. Dumpsters need the Trash Collector licence (server job_tools.gd bin_access,
##                          shown as `bins` {ok, why} in trash_shift_state). The tester has no trash licence, so the
##                          server must say no with a short in character line (no "level", no "Jobs app"), and every
##                          dumpster in the world must carry parts/bin_gate.gd's window gate, which keeps the game's
##                          own instant loot window shut (only the server's open RPC opens it). An account that holds
##                          the licence and is on shift passes as allowed. Skipped while job_tools is off.
##   trash_van_stack        `cargo_selftest` {} answers `cargo_selftest_result` {ok, results} (server
##                          modules/cargo_stack.gd, docs/vehicle_cargo.md): the kinds stacking now, the vehicle_cargo.gd
##                          patches on (the bay sees a bin bag's real box, layer 0), and how many bin bags each van's bay
##                          holds (room and cap, bays read from the van scenes). Scratch objects only.
##   trash_cargo_pack       the same answer's mixed load (printers of three sizes, money bags, bin bags) packed on
##                          paper into each van: per kind count, Full. ones, layers; fails if a box pokes out of the bay
##                          or two boxes overlap.
##   trash_bin_dispose      with city_bins on, every dumpster's prompt says Dispose with its line for whoever may not open
##                          bins, and the game's own prompt without the line for a collector the server lets in
##                          (parts/bin_gate.gd, patches/bin_prompt.gd). Client only, changes nothing.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["trash_state", "trash_shift_clock", "trash_officer_refused", "trash_bin_refused", "trash_van_stack",
	"trash_cargo_pack", "trash_bins_engine", "trash_bin_dispose"]
const BIN_WHY_MAX := 80               # characters: a short line
const SELFTEST_ARG := "--hood-rp-selftest="
const GAP := 0.6                      # between requests (the server takes one per 400 ms)
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _states: Array = []               # every trash_shift_state from the server, in order
var _police_states: Array = []        # every police_state, in order
var _cargo_at := 0                   # Time.get_ticks_msec() of the last cargo_selftest_result
var _selftests: Array = []            # every cargo_selftest_result, in order
var _bins: Array = []                 # every city_bins_selftest_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("trash_shift_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))
		net.on("police_state", func(d: Variant) -> void:
			if d is Dictionary:
				_police_states.append((d as Dictionary).duplicate(true)))
		net.on("city_bins_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_bins.append(d))
		net.on("cargo_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_selftests.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"trash_state":
			return await _check_state()
		"trash_shift_clock":
			return await _check_clock()
		"trash_officer_refused":
			return await _check_officer()
		"trash_bin_refused":
			return await _check_bin()
		"trash_bin_dispose":
			return _check_dispose()
		"trash_van_stack":
			return await _check_cargo(["cargo_kinds", "cargo_patches", "cargo_bin_bags"])
		"trash_cargo_pack":
			return await _check_cargo(["cargo_mixed"])
		"trash_bins_engine":
			return await _check_bins()
	return _fail("unknown check " + check)


func _check_state() -> Dictionary:
	var st := await _ask({"op": "state"})
	if st.is_empty():
		return _fail("no trash_shift_state within %d s" % int(WAIT))
	for key: String in ["on", "pins", "bags", "text"]:
		if not st.has(key):
			return _fail("trash_shift_state has no %s" % key, st)
	return _pass("state answered (feature %s): %s" % ["on" if bool(st.get("feature", false)) else "off",
		String(st.get("text", ""))], st)


func _check_clock() -> Dictionary:
	await _wait(GAP)
	var first := await _ask({"op": "state"})
	if first.is_empty():
		return _fail("no trash_shift_state within %d s" % int(WAIT))
	if not bool(first.get("feature", false)):
		return _skip("trash_shift is off on this server", first)
	if bool(first.get("on", false)):
		await _wait(GAP)
		await _ask({"op": "shift", "on": false})
	await _wait(GAP)
	var st := await _ask({"op": "shift", "on": true})
	if st.is_empty():
		return _fail("no answer to clocking on")
	if not bool(st.get("on", false)):
		var need := String(st.get("need", ""))
		if need == "":
			return _fail("clocking on was refused with no reason", st)
		return _pass("clocking on refused: " + need, st)
	await _wait(GAP)
	var off := await _ask({"op": "shift", "on": false})
	if off.is_empty() or bool(off.get("on", true)):
		return _fail("clocked on, but clocking off did not answer on false", {"on": st, "off": off})
	return _pass("clocked on and off", {"on": st, "off": off})


func _check_officer() -> Dictionary:
	await _wait(GAP)
	var first := await _ask({"op": "state"})
	if first.is_empty():
		return _fail("no trash_shift_state within %d s" % int(WAIT))
	if not bool(first.get("feature", false)):
		return _skip("trash_shift is off on this server", first)
	if not net.feature_on("police"):
		return _fail("police is off on the server")
	if bool(first.get("on", false)):
		await _wait(GAP)
		await _ask({"op": "shift", "on": false})
	# on police duty first: the earlier officer checks go off duty again when they finish
	var from := _police_states.size()
	await _wait(GAP)   # the server takes one police duty request per 400 ms
	net.request("police", {"op": "duty", "on": true})
	var duty_seen := func() -> bool:
		for i in range(from, _police_states.size()):
			if bool((_police_states[i] as Dictionary).get("on_duty", false)):
				return true
		return false
	var on_duty := await _wait_for(duty_seen, 3.0)
	for _retry in 3:   # a dropped request: ask again
		if on_duty:
			break
		net.request("police", {"op": "duty", "on": true})
		on_duty = await _wait_for(duty_seen, 3.0)
	if not on_duty:
		await _police_off()
		return _fail("never went on police duty (is the account police? run_tester.py --officer)")
	await _wait(GAP)
	var st := await _ask({"op": "shift", "on": true})
	if bool(st.get("on", false)):
		await _wait(GAP)
		await _ask({"op": "shift", "on": false})
	var back_off: bool = await _police_off()
	if st.is_empty():
		return _fail("no answer to clocking on")
	if bool(st.get("on", false)):
		return _fail("an officer on duty could clock on a trash shift", st)
	if not back_off:
		return _fail("could not go off police duty again (police_state never said off duty)", st)
	var need := String(st.get("need", ""))
	if not need.begins_with("Police on duty"):
		return _fail("on police duty, but clocking on was refused for something else: " + need, st)
	return _pass("on police duty, refused: " + need, st)


## Goes off police duty and waits until police_state says so, then one more gap, so the next check's own police duty
## request is not dropped by the server's one-per-400 ms limit.
func _check_bin() -> Dictionary:
	if not net.feature_on("job_tools") or not net.feature_on("job_levels"):
		return _skip("job_tools or job_levels is off on the server: bins are vanilla")
	var st := await _ask({"op": "state"})
	if st.is_empty():
		return _fail("no trash_shift_state within %d s" % int(WAIT))
	var bins: Dictionary = st.get("bins", {}) if st.get("bins") is Dictionary else {}
	var data := {"state": st}
	if bins.is_empty():
		return _fail("trash_shift_state has no bins verdict (server job_tools.gd bin_access missing?)", data)
	var gate: Object = Engine.get_meta(&"hood_rp_bin_gate") if Engine.has_meta(&"hood_rp_bin_gate") else null
	if gate == null:
		return _fail("parts/bin_gate.gd is not loaded", data)
	var gated := int(gate.call(&"gate_all"))
	var total := get_tree().get_nodes_in_group(&"dumpster").size()
	data["dumpsters"] = total
	data["gated"] = gated
	var problems: Array[String] = []
	if total == 0:
		problems.append("no dumpster in the world to gate")
	elif gated != total:
		problems.append("%d of %d dumpsters carry the window gate" % [gated, total])
	if not bool(gate.call(&"active")):
		problems.append("the gate is not active although job_tools and job_levels are on")
	elif bool(gate.call(&"_may_open_here", null)):
		problems.append("the gate lets the game's instant loot window open")
	var why := String(bins.get("why", ""))
	if bool(bins.get("ok", false)):
		if not problems.is_empty():
			return _fail("; ".join(problems), data)
		return _pass("this account may open bins; %d dumpsters gated" % gated, data)
	if why == "":
		problems.append("refused with no line")
	elif why.length() > BIN_WHY_MAX:
		problems.append("the refusal is %d characters, not short: %s" % [why.length(), why])
	elif why.containsn("level") or why.containsn("jobs app"):
		problems.append("the refusal reads like a menu, not in character: %s" % why)
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("refused: \"%s\"; %d dumpsters gated" % [why, gated], data)


func _check_dispose() -> Dictionary:
	var gate: Object = Engine.get_meta(&"hood_rp_bin_gate") if Engine.has_meta(&"hood_rp_bin_gate") else null
	if gate == null:
		return _fail("parts/bin_gate.gd is not loaded")
	if not net.feature_on("city_bins") or not bool(gate.call(&"active")):
		return _skip("city_bins or job_tools is off: the game's own prompt")
	gate.call(&"gate_all")
	var bins := get_tree().get_nodes_in_group(&"dumpster")
	if bins.is_empty():
		return _fail("no dumpster in the world")
	var was: bool = bool(gate.get(&"_collector"))
	var problems: Array[String] = []
	for bin: Node in bins:
		var it: Object = bin.get(&"interactable")
		if it == null:
			continue
		gate.set(&"_collector", false)
		if String(it.call(&"get_prompt", null)) != String(hood.t("Dispose")) or String(gate.call(&"line_for", it.get_instance_id())) == "":
			problems.append("%s: says %s" % [bin.name, it.call(&"get_prompt", null)])
		gate.set(&"_collector", true)
		if String(it.call(&"get_prompt", null)) == String(hood.t("Dispose")) or String(gate.call(&"line_for", it.get_instance_id())) != "":
			problems.append("%s: says Dispose to a collector on shift" % bin.name)
	gate.set(&"_collector", was)
	if String(gate.call(&"line_for", get_instance_id())) != "":
		problems.append("the line shows on things that are no dumpster")
	return _pass("%d dumpsters say Dispose" % bins.size()) if problems.is_empty() else _fail("; ".join(problems))


## The server's own checks of the city's bins and perfume (modules/city_bins.gd run_selftest).
func _check_bins() -> Dictionary:
	if not net.feature_on("city_bins"):
		return _skip("city_bins is off on this server")
	await _wait(GAP)
	net.request("city_bins_selftest", {})
	if not await _wait_for(func() -> bool: return not _bins.is_empty(), WAIT):
		return _fail("no city_bins_selftest_result within %d s" % int(WAIT))
	var bad: Array = (_bins[-1].get("results", []) as Array).filter(func(r: Dictionary) -> bool: return not bool(r.get("ok", false)))
	return _pass("bins, pay and perfume all pass", _bins[-1]) if bad.is_empty() else _fail("failed: %s" % str(bad), _bins[-1])


## Asks the server's cargo selftest (one per 3 s: a recent answer is reused) and reports the rows named.
func _check_cargo(rows: Array) -> Dictionary:
	if _selftests.is_empty() or Time.get_ticks_msec() - _cargo_at > 3000:
		await _wait(GAP)
		var n := _selftests.size()
		net.request("cargo_selftest", {})
		var got: bool = await _wait_for(func() -> bool: return _selftests.size() > n, WAIT)
		if not got:
			return _fail("no cargo_selftest_result within %d s" % int(WAIT))
		_cargo_at = Time.get_ticks_msec()
	var res: Dictionary = _selftests[_selftests.size() - 1]
	var lines: Array[String] = []
	var bad: Array[String] = []
	for row: Variant in res.get("results", []):
		if not row is Dictionary:
			continue
		var r: Dictionary = row
		if not rows.has(String(r.get("name", ""))):
			continue
		var line := "%s: %s" % [String(r.get("name", "")), String(r.get("detail", ""))]
		lines.append(line)
		if not bool(r.get("ok", false)):
			bad.append(line)
	if lines.is_empty():
		return _fail("cargo_selftest_result has none of %s" % str(rows), res)
	if not bad.is_empty():
		return _fail("; ".join(bad), res)
	return _pass("; ".join(lines), res)


func _police_off() -> bool:
	await _wait(GAP)
	var from := _police_states.size()
	var off_seen := func() -> bool:
		for i in range(from, _police_states.size()):
			if not bool((_police_states[i] as Dictionary).get("on_duty", true)):
				return true
		return false
	var off: bool = false
	for _try in 3:
		net.request("police", {"op": "duty", "on": false})
		off = await _wait_for(off_seen, 3.0)
		if off:
			break
		await _wait(GAP)
	await _wait(GAP)
	return off


func _wait_for(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not bool(done.call()):
		if Time.get_ticks_msec() > end:
			return false
		await _wait(0.1)
	return true


## Sends a request and returns the next trash_shift_state, or {} after WAIT seconds.
func _ask(data: Dictionary) -> Dictionary:
	var n := _states.size()
	var waited := 0.0
	var next_ask := 0.0
	while waited < WAIT:   # asks again every second: the server takes one trash_shift request per 400 ms
		if waited >= next_ask:
			net.request("trash_shift", data)
			# only a state ask is repeated; anything else (clocking on or off) is sent once
			next_ask = next_ask + 1.0 if String(data.get("op", "")) == "state" else INF
		if _states.size() > n:
			return _states[_states.size() - 1]
		await _wait(0.2)
		waited += 0.2
	return {}


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
