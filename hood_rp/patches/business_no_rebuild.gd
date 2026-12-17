## HOOD RP (hood_rp mod.json, apartment_zone.gd allows_player; it runs on the server too): the game lets everybody build in and
## take down a shop once it is bought. On RP nobody does. By Rekington. All rights reserved (private test build, see LICENSE).
if business_id != &"":
	if Engine.get_main_loop().root.get_node_or_null(^"/root/HoodRP") != null:
		return false
	var __rpbz = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
	if __rpbz != null and is_instance_valid(__rpbz) and __rpbz.active:
		return false
