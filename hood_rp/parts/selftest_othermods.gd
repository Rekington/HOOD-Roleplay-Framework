extends Node
## Self test of parts/mods_beside.gd (F12.6, other people's mods beside ours). MIT License, Copyright (c) 2026 Rekington.
## No other mod is needed: the tester runs with ours only, so these check that nothing is found, and the pure rule
## that picks a pocket slot out of Reshape UI's bag. Docs: docs/other_mods.md.

const CHECKS := ["othermods_known", "othermods_slot"]
const PART := &"hood_rp_mods_beside"

var hood
var net: Node


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	var part: Object = Engine.get_meta(PART) if Engine.has_meta(PART) else null
	if part == null:
		return _fail("parts/mods_beside.gd is not loaded")
	if check == "othermods_known":
		return _known(part)
	return _slot(part)


## The tester's game has HOOD RP only: no other mod is found, and the known list names the four Reshape mods.
func _known(part: Object) -> Dictionary:
	var found: Variant = part.call(&"loaded")
	if not found is Dictionary:
		return _fail("loaded() gave no list")
	var consts: Dictionary = (part.get_script() as Script).get_script_constant_map()
	var known: Dictionary = consts.get("KNOWN", {}) as Dictionary
	for id: String in ["reshape_inventory", "reshape_arms", "reshape_outfitters", "reshape_vault"]:
		if not known.has(id):
			return _fail("the known list misses " + id)
	if bool(part.call(&"has_other", "hood_rp")):
		return _fail("our own mod counted as another")
	return _pass("found beside ours: %s" % (", ".join(PackedStringArray((found as Dictionary).keys())) if not (found as Dictionary).is_empty() else "none"))


## bag_index: only a pocket slot of Reshape UI's files, holding what our pockets hold there.
func _slot(part: Object) -> Dictionary:
	var ui := "res://mods/reshape_inventory/inv_slot.gd"
	var rows := [
		[{"kind": 0, "index": 3, "item_id": &"phone"}, ui, &"phone", 3],
		[{"kind": 0, "index": 3, "item_id": "phone"}, ui, &"phone", 3],
		[{"kind": 3, "index": 3, "item_id": &"phone"}, ui, &"phone", -1],    # a container's slot
		[{"kind": 1, "index": 2, "item_id": &"phone"}, ui, &"phone", -1],    # worn
		[{"kind": 0, "index": 3, "item_id": &"phone"}, ui, &"herald", -1],   # not what our pockets hold there
		[{"kind": 0, "index": 3, "item_id": &""}, ui, &"", -1],              # empty
		[{"kind": 0, "index": -1, "item_id": &"phone"}, ui, &"phone", -1],
		[{"kind": "0", "index": 3, "item_id": &"phone"}, ui, &"phone", -1],  # not a number
		[{"kind": 0, "index": 3, "item_id": &"phone"}, "res://mods/hood_rp/parts/x.gd", &"phone", -1],
		[{}, ui, &"phone", -1],
	]
	var bad := PackedStringArray()
	for row: Array in rows:
		var got := int(part.call(&"bag_index", row[0], row[1], row[2]))
		if got != int(row[3]):
			bad.append("%s %s: %d, wanted %d" % [str(row[0]), String(row[2]), got, int(row[3])])
	return _fail("; ".join(bad)) if not bad.is_empty() else _pass("%d slot cases" % rows.size())


static func _pass(detail: String) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": {}}


static func _fail(detail: String) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": {}}
