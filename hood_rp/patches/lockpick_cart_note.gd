## MIT, by Rekington.
## HOOD RP (hood_rp mod.json): a lockpick that goes in the cart at the black market dealer says who may use it on a door, before the
## money (views/gun_shops.gd note_cart, from the server's gun_shop_locks). Only a line on the screen: the sale is the game's own.
var __rplp = Engine.get_meta(&"hood_rp_gun_shops") if Engine.has_meta(&"hood_rp_gun_shops") else null
if __rplp != null and is_instance_valid(__rplp) and _vendor != null and is_instance_valid(_vendor):
	__rplp.note_cart(_vendor.archetype, item_id)
