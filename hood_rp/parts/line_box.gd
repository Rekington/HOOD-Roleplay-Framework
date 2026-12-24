extends Node
## The line box on this computer (switches `line_box` and `line_cutting`; server hood_rp_server/modules/line_box.gd,
## docs/line_box.md). MIT, by Rekington. The window (the menu at a box, the puzzles, the Satchel 89, the dealer's list) is
## views/line_box.gd.
##
## - The power boxes, from the shared value `line_boxes` {on, cut, rows: [{id, kind, at, yaw, lamp, open, lock, own,
##   storey}]}. `own`: the game's breaker box hangs there already (a hallway), so only what we add is drawn: the lamp, the
##   padlock, the open door and the prompt. The others (a building without one, garages, shops) get the same breaker box
##   model from us. The lamp has a colour AND a shape: green a dot, amber a ring (open), red a cross (a failed cut), a slow
##   blinking dot (something inside), a dark dot (no power). Open, the door stands out. Locked, a padlock hangs under it.
##   The interact key on a box opens its menu (views/line_box.gd open_box).
## - The bar of a stage (line_box_step {on, seconds, done, label, stop}) at the bottom of the screen; walking off stops it
##   on the server.
## - The watch (line_box_watch {on, near, closest, partner}): how many people are within 30 m of the box, for who works it
##   and who keeps watch. Never who they are.
## - Hold the Satchel 89 and use it (the game's use key) to open its screen.
## Only looks and asks: nothing here decides anything, and on a server that isn't ours nothing happens.
## Game parts used, guarded: the breaker box model, BuildingInterior.storey_layer (the lamps of a floor), Interactable, WorldRuntime.current, UIManager (local_player, gameplay_has_focus,
## is_chat_composing), Inventory.selected_item_id, hood.items.derive, hood.ui.add_hud, UITheme.

const FEATURE := "line_box"
const SHARE_KEY := "line_boxes"
const ACTION := &"use_item"
const SATCHEL := &"hood_rp_satchel"
const VIEW_META := &"hood_rp_line_box"
const BOX_PREFIX := "RPLineBox_"
const BOX_SIZE := Vector3(0.354, 0.554, 0.164)   # the breaker box without its lever
const MODEL := "res://assets/Furniture/ApartmentFurniturePSX/props/breakerBox.glb"   # its front looks along +X, its back at 0
const SIDE := 0.06                 # the lever is on one side: the middle of the whole model is this much off
const INSIDE_VIEW := 30.0          # metres: a box in a hallway is not drawn from further
const REACH := 2.5
const BLINK := 1.2                 # seconds of the slow blink
const CHECK_EVERY := 2.0
## The items. Keep equal to hood_rp_server/modules/line_box.gd ITEMS.
const ITEMS := {
	"hood_rp_line_tester": {"base": "circuit_board", "fields": {"display_name": "Line Tester",
		"description": "A handheld with a dial, a speaker and two clips. Finds one line in a power box.", "illegal": false,
		"max_stack": 1, "sell_value": 40, "buy_price": 120, "is_scrappable": false, "unlock_tier": 0}},
	"hood_rp_box_padlock": {"base": "circuit_board", "fields": {"display_name": "Box Padlock",
		"description": "A small padlock for your building's power box.", "illegal": false,
		"max_stack": 5, "sell_value": 25, "buy_price": 80, "is_scrappable": false, "unlock_tier": 0}},
	"hood_rp_field_kit": {"base": "circuit_board", "fields": {"display_name": "Field Kit",
		"description": "A canvas roll: clip leads, a patch cord, spare screws, a nut driver. Five uses.", "illegal": true,
		"max_stack": 1, "sell_value": 90, "buy_price": 450, "is_scrappable": false, "unlock_tier": 0}},
	"hood_rp_satchel": {"base": "circuit_board", "fields": {"display_name": "Satchel 89",
		"description": "A fold out case with a small green screen. Hold it and use it to open it.", "illegal": true,
		"max_stack": 1, "sell_value": 300, "buy_price": 1800, "is_scrappable": false, "unlock_tier": 0}},
	"hood_rp_listen_box": {"base": "circuit_board", "fields": {"display_name": "Listening Box",
		"description": "A small black box with a clip and a battery. Its serial is filed off.", "illegal": true,
		"max_stack": 3, "sell_value": 120, "buy_price": 650, "is_scrappable": false, "unlock_tier": 0}},
	"hood_rp_radio_relay": {"base": "circuit_board", "fields": {"display_name": "Radio Relay",
		"description": "A brick with a short aerial. Its serial is filed off.", "illegal": true,
		"max_stack": 2, "sell_value": 160, "buy_price": 900, "is_scrappable": false, "unlock_tier": 0}},
}
const LAMPS := {"green": Color(0.25, 0.85, 0.35), "amber": Color(1.0, 0.7, 0.15), "red": Color(0.95, 0.2, 0.15),
	"blink": Color(0.25, 0.85, 0.35), "out": Color(0.1, 0.1, 0.1)}
