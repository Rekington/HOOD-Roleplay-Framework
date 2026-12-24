extends Node
## The Herald held in two hands: the arms and the open paper on a body as everybody sees it, the reader's own hands in
## front of their eyes, and the paper's models (the leaves of the paper, the folded copy). MIT License, Copyright
## (c) 2026 Rekington. Docs: docs/newspaper.md "The paper in the hand". Used by views/newspaper.gd only; loaded as a
## piece by main.gd, setup does nothing.
##
## There is one paper for everybody (class Paper): the same leaves, the same turn and the same places for the hands are
## used on a body in the city and in front of the reader's own eyes. Spread 0 is the closed paper: page 1 towards the
## reader, the front page on the outside too. Spread 1 is pages 2 and 3, spread 2 pages 4 and 5, and so on, as many as
## the edition has: then the outside is the front page (the right half for whoever faces the reader) and the last page (the left half).
##
## The game has no clip for a held newspaper and its rig can't be edited, so the arms are placed after the game's own
## animation, each frame, with a SkeletonModifier3D on CharacterVisual.skeleton (as parts/lean.gd leans a body): the
## paper hangs in front of the chest and each arm bends so that its hand closes round a side edge. Legs, back and head
## stay the game's, so walking, crouching and sitting go on under it. Every GLB body has the same bone names; arm
## lengths are taken from its own rests.
##
## Body space here (the "body" bone): +Z is ahead, +X the body's left, +Y up.

const LEAF := Vector2(0.3, 0.4)        # one page, metres (the print is 1080 by 1440)
const PAPER_AT := Vector3(0.0, 0.46, 0.36)   # the paper's middle when held up
const PAPER_LOW := Vector3(0.0, 0.1, 0.26)   # where it comes up from
const PAPER_LEAN := 18.0               # degrees the top leans away from the reader
const OPEN_ANGLE := 6.0                # degrees each half of a spread comes back from flat
const GRIP := Vector2(0.285, -0.065)   # where the hands hold a page: from its inner edge out, and from its middle up
const FINGERS := Vector3(0.55, 0.35, 0.75)   # the way the fingers point (x towards the middle)
const PALM := Vector3(0.8, 0.1, -0.6)        # the way the palm looks (x towards the middle)
const WRIST_BACK := Vector2(0.09, 0.02)      # the wrist behind the paper's edge: along the fingers, along the palm
const ELBOW := Vector3(0.35, -1.0, -0.2)     # the way the elbows point (x outwards)
const RAISE_SECONDS := 0.2
const TURN_SECONDS := 0.45             # a page goes over in this, for the reader and for everybody
const SEEN_FROM := 60.0                # metres
const FOLDED := Vector3(0.55, 0.5, 1.0)   # the paper's size while it is still folded, against open
const FOLDED_TILT := 59.0              # degrees it lies back then
const LEAF_BEND := 0.45                # how much narrower a page is half way over, so it never touches the eyes
const TURN_LOW := 0.07                 # how much lower the hand takes a page half way over, so it covers less print
const LEAN_LIGHT := 7.0                # degrees the light falls on the two halves over and under the middle fold
const CRINKLE := 0.0006                # how far the paper is really uneven
const CRINKLE_LIGHT := 0.0016          # and how far the light on it says
const FOLDED_SIZE := Vector3(0.21, 0.014, 0.28)   # a folded copy lying: its page is as wide and long as the print
const ARMS := "res://assets/FirstPersonAnims/Arms/Arms.glb"


func setup(_hood, _net) -> void:
	pass


## A new holder on a body's skeleton (add_child is done here). `amount` 1.0: the paper is up at once. `spread`: how far
## it is turned already. See Paper.wear for the rest.
static func hold_on(skeleton: Skeleton3D, faces: Callable, front: Material, last: Material, amount: float, spread := 0) -> Reader:
	var reader := Reader.new()
	reader.name = "HoodRpHeraldHold"
	reader.build(faces, front, last, spread)
	reader.amount = amount
	reader.influence = amount
	skeleton.add_child(reader)
	return reader


## Lets go of the meshes kept for the next paper: called when the view goes, so none outlives the drawing.
static func forget() -> void:
	Shape._leaves.clear()


