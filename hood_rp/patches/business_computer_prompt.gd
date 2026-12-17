## HOOD RP (hood_rp mod.json, store_computer.gd _prompt): what the shop's computer says on an RP server. By Rekington. All rights reserved (private test build, see LICENSE).
var __rpbq = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
if __rpbq != null and is_instance_valid(__rpbq) and __rpbq.active:
	var __rpbq_s = Engine.get_meta(&"hood_rp_computer_screen") if Engine.has_meta(&"hood_rp_computer_screen") else null
	var __rpbq_t := String(__rpbq_s.call(&"shop_prompt", self)) if __rpbq_s != null and is_instance_valid(__rpbq_s) else ""
	if __rpbq_t != "":
		return __rpbq_t
	return "Use the shop computer" if Stores != null and Stores.owned(business) else "Shop computer"
