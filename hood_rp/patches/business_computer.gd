## HOOD RP (hood_rp mod.json, store_computer.gd activate_local): the computer or till in a shop a player runs opens the phone
## on that shop (views/businesses.gd open_shop), not the game's store manager, which works for one crew with a family
## bank. While `business_computer` is on it runs Ledgerline 2000 instead (parts/computer_screen.gd open_shop). All rights reserved, by
## Rekington.
var __rpbm = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
if __rpbm != null and is_instance_valid(__rpbm) and __rpbm.active:
	if _interact != null:
		_interact.opens_window = &""
	var __rpbm_s = Engine.get_meta(&"hood_rp_computer_screen") if Engine.has_meta(&"hood_rp_computer_screen") else null
	if __rpbm_s != null and is_instance_valid(__rpbm_s) and bool(__rpbm_s.call(&"open_shop", self)):
		return
	var __rpbm_v = Engine.get_meta(&"hood_rp_businesses") if Engine.has_meta(&"hood_rp_businesses") else null
	if __rpbm_v != null and is_instance_valid(__rpbm_v):
		__rpbm_v.call(&"open_shop", String(business))
	return
