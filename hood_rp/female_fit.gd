extends RefCounted
## How the game's own tops and trousers are cut to a woman's body (docs/female_fit.md). Only numbers and arithmetic: the
## meshes are the game's, read when somebody puts them on, and a changed copy is kept in memory. Nothing of the game is in
## this file, and nothing is written to disk. MIT License, Copyright (c) 2026 Rekington.
##
## Places are metres in the body's rest pose: y up from the floor, z ahead, x to her left. Used by parts/female_fit.gd.

## Rows of a table: [height, sideways, front, back], each a share of the game's own cut. Between two rows it runs
## smoothly. One torso table for every garment, so a jacket stays outside the trousers under it.
const TORSO := [
	[0.40, 1.00, 1.00, 1.00],
	[0.56, 0.97, 0.97, 0.97],
	[0.70, 0.95, 0.95, 0.97],
	[0.82, 0.89, 0.92, 0.97],
	[0.92, 0.83, 0.85, 0.95],
	[1.00, 0.77, 0.78, 0.88],
	[1.09, 0.72, 0.71, 0.80],
	[1.19, 0.72, 0.67, 0.73],
	[1.27, 0.90, 0.76, 0.73],
	[1.35, 1.17, 0.93, 0.76],
	[1.41, 1.13, 0.95, 0.77],
	[1.47, 0.97, 0.95, 0.79],
	[1.54, 0.87, 0.97, 0.83],
	[1.61, 0.94, 1.00, 0.96],
	[1.66, 1.00, 1.00, 1.00],
]
## Trouser legs: [height, share of the width around the middle of the leg].
const LEGS := [
	[0.00, 0.66],
	[0.12, 0.66],
	[0.35, 0.68],
	[0.45, 0.70],
	[0.54, 0.77],
	[0.66, 0.90],
	[0.76, 0.96],
	[0.86, 0.96],
	[1.00, 1.00],
]
## The same inside a tall boot. The game's trousers have a ring of points at the calf and one at the ankle and nothing
## between, so the ankle's goes far in for the cloth to pass inside the top of the boot (0.28 m).
const LEGS_IN_BOOTS := [
	[0.00, 0.05],
	[0.14, 0.05],
	[0.45, 0.68],
	[0.54, 0.77],
	[0.66, 0.90],
	[0.76, 0.96],
	[0.86, 0.96],
	[1.00, 1.00],
]
## Per kind of garment: how much of the tables it takes (0 the game's cut, 1 all of it).
##   torso: how much of the torso table's narrowing; what the table gives more is given in full, or trousers would come
##   through. bust: metres of room in front. arms: the share of the sleeve's width that is left. shoulder: metres the
##   sleeve comes in. skirt: a share of room at the hips, for what is under it. fall: how much
##   further down a long coat keeps the hips' width. hem: the share a top takes of what the table widens (HEM otherwise).
##   legs: how much of the leg table.
##   sleeves: "short", "long" or "none" (a vest), what the body shows. length: the same for trousers.
const KINDS := {
	"tee": {"torso": 1.0, "arms": 0.64, "shoulder": 0.025, "bust": 0.058, "sleeves": "short"},
	"shirt": {"torso": 1.0, "arms": 0.62, "shoulder": 0.027, "bust": 0.056, "sleeves": "long"},
	"knit": {"torso": 1.05, "arms": 0.62, "shoulder": 0.027, "bust": 0.058, "sleeves": "long"},
	"jacket": {"torso": 1.05, "arms": 0.62, "shoulder": 0.027, "bust": 0.052, "sleeves": "long"},
	"suit": {"torso": 1.0, "arms": 0.62, "shoulder": 0.027, "bust": 0.046, "sleeves": "long"},
	"puffer": {"torso": 1.25, "arms": 0.60, "shoulder": 0.027, "bust": 0.032, "sleeves": "long"},
	"vest": {"torso": 1.20, "arms": 1.0, "shoulder": 0.021, "bust": 0.038, "sleeves": "none"},
	"coat": {"torso": 1.0, "arms": 0.62, "shoulder": 0.027, "bust": 0.046, "skirt": 0.02, "fall": 2.5, "hem": 0.88,
		"sleeves": "long"},
	"slim": {"torso": 1.0, "legs": 1.0, "length": "long"},
	"straight": {"torso": 1.0, "legs": 0.85, "length": "long"},
	"loose": {"torso": 1.0, "legs": 0.65, "length": "long"},
	"shorts": {"torso": 1.0, "legs": 0.65, "length": "short"},
}
## The kind of every top and trousers of the game, by item id. One that isn't here (a later game) is left as it is.
const GARMENTS := {
	"tee_tie_dye": "tee", "tee_skull": "tee", "tee_tiger": "tee", "tee_wave": "tee", "tee_scream": "tee",
	"tee_franklin": "tee", "tee_rhino": "tee", "tee_rooster": "tee", "tee_chat_noir": "tee", "hawaiian_shirt": "tee",
	"inmate_top": "tee", "long_sleeve_white": "shirt", "flannel_red": "shirt", "flannel_green": "shirt",
	"turtleneck": "shirt", "sweater_cable": "knit", "sweater_nordic": "knit", "hoodie": "knit", "hoodie_up": "knit",
	"track_jacket_red": "jacket", "denim_jacket": "jacket", "jacket": "jacket", "bomber_jacket": "jacket",
	"puffer_jacket": "puffer", "puffer_vest": "vest", "trench_coat": "coat", "fur_coat_leopard": "coat",
	"suit_jacket_brown": "suit", "suit_jacket_black": "suit", "suit_jacket_navy": "suit", "suit_jacket_grey_plaid": "suit",
	"suit_jacket_tan_plaid": "suit",
	"jean_shorts_light": "shorts", "cargo_shorts_camo": "shorts", "inmate_pants": "loose", "sweatpants_grey": "loose",
	"track_pants_red": "straight", "khakis": "straight", "chinos_olive": "straight", "cargo_pants_camo": "loose",
	"jeans_light": "slim", "jeans_dark": "slim", "jeans_black": "slim", "corduroy_brown": "straight",
	"trousers_white": "straight", "tartan_pants_punk": "slim", "suit_pants_brown": "straight",
	"suit_pants_black": "straight", "suit_pants_navy": "straight", "suit_pants_grey_plaid": "straight",
	"suit_pants_tan_plaid": "straight",
}
## Numbers of its own for one garment, over its kind's.
const OWN := {
	"inmate_top": {"torso": 0.9},
	"turtleneck": {"skirt": 0.08},      # the game's own hem goes into loose trousers
	"bomber_jacket": {"torso": 1.20, "skirt": 0.07},
	"cargo_pants_camo": {"legs": 0.45},  # its pockets stand out already
}
## Collars that stood in front of the mouth: [height it starts at, share of its height left in front, behind].
const COLLARS := {
	"trench_coat": [1.60, 0.42, 0.70],
	"fur_coat_leopard": [1.60, 0.42, 0.70],
}
## The only garments cut anew on a man, and only their collar.
const MALE_COLLARS := ["trench_coat"]
const TALL_BOOTS := ["boots_black", "boots_suede"]