## The paper by itself, for the reader's own eyes. `grip` as GRIP.
static func paper(faces: Callable, front: Material, last: Material, grip: Vector2) -> Paper:
	var made := Paper.new()
	made.name = "Paper"
	made.grip = grip
	made.build(faces, front, last)
	return made


static func folded_mesh() -> ArrayMesh:
	return Shape.folded_mesh()


static func own_hands() -> Hands:
	var hands := Hands.new()
	hands.name = "HeraldHands"
	hands.build()
	return hands


# ------------------------------------------------------------------ the sums and the paper's models

## In a class of its own: an inner class can use another one's functions, not those of the file around it.
class Shape:
	## Shoulder to wrist in two bones: [upper arm, lower arm, wrist], each bone's Y along it and X the elbow's hinge.
	static func two_bone(shoulder: Vector3, wrist: Vector3, upper: float, lower: float, pole: Vector3) -> Array:
		var way := wrist - shoulder
		var far := clampf(way.length(), 0.05, (upper + lower) * 0.999)
		way = way.normalized() if way.length() > 0.001 else Vector3.DOWN
		var reached := shoulder + way * far
		var along := (upper * upper + far * far - lower * lower) / (2.0 * far)
		var out := sqrt(maxf(0.0, upper * upper - along * along))
		var side := pole - way * pole.dot(way)
		side = side.normalized() if side.length() > 0.001 else way.cross(Vector3.RIGHT).normalized()
		var elbow := shoulder + way * along + side * out
		var a := (elbow - shoulder).normalized()
		var b := (reached - elbow).normalized()
		var hinge := a.cross(b)
		hinge = hinge.normalized() if hinge.length() > 0.0001 else side.cross(a).normalized()
		return [Transform3D(Basis(hinge, a, hinge.cross(a)), shoulder), Transform3D(Basis(hinge, b, hinge.cross(b)), elbow), reached]


	## The hand on an edge: its basis and where the wrist is. side 1.0 left, -1.0 right. In the body's space.
	static func hand_on(edge: Vector3, side: float, fingers: Vector3, palm: Vector3, back: Vector2) -> Transform3D:
		var y := Vector3(-side * fingers.x, fingers.y, fingers.z).normalized()
		var p := Vector3(-side * palm.x, palm.y, palm.z).normalized()
		var x := p * side
		x = (x - y * x.dot(y)).normalized()
		return Transform3D(Basis(x, y, x.cross(y)), edge - y * back.x - p * back.y)

	static var _leaves := {}   # side -> its mesh, made once

	## One leaf of the paper, the fold at x 0: side 1.0 lies on the reader's left (+X), -1.0 on the right. Surface 0 is the
	## side towards the reader (-Z), surface 1 the outside (+Z); each reads the right way round from its own side.
	static func leaf_mesh(side: float) -> ArrayMesh:
		if _leaves.has(side):
			return _leaves[side]
		var mesh := ArrayMesh.new()
		var cells := Vector2i(10, 16)
		for inside: bool in [true, false]:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for iy in cells.y:
				for ix in cells.x:
					var corners: Array = []
					for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
						var u := float(ix + c.x) / cells.x   # across the page as whoever looks at this side reads it
						var v := float(iy + c.y) / cells.y
						var x := (1.0 - u if inside else u) * LEAF.x - (LEAF.x if side < 0.0 else 0.0)
						var out := _light_on(x, v, iy < cells.y / 2.0)
						corners.append([Vector3(x, (0.5 - v) * LEAF.y, _uneven(x, v) * CRINKLE - (0.0006 if inside else 0.0)), Vector2(u, v),
							-out if inside else out])
					_quad(st, corners)
			st.commit(mesh)
		_leaves[side] = mesh
		return mesh

	static func _uneven(x: float, v: float) -> float:
		return sin(x * 77.0 + v * 9.0) + sin(x * 37.0 - v * 31.0) + sin(x * 157.0 + v * 47.0) * 0.5

	## Which way the outside looks at a point: the crinkle and the two halves over and under the middle fold are only in
	## the light, so the leaves lie on each other without one coming through the other.
	static func _light_on(x: float, v: float, upper: bool) -> Vector3:
		var across := (_uneven(x + 0.002, v) - _uneven(x - 0.002, v)) / 0.004 * CRINKLE_LIGHT
		var down := (_uneven(x, v + 0.005) - _uneven(x, v - 0.005)) / (0.01 * LEAF.y) * CRINKLE_LIGHT
		var lean := tan(deg_to_rad(LEAN_LIGHT)) * (1.0 if upper else -1.0)
		return Vector3(-across, down + lean, 1.0).normalized()


	## A copy folded shut and lying: the front page up, its top to -Z, and the front page again under it.
	static func folded_mesh() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var cells := Vector2i(4, 6)
		for under: bool in [false, true]:
			st.set_smooth_group(1 if under else 0)
			for iy in cells.y:
				for ix in cells.x:
					var corners: Array = []
					for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
						var u := float(ix + c.x) / cells.x
						var v := float(iy + c.y) / cells.y
						corners.append([_folded_point(1.0 - u if under else u, v, under), Vector2(u, v)])
					_quad(st, corners)
		# the cut edges: paper with no print on it (the corner of the page's margin)
		st.set_smooth_group(2)
		var blank := Vector2(0.015, 0.012)
		for i in cells.y:
			var v0 := float(i) / cells.y
			var v1 := float(i + 1) / cells.y
			_quad(st, [[_folded_point(0.0, v0, false), blank], [_folded_point(0.0, v1, false), blank],
				[_folded_point(0.0, v0, true), blank], [_folded_point(0.0, v1, true), blank]])
			_quad(st, [[_folded_point(1.0, v1, false), blank], [_folded_point(1.0, v0, false), blank],
				[_folded_point(1.0, v1, true), blank], [_folded_point(1.0, v0, true), blank]])
		for i in cells.x:
			var u0 := float(i) / cells.x
			var u1 := float(i + 1) / cells.x
			_quad(st, [[_folded_point(u1, 0.0, false), blank], [_folded_point(u0, 0.0, false), blank],
				[_folded_point(u1, 0.0, true), blank], [_folded_point(u0, 0.0, true), blank]])
			_quad(st, [[_folded_point(u0, 1.0, false), blank], [_folded_point(u1, 1.0, false), blank],
				[_folded_point(u0, 1.0, true), blank], [_folded_point(u1, 1.0, true), blank]])
		st.generate_normals()
		return st.commit()


	## u 0 to 1 along +X, v 0 to 1 along +Z. Thicker towards the fold (v 1), with a little crinkle.
	static func _folded_point(u: float, v: float, under: bool) -> Vector3:
		var thick := FOLDED_SIZE.y * lerpf(0.35, 0.5, v)
		var crinkle := sin(u * 13.0 + v * 7.0) * 0.0012
		return Vector3((u - 0.5) * FOLDED_SIZE.x, crinkle + (-thick if under else thick), (v - 0.5) * FOLDED_SIZE.z)


	## corners: [[place, uv, normal (or none)] x 4], top left, top right, bottom left, bottom right as seen from outside.
	static func _quad(st: SurfaceTool, corners: Array) -> void:
		for i: int in [0, 1, 2, 1, 3, 2]:
			st.set_uv(corners[i][1])
			if (corners[i] as Array).size() > 2:
				st.set_normal(corners[i][2])
			st.add_vertex(corners[i][0])


