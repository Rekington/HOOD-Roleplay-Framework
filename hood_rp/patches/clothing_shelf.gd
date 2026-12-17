## By Rekington. All rights reserved (private test build, see LICENSE).
## HOOD RP (hood_rp mod.json, store_shelf.gd _tier_locked; it runs on the server too): a store shelf keeps its spot for
## the masks empty and gives none (J85, same list as patches/clothing_stock.gd). Only a clothing shop's shelves carry
## them. Only the game's glasses and masks are looked up, so other goods cost nothing here. The shelf's order does not change, so both sides always mean the same item by a spot.
if (ClothingCatalog.GROUPS[&"extras"] as Array).has(id):
	var __rpcf_rp = Engine.get_main_loop().root.get_node_or_null(^"/root/HoodRP")
	var __rpcf_no: Variant = null
	if __rpcf_rp != null:
		__rpcf_no = __rpcf_rp.hook(&"clothing_not_sold", [])
	else:
		var __rpcf_n = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
		if __rpcf_n != null and is_instance_valid(__rpcf_n) and __rpcf_n.active:
			var __rpcf_s: Variant = __rpcf_n.shared("clothing_prices", {})
			if __rpcf_s is Dictionary:
				__rpcf_no = __rpcf_s.get("not_sold")
	if __rpcf_no is Array and (__rpcf_no as Array).has(String(id)):
		return true
