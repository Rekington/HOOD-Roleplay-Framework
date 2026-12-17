## HOOD RP (hood_rp mod.json, store_shelf.gd unpaid_tag; it runs on the server too): the game gives away everything in a shop
## "the crew" bought. On RP a shop belongs to one player and everybody pays, the owner too. By Rekington. All rights reserved (private test build, see LICENSE).
if business != &"" and Stores.owned(business):
	if Engine.get_main_loop().root.get_node_or_null(^"/root/HoodRP") != null:
		return String(business)
	var __rpbg = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
	if __rpbg != null and is_instance_valid(__rpbg) and __rpbg.active:
		return String(business)
