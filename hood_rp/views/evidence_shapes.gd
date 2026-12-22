extends RefCounted
## The models of what lies at a scene (views/evidence.gd loads it; in main.gd NOT_PIECES). MIT License, Copyright (c)
## 2026 Rekington. All made in code from simple shapes, small, drawn without shadows, a little larger than life so they can
## be found on the ground. Every mesh is made once for each look and shared. Nothing here is a texture of somebody else's.
##
## mesh_for(what, look, tint, count, seed) is a mesh with its foot at 0. Blood and hand prints are Decals instead:
## print_texture() here, blood with the game's own (BloodDecals).

const PILE := 10               # casings drawn in a pile at most; the prompt says the true number
const BRASS := Color(0.80, 0.60, 0.24)
const STEEL := Color(0.55, 0.56, 0.58)
const PRINT_PIXELS := 32

static var _made := {}         # key -> ArrayMesh
static var _print: ImageTexture


static func mesh_for(what: String, look: String, tint: String, count: int, seed: int) -> ArrayMesh:
	var turn := posmod(seed, 3)
	var key := "%s:%s:%s:%d:%d" % [what, look, tint, clampi(count, 1, PILE), turn]
	if not _made.has(key):
		var mesh := ArrayMesh.new()
		_make(mesh, what, look, tint, clampi(count, 1, PILE), turn)
		_made[key] = mesh
	return _made[key]


