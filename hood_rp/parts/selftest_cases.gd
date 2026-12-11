extends Node
## Tester checks for cargo cases and courier hires (views/cases.gd, parts/binds.gd, server modules/cases.gd and
## courier_hire.gd), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as parts/selftest_calls.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Checks that need a server feature skip (with the reason) while that feature is off.
##
## Checks (CHECKS):
##   case_bind            the action hood_rp_case_open exists and has a key (O unless binds.json moved it).
##   case_items           the three case items are known here and are carry-only.
##   case_list            cases {op: "list"} answers cases_state {view: "list"} with prices for s, m and l.
##   case_open_refused    opening a pickup path that is no case answers cases_state {view: "case", ok: false}.
##   case_hire_self       courier_hire offer to ourselves is refused (cases_result {op: "hire", ok: false}).
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["case_bind", "case_items", "case_list", "case_open_refused", "case_hire_self"]
const SELFTEST_ARG := "--hood-rp-selftest="
const CASE_IDS := ["hood_rp_case_s", "hood_rp_case_m", "hood_rp_case_l"]
const WAIT := 5.0

var hood
var net: Node
var _on := false
var _states: Array = []
var _results: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("cases_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))
		net.on("cases_result", func(d: Variant) -> void:
			if d is Dictionary:
				_results.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"case_bind":
			return _check_bind()
		"case_items":
			return _check_items()
		"case_list":
			return await _check_list()
		"case_open_refused":
			return await _check_open_refused()
		"case_hire_self":
			return await _check_hire_self()
	return _fail("no cases check named " + check)


func _check_bind() -> Dictionary:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds == null:
		return _fail("parts/binds.gd is not loaded")
	if not InputMap.has_action(&"hood_rp_case_open"):
		return _fail("no InputMap action hood_rp_case_open")
	var key: int = int(binds.key_of("case_open"))
	if key == KEY_NONE:
		return _fail("hood_rp_case_open has no key")
	return _pass("case_open on %s" % OS.get_keycode_string(key), {"key": OS.get_keycode_string(key),
		"default": key == KEY_O, "clash": binds.clashes().get("case_open", [])})


func _check_items() -> Dictionary:
	var data := {}
	for id: String in CASE_IDS:
		if not ItemDB.has_item(StringName(id)):
			return _fail("item %s is not registered" % id, data)
		var item = ItemDB.get_item(StringName(id))
		data[id] = {"name": item.display_name, "carry_only": item.is_carry_only()}
		if not item.is_carry_only():
			return _fail("item %s is not carry-only" % id, data)
	return _pass("three case items, all carry-only", data)


func _check_list() -> Dictionary:
	if not net.feature_on("cargo_cases"):
		return _skip("feature cargo_cases is off")
	var from := _states.size()
	net.request("cases", {"op": "list"})
	var got := await _wait_state(from, func(d: Dictionary) -> bool: return String(d.get("view", "")) == "list")
	if got.is_empty():
		return _fail("no cases_state list within %d s" % int(WAIT))
	var prices: Variant = got.get("prices", {})
	if not prices is Dictionary or not (prices as Dictionary).has("s") or not (prices as Dictionary).has("l"):
		return _fail("the list has no prices", got)
	return _pass("%d case(s), prices %s" % [(got.get("cases", []) as Array).size(), str(prices)], got)


func _check_open_refused() -> Dictionary:
	if not net.feature_on("cargo_cases"):
		return _skip("feature cargo_cases is off")
	var from := _states.size()
	await get_tree().create_timer(0.5).timeout   # the server takes one request per 400 ms
	net.request("cases", {"op": "open", "node": "/root/hood_rp_no_such_case"})
	var got := await _wait_state(from, func(d: Dictionary) -> bool: return String(d.get("view", "")) == "case")
	if got.is_empty():
		return _fail("no cases_state answer within %d s" % int(WAIT))
	if bool(got.get("ok", false)):
		return _fail("a path that is no case opened", got)
	return _pass("refused: %s" % String(got.get("reason", "")), got)


func _check_hire_self() -> Dictionary:
	if not net.feature_on("courier_hire"):
		return _skip("feature courier_hire is off")
	var from := _results.size()
	await get_tree().create_timer(0.5).timeout
	net.request("courier_hire", {"op": "offer", "peer": multiplayer.get_unique_id(), "price": 100, "dest": [1, 0, 1]})
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		for i in range(from, _results.size()):
			var r: Dictionary = _results[i]
			if String(r.get("op", "")) == "hire":
				if bool(r.get("ok", false)):
					return _fail("an offer to ourselves was accepted", r)
				return _pass("refused: %s" % String(r.get("text", "")), r)
		await get_tree().create_timer(0.2).timeout
	return _fail("no answer to the offer within %d s" % int(WAIT))


func _wait_state(from: int, want: Callable) -> Dictionary:
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		for i in range(from, _states.size()):
			var d: Dictionary = _states[i]
			if bool(want.call(d)):
				return d
		await get_tree().create_timer(0.2).timeout
	return {}


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
