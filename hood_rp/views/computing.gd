extends Node
## Computing Services and the LSSMD certificate on the phone (F11.2, feature switch `lssmd_cert`; server
## hood_rp_server/modules/lssmd.gd, design in docs/lssmd.md). MIT, by Rekington. Shows and asks only.
##
## No app of its own: the rows are drawn on the Computing page of the Services app (views/stats.gd asks rows, key, ask
## and chip), so the phone keeps nine icons. From the top:
##   - the exam, while one is being sat: the question, its three answers, the time left;
##   - your call to a tech: who, how far, and Call off, or Pay and Refuse once they say the job is done;
##   - calls to you (a tech): Accept or Pass; on the way: Show on map, Job done, Give up; then waiting for the pay;
##   - Call a tech: what it is about (four choices), then everybody on the list with their fee and how far;
##   - your LSSMD: the course (at the hardware store, with its bar) or, holding it, going on or off the list with your fee.
## The course's bar is a HUD of its own (`lssmd_step`), as the cleaner's.
## For other views: Engine.get_meta(&"hood_rp_computing") is this node; signal `changed` on every new state.
## Requests: `lssmd` {op, ...}; answers: an alert and `lssmd_state`.
## Game parts used: MapWindow.set_marker, hood.ui.add_hud / toast / text, UITheme.

signal changed

const FEATURE := "lssmd_cert"
const META := &"hood_rp_computing"
const ASK_GAP := 3.0
const FEE_STEP := 25
const GREEN := Color(0.36, 0.86, 0.46)
const RED := Color(0.86, 0.33, 0.30)
const YELLOW := Color(0.98, 0.80, 0.16)
const PLAIN := Color(0.92, 0.92, 0.86)
const WHAT_ORDER := ["computer", "network", "printer", "other"]

var hood
var net: Node
var _Row: GDScript
var _state := {}                # the server's last lssmd_state
var _got_ms := 0
var _asked_ms := -100000
var _what := "computer"         # what a call is about, picked before calling
var _fee_pick := 0              # the callout fee picked, 0 = the server's
var _step := {}                 # {seconds, from, label, stop, ms}
var _hud: Control = null
var _label: Label = null
var _back: ColorRect = null
var _fill: ColorRect = null


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	net.on("lssmd_state", func(data: Variant) -> void:
		if data is Dictionary:
			_state = data
			_got_ms = Time.get_ticks_msec()
			changed.emit())
	net.on("lssmd_step", _on_step)
	net.active_changed.connect(func(_on: bool) -> void:
		_state = {}
		_step = {}
		_asked_ms = -100000
		_show()
		changed.emit())
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features":
			if not net.feature_on(FEATURE):
				_state = {}
				_step = {}
				_show()
			_asked_ms = -100000
			changed.emit())
	hood.ui.add_hud(_make_hud, "hood_rp")


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ for views/stats.gd

func live() -> bool:
	return net != null and net.active and net.feature_on(FEATURE)


## Asks for lssmd_state, at most every ASK_GAP seconds.
func ask() -> void:
	if not live():
		return
	var now := Time.get_ticks_msec()
	if now - _asked_ms < int(ASK_GAP * 1000.0):
		return
	_asked_ms = now
	net.request("lssmd", {"op": "state"})


## Changes whenever the rows would. The exam's clock counts in whole minutes here; the rows say the minutes left.
func key() -> String:
	return "%s|%s|%s|%s|%s" % [str(live()), str(_state.hash()), _what, str(_fee_pick), str(_left() / 60)]


## A short word for the Services button: a call to you, your own call, or the exam waiting. [] for none.
func chip() -> Array:
	if not live():
		return []
	var jobs: Array = _state.get("jobs", []) if _state.get("jobs") is Array else []
	if not jobs.is_empty():
		return [hood.t("%d for you") % jobs.size(), YELLOW]
	if not _dict("mine").is_empty():
		return [hood.t("Called"), YELLOW]
	if not _dict("exam").is_empty():
		return [hood.t("Exam"), YELLOW]
	return []


