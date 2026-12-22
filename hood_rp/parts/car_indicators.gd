extends Node
## Car indicators and hazard lights on this client (F12.5, docs/car_indicators.md; server: hood_rp_server
## modules/car_indicators.gd, the rules). MIT License, Copyright (c) 2026 Rekington. It only asks and draws.
##
## - Keys (parts/binds.gd, changeable in CONTROLS): Left and Right arrow switch an indicator, Down the hazards, only
##   while you drive. The server checks you are the driver.
## - The indicator turns off by itself: after steering its way for ARM_SECONDS, letting go of the steering sends "off".
## - Every car in the shared `car_indicators` within RANGE (the nearest MAX_CARS) gets four stand-in amber lamps at the
##   corners of its body box, a child node NODE_NAME of the car. The cars have no lamps of their own for it.
## - Inside a car that blinks: the game's own `slot_tick` on every half blink, and two arrows on the screen.
## Nothing happens on a server that is not ours or while the switch is off.
##
## Game pieces used, every one guarded: group "vehicle", vehicle.gd `_forward` (its nose in body space), `_mesh_shown`,
## is_occupant(peer); Player is_driving() / occupied_vehicle(); UIManager.local_player, is_chat_composing,
## gameplay_has_focus; Sfx.play_ui; actions move_left / move_right.

const FEATURE := "car_indicators"
const SHARED := "car_indicators"
const NODE_NAME := "HoodRpIndicators"
const LEFT := "l"
const RIGHT := "r"
const HAZARD := "h"
const LOOK_EVERY := 0.25       # seconds between two looks at which cars blink
const RANGE := 120.0           # metres from the camera
const MAX_CARS := 16
const ARM_SECONDS := 0.4       # steering this long one way arms the turn off
const STEER_IN := 0.5          # steering input that counts as turning
const STEER_BACK := 0.1        # and as let go
const HEIGHT_SHARE := 0.42     # lamps this far up the body box
const INSET := 0.14            # metres in from the side
const OUT := 0.03              # metres out from the front and back faces
const LAMP_SIZE := Vector3(0.18, 0.08, 0.05)
const AMBER := Color(1.0, 0.55, 0.05)
const LIGHT_ENERGY := 0.8
const LIGHT_RANGE := 1.6
const LIGHT_FADE_BEGIN := 30.0
const LIGHT_FADE_LENGTH := 10.0
const TICK_SOUND := &"slot_tick"
const TICK_DB := -18.0
const HUD_ON := Color(0.36, 0.86, 0.46)
const HUD_OFF := Color(0.36, 0.86, 0.46, 0.18)
const DEFAULT_BOX := AABB(Vector3(-0.9, 0.0, -2.2), Vector3(1.8, 1.4, 4.4))
const KEYS := {"indicator_left": "left", "indicator_right": "right", "hazards": "hazard"}

var hood
var net: Node
var _left := 0.0
var _built := {}               # car instance id -> {car, node, lamps: [[side, MeshInstance3D, OmniLight3D]]}
var _states := {}              # car instance id -> "l" | "r" | "h", the cars drawn now
var _lit := false              # the half of the blink we are in
var _mesh: BoxMesh
var _material: StandardMaterial3D
var _armed := 0.0              # seconds steered toward the indicator now on
var _ready_to_cancel := false
var _sent_off := ""            # the car path we asked to turn off, until its state changes
var _hud: Control = null
var _arrow_l: Label = null
var _arrow_r: Label = null
## Stand-in cars of the tester (parts/selftest_indicators.gd): Node3D -> state. Empty in play.
var test_cars := {}


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_car_indicators", self)
	_mesh = BoxMesh.new()
	_mesh.size = LAMP_SIZE
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = AMBER
	hood.ui.add_hud(_make_hud, "hood_rp")
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_clear_all())


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_car_indicators") and Engine.get_meta(&"hood_rp_car_indicators") == self:
		Engine.remove_meta(&"hood_rp_car_indicators")


func is_on() -> bool:
	return net != null and bool(net.active) and bool(net.feature_on(FEATURE))


func _shared() -> Dictionary:
	var value: Variant = net.shared(SHARED, {}) if net != null else {}
	return value if value is Dictionary else {}


func _blink() -> float:
	var blink: Variant = _shared().get("blink", 0.4)
	return clampf(float(blink), 0.2, 1.0) if blink is float or blink is int else 0.4


# ------------------------------------------------------------------ keys

func _unhandled_input(event: InputEvent) -> void:
	if not is_on() or event.is_echo() or not event.is_pressed():
		return
	var binds: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if not binds is Object or not is_instance_valid(binds):
		return
	if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus():
		return
	for id: String in KEYS:
		if bool((binds as Object).call(&"pressed", event, id)):
			if _driving() == null:
				return
			get_viewport().set_input_as_handled()
			net.request("car_indicator", {"op": String(KEYS[id])})
			return


