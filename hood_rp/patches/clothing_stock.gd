## By Rekington. All rights reserved (private test build, see LICENSE).
## HOOD RP (hood_rp mod.json, npc.gd shop_stock; it runs on the server too, which loads both mods): the clothing shop
## does not sell what hood_rp_server modules/clothing_prices.gd NOT_SOLD lists (the robber mask and the camo ski mask, J85). The dressing room
## and the checkout both read this list, so the piece is neither shown nor sold. The rest is the game's own list with the
## game's own tier rule. Not on an RP server: the game's list.
if archetype == &"clothing_vendor":
	var __rpcs_no: Variant = null
	var __rpcs_rp = Engine.get_main_loop().root.get_node_or_null(^"/root/HoodRP")
	if __rpcs_rp != null:
		__rpcs_no = __rpcs_rp.hook(&"clothing_not_sold", [])
	else:
		var __rpcs_n = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
		if __rpcs_n != null and is_instance_valid(__rpcs_n) and __rpcs_n.active:
			var __rpcs_s: Variant = __rpcs_n.shared("clothing_prices", {})
			if __rpcs_s is Dictionary:
				__rpcs_no = __rpcs_s.get("not_sold")
	if __rpcs_no is Array and not (__rpcs_no as Array).is_empty():
		var __rpcs_out: Array[StringName] = []
		for __rpcs_id: StringName in ClothingShop.all_ids():
			var __rpcs_item := ItemDB.get_item(__rpcs_id)
			if __rpcs_item == null or (__rpcs_no as Array).has(String(__rpcs_id)):
				continue
			if not UNGATED_VENDORS.has(archetype) and __rpcs_item.unlock_tier > GameState.tier:
				continue
			__rpcs_out.append(__rpcs_id)
		return __rpcs_out