static func _make(mesh: ArrayMesh, what: String, look: String, tint: String, count: int, turn: int) -> void:
	match what:
		"casing":
			_casings(mesh, look, count)
		"lock":   # a padlock's body and its shackle, torn open
			_surface(mesh, [[_box(Vector3(0.065, 0.026, 0.055)), _at(Vector3(0, 0.013, 0))]], _metal(BRASS.darkened(0.25), 0.45))
			_surface(mesh, [[_rod(0.0055, 0.05), _at(Vector3(-0.02, 0.016, -0.045), Vector3(PI / 2, 0.2, 0))],
				[_rod(0.0055, 0.045), _at(Vector3(0.002, 0.02, -0.074), Vector3(0.25, 0, PI / 2))],
				[_rod(0.0055, 0.03), _at(Vector3(0.026, 0.028, -0.066), Vector3(PI / 2, -0.7, 0))]], _metal(STEEL, 0.35))
		"screw":
			_surface(mesh, [[_cone(0.011, 0.007, 0.006), _at(Vector3(0, 0.009, 0), Vector3(PI / 2, 0, 0))],
				[_rod(0.0042, 0.034), _at(Vector3(0, 0.008, 0.02), Vector3(PI / 2, 0, 0))]], _metal(STEEL, 0.4))
		"coins":
			var coins: Array = []
			for i in 4 + turn:
				coins.append([_rod(0.0125, 0.0028, 12), _at(Vector3(0.03 * cos(i * 2.2), 0.0016 + 0.0022 * (i % 2), 0.034 * sin(i * 2.9)),
					Vector3(0.1 * (i % 2), 0, 0))])
			_surface(mesh, coins.slice(0, 3), _metal(STEEL.lightened(0.25), 0.3))
			_surface(mesh, coins.slice(3), _metal(Color(0.62, 0.36, 0.2), 0.4))
		"band":   # the paper strip around a stack of notes
			_surface(mesh, [[_box(Vector3(0.11, 0.0015, 0.022)), _at(Vector3(0, 0.004, 0), Vector3(0.1, 0, 0.05))],
				[_box(Vector3(0.045, 0.0015, 0.022)), _at(Vector3(0.07, 0.014, 0.008), Vector3(0, 0.5, 0.5))]], _matt(Color(0.86, 0.80, 0.62)))
		"shaving":   # curls the drill threw out
			var curls: Array = []
			for i in 6:
				curls.append([_ring(0.006 + 0.001 * (i % 3), 0.0095 + 0.001 * (i % 3)), _at(Vector3(0.022 * cos(i * 1.9 + turn), 0.006,
					0.026 * sin(i * 2.6)), Vector3(0.9 * i, 0.6 * i, 0.4 * i))])
			_surface(mesh, curls, _metal(STEEL.lightened(0.15), 0.25))
		"board":
			_surface(mesh, [[_box(Vector3(0.12, 0.004, 0.085)), _at(Vector3(0, 0.006, 0), Vector3(0, 0, 0.04))]], _matt(Color(0.10, 0.32, 0.17)))
			_surface(mesh, [[_box(Vector3(0.03, 0.007, 0.03)), _at(Vector3(-0.02, 0.011, 0.01))],
				[_box(Vector3(0.012, 0.009, 0.02)), _at(Vector3(0.03, 0.012, -0.02))]], _matt(Color(0.06, 0.06, 0.07)))
			_surface(mesh, [[_box(Vector3(0.1, 0.0055, 0.006)), _at(Vector3(0, 0.0065, 0.038), Vector3(0, 0, 0.04))]], _metal(BRASS, 0.3))
		"wire":
			var bends: Array = []
			for i in 5:
				bends.append([_rod(0.003, 0.045, 6), _at(Vector3(-0.07 + 0.034 * i, 0.005, 0.012 * (i % 2)),
					Vector3(0, 0.5 if i % 2 == 0 else -0.5, PI / 2))])
			_surface(mesh, bends, _matt(Color(0.62, 0.10, 0.08)))
		"glass":
			var shards: Array = []
			for i in 5:
				shards.append([_shard(0.028 + 0.008 * ((i + turn) % 3)), _at(Vector3(0.042 * cos(i * 1.4 + turn), 0.004, 0.04 * sin(i * 2.3)),
					Vector3(PI / 2 + 0.12 * (i % 3), 1.3 * i, 0))])
			_surface(mesh, shards, _glass())
		"paint":
			var colour := Color.from_string(tint, Color(0.5, 0.5, 0.52))
			var flakes: Array = []
			for i in 5:
				flakes.append([_shard(0.02 + 0.006 * ((i + turn) % 3)), _at(Vector3(0.032 * cos(i * 1.7), 0.004, 0.034 * sin(i * 2.4 + turn)),
					Vector3(PI / 2 + 0.15 * (i % 2), 0.9 * i, 0))])
			_surface(mesh, flakes, _metal(colour, 0.35, 0.3))
		"scrap":   # torn cloth
			_surface(mesh, [[_shard(0.09, 0.004), _at(Vector3(0, 0.005, 0), Vector3(PI / 2, 0, 0.05))],
				[_shard(0.06, 0.004), _at(Vector3(0.03, 0.009, 0.015), Vector3(PI / 2 + 0.2, 2.2, 0))]], _matt(Color(0.20, 0.24, 0.36)))
		"button":
			_surface(mesh, [[_rod(0.011, 0.005, 14), _at(Vector3(0, 0.003, 0), Vector3(0.08, 0, 0))]], _matt(Color(0.82, 0.79, 0.70)))
			_surface(mesh, [[_rod(0.0018, 0.0056, 6), _at(Vector3(0.0035, 0.0034, 0), Vector3(0.08, 0, 0))],
				[_rod(0.0018, 0.0056, 6), _at(Vector3(-0.0035, 0.0034, 0), Vector3(0.08, 0, 0))]], _matt(Color(0.1, 0.1, 0.1)))
		"sheet":
			_surface(mesh, [[_box(Vector3(0.21, 0.002, 0.29)), _at(Vector3(0, 0.004, 0))]], _matt(Color(0.90, 0.89, 0.84)))
			var lines: Array = []
			for i in 9:
				lines.append([_box(Vector3(0.10 + 0.02 * (i % 4), 0.0006, 0.005)), _at(Vector3(-0.02 + 0.01 * (i % 4), 0.0053, -0.11 + 0.027 * i))])
			_surface(mesh, lines, _matt(Color(0.16, 0.18, 0.28)))
		_:   # a thing whose own model is not known here
			_surface(mesh, [[_box(Vector3(0.2, 0.1, 0.14)), _at(Vector3(0, 0.05, 0))]], _matt(Color(0.45, 0.36, 0.25)))


## [radius, length] of a casing by the ammo it held.
static func _casing_size(look: String) -> Vector2:
	match look:
		"rifle":
			return Vector2(0.0068, 0.056)
		"shotgun":
			return Vector2(0.0125, 0.062)
	return Vector2(0.0068, 0.032)


