extends RefCounted
## How our own items look: one model each for the hand, a shelf and the ground, built from the table in item_shapes.gd,
## which tools/make_item_icons.py writes together with the inventory pictures, so both are the same thing. Keep the two
## copies of this file equal: hood_rp/item_looks.gd and hood_rp_server/data/item_looks.gd (the game takes a loose item's
## body from the size of its model, so the server needs the same one). MIT License, Copyright (c) 2026 Rekington.
## docs/item_looks.md
##
## A model is one mesh of at most two surfaces (painted and lit), built once and shared by every copy. The paint is the
## game's own material with the part's colour in the mesh. Only looks are set here: no id, price, weight or use.
##
## Game pieces used: ItemDB, ItemData (world_scene, hand_scene, hand_scale, hand_offset, tp_hold_*, mesh_size),
## Placeholder.HAND_MAX_SIZE, RetroStyle.material.

const IN_HAND := 0.16         # metres, the longest side in your own hand (the game's Circuit Board there)
const IN_GRIP := 0.30         # and in the hand of a player you look at
const UPRIGHT := Vector3(-81.1, -0.5, -9.6)   # the game's turn for a thing held up, its front ahead
const TO_HOLDER := Vector3(81.0, 180.0, 0.0)  # held up, its front to the one who holds it
const READ := ["hood_rp_phone", "hood_rp_phone_fried", "hood_rp_wallet_kastelkoin", "hood_rp_wallet_harbourium", "hood_rp_wallet_chromecoin",
	"hood_rp_radio_police", "hood_rp_radio_ems", "hood_rp_radio_street"]
const SIDES := 10
## The game's own thing is what these are in the hand: [its scene, the longest side in metres]. Players only: a dedicated server has no
## mesh data to read, it uses the drawn shape, which is as large.
const THE_GAMES := {"hood_rp_phone": ["res://assets/Phone/Phone.glb", 0.14]}

static var _scenes := {}      # item id -> PackedScene
static var _paint: Material
static var _light: StandardMaterial3D


## Puts our models on every item of ours that is registered. `seen` false on the dedicated server: no materials.
## -> how many have one.
func dress(seen: bool) -> int:
	var shapes: GDScript = load((get_script() as Script).resource_path.get_base_dir().path_join("item_shapes.gd"))
	if shapes == null:
		return 0
	var count := 0
	for id: String in shapes.SHAPES:
		if not ItemDB.has_item(StringName(id)):
			continue
		var item := ItemDB.get_item(StringName(id))
		var scene := _scene(id, shapes.SHAPES[id], seen)
		if item == null or scene == null:
			continue
		count += 1
		item.world_scene = scene
		if item.is_carry_only():
			continue   # carried in both arms as it lies there
		_hold(item, _size(scene))
	return count


## Is this the model of ours for this item?
static func is_ours(id: String, scene: PackedScene) -> bool:
	return scene != null and _scenes.get(id) == scene


## Without a hand_scene the game holds the world_scene, tilted, shrunk by the item's mesh_size: made up for here.
static func _hold(item: ItemData, size: Vector3) -> void:
	var longest := maxf(size.x, maxf(size.y, size.z))
	var by_game := minf(1.0, Placeholder.HAND_MAX_SIZE / maxf(maxf(item.mesh_size.x, maxf(item.mesh_size.y, item.mesh_size.z)), 0.001))
	item.hand_scene = null
	item.hand_scale = Vector3.ONE * (minf(1.0, IN_HAND / longest) / by_game)
	item.hand_offset = Vector3.ZERO
	item.tp_hold_offset = Vector3.ZERO
	item.tp_hold_rotation = TO_HOLDER if READ.has(String(item.id)) else UPRIGHT
	item.tp_hold_scale = Vector3.ONE * minf(1.0, IN_GRIP / longest)


static func _size(scene: PackedScene) -> Vector3:
	var root := scene.instantiate()
	var model := root.get_node(^"Shape") as MeshInstance3D
	var size := model.mesh.get_aabb().size
	root.free()
	return size


static func _scene(id: String, parts: Array, seen: bool) -> PackedScene:
	if _scenes.has(id):
		return _scenes[id]
	var root := Node3D.new()
	root.name = "ItemModel"
	var model := MeshInstance3D.new()
	model.name = "Shape"
	if seen and THE_GAMES.has(id):
		model.mesh = _from_game(THE_GAMES[id][0], float(THE_GAMES[id][1]))
	if model.mesh == null:
		model.mesh = _mesh(parts, seen)
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(model)
	model.owner = root
	var scene := PackedScene.new()
	var done := scene.pack(root) == OK
	root.free()
	if not done:
		return null
	_scenes[id] = scene
	return scene


