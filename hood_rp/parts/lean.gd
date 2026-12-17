extends Node
## Lean (J76): Q left, E right, held or toggled (parts/binds.gd lean_left, lean_right, mode "lean"), with or without
## a weapon. Client side, By Rekington. All rights reserved (private test build, see LICENSE). Design: docs/lean.md. The server decides (hood_rp_server modules/lean.gd).
##
## The client only asks. Each physics frame it works out the lean the player wants (binds.gd lean_dir(); both keys
## held is upright), straightened by the rules it can see itself (local_block: a window open or typing, the inventory
## view, build mode, downed, ragdolled, a vehicle, a seat, a skateboard, sprinting, dragging a body; a toggled lean is
## dropped then), and sends `lean {dir}` on a change, at most every SEND_GAP. The server judges it (its own rules,
## cuffs and carrying too, and the wall) and shares every player's lean in the shared value `lean` with the numbers
## (shift, roll, seconds, wall probe): none of them live here.
## - Own player: until the server has answered the current ask, the view leans as far as the server's own wall probe
##   allows (the same sphere cast here), so an honest view never shows past a wall; then the server's answer wins.
## - Every player: the lean eases to its target over `seconds`. The own player's CameraPivot moves sideways and rolls
##   (first person: the view, the hands and the gun ride on it; third person: the chase camera follows the pivot), and
##   every player's body, and that of an enemy leaning out of cover (`npcs`), leans over its feet (Bend, a
##   SkeletonModifier3D on CharacterVisual.skeleton), as the server does to its own copy, where the shots are decided.
##
## For the tester (parts/selftest_lean.gd): Engine.get_meta(&"hood_rp_lean") is this node: local_block(player) ->
## String, sent_dir, amount_of(player) -> float, body_out(player) -> float, rules() -> Dictionary.

const MOD := "hood_rp"
const FEATURE := "lean"
const SHARE_KEY := "lean"
const SEND_GAP := 0.1
const META := &"hood_rp_lean"
## Shared tables that name players who can't lean: [key, why].
const TIED := [["cuffed", "cuffed"], ["surrendered", "surrendered"], ["kidnap", "held"]]
const BEND_NODE := "HoodRpLeanBend"

var hood
var net: Node
var sent_dir := 0             # the last dir the server was asked for
var _send_wait := 0.0
var _amounts := {}            # Player instance id -> amount now (-1 left to 1 right)
var _npc_ids := {}            # Npc instance id -> amount now


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_lean", self)


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_lean") and Engine.get_meta(&"hood_rp_lean") == self:
		Engine.remove_meta(&"hood_rp_lean")


## The server's shared lean value while RP runs with lean on, else {}.
func rules() -> Dictionary:
	if net == null or not net.feature_on(FEATURE):
		return {}
	var r: Variant = net.shared(SHARE_KEY, {})
	return r if r is Dictionary and bool((r as Dictionary).get("on", false)) else {}


func amount_of(p: Node) -> float:
	return float(_amounts.get(p.get_instance_id(), 0.0)) if p != null else 0.0


## Why the own player can't lean now, as far as this game can tell ("" = may lean; the server has the last word).
func local_block(p: Player) -> String:
	if UIManager == null or not UIManager.gameplay_has_focus() or UIManager.is_chat_composing():
		return "a window is open"
	if p.is_inventory_view():
		return "inventory"
	if p.is_dead():
		return "downed"
	if p.is_ragdolling():
		return "knocked over"
	if p.is_in_vehicle():
		return "in a vehicle"
	if p.is_sitting():
		return "seated"
	if p.net_skate.x > 0.5 or (p.skate != null and p.skate.is_riding()):
		return "on a skateboard"
	var flat := Vector2(p.velocity.x, p.velocity.z).length()
	if p.net_state == Player.MoveState.RUN or (Input.is_action_pressed(&"sprint") and flat > p.walk_speed * 1.1):
		return "sprinting"
	if p.is_store_building() or (p.builder != null and (p.builder.is_previewing() or p.builder.is_building())):
		return "build mode"
	if p.carry != null and p.carry.is_dragging_body():
		return "carrying a body"
	for table: Array in TIED:
		var rows: Variant = net.shared(String(table[0]), {}) if net != null else {}
		if rows is Dictionary and (rows as Dictionary).has(str(p.peer_id)):
			return String(table[1])
	return ""


