extends Node
## Tester checks for the calm Harbour Boys (J77; server modules/harbour_calm.gd, docs/harbour_calm.md), run by
## parts/selftest.gd. MIT, by Rekington. Same shape as parts/selftest_witnesses.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The server's checks use scratch data and change nothing, so they also run while `calm_harbour_boys` is off.
##
## Checks:
##   calm_engine   harbour_calm_selftest: the table of who they mind, the pistol put away, whose rules hold for heist
##                 crews, and the game's scripts ask us.
##   calm_walks    harbour_walks_selftest (F8.1, modules/harbour_walks.gd): which shops they may take, how a group goes about
##                 it, who is stuck, the game's pieces; made-up data, also while `harbour_walks` is off.
##   calm_city     the same answer's look at the city now: only the right Harbour Boys are on watch, nobody while off.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["calm_engine", "calm_walks", "calm_city"]
const ENGINE_CHECKS := ["rule", "put_away", "today", "war", "patched"]
const WALK_CHECKS := ["shops", "course", "follow", "game"]
const CITY_CHECK := "city"
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0
const GAP := 3.2   # the server answers one ask per 3 s

var hood
var net: Node
var _on := false
var _answers: Array = []
var _walk_answers: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("harbour_calm_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))
	net.on("harbour_walks_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_walk_answers.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"calm_engine":
			return await _check(ENGINE_CHECKS)
		"calm_walks":
			return await _check(WALK_CHECKS, "harbour_walks", _walk_answers)
		"calm_city":
			await get_tree().create_timer(GAP, true, false, true).timeout
			return await _check([CITY_CHECK])
	return _fail("no calm check named " + check)


func _check(wanted: Array, module := "harbour_calm", answers: Array = _answers) -> Dictionary:
	var since := answers.size()
	if not net.request(module + "_selftest", {}):
		return _fail("could not ask %s_selftest (RP not active)" % module)
	if not await _wait_for(answers, since):
		return _fail("no %s_selftest_result within %.0f s (server without modules/%s.gd?)" % [module, WAIT, module])
	var d: Dictionary = answers[since]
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
	return _pass(details[0] if details.size() == 1 else "the server's Harbour Boy checks all pass: %s" % ", ".join(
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
