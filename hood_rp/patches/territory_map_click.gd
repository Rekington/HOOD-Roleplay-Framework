## HOOD RP (hood_rp mod.json, turf_homes_map): a click on a mark of our own gang on the map is ours (parts/turf_marks.gd). MIT License, Copyright (c) 2026 Rekington.
var __rptk = Engine.get_meta(&"hood_rp_turf_marks") if Engine.has_meta(&"hood_rp_turf_marks") else null
if __rptk != null and is_instance_valid(__rptk) and __rptk.tap(self, screen):
	return true