const LAMP_WORDS := {"green": "green dot", "amber": "amber ring", "red": "red cross", "blink": "slow blinking dot", "out": "no light"}

## The host of one box: the game's Interactable calls activate_local on its parent when interact is pressed.
class LineBoxSpot extends Node3D:
	var id := ""
	var part: Object
	func activate_local(_player: Node) -> void:
		if part != null and is_instance_valid(part):
			part.call(&"_press", id)

var hood
var net: Node
var _rows := {}                    # box id -> {id, kind, at, yaw, lamp, open, lock}
var _spots := {}                   # box id -> LineBoxSpot
var _step := {}                    # {seconds, done, label, stop, ms}
var _watch := {}                   # {near, closest, partner}
var _left := CHECK_EVERY
var _blink := 0.0
var _hud: Control = null
var _label: Label = null
var _back: ColorRect = null
var _fill: ColorRect = null
var _watch_label: Label = null
var _grey: StandardMaterial3D = null


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	register_items(hood)
	net.shared_changed.connect(func(key: String, value: Variant) -> void:
		if key == SHARE_KEY:
			_take(value)
			_sync())
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_step = {}
			_watch = {}
		_take(net.shared(SHARE_KEY, {}))
		_sync()
		_show())
	net.on("line_box_step", _on_step)
	net.on("line_box_watch", _on_watch)
	hood.ui.add_hud(_make_hud, "hood_rp")


static func register_items(api) -> void:
	for id: String in ITEMS:
		var row: Dictionary = ITEMS[id]
		if ItemDB.has_item(StringName(id)) or not ItemDB.has_item(StringName(String(row["base"]))):
			continue
		api.items.derive(StringName(String(row["base"])), StringName(id), row["fields"], "hood_rp")


func _exit_tree() -> void:
	_rows.clear()
	_sync()


func _process(delta: float) -> void:
	_draw_bar()
	_blink += delta
	if _blink >= BLINK:
		_blink = 0.0
		_blink_lamps()
	_left -= delta
	if _left > 0.0:
		return
	_left = CHECK_EVERY
	_sync()


## {listed, spots, step, watch}: for the tester.
func report() -> Dictionary:
	var live := 0
	for id: String in _spots:
		if is_instance_valid(_spots[id]):
			live += 1
	return {"listed": _rows.size(), "spots": live, "step": not _step.is_empty(), "watch": not _watch.is_empty()}


# ------------------------------------------------------------------ the Satchel in the hand

func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not InputMap.has_action(ACTION) or not event.is_action_pressed(ACTION):
		return
	if net == null or not net.active or not net.feature_on(FEATURE):
		return
	if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus():
		return
	var me = UIManager.local_player
	if not me is Player or (me as Player).inventory == null or (me as Player).inventory.selected_item_id() != SATCHEL:
		return
	get_viewport().set_input_as_handled()
	net.request("line_box", {"op": "satchel"})


# ------------------------------------------------------------------ the server's word

