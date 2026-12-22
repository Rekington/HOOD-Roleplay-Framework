extends Node
## Tester checks for the NPC witnesses (J69; server modules/witnesses.gd, docs/witnesses.md), run by parts/selftest.gd.
## MIT, by Rekington. Same shape as parts/selftest_pawnbox.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The server's checks use scratch data and change nothing, so they also run while `witnesses` is off.
##
## Checks:
##   witness_engine   witnesses_selftest: the rules on scratch data all pass (who could see it, the caps, what a
##                    description may and may not hold, telling, the bribe, leaving and coming back, a restart,
##                    what the gang that holds a district is told, and that nobody else is, and who hears that
##                    somebody close by calls the police: calls.gd, police.gd).
##   witness_city     the same answer's look at the people in the city now: no shop staff, post keeper or body of
##                    another system could be a witness or be sent away.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["witness_engine", "witness_city"]
const ENGINE_CHECKS := ["sight", "caps", "words", "masked", "cars", "telling", "bribe", "leaving", "restart", "kinds",
	"never_staff", "gang", "calls", "minds"]
const CITY_CHECK := "city"
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0
const GAP := 3.2   # the server answers one ask per 3 s

var hood
var net: Node
var _on := false
var _answers: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("witnesses_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"witness_engine":
			return await _check(ENGINE_CHECKS)
		"witness_city":
			await get_tree().create_timer(GAP, true, false, true).timeout
			return await _check([CITY_CHECK])
	return _fail("no witness check named " + check)


func _check(wanted: Array) -> Dictionary:
	var since := _answers.size()
	if not net.request("witnesses_selftest", {}):
		return _fail("could not ask witnesses_selftest (RP not active)")
	if not await _wait_for(_answers, since):
		return _fail("no witnesses_selftest_result within %.0f s (server without modules/witnesses.gd?)" % WAIT)
	var d: Dictionary = _answers[since]
	var found := {}
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			found[String((r as Dictionary).get("name", ""))] = r
	var details: Array = []
	for want: String in wanted:
		if not found.has(want):
			return _fail("the server did not run %s" % want, d)
		var row: Dictionary = found[want]
		if not bool(row.get("ok", false)):
			return _fail("%s: %s" % [want, row.get("detail", "")], d)
		details.append(String(row.get("detail", "")))
	return _pass(details[0] if details.size() == 1 else "the server's witness checks all pass: %s" % ", ".join(
		PackedStringArray(wanted)), d)


func _wait_for(list: Array, since: int) -> bool:
	var waited := 0.0
	while list.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	return list.size() > since


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
