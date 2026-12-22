extends Node
## Tester checks for a computer that is opened by hand: parts/pc_open.gd and pc_catalog.gd. Run by parts/selftest.gd. The rules are
## checked on the server (computer_engine). MIT License, Copyright (c) 2026 Rekington. docs/computer_parts.md
##
## Checks (CHECKS), on a scratch computer in the air and a made up table:
##   pccase_words   the parts are items with a line of their own, the sockets offer what fits, nothing is pressed without the tools.
##   pccase_board   the board stands beside the tower: a spot for every socket, all on the board, none on top of another, and it goes again.
##   pccase_hud     the bar is seen while a step runs, has a size, is on the screen, and goes when it is done.

const CHECKS := ["pccase_words", "pccase_board", "pccase_hud"]
const COMPUTER := &"hood_rp_pc_hearth"
const HAS := {"b0.board": "hood_rp_board2", "b0.cpu.0": "hood_rp_cpu2", "b0.ram.0": "hood_rp_ram32", "b0.gpu.0": "hood_rp_gpu2", "bay.0": "hood_rp_drive320", "fan.0": "hood_rp_fan2"}

var net: Node


func setup(_hood, net_in: Node) -> void:
	net = net_in


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	var part := get_parent().views.get("pc_open") as Node
	if part == null:
		return _fail("parts/pc_open.gd is not loaded")
	var bad := ""
	match check:
		"pccase_words":
			bad = _words(part)
		"pccase_board":
			bad = await _board(part)
		"pccase_hud":
			bad = await _bar(part)
		_:
			return _fail("no computer case check named " + check)
	return _pass("as it should be") if bad == "" else _fail(bad)


func _words(part: Node) -> String:
	var Catalog: GDScript = part.Catalog
	for id: String in Catalog.PARTS.keys() + Catalog.ITEMS.keys():
		if not ItemDB.has_item(StringName(id)):
			return "%s is no item here" % id
		if String(Catalog.fact(id)) == "":
			return "%s has no line" % id
	part.scratch = {"scratch computer": {"has": HAS, "by": 0, "job": {}}}
	var bad := ""
	var spot: Node3D = part.Socket.new()
	spot.set("path", "scratch computer")
	for row: Array in [["b0.board", "Take everything off"], ["b0.cpu.0", "Take the fan off"], ["fan.0", "Take it out"]]:
		spot.set("place", row[0])
		if bad == "" and not String(part.prompt_for(null, spot)).contains(row[1]):
			bad = "%s says %s" % [row[0], part.prompt_for(null, spot)]
	spot.set("place", "bay.2")
	var told := String(part.prompt_for(null, spot))
	if bad == "" and told != "Hard drive: empty" and not told.begins_with("Fit "):
		bad = "an empty bay says %s" % told
	if bad == "" and String(part.call(&"_hand")) != String(Catalog.TOOLS_PC) and bool(part.call(&"_can_press", spot)):
		bad = "a part goes in without the tools"
	spot.free()
	part.scratch = {}
	return bad


func _board(part: Node) -> String:
	var player: Node3D = UIManager.local_player as Node3D
	var item := ItemDB.get_item(COMPUTER)
	if player == null or item == null or item.placeable_scene == null:
		return "no player or no computer"
	var node := item.placeable_scene.instantiate() as Node3D
	node.name = "HoodRpScratchCase"
	player.get_parent().add_child(node)
	node.global_position = player.global_position + Vector3(0.0, 30.0, 0.0)   # in the open air, in nobody's way
	var root: Node3D = part.call(&"_build", node, String(node.get_path()), HAS, true)
	await get_tree().process_frame
	var bad := ""
	var places: Array = part.Catalog.sockets(part.Catalog.holder())
	var boxes: Array = []
	for place: String in places:
		if place in ["b0.card.1", "b0.card.2"] and not bool(part.call(&"_net_cards")):
			continue   # those two sockets come with the network cards
		var spot := root.get_node_or_null(NodePath("Socket_" + place.replace(".", "_"))) as Node3D
		if spot == null:
			bad = "no spot for %s" % place
			break
		var size: Vector2 = part.SPOTS[place][1]
		var rect := Rect2(Vector2(spot.position.x, spot.position.y) - size / 2.0, size)
		if absf(spot.position.x) + size.x / 2.0 > part.BOARD_SIZE.x / 2.0 or absf(spot.position.y) + size.y / 2.0 > part.BOARD_SIZE.y / 2.0:
			bad = "%s is off the board" % place
		for other: Array in boxes:
			if (other[1] as Rect2).intersects(rect):
				bad = "%s is on top of %s" % [place, other[0]]
		boxes.append([place, rect])
	var tower := node.get_node_or_null(^"Tower") as Node3D
	if bad == "" and tower != null and root.position.x + part.BOARD_SIZE.x / 2.0 > tower.position.x - 0.05:
		bad = "the board stands in the tower"
	if bad == "" and part.SPOTS.size() != places.size():
		bad = "%d spots for %d sockets" % [part.SPOTS.size(), places.size()]
	node.queue_free()
	return bad


func _bar(part: Node) -> String:
	var hud: Control = part.get("_hud") as Control if is_instance_valid(part.get("_hud")) else null
	if hud == null:
		return "the bar was not made"
	part.call(&"_on_said", {"op": "job", "what": "fit", "long": 3.0})
	await get_tree().process_frame
	await get_tree().process_frame
	var bad := ""
	var box := hud.get_node_or_null(^"Box") as Control
	if not hud.visible or box == null or box.size.x < 100.0 or box.size.y < 10.0:
		bad = "a step runs and there is no bar"
	elif not hud.get_viewport_rect().encloses(box.get_global_rect()):
		bad = "the bar is off the screen: %s" % box.get_global_rect()
	part.call(&"_on_said", {"op": "fit", "ok": true, "text": ""})
	await get_tree().process_frame
	await get_tree().process_frame
	return "the bar stays when the step is done" if bad == "" and hud.visible else bad


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}
