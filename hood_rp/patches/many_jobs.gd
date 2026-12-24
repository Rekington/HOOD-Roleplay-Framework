## HOOD RP (hood_rp mod.json, docs/job_rows.md): several jobs per player in the game's own Jobs. The first job stays filed under
## the account key, the next ones under "<account key>#2", "#3" and so on, each with its own giver, van, boxes and marker. One
## of them is in front (__hood_rp_focus): the one taken or used last. The game's single job calls (job_for, _job_key, active)
## answer with that one. Client: _mine is the one in front, __hood_rp_more the others. MIT, by Rekington.
const HOOD_RP_SLOT := "#"

var __hood_rp_focus := {}        # server: account key -> the job key in front
var __hood_rp_more: Array = []   # client: this player's other jobs
var __hood_rp_marks_ms := 0


static func __hood_rp_base(key: String) -> String:
	return key.get_slice(HOOD_RP_SLOT, 0)


## Server: the keys of every job this account is on, their own ones first.
func __hood_rp_keys(member: String) -> Array[String]:
	var own: Array[String] = []
	var crewed: Array[String] = []
	if member.is_empty():
		return own
	for raw: Variant in _jobs:
		var key := String(raw)
		if key == member or __hood_rp_base(key) == member:
			own.append(key)
		elif ((_jobs[raw] as Dictionary).get("crew", []) as Array).has(member):
			crewed.append(key)
	own.append_array(crewed)
	return own


## Server: the key of the job in front, "" when they are on none.
func __hood_rp_front(member: String) -> String:
	var keys := __hood_rp_keys(member)
	if keys.is_empty():
		return ""
	var key := String(__hood_rp_focus.get(member, ""))
	return key if keys.has(key) else keys[0]


## Two jobs of one kind never run together: they would share a depot, a deposit and what counts for them.
static func __hood_rp_kind(job: Dictionary) -> String:
	if job.has("rp_police_job"):
		return "police"
	if job.has("rp_market"):
		return "market"
	return String(job.get("template", ""))


## Server: why this offer can't be taken beside the jobs they are on, "" when it can.
func __hood_rp_take_why(member: String, uid: int) -> String:
	for offer: Variant in _offers:
		if int((offer as Dictionary).get("uid", 0)) != uid:
			continue
		for key: String in __hood_rp_keys(member):
			if __hood_rp_kind(_jobs[key]) == __hood_rp_kind(offer):
				return "You're on that job already."
	return ""


func __hood_rp_free_key(member: String) -> String:
	if not _jobs.has(member):
		return member
	var n := 2
	while _jobs.has("%s%s%d" % [member, HOOD_RP_SLOT, n]):
		n += 1
	return "%s%s%d" % [member, HOOD_RP_SLOT, n]


## Server: every job of this player. Client: the local player's.
func __hood_rp_jobs(player: Player = null) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if NetUtil.is_server(self):
		for key: String in __hood_rp_keys(key_of(player) if player != null else _local_key()):
			out.append(_jobs[key])
		return out
	if not _mine.is_empty():
		out.append(_mine)
	for job: Variant in __hood_rp_more:
		if job is Dictionary and not (job as Dictionary).is_empty():
			out.append(job)
	return out


func __hood_rp_job(player: Player, uid: int) -> Dictionary:
	for job: Dictionary in __hood_rp_jobs(player):
		if int(job.get("uid", 0)) == uid:
			return job
	return {}


## Server: the key of this player's job with this uid, "" when it is not theirs.
func __hood_rp_key(player: Player, uid: int) -> String:
	for key: String in __hood_rp_keys(key_of(player)):
		if int((_jobs[key] as Dictionary).get("uid", 0)) == uid:
			return key
	return ""


## Server: puts this player's job in front. False when it is not theirs.
func __hood_rp_show(player: Player, uid: int) -> bool:
	if player == null:
		return false
	var key := __hood_rp_key(player, uid)
	if key.is_empty():
		return false
	var member := key_of(player)
	if __hood_rp_front(member) != key:
		__hood_rp_focus[member] = key
		_changed()
	__hood_rp_focus[member] = key
	return true


## Server: this player drops this one job, as the game's own cancel does.
func __hood_rp_drop(player: Player, uid: int) -> bool:
	if not __hood_rp_show(player, uid):
		return false
	server_cancel(player)
	return true


## Server: they talk to a giver: the job that giver stands for comes in front, the one to be paid first.
func __hood_rp_at_giver(giver: Node, player: Player) -> void:
	if giver == null or player == null or not NetUtil.is_server(self):
		return
	var uid := int(giver.get_meta(&"job_uid", 0))
	if uid > 0:
		__hood_rp_show(player, uid)
		return
	var serves := StringName(String(giver.get(&"serves")))
	var best := 0
	var rank := 0
	for job: Dictionary in __hood_rp_jobs(player):
		var template := StringName(String(job.get("template", "")))
		var step := _step_of(job)
		var kind := String(step.get("kind", ""))
		var worth := 1 if template == serves else 0
		if bool(step.get("fixed", false)) and (kind == PAYDAY or kind == "talk") and fixed_giver(template) == giver:
			worth = 3 if kind == PAYDAY else 2
		if worth > rank:
			rank = worth
			best = int(job.get("uid", 0))
	if best > 0:
		__hood_rp_show(player, best)


## Server: the one job a report of this player counts for: the job in front, else the first it fits. Never two.
func __hood_rp_match(member: String, matches: Array[String]) -> String:
	var front := __hood_rp_front(member)
	if matches.has(front):
		return front
	for key: String in __hood_rp_keys(member):
		if matches.has(key):
			return key
	return ""


