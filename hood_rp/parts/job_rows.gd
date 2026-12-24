extends Node
## Every job our mods give, in the game's own quest list (server modules/job_rows.gd, docs/job_rows.md). MIT, by Rekington.
## Shows and asks only:
## - The rows of `job_rows` stand in QuestLog's list beside the game's own jobs (patches/many_jobs.gd __hood_rp_rows), so on the
##   HUD top left, in the Quests tab and under the planner, each with the step they are at and the time left behind its name.
##   A clock of one of the game's own jobs goes on that job's row.
## - The clocks count down here once a second, on the label itself: nothing is sent and nothing rebuilt for it.
## - A pin for each row with a place (Jobs.active_waypoints), named after its row, so untracking a row takes its pin too.
## - The HUD's order (patches/many_jobs_hud.gd): the job that runs out first on top, then jobs without a clock, then the rest. Six
##   jobs at most stand on the HUD, the others are counted; the Quests tab has them all.
## On a server that isn't ours nothing is sent here, so nothing shows.
## Game parts used: QuestLog.quests_changed, _drop_waypoint_cache, WAYPOINT_YELLOW; the group quest_tracker and its `list`.

const META := &"hood_rp_job_rows"
const ID := "rpjob_"            # our rows; the game's own jobs are job_<uid>
const HUD_JOBS := 6
const SOON := 60.0              # seconds: the clock turns red
const REDRAW_MS := 30000        # the Quests tab's clocks: it draws only when the list changes
const RED := Color(0.95, 0.35, 0.3)

var hood
var net: Node
var _rows: Array[Dictionary] = []   # {id, title, text, at, mark}
var _ends := {}                     # row id -> msec it runs out
var _titles := {}                   # row id -> its title without the clock, from the last list
var _wait := 0.0
var _redraw_ms := 0


func setup(hood_in, net_in: Node) -> void:
	hood = hood_in
	net = net_in
	Engine.set_meta(META, self)
	net.on("job_rows", _on_rows)
	net.active_changed.connect(func(on: bool) -> void:
		_on_rows({})
		if on:
			net.request("job_rows", {"op": "state"}))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


## patches/many_jobs.gd: a game job in front ("show") or dropped ("drop"). False when our server can't hear it.
func ask(op: String, uid: int) -> bool:
	return net.active and net.feature_on("job_rows") and bool(net.request("job_rows", {"op": op, "uid": uid}))


func _on_rows(data: Variant) -> void:
	var d: Dictionary = data if data is Dictionary and bool((data as Dictionary).get("on", false)) else {}
	var now := Time.get_ticks_msec()
	_rows.clear()
	_ends.clear()
	for raw: Variant in d.get("rows", []):
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var id := ID + String(row.get("id", ""))
		var spot := Vector3.ZERO
		var at: Variant = row.get("at")
		if at is Array and (at as Array).size() == 3:
			spot = Vector3(float(at[0]), float(at[1]), float(at[2]))
		_rows.append({"id": id, "title": String(row.get("title", "")), "text": String(row.get("text", "")), "at": spot,
			"mark": String(row.get("mark", ""))})
		if float(row.get("left", -1.0)) >= 0.0:
			_ends[id] = now + int(float(row["left"]) * 1000.0)
	var clocks: Variant = d.get("clocks", {})
	if clocks is Dictionary:
		for uid: Variant in clocks:
			_ends["job_" + str(uid)] = now + int(float(clocks[uid]) * 1000.0)
	_changed()


func _changed() -> void:
	_redraw_ms = Time.get_ticks_msec()
	if QuestLog == null:
		return
	if QuestLog.has_method(&"_drop_waypoint_cache"):
		QuestLog.call(&"_drop_waypoint_cache")
	QuestLog.quests_changed.emit()


## Seconds left on a row, -1 without a clock.
func left_of(id: String) -> float:
	return maxf((int(_ends[id]) - Time.get_ticks_msec()) / 1000.0, 0.0) if _ends.has(id) else -1.0


static func clock(left: float) -> String:
	var s := ceili(left)
	if s >= 3600:
		return "%dh %02dm" % [s / 3600, (s % 3600) / 60]
	return "%d:%02d" % [s / 60, s % 60]


func _with_clock(id: String, title: String) -> String:
	var left := left_of(id)
	return title if left < 0.0 else "%s  ·  %s" % [title, clock(left)]


## patches/many_jobs.gd __hood_rp_rows: puts the clocks on the game's own jobs in `game`, and gives our rows in the list's shape.
func tracker_rows(game: Array) -> Array:
	_titles.clear()
	for entry: Variant in game:
		if entry is Dictionary:
			var id := String((entry as Dictionary).get("id", ""))
			_titles[id] = String((entry as Dictionary).get("title", ""))
			(entry as Dictionary)["title"] = _with_clock(id, _titles[id])
	var out: Array = []
	for row: Dictionary in _rows:
		var id := String(row["id"])
		_titles[id] = String(row["title"])
		var steps: Array = []
		if String(row["text"]) != "":
			steps.append({"id": StringName(id + "_step"), "text": row["text"], "description": "", "done": false, "optional": false, "key": &""})
		out.append({"id": StringName(id), "title": _with_clock(id, _titles[id]), "description": "", "objectives": steps, "story": false})
	return out


func pins() -> Array:
	var out: Array = []
	for row: Dictionary in _rows:
		if row["at"] != Vector3.ZERO:
			out.append({"id": StringName(String(row["id"])), "label": String(row["mark"]), "world": row["at"],
				"color": QuestLog.WAYPOINT_YELLOW, "quest": StringName(String(row["id"]))})
	return out


static func is_job(id: String) -> bool:
	return id.begins_with(ID) or id.begins_with("job_")


## patches/many_jobs_hud.gd: the list as the HUD shows it.
func hud_order(quests: Array) -> Array:
	var timed: Array = []
	var open: Array = []
	var rest: Array = []
	for quest: Variant in quests:
		if not quest is Dictionary:
			continue
		var id := String((quest as Dictionary).get("id", ""))
		if not is_job(id):
			rest.append(quest)
		elif not bool((quest as Dictionary).get("tracked", true)):
			continue   # untracked on the Quests tab: not on the HUD, and not counted there
		elif _ends.has(id):
			timed.append(quest)
		else:
			open.append(quest)
	timed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(_ends[String(a["id"])]) < int(_ends[String(b["id"])]))
	var jobs := timed + open
	if jobs.size() > HUD_JOBS:
		var more := jobs.size() - HUD_JOBS
		jobs.resize(HUD_JOBS)
		jobs.append({"id": &"rpjob_more", "title": String(hood.t("+%d more")) % more, "objectives": [], "tracked": true})
	return jobs + rest


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 1.0
	if _ends.is_empty() or not net.active:
		return
	if Time.get_ticks_msec() - _redraw_ms >= REDRAW_MS:
		_changed()
	for tracker: Node in get_tree().get_nodes_in_group(&"quest_tracker"):
		var list: Variant = tracker.get(&"list")
		if not list is Node or not is_instance_valid(list) or not (tracker as CanvasItem).visible:
			continue
		for label: Node in (list as Node).get_children():
			if not label is Label or not label.has_meta(&"rp_quest") or label.is_queued_for_deletion():
				continue
			var id := String(label.get_meta(&"rp_quest"))
			if _ends.has(id) and _titles.has(id):
				(label as Label).text = _with_clock(id, String(_titles[id]))
				if left_of(id) <= SOON:
					(label as Label).add_theme_color_override("font_color", RED)
