extends Node
## Tester checks for the looks of our items (F5.1): parts/item_looks.gd, item_looks.gd, item_shapes.gd. Run by
## parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. docs/item_looks.md
##
## Checks (CHECKS), over every item in ItemDB whose id starts with hood_rp_, so a new one without a look fails here:
##   itemlooks_pictures   each has a 32 x 32 picture from a file of its own, and no two files are the same.
##   itemlooks_models     each has a model: ours, or a placed prop, a miner (the game's printer) or the newspaper's sheet.
##   itemlooks_hand       the game's own functions build it for the hand and the ground, at a size that fits a hand.

const CHECKS := ["itemlooks_pictures", "itemlooks_models", "itemlooks_hand"]
const PREFIX := "hood_rp_"
const FEWEST := 70            # ours on 2026-12-21: 73
const ELSEWHERE := ["hood_rp_newspaper"]
const MINER := "hood_rp_miner_"
const MOST_SURFACES := 2
const LONGEST_CARRIED := 1.6  # the same for what is carried in both hands and lies on no shelf, such as an empty rack rig
const LONGEST := 0.6          # metres (Placeholder.OVERSIZE: more does not lie on a shelf)

var net: Node


func setup(_hood, net_in: Node) -> void:
	net = net_in


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"itemlooks_pictures":
			return _check_pictures()
		"itemlooks_models":
			return _check_models()
		"itemlooks_hand":
			return _check_hand()
	return _fail("no item looks check named " + check)


func _ours() -> Array[String]:
	var out: Array[String] = []
	for key: Variant in ItemDB.items:
		if String(key).begins_with(PREFIX):
			out.append(String(key))
	out.sort()
	return out


func _part() -> Node:
	return get_parent().views.get("item_looks") as Node


func _check_pictures() -> Dictionary:
	var ids := _ours()
	var dir := (get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("assets/items")
	var bad: Array[String] = []
	var seen := {}
	for id: String in ids:
		var path := dir.path_join(id + ".png")
		var item := ItemDB.get_item(StringName(id))
		if not FileAccess.file_exists(path):
			bad.append("%s has no picture" % id)
			continue
		var sum := FileAccess.get_md5(path)
		if seen.has(sum):
			bad.append("%s has the picture of %s" % [id, seen[sum]])
		seen[sum] = id
		if not item.icon is ImageTexture or item.icon.get_size() != Vector2(32, 32):
			bad.append("%s does not show its picture" % id)
	if ids.size() < FEWEST:
		bad.append("only %d items of ours are registered" % ids.size())
	return _fail(", ".join(PackedStringArray(bad))) if not bad.is_empty() else _pass("%d items, %d pictures" % [ids.size(), seen.size()])


func _check_models() -> Dictionary:
	var part := _part()
	if part == null or part.looks == null:
		return _fail("parts/item_looks.gd did not run")
	var bad: Array[String] = []
	var own := 0
	for id: String in _ours():
		var item := ItemDB.get_item(StringName(id))
		if item.placeable_scene != null:
			continue
		if id.begins_with(MINER) or ELSEWHERE.has(id):
			if item.world_scene == null:
				bad.append("%s has no model" % id)
			continue
		if not part.looks.is_ours(id, item.world_scene):
			bad.append("%s has no model of ours" % id)
			continue
		own += 1
		var root := item.world_scene.instantiate()
		var mesh: Mesh = (root.get_node(^"Shape") as MeshInstance3D).mesh
		root.free()
		var size := mesh.get_aabb().size
		if mesh.get_surface_count() < 1 or mesh.get_surface_count() > MOST_SURFACES:
			bad.append("%s has %d surfaces" % [id, mesh.get_surface_count()])
		if maxf(size.x, maxf(size.y, size.z)) > (LONGEST_CARRIED if item.is_carry_only() else LONGEST) or size.length() < 0.03:
			bad.append("%s is %s" % [id, size])
	return _fail(", ".join(PackedStringArray(bad))) if not bad.is_empty() else _pass("%d models of ours" % own)


func _check_hand() -> Dictionary:
	var bad: Array[String] = []
	var built := 0
	for id: String in _ours():
		var item := ItemDB.get_item(StringName(id))
		if item.is_placeable() or item.is_carry_only():
			continue
		var held := Placeholder.hand_visual_for(item)
		var loose := Placeholder.drop_visual_for(item)
		if held == null or loose == null:
			bad.append("%s: the game builds nothing" % id)
		else:
			var size := Placeholder.mesh_bounds(held).size * held.scale
			var most := 0.3 if id == "hood_rp_newspaper" else 0.2   # herald_hand: the paper is twice the size in the hand (M59)
			if maxf(size.x, maxf(size.y, size.z)) > most:
				bad.append("%s is %s in the hand" % [id, size])
			built += 1
		if held != null:
			held.free()
		if loose != null:
			loose.free()
	return _fail(", ".join(PackedStringArray(bad))) if not bad.is_empty() else _pass("%d items in the hand and on the ground" % built)


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}