func _on_step(data: Variant) -> void:
	if not data is Dictionary or not bool((data as Dictionary).get("on", false)):
		_step = {}
		_show()
		return
	var d: Dictionary = data
	_step = {"seconds": maxf(float(d.get("seconds", 1.0)), 0.5), "done": clampf(float(d.get("done", 0.0)), 0.0, 1.0),
		"label": str(d.get("label", "")), "stop": str(d.get("stop", "")), "ms": Time.get_ticks_msec()}
	_show()


func _on_watch(data: Variant) -> void:
	if not data is Dictionary or not bool((data as Dictionary).get("on", false)):
		_watch = {}
	else:
		var d: Dictionary = data
		_watch = {"near": int(d.get("near", 0)) if (d.get("near") is int or d.get("near") is float) else 0,
			"closest": int(d.get("closest", -1)) if (d.get("closest") is int or d.get("closest") is float) else -1,
			"partner": d.get("partner") is bool and bool(d["partner"])}
	_show()


func _take(value: Variant) -> void:
	_rows.clear()
	if not value is Dictionary or not bool((value as Dictionary).get("on", false)) or not (value as Dictionary).get("rows") is Array:
		return
	for row: Variant in (value as Dictionary)["rows"]:
		if not row is Dictionary:
			continue
		var r: Dictionary = row
		var at := _vec(r.get("at"))
		var id := str(r.get("id", ""))
		if id == "" or at == Vector3.ZERO:
			continue
		_rows[id] = {"id": id, "kind": str(r.get("kind", "home")), "at": at,
			"yaw": float(r.get("yaw", 0.0)) if (r.get("yaw") is float or r.get("yaw") is int) else 0.0,
			"lamp": str(r.get("lamp", "green")), "open": r.get("open") is bool and bool(r["open"]),
			"lock": r.get("lock") is bool and bool(r["lock"]), "own": r.get("own") is bool and bool(r["own"]),
			"storey": int(r.get("storey", -1)) if (r.get("storey") is int or r.get("storey") is float) else -1}


func _press(id: String) -> void:
	if net == null or not net.active:
		return
	var view = Engine.get_meta(VIEW_META) if Engine.has_meta(VIEW_META) else null
	if view != null and view.has_method(&"open_box"):
		view.call(&"open_box", id)
	else:
		net.request("line_box", {"op": "menu", "box": id})


func _prompt_for(_player: Node, id: String) -> String:
	var row: Dictionary = _rows.get(id, {})
	var lamp := str(row.get("lamp", "green"))
	return "%s (%s)" % [hood.t("Power box"), hood.t(String(LAMP_WORDS.get(lamp, lamp)))]


## The lamp's words, for the menu: "amber ring".
func lamp_words(id: String) -> String:
	var lamp := str((_rows.get(id, {}) as Dictionary).get("lamp", "green"))
	return String(LAMP_WORDS.get(lamp, lamp))


# ------------------------------------------------------------------ the boxes

func _sync() -> void:
	if not is_inside_tree():
		return
	var world: Node = null
	if WorldRuntime.current != null and is_instance_valid(WorldRuntime.current):
		world = WorldRuntime.current
	var live: bool = world != null and world.is_inside_tree() and net != null and bool(net.active) and bool(net.feature_on(FEATURE))
	for id: String in _spots.keys():
		var old: Variant = _spots[id]
		if live and _rows.has(id) and is_instance_valid(old) and (old as Node).is_inside_tree() \
				and (old as Node3D).global_position.distance_to((_rows[id] as Dictionary)["at"]) < 0.05:
			_dress(old as LineBoxSpot, _rows[id])
			continue
		_spots.erase(id)
		if is_instance_valid(old):
			(old as Node).queue_free()
	if not live:
		return
	for id: String in _rows:
		if _spots.has(id):
			continue
		var spot := _make_box(id, _rows[id])
		world.add_child(spot)
		spot.global_position = (_rows[id] as Dictionary)["at"]
		spot.rotation.y = float((_rows[id] as Dictionary)["yaw"])
		_dress(spot, _rows[id])
		_spots[id] = spot


