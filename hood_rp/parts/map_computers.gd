extends Node
## J56: the map's own computers go, the client's side: what this player sees. MIT License, Copyright (c) 2026 Rekington.
## See docs/map_computers.md and hood_rp_server modules/map_computers.gd.
##
## While `map_computers_gone` and `computers` are on, the game's store computer (group store_computer) is out of sight in
## every shop no player runs: everything on its desk, its light and its E prompt. The desk stays, and so does its
## collision. Who runs a shop is the shared value `businesses`, so a late joiner sees the same from the first moment.
## Nothing is freed: each part that was hidden here is shown again when the switch goes off, the shop gets an owner, or
## this is no longer an RP server.
##
## The Mission Planner in the Kastel HQ is another script and another group: never touched.

const META := &"hood_rp_map_computers"
const FEATURE := "map_computers_gone"
const GROUP := &"store_computer"
const AWAY := &"hood_rp_map_pc_away"   # on a computer that is away: {parts: the hidden nodes' names, use, solid}
const DESK := "Desk"

var net: Node


func setup(_hood, net_in: Node) -> void:
	net = net_in
	Engine.set_meta(META, self)
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features" or key == "businesses":
			sync_all())
	net.active_changed.connect(func(_on: bool) -> void: sync_all())
	(Engine.get_main_loop() as SceneTree).node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	return net.feature_on(FEATURE) and net.feature_on("computers")


## Is this shop's computer away? The same rule as modules/map_computers.gd gone().
func gone(shop: String) -> bool:
	var run_by: Variant = net.shared("businesses", {})
	return is_on() and not (run_by is Dictionary and (run_by as Dictionary).has(shop))


func _on_node_added(node: Node) -> void:
	if node is StaticBody3D and node.has_method(&"activate_local"):   # its group and shop are only set once it is ready
		_sync_id.call_deferred(node.get_instance_id())


func _sync_id(id: int) -> void:
	var node := instance_from_id(id) as Node
	if node != null and node.is_inside_tree() and node.is_in_group(GROUP):
		sync(node)


func sync_all() -> void:
	for node: Node in (Engine.get_main_loop() as SceneTree).get_nodes_in_group(GROUP):
		sync(node)


func sync(node: Node) -> void:
	set_away(node, gone(String(node.get(&"business"))))


## Hides what stands on the desk and closes the E prompt, or puts back exactly what was hidden. A till has no desk: on a
## till the small body on the counter goes as well.
static func set_away(node: Node, away: bool) -> void:
	if node.has_meta(AWAY) == away:
		return
	var visual := node.get_node_or_null(^"Visual")
	var area := node.get_node_or_null(^"Interactable") as Interactable
	var shape: CollisionShape3D = null
	if visual == null or visual.get_node_or_null(NodePath(DESK)) == null:
		shape = node.get_node_or_null(^"Shape") as CollisionShape3D
	if away:
		var parts: Array[String] = []
		if visual != null:
			for child: Node in visual.get_children():
				if child is Node3D and child.name != DESK and (child as Node3D).visible:
					(child as Node3D).visible = false
					parts.append(String(child.name))
		node.set_meta(AWAY, {"parts": parts, "use": area != null and area.enabled, "solid": shape != null and not shape.disabled})
		if area != null:
			area.enabled = false
		if shape != null:
			shape.set_deferred(&"disabled", true)
		return
	var was: Dictionary = node.get_meta(AWAY)
	node.remove_meta(AWAY)
	for part: String in was["parts"]:
		var child: Node3D = visual.get_node_or_null(NodePath(part)) as Node3D if visual != null else null
		if child != null:
			child.visible = true
	if area != null:
		area.enabled = bool(was["use"])
	if shape != null:
		shape.set_deferred(&"disabled", not bool(was["solid"]))
