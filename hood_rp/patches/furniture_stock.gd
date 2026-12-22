## MIT, by Rekington.
## HOOD RP (hood_rp mod.json, npc.gd shop_stock; it runs on the server too, which loads both mods): the hardware store
## also sells what hood_rp_server modules/hardware_store.gd lists (computers, networks, parts, racks, Wall Tacks); with that
## switch off the furniture store has the computers (modules/home_computer.gd, J56). The shop window and the
## checkout both read this list. The rest is the game's own list with the game's own tier rule. Nothing listed, or not
## on an RP server: the game's list.
if archetype == &"furniture_vendor" or archetype == &"hardware_vendor":
	var __rpfs_key := "furniture_stock" if archetype == &"furniture_vendor" else "hardware_stock"
	var __rpfs_more: Variant = null
	var __rpfs_rp = Engine.get_main_loop().root.get_node_or_null(^"/root/HoodRP")
	if __rpfs_rp != null:
		__rpfs_more = __rpfs_rp.hook(StringName(__rpfs_key), [])
	else:
		var __rpfs_n = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
		if __rpfs_n != null and is_instance_valid(__rpfs_n) and __rpfs_n.active:
			__rpfs_more = __rpfs_n.shared(__rpfs_key, [])
	if __rpfs_more is Array and not (__rpfs_more as Array).is_empty():
		var __rpfs_out: Array[StringName] = []
		for __rpfs_id: StringName in (FurnitureShop.all_ids() if archetype == &"furniture_vendor" else HARDWARE_STOCK):
			var __rpfs_item := ItemDB.get_item(__rpfs_id)
			if __rpfs_item == null or (not UNGATED_VENDORS.has(archetype) and __rpfs_item.unlock_tier > GameState.tier):
				continue
			__rpfs_out.append(__rpfs_id)
		for __rpfs_ours: Variant in __rpfs_more:
			if ItemDB.get_item(StringName(String(__rpfs_ours))) != null:
				__rpfs_out.append(StringName(String(__rpfs_ours)))
		return __rpfs_out