## The car the local player drives, or null.
func _driving() -> Node3D:
	var me: Variant = UIManager.local_player if UIManager != null else null
	if not me is Player or not is_instance_valid(me) or not (me as Player).is_driving():
		return null
	return (me as Player).occupied_vehicle()


## The car the local player sits in (driver or not), or null.
func _riding() -> Node3D:
	var me: Variant = UIManager.local_player if UIManager != null else null
	if not me is Player or not is_instance_valid(me) or not (me as Player).is_in_vehicle():
		return null
	return (me as Player).occupied_vehicle()


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_left = LOOK_EVERY
		_look()
	var blink := _blink()
	var lit := fmod(Time.get_ticks_msec() / 1000.0, blink * 2.0) < blink
	if lit != _lit:
		_lit = lit
		for id: int in _built.keys():
			var row: Dictionary = _built[id]
			if is_instance_valid(row["car"]):
				show_state(row, String(_states.get(id, "")), lit)
		_tick_sound(lit)
	_draw_hud()
	_auto_off(delta)


## Which cars blink now: lamps on the nearest, off the rest.
func _look() -> void:
	var want := {}   # instance id -> [car, state, distance]
	var world: Node = WorldRuntime.current
	if is_on() and world != null and is_instance_valid(world) and world.is_inside_tree():
		var cars: Variant = _shared().get("cars", {})
		var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
		var from: Vector3 = cam.global_position if cam != null else Vector3.ZERO
		var found: Array = []
		if cars is Dictionary:
			for key: Variant in cars:
				var state: String = String(cars[key]) if cars[key] is String else ""
				if not key is String or not [LEFT, RIGHT, HAZARD].has(state):
					continue
				var car := _car_at(world, String(key))
				if car == null:
					continue
				var away: float = from.distance_to(car.global_position) if cam != null else 0.0
				if away <= RANGE:
					found.append([car, state, away])
		found.sort_custom(func(a: Array, b: Array) -> bool: return float(a[2]) < float(b[2]))
		for row: Array in found.slice(0, MAX_CARS):
			want[(row[0] as Node).get_instance_id()] = row
	for car: Variant in test_cars:
		if car is Node3D and is_instance_valid(car):
			want[(car as Node).get_instance_id()] = [car, String(test_cars[car]), 0.0]
	for id: int in _built.keys():
		if not want.has(id) or not is_instance_valid(_built[id]["car"]):
			_drop(id)
	_states = {}
	for id: int in want:
		var car: Node3D = want[id][0]
		_states[id] = String(want[id][1])
		if not _built.has(id):
			_built[id] = build_lamps(car)
		var row: Dictionary = _built[id]
		var shown: Variant = car.get(&"_mesh_shown")
		(row["node"] as Node3D).visible = (not (shown is bool)) or bool(shown)
		show_state(row, _states[id], _lit)


func _car_at(world: Node, path: String) -> Node3D:
	if path == "" or path.begins_with("/") or path.contains(".."):
		return null
	var node: Node = world.get_node_or_null(NodePath(path))
	if node == null or node.is_queued_for_deletion() or not node.is_in_group(Vehicle.GROUP) or not node is Node3D:
		return null
	return node as Node3D


func _drop(id: int) -> void:
	var row: Dictionary = _built[id]
	var node: Variant = row.get("node")
	if node is Node and is_instance_valid(node):
		(node as Node).queue_free()
	_built.erase(id)
	_states.erase(id)


func _clear_all() -> void:
	for id: int in _built.keys():
		_drop(id)
	_states = {}


# ------------------------------------------------------------------ the lamps

## Four lamps at the corners of the car's body box, hidden; {car, node, lamps: [[side, mesh, light]]}.
func build_lamps(car: Node3D) -> Dictionary:
	var old := car.get_node_or_null(NodePath(NODE_NAME))
	if old != null:
		old.free()
	var node := Node3D.new()
	node.name = NODE_NAME
	var fwd_v: Variant = car.get(&"_forward")
	var fwd: Vector3 = fwd_v if fwd_v is Vector3 else Vector3(0.0, 0.0, 1.0)
	fwd.y = 0.0
	if fwd.length() < 0.1:
		fwd = Vector3(0.0, 0.0, 1.0)
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var box := body_box(car)
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for i in 8:
		var p := box.get_endpoint(i)
		var q := Vector3(p.dot(right), p.y, p.dot(fwd))
		lo = lo.min(q)
		hi = hi.max(q)
	var mid_r := (lo.x + hi.x) * 0.5
	var mid_f := (lo.z + hi.z) * 0.5
	var half_w := maxf((hi.x - lo.x) * 0.5 - INSET, 0.1)
	var half_l := (hi.z - lo.z) * 0.5 + OUT
	var y := lo.y + (hi.y - lo.y) * HEIGHT_SHARE
	var turn := Basis(right, Vector3.UP, -fwd)
	var lamps: Array = []
	for corner: Array in [[LEFT, -1.0, 1.0], [RIGHT, 1.0, 1.0], [LEFT, -1.0, -1.0], [RIGHT, 1.0, -1.0]]:
		var side_sign: float = corner[1]
		var end_sign: float = corner[2]
		var at := right * (mid_r + side_sign * half_w) + fwd * (mid_f + end_sign * half_l) + Vector3.UP * y
		var mesh := MeshInstance3D.new()
		mesh.name = "Lamp"
		mesh.mesh = _mesh
		mesh.material_override = _material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.transform = Transform3D(turn, at)
		mesh.visible = false
		node.add_child(mesh)
		var light := OmniLight3D.new()
		light.name = "LampLight"
		light.light_color = AMBER
		light.light_energy = LIGHT_ENERGY
		light.omni_range = LIGHT_RANGE
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = LIGHT_FADE_BEGIN
		light.distance_fade_length = LIGHT_FADE_LENGTH
		light.position = at + fwd * end_sign * 0.15
		light.visible = false
		node.add_child(light)
		lamps.append([String(corner[0]), mesh, light])
	car.add_child(node)
	return {"car": car, "node": node, "lamps": lamps}


