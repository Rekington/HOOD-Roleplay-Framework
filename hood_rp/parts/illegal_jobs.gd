extends Node
## Illegal jobs, client side (F9.1; server modules/illegal_jobs.gd and illegal_runs.gd, docs/illegal_jobs.md). MIT, by Rekington.
## Shows and asks only:
## - The bar of a hand over (`illegal_step`), as the bars and the turf steps have it.
## - The pin of where to go next on the game's own map and compass, while a job is held (`illegal_jobs_state`), the way
##   parts/police_markers.gd puts a dispatch pin there. Only this client sees it.
## - In the Jobs app (views/jobs_levels.gd asks front_rows, page and key): while a job is held, one row "Other work" under the
##   blocks, and its page: the job, what to do now, where, the time left, and Drop (a second tap means it). No new icon.
## - The three items the jobs hand out, made with the same fields as on the server (illegal_runs.gd ITEMS).
## On a server that isn't ours nothing is sent here, so nothing shows.
## Game parts used: MapWindow.set_peer_marker, UIManager.player_name (through Engine meta hood_rp_marker_names), UITheme.

const META := &"hood_rp_illegal_jobs"
const NAMES_META := &"hood_rp_marker_names"    # parts/police_markers.gd
const PIN_KEY := 1900900005                     # its KEY_BASE + 9000 x KEY_STEP: the same red, never a player's
## Equal to hood_rp_server modules/illegal_runs.gd ITEMS.
const ITEMS := {
	"hood_rp_cash_bag": {"display_name": "Bag of cash", "description": "Somebody else's money. Not yours to open.", "category": 5,
		"max_stack": 5, "sell_value": 0, "buy_price": 0, "illegal": true, "is_scrappable": false,
		"tint": Color(0.2, 0.3, 0.2), "icon_shape": 0, "mesh_kind": 1, "mesh_size": Vector3(0.3, 0.2, 0.15)},
	"hood_rp_parcel": {"display_name": "Taped parcel", "description": "Wrapped tight in tape. Don't shake it.", "category": 5,
		"max_stack": 5, "sell_value": 0, "buy_price": 0, "illegal": true, "is_scrappable": false,
		"tint": Color(0.55, 0.42, 0.25), "icon_shape": 0, "mesh_kind": 1, "mesh_size": Vector3(0.25, 0.15, 0.2)},
	"hood_rp_black_bag": {"display_name": "Black bin bag", "description": "Heavy and tied shut. Nobody asks what is in it.",
		"category": 5, "max_stack": 10, "sell_value": 0, "buy_price": 0, "illegal": true, "is_scrappable": false,
		"tint": Color(0.08, 0.08, 0.08), "icon_shape": 0, "mesh_kind": 1, "mesh_size": Vector3(0.4, 0.5, 0.4)},
}
const SURE_MS := 5000

var hood
var net: Node
var _Row: GDScript
var _state := {}           # the server's last illegal_jobs_state
var _got_ms := 0           # when it came, for the time left
var _step := {}            # {seconds, from, label, stop, ms}
var _sure_ms := -100000    # Drop was tapped once at this time
var _sure_kind := ""       # on this job
var _pinned := false
var _hud: Control = null
var _label: Label = null
var _back: ColorRect = null
var _fill: ColorRect = null


func setup(hood_in, net_in: Node) -> void:
	hood = hood_in
	net = net_in
	Engine.set_meta(META, self)
	_Row = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("views/phone_row.gd"))
	for id: String in ITEMS:
		if not ItemDB.has_item(StringName(id)):
			hood.items.create(StringName(id), ITEMS[id], "hood_rp")
	net.on("illegal_jobs_state", _on_state)
	net.on("illegal_step", _on_step)
	net.active_changed.connect(func(on: bool) -> void:
		_state = {}
		_step = {}
		_show()
		_pin()
		if on:
			net.request("illegal_jobs", {"op": "state"}))
	hood.ui.add_hud(_make_hud, "hood_rp")


func _exit_tree() -> void:
	_state = {}
	_pin()
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _on_state(d: Variant) -> void:
	_state = d if d is Dictionary else {}
	_got_ms = Time.get_ticks_msec()
	_pin()
	_redraw_jobs()


func _on_step(d: Variant) -> void:
	_step = {}
	if d is Dictionary and bool((d as Dictionary).get("on", false)):
		var data := d as Dictionary
		_step = {"seconds": maxf(float(data.get("seconds", 5.0)), 0.5), "from": clampf(float(data.get("done", 0.0)), 0.0, 1.0),
			"label": String(data.get("label", "")), "stop": String(data.get("stop", "")), "ms": Time.get_ticks_msec()}
	_show()


## The job held, {} for none.
func held() -> Dictionary:
	var h: Variant = _state.get("held")
	return h if h is Dictionary and not (h as Dictionary).is_empty() and net != null and net.active else {}


# ------------------------------------------------------------------ the phone (views/jobs_levels.gd)

