## By Rekington. All rights reserved (private test build, see LICENSE).
## HOOD RP (hood_rp mod.json): the legal gun dealers' shelf as the server sent it (views/gun_shops.gd, from
## hood_rp_server modules/gun_markets.gd gun_shop_locks). Nothing from the server yet, or not on an RP server: the
## game's own list.
var __rpgs = Engine.get_meta(&"hood_rp_gun_shops") if Engine.has_meta(&"hood_rp_gun_shops") else null
if __rpgs != null and is_instance_valid(__rpgs) and archetype == &"gun_vendor":
	var __rpgs_stock: Array = __rpgs.legal_stock()
	if not __rpgs_stock.is_empty():
		var __rpgs_out: Array[StringName] = []
		for __rpgs_id: Variant in __rpgs_stock:
			if ItemDB.get_item(StringName(String(__rpgs_id))) != null:
				__rpgs_out.append(StringName(String(__rpgs_id)))
		return __rpgs_out
