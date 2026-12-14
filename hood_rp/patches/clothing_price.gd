## By Rekington. All rights reserved (private test build, see LICENSE).
## HOOD RP (hood_rp mod.json; it runs on the server too, which loads both mods): the clothing price rule (J12). On the
## server hood_rp_server modules/clothing_prices.gd answers (hook clothing_price) and the checkout charges it; on a
## client the shared value clothing_prices {vendors, prices} gives the same figure for the dressing room and the pawn
## shop. Not on an RP server, or a piece the rule leaves alone: the game's price.
if item != null:
	var __rpcp_rp = Engine.get_main_loop().root.get_node_or_null(^"/root/HoodRP")
	if __rpcp_rp != null:
		var __rpcp_v = __rpcp_rp.hook(&"clothing_price", [String(archetype), String(item.id)])
		if __rpcp_v != null:
			return int(__rpcp_v)
	else:
		var __rpcp_n = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
		if __rpcp_n != null and is_instance_valid(__rpcp_n) and __rpcp_n.active:
			var __rpcp_s: Variant = __rpcp_n.shared("clothing_prices", {})
			if __rpcp_s is Dictionary and bool(__rpcp_s.get("on", false)) \
					and (__rpcp_s.get("vendors", []) as Array).has(String(archetype)):
				var __rpcp_p := int((__rpcp_s.get("prices", {}) as Dictionary).get(String(item.id), 0))
				if __rpcp_p > 0:
					return __rpcp_p
