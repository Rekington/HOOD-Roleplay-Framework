extends Node
## Power callouts on this computer (F9.3, feature `power_callouts`; server modules/power_callouts.gd, docs/power_callouts.md).
## MIT, by Rekington.
##
## - The lights near an open fault are out, for everybody: the shared value `power_callouts` {rows: [{id, kind, at, reach,
##   dark: [[x, y, z]]}]} names the street lamps; their light is hidden here while the fault is open and shown again after.
##   A lamp that is knocked down (parts/power_lines.gd holds it) is left to that part.
## - While this player is on Maintenance duty (power_callout_state {duty}), every fault gets a game Interactable at its
##   spot: "Repair power fault" with the interact key. Pressing it asks the server (`power_callout` {op: "repair", id}).
## - The repair's line and bar at the bottom of the screen while it runs (power_callout_state {working}); walking off
##   stops it on the server.
## Only looks and asks: nothing here decides anything, and on a server that isn't ours nothing happens.
## Game parts used, guarded: Knockable._cells (street lamps: _pole, _light, phase), Interactable, WorldRuntime.current.

const FEATURE := "power_callouts"
const SHARE_KEY := "power_callouts"
const CHECK_EVERY := 2.0
const CELL := 16.0
const MATCH_METRES := 0.6
const PHASE_STANDING := 0
const SPOT_PREFIX := "RPPowerCallout_"
const SPOT_HEIGHT := 2.2
const SPOT_RADIUS := 0.8
const SPOT_REACH := 3.5

## The host of one repair spot: the game's Interactable calls activate_local on its parent when interact is pressed.
class CalloutSpot extends Node3D:
	var id := ""
	var part: Object
	func activate_local(_player: Node) -> void:
		if part != null and is_instance_valid(part):
			part.call(&"_press", id)

var hood
var net: Node
var _rows: Array = []              # [{id, kind, at: Vector3, dark: [Vector3]}]
var _dark := {}                    # instance id -> lamp whose light is out here
var _spots := {}                   # fault id -> CalloutSpot
var _duty := false
var _working := {}                 # {id, seconds, left, ms}
var _left := CHECK_EVERY
var _hud: Control = null
var _label: Label = null
var _back: ColorRect = null
var _fill: ColorRect = null


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	net.shared_changed.connect(func(key: String, value: Variant) -> void:
		if key == SHARE_KEY:
			_take(value)
			_check())
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_duty = false
			_working = {}
		_take(net.shared(SHARE_KEY, {}))
		_check()
		_show())
	net.on("power_callout_state", _on_state)
	hood.ui.add_hud(_make_hud, "hood_rp")


func _exit_tree() -> void:
	_rows.clear()
	_duty = false
	_check()


func _process(delta: float) -> void:
	_draw_bar()
	_left -= delta
	if _left > 0.0:
		return
	_left = CHECK_EVERY
	_check()


## {listed, dark, spots, duty}: for the tester.
func report() -> Dictionary:
	var live := 0
	for id: String in _spots:
		if is_instance_valid(_spots[id]):
			live += 1
	return {"listed": _rows.size(), "dark": _dark.size(), "spots": live, "duty": _duty}


# ------------------------------------------------------------------ the server's word

func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	_duty = bool(d.get("feature", false)) and bool(d.get("duty", false))
	_working = {}
	var w: Variant = d.get("working")
	if w is Dictionary and not (w as Dictionary).is_empty():
		_working = {"id": String((w as Dictionary).get("id", "")), "seconds": maxf(float((w as Dictionary).get("seconds", 1.0)), 0.5),
			"left": maxf(float((w as Dictionary).get("left", 0.0)), 0.0), "ms": Time.get_ticks_msec()}
	_sync_spots()
	_show()


func _take(value: Variant) -> void:
	_rows.clear()
	if not value is Dictionary or not (value as Dictionary).get("rows") is Array:
		return
	for row: Variant in (value as Dictionary)["rows"]:
		if not row is Dictionary:
			continue
		var r: Dictionary = row
		var at := _vec(r.get("at"))
		if String(r.get("id", "")) == "" or at == Vector3.ZERO:
			continue
		var dark: Array = []
		if r.get("dark") is Array:
			for spot: Variant in r["dark"]:
				var v := _vec(spot)
				if v != Vector3.ZERO:
					dark.append(v)
		_rows.append({"id": String(r["id"]), "kind": String(r.get("kind", "")), "at": at, "dark": dark})


func _press(id: String) -> void:
	if net != null and net.active:
		net.request("power_callout", {"op": "repair", "id": id})