## The box of the car's collision shapes in body space, as vehicle.gd's own exit box; DEFAULT_BOX without any.
static func body_box(car: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for child: Node in car.get_children():
		var cs := child as CollisionShape3D
		if cs == null or cs.disabled or cs.shape == null:
			continue
		var part := cs.transform * cs.shape.get_debug_mesh().get_aabb()
		box = part if first else box.merge(part)
		first = false
	if first or not box.has_volume():
		return DEFAULT_BOX
	return box


## Lamps of one side lit (both for hazards) in the lit half of the blink, the rest dark.
static func show_state(row: Dictionary, state: String, lit: bool) -> void:
	for lamp: Array in row.get("lamps", []):
		var on: bool = lit and (state == HAZARD or state == String(lamp[0]))
		for i: int in [1, 2]:
			if is_instance_valid(lamp[i]):
				(lamp[i] as Node3D).visible = on


# ------------------------------------------------------------------ inside the car

func _inside_state() -> String:
	var car := _riding()
	if car == null:
		return ""
	return String(_states.get(car.get_instance_id(), ""))


func _tick_sound(lit: bool) -> void:
	if _inside_state() == "" or Sfx == null or not Sfx.has_sound(TICK_SOUND):
		return
	Sfx.play_ui(TICK_SOUND, TICK_DB, 1.0 if lit else 0.8)


## Letting go of the steering after a turn the indicator's way turns it off (not hazards).
func _auto_off(delta: float) -> void:
	var car := _driving()
	var state: String = String(_states.get(car.get_instance_id(), "")) if car != null else ""
	if state != LEFT and state != RIGHT:
		_armed = 0.0
		_ready_to_cancel = false
		_sent_off = ""
		return
	if not InputMap.has_action(&"move_left") or not InputMap.has_action(&"move_right"):
		return
	var steer := Input.get_axis(&"move_right", &"move_left")   # left is plus, as the game steers
	var toward: float = steer if state == LEFT else -steer
	if toward >= STEER_IN:
		_armed += delta
		_sent_off = ""
		if _armed >= ARM_SECONDS:
			_ready_to_cancel = true
		return
	_armed = 0.0
	if _ready_to_cancel and absf(steer) <= STEER_BACK:
		_ready_to_cancel = false
		var world: Node = WorldRuntime.current
		var path: String = String(world.get_path_to(car)) if world != null and world.is_ancestor_of(car) else ""
		if path != "" and _sent_off != path:
			_sent_off = path
			net.request("car_indicator", {"op": "off"})


func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpIndicatorHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	row.offset_left = -80.0
	row.offset_right = 80.0
	row.offset_top = -170.0
	row.offset_bottom = -120.0
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 60)
	root.add_child(row)
	_arrow_l = _arrow("<")
	_arrow_r = _arrow(">")
	row.add_child(_arrow_l)
	row.add_child(_arrow_r)
	_hud = root
	root.visible = false
	return root


func _arrow(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.custom_minimum_size = Vector2(36, 44)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 40)
	label.add_theme_color_override("font_color", HUD_OFF)
	return label


func _draw_hud() -> void:
	if not is_instance_valid(_hud):
		return
	var state := _inside_state()
	_hud.visible = state != ""
	if state == "":
		return
	draw_arrows(state, _lit)


## The arrows for a state and half of the blink (the tester calls it too).
func draw_arrows(state: String, lit: bool) -> void:
	if not is_instance_valid(_arrow_l) or not is_instance_valid(_arrow_r):
		return
	_arrow_l.add_theme_color_override("font_color", HUD_ON if lit and (state == LEFT or state == HAZARD) else HUD_OFF)
	_arrow_r.add_theme_color_override("font_color", HUD_ON if lit and (state == RIGHT or state == HAZARD) else HUD_OFF)
