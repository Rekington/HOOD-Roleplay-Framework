extends Node
## Bringing in somebody who is hurt, client side (server: modules/people_hurt.gd, docs/people_hurt.md). MIT, by Rekington.
## Asks only; the server checks the duty, the distance, the EMS car and the person.
##
## INTERACT on the Z ring at an injured Local (no player in front) while the server says we may (`people_hurt_state`
## {can_help}: a medic on EMS duty, somebody down, nobody in our car yet) sends people_hurt {op: "help"}. The bar is
## views/territory.gd's (`territory_step`), walking off stops it. The pins come with the police markers, the row on the EMS
## screen with ems_state.

const REACH := 3.0          # metres, as the server's help_range

var hood
var net: Node
var _can_help := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	net.on("people_hurt_state", func(d: Variant) -> void:
		if d is Dictionary:
			_can_help = bool((d as Dictionary).get("can_help", false)))
	net.active_changed.connect(func(_on: bool) -> void:
		_can_help = false)
	_register.call_deferred()   # views/interact.gd loads after this file


func _register() -> void:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu is Object and (menu as Object).has_method(&"on_no_target"):
		(menu as Object).call(&"on_no_target", "people_hurt", _on_z, _can_now)


func _on_z() -> bool:
	if not _can_now():
		return false
	net.request("people_hurt", {"op": "help"})
	return true


## Somebody lies there alive next to us. The server knows who it is.
func _can_now() -> bool:
	var me: Variant = UIManager.local_player
	if not _can_help or not net.active or not net.feature_on("people_hurt") or not is_instance_valid(me) or not me is Node3D:
		return false
	var here: Vector3 = (me as Node3D).global_position
	for node: Node in get_tree().get_nodes_in_group(&"npc"):
		var npc := node as Npc
		if npc != null and npc.is_ragdolling() and not npc.is_dead() \
				and here.distance_to(npc.ragdoll_grab_position()) <= REACH:
			return true
	return false
