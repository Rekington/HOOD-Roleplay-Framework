extends Node
## A camera held at the eye by a body, as everybody near sees it: both arms and the camera itself. MIT License, Copyright (c)
## 2026 Rekington. Used by parts/photo_camera.gd only; loaded as a piece by main.gd, setup does nothing.
##
## As views/newspaper_hold.gd does for a paper: a SkeletonModifier3D after the game's own animation, so walking and crouching go
## on under it. The sums of the arms (Shape.two_bone, Shape.hand_on) are that file's. Body space (the "body" bone): +Z is
## ahead, +X the body's left, +Y up.

const EYE := Vector3(0.0, 0.075, 0.155)        # from the head bone to the middle of the camera's back
const LOW := Vector3(0.0, 0.18, 0.24)          # where it comes up from, over the body bone
const HALF := Vector2(0.066, 0.036)            # the hands hold it here: out from its middle, up from its foot
const FINGERS := Vector3(0.30, 0.55, 0.75)     # x towards the middle
const PALM := Vector3(0.90, 0.05, -0.30)
const WRIST_BACK := Vector2(0.075, 0.018)
const ELBOW := Vector3(0.45, -1.0, 0.05)       # x outwards
const RAISE_SECONDS := 0.25


func setup(_hood, _net) -> void:
	pass


## A new holder on a body's skeleton. `model`: the camera's node, its foot at 0 and its front to +Z. `amount` 1.0: up at once.
static func hold_on(skeleton: Skeleton3D, model: Node3D, shape: Variant, amount: float) -> Holder:
	var holder := Holder.new()
	holder.name = "HoodRpCameraHold"
	holder.shape = shape
	holder.model = model
	holder.amount = amount
	holder.influence = amount
	holder.add_child(model)
	skeleton.add_child(holder)
	return holder


class Holder extends SkeletonModifier3D:
	var goal := 1.0
	var amount := 0.0
	var miss := 0.0            # metres the hands were short of the camera at the last pose (parts/selftest_photocam.gd)
	var poses := 0
	var shape: Variant         # views/newspaper_hold.gd Shape
	var model: Node3D
	var _bones := {}
	var _lengths := {}

	func _process(delta: float) -> void:
		amount = move_toward(amount, goal, delta / RAISE_SECONDS)
		influence = smoothstep(0.0, 1.0, amount)

	func _look_up(skel: Skeleton3D) -> bool:
		if not _bones.is_empty():
			return true
		var found := {}
		for bone: String in ["body", "head", "upperarm.l", "lowerarm.l", "hand.l", "upperarm.r", "lowerarm.r", "hand.r"]:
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
		if skel == null or shape == null or not _look_up(skel):
			model.visible = false
			return
		var body := skel.get_bone_global_pose(_bones["body"]).orthonormalized()
		var head := body.affine_inverse() * skel.get_bone_global_pose(_bones["head"]).origin
		var held := Transform3D(Basis.IDENTITY, LOW.lerp(head + EYE, smoothstep(0.0, 1.0, amount)))
		model.visible = amount > 0.1
		model.transform = body * held * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.045, 0.0))
		miss = 0.0
		for side: String in ["l", "r"]:
			var sign_of := 1.0 if side == "l" else -1.0
			var edge := held * Vector3(sign_of * HALF.x, HALF.y - 0.045, 0.0)
			var hand: Transform3D = body * (shape.hand_on(edge, sign_of, FINGERS, PALM, WRIST_BACK) as Transform3D)
			var shoulder := skel.get_bone_global_pose(_bones["upperarm." + side]).origin
			var arm: Array = shape.two_bone(shoulder, hand.origin, _lengths["upper." + side], _lengths["lower." + side],
				body.basis * Vector3(sign_of * ELBOW.x, ELBOW.y, ELBOW.z))
			skel.set_bone_global_pose(_bones["upperarm." + side], arm[0])
			skel.set_bone_global_pose(_bones["lowerarm." + side], arm[1])
			skel.set_bone_global_pose(_bones["hand." + side], Transform3D(hand.basis, arm[2] as Vector3))
			miss = maxf(miss, (arm[2] as Vector3).distance_to(hand.origin))
		poses += 1
