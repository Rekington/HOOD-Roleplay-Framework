

## By Rekington. All rights reserved (private test build, see LICENSE).
## HOOD RP sixth column (J82, docs/inventory_columns.md; hood_rp mod.json, runs on the server too). The game lays the
## pockets out row by row, HOTBAR_SIZE wide (top row = hotbar). A save holds the slots as a flat list, so a save made
## with 5 columns read as 6 would slide every stack one place per row. capture_player_dict writes "inv_columns" (the
## live HOTBAR_SIZE) next to the slots; a save without it was made 5 wide. Here, as the save is applied, old slot i
## (row i / was, column i % was) moves to row * now + column: every stack keeps its row and column, the new sixth
## column starts empty, nothing is dropped or doubled. The blob is marked, so applying it again moves nothing.
## A save wider than the live layout (the mod removed, then back) is applied as it is: all its stacks are kept.
func __hood_rp_inv_cols(data: Dictionary) -> Array:
	var raw: Variant = data.get("inventory", [])
	if typeof(raw) != TYPE_ARRAY:
		return []
	var now := Inventory.HOTBAR_SIZE
	var was := int(data.get("inv_columns", 5))
	if was <= 0 or was >= now:
		if was == now:
			data["inv_columns"] = now
		return raw
	var old: Array = raw
	var out: Array = []
	var rows := ceili(float(old.size()) / float(was))
	for _i in rows * now:
		out.append({})
	var kept := 0
	for i in old.size():
		out[int(i / was) * now + i % was] = old[i]
		if typeof(old[i]) == TYPE_DICTIONARY and not (old[i] as Dictionary).is_empty():
			kept += 1
	data["inventory"] = out
	data["inv_columns"] = now
	if not data.has("_hood_rp_scratch"):
		var rp = Engine.get_main_loop().root.get_node_or_null(^"/root/HoodRP")
		if rp != null:
			rp.hook(&"inventory_columns_moved", [String(data.get("display_name", "")), was, now, kept])
	return out
