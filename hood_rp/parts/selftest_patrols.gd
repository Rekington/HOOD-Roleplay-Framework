extends Node
## Tester checks for the Harbour Boys on patrol (J77; server modules/gang_patrols.gd, docs/gang_patrols.md), run by
## parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as parts/selftest_harbourcalm.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The server's checks use scratch groups and spawn nobody, so they also run while `gang_patrols` is off.
##
## Checks:
##   patrol_engine   gang_patrols_selftest: what they say before they act, where they walk, when a group starts, who is
##                   visited, orders and caps, that nothing names a holder, and the game pieces it leans on.
##   patrol_city     the same answer's look at the map and the caps now: districts without sidewalk or road are named.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["patrol_engine", "patrol_city"]
const ENGINE_CHECKS := ["talk", "corners", "plan", "visits", "orders", "secret", "game"]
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
	net.on("gang_patrols_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"patrol_engine":
			return await _check(ENGINE_CHECKS)
		"patrol_city":
			await get_tree().create_timer(GAP, true, false, true).timeout
			return await _check([CITY_CHECK])
	return _fail("no patrol check named " + check)


func _check(wanted: Array) -> Dictionary:
	var since := _answers.size()
	if not net.request("gang_patrols_selftest", {}):
		return _fail("could not ask gang_patrols_selftest (RP not active)")
	if not await _wait_for(_answers, since):
		return _fail("no gang_patrols_selftest_result within %.0f s (server without modules/gang_patrols.gd?)" % WAIT)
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
	return _pass(details[0] if details.size() == 1 else "the server's patrol checks all pass: %s" % ", ".join(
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