const MIDDLE_Z := -0.012        # the middle of the torso, from which front and back are measured
## The bust: one soft form across the front of the cloth. From its height it fades up quickly and hangs down slowly, and
## it is level across the middle: BUST_FLAT to each side, then BUST_SIDE to fade.
const BUST_AT := 1.355
const BUST_UP := 0.080
const BUST_DOWN := 0.105
const BUST_FLAT := 0.087
const BUST_SIDE := 0.060
## The seat, the same way at the back. For tops and trousers alike.
const SEAT := 0.021
const SEAT_AT := 0.925
const SEAT_UP := 0.075
const SEAT_DOWN := 0.095
const SEAT_FLAT := 0.085
const SEAT_SIDE := 0.070
const SKIRT_AT := 0.93
const SKIRT_HIGH := 0.10
const POCKETS := 0.020          # a long coat's room for the pockets on the trousers under it
const POCKETS_AT := 0.71
const SLEEVE_FROM := 1.10       # a sleeve is as the game has it up to here, for the hand and the glove, and slim from SLEEVE_TO
const SLEEVE_TO := 1.24
const SHOULDER_FROM := 1.12     # the sleeve comes in from here on, all of it at SHOULDER_TO
const SHOULDER_TO := 1.42
const HEM := 0.880               # a top takes this much of what the hips widen, so its hem doesn't stand out
const EDGE := 0.060             # metres: longer edges get a point in the middle, SPLITS times over, or the forms have corners
const SPLITS := 2