# ------------------------------------------------------------------ a body that reads

## The paper itself, in the body space above: the fold stands along Y, the reader is on the -Z side.
class Paper extends Node3D:
	var grip := GRIP
	var open := 1.0            # 0.0 still folded to 1.0 unfolded
	var left_hand := Vector3.ZERO    # where the hands hold it now, in this node's space
	var right_hand := Vector3.ZERO
	var front: Material        # the outside: the front page, and the last page
	var last: Material
	var _faces: Callable
	var _left: MeshInstance3D
	var _right: MeshInstance3D
	var _leaf: MeshInstance3D  # the page that goes over
	var _at := 0
	var _from := 0
	var _turned := -1.0        # 0 to 1 while a page goes over, else -1
	var _still := false        # held in the middle of a turn (stand)
	var _over := false         # the page has passed the middle

	func build(faces: Callable, front_in: Material, last_in: Material) -> void:
		_left = _leaf_node(1.0)
		_right = _leaf_node(-1.0)
		_leaf = _leaf_node(-1.0)
		wear(faces, front_in, last_in)

	func _leaf_node(side: float) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		mi.mesh = Shape.leaf_mesh(side)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = SEEN_FROM
		add_child(mi)
		return mi

	## The print: `faces`.call(page) gives the material of a page as the reader sees it (1 the front page, 0 none), `front_in`
	## and `last_in` are the two pages on the outside.
	func wear(faces: Callable, front_in: Material, last_in: Material) -> void:
		_faces = faces
		front = front_in
		last = last_in
		print_again()
		pose()

	func spread() -> int:
		return _at

	func turning() -> bool:
		return _turned >= 0.0

	## Turns to a spread; a turn still going on is done first.
	func go(to: int) -> void:
		if to == _at:
			return
		_from = _at
		_at = to
		_turned = 0.0
		_still = false
		print_again()
		pose()

	## Is at a spread, at once.
	func jump(to: int) -> void:
		_from = to
		_at = to
		_turned = -1.0
		_still = false
		print_again()
		pose()

	## Stands still in the middle of a turn, for a picture of it.
	func stand(from: int, to: int, turned: float) -> void:
		_from = from
		_at = to
		_turned = clampf(turned, 0.0, 1.0)
		_still = true
		print_again()
		pose()

	func step(delta: float) -> void:
		if _turned < 0.0 or _still:
			return
		_turned += delta / TURN_SECONDS
		if _turned >= 1.0:
			jump(_at)
			return
		if _over != (_share() >= 0.5):
			print_again()
		pose()

	## The page that goes over: 0.0 on the right half, 1.0 on the left.
	func _share() -> float:
		return smoothstep(0.0, 1.0, 1.0 - _turned if _at < _from else _turned)

	## 0.0 closed, 1.0 a spread.
	func _opened() -> float:
		if _turned >= 0.0 and mini(_at, _from) == 0:
			return _share()
		return 1.0 if _at > 0 else 0.0

	## Which page is on which side now.
	func print_again() -> void:
		if not _faces.is_valid():
			return
		var turn := _turned >= 0.0
		var low := mini(_at, _from) if turn else _at
		var high := maxi(_at, _from) if turn else _at
		_over = turn and _share() >= 0.5
		_left.visible = low > 0
		_leaf.visible = turn
		_put(_left, _faces.call(low * 2) if low > 0 else front, front)
		_put(_right, _faces.call(high * 2 + 1), front if high == 0 or (low == 0 and not _over) else last)
		if turn:
			_put(_leaf, _faces.call(low * 2 + 1), _faces.call(high * 2))

	func _put(leaf: MeshInstance3D, inside: Material, outside: Material) -> void:
		leaf.set_surface_override_material(0, inside)
		leaf.set_surface_override_material(1, outside)

	func pose() -> void:
		var opened := _opened()
		var angle := deg_to_rad(OPEN_ANGLE) * opened
		var fold := Vector3(LEAF.x / 2.0 * (1.0 - opened), 0.0, 0.0)   # closed, the page is in the middle; open, the fold is
		_left.transform = Transform3D(Basis(Vector3.UP, angle), fold)
		_right.transform = Transform3D(Basis(Vector3.UP, -angle), fold)
		var closed_left := fold + Vector3(grip.x - LEAF.x, grip.y, 0.0)
		left_hand = _left.transform * Vector3(grip.x, grip.y, 0.0) if _left.visible else closed_left
		right_hand = _right.transform * Vector3(-grip.x, grip.y, 0.0)
		if _turned < 0.0:
			return
		var t := _share()
		_leaf.transform = Transform3D(Basis(Vector3.UP, -lerpf(angle + 0.02, PI - angle - 0.02, t))
			* Basis.from_scale(Vector3(1.0 - LEAF_BEND * sin(PI * t), 1.0, 1.0)), fold - Vector3(0.0, 0.0, 0.003))
		var edge := _leaf.transform * Vector3(-grip.x, grip.y - TURN_LOW * sin(PI * t), 0.0)
		right_hand = right_hand.lerp(edge, 1.0 - smoothstep(0.45, 0.95, t))   # the right hand takes the page half way over
		if not _left.visible:
			left_hand = closed_left.lerp(edge, smoothstep(0.5, 0.85, t))   # opening: the left hand takes it from there

	## How it lies in the hands while it is still being unfolded.
	func fold_basis() -> Basis:
		return Basis(Vector3.RIGHT, -deg_to_rad(FOLDED_TILT) * (1.0 - open)) * Basis.from_scale(FOLDED.lerp(Vector3.ONE, open))


