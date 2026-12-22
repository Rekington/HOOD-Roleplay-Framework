extends Node
## What lies at a scene, as things you can look at, pick up, wipe off or bag (J39). MIT License, Copyright (c) 2026
## Rekington. Server: hood_rp_server data/evidence_objects.gd. Docs: docs/investigations.md "What lies there", "Hands on".
##
## Shows and asks only. The server says what lies near us and where (`investigations_objects`), never whose it is, and
## checks every press. Does nothing on a server that isn't ours: no message, no object.
##
## - Every piece is drawn here under WorldRuntime.current: a small model (views/evidence_shapes.gd), the game's own blood
##   (BloodDecals textures), a hand print, or the item's own model for a gun or goods. Nothing is solid. A world that comes
##   back, a chunk that loads late and a player who joins late get the same things at the same places.
## - Looking at one lights it up and shows the game's own prompt. The interact key does the one thing that can be done:
##   pick it up, wipe it, or bag it for an officer on duty. One press, one piece. No bar.
## - The key of `case_open` (O) examines it: it is held up before us with what can be told by looking.
## - `investigations_took`: a piece flies into the hands of whoever took it, for everybody near.
## - `investigations_lay`: something is put down at a scene the same way, with presses at the spot the server gives.
##
## COST: a piece is at most 4 nodes (itself, its model or decal, the prompt's area and shape; a gun's own model a few
## more), the server shows one player 80 pieces at most (`objects_max`) and MOST is the limit here: 320 nodes, no shadows,
## no script of their own, nothing drawn farther than SEEN. Equal pieces share one mesh.
##
## Game pieces used: WorldRuntime.current, local_fx; Interactable (as views/newspaper_stands.gd); InteractionController.focused;
## Placeholder.drop_visual_for; ItemFly.into_player; BloodDecals warm, _textures, _live, _release; BuildingInterior.INTERIOR_MASK;
## NetUtil.player_for_peer; ArmsViewmodel.play_push; Sfx.play_at; ItemDB.

const META := &"hood_rp_evidence"
const CASING := &"hood_rp_shell_casings"
## Equal to hood_rp_server data/evidence_objects.gd CASING_FIELDS.
const CASING_FIELDS := {
	"display_name": "Shell Casings",
	"description": "Empty brass. A search finds it. Get rid of it somewhere else.",
	"category": 0,              # ItemData.Category.MATERIAL
	"max_stack": 60,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"tint": Color(0.80, 0.62, 0.26),
	"icon_shape": 4,            # ItemData.IconShape.BAR
	"mesh_kind": 2,             # ItemData.MeshKind.ROD
	"mesh_size": Vector3(0.02, 0.05, 0.02),
}
const MOST := 100              # pieces drawn at most, whatever the server says
const SEEN := 28.0             # metres
const EVERY := 2.0
const GAP_MS := 350            # between two presses; the server has its own (press_gap)
const LOOK_MS := 8000
const LOOK_MOVE := 1.2
const EXAMINE := "  [hood_rp_case_open] Examine"
const GLOW := Color(1.0, 0.92, 0.6, 0.22)
## what -> [one, several, how it is handled, how wide the prompt's box is, how high]
const WHATS := {
	"casing": ["Shell casing", "%d shell casings", "Pick up", 0.15, 0.14],
	"blood": ["Blood", "Blood", "Wipe", 0.8, 0.08],
	"print": ["Hand print", "Hand print", "Wipe", 0.2, 0.1],
	"lock": ["Broken lock", "Broken lock", "Pick up", 0.18, 0.16],
	"screw": ["Loose screw", "Loose screw", "Pick up", 0.15, 0.14],
	"coins": ["Spilled coins", "Spilled coins", "Pick up", 0.18, 0.14],
	"band": ["Torn paper band", "Torn paper band", "Pick up", 0.2, 0.14],
	"shaving": ["Metal shavings", "Metal shavings", "Pick up", 0.18, 0.14],
	"board": ["Circuit board", "Circuit board", "Pick up", 0.2, 0.15],
	"wire": ["Cut wire", "Cut wire", "Pick up", 0.2, 0.14],
	"glass": ["Broken glass", "Broken glass", "Pick up", 0.2, 0.14],
	"paint": ["Flakes of paint", "Flakes of paint", "Pick up", 0.18, 0.14],
	"scrap": ["Torn cloth", "Torn cloth", "Pick up", 0.2, 0.14],
	"button": ["A button", "A button", "Pick up", 0.15, 0.14],
	"sheet": ["The wash log", "The wash log", "Fix a line", 0.3, 0.12],
	"thing": ["Something left here", "Something left here", "Wipe it down", 0.4, 0.25],
}
const DECALS := ["blood", "print"]