## The bare arm made of the body's own sleeve: [height, middle x, middle z, radius], rings as the body has them. It comes
## in at the shoulder as the sleeve does (ARM_IN).
const ARM := [
	[1.040, 0.278, -0.021, 0.0265],
	[1.066, 0.274, -0.022, 0.0218],
	[1.150, 0.255, -0.025, 0.0251],
	[1.245, 0.236, -0.028, 0.0267],
	[1.290, 0.221, -0.030, 0.0267],
	[1.360, 0.210, -0.034, 0.0299],
	[1.450, 0.193, -0.038, 0.0339],
	[1.520, 0.186, -0.040, 0.0372],
]
const ARM_IN := 0.025
const ARM_TOP := 1.505          # the shoulder above it stays inside the sleeve and is left out
const FORE_SHARE := 0.27         # under a long sleeve only the forearm is there, this much of its width
const WRIST_KEEP := 1.0465      # the last ring meets the hand's own and stays
const WRIST_FROM := 0.985       # the colour of the bare arm is her hand's own, taken between these heights
const WRIST_TO := 1.045
const ARM_SURFACE := "hood_rp_arms"
## The body under clothes: her shirt's torso from here up goes when a top is on, her skirt part below it with trousers.
const HIP := 0.97
const ARMHOLE := 1.24
const LEGGING := 0.75            # under long trousers that rest is this much of its width
const LEGS_LEFT := {"long": 0.40, "short": 0.63, "boots": 0.0}   # of her own leggings only what is under this stays
const NECK := Vector3(0.0, 1.53, -0.025)   # her collar stays above this height, this near the neck: a wide neckline
const NECK_WIDE := 0.075                   # shows it, as the game has it


## The numbers for one garment, or {} for one we don't know.
static func rules_of(id: String) -> Dictionary:
	if not GARMENTS.has(id):
		return {}
	var out: Dictionary = (KINDS[GARMENTS[id]] as Dictionary).duplicate()
	out.merge(OWN.get(id, {}), true)
	return out


## The row of a table at height y, smooth between its rows. [height, a, b, c] -> [a, b, c]
static func at(table: Array, y: float) -> Array:
	var last: Array = table[table.size() - 1]
	if y <= float(table[0][0]):
		return (table[0] as Array).slice(1)
	if y >= float(last[0]):
		return last.slice(1)
	for i in range(1, table.size()):
		var up: Array = table[i]
		if y > float(up[0]):
			continue
		var low: Array = table[i - 1]
		var t := smoothstep(0.0, 1.0, (y - float(low[0])) / (float(up[0]) - float(low[0])))
		var out: Array = []
		for k in range(1, up.size()):
			out.append(lerpf(float(low[k]), float(up[k]), t))
		return out
	return last.slice(1)


## The bones of a skin at rest on this skeleton: [transform of each bind, name of each bind].
static func rest_of(skin: Skin, skeleton: Skeleton3D) -> Array:
	var mats: Array = []
	var names := PackedStringArray()
	for i in skin.get_bind_count():
		var bone := skeleton.find_bone(skin.get_bind_name(i)) if skin.get_bind_name(i) != &"" else skin.get_bind_bone(i)
		if bone < 0 or bone >= skeleton.get_bone_count():
			mats.append(Transform3D.IDENTITY)
			names.append("")
			continue
		mats.append(skeleton.get_bone_global_rest(bone) * skin.get_bind_pose(i))
		names.append(skeleton.get_bone_name(bone))
	return [mats, names]


## Everything a job needs of the skeleton, as plain values: taken on the main thread, used in a worker.
static func measures(skin: Skin, skeleton: Skeleton3D) -> Dictionary:
	return {"rest": rest_of(skin, skeleton), "line": _bone_line(skeleton)}


