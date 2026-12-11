var __rpn = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
if __rpn != null and is_instance_valid(__rpn) and __rpn.active and __rpn.feature_on("crib_lease"):
	owned_properties[String(HQ_PROPERTY)] = true
	for __id: StringName in HeistCatalog.starter_properties():
		if String(__id) != "players_garage":
			owned_properties[String(__id)] = true
	return
