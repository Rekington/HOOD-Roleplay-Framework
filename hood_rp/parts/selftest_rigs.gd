extends Node
## Tester checks for Rack Rigs on the client: parts/rigs.gd, the rig part of parts/pc_open.gd, and rig_rules.gd. Run by parts/selftest.gd.
## The rules, the output and the shares are checked on the server (computer_engine: rig_rules, rig_earns, rig_share, rig_parts, rig_shelf,
## rig_doors). MIT License, Copyright (c) 2026 Rekington. docs/rack_rigs.md
##
## Checks (CHECKS), on a scratch rig in the air and a made up table:
##   rackrig_words   the frames are items, finished rigs read Rack Rig, sockets and Finish say what is missing, nothing goes without tools.
##   rackrig_board   the board of each size: a spot for every socket and Finish, all on the plate, none on top of another, over the rig.
##   rackrig_share   a machine that earns less says why, in a few words; one that earns in full says nothing.

const CHECKS := ["rackrig_words", "rackrig_board", "rackrig_share"]
const PATH := "scratch rig"

var net: Node


func setup(_hood, net_in: Node) -> void:
	net = net_in


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	var rigs := get_parent().views.get("rigs") as Node
	var bench := get_parent().views.get("pc_open") as Node
	if rigs == null or bench == null:
		return _fail("parts/rigs.gd or parts/pc_open.gd is not loaded")
	var bad := ""
	match check:
		"rackrig_words":
			bad = _words(rigs, bench)
		"rackrig_board":
			bad = _board(rigs, bench)
		"rackrig_share":
			bad = _share(rigs)
		_:
			return _fail("no rack rig check named " + check)
	bench.scratch = {}
	return _pass("as it should be") if bad == "" else _fail(bad)


func _has(rigs: Node, size: String, kind: String) -> Dictionary:
	var h: Dictionary = rigs.Rules.stock(size, kind)
	var out := {}
	for place: String in rigs.Rules.Catalog.sockets(h):
		var part: Dictionary = rigs.Rules.Catalog.at(h, place)
		if not part.is_empty():
			out[place] = part["id"]
	return out


func _words(rigs: Node, bench: Node) -> String:
	for size: String in rigs.Rules.FRAMES:
		var id := StringName(String(rigs.Rules.FRAMES[size]["id"]))
		if not ItemDB.has_item(id) or not ItemDB.get_item(id).is_carry_only() or MoneyPrinterCatalog.is_printer(id):
			return "%s is no frame here" % id
	var named: bool = ItemDB.display_name(&"money_printer_large").begins_with("Rack Rig, ")
	if named != bool(rigs.is_on()):
		return "a printer is called %s" % ItemDB.display_name(&"money_printer_large")
	var spot: Node3D = bench.Socket.new()
	spot.set("path", PATH)
	var bad := ""
	var has := _has(rigs, "medium", "printer")
	for row: Array in [["", "Finish it"], ["link.0", "not linked"], ["b1.cpu.0", "Board 2 has no processor"], ["print.1", "Board 2 has no print unit"]]:
		var less := has.duplicate()
		less.erase(row[0])
		bench.scratch = {PATH: {"size": "medium", "has": less, "by": 0, "job": {}}}
		spot.set("place", "finish")
		var said := String(bench.prompt_for(null, spot))
		if bad == "" and not said.contains(row[1]):
			bad = "without %s Finish says %s" % [row[0], said]
	bench.scratch = {PATH: {"size": "medium", "has": has, "by": 0, "job": {}}}
	if bad == "" and String(bench.call(&"_hand")) != String(bench.Catalog.TOOLS_PC) and bool(bench.call(&"_can_press", spot)):
		bad = "a rig is finished without the tools"
	spot.set("place", "b0.cpu.0")
	if bad == "" and not String(bench.prompt_for(null, spot)).contains("Take the fan off"):
		bad = "a processor under its fan says %s" % bench.prompt_for(null, spot)
	spot.free()
	return bad


func _board(rigs: Node, bench: Node) -> String:
	var player: Node3D = UIManager.local_player as Node3D
	if player == null:
		return "no player"
	var bad := ""
	for size: String in rigs.Rules.FRAMES:
		var node := Node3D.new()
		node.name = "HoodRpScratchRig"
		player.get_parent().add_child(node)
		node.global_position = player.global_position + Vector3(0.0, 30.0, 0.0)
		bench.scratch = {PATH: {"size": size, "has": _has(rigs, size, "miner"), "by": 0, "job": {}}}
		var root: Node3D = bench.call(&"_build", node, PATH, bench.scratch[PATH]["has"], true)
		bench._stood.erase(PATH)
		var whole: Vector2 = rigs.plate(size)
		var boxes: Array = []
		for place: String in (rigs.Rules.Catalog.sockets(rigs.Rules.shape(size)) as Array) + ["finish"]:
			var spot := root.get_node_or_null(NodePath("Socket_" + place.replace(".", "_"))) as Node3D
			if spot == null:
				bad = "%s: no spot for %s" % [size, place]
				break
			var wide: Vector2 = rigs.spots(size, bench.SPOTS)[place][1]
			var rect := Rect2(Vector2(spot.position.x, spot.position.y) - wide / 2.0, wide)
			if not Rect2(-whole / 2.0, whole).encloses(rect):
				bad = "%s: %s is off the board" % [size, place]
			for other: Array in boxes:
				if (other[1] as Rect2).intersects(rect):
					bad = "%s: %s is on top of %s" % [size, place, other[0]]
			boxes.append([place, rect])
		if bad == "" and root.global_position.y - whole.y / 2.0 < node.global_position.y + 0.2:
			bad = "the board of a %s rig stands in it" % size
		node.queue_free()
		if bad != "":
			break
	return bad


func _share(rigs: Node) -> String:
	var rows: Array = []
	for i: int in 9:
		rows.append({"key": str(i), "dollars": 1000.0 - i})
	var got: Dictionary = rigs.Rules.shares(rows)
	for i: int in 9:
		var line := String(rigs.Rules.share_line(float(got[str(i)][0]), int(got[str(i)][1])))
		if (line == "") != (i < 2) or line.split(" ").size() > 6 or line.length() > 32:
			return "machine %d of 9 says '%s'" % [i + 1, line]
	return ""


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}