## The whole job but the last step, for a worker thread: reads the game's mesh from its file (job.file) and cuts it. The
## job gets `surfaces`: [{name, arrays, lods, flags}], [] when it could not be read, and what it took: read_ms, cut_ms.
##   A garment: rules (rules_of), collar (a COLLARS row or []), boots. Everything but the places and the normals of the
##   points stays the game's own: bones, weights, UVs, and the points themselves, with new ones between them (_split).
##   Her body: sleeves, length (undressed), and head (the bind of her head), custom (the flags of each surface).
static func work(job: Dictionary) -> void:
	var start := Time.get_ticks_usec()
	var reader: Variant = job["reader"]
	var found: Array = reader.surfaces(String(job["file"]))
	var read := Time.get_ticks_usec()
	var rest: Array = job["rest"]
	if job.has("sleeves"):
		found = undressed(found, rest, String(job["sleeves"]), String(job["length"]), job["head"], job["custom"])
	else:
		for one: Dictionary in found:
			_cut_surface(one["arrays"], rest[0], rest[1], job["line"], job["rules"], job["collar"], bool(job["boots"]))
	job["surfaces"] = found
	job["read_ms"] = (read - start) / 1000.0
	job["cut_ms"] = (Time.get_ticks_usec() - read) / 1000.0


## The last step, on the main thread: a mesh of what work() made, with the game's own materials.
static func build(job: Dictionary, game: Mesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for one: Dictionary in job["surfaces"]:
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, one["arrays"], [], one.get("lods", {}), int(one.get("flags", 0)))
		var i := out.get_surface_count() - 1
		if i < 0:
			return null
		out.surface_set_name(i, String(one["name"]))
		if i < game.get_surface_count():
			out.surface_set_material(i, game.surface_get_material(i))
	return out if out.get_surface_count() > 0 else null


## Where the arm bones start and end at rest, by name.
static func _bone_line(skeleton: Skeleton3D) -> Dictionary:
	var out := {}
	for side: String in [".l", ".r"]:
		var a := _origin(skeleton, "upperarm" + side)
		var b := _origin(skeleton, "lowerarm" + side)
		var c := _origin(skeleton, "hand" + side)
		out["upperarm" + side] = [a, (b - a).normalized()]
		out["lowerarm" + side] = [b, (c - b).normalized()]
		out["hand" + side] = [b, (c - b).normalized()]
	return out


static func _origin(skeleton: Skeleton3D, bone: String) -> Vector3:
	var i := skeleton.find_bone(bone)
	return skeleton.get_bone_global_rest(i).origin if i >= 0 else Vector3.ZERO


## A share of the torso table as a garment takes it: less narrow with less torso, wider always in full.
static func _share(of_table: float, torso: float) -> float:
	return lerpf(1.0, of_table, torso) if of_table < 1.0 else of_table


## 1 in the middle of a soft form, 0 away from it.
static func _swell(p: Vector3, height: float, up: float, down: float, flat: float, side: float) -> float:
	var a := maxf(0.0, absf(p.x) - flat) / side
	var b := (p.y - height) / (up if p.y > height else down)
	return exp(-a * a - b * b)