func rows(_ui) -> Array[Control]:
	var out: Array[Control] = []
	if not live():
		out.append(_Row.para(hood.t("Computing Services are switched off on this server.")))
		return out
	if _state.is_empty():
		out.append(_Row.para(hood.t("Asking...")))
		return out
	var exam := _dict("exam")
	if not exam.is_empty():
		_exam_rows(out, exam)
		return out   # the exam takes the whole page while it runs
	var mine := _dict("mine")
	if not mine.is_empty():
		_mine_rows(out, mine)
	var jobs: Array = _state.get("jobs", []) if _state.get("jobs") is Array else []
	if not jobs.is_empty():
		_job_rows(out, jobs)
	if mine.is_empty():
		_call_rows(out)
	_cert_rows(out)
	return out


# ------------------------------------------------------------------ the rows

func _exam_rows(out: Array[Control], exam: Dictionary) -> void:
	var n := int(exam.get("n", 0))
	out.append(_Row.head(hood.t("LSSMD exam, question %d of %d") % [n + 1, int(exam.get("of", 0))]))
	out.append(_Row.para(hood.t(String(exam.get("text", "")))))
	var picks: Array = exam.get("picks", []) if exam.get("picks") is Array else []
	for k: int in picks.size():
		var btn: Button = _Row.action(hood.t(String(picks[k])), _send.bind("answer", {"q": n, "pick": k}))
		btn.name = "Answer%d" % k
		out.append(btn)
	out.append(_Row.row(hood.t("Time left"), hood.t("%d min") % ceili(float(_left()) / 60.0), PhoneWindow.DIM))
	out.append(_Row.para(hood.t("The fee is paid when the last answer is in. Stay in the store."), PhoneWindow.DIM))
	var stop: Button = _Row.action(hood.t("Leave the exam"), _send.bind("stop", {}))
	stop.name = "LeaveExam"
	out.append(stop)


func _mine_rows(out: Array[Control], mine: Dictionary) -> void:
	out.append(_Row.head(hood.t("Your call")))
	var tech := String(mine.get("tech", ""))
	var fee := _money(int(mine.get("fee", 0)))
	match String(mine.get("state", "")):
		"waiting":
			out.append(_Row.row(tech, hood.t("Calling"), YELLOW, Callable(), _what_name(String(mine.get("what", "")))))
			out.append(_named(_Row.action(hood.t("Call it off"), _send.bind("cancel", {})), "CallOff"))
		"coming":
			out.append(_Row.row(hood.t("%s is on the way") % tech, String(mine.get("far", "")), YELLOW, Callable(),
				hood.t("Fee %s, paid when the job is done") % fee))
			out.append(_named(_Row.action(hood.t("Call it off"), _send.bind("cancel", {})), "CallOff"))
		"paying":
			out.append(_Row.row(hood.t("Pay %s") % tech, fee, GREEN, Callable(), hood.t("They say the job is done.")))
			out.append(_Row.grid([
				{"id": "Pay", "title": hood.t("Pay"), "colour": GREEN, "press": _send.bind("pay", {})},
				{"id": "Refuse", "title": hood.t("Refuse"), "colour": RED, "press": _send.bind("refuse", {})}], {"columns": 2}))


func _job_rows(out: Array[Control], jobs: Array) -> void:
	out.append(_Row.head(hood.t("Calls for you")))
	for job: Variant in jobs:
		if not job is Dictionary:
			continue
		var j: Dictionary = job
		var id := int(j.get("id", 0))
		var who := String(j.get("caller", ""))
		var detail := "%s, %s" % [_what_name(String(j.get("what", ""))), _money(int(j.get("fee", 0)))]
		match String(j.get("state", "")):
			"waiting":
				out.append(_Row.row(who, String(j.get("far", "")), YELLOW, Callable(), detail))
				out.append(_Row.grid([
					{"id": "Accept%d" % id, "title": hood.t("Accept"), "colour": GREEN, "press": _send.bind("accept", {"id": id})},
					{"id": "Pass%d" % id, "title": hood.t("Pass"), "press": _send.bind("pass", {"id": id})}], {"columns": 2}))
			"coming":
				out.append(_Row.row(who, String(j.get("far", "")), GREEN, Callable(), detail))
				out.append(_Row.grid([
					{"id": "Map%d" % id, "title": hood.t("Show on map"), "press": _mark.bind(j.get("at"))},
					{"id": "Done%d" % id, "title": hood.t("Job done"), "colour": GREEN, "press": _send.bind("done", {})},
					{"id": "GiveUp%d" % id, "title": hood.t("Give up"), "colour": RED, "press": _send.bind("cancel", {})}], {"columns": 3}))
			"paying":
				out.append(_Row.row(who, hood.t("Paying"), YELLOW, Callable(), detail))
				out.append(_named(_Row.action(hood.t("Waive the fee"), _send.bind("cancel", {})), "Waive%d" % id))