## One piece, and the host of its prompt: the game's Interactable calls activate_local on its parent.
class Piece extends Node3D:
	var id := ""            # the trace
	var bit := 0
	var what := ""
	var n := 1
	var of := 1
	var look := ""
	var item := ""
	var tint := ""
	var server_at := Vector3.ZERO
	var settled := false
	var view: Object

	func activate_local(_player: Node) -> void:
		if view != null and is_instance_valid(view):
			view.call(&"press", self)


## Where something is put down.
class LaySpot extends Node3D:
	var view: Object

	func activate_local(_player: Node) -> void:
		if view != null and is_instance_valid(view):
			view.call(&"press_lay")

var hood
var net: Node
var _Shapes: GDScript
var _rows := {}              # trace id -> the row as sent
var _pieces := {}            # "trace:bit" -> Piece
var _bag := false            # an officer on duty: pieces are bagged
var _reach := 2.5
var _wait := EVERY
var _asked := false          # `see` was sent for this world
var _pressed_ms := -10000
var _glow: StandardMaterial3D
var _lay := {}               # {at, left, of, text}
var _lay_spot: LaySpot
var _look := {}              # {id, bit, from: Vector3, until_ms}
var _held: Node3D            # what we hold up before us
var _panel: Control
var _panel_title: Label
var _panel_text: Label


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	_Shapes = load((get_script() as Script).resource_path.get_base_dir().path_join("evidence_shapes.gd"))
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow.albedo_color = GLOW
	if not ItemDB.has_item(CASING):
		hood.items.create(CASING, CASING_FIELDS, "hood_rp")
	net.on("investigations_objects", _on_objects)
	net.on("investigations_took", _on_took)
	net.on("investigations_look", _on_look)
	net.on("investigations_lay", _on_lay)
	net.active_changed.connect(func(_on: bool) -> void: forget())
	hood.ui.add_hud(_make_panel, "hood_rp")


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)
	forget()


func forget() -> void:
	_rows = {}
	_bag = false
	_asked = false
	_lay = {}
	close_look()
	_sync()
	_show_lay()


func _world() -> Node3D:
	var world: Variant = WorldRuntime.current
	if world != null and is_instance_valid(world) and (world as Node).is_inside_tree():
		return world as Node3D
	return null


func _me() -> Node3D:
	var me: Variant = UIManager.local_player
	return me as Node3D if is_instance_valid(me) and me is Node3D and (me as Node3D).is_inside_tree() else null


func _process(delta: float) -> void:
	if not _look.is_empty():
		_tick_look(delta)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	if not _asked and net != null and net.active and net.feature_on("investigations") and _me() != null:
		_asked = true
		_send({"op": "see"})   # what was sent before we were here
	if not _rows.is_empty() or not _pieces.is_empty():
		_sync()
	if not _lay.is_empty():
		_show_lay()


func _send(data: Dictionary) -> void:
	net.request("investigations", data)


# ------------------------------------------------------------------ what lies near us

