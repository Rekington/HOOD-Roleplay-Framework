## HOOD RP (hood_rp mod.json, territory): no EXTORTED tag of the game's old turf under a shop pin. MIT License, Copyright (c) 2026 Rekington.
var __rptt = Engine.get_meta(&"hood_rp_turf_map") if Engine.has_meta(&"hood_rp_turf_map") else null
if __rptt != null and is_instance_valid(__rptt) and __rptt.on() and not (Turf != null and Turf.shop_bought(id)):
	return &""
