## By Rekington. All rights reserved (private test build, see LICENSE).
## HOOD RP (hood_rp mod.json; it runs on the server too, which loads both mods): the skate shop's RP price for a
## board. On the server hood_rp_server modules/skate.gd answers (hook skate_price) and the checkout charges it; on a
## client views/gun_shops.gd shows the price the server sent. Not on an RP server: the game's price.
if archetype == &"skate_vendor" and item != null:
	var __rpsp_rp = Engine.get_main_loop().root.get_node_or_null(^"/root/HoodRP")
	if __rpsp_rp != null:
		var __rpsp_v = __rpsp_rp.hook(&"skate_price", [String(item.id)])
		if __rpsp_v != null:
			return int(__rpsp_v)
	else:
		var __rpsp_m = Engine.get_meta(&"hood_rp_gun_shops") if Engine.has_meta(&"hood_rp_gun_shops") else null
		if __rpsp_m != null and is_instance_valid(__rpsp_m):
			var __rpsp_p: int = __rpsp_m.skate_price(item.id)
			if __rpsp_p > 0:
				return __rpsp_p
