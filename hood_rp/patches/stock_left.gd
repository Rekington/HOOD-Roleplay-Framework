## MIT, by Rekington.
## HOOD RP (hood_rp mod.json, npc.gd shop_quantity; it runs on the server too): how many of a thing the shopkeeper has in the
## stock room (hook shop_left, hood_rp_server modules/stock_rooms.gd). A client has the numbers it was sent
## (parts/city_shops.gd). Nothing known: the game's own answer, no end of them.
var __rpsl_rp = Engine.get_main_loop().root.get_node_or_null(^"/root/HoodRP")
if __rpsl_rp != null:
	var __rpsl_v: Variant = __rpsl_rp.hook(&"shop_left", [self, _item_id])
	if __rpsl_v is int:
		return __rpsl_v
elif Engine.has_meta(&"hood_rp_city_shops"):
	var __rpsl_part = Engine.get_meta(&"hood_rp_city_shops")
	if is_instance_valid(__rpsl_part):
		return __rpsl_part.left(self, _item_id)