## The same surface with a point in the middle of every edge longer than EDGE. The game's points stay where they are in
## the list and the new ones follow, so its simpler versions for far away (lods) still fit. An edge is split or not by its
## length alone, so both sides of a seam do the same and nothing opens.
static func _split(arrays: Array) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var tris: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if bones.size() != points.size() * 4 or weights.size() != bones.size():
		return
	var middles := {}   # edge -> its new point
	var out := PackedInt32Array()
	for t in range(0, tris.size() - 2, 3):
		var corner := [tris[t], tris[t + 1], tris[t + 2]]
		var mid := [-1, -1, -1]   # of the edge from corner k to the next
		var count := 0
		for k in 3:
			var a: int = corner[k]
			var b: int = corner[(k + 1) % 3]
			if points[a].distance_squared_to(points[b]) <= EDGE * EDGE:
				continue
			count += 1
			var edge := mini(a, b) * 65536 + maxi(a, b)
			if not middles.has(edge):
				middles[edge] = points.size()
				points.append((points[a] + points[b]) * 0.5)
				normals.append((normals[a] + normals[b]).normalized())
				var turn := Vector3(tangents[a * 4] + tangents[b * 4], tangents[a * 4 + 1] + tangents[b * 4 + 1],
						tangents[a * 4 + 2] + tangents[b * 4 + 2]).normalized()
				tangents.append(turn.x)
				tangents.append(turn.y)
				tangents.append(turn.z)
				tangents.append(tangents[a * 4 + 3])
				uvs.append((uvs[a] + uvs[b]) * 0.5)
				_blend(bones, weights, mini(a, b), maxi(a, b))
			mid[k] = middles[edge]
		if count == 0:
			_add(out, corner[0], corner[1], corner[2])
		elif count == 3:
			_add(out, corner[0], mid[0], mid[2])
			_add(out, mid[0], corner[1], mid[1])
			_add(out, mid[2], mid[1], corner[2])
			_add(out, mid[0], mid[1], mid[2])
		elif count == 1:
			var k := 0 if mid[0] >= 0 else (1 if mid[1] >= 0 else 2)
			_add(out, corner[k], mid[k], corner[(k + 2) % 3])
			_add(out, mid[k], corner[(k + 1) % 3], corner[(k + 2) % 3])
		else:
			var k := 0 if mid[0] < 0 else (1 if mid[1] < 0 else 2)   # the edge that stays whole
			var next: int = mid[(k + 1) % 3]
			var last: int = mid[(k + 2) % 3]
			_add(out, next, corner[(k + 2) % 3], last)
			_add(out, corner[k], corner[(k + 1) % 3], next)
			_add(out, corner[k], next, last)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = out


static func _add(tris: PackedInt32Array, a: int, b: int, c: int) -> void:
	tris.append(a)
	tris.append(b)
	tris.append(c)


## Adds the bones and weights of the point between a and b: the four strongest of both, together 1.
static func _blend(bones: PackedInt32Array, weights: PackedFloat32Array, a: int, b: int) -> void:
	var sum := {}
	for from: int in [a, b]:
		for k in 4:
			var w := weights[from * 4 + k]
			if w > 0.0:
				var bone := bones[from * 4 + k]
				sum[bone] = float(sum.get(bone, 0.0)) + w
	var order: Array = sum.keys()
	order.sort_custom(func(x: int, y: int) -> bool: return sum[x] > sum[y] if sum[x] != sum[y] else x < y)
	var whole := 0.0
	for k in mini(4, order.size()):
		whole += float(sum[order[k]])
	for k in 4:
		var used := k < order.size() and whole > 0.0
		bones.append(int(order[k]) if used else 0)
		weights.append(float(sum[order[k]]) / whole if used else 0.0)


