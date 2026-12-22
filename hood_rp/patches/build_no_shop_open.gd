## HOOD RP (hood_rp mod.json, store_build_controller.gd open): at home, build mode starts on INVENTORY. Its SHOP tab sold
## furniture from anywhere; on RP furniture comes from a shop. MIT, by Rekington.
var __rpbs = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
if __rpbs != null and is_instance_valid(__rpbs) and __rpbs.active and _site_here == SITE_HOME and (start == &"" or start == SECTION_SHOP):
	start = SECTION_BAG