func _physics_process(delta: float) -> void:
	var r := rules()
	var me: Variant = UIManager.local_player if UIManager != null else null
	var mine: Player = me as Player if me is Player and is_instance_valid(me) else null
	if r.is_empty():
		_straighten_all()
		sent_dir = 0
		return
	var want := 0
	var binds: Object = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if mine != null and binds != null:
		if local_block(mine) == "":
			want = int(binds.call(&"lean_dir"))
		else:
			binds.call(&"lean_reset")
	_send(want, delta)
	var rows: Variant = r.get("rows", {})
	var step := delta / maxf(float(r.get("seconds", 0.0)), 0.01)
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var p := node as Player
		if p == null or not p.is_inside_tree():
			continue
		var row: Variant = (rows as Dictionary).get(str(p.peer_id)) if rows is Dictionary else null
		var target := 0.0
		if p == mine:
			target = _my_target(p, want, row, r)
		elif row is Array and (row as Array).size() >= 1:
			target = clampf(float(row[0]), -1.0, 1.0)
		var id := p.get_instance_id()
		if target == 0.0 and not _amounts.has(id) and not (p == mine and p.has_meta(META)):
			continue   # META outlives a car or the pockets, which hold the camera meanwhile: straightened after
		var amount := move_toward(float(_amounts.get(id, 0.0)), target, step)
		_amounts[id] = amount
		_put(p, amount, r, p == mine)
		if amount == 0.0:
			_amounts.erase(id)
	_lean_npcs(r, step)
	for id: int in _amounts.keys():
		if not is_instance_id_valid(id):
			_amounts.erase(id)


## Enemies the server leans out of cover, and the ones still straightening.
func _lean_npcs(r: Dictionary, step: float) -> void:
	var npcs: Variant = r.get("npcs", {})
	var targets := {}   # Npc instance id -> target
	if npcs is Dictionary:
		for path: Variant in npcs:
			var npc := get_node_or_null(NodePath(String(path))) as Npc
			if npc != null:
				targets[npc.get_instance_id()] = clampf(float(npcs[path]), -1.0, 1.0)
	for id: int in _npc_ids.keys():
		if not targets.has(id):
			targets[id] = 0.0
	for id: int in targets:
		var npc: Npc = instance_from_id(id) as Npc if is_instance_id_valid(id) else null
		if npc == null:
			_npc_ids.erase(id)
			continue
		var amount := move_toward(float(_npc_ids.get(id, 0.0)), float(targets[id]), step)
		_put_bend(npc, npc.character, amount * float(r.get("shift", 0.0)))
		if amount == 0.0:
			_npc_ids.erase(id)
		else:
			_npc_ids[id] = amount


func _send(want: int, delta: float) -> void:
	_send_wait = maxf(0.0, _send_wait - delta)
	if want == sent_dir or _send_wait > 0.0:
		return
	if net.request("lean", {"dir": want}):
		sent_dir = want
		_send_wait = SEND_GAP


## The server's answer once it has judged this very ask; until then as far as the wall lets us.
func _my_target(p: Player, want: int, row: Variant, r: Dictionary) -> float:
	if want == 0:
		return 0.0
	if want == sent_dir and row is Array and (row as Array).size() >= 2 and int(row[1]) == want:
		return clampf(float(row[0]), -1.0, 1.0)
	var room := _wall_room(p, want, r)
	return float(want) * room if room >= float(r.get("min_lean", 1.0)) else 0.0


## The server's wall probe (modules/lean.gd wall_room) with the shared numbers.
func _wall_room(p: Player, dir: int, r: Dictionary) -> float:
	var shift := float(r.get("shift", 0.0))
	if shift <= 0.0 or not p.is_inside_tree() or p.camera_pivot == null:
		return 0.0
	var reach := shift + float(r.get("margin", 0.0))
	var ball := SphereShape3D.new()
	ball.radius = float(r.get("head_radius", 0.0))
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform = Transform3D(Basis.IDENTITY, p.global_transform * Vector3(0.0, p.camera_pivot.position.y, 0.0))
	q.motion = p.global_basis.x.normalized() * float(dir) * reach
	q.collision_mask = int(r.get("mask", 0))
	q.exclude = [p.get_rid()]
	var safe := p.get_world_3d().direct_space_state.cast_motion(q)
	if safe.size() < 1:
		return 0.0
	return clampf((float(safe[0]) * reach - float(r.get("margin", 0.0))) / shift, 0.0, 1.0)