static func _casings(mesh: ArrayMesh, look: String, count: int) -> void:
	var size := _casing_size(look)
	var brass: Array = []
	var hulls: Array = []
	for i in count:
		var spin := Vector3(PI / 2, i * 2.1, 0)
		var layer := i / 5
		var out := 0.0 if count == 1 else 0.028 - 0.01 * layer
		var mid := Vector3(out * cos(i * 2.4), size.x * (1.0 + 1.7 * layer), out * sin(i * 2.4))
		var along := Basis.from_euler(spin) * Vector3.UP
		if look == "shotgun":
			hulls.append([_rod(size.x * 0.94, size.y * 0.72, 10), _at(mid + along * size.y * 0.14, spin)])
			brass.append([_rod(size.x, size.y * 0.28, 10), _at(mid - along * size.y * 0.36, spin)])
		elif look == "rifle":
			brass.append([_rod(size.x, size.y * 0.74, 10), _at(mid - along * size.y * 0.13, spin)])
			brass.append([_cone(size.x * 0.6, size.x, size.y * 0.26), _at(mid + along * size.y * 0.37, spin)])
		else:
			brass.append([_rod(size.x, size.y, 10), _at(mid, spin)])
	_surface(mesh, brass, _metal(BRASS, 0.28))
	if not hulls.is_empty():
		_surface(mesh, hulls, _matt(Color(0.62, 0.11, 0.09)))


# ------------------------------------------------------------------ the pieces

static func _box(size: Vector3) -> PrimitiveMesh:
	var box := BoxMesh.new()
	box.size = size
	return box


static func _cone(top: float, foot: float, height: float, sides := 10) -> PrimitiveMesh:
	var rod := CylinderMesh.new()
	rod.top_radius = top
	rod.bottom_radius = foot
	rod.height = height
	rod.radial_segments = sides
	rod.rings = 1
	return rod


static func _rod(radius: float, height: float, sides := 8) -> PrimitiveMesh:
	return _cone(radius, radius, height, sides)


static func _ring(inner: float, outer: float) -> PrimitiveMesh:
	var ring := TorusMesh.new()
	ring.inner_radius = inner
	ring.outer_radius = outer
	ring.rings = 8
	ring.ring_segments = 4
	return ring


## A flat three sided piece, standing: _at() lays it down.
static func _shard(size: float, thick := 0.003) -> PrimitiveMesh:
	var shard := PrismMesh.new()
	shard.left_to_right = 0.3
	shard.size = Vector3(size, size * 0.8, thick)
	return shard


static func _at(mid: Vector3, turn := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(turn), mid)


## One more surface: every [shape, its place] of `parts` in one, so a model costs one draw for each material.
static func _surface(into: ArrayMesh, parts: Array, material: Material) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var order := PackedInt32Array()
	for part: Array in parts:
		var arrays: Array = (part[0] as PrimitiveMesh).get_mesh_arrays()
		var place: Transform3D = part[1]
		var first := points.size()
		for p: Vector3 in arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			points.append(place * p)
		for n: Vector3 in arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array:
			normals.append(place.basis * n)
		for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
			order.append(first + i)
	if points.is_empty():
		return
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_INDEX] = order
	into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	into.surface_set_material(into.get_surface_count() - 1, material)


static func _metal(colour: Color, rough: float, metallic := 0.75) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.metallic = metallic
	m.roughness = rough
	return m


static func _matt(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _glass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.72, 0.88, 0.86, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.2
	m.roughness = 0.08
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


# ------------------------------------------------------------------ a hand print

## A greasy hand in hard pixels: a palm and five fingers, with ridges left out. Drawn once.
static func print_texture() -> ImageTexture:
	if _print != null:
		return _print
	var img := Image.create_empty(PRINT_PIXELS, PRINT_PIXELS, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_smear(img, Vector2(15.5, 22.0), Vector2(6.5, 6.0), 0.0)
	for finger: Array in [[Vector2(5.5, 18.5), 2.0, 4.4, -0.8], [Vector2(9.5, 10.0), 2.0, 5.2, -0.22], [Vector2(14.5, 7.5), 2.0, 6.0, -0.04],
			[Vector2(19.5, 8.5), 2.0, 5.6, 0.12], [Vector2(24.0, 12.5), 1.8, 4.4, 0.32]]:
		_smear(img, finger[0], Vector2(float(finger[1]), float(finger[2])), float(finger[3]))
	img.resize(PRINT_PIXELS * 4, PRINT_PIXELS * 4, Image.INTERPOLATE_NEAREST)
	_print = ImageTexture.create_from_image(img)
	return _print


static func _smear(img: Image, mid: Vector2, half: Vector2, lean: float) -> void:
	for y in PRINT_PIXELS:
		for x in PRINT_PIXELS:
			var p := (Vector2(x, y) - mid).rotated(-lean)
			var d := Vector2(p.x / half.x, p.y / half.y).length()
			if d > 1.0 or (x + y * 2) % 4 == 0 or (d > 0.75 and (x + y) % 2 == 0):
				continue
			img.set_pixel(x, y, Color(0.83, 0.80, 0.74, 0.75))
