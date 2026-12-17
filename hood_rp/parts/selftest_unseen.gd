extends Node
## Tester checks for unseen spawns (J75; server modules/unseen_spawns.gd), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE).
## Same shape as parts/selftest_tilt.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). The server only asks its own check about places round us: nothing is spawned, moved or removed.
##
## Checks (CHECKS):
##   unseen_engine   the server's checks (unseen_selftest): every player counts as watching, two metres away is always
##                   seen, far away never, the strict distance refuses a car inside it, the sight line budget holds,
##                   every game spawner carries our question, and the spawners can reach the check.
##   unseen_city     with the feature on the spawners have asked at least once; the counts are in the result.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["unseen_engine", "unseen_city"]
const SELFTEST_ARG := "--hood-rp-selftest="
const ENGINE_CHECKS := ["unseen_player", "unseen_near", "unseen_far", "unseen_strict", "unseen_budget",
	"unseen_patches", "unseen_live"]
const WAIT := 5.0
const GAP := 3.2   # the server answers once per 3 s

var hood
var net: Node
var _on := false
var _engine: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("unseen_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"unseen_engine":
			return await _check_engine()
		"unseen_city":
			return await _check_city()
	return _fail("no unseen check named " + check)


func _check_engine() -> Dictionary:
	var d := await _ask()
	if d.is_empty():
		return _fail("no unseen_selftest_result within %d s" % int(WAIT))
	var results: Array = d.get("results", [])
	var names := PackedStringArray()
	for r: Variant in results:
		if r is Dictionary:
			names.append(String((r as Dictionary).get("name", "")))
			if not bool((r as Dictionary).get("ok", false)):
				return _fail("%s: %s" % [String(r["name"]), String(r.get("detail", ""))], d)
	for want: String in ENGINE_CHECKS:
		if not names.has(want):
			return _fail("the server ran no %s check" % want, d)
	return _pass("%d server checks pass: %s" % [results.size(), ", ".join(names)], d)


func _check_city() -> Dictionary:
	await get_tree().create_timer(GAP).timeout
	var d := await _ask()
	if d.is_empty():
		return _fail("no unseen_selftest_result within %d s" % int(WAIT))
	if not bool(d.get("on", false)):
		return _skip("feature unseen_spawns is off")
	var stats: Dictionary = d.get("stats", {})
	if int(stats.get("looks", 0)) <= 0:
		return _fail("no spawner asked anything", d)
	return _pass("%d questions, %d sight lines, %d out of budget, %d let go after a long wait, %d sales without a customer" % [
		int(stats.get("looks", 0)), int(stats.get("lines", 0)), int(stats.get("no_budget", 0)),
		int(stats.get("forced", 0)), int(stats.get("bodiless", 0))], d)


## The server's answer, {} when none came.
func _ask() -> Dictionary:
	var from := _engine.size()
	net.request("unseen_selftest", {})
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		if _engine.size() > from:
			return _engine[_engine.size() - 1]
		await get_tree().create_timer(0.2).timeout
	return {}


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
