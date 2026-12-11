extends Node
## Tester checks for the Dark web contracts starting with Lenny at the old market downstairs (server modules/darkweb.gd
## and modules/broker_casino.gd, features `darkweb` and `broker_casino`) and for the gun markets
## (modules/gun_markets.gd, feature `gun_markets`), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE).
## Design: docs/darkweb.md, docs/gun_markets.md. Same shape as parts/selftest_plates.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). The server answers `darkweb_test` only for the account named in rp_admin/darkweb_test.json
## (run_tester.py writes it for the run and removes it after).
##
## Checks (CHECKS, normal mode):
##   darkweb_lenny_casino   the server says Lenny stands at the old market (shared `broker_casino`: placed, his spot
##                          within NEAR m of the old market room). Skips while `broker_casino` is off. (The name is
##                          from v0.2.103, when he stood at the casino.)
##   darkweb_alert_casino   a corner round handed to us as a draw would (`darkweb_test` grant): the winner's alert
##                          names the old market and Lenny, and the job's first step is the game's fixed talk step
##                          "Meet Lenny at the old market" at Lenny's spot. Skips while `darkweb` is off.
##   darkweb_start_gate     the contract can't start away from the casino: after WAIT_GATE s far from Lenny the job
##                          is still on that first step (nothing counts, no packs handed over), and the phone's
##                          Contracts screen says to see Lenny there. Then the contract is dropped (`done`).
##   darkweb_legal_serial   a pistol handed over the way the legal gun dealer sells one (`gun_market_test` legal)
##                          carries a serial registered to us. Skips while `gun_markets` is off.
##   darkweb_illegal_no_serial  a pistol handed over the way the black market dealer sells one (`gun_market_test`
##                          illegal) carries no serial. Skips while `gun_markets` is off.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["darkweb_lenny_casino", "darkweb_alert_casino", "darkweb_start_gate", "darkweb_legal_serial",
	"darkweb_illegal_no_serial"]
const SELFTEST_ARG := "--hood-rp-selftest="
const CASINO := "old market"
const NEAR := 25.0
const WAIT := 20.0
const WAIT_GATE := 5.0

