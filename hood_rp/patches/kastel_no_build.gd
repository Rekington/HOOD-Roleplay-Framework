## HOOD RP (hood_rp mod.json): no building inside Kastel HQ on an RP server, so the build ghost shows red and the
## build SHOP tab stays shut there. The server refuses it too (hood_rp_server patches/kastel_no_build.gd); this side
## only keeps the screen honest. The HQ's zone is the one the game itself finds as Kastel HQ (hq_raid.gd).
var __rpn_kastel = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
if (String(name) == "KastelBuildZone" or property_id == &"kastel_hq") \
		and __rpn_kastel != null and is_instance_valid(__rpn_kastel) and __rpn_kastel.active:
	return false