func _prompt_for(_player: Node, id: String) -> String:
	if not _working.is_empty() and String(_working["id"]) == id:
		return "Repairing, stay close"
	return "Repair power fault"


# ------------------------------------------------------------------ lights and spots

func _check() -> void:
	if not is_inside_tree():
		return
	var live: bool = net != null and bool(net.active) and bool(net.feature_on(FEATURE))
	var want := {}
	if live:
		for row: Dictionary in _rows:
			for at: Vector3 in row["dark"]:
				var lamp := _find_lamp(at)
				if lamp != null:
					want[lamp.get_instance_id()] = lamp
	for key: Variant in _dark.keys():
		if want.has(key):
			continue
		var old: Variant = _dark[key]
		_dark.erase(key)
		if is_instance_valid(old):
			_light(old as Node3D, true)
	for key: Variant in want:
		var lamp: Node3D = want[key]
		if int(lamp.get(&"phase")) == PHASE_STANDING:
			_light(lamp, false)
			_dark[key] = lamp
	_sync_spots()


## Only the light: the pole and its wires stay. A lamp that is not standing is power_lines.gd's.
func _light(lamp: Node3D, on: bool) -> void:
	if on and int(lamp.get(&"phase")) != PHASE_STANDING:
		return
	var light: Variant = lamp.get(&"_light")
	if light is Node3D:
		(light as Node3D).visible = on


func _sync_spots() -> void:
	var want := {}
	var world: Node = null
	if WorldRuntime.current != null and is_instance_valid(WorldRuntime.current):
		world = WorldRuntime.current
	if _duty and world != null and world.is_inside_tree() and net != null and net.active and net.feature_on(FEATURE):
		for row: Dictionary in _rows:
			want[String(row["id"])] = row["at"]
	for id: String in _spots.keys():
		var old: Variant = _spots[id]
		if want.has(id) and is_instance_valid(old) and (old as Node).is_inside_tree():
			continue
		_spots.erase(id)
		if is_instance_valid(old):
			(old as Node).queue_free()
	for id: String in want:
		if _spots.has(id):
			continue
		var spot := _make_spot(id)
		world.add_child(spot)
		spot.global_position = want[id]
		_spots[id] = spot


func _make_spot(id: String) -> CalloutSpot:
	var spot := CalloutSpot.new()
	spot.name = SPOT_PREFIX + id.validate_node_name()
	spot.id = id
	spot.part = self
	var target := Interactable.new()
	target.name = "Interactable"
	target.display_name = "power fault"
	target.verb = "Repair"
	target.max_distance = SPOT_REACH
	target.sound_on_interact = &""
	target.punch_on_interact = false
	target.prompt_provider = _prompt_for.bind(id)
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.height = SPOT_HEIGHT
	cylinder.radius = SPOT_RADIUS
	shape.shape = cylinder
	shape.position = Vector3(0.0, SPOT_HEIGHT * 0.5, 0.0)
	target.add_child(shape)
	spot.add_child(target)
	return spot


func _find_lamp(at: Vector3) -> Node3D:
	var cells: Variant = (Knockable as Script).get(&"_cells")
	if not cells is Dictionary:
		return null
	var cx := floori(at.x / CELL)
	var cz := floori(at.z / CELL)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var list: Variant = (cells as Dictionary).get(Vector2i(cx + dx, cz + dz))
			if not list is Array:
				continue
			for piece: Variant in list:
				if is_instance_valid(piece) and piece is Node3D and (piece as Node).get(&"_pole") is Node3D \
						and Vector2((piece as Node3D).global_position.x - at.x, (piece as Node3D).global_position.z - at.z).length() <= MATCH_METRES:
					return piece as Node3D
	return null


# ------------------------------------------------------------------ the bar

func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpPowerCallout"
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
	_hud.visible = not _working.is_empty()
	_draw_bar()


func _draw_bar() -> void:
	if _working.is_empty() or not is_instance_valid(_hud):
		return
	var seconds := float(_working["seconds"])
	var left := float(_working["left"]) - float(Time.get_ticks_msec() - int(_working["ms"])) / 1000.0
	if left < -3.0:   # the server went quiet
		_working = {}
		_show()
		return
	var done := clampf(1.0 - left / seconds, 0.0, 1.0)
	_label.text = "%s   (%s)" % [String(hood.t("Repairing the power fault")).to_upper(), hood.t("walk off to stop")]
	_fill.size = Vector2(_back.size.x * done, _back.size.y)


static func _vec(v: Variant) -> Vector3:
	if v is Array and (v as Array).size() >= 3:
		return Vector3(float((v as Array)[0]), float((v as Array)[1]), float((v as Array)[2]))
	return Vector3.ZERO