## Under the Jobs and Skills blocks: one row while a job is held, none otherwise.
func front_rows(open: Callable) -> Array:
	var h := held()
	if h.is_empty():
		return []
	var btn: Control = _Row.row("Other work", String(h.get("name", "")), Color(0.98, 0.80, 0.16), open)
	btn.set_meta(&"rp_id", "other_work")
	return [btn]


## Every job held, the one that runs out first in front (one of each kind at most).
func held_all() -> Array:
	var all: Variant = _state.get("all")
	if all is Array and not (all as Array).is_empty() and net != null and net.active:
		return all
	return [held()] if not held().is_empty() else []


## The page "Other work".
func page() -> Array:
	var out: Array = []
	if held_all().is_empty():
		out.append(_Row.para("Nothing on right now. Lenny at the old market has work, if you ask him.", PhoneWindow.DIM))
		return out
	for h: Dictionary in held_all():
		_job_rows(out, h)
	return out


func _job_rows(out: Array, h: Dictionary) -> void:
	out.append(_Row.row(String(h.get("name", "")), _pay_text(int(h.get("pay", 0))), Color(0.36, 0.86, 0.46)))
	if String(h.get("text", "")) != "":
		out.append(_Row.para(String(h["text"])))
	if String(h.get("place", "")) != "":
		out.append(_Row.row("Where", String(h["place"])))
	var left := _left(h)
	if left >= 0:
		out.append(_Row.row("Time left", _time(left), Color(0.98, 0.80, 0.16) if left > 60 else Color(0.95, 0.35, 0.3)))
	out.append(_Row.para("Paid in coin. Police can find what you carry.", PhoneWindow.DIM))
	var kind := String(h.get("kind", ""))
	var sure := _is_sure(kind)
	var drop: Button = _Row.action("Sure? Tap again to drop it" if sure else "Drop it", _drop.bind(kind), Color(0.95, 0.35, 0.3))
	drop.set_meta(&"rp_id", "illegal_drop")
	out.append(drop)


## Changes whenever the page must be drawn again.
func key() -> String:
	var out := ""
	for h: Dictionary in held_all():
		out += "%s|%s|%s|%d|%s;" % [String(h.get("kind", "")), String(h.get("text", "")), String(h.get("place", "")),
			int(_left(h) / 30), str(_is_sure(String(h.get("kind", ""))))]
	return out


func _is_sure(kind: String) -> bool:
	return _sure_kind == kind and Time.get_ticks_msec() - _sure_ms < SURE_MS


func _drop(kind: String) -> void:
	if _is_sure(kind):
		_sure_ms = -100000
		net.request("illegal_jobs", {"op": "drop", "kind": kind})
	else:
		_sure_kind = kind
		_sure_ms = Time.get_ticks_msec()
	_redraw_jobs()


func _left(h: Dictionary) -> int:
	var left := int(h.get("left", -1))
	if left < 0:
		return -1
	return maxi(left - int((Time.get_ticks_msec() - _got_ms) / 1000), 0)


static func _time(seconds: int) -> String:
	return "%d:%02d" % [int(seconds / 60), seconds % 60]


static func _pay_text(n: int) -> String:
	return "about $%d" % n if n > 0 else ""


func _redraw_jobs() -> void:
	var jobs: Variant = Engine.get_meta(&"hood_rp_jobs") if Engine.has_meta(&"hood_rp_jobs") else null
	if jobs is Object and is_instance_valid(jobs) and (jobs as Object).has_method(&"_redraw_all"):
		(jobs as Object).call(&"_redraw_all")


# ------------------------------------------------------------------ the pin

func _pin() -> void:
	var names: Variant = Engine.get_meta(NAMES_META) if Engine.has_meta(NAMES_META) else null
	var h: Dictionary = held() if not net.feature_on("job_rows") else {}   # parts/job_rows.gd pins every job
	var at: Variant = h.get("at")
	if h.is_empty() or not at is Array or (at as Array).size() < 3:
		if _pinned:
			MapWindow.set_peer_marker(PIN_KEY, Vector3.ZERO)
			if names is Dictionary:
				(names as Dictionary).erase(PIN_KEY)
			_pinned = false
		return
	if names is Dictionary:
		(names as Dictionary)[PIN_KEY] = String(h.get("place", "Job"))
	MapWindow.set_peer_marker(PIN_KEY, Vector3(float(at[0]), float(at[1]), float(at[2])))
	_pinned = true


# ------------------------------------------------------------------ the bar

func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpIllegalHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -200.0
	box.offset_right = 200.0
	box.offset_top = -190.0
	box.offset_bottom = -150.0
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


func _draw_step() -> void:
	if _step.is_empty() or not is_instance_valid(_hud):
		return
	var done := clampf(float(_step["from"]) + float(Time.get_ticks_msec() - int(_step["ms"])) / (float(_step["seconds"]) * 1000.0), 0.0, 1.0)
	_label.text = "%s   (%s)" % [String(hood.t(String(_step["label"]))).to_upper(), hood.t(String(_step["stop"]))]
	_fill.size = Vector2(_back.size.x * done, _back.size.y)


func _process(_delta: float) -> void:
	_draw_step()