static func _cut_surface(arrays: Array, mats: Array, names: PackedStringArray, line: Dictionary, rules: Dictionary,
		collar: Array, boots: bool) -> void:
	if float(rules.get("torso", 0.0)) > 0.0 and not (arrays[Mesh.ARRAY_BONES] as PackedInt32Array).is_empty():
		for k in SPLITS:
			_split(arrays)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if points.is_empty() or bones.is_empty():
		return
	var per := bones.size() / points.size()
	var torso := float(rules.get("torso", 0.0))
	var arms := float(rules.get("arms", 1.0))
	var shoulder := float(rules.get("shoulder", 0.0))
	var bust := float(rules.get("bust", 0.0))
	var legs := float(rules.get("legs", 0.0))
	var skirt := float(rules.get("skirt", 0.0))
	var fall := float(rules.get("fall", 1.0))
	var hem := float(rules.get("hem", HEM))
	var leg_table: Array = LEGS_IN_BOOTS if boots else LEGS
	var was := PackedVector3Array()
	var now := PackedVector3Array()
	was.resize(points.size())
	now.resize(points.size())
	var known := {}   # a point is in the mesh once per UV seam: worked out once, so a seam can't open
	for i in points.size():
		var p := points[i]
		var seen: Variant = known.get(p)
		if seen != null:
			was[i] = seen[0]
			now[i] = seen[1]
			points[i] = seen[2]
			continue
		var sum := Vector3.ZERO
		var basis_x := Vector3.ZERO
		var basis_y := Vector3.ZERO
		var basis_z := Vector3.ZERO
		var arm := 0.0
		for k in per:
			var w := weights[i * per + k]
			if w <= 0.0:
				continue
			var m: Transform3D = mats[bones[i * per + k]]
			sum += (m * p) * w
			basis_x += m.basis.x * w
			basis_y += m.basis.y * w
			basis_z += m.basis.z * w
			if line.has(names[bones[i * per + k]]):
				arm += w
		var move := Vector3.ZERO
		var body := 1.0 - arm
		if torso > 0.0 and body > 0.0:
			var row := at(TORSO, sum.y if fall <= 1.0 else maxf(sum.y, POCKETS_AT))   # a coat falls straight from there
			var ahead := sum.z - MIDDLE_Z
			var wide := _share(float(row[0]), torso)
			if wide > 1.0 and not rules.has("length"):
				wide = 1.0 + (wide - 1.0) * lerpf(1.0, hem, smoothstep(0.72, 0.86, sum.y))
			move.x += sum.x * (wide - 1.0) * body
			move.z += ahead * (_share(float(row[1] if ahead > 0.0 else row[2]), torso) - 1.0) * body
			if bust > 0.0 and sum.y > 1.0:
				move.z += bust * _swell(sum, BUST_AT, BUST_UP, BUST_DOWN, BUST_FLAT, BUST_SIDE) \
						* smoothstep(0.0, 0.09, sum.z) * body
			move.z -= SEAT * _swell(sum, SEAT_AT, SEAT_UP, SEAT_DOWN * fall, SEAT_FLAT, SEAT_SIDE) \
					* smoothstep(0.03, 0.10, -sum.z) * body
			if skirt > 0.0:
				var room := skirt * exp(-pow((sum.y - SKIRT_AT) / (SKIRT_HIGH * (fall if sum.y < SKIRT_AT else 1.0)), 2.0)) * body
				if fall > 1.0:
					room += POCKETS * (1.0 - smoothstep(POCKETS_AT, POCKETS_AT + 0.14, sum.y)) * body
				move.x += sum.x * room
				move.z += ahead * room
			if legs > 0.0 and sum.y < 0.90:
				var mid := Vector2(signf(sum.x) * _leg_x(sum.y) * wide, -0.020 - maxf(0.0, 0.55 - sum.y) * 0.10)
				var much := lerpf(1.0, legs, smoothstep(0.45, 0.60, sum.y)) if boots else legs
				var share := lerpf(1.0, float(at(leg_table, sum.y)[0]), much)
				move.x += (sum.x + move.x - mid.x) * (share - 1.0) * body
				move.z += (sum.z + move.z - mid.y) * (share - 1.0) * body
		if arm > 0.0:
			var slim := smoothstep(SLEEVE_FROM, SLEEVE_TO, sum.y)
			for k in per:
				var w := weights[i * per + k]
				var bone: Variant = line.get(names[bones[i * per + k]])
				if w <= 0.0 or bone == null or slim <= 0.0:
					continue
				var from: Vector3 = bone[0]
				var along: Vector3 = bone[1]
				var out := (sum - from) - along * (sum - from).dot(along)
				move += out * (arms - 1.0) * w * slim
			move.x -= signf(sum.x) * shoulder * arm * smoothstep(SHOULDER_FROM, SHOULDER_TO, sum.y)
		if not collar.is_empty() and sum.y > float(collar[0]):
			var share := lerpf(float(collar[2]), float(collar[1]), smoothstep(-0.12, 0.0, sum.z))
			move.y += (sum.y - float(collar[0])) * (share - 1.0)
		var to := p
		if move != Vector3.ZERO:
			to = p + Basis(basis_x, basis_y, basis_z).inverse() * move
		known[p] = [sum, sum + move, to]
		was[i] = sum
		now[i] = sum + move
		points[i] = to
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = _normals(arrays, was, now)


## The middle of a leg at rest: along the bone to the knee, then in to the ankle.
static func _leg_x(y: float) -> float:
	if y > 0.53:
		return 0.0989 + (0.96 - y) * 0.0555
	return lerpf(0.104, 0.1227, clampf((y - 0.10) / 0.43, 0.0, 1.0))