func _on_objects(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	for id: Variant in d["gone"] if d.get("gone") is Array else []:
		_rows.erase(String(id))
	for row: Variant in d["set"] if d.get("set") is Array else []:
		if row is Dictionary and (row as Dictionary).get("bits") is Array:
			_rows[String((row as Dictionary).get("id", ""))] = row
	_bag = bool(d.get("bag", false))
	_reach = clampf(float(d.get("reach", 2.5)), 0.5, 5.0)
	_sync()


## Draws what is in _rows: new pieces are made, changed ones changed, the others go. Also puts back what went with the world.
func _sync() -> void:
	var world := _world()
	var want := {}
	for id: String in _rows:
		var row: Dictionary = _rows[id]
		for bit: Variant in row["bits"]:
			if bit is Array and (bit as Array).size() == 10 and WHATS.has(String(bit[1])) and want.size() < MOST:
				want["%s:%d" % [id, int(bit[0])]] = [row, bit]
	for key: String in _pieces.keys():
		var old: Variant = _pieces[key]
		if not is_instance_valid(old) or not (old as Node).is_inside_tree() or world == null or not want.has(key):
			_pieces.erase(key)
			if is_instance_valid(old):
				(old as Node).queue_free()
	if world == null:
		return
	for key: String in want:
		var row: Dictionary = want[key][0]
		var bit: Array = want[key][1]
		if not _pieces.has(key):
			var made := _make(row, bit)
			world.add_child(made)
			_pieces[key] = made
			_place(made, Vector3(float(bit[7]), float(bit[8]), float(bit[9])))
		var piece: Piece = _pieces[key]
		var n := int(bit[2])
		if n != piece.n:
			piece.n = n
			_draw(piece)
		if not piece.settled:
			_settle(piece)


func _make(row: Dictionary, bit: Array) -> Piece:
	var piece := Piece.new()
	piece.name = ("RPEvidence_%s_%d" % [row["id"], int(bit[0])]).validate_node_name()
	piece.view = self
	piece.id = String(row["id"])
	piece.bit = int(bit[0])
	piece.what = String(bit[1])
	piece.n = int(bit[2])
	piece.of = maxi(int(bit[3]), 1)
	piece.server_at = Vector3(float(bit[4]), float(bit[5]), float(bit[6]))
	piece.look = String(row.get("look", ""))
	piece.item = String(row.get("item", ""))
	piece.tint = String(row.get("tint", ""))
	_draw(piece)
	var target := Interactable.new()
	target.name = "Interactable"
	target.display_name = "Evidence"
	target.max_distance = _reach
	target.sound_on_interact = &""      # the hands make the sound
	target.punch_on_interact = false
	target.interact_priority = -1 if piece.what == "blood" else 0   # what lies in it comes first
	target.prompt_provider = _prompt.bind(piece)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var wide := float(WHATS[piece.what][3])
	box.size = Vector3(wide, float(WHATS[piece.what][4]), wide)
	shape.shape = box
	shape.position = Vector3(0, box.size.y * 0.5, 0)
	target.add_child(shape)
	piece.add_child(target)
	target.focus_changed.connect(_lit.bind(piece))
	return piece


func _seed(piece: Piece) -> int:
	return absi(hash("%s:%d" % [piece.id, piece.bit]))


## Lies on its surface: +Y away from it, turned its own way.
func _place(piece: Piece, up: Vector3) -> void:
	var y := up.normalized() if up.length() > 0.1 else Vector3.UP
	var side := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := side.cross(y).normalized()
	var spin := 0.0 if absf(y.y) < 0.5 else float(_seed(piece) % 628) / 100.0   # a hand on a wall points up
	if piece.what == "sheet":
		spin = 0.0
	piece.global_transform = Transform3D(Basis(x, y, x.cross(y)).rotated(y, spin), piece.server_at)
	piece.settled = absf(y.y) < 0.5


## On our own floor, which may have loaded later than the message came: a few centimetres at most, never through it.
func _settle(piece: Piece) -> void:
	var space := piece.get_world_3d().direct_space_state
	if space == null:
		return
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(piece.server_at + Vector3.UP * 0.3,
		piece.server_at + Vector3.DOWN * 0.4, 1 | 16))
	if not hit.is_empty():
		piece.global_position = hit["position"]
		piece.settled = true


