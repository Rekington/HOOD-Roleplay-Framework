var __rpr = Engine.get_meta(&"hood_rp_place_readout") if Engine.has_meta(&"hood_rp_place_readout") else null
if __rpr != null and is_instance_valid(__rpr) and detail == "" and status == "" and target_id != 0:
	var __rpl: Array = __rpr.lines_for(target_id)
	if __rpl.size() == 3:
		detail = String(__rpl[0])
		status = String(__rpl[1])
		status_color = __rpl[2]
