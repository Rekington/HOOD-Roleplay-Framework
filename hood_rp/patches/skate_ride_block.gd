## By Rekington. All rights reserved (private test build, see LICENSE).
## HOOD RP (hood_rp mod.json): stepping on a board this character hasn't unlocked is refused here with the server's
## reason (views/gun_shops.gd, from skate_locks). Only a courtesy: the server steps a rider off by itself
## (hood_rp_server modules/skate.gd hook skate_ride).
var __rpsr = Engine.get_meta(&"hood_rp_gun_shops") if Engine.has_meta(&"hood_rp_gun_shops") else null
if __rpsr != null and is_instance_valid(__rpsr) and not is_riding() and board_in_hand():
	var __rpsr_item: ItemData = _player.inventory.selected_item()
	if __rpsr_item != null:
		var __rpsr_why: String = __rpsr.skate_ride_block(__rpsr_item.id)
		if __rpsr_why != "":
			UIManager.toast(__rpsr_why, UIManager.ToastKind.WARN)
			return true