## The model or the decal of a piece, as much as is left of it.
func _draw(piece: Piece) -> void:
	var body := piece.get_node_or_null(^"Body")
	if DECALS.has(piece.what):
		var decal := body as Decal
		if decal == null:
			decal = _decal(piece)
			piece.add_child(decal)
		decal.modulate.a = clampf(float(piece.n) / piece.of, 0.15, 1.0) * 0.95
		return
	if piece.what == "thing" and body == null:
		var item: ItemData = ItemDB.get_item(StringName(piece.item)) if piece.item != "" and ItemDB.has_item(StringName(piece.item)) else null
		var model: Node3D = Placeholder.drop_visual_for(item) if item != null else null
		if model != null:
			for node: Node in model.find_children("*", "CollisionObject3D", true, false):
				(node as CollisionObject3D).collision_layer = 0
				(node as CollisionObject3D).collision_mask = 0
			for node: Node in model.find_children("*", "GeometryInstance3D", true, false):
				(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				(node as GeometryInstance3D).visibility_range_end = SEEN
			model.name = "Body"
			piece.add_child(model)
			return
	if piece.what == "thing" and body != null:
		return
	var mesh := body as MeshInstance3D
	if mesh == null:
		mesh = MeshInstance3D.new()
		mesh.name = "Body"
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.visibility_range_end = SEEN
		piece.add_child(mesh)
	mesh.mesh = _Shapes.mesh_for(piece.what, piece.look, piece.tint, piece.n if piece.what == "casing" else 1, _seed(piece))


func _decal(piece: Piece) -> Decal:
	var decal := Decal.new()
	decal.name = "Body"
	decal.cull_mask = 1 | BuildingInterior.INTERIOR_MASK
	decal.upper_fade = 0.25
	decal.lower_fade = 0.25
	decal.normal_fade = 0.35
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = SEEN - 6.0
	decal.distance_fade_length = 6.0
	decal.modulate = _decal_colour(piece, false)
	if piece.what == "print":
		decal.size = Vector3(0.17, 0.2, 0.17)
		decal.texture_albedo = _Shapes.print_texture()
		return decal
	var wide := 0.8 + 0.1 * (_seed(piece) % 4)
	decal.size = Vector3(wide, 0.5, wide)
	BloodDecals.warm()
	var drawn: Variant = (BloodDecals as Script).get(&"_textures")   # none without a screen
	if drawn is Array and not (drawn as Array).is_empty():
		decal.texture_albedo = (drawn as Array)[_seed(piece) % (drawn as Array).size()]
	return decal


## Blood has dried a little; what we look at is brighter.
func _decal_colour(piece: Piece, on: bool) -> Color:
	if piece.what == "blood":
		return Color(1.0, 0.85, 0.85) if on else Color(0.62, 0.5, 0.5)
	return Color(1.0, 0.95, 0.7) if on else Color(0.85, 0.85, 0.85)


func _lit(on: bool, piece: Piece) -> void:
	if not is_instance_valid(piece):
		return
	var body := piece.get_node_or_null(^"Body")
	if body is Decal:
		var decal := body as Decal
		decal.modulate = Color(_decal_colour(piece, on), decal.modulate.a)
		return
	var meshes: Array = body.find_children("*", "MeshInstance3D", true, false) if body != null else []
	if body is MeshInstance3D:
		meshes.append(body)
	for mesh: Node in meshes:
		(mesh as MeshInstance3D).material_overlay = _glow if on else null


# ------------------------------------------------------------------ the prompt and the press

func _title(piece: Piece) -> String:
	if piece.what == "thing" and piece.item != "" and ItemDB.has_item(StringName(piece.item)):
		return ItemDB.display_name(StringName(piece.item))
	if piece.what == "casing" and piece.n > 1:
		return hood.t(String(WHATS["casing"][1])) % piece.n
	return hood.t(String(WHATS[piece.what][0]))


func _prompt(_player: Node, piece: Piece) -> String:
	if not is_instance_valid(piece):
		return ""
	var act := String(WHATS[piece.what][2])
	if _bag:
		act = "Bag"
	elif piece.what == "thing" and piece.n <= 1:
		act = "Take it away"
	return "%s  ·  %s%s" % [hood.t(act), _title(piece), EXAMINE.replace("Examine", String(hood.t("Examine")))]


func press(piece: Piece) -> void:
	if not is_instance_valid(piece) or not _may_press():
		return
	_send({"op": "bag" if _bag else "hands", "spot": piece.id, "bit": piece.bit})


func _may_press() -> bool:
	var now := Time.get_ticks_msec()
	if net == null or not net.active or now - _pressed_ms < GAP_MS:
		return false
	_pressed_ms = now
	var me := _me()
	var arms: Variant = me.get(&"arms_view") if me != null else null
	if arms is Object and is_instance_valid(arms) and (arms as Object).has_method(&"play_push"):
		(arms as Object).call(&"play_push")
	return true


## Somebody near us took a piece, or wiped once.
func _on_took(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("bits") is Array:
		return
	var id := String((data as Dictionary).get("id", ""))
	var left := int((data as Dictionary).get("left", 0))
	var by: Variant = NetUtil.player_for_peer(int((data as Dictionary).get("by", 0)))
	for bit: Variant in data["bits"]:
		var key := "%s:%d" % [id, int(bit)]
		var piece: Variant = _pieces.get(key)
		if not is_instance_valid(piece) or not (piece as Node).is_inside_tree():
			continue
		var p: Piece = piece
		if p.what == "blood":
			_clear_game_blood(p.global_position)
		var flies := not DECALS.has(p.what) and p.what != "sheet" and (left <= 0 or p.what == "casing")
		if flies and by is Node3D:
			_fly(p, by as Node3D)
		elif p.is_inside_tree():
			Sfx.play_at(&"place", p, -16.0, 1.7)
		if left <= 0:
			_pieces.erase(key)
			p.queue_free()
			if _rows.has(id):   # so nothing puts it back before the server's next list
				_rows[id]["bits"] = (_rows[id]["bits"] as Array).filter(func(b: Variant) -> bool: return b is Array and int(b[0]) != int(bit))


func _fly(piece: Piece, to: Node3D) -> void:
	var world := _world()
	if world == null:
		return
	var body := piece.get_node_or_null(^"Body") as Node3D
	var ghost: Node3D = null
	if piece.what == "casing":
		var one := MeshInstance3D.new()
		one.mesh = _Shapes.mesh_for("casing", piece.look, "", 1, 0)
		one.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost = one
	elif body != null:
		ghost = body.duplicate() as Node3D
	if ghost == null:
		return
	var fx: Variant = world.get(&"local_fx")
	(fx as Node if is_instance_valid(fx) and fx is Node3D else world as Node).add_child(ghost)
	ghost.name = "RPEvidenceFly"
	ghost.global_transform = piece.global_transform
	if ItemFly.into_player(ghost, to) == null:
		ghost.queue_free()
	Sfx.play_at(&"pickup", to, -14.0, 1.15)


## The splats the game itself drew when the shot hit would hide that somebody wipes here.
func _clear_game_blood(at: Vector3) -> void:
	var live: Variant = (BloodDecals as Script).get(&"_live")
	if not live is Array or not (BloodDecals as Script).has_method(&"_release"):
		return
	for decal: Variant in (live as Array).duplicate():
		if is_instance_valid(decal) and (decal as Node3D).global_position.distance_to(at) < 0.9:
			(BloodDecals as Script).call(&"_release", decal)


# ------------------------------------------------------------------ examining

func _input(event: InputEvent) -> void:
	if _pieces.is_empty() and _look.is_empty():
		return
	var binds: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if not binds is Object or not bool((binds as Object).call(&"pressed", event, "case_open")):
		return
	if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus():
		return
	if not _look.is_empty():
		get_viewport().set_input_as_handled()
		close_look()
		return
	var piece := _focused()
	if piece == null:
		return   # a cargo case: views/cases.gd
	get_viewport().set_input_as_handled()
	_send({"op": "examine", "spot": piece.id, "bit": piece.bit})


func _focused() -> Piece:
	var me := _me()
	var controller: Variant = me.get(&"interaction") if me != null else null
	var target: Variant = (controller as Object).get(&"focused") if controller is Object and is_instance_valid(controller) else null
	if target is Node and is_instance_valid(target) and (target as Node).get_parent() is Piece:
		return (target as Node).get_parent() as Piece
	return null


func _on_look(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("lines") is Array:
		return
	var key := "%s:%d" % [(data as Dictionary).get("id", ""), int((data as Dictionary).get("bit", 0))]
	var found: Variant = _pieces.get(key)
	var me := _me()
	if not is_instance_valid(found) or me == null:
		return
	close_look()
	var piece: Piece = found
	var lines := PackedStringArray()
	for line: Variant in data["lines"]:
		lines.append(String(hood.t(String(line))))
	_look = {"key": key, "from": me.global_position, "until_ms": Time.get_ticks_msec() + LOOK_MS}
	if is_instance_valid(_panel):
		_panel_title.text = _title(piece)
		_panel_text.text = "\n".join(lines)
		_panel.visible = true
	_hold_up(piece)


## A copy of it before our eyes, slowly turning. Blood and prints can't be held up: the words are enough.
func _hold_up(piece: Piece) -> void:
	var cam := net.camera() as Camera3D
	var body := piece.get_node_or_null(^"Body") as Node3D
	if cam == null or body == null or body is Decal:
		return
	_held = Node3D.new()
	_held.name = "RPEvidenceHeld"
	cam.add_child(_held)
	var copy := body.duplicate() as Node3D
	copy.transform = Transform3D.IDENTITY
	if piece.what == "casing":
		(copy as MeshInstance3D).mesh = _Shapes.mesh_for("casing", piece.look, "", 1, 0)
	var parts: Array = copy.find_children("*", "GeometryInstance3D", true, false)
	if copy is GeometryInstance3D:
		parts.append(copy)
	for node: Node in parts:
		(node as GeometryInstance3D).visibility_range_end = 0.0
		(node as GeometryInstance3D).material_overlay = null
	_held.add_child(copy)
	var big := 0.3
	if copy is MeshInstance3D and (copy as MeshInstance3D).mesh != null:
		big = maxf((copy as MeshInstance3D).mesh.get_aabb().get_longest_axis_size(), 0.02)
	_held.scale = Vector3.ONE * clampf(0.13 / big, 0.3, 4.0)
	_held.position = Vector3(0, -0.06, -0.45)
	_held.rotation = Vector3(0.5, 0, 0)


func _tick_look(delta: float) -> void:
	var me := _me()
	if me == null or Time.get_ticks_msec() > int(_look["until_ms"]) or me.global_position.distance_to(_look["from"]) > LOOK_MOVE \
			or not _pieces.has(String(_look["key"])):
		close_look()
	elif is_instance_valid(_held):
		_held.rotate_object_local(Vector3.UP, delta * 0.9)


func close_look() -> void:
	_look = {}
	if is_instance_valid(_held):
		_held.queue_free()
	_held = null
	if is_instance_valid(_panel):
		_panel.visible = false


func _make_panel() -> Control:
	var root := Control.new()
	root.name = "HoodRpEvidenceHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.name = "Card"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	card.offset_left = -190.0
	card.offset_right = 190.0
	card.offset_top = -290.0
	card.offset_bottom = -170.0
	var back := StyleBoxFlat.new()
	back.bg_color = Color(UITheme.PANEL_LIGHT, 0.9)
	back.set_content_margin_all(14)
	card.add_theme_stylebox_override("panel", back)
	root.add_child(card)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	_panel_title = hood.ui.text("", false)
	_panel_text = hood.ui.text("", true)
	for label: Label in [_panel_title, _panel_text]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(label)
	root.visible = not _look.is_empty()
	_panel = root
	return root


# ------------------------------------------------------------------ putting something down

func _on_lay(data: Variant) -> void:
	var d: Dictionary = data if data is Dictionary else {}
	var fresh := _lay.is_empty()
	_lay = {}
	if bool(d.get("on", false)) and d.get("at") is Array and (d["at"] as Array).size() == 3:
		var at: Array = d["at"]
		_lay = {"at": Vector3(float(at[0]), float(at[1]), float(at[2])), "left": int(d.get("left", 1)), "of": int(d.get("of", 1)),
			"text": String(d.get("text", ""))}
		if fresh:
			hood.ui.toast(hood.t("Look at the ground before you."), 0)
	_show_lay()


func _show_lay() -> void:
	var world := _world()
	if _lay.is_empty() or world == null or (is_instance_valid(_lay_spot) and not _lay_spot.is_inside_tree()):
		if is_instance_valid(_lay_spot):
			_lay_spot.queue_free()
		_lay_spot = null
	if _lay.is_empty() or world == null:
		return
	if not is_instance_valid(_lay_spot):
		_lay_spot = LaySpot.new()
		_lay_spot.name = "RPEvidenceLay"
		_lay_spot.view = self
		var ring := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.22
		disc.bottom_radius = 0.22
		disc.height = 0.004
		ring.mesh = disc
		ring.material_override = _glow
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position.y = 0.006
		_lay_spot.add_child(ring)
		var target := Interactable.new()
		target.name = "Interactable"
		target.display_name = "The ground"
		target.max_distance = 3.0
		target.sound_on_interact = &"place"
		target.punch_on_interact = false
		target.interact_priority = 1      # what lies there already comes after it
		target.prompt_provider = _lay_prompt
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.6, 0.16, 0.6)
		shape.shape = box
		shape.position = Vector3(0, 0.08, 0)
		target.add_child(shape)
		_lay_spot.add_child(target)
		world.add_child(_lay_spot)
	_lay_spot.global_position = _lay["at"]


func _lay_prompt(_player: Node) -> String:
	if _lay.is_empty():
		return ""
	return "%s  ·  %d/%d" % [hood.t(String(_lay["text"])), int(_lay["of"]) - int(_lay["left"]) + 1, int(_lay["of"])]


func press_lay() -> void:
	if not _lay.is_empty() and _may_press():
		_send({"op": "lay"})


# ------------------------------------------------------------------ for the tester (parts/selftest_investigations.gd)

## {shown, nodes, problem, prompts: {"trace:bit": text}}: what is wrong with how a trace's pieces stand here, "" when all
## of them are there as sent.
func report(id: String) -> Dictionary:
	var out := {"shown": 0, "nodes": 0, "problem": "", "prompts": {}}
	var prefix := id + ":"
	for key: String in _pieces:
		if not key.begins_with(prefix):
			continue
		var piece: Variant = _pieces[key]
		if not is_instance_valid(piece) or not (piece as Node).is_inside_tree():
			out["problem"] = "%s is not in the world" % key
			continue
		var p: Piece = piece
		out["shown"] += 1
		out["nodes"] += 1 + p.find_children("*", "", true, false).size()
		out["prompts"][key] = _prompt(null, p)
		var body := p.get_node_or_null(^"Body")
		var target := p.get_node_or_null(^"Interactable") as Interactable
		if body == null or not (body as Node3D).is_visible_in_tree():
			out["problem"] = "%s is not drawn" % key
		elif body is MeshInstance3D and ((body as MeshInstance3D).mesh == null or (body as MeshInstance3D).mesh.get_surface_count() == 0):
			out["problem"] = "%s has no model" % key
		elif p.global_position.distance_to(p.server_at) > 0.45:
			out["problem"] = "%s is %.2f m from its place" % [key, p.global_position.distance_to(p.server_at)]
		elif target == null or not target.enabled:
			out["problem"] = "%s has no prompt" % key
		elif _solid(p):
			out["problem"] = "%s is solid" % key
	return out


func _solid(piece: Piece) -> bool:
	for body: Node in piece.find_children("*", "PhysicsBody3D", true, false):
		if (body as CollisionObject3D).collision_layer != 0:
			return true
	return false
