## HOOD RP (hood_rp mod.json, territory): the map's TERRITORY shows our gangs (parts/territory_map.gd). MIT License, Copyright (c) 2026 Rekington.
var __rptm = Engine.get_meta(&"hood_rp_turf_map") if Engine.has_meta(&"hood_rp_turf_map") else null
if __rptm != null and is_instance_valid(__rptm) and __rptm.draw(self):
	return
