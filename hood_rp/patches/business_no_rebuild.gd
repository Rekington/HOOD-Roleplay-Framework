## HOOD RP (hood_rp mod.json, apartment_zone.gd allows_player; it runs on the server too): the game lets everybody build in and
## take down a shop once it is bought. On RP only its owner, and staff who may hire, put network things in it (server
## modules/shop_fit.gd decides; the client goes by what it was told, parts/shop_fit.gd). MIT, by Rekington.
if business_id != &"":
	var __rpbr: Node = Engine.get_main_loop().root.get_node_or_null(^"/root/HoodRP")
	if __rpbr != null:
		return __rpbr.hook(&"shop_zone_allows", [self, player]) == true
	var __rpbz = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
	if __rpbz != null and is_instance_valid(__rpbz) and __rpbz.active:
		return Engine.has_meta(&"hood_rp_shop_fit") and (Engine.get_meta(&"hood_rp_shop_fit") as Array).has(String(business_id))
