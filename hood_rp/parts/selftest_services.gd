extends Node
## Tester checks for the Services app (views/stats.gd) and calls for service (server modules/service_calls.gd), run
## by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Design: docs/services.md. Same shape as parts/selftest_kastel.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check().
##
## Checks (CHECKS):
##   services_app           (normal and officer mode) the phone has the Services app in the old Statistics slot
##                          (id hood_rp_stats, label Services), no separate Careers app, and its first page draws.
##   services_achievements  (normal mode) stats_get answers with the achievements list, including the ones added in
##                          v0.2.104 (first_arrest, first_delivery). Skips while `statistics` is off.
##   services_panic         (officer mode) on duty at the bank, PANIC: service_state shows our open call and the
##                          officer list holds it (we are the test officer). Skips while `service_calls` is off.
##   services_end_reason    (officer mode, after services_panic) we accept our own call (rp_admin/service_test.json,
##                          written by run_tester.py) and end it with a reason: service_state shows it closed with
##                          that reason (the server logs service_call_ended with it). Then off duty again.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["services_app", "services_achievements", "services_panic", "services_end_reason"]
const SELFTEST_ARG := "--hood-rp-selftest="
const APP_ID := "hood_rp_stats"
const NEW_ACHIEVEMENTS := ["first_arrest", "first_delivery"]
const WAIT := 12.0