var hood
var net: Node
var _on := false
var _answers: Array = []   # every darkweb_test answer
var _gun_answers: Array = []   # every gun_market_test answer
var _alerts: Array = []    # every alert
var _states: Array = []    # every darkweb_state


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("darkweb_test", func(d: Variant) -> void:
			if d is Dictionary:
				_answers.append((d as Dictionary).duplicate(true)))
		net.on("gun_market_test", func(d: Variant) -> void:
			if d is Dictionary:
				_gun_answers.append((d as Dictionary).duplicate(true)))
		net.on("alert", func(d: Variant) -> void:
			if d is Dictionary:
				_alerts.append((d as Dictionary).duplicate(true)))
		net.on("darkweb_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if check == "darkweb_legal_serial" or check == "darkweb_illegal_no_serial":
		if not net.feature_on("gun_markets"):
			return _skip("the server has gun_markets off")
		return await _check_serial(check == "darkweb_legal_serial")
	if not net.feature_on("broker_casino"):
		return _skip("the server has broker_casino off")
	match check:
		"darkweb_lenny_casino":
			return await _check_lenny()
		"darkweb_alert_casino":
			return await _check_alert()
		"darkweb_start_gate":
			return await _check_gate()
	return _fail("no Dark web check named " + check)


# ------------------------------------------------------------------ checks

func _check_lenny() -> Dictionary:
	var placed := func() -> bool:
		var info: Variant = net.shared("broker_casino", {})
		return info is Dictionary and bool((info as Dictionary).get("placed", false))
	await _wait_for(placed, WAIT)
	var shared: Variant = net.shared("broker_casino", {})
	var info: Dictionary = shared if shared is Dictionary else {}
	var data := {"broker_casino": info}
	if not bool(info.get("placed", false)):
		return _fail("Lenny is not at the old market after %d s (server log: broker market)" % int(WAIT), data)
	var lenny := _vec(info.get("lenny", []))
	var market := _vec(info.get("market", []))
	if lenny == Vector3.INF:
		return _fail("no spot for Lenny in the shared state", data)
	if market == Vector3.INF:
		return _pass("Lenny is placed at the spot set in rp_admin/broker_casino.json (old market room not found)", data)
	var gap := Vector2(lenny.x - market.x, lenny.z - market.z).length()
	data["gap"] = gap
	if gap > NEAR:
		return _fail("Lenny stands %.1f m from the old market room (more than %d m)" % [gap, int(NEAR)], data)
	return _pass("Lenny stands at the old market, %.1f m from its middle (guards %d, buyers %d moved)" % [gap,
		int(info.get("guards", 0)), int(info.get("buyers", 0))], data)


func _check_alert() -> Dictionary:
	if not net.feature_on("darkweb"):
		return _skip("the server has darkweb off")
	var got := await _grant()
	var data := {"answer": got}
	if not bool(got.get("ok", false)):
		return _fail("no contract handed over: %s (rp_admin/darkweb_test.json must name this account)" %
			got.get("reason", "no answer"), data)
	var alert := await _won_alert()
	data["alert"] = alert
	var problems: Array[String] = []
	if not bool(got.get("casino", false)):
		problems.append("the contract was not sent to Lenny at the old market (Lenny not placed?)")
	var text := String(alert.get("text", got.get("alert", "")))
	if alert.is_empty():
		problems.append("no darkweb.won alert reached us")
	if not text.contains(CASINO) or not text.contains("Lenny"):
		problems.append("the alert does not name the old market and Lenny: %s" % text)
	var first: Dictionary = (got.get("held", {}) as Dictionary).get("first", {})
	if String(first.get("kind", "")) != "talk" or not bool(first.get("fixed", false)):
		problems.append("the first step is not the fixed talk step at Lenny: %s" % str(first))
	if not String(first.get("text", "")).contains(CASINO):
		problems.append("the first step does not name the old market: %s" % first.get("text", ""))
	var lenny := _vec((got.get("broker", {}) as Dictionary).get("lenny", []))
	var at := _vec(first.get("at", []))
	if lenny != Vector3.INF and at != Vector3.INF and at.distance_to(lenny) > 3.0:
		problems.append("the first step is %.1f m from Lenny's spot" % at.distance_to(lenny))
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("alert: %s" % text, data)


func _check_gate() -> Dictionary:
	if not net.feature_on("darkweb"):
		return _skip("the server has darkweb off")
	var now := await _ask("state")
	var data := {"before": now}
	if not now.has("held"):
		var got := await _grant()
		data["grant"] = got
		if not bool(got.get("ok", false)):
			return _fail("no contract to test: %s" % got.get("reason", "no answer"), data)
	await get_tree().create_timer(WAIT_GATE).timeout
	var later := await _ask("state")
	data["after"] = later
	var problems: Array[String] = []
	var held: Dictionary = later.get("held", {})
	if held.is_empty():
		problems.append("the contract is gone after %d s" % int(WAIT_GATE))
	else:
		if int(held.get("step", -1)) != 0 or not bool(held.get("waiting", false)):
			problems.append("the contract moved on without Lenny (step %s)" % str(held.get("step", -1)))
	var holding: Dictionary = (_states.back() as Dictionary).get("holding", {}) if not _states.is_empty() else {}
	data["holding"] = holding
	if String(holding.get("start_at", "")).find(CASINO) < 0:
		problems.append("the phone's contract state does not say to start at the old market: %s" % str(holding))
	var done := await _ask("done")
	data["done"] = done
	if done.has("held"):
		problems.append("the test contract is still held after done")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("still waiting for Lenny after %d s away from the old market; dropped again" % int(WAIT_GATE), data)


func _check_serial(legal: bool) -> Dictionary:
	var op := "legal" if legal else "illegal"
	var got := await _ask_gun(op)
	var data := {"answer": got}
	if not bool(got.get("ok", false)):
		return _fail("no test pistol: %s (rp_admin/darkweb_test.json must name this account)" %
			got.get("reason", "no answer"), data)
	var serial := int(got.get("serial", 0))
	if legal:
		if serial <= 0:
			return _fail("the legal pistol carries no serial: %s" % str(got.get("row", {})), data)
		var me := String((net.me as Dictionary).get("account", ""))
		if String(got.get("owner", "")) == "":
			return _fail("serial %d is not in the registry" % serial, data)
		if me != "" and String(got.get("owner", "")) != me:
			return _fail("serial %d is registered to %s, not to us (%s)" % [serial, got.get("owner", ""), me], data)
		return _pass("legal pistol: serial %d registered to %s (licensed dealer standing: %s)" % [serial,
			got.get("owner", ""), str(got.get("dealer", false))], data)
	if serial != 0 or (got.get("row", {}) as Dictionary).has("uses"):
		return _fail("the black market pistol carries a serial: %s" % str(got.get("row", {})), data)
	return _pass("black market pistol: no serial", data)


# ------------------------------------------------------------------ helpers

func _ask_gun(op: String) -> Dictionary:
	var from := _gun_answers.size()
	net.request("gun_market_test", {"op": op})
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		for i in range(from, _gun_answers.size()):
			if String((_gun_answers[i] as Dictionary).get("op", "")) == op:
				return _gun_answers[i]
		await get_tree().create_timer(0.25).timeout
	return {}


func _grant() -> Dictionary:
	var got := await _ask("grant", {"job": "weed_round"})
	if not bool(got.get("ok", false)) and String(got.get("reason", "")).contains("already"):
		await _ask("done")
		got = await _ask("grant", {"job": "weed_round"})
	return got


func _won_alert() -> Dictionary:
	var found := {}
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		for a: Dictionary in _alerts:
			if String(a.get("id", "")).begins_with("darkweb.won:"):
				found = a
		if not found.is_empty():
			return found
		await get_tree().create_timer(0.5).timeout
	return found


func _ask(op: String, extra: Dictionary = {}) -> Dictionary:
	var from := _answers.size()
	var data := {"op": op}
	data.merge(extra)
	net.request("darkweb_test", data)
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		for i in range(from, _answers.size()):
			if String((_answers[i] as Dictionary).get("op", "")) == op:
				return _answers[i]
		await get_tree().create_timer(0.25).timeout
	return {}


func _wait_for(done: Callable, seconds: float) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not bool(done.call()):
		if Time.get_ticks_msec() >= until:
			return false
		await get_tree().create_timer(0.5).timeout
	return true


static func _vec(v: Variant) -> Vector3:
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.INF


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