## On a CharacterVisual's skeleton. goal 1.0 up, 0.0 down; paper.open and paper.go(spread) are set by the view.
class Reader extends SkeletonModifier3D:
	var goal := 1.0
	var amount := 0.0
	var miss := 0.0            # metres the hands were short of the paper at the last pose (parts/selftest_newspaper.gd)
	var hands_up := 0.0        # metres the lower hand was over its shoulder's elbow, at the last pose
	var apart := 0.0           # metres between the two hands' places on the paper, at the last pose
	var poses := 0             # how often it was posed
	var paper: Paper
	var _bones := {}           # name -> index, {} until they are looked up
	var _lengths := {}         # "upper.l" ... -> metres

	func build(faces: Callable, front: Material, last: Material, spread: int) -> void:
		paper = Paper.new()
		paper.name = "Paper"
		add_child(paper)
		paper.build(faces, front, last)
		paper.jump(spread)

	func turning() -> bool:
		return paper.turning()

	func _process(delta: float) -> void:
		amount = move_toward(amount, goal, delta / RAISE_SECONDS)
		influence = smoothstep(0.0, 1.0, amount)
		paper.step(delta)

	func _look_up(skel: Skeleton3D) -> bool:
		if not _bones.is_empty():
			return true
		var found := {}
		for bone: String in ["body", "upperarm.l", "lowerarm.l", "hand.l", "upperarm.r", "lowerarm.r", "hand.r"]:
			var at := skel.find_bone(bone)
			if at < 0:
				return false
			found[bone] = at
		for side: String in ["l", "r"]:
			_lengths["upper." + side] = skel.get_bone_rest(found["lowerarm." + side]).origin.length()
			_lengths["lower." + side] = skel.get_bone_rest(found["hand." + side]).origin.length()
		_bones = found
		return true

	func _process_modification() -> void:
		var skel := get_skeleton()
		if skel == null or not _look_up(skel):
			paper.visible = false
			return
		var body := skel.get_bone_global_pose(_bones["body"]).orthonormalized()
		var up := smoothstep(0.0, 1.0, amount)
		var lean := deg_to_rad(PAPER_LEAN)
		var frame := Transform3D(Basis(Vector3.RIGHT, Vector3(0, cos(lean), sin(lean)), Vector3(0, -sin(lean), cos(lean))),
			PAPER_LOW.lerp(PAPER_AT, up))
		var held := frame * Transform3D(paper.fold_basis(), Vector3.ZERO)
		paper.visible = amount > 0.15
		paper.transform = body * held
		apart = paper.left_hand.distance_to(paper.right_hand)
		miss = 0.0
		hands_up = 10.0
		for side: String in ["l", "r"]:
			var sign_of := 1.0 if side == "l" else -1.0
			var edge := held * (paper.left_hand if side == "l" else paper.right_hand)
			var hand := body * Shape.hand_on(edge, sign_of, FINGERS, PALM, WRIST_BACK)
			var shoulder := skel.get_bone_global_pose(_bones["upperarm." + side]).origin
			var arm := Shape.two_bone(shoulder, hand.origin, _lengths["upper." + side], _lengths["lower." + side],
				body.basis * Vector3(sign_of * ELBOW.x, ELBOW.y, ELBOW.z))
			skel.set_bone_global_pose(_bones["upperarm." + side], arm[0])
			skel.set_bone_global_pose(_bones["lowerarm." + side], arm[1])
			skel.set_bone_global_pose(_bones["hand." + side], Transform3D(hand.basis, arm[2] as Vector3))
			miss = maxf(miss, (arm[2] as Vector3).distance_to(hand.origin))
			hands_up = minf(hands_up, ((arm[2] as Vector3) - (arm[1] as Transform3D).origin).dot(body.basis.y))
		poses += 1


