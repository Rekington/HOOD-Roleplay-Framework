extends Node
## Heist doors, the client's copy (server modules/heist_doors.gd, feature `heist_doors`, docs/research/heist_doors.md).
## By Rekington. All rights reserved (private test build, see LICENSE). It only shows; the server decides.
##
## The server frees the heist sites HOOD RP does not use: their locked heist doors become plain locked doors there,
## and the game syncs only open and locked to clients. The prompt is worked out on this client from its own copy of
## the door (swing_door.gd `_prompt_state`), which would still say "Plan this job in the Mission Planner" or "Needs a
## drill". So, while RP is active, every door of a site listed in the shared table `heist_doors` {freed: {site_id:
## {name, area}}} gets the same change the server made (free_door below, kept in step with the server's): the heist
## tie off, lockpick_only false, start_locked true, its DrillSocket taken out. Its prompt then says Locked. The lock
## itself is the server's (synced by the game). A modified client gains nothing: the server's door refuses.
##
## Game parts used, guarded: swing_door.gd (group "swing_door", heist_site, heist_site_id, _heist_site_resolved,
## lockpick_only, start_locked, _uses_drill, _drill_socket, _resolved_property_id).

const TABLE := "heist_doors"
const DOOR_GROUP := &"swing_door"
const SEALED_META := &"rp_heist_freed"   # the server's modules/heist_doors.gd SEALED_META
const CHECK_EVERY := 2.0

var hood
var net: Node
var _left := 0.0
var sealed := 0   # doors sealed on this client this world (for the selftest)


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_heist_doors", self)
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == TABLE:
			_left = 0.0)


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_heist_doors") and Engine.get_meta(&"hood_rp_heist_doors") == self:
		Engine.remove_meta(&"hood_rp_heist_doors")


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = CHECK_EVERY
	seal_all()


## The freed site ids the server shares, or [] while RP is off.
func freed() -> Array:
	if net == null or not net.active:
		return []
	var table: Variant = net.shared(TABLE, {})
	if not table is Dictionary or not (table as Dictionary).get("freed") is Dictionary:
		return []
	return ((table as Dictionary)["freed"] as Dictionary).keys()


## Seals every door of a freed site that is not sealed yet. How many it sealed now.
func seal_all() -> int:
	var ids := freed()
	if ids.is_empty() or not is_inside_tree():
		return 0
	var n := 0
	for node: Node in get_tree().get_nodes_in_group(DOOR_GROUP):
		if node.has_meta(SEALED_META) or not node.has_method(&"heist_site") or not (node as Node3D).is_inside_tree():
			continue
		var site := String(node.call(&"heist_site"))
		if site != "" and ids.has(site) and free_door(node, site) == "sealed":
			n += 1
	sealed += n
	return n


## Same as the server's modules/heist_doors.gd free_door with server false: keep the two in step.
static func free_door(door: Node, site: String) -> String:
	if door == null or not door.has_method(&"heist_site"):
		return ""
	if door.has_method(&"_resolved_property_id") and String(door.call(&"_resolved_property_id")) != "":
		door.set_meta(SEALED_META, site)
		return "listed"
	var drill := door.has_method(&"_uses_drill") and bool(door.call(&"_uses_drill"))
	var was_locked := bool(door.get(&"lockpick_only")) or bool(door.get(&"start_locked")) or drill
	door.set(&"heist_site_id", &"")
	door.set(&"_heist_site_resolved", true)
	door.set_meta(SEALED_META, site)
	if not was_locked:
		return "untied"
	door.set(&"lockpick_only", false)
	door.set(&"start_locked", true)
	for _i in 4:
		var socket: Variant = door.call(&"_drill_socket") if door.has_method(&"_drill_socket") else null
		if not socket is Node or not is_instance_valid(socket):
			break
		(socket as Node).get_parent().remove_child(socket)
		(socket as Node).queue_free()
	return "sealed"
