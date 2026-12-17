## By Rekington. All rights reserved (private test build, see LICENSE).
## HOOD RP (hood_rp mod.json; it runs on the server too, which loads both mods): the underground dealer's RP prices
## (J35: no licence, dear instead). On the server hood_rp_server modules/gun_markets.gd answers (hook black_price) and
## the checkout charges it; on a client views/gun_shops.gd shows the price the server sent. Not on an RP server: the
## game's price.
if archetype == &"blackmarket_vendor" and item != null:
	var __rpbp_rp = Engine.get_main_loop().root.get_node_or_null(^"/root/HoodRP")
	if __rpbp_rp != null:
		var __rpbp_v = __rpbp_rp.hook(&"black_price", [String(item.id)])
		if __rpbp_v != null:
			return int(__rpbp_v)
	else:
		var __rpbp_m = Engine.get_meta(&"hood_rp_gun_shops") if Engine.has_meta(&"hood_rp_gun_shops") else null
		if __rpbp_m != null and is_instance_valid(__rpbp_m):
			var __rpbp_p: int = __rpbp_m.black_price(item.id)
			if __rpbp_p > 0:
				return __rpbp_p
