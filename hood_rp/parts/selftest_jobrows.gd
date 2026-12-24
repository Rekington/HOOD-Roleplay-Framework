extends Node
## Tester checks for the jobs in the quest list (docs/job_rows.md), run by parts/selftest.gd. MIT, by Rekington. Covers
## parts/job_rows.gd, patches/many_jobs.gd and the server's modules/job_rows.gd, api.gd.
##
## Inert for players: it only answers run_check(), and only in a --hood-rp-selftest run.
##
##   qrows_server   job_rows_selftest: a row's shape, every module that gives rows, two game jobs at once on the real path.
##   qrows_list     nine made up jobs: each in the game's quest list with its clock and its own pin, gone when they are gone.
##   qrows_hud      the HUD: the job that runs out first on top, six jobs and the count of the rest, every line on the screen.

const CHECKS := ["qrows_server", "qrows_list", "qrows_hud"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0
const PART := &"hood_rp_job_rows"
const MADE := 9

var hood
var net: Node
var _on := false
var _answers: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("job_rows_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_answers.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _out("skip", "not a selftest run")
	if check == "qrows_server":
		return await _server()
	var part: Object = Engine.get_meta(PART) if Engine.has_meta(PART) else null
	if part == null or QuestLog == null:
		return _out("fail", "parts/job_rows.gd or the quest list is not running")
	var bad: Array[String] = []
	part.call(&"_on_rows", {"on": true, "rows": _made(), "clocks": {}})
	if check == "qrows_list":
		_list(bad)
	else:
		await _hud(part, bad)
	part.call(&"_on_rows", {})
	for quest: Dictionary in QuestLog.tracker_quests():
		if String(quest.get("id", "")).begins_with("rpjob_selftest"):
			bad.append("a job that is over is still in the list")
			break
	net.request("job_rows", {"op": "state"})   # the real ones again
	return _out("pass" if bad.is_empty() else "fail", "%d jobs side by side" % MADE if bad.is_empty() else "; ".join(PackedStringArray(bad)))


## The later in the list, the sooner it runs out. The last one has no clock.
func _made() -> Array:
	var out: Array = []
	for i in MADE:
		out.append({"id": "selftest%d" % i, "title": "Job %d" % i, "text": "Go there, number %d." % i, "left": 900.0 - i * 60.0 if i < MADE - 1 else -1.0,
			"at": [100.0 + i * 20.0, 3.0, 40.0], "mark": "Place %d" % i})
	return out


func _server() -> Dictionary:
	var since := _answers.size()
	if not net.request("job_rows_selftest", {}):
		return _out("fail", "could not ask job_rows_selftest (RP not active)")
	var waited := 0.0
	while _answers.size() <= since and waited < WAIT:
		await _wait(0.2)
		waited += 0.2
	if _answers.size() <= since:
		return _out("fail", "no job_rows_selftest_result within %.0f s" % WAIT)
	var seen: Array = []
	for row: Dictionary in _answers[since].get("results", []):
		seen.append(String(row["name"]))
		if not bool(row["ok"]):
			return _out("fail", "%s: %s" % [row["name"], row["detail"]])
	for want: String in ["rows_shape", "rows_givers", "rows_many"]:
		if not seen.has(want):
			return _out("fail", "the server did not run " + want)
	return _out("pass", "passed on the server: " + ", ".join(PackedStringArray(seen)))


func _list(bad: Array[String]) -> void:
	var titles := {}
	for quest: Dictionary in QuestLog.tracker_quests():
		titles[String(quest.get("id", ""))] = String(quest.get("title", ""))
	var pins := {}
	for pin: Dictionary in QuestLog.active_waypoints():
		pins[String(pin.get("label", ""))] = true
	for i in MADE:
		var title := String(titles.get("rpjob_selftest%d" % i, ""))
		if title == "":
			bad.append("job %d is not in the list" % i)
		elif title.contains(":") != (i < MADE - 1):
			bad.append("the clock of job %d: %s" % [i, title])
		if not pins.has("Place %d" % i):
			bad.append("job %d has no pin" % i)


func _hud(part: Object, bad: Array[String]) -> void:
	var order: Array = part.call(&"hud_order", QuestLog.tracker_quests())
	var mine: Array = []
	var jobs := 0
	var more := false
	for quest: Dictionary in order:
		var id := String(quest.get("id", ""))
		more = more or id == "rpjob_more"
		if id.begins_with("rpjob_selftest"):
			mine.append(id)
		if id != "rpjob_more" and (id.begins_with("rpjob_") or id.begins_with("job_")):
			jobs += 1
	if jobs != 6 or not more:
		bad.append("%d jobs on the HUD, the rest %s" % [jobs, "counted" if more else "not counted"])
	if mine.is_empty() or mine[0] != "rpjob_selftest%d" % (MADE - 2):
		bad.append("not the most urgent first: " + str(mine))
	await _wait(0.6)
	var screen := get_viewport().get_visible_rect()
	var drawn := 0
	for tracker: Node in get_tree().get_nodes_in_group(&"quest_tracker"):
		var list: Variant = tracker.get(&"list")
		if not list is Node or not (tracker as CanvasItem).is_visible_in_tree():
			continue
		for label: Node in (list as Node).get_children():
			if label is Label and not label.is_queued_for_deletion() and String(label.get_meta(&"rp_quest", "")).begins_with("rpjob_selftest"):
				drawn += 1
				if not screen.encloses((label as Label).get_global_rect()):
					bad.append("off the screen: " + (label as Label).text)
	if drawn == 0:
		print("[HOOD RP selftest] qrows_hud: the HUD is not shown, only the order was checked")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


static func _out(status: String, detail: String) -> Dictionary:
	return {"status": status, "detail": detail, "data": {}}