func _call_rows(out: Array[Control]) -> void:
	out.append(_Row.head(hood.t("Call a tech")))
	var what: Dictionary = _state.get("what", {}) if _state.get("what") is Dictionary else {}
	var picks: Array = []
	for id: String in WHAT_ORDER:
		if what.has(id):
			picks.append({"id": "What_" + id, "title": hood.t(String(what[id])), "selected": _what == id, "press": _pick_what.bind(id)})
	if not picks.is_empty():
		out.append(_Row.grid(picks, {"columns": 2}))
	var techs: Array = _state.get("techs", []) if _state.get("techs") is Array else []
	if techs.is_empty():
		out.append(_Row.para(hood.t("Nobody is offering Computing Services right now."), PhoneWindow.DIM))
		return
	for t: Variant in techs:
		if not t is Dictionary:
			continue
		var tech: Dictionary = t
		var busy := bool(tech.get("busy", false))
		var press := Callable() if busy else _send.bind("call", {"to": int(tech.get("peer", 0)), "what": _what})
		var btn: Control = _Row.row(String(tech.get("name", "")), _money(int(tech.get("fee", 0))), GREEN if not busy else PhoneWindow.DIM,
			press, hood.t("On a job") if busy else String(tech.get("far", "")))
		btn.name = "Tech%d" % int(tech.get("peer", 0))
		out.append(btn)


func _cert_rows(out: Array[Control]) -> void:
	out.append(_Row.head(hood.t("Your LSSMD")))
	var cert := _dict("cert")
	if cert.is_empty():
		_course_rows(out)
		return
	out.append(_Row.row(hood.t("LSSMD certified"), hood.t("Held"), GREEN))
	var listed := bool(_state.get("listed", false))
	var fee := _fee()
	out.append(_Row.row(hood.t("Your callout fee"), _money(fee), PLAIN))
	out.append(_Row.grid([
		{"id": "FeeDown", "title": "- %s" % _money(FEE_STEP), "press": _move_fee.bind(-FEE_STEP)},
		{"id": "FeeUp", "title": "+ %s" % _money(FEE_STEP), "press": _move_fee.bind(FEE_STEP)}], {"columns": 2}))
	if not listed:
		out.append(_named(_Row.action(hood.t("Go on the list"), _send.bind("list", {"on": true, "fee": fee}), GREEN), "ListOn"))
		out.append(_Row.para(hood.t("Others in the city can call you for help with computers, networks and printers."), PhoneWindow.DIM))
		return
	out.append(_Row.row(hood.t("On the Computing Services list"), hood.t("Yes"), GREEN))
	if fee != int(_state.get("my_fee", fee)):
		out.append(_named(_Row.action(hood.t("Set the fee to %s") % _money(fee), _send.bind("list", {"on": true, "fee": fee})), "SetFee"))
	out.append(_named(_Row.action(hood.t("Come off the list"), _send.bind("list", {"on": false, "fee": 0})), "ListOff"))