# ------------------------------------------------------------------ the mesh

## The first mesh of one of the game's scenes, this long and round its middle, in its own materials. Null when it is not as expected.
static func _from_game(path: String, longest: float) -> ArrayMesh:
	var scene := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if scene == null:
		return null
	var root := scene.instantiate()
	var found := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		found.push_front(root)
	var mesh: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
	var turn := Transform3D.IDENTITY   # as the scene has it standing
	var node: Node = found[0] if not found.is_empty() else null
	while node is Node3D:
		turn = (node as Node3D).transform * turn
		node = node.get_parent()
	root.free()
	if mesh == null or mesh.get_surface_count() == 0:
		return null
	var room := turn * mesh.get_aabb()
	var by := longest / maxf(maxf(room.size.x, maxf(room.size.y, room.size.z)), 0.0001)
	var place := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * by), -room.get_center() * by) * turn
	var out := ArrayMesh.new()
	for k: int in mesh.get_surface_count():
		var tool := SurfaceTool.new()
		tool.append_from(mesh, k, place)
		tool.set_material(mesh.surface_get_material(k))
		tool.commit(out)
	return out if out.get_surface_count() > 0 else null


static func _mesh(parts: Array, seen: bool) -> ArrayMesh:
	var painted: Array = []   # [PrimitiveMesh, Transform3D, Color]
	var lit: Array = []
	for part: Array in parts:
		match String(part[0]):
			"box":
				var box := BoxMesh.new()
				box.size = part[1]
				(lit if bool(part[4]) else painted).append([box, Transform3D(Basis.IDENTITY, part[2]), part[3]])
			"rod":
				(lit if bool(part[6]) else painted).append([_rod(part[1], part[2]), Transform3D(_along(int(part[4])), part[3]), part[5]])
			"ring":
				var ring := TorusMesh.new()
				ring.inner_radius = float(part[1]) - float(part[2])
				ring.outer_radius = float(part[1]) + float(part[2])
				ring.rings = 16
				ring.ring_segments = 6
				painted.append([ring, Transform3D(Basis.IDENTITY, part[3]), part[4]])
			"line":
				var from: Vector3 = part[1]
				var to: Vector3 = part[2]
				var turn := Basis(Quaternion(Vector3.UP, (to - from).normalized()))
				painted.append([_rod(part[3], from.distance_to(to)), Transform3D(turn, (from + to) * 0.5), part[4]])
	var mesh := ArrayMesh.new()
	_surface(mesh, painted, _painted() if seen else null)
	_surface(mesh, lit, _lit() if seen else null)
	return mesh


static func _rod(radius: float, length: float) -> CylinderMesh:
	var rod := CylinderMesh.new()
	rod.top_radius = radius
	rod.bottom_radius = radius
	rod.height = length
	rod.radial_segments = SIDES
	rod.rings = 0
	return rod


## Turns a standing rod along x (0), y (1) or z (2).
static func _along(axis: int) -> Basis:
	match axis:
		0:
			return Basis(Vector3.BACK, PI * 0.5)
		2:
			return Basis(Vector3.RIGHT, PI * 0.5)
	return Basis.IDENTITY


## All parts of one material in one surface, each in its own colour.
static func _surface(into: ArrayMesh, parts: Array, material: Material) -> void:
	if parts.is_empty():
		return
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var order := PackedInt32Array()
	for part: Array in parts:
		var arrays: Array = (part[0] as PrimitiveMesh).get_mesh_arrays()
		var place: Transform3D = part[1]
		var color: Color = (part[2] as Color).srgb_to_linear()
		var first := points.size()
		for p: Vector3 in arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			points.append(place * p)
			colors.append(color)
		for n: Vector3 in arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array:
			normals.append(place.basis * n)
		uvs.append_array(arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array)
		for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
			order.append(first + i)
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_TEX_UV] = uvs
	out[Mesh.ARRAY_COLOR] = colors
	out[Mesh.ARRAY_INDEX] = order
	into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	if material != null:
		into.surface_set_material(into.get_surface_count() - 1, material)


## The game's surface shader multiplies its paint by the mesh's own colours: white paint for all of ours.
static func _painted() -> Material:
	if _paint == null:
		_paint = RetroStyle.material(Color.WHITE, RetroStyle.TextureKind.NOISE)
	return _paint


## Screens and small lights: as bright in the dark, like the lights of net_item.gd.
static func _lit() -> StandardMaterial3D:
	if _light == null:
		_light = StandardMaterial3D.new()
		_light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_light.vertex_color_use_as_albedo = true
	return _light