## Server: the doors other players' jobs still have to pick.
func __hood_rp_others_doors(member: String) -> Array[Vector3]:
	var mine := __hood_rp_keys(member)
	var out: Array[Vector3] = []
	for raw: Variant in _jobs:
		if not mine.has(String(raw)):
			var job: Dictionary = _jobs[raw]
			out.append_array(_doors_to_pick(job, int(job.get("step", 0))))
	return out


func __hood_rp_own_door(door: Node, player: Player) -> bool:
	if door == null or player == null or not door.has_method(&"doorway_point"):
		return false
	var at: Vector3 = door.call(&"doorway_point")
	for job: Dictionary in __hood_rp_jobs(player):
		if _near_any(at, _doors_to_pick(job, int(job.get("step", 0))), ObjectiveDoorPick.MATCH_RADIUS):
			return true
	return false


func __hood_rp_state_for(peer: int) -> Dictionary:
	var own := _key_of_peer(peer)
	var front := __hood_rp_front(own)
	var held: Array = []
	for at: Vector3 in __hood_rp_others_doors(own):
		held.append([at.x, at.y, at.z])
	var more: Array = []
	for key: String in __hood_rp_keys(own):
		if key != front:
			var job: Dictionary = (_jobs[key] as Dictionary).duplicate()
			job["rp_lead"] = __hood_rp_base(key) == own
			more.append(job)
	return {"mine": _jobs.get(front, {}), "lead": front.is_empty() or __hood_rp_base(front) == own, "offers": _offers,
		"done": _done, "earned": _earned, "refresh": _refresh_left, "held": held, "rp_more": more}


func __hood_rp_take_more(data: Dictionary) -> void:
	var more: Variant = data.get("rp_more", [])
	__hood_rp_more = (more as Array).duplicate(true) if more is Array else []


# ---- client: the markers, the pins, the quest list and the phone

func __hood_rp_wanted_marks() -> Dictionary:
	var out := {}
	for job: Dictionary in __hood_rp_jobs():
		if _wants_marker(_step_of(job)):
			out["Job%d_%d" % [int(job.get("uid", 0)), int(job.get("step", 0))]] = job
	return out


func __hood_rp_marks_missing() -> bool:
	var now := Time.get_ticks_msec()
	if now < __hood_rp_marks_ms:
		return false
	__hood_rp_marks_ms = now + 250
	var host := _marker_host()
	if host == null:
		return false
	for mark: String in __hood_rp_wanted_marks():
		if not host.has_node(NodePath(mark)):
			return true
	return false


func __hood_rp_sync_markers() -> void:
	var host := _marker_host()
	var want := __hood_rp_wanted_marks() if host != null else {}
	for child: Node in _all_markers():
		if not want.has(String(child.name)):
			child.queue_free()
	for mark: String in want:
		if host.has_node(NodePath(mark)):
			continue
		var job: Dictionary = want[mark]
		var step := _step_of(job)
		var marker := JobMarker.new()
		marker.name = mark
		marker.set_meta(&"quest_no_save", true)
		marker.setup(int(job.get("uid", 0)), int(job.get("step", 0)), StringName(step.get("kind", "drop")),
			String(step.get("mark", "Job")), QuestLog.WAYPOINT_YELLOW)
		host.add_child(marker)
		marker.global_position = _vec(step["at"])


func __hood_rp_part() -> Object:
	var part: Variant = Engine.get_meta(&"hood_rp_job_rows") if Engine.has_meta(&"hood_rp_job_rows") else null
	return part as Object if part is Object and is_instance_valid(part) else null


## The quest list's rows: every game job of this player, then the rows of the RP jobs (parts/job_rows.gd).
func __hood_rp_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	_note_step()
	for job: Dictionary in __hood_rp_jobs():
		for entry: Dictionary in entries_of(job):
			entry["id"] = StringName("job_%d" % int(job.get("uid", 0)))
			out.append(entry)
	var part := __hood_rp_part()
	if part != null and part.has_method(&"tracker_rows"):
		for row: Variant in part.call(&"tracker_rows", out):
			if row is Dictionary:
				out.append(row)
	return out


## The pins of every job, each named after its row in the quest list.
func __hood_rp_pins() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for job: Dictionary in __hood_rp_jobs():
		for pin: Dictionary in waypoints_for(job):
			pin["quest"] = StringName("job_%d" % int(job.get("uid", 0)))
			out.append(pin)
	var part := __hood_rp_part()
	if part != null and part.has_method(&"pins"):
		for pin: Variant in part.call(&"pins"):
			if pin is Dictionary:
				out.append(pin)
	return out


func __hood_rp_has_kind(offer: Dictionary) -> bool:
	return __hood_rp_jobs().any(func(job: Dictionary) -> bool: return __hood_rp_kind(job) == __hood_rp_kind(offer))


## The phone's other jobs, under the one in front.
func __hood_rp_others() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var front := int(active().get("uid", 0))
	for job: Dictionary in __hood_rp_jobs():
		if int(job.get("uid", 0)) != front:
			out.append(job)
	return out


## Client: asks the server to put a job in front ("show") or to drop it ("drop").
func __hood_rp_ask(op: String, uid: int) -> void:
	var part := __hood_rp_part()
	if part != null and part.has_method(&"ask") and bool(part.call(&"ask", op, uid)):
		return
	if op == "drop":
		request_cancel()