func _course_rows(out: Array[Control]) -> void:
	out.append(_Row.para(hood.t("The LSSMD lets you offer Computing Services. The course and exam are held at the hardware store.")))
	out.append(_Row.row(hood.t("Sitting fee"), _money(int(_state.get("fee", 0))), PLAIN, Callable(),
		hood.t("Paid when the exam is marked")))
	out.append(_Row.row(hood.t("Course"), hood.t("%d min") % ceili(float(_state.get("course", 0)) / 60.0), PLAIN, Callable(),
		hood.t("Then %d questions, %d right to pass") % [int(_state.get("size", 0)), int(_state.get("pass", 0))]))
	if bool(_state.get("step", false)):
		out.append(_named(_Row.action(hood.t("Stop the course"), _send.bind("stop", {}), RED), "StopCourse"))
		return
	var wait := int(_state.get("wait", 0))
	if wait > 0:
		out.append(_Row.row(hood.t("Sit it again in"), hood.t("%d min") % ceili(float(wait) / 60.0), YELLOW))
		return
	out.append(_named(_Row.action(hood.t("Start the course"), _send.bind("course", {}), GREEN), "StartCourse"))


# ------------------------------------------------------------------ helpers

func _send(op: String, extra: Dictionary) -> void:
	var data := {"op": op}
	data.merge(extra)
	if not net.request("lssmd", data):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)


func _pick_what(id: String) -> void:
	_what = id
	changed.emit()


func _move_fee(by: int) -> void:
	_fee_pick = clampi(_fee() + by, int(_state.get("fee_min", 25)), int(_state.get("fee_max", 750)))
	changed.emit()


func _fee() -> int:
	return _fee_pick if _fee_pick > 0 else int(_state.get("my_fee", 0))


func _mark(at: Variant) -> void:
	if at is Array and (at as Array).size() == 3:
		MapWindow.set_marker(Vector3(float(at[0]), float(at[1]), float(at[2])))
		hood.ui.toast(hood.t("Marked on your map."), 1)


## Seconds left on the exam's clock, counted down from when the state came.
func _left() -> int:
	var exam := _dict("exam")
	if exam.is_empty():
		return 0
	return maxi(int(exam.get("left", 0)) - (Time.get_ticks_msec() - _got_ms) / 1000, 0)


func _dict(key: String) -> Dictionary:
	var v: Variant = _state.get(key)
	return v as Dictionary if v is Dictionary else {}


func _what_name(id: String) -> String:
	var what: Dictionary = _state.get("what", {}) if _state.get("what") is Dictionary else {}
	return hood.t(String(what.get(id, "Something else")))


static func _named(c: Control, name_of: String) -> Control:
	c.name = name_of
	return c


static func _money(n: int) -> String:
	return "$%d" % n


# ------------------------------------------------------------------ the course's bar

func _on_step(d: Variant) -> void:
	_step = {}
	if d is Dictionary and bool((d as Dictionary).get("on", false)):
		var data := d as Dictionary
		_step = {"seconds": maxf(float(data.get("seconds", 5.0)), 0.5), "from": clampf(float(data.get("done", 0.0)), 0.0, 1.0),
			"label": String(data.get("label", "")), "stop": String(data.get("stop", "")), "ms": Time.get_ticks_msec()}
	_show()


func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpLssmdHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -200.0
	box.offset_right = 200.0
	box.offset_top = -240.0
	box.offset_bottom = -200.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_label = hood.ui.text("", false)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_label)
	_back = ColorRect.new()
	_back.color = UITheme.PANEL_LIGHT
	_back.custom_minimum_size = Vector2(320, 8)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_back)
	_fill = ColorRect.new()
	_fill.color = UITheme.ACCENT
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.size = Vector2(0, 8)
	_back.add_child(_fill)
	_hud = root
	_show()
	return root


func _show() -> void:
	if not is_instance_valid(_hud):
		return
	_hud.visible = not _step.is_empty()
	_draw_step()


func _process(_delta: float) -> void:
	if not _step.is_empty():
		_draw_step()


func _draw_step() -> void:
	if _step.is_empty() or not is_instance_valid(_hud):
		return
	var done := clampf(float(_step["from"]) + float(Time.get_ticks_msec() - int(_step["ms"])) / (float(_step["seconds"]) * 1000.0),
		0.0, 1.0)
	_label.text = "%s   (%s)" % [String(hood.t(String(_step["label"]))).to_upper(), hood.t(String(_step["stop"]))]
	_fill.size = Vector2(_back.size.x * done, _back.size.y)
