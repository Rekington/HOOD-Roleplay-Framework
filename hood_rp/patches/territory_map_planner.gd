## HOOD RP (hood_rp mod.json, territory): the Mission Planner's old "Turf 3 / 19 districts" line is away. MIT License, Copyright (c) 2026 Rekington.
var __rptp = Engine.get_meta(&"hood_rp_turf_map") if Engine.has_meta(&"hood_rp_turf_map") else null
if _estate_summary != null:
	_estate_summary.visible = not (__rptp != null and is_instance_valid(__rptp) and bool(__rptp.on()))