## The game's own normals, turned as the cloth around each point turned. Points at one place count as one, so a round
## form is shaded round across the seams; hard edges stay hard.
static func _normals(arrays: Array, was: PackedVector3Array, now: PackedVector3Array) -> PackedVector3Array:
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var index: Variant = arrays[Mesh.ARRAY_INDEX]
	if normals.size() != was.size() or not index is PackedInt32Array:
		return normals
	var tris: PackedInt32Array = index
	var first := {}   # place -> the first point there
	var same := PackedInt32Array()
	same.resize(was.size())
	for i in was.size():
		if not first.has(was[i]):
			first[was[i]] = i
		same[i] = first[was[i]]
	var before := PackedVector3Array()
	var after := PackedVector3Array()
	before.resize(was.size())
	after.resize(was.size())
	for t in range(0, tris.size() - 2, 3):
		var a := same[tris[t]]
		var b := same[tris[t + 1]]
		var c := same[tris[t + 2]]
		var n := (was[c] - was[a]).cross(was[b] - was[a])
		var m := (now[c] - now[a]).cross(now[b] - now[a])
		before[a] += n
		before[b] += n
		before[c] += n
		after[a] += m
		after[b] += m
		after[c] += m
	for i in normals.size():
		var from := before[same[i]].normalized()
		var to := after[same[i]].normalized()
		if from != Vector3.ZERO and to != Vector3.ZERO:
			normals[i] = (normals[i] + to - from).normalized()
	return normals


## Her body as it is under clothes: what a top or trousers cover is left out, so nothing can come through, and her arms
## are bare where the sleeve ends instead of her painted one. source: her body's surfaces as read. head and custom make
## the head's surface as the game's CharacterLook prepares it.
## sleeves: "" (no top), "short", "long", "none". length: "" (no trousers), "short", "long", "boots" (in tall boots).
static func undressed(source: Array, rest: Array, sleeves: String, length: String, head: Transform3D, custom: Array) -> Array:
	var out: Array = []
	var arm: Array = []
	var colour := _hand_uv(source, rest)
	for one: Dictionary in source:
		var arrays: Array = one["arrays"]
		var part := CharacterLook.part_for_surface(String(one["name"]))
		if part == CharacterLook.PART_SHIRT:
			if sleeves == "short" or sleeves == "long":
				arm = _arms(arrays, rest, sleeves == "long", colour)
			_leave_out(arrays, rest, func(p: Vector3, on_arm: bool) -> bool:
				if on_arm:
					return sleeves == "short" or sleeves == "long"
				if sleeves == "" or (p.y > NECK.y and Vector2(p.x, p.z - NECK.z).length() < NECK_WIDE):
					return false
				if sleeves == "none" and p.y > ARMHOLE:
					return false   # seen through the armhole of a vest
				return p.y > HIP or length != "")
			if sleeves == "none":
				_shoulders_in(arrays, rest)
		elif part == CharacterLook.PART_JEANS and length != "":
			var top := float(LEGS_LEFT.get(length, 9.0))
			_leave_out(arrays, rest, func(p: Vector3, _on_arm: bool) -> bool: return p.y > top)
			if length != "short":
				_legs_in(arrays, rest)
		elif part == CharacterLook.PART_HEAD or part == CharacterLook.PART_HAIR:
			arrays[Mesh.ARRAY_CUSTOM0] = CharacterLook._face_space(arrays[Mesh.ARRAY_VERTEX], head)   # the painted face
		out.append({"name": one["name"], "arrays": arrays, "flags": int(custom[out.size()]) if out.size() < custom.size() else 0})
	if not arm.is_empty():
		out.append({"name": ARM_SURFACE, "arrays": arm})
	return out


## Under a vest she keeps her painted sleeves: they come in as far as the vest's shoulders do.
static func _shoulders_in(arrays: Array, rest: Array) -> void:
	var placed := _places(arrays, rest)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var p: Vector3 = placed[0][i]
		points[i].x -= signf(p.x) * ARM_IN * placed[2][i] * smoothstep(SHOULDER_FROM, SHOULDER_TO, p.y)
	arrays[Mesh.ARRAY_VERTEX] = points


## What is left of her leggings under long trousers, slimmer: the trousers are.
static func _legs_in(arrays: Array, rest: Array) -> void:
	var placed := _places(arrays, rest)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var p: Vector3 = placed[0][i]
		var middle := Vector3(signf(p.x) * _leg_x(p.y), p.y, -0.020 - maxf(0.0, 0.55 - p.y) * 0.10)
		points[i] += (p - middle) * (LEGGING - 1.0)
	arrays[Mesh.ARRAY_VERTEX] = points