func _make_box(id: String, row: Dictionary) -> LineBoxSpot:
	var spot := LineBoxSpot.new()
	spot.name = BOX_PREFIX + id.validate_node_name()
	spot.id = id
	spot.part = self
	if _grey == null:
		_grey = StandardMaterial3D.new()
		_grey.albedo_color = Color(0.48, 0.5, 0.5)
		_grey.roughness = 0.7
		_grey.metallic = 0.3
	if not bool(row.get("own", false)):
		spot.add_child(_make_body())
	var inside := MeshInstance3D.new()   # the dark of the open box
	inside.name = "Inside"
	var inside_mesh := BoxMesh.new()
	inside_mesh.size = Vector3(BOX_SIZE.x - 0.05, BOX_SIZE.y - 0.06, 0.004)
	inside.mesh = inside_mesh
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.05, 0.06)
	inside.material_override = dark
	inside.position = Vector3(0.0, 0.0, BOX_SIZE.z * 0.5 + 0.004)
	spot.add_child(inside)
	var door := MeshInstance3D.new()
	door.name = "Door"
	var door_mesh := BoxMesh.new()
	door_mesh.size = Vector3(BOX_SIZE.x, BOX_SIZE.y, 0.02)
	door.mesh = door_mesh
	door.material_override = _grey
	door.position = Vector3(0.0, 0.0, BOX_SIZE.z * 0.5 + 0.01)
	spot.add_child(door)
	var lock := MeshInstance3D.new()
	lock.name = "Padlock"
	var lock_mesh := BoxMesh.new()
	lock_mesh.size = Vector3(0.05, 0.06, 0.03)
	lock.mesh = lock_mesh
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.75, 0.6, 0.25)
	brass.metallic = 0.6
	lock.material_override = brass
	lock.position = Vector3(BOX_SIZE.x * 0.35, -BOX_SIZE.y * 0.5 - 0.04, BOX_SIZE.z * 0.5 + 0.02)
	spot.add_child(lock)
	var lamp := Node3D.new()
	lamp.name = "Lamp"
	lamp.position = Vector3(0.0, BOX_SIZE.y * 0.5 + 0.05, BOX_SIZE.z * 0.2)
	spot.add_child(lamp)
	var target := Interactable.new()
	target.name = "Interactable"
	target.display_name = "power box"
	target.verb = "Open"
	target.max_distance = REACH
	target.sound_on_interact = &""
	target.punch_on_interact = false
	target.prompt_provider = _prompt_for.bind(id)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = BOX_SIZE + Vector3(0.22, 0.1, 0.2)
	shape.shape = box_shape
	shape.position.x = SIDE
	target.add_child(shape)
	spot.add_child(target)
	if int(row.get("storey", -1)) >= 0:   # lit by its floor's lamps, not by the street
		for node: Node in spot.find_children("*", "GeometryInstance3D", true, false):
			(node as GeometryInstance3D).layers = BuildingInterior.storey_layer(int(row["storey"]))
			(node as GeometryInstance3D).visibility_range_end = INSIDE_VIEW
	return spot


## The game's breaker box, its back on the wall; a plain grey box should the model ever be gone.
func _make_body() -> Node3D:
	var packed: PackedScene = load(MODEL) as PackedScene if ResourceLoader.exists(MODEL) else null
	var model: Node3D = packed.instantiate() as Node3D if packed != null else null
	if model != null:
		model.name = "Body"
		model.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(0.0, 0.0, -BOX_SIZE.z * 0.5))
		return model
	var body := MeshInstance3D.new()
	body.name = "Body"
	var mesh := BoxMesh.new()
	mesh.size = BOX_SIZE
	body.mesh = mesh
	body.material_override = _grey
	return body


