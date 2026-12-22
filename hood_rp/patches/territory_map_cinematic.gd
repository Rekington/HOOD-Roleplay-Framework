## HOOD RP (hood_rp mod.json, territory): the district's name, without the story family's percentage. MIT License, Copyright (c) 2026 Rekington.
var __rptc = Engine.get_meta(&"hood_rp_turf_map") if Engine.has_meta(&"hood_rp_turf_map") else null
if __rptc != null and is_instance_valid(__rptc) and __rptc.on():
	return String(TurfCatalog.district_at(at).get("name", ""))
