## HOOD RP (hood_rp mod.json, store_build_controller.gd set_section): nothing leads to the SHOP tab at home. MIT, by Rekington.
var __rpbt = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
if id == SECTION_SHOP and __rpbt != null and is_instance_valid(__rpbt) and __rpbt.active and site == SITE_HOME:
	id = SECTION_BAG