func _put(p: Player, amount: float, r: Dictionary, mine: bool) -> void:
	var shift := float(r.get("shift", 0.0))
	if mine:
		_put_pivot(p, amount * shift, deg_to_rad(float(r.get("roll_deg", 0.0))) * amount)
	_put_bend(p, p.character, amount * shift)


## The own camera pivot, only while it is the player's walking camera (not in a car, a seat or the inventory view).
func _put_pivot(p: Player, side: float, roll: float) -> void:
	var pivot := p.camera_pivot
	if pivot == null or pivot.get_parent() != p or p.is_inventory_view():
		return
	var free: bool = not p.is_in_vehicle() and not p.is_sitting() and not p.is_ragdolling()
	if not free:
		side = 0.0
		roll = 0.0
	if side == 0.0 and not p.has_meta(META):
		return
	pivot.position.x = side
	pivot.rotation.z = -roll
	if side == 0.0:
		p.remove_meta(META)
	else:
		p.set_meta(META, side)


func _put_bend(facing: Node3D, visual: CharacterVisual, metres: float) -> void:
	if visual == null or not is_instance_valid(visual) or visual.skeleton == null:
		return
	var bend := visual.skeleton.get_node_or_null(BEND_NODE) as Bend
	if bend == null:
		if metres == 0.0:
			return
		bend = Bend.new()
		bend.name = BEND_NODE
		bend.facing = facing
		visual.skeleton.add_child(bend)
	bend.lean = metres
	bend.active = metres != 0.0


func _straighten_all() -> void:
	for id: int in _amounts.keys():
		var p: Player = instance_from_id(id) as Player if is_instance_id_valid(id) else null
		if p != null:
			_put_pivot(p, 0.0, 0.0)
			_put_bend(p, p.character, 0.0)
	_amounts.clear()
	for id: int in _npc_ids.keys():
		var npc: Npc = instance_from_id(id) as Npc if is_instance_id_valid(id) else null
		if npc != null:
			_put_bend(npc, npc.character, 0.0)
	_npc_ids.clear()


## Metres this player's drawn body leans now, as last posed (the self-test).
func body_out(p: Player) -> float:
	var skel: Skeleton3D = p.character.skeleton if p != null and p.character != null else null
	var bend: Bend = skel.get_node_or_null(BEND_NODE) as Bend if skel != null else null
	return bend.out if bend != null and bend.active else 0.0


## Leans the whole body over the planted feet, turning about the way `facing` looks, so the head goes `lean` metres to
## its right (minus: left). The rig has one torso bone that also carries the hips and legs, so a turn at the waist
## alone would need a 35 degree bend to bring the head out as far; from the feet it is about 13.
## The same as hood_rp_server modules/lean.gd.
class Bend extends SkeletonModifier3D:
	var lean := 0.0
	var facing: Node3D
	var out := 0.0        # metres the head went sideways at the last pose (get_bone_global_pose() never shows it)

	func _process_modification() -> void:
		out = 0.0
		var skel := get_skeleton()
		if skel == null or facing == null or not is_instance_valid(facing) or is_zero_approx(lean):
			return
		var head := skel.find_bone("head")
		if head < 0:
			return
		var feet := facing.global_position
		var high := (skel.global_transform * skel.get_bone_global_pose(head).origin - feet).dot(Vector3.UP)
		if high < 0.5:
			return
		var to_skel := skel.global_transform.affine_inverse()
		var axis := to_skel.basis * (-facing.global_basis.z)
		if axis.length_squared() < 0.000001:
			return
		var turn := Basis(axis.normalized(), asin(clampf(lean / high, -0.5, 0.5)))
		var at := to_skel * feet
		var before := skel.get_bone_global_pose(head).origin
		for bone: int in skel.get_parentless_bones():
			var pose := skel.get_bone_global_pose(bone)
			skel.set_bone_global_pose(bone, Transform3D(turn * pose.basis, at + turn * (pose.origin - at)))
		var moved := skel.global_transform * skel.get_bone_global_pose(head).origin - skel.global_transform * before
		out = moved.dot(facing.global_basis.x.normalized())