## The door, the padlock and the lamp as the row says.
func _dress(spot: LineBoxSpot, row: Dictionary) -> void:
	var door := spot.get_node_or_null(^"Door") as Node3D
	if door != null:
		var open := bool(row.get("open", false))
		door.visible = open   # shut, the model has its own
		(spot.get_node(^"Inside") as Node3D).visible = open
		door.rotation.y = -1.4 if open else 0.0
		door.position = Vector3(BOX_SIZE.x * 0.5 + 0.02, 0.0, BOX_SIZE.z * 0.5 + BOX_SIZE.x * 0.5) if open \
			else Vector3(0.0, 0.0, BOX_SIZE.z * 0.5 + 0.01)
	var lock := spot.get_node_or_null(^"Padlock") as Node3D
	if lock != null:
		lock.visible = bool(row.get("lock", false))
	var lamp := spot.get_node_or_null(^"Lamp") as Node3D
	if lamp == null:
		return
	var kind := str(row.get("lamp", "green"))
	if str(lamp.get_meta(&"kind", "")) == kind:
		return
	lamp.set_meta(&"kind", kind)
	for child: Node in lamp.get_children():
		lamp.remove_child(child)
		child.queue_free()
	var glow := StandardMaterial3D.new()
	glow.albedo_color = LAMPS.get(kind, LAMPS["green"])
	glow.emission_enabled = kind != "out"
	glow.emission = glow.albedo_color
	glow.emission_energy_multiplier = 1.6
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	match kind:
		"amber":
			var ring := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.022
			torus.outer_radius = 0.04
			ring.mesh = torus
			ring.rotation.x = PI * 0.5
			ring.material_override = glow
			lamp.add_child(ring)
		"red":
			for angle: float in [PI * 0.25, -PI * 0.25]:
				var bar := MeshInstance3D.new()
				var bar_mesh := BoxMesh.new()
				bar_mesh.size = Vector3(0.09, 0.018, 0.018)
				bar.mesh = bar_mesh
				bar.rotation.z = angle
				bar.material_override = glow
				lamp.add_child(bar)
		_:
			var dot := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.025
			sphere.height = 0.05
			dot.mesh = sphere
			dot.material_override = glow
			lamp.add_child(dot)


func _blink_lamps() -> void:
	for id: String in _spots:
		var spot: Variant = _spots[id]
		if not is_instance_valid(spot):
			continue
		var lamp := (spot as Node).get_node_or_null(^"Lamp") as Node3D
		if lamp == null:
			continue
		if str(lamp.get_meta(&"kind", "")) == "blink":
			lamp.visible = not lamp.visible
		else:
			lamp.visible = true


# ------------------------------------------------------------------ the bar and the watch

func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpLineBox"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -220.0
	box.offset_right = 220.0
	box.offset_top = -220.0
	box.offset_bottom = -150.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_watch_label = hood.ui.text("", false)
	_watch_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_watch_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_watch_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_watch_label)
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
	_hud.visible = not _step.is_empty() or not _watch.is_empty()
	_label.visible = not _step.is_empty()
	_back.visible = not _step.is_empty()
	_watch_label.visible = not _watch.is_empty()
	if not _watch.is_empty():
		var near := int(_watch["near"])
		var who: String = String(hood.t("Keeping watch") if bool(_watch["partner"]) else hood.t("Your watch"))
		if near <= 0:
			_watch_label.text = "%s: %s" % [who, hood.t("nobody within 30 m")]
		else:
			_watch_label.text = "%s: %d %s, %s %d m" % [who, near, hood.t("near"), hood.t("closest"), int(_watch["closest"])]
	_draw_bar()


func _draw_bar() -> void:
	if _step.is_empty() or not is_instance_valid(_hud):
		return
	var seconds := float(_step["seconds"])
	var gone := float(Time.get_ticks_msec() - int(_step["ms"])) / 1000.0
	if gone > seconds * (1.0 - float(_step["done"])) + 4.0:   # the server went quiet
		_step = {}
		_show()
		return
	var done := clampf(float(_step["done"]) + gone / seconds, 0.0, 1.0)
	var stop := str(_step["stop"])
	_label.text = String(hood.t(str(_step["label"]))).to_upper() + ("   (%s)" % hood.t(stop) if stop != "" else "")
	_fill.size = Vector2(_back.size.x * done, _back.size.y)


static func _vec(v: Variant) -> Vector3:
	if v is Array and (v as Array).size() >= 3:
		return Vector3(float((v as Array)[0]), float((v as Array)[1]), float((v as Array)[2]))
	return Vector3.ZERO