## Where every point of a surface is at rest, and whether an arm bone moves it most, and how much the arm does.
static func _places(arrays: Array, rest: Array) -> Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / maxi(1, points.size())
	var at_rest := PackedVector3Array()
	var on_arm := PackedByteArray()
	at_rest.resize(points.size())
	on_arm.resize(points.size())
	var share := PackedFloat32Array()
	share.resize(points.size())
	for i in points.size():
		var sum := Vector3.ZERO
		var arm := 0.0
		for k in per:
			var w := weights[i * per + k]
			if w > 0.0:
				var b := bones[i * per + k]
				sum += (rest[0][b] * points[i]) * w
				if (rest[1][b] as String).contains("arm"):
					arm += w
		at_rest[i] = sum
		on_arm[i] = 1 if arm > 0.5 else 0
		share[i] = arm
	return [at_rest, on_arm, share]


## Takes the triangles out for which gone(middle, all three on an arm) is true. The points stay: nothing else changes.
static func _leave_out(arrays: Array, rest: Array, gone: Callable) -> void:
	var placed := _places(arrays, rest)
	var tris: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var left := PackedInt32Array()
	for t in range(0, tris.size() - 2, 3):
		var a := tris[t]
		var b := tris[t + 1]
		var c := tris[t + 2]
		var middle: Vector3 = (placed[0][a] + placed[0][b] + placed[0][c]) / 3.0
		if not gone.call(middle, placed[1][a] + placed[1][b] + placed[1][c] == 3):
			left.append(a)
			left.append(b)
			left.append(c)
	if left.is_empty():
		left = PackedInt32Array([0, 0, 0])   # a surface can't be empty: one triangle without a size
	arrays[Mesh.ARRAY_INDEX] = left


## The place in the body's texture of the outer side of her hand just under the wrist: plain skin.
static func _hand_uv(source: Array, rest: Array) -> Vector2:
	var best := Vector2.ZERO
	var far := -1.0
	for one: Dictionary in source:
		if CharacterLook.part_for_surface(String(one["name"])) != CharacterLook.PART_SKIN:
			continue
		var arrays: Array = one["arrays"]
		var placed := _places(arrays, rest)
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		for i in uvs.size():
			var p: Vector3 = placed[0][i]
			if p.y >= WRIST_FROM and p.y <= WRIST_TO and absf(p.x) > far:
				far = absf(p.x)
				best = uvs[i]
	return best


## Her sleeve made into her arm: the same points and bones, drawn in to an arm's width, coloured as her hand is.
static func _arms(source: Array, rest: Array, fore_only: bool, colour: Vector2) -> Array:
	var arrays := source.duplicate()
	var placed := _places(arrays, rest)
	var tris: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var top := 1.26 if fore_only else ARM_TOP
	var left := PackedInt32Array()
	for t in range(0, tris.size() - 2, 3):
		var keep := true
		for k in 3:
			var i := tris[t + k]
			keep = keep and placed[1][i] == 1 and placed[0][i].y < top
		if keep:
			for k in 3:
				left.append(tris[t + k])
	if left.is_empty():
		return []
	arrays[Mesh.ARRAY_INDEX] = left
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in points.size():
		var p: Vector3 = placed[0][i]
		if placed[1][i] != 1 or p.y >= top:
			continue
		var row := at(ARM, p.y)
		var side := signf(p.x)
		var middle := Vector3(side * float(row[0]), p.y, float(row[1]))
		var out := p - middle
		out.y = 0.0
		if p.y > WRIST_KEEP or out.length() > 0.034:
			var wide := float(row[2]) * (FORE_SHARE if fore_only and p.y > 1.10 else 1.0)   # well inside a long sleeve
			var to := middle + out.normalized() * minf(wide, out.length())
			to.x -= side * ARM_IN * smoothstep(SHOULDER_FROM, SHOULDER_TO, p.y)
			points[i] += to - p
		normals[i] = out.normalized()
		uvs[i] = colour
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	return arrays
