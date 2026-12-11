extends Node
## Tester checks for the job core of the jobs rework (server modules/job_levels.gd, job_tools.gd, job_depots.gd,
## data/job_kinds.gd), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Design:
## docs/research/jobs_rework/7-build-contract.md, "B4 Job core". Same shape as parts/selftest_calls.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). The server needs feature `job_levels` on.
##
## Checks (CHECKS, normal mode):
##   jobcore_titles       `job_levels` names the Electrician (id scrap) and the Trash Collector (id trash) levels:
##                        "Trainee Electrician", "Electrician", "Master Electrician" and "Trainee Trash Collector",
##                        "Trash Collector", "Senior Trash Collector". No job is called a Recycler.
##   jobcore_scrap_board  the scrap row says whether it has offers to take (`board`): false while power_grid is on,
##                        true while it is off; a bool either way (the field exists). The detail says which.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["jobcore_titles", "jobcore_scrap_board"]
const SELFTEST_ARG := "--hood-rp-selftest="
const TITLES := {
	"scrap": ["Trainee Electrician", "Electrician", "Master Electrician"],
	"trash": ["Trainee Trash Collector", "Trash Collector", "Senior Trash Collector"],
}
const WAIT := 10.0

var hood
var net: Node
var _on := false
var _levels: Array = []   # every job_levels message from the server, in order


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("job_levels", func(d: Variant) -> void:
			if d is Dictionary:
				_levels.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"jobcore_titles":
			return await _check_titles()
		"jobcore_scrap_board":
			return await _check_board()
	return _fail("no job core check named " + check)


func _check_titles() -> Dictionary:
	var levels := await _ask_levels()
	if levels.is_empty():
		return _fail("no job_levels answer with levels within %d s (is job_levels on?)" % int(WAIT))
	var data := {}
	for job: String in TITLES:
		var row: Variant = levels.get(job)
		if not row is Dictionary:
			return _fail("job_levels has no %s row" % job, levels)
		var got: Array = []
		var tiers: Variant = (row as Dictionary).get("tiers")
		if tiers is Array:
			for tier: Variant in tiers:
				if tier is Dictionary:
					got.append(String((tier as Dictionary).get("title", "")))
		data[job] = got
		if got != (TITLES[job] as Array):
			return _fail("%s titles are %s, expected %s" % [job, got, TITLES[job]], data)
	for job: Variant in levels:
		var tiers2: Variant = (levels[job] as Dictionary).get("tiers") if levels[job] is Dictionary else null
		if tiers2 is Array:
			for tier: Variant in tiers2:
				if tier is Dictionary and String((tier as Dictionary).get("title", "")).contains("Recycler"):
					return _fail("%s still has a Recycler title" % job, data)
	return _pass("Electrician and Trash Collector titles are in place", data)


func _check_board() -> Dictionary:
	var levels := await _ask_levels()
	if levels.is_empty():
		return _fail("no job_levels answer with levels within %d s (is job_levels on?)" % int(WAIT))
	var row: Variant = levels.get("scrap")
	if not row is Dictionary or not (row as Dictionary).get("board") is bool:
		return _fail("the scrap row has no board flag", {"scrap": row})
	var board: bool = bool((row as Dictionary)["board"])
	return _pass("scrap offers %s (power_grid %s)" % ["on the board" if board else "off the board",
		"off" if board else "on"], {"board": board})


## Asks the server for our levels and waits for the answer: the levels dictionary, or {} (none, or the feature off).
func _ask_levels() -> Dictionary:
	await get_tree().create_timer(1.1, true, false, true).timeout   # the server answers one ask per second
	var before := _levels.size()
	if not net.request("job_levels_get", {}):
		return {}
	var waited := 0.0
	while _levels.size() == before and waited < WAIT:
		await get_tree().create_timer(0.25, true, false, true).timeout
		waited += 0.25
	if _levels.size() == before:
		return {}
	var last: Dictionary = _levels[-1]
	var levels: Variant = last.get("levels")
	return levels if levels is Dictionary else {}


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