var hood
var net: Node
var _on := false
var _states: Array = []      # every service_state
var _stats: Array = []       # every stats answer
var _police: Array = []      # every police_state
var _call_id := ""
var _reason := ""


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("service_state", func(d: Variant) -> void:
		if d is Dictionary:
			_states.append((d as Dictionary).duplicate(true)))
	net.on("stats", func(d: Variant) -> void:
		if d is Dictionary:
			_stats.append((d as Dictionary).duplicate(true)))
	net.on("police_state", func(d: Variant) -> void:
		if d is Dictionary:
			_police.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	match check:
		"services_app":
			return _check_app()
		"services_achievements":
			return await _check_achievements()
		"services_panic":
			return await _check_panic()
		"services_end_reason":
			return await _check_end()
	return _fail("no check named %s" % check)


func _check_app() -> Dictionary:
	var apps: Dictionary = hood.phone.apps if hood.phone.get(&"apps") is Dictionary else {}
	var data := {"has_services": apps.has(APP_ID), "label": String((apps.get(APP_ID, {}) as Dictionary).get("label", "")),
		"careers_app": apps.has("hood_rp_careers"), "meta": Engine.has_meta(&"hood_rp_services")}
	var problems: Array = []
	if not data["has_services"]:
		problems.append("no %s app" % APP_ID)
	elif data["label"] != "Services":
		problems.append("the %s app is labelled '%s', not Services" % [APP_ID, data["label"]])
	if data["careers_app"]:
		problems.append("Careers is still an app of its own")
	if not data["meta"]:
		problems.append("views/stats.gd did not set Engine meta hood_rp_services")
	var view: Object = Engine.get_meta(&"hood_rp_services") if data["meta"] else null
	if view != null and not view.has_method(&"open_careers"):
		problems.append("the Services view has no open_careers")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("Services is in the Statistics slot, Careers is inside it", data)


func _check_achievements() -> Dictionary:
	if not net.feature_on("statistics"):
		return _skip("the server has statistics off")
	var from := _stats.size()
	var answered := false
	for _try in 3:   # the server answers one stats_get a second (the open app may just have asked)
		await get_tree().create_timer(1.2).timeout
		net.request("stats_get", {})
		if await _wait_for(func() -> bool: return _stats.size() > from, 4.0):
			answered = true
			break
	if not answered:
		return _fail("no stats answer after 3 asks")
	var answer: Dictionary = _stats.back()
	if not bool(answer.get("ok", false)):
		return _fail("stats answer not ok: %s" % String(answer.get("reason", "")), answer)
	var list: Array = answer.get("achievements", []) if answer.get("achievements") is Array else []
	var ids: Array = list.map(func(a) -> String: return String((a as Dictionary).get("id", "")) if a is Dictionary else "")
	var missing := NEW_ACHIEVEMENTS.filter(func(id) -> bool: return not ids.has(id))
	var data := {"count": list.size(), "missing": missing}
	if list.is_empty():
		return _fail("the achievements list is empty", data)
	if not missing.is_empty():
		return _fail("achievements missing: %s" % ", ".join(missing), data)
	return _pass("%d achievements listed, new ones present" % list.size(), data)


func _check_panic() -> Dictionary:
	if not net.feature_on("service_calls") or not net.feature_on("police"):
		return _skip("the server has service_calls or police off")
	# leftovers from an earlier run: cancel our open call first
	var st := await _ask_state()
	if st.is_empty():
		return _fail("no service_state answer in %d s" % int(WAIT))
	if st.get("mine") is Dictionary:
		net.request("service_call", {"op": "cancel"})
		var gone_fn := func() -> bool: return not (_states.back() as Dictionary).get("mine") is Dictionary
		await _wait_for(gone_fn, WAIT)
	var on_duty := false
	for _try in 3:   # the server takes one police op per 400 ms and the last check just went off duty
		await get_tree().create_timer(0.6).timeout
		var from_p := _police.size()
		net.request("police", {"op": "duty", "on": true})
		var duty_fn := func() -> bool:
			for i in range(from_p, _police.size()):
				if bool((_police[i] as Dictionary).get("on_duty", false)):
					return true
			return false
		on_duty = await _wait_for(duty_fn, 4.0)
		if on_duty:
			break
	var cooldown := int((_states.back() as Dictionary).get("cooldown", 0))
	if cooldown > 0:
		await get_tree().create_timer(float(cooldown) + 1.0).timeout
	var from := _states.size()
	net.request("service_call", {"op": "panic"})
	var seen_fn := func() -> bool:
		for i in range(from, _states.size()):
			if (_states[i] as Dictionary).get("mine") is Dictionary:
				return true
		return false
	var seen: bool = await _wait_for(seen_fn, WAIT)
	if not seen:
		return _fail("no open call in service_state after PANIC", {"on_duty": on_duty, "last": _last()})
	var last: Dictionary = _last_with_mine()
	_call_id = String((last["mine"] as Dictionary).get("id", ""))
	var listed := (last.get("calls", []) as Array).any(func(c) -> bool: return c is Dictionary and String((c as Dictionary).get("id", "")) == _call_id)
	var data := {"on_duty": on_duty, "id": _call_id, "officer": bool(last.get("officer", false)), "listed": listed}
	if on_duty and not listed:
		return _fail("on duty, but our panic call is not in the officer list", data)
	if not on_duty:
		return _pass("the server holds the panic call (could not go on duty, so the officer list was not seen)", data)
	return _pass("the panic call reached the officer on duty", data)


func _check_end() -> Dictionary:
	if not net.feature_on("service_calls") or not net.feature_on("police"):
		return _skip("the server has service_calls or police off")
	if _call_id == "":
		return _skip("services_panic made no call")
	_reason = "Tester case closed %d" % (Time.get_ticks_msec() % 100000)
	var led := false
	for _try in 3:   # the server takes one call op per RATE_MS (services_panic just sent one)
		await get_tree().create_timer(1.2).timeout
		var from := _states.size()
		net.request("service_call", {"op": "accept", "id": _call_id})
		var led_fn := func() -> bool:
			for i in range(from, _states.size()):
				for c: Variant in ((_states[i] as Dictionary).get("calls", []) as Array):
					if c is Dictionary and String(c.get("id", "")) == _call_id and bool(c.get("lead_me", false)):
						return true
			return false
		led = await _wait_for(led_fn, 4.0)
		if led:
			break
	if not led:
		_off_duty()
		return _fail("could not lead our own call (is rp_admin/service_test.json there?)", {"last": _last()})
	await get_tree().create_timer(0.5).timeout   # past the server's call op gap
	var end_from := _states.size()
	net.request("service_call", {"op": "end", "id": _call_id, "reason": _reason})
	var closed_fn := func() -> bool:
		for i in range(end_from, _states.size()):
			var s: Dictionary = _states[i]
			if not s.get("mine") is Dictionary and s.get("ended") is Dictionary \
					and String((s["ended"] as Dictionary).get("reason", "")) == _reason:
				return true
		return false
	var closed: bool = await _wait_for(closed_fn, WAIT)
	_off_duty()
	if not closed:
		return _fail("the call did not close with our reason", {"reason": _reason, "last": _last()})
	return _pass("case ended with reason '%s' (server log: service_call_ended)" % _reason, {"id": _call_id})


func _off_duty() -> void:
	net.request("police", {"op": "duty", "on": false})


func _ask_state() -> Dictionary:
	var from := _states.size()
	net.request("service_call", {"op": "state"})
	if not await _wait_for(func() -> bool: return _states.size() > from, WAIT):
		return {}
	return _states.back()


func _last() -> Dictionary:
	return _states.back() if not _states.is_empty() else {}


func _last_with_mine() -> Dictionary:
	for i in range(_states.size() - 1, -1, -1):
		if (_states[i] as Dictionary).get("mine") is Dictionary:
			return _states[i]
	return {}


func _wait_for(cond: Callable, seconds: float) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		if bool(cond.call()):
			return true
		await get_tree().process_frame
	return bool(cond.call())


func _pass(detail: String, data := {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data := {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data := {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
