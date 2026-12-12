extends Node
## Body bags, client side (server: hood_rp_server modules/body_bags.gd, docs/body_bags.md). By Rekington. All rights reserved (private test build, see LICENSE).
## Asks only; the server checks the duty, the distance and the body.
##
## - INTERACT on the Z ring at a dead NPC body (no player in front) while the server says we may bag
##   (`body_bag_state` {can_bag}: police on duty) sends body_bags {op: "bag"}. Registered with views/interact.gd
##   on_no_target (with _can_bag_now, so INTERACT is not greyed out), so INTERACT still opens the RP actions
##   whenever a player is in front. The server's answer (`body_bag_result` {ok, reason}) is shown as
##   a toast when it refuses; the rest comes as the server's own alerts.
## - Carrying, loading and handing in use the game's own carry (LMB/E on the bag) and the car's trunk: nothing here.
##
## Game pieces used: the "npc" group, Npc.is_dead(), is_ragdolling(), ragdoll_grab_position() (npc/npc.gd);
## UIManager.local_player; Viewport.get_camera_3d.

const REACH := 3.0          # metres, a little inside the server's BAG_REACH
const AIM_CONE := 0.8       # radians either side of where the camera looks

var hood
var net: Node
var _can_bag := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	net.on("body_bag_state", func(d: Variant) -> void:
		if d is Dictionary:
			_can_bag = bool((d as Dictionary).get("can_bag", false)))
	net.on("body_bag_result", func(d: Variant) -> void:
		if d is Dictionary and not bool((d as Dictionary).get("ok", false)):
			var why := String((d as Dictionary).get("reason", ""))
			if why != "":
				hood.ui.toast(hood.t(why), 0))
	_register.call_deferred()   # views/interact.gd loads after this file


func _register() -> void:
	var menu = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu != null and menu.has_method(&"on_no_target"):
		menu.on_no_target("body_bags", _on_z, _can_bag_now)


## INTERACT (Z ring) with nobody in front: a dead body there and we may bag it, then ask the server. True = used.
func _on_z() -> bool:
	if not _can_bag_now():
		return false
	net.request("body_bags", {"op": "bag"})
	return true


## A dead body in front that we may bag: INTERACT on the Z ring is not greyed out.
func _can_bag_now() -> bool:
	return _can_bag and net.feature_on("body_bags") and _body_in_front() != null


func _body_in_front() -> Node:
	var me = UIManager.local_player
	if me == null or not is_instance_valid(me) or not me is Node3D:
		return null
	var cam := get_viewport().get_camera_3d()
	var from: Vector3 = cam.global_position if cam != null else (me as Node3D).global_position
	var look: Vector3 = -cam.global_transform.basis.z if cam != null else -(me as Node3D).global_transform.basis.z
	var best: Node = null
	var best_score := INF
	for node: Node in get_tree().get_nodes_in_group(&"npc"):
		if not is_instance_valid(node) or not node.has_method(&"is_dead") or not node.has_method(&"ragdoll_grab_position"):
			continue
		if not bool(node.call(&"is_dead")) or not bool(node.call(&"is_ragdolling")):
			continue
		var at: Vector3 = node.call(&"ragdoll_grab_position")
		var distance := (me as Node3D).global_position.distance_to(at)
		if distance > REACH:
			continue
		var angle := look.angle_to(at - from)
		if angle > AIM_CONE:
			continue
		var score := angle + distance * 0.05
		if score < best_score:
			best_score = score
			best = node
	return best