# ------------------------------------------------------------------ the reader's own hands

## The game's first-person arms in the paper's own small 3D view, a hand on each side of the sheet: fingers behind it,
## thumbs in front. The camera is at the origin and looks along -Z.
class Hands extends Node3D:
	const SHOULDER := Vector3(0.17, -0.27, -0.05)   # x outwards, z ahead
	const FP_FINGERS := Vector3(0.5, 0.35, 0.8)
	const FP_PALM := Vector3(0.75, 0.1, -0.65)
	const FP_BACK := Vector2(0.085, 0.012)
	const FP_ELBOW := Vector3(0.5, -1.0, -0.1)
	const CURL := [0.25, 0.3, 0.2]                  # how far each finger joint bends, radians
	var skeleton: Skeleton3D
	var _bones := {}
	var _lengths := Vector2(0.322, 0.237)
	var _meshes: Array[MeshInstance3D] = []

	func build() -> void:
		var scene := load(ARMS) as PackedScene
		var model: Node3D = scene.instantiate() as Node3D if scene != null else null
		if model == null:
			return
		add_child(model)
		var found := model.find_children("*", "Skeleton3D", true, false)
		if found.is_empty():
			return
		var skel := found[0] as Skeleton3D
		for bone: String in ["upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R"]:
			var at := skel.find_bone(bone)
			if at < 0:
				return
			_bones[bone] = at
		skeleton = skel
		# the rig looks along its own +Z, the camera along -Z
		var inside := skel.transform
		var up: Node = skel.get_parent()
		while up != null and up != self:
			if up is Node3D:
				inside = (up as Node3D).transform * inside
			up = up.get_parent()
		transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * inside.affine_inverse()
		_lengths = Vector2(skel.get_bone_rest(_bones["forearm.L"]).origin.length(), skel.get_bone_rest(_bones["hand.L"]).origin.length())
		skel.reset_bone_poses()
		for i in skel.get_bone_count():
			var bone_name := String(skel.get_bone_name(i))
			if bone_name.begins_with("f_"):
				var joint := clampi(int(bone_name.get_slice(".", 1)) - 1, 0, 2)
				var bent := skel.get_bone_rest(i).basis.orthonormalized() * Basis(Vector3.RIGHT, CURL[joint])
				skel.set_bone_pose_rotation(i, bent.get_rotation_quaternion())
		var skin := load(ArmsViewmodel.ARM_ALBEDO) as Texture2D
		for node: Node in model.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if skin != null:
				mi.material_override = CharacterLook.skin_material(skin, ArmsViewmodel.ARM_SKIN_GAIN)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.extra_cull_margin = 2.0
			_meshes.append(mi)

	func set_tone(tone: float) -> void:
		for mi: MeshInstance3D in _meshes:
			CharacterLook.write_skin_tone(mi, tone)

	## Puts the hands on two points of the sheet, in the camera's space.
	func place(left: Vector3, right: Vector3) -> void:
		if skeleton == null:
			return
		for side: String in ["L", "R"]:
			var sign_of := 1.0 if side == "L" else -1.0
			var at := left if side == "L" else right
			var hand := Shape.hand_on(Vector3(-at.x, at.y, -at.z), sign_of, FP_FINGERS, FP_PALM, FP_BACK)
			var arm := Shape.two_bone(Vector3(sign_of * SHOULDER.x, SHOULDER.y, SHOULDER.z), hand.origin, _lengths.x, _lengths.y,
				Vector3(sign_of * FP_ELBOW.x, FP_ELBOW.y, FP_ELBOW.z))
			skeleton.set_bone_global_pose(_bones["upper_arm." + side], arm[0])
			skeleton.set_bone_global_pose(_bones["forearm." + side], arm[1])
			skeleton.set_bone_global_pose(_bones["hand." + side], Transform3D(hand.basis, arm[2] as Vector3))
