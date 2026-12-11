var __rpv = Engine.get_meta(&"hood_rp_plates") if Engine.has_meta(&"hood_rp_plates") else null
if __rpv != null and is_instance_valid(__rpv) and target_id != 0:
	var __rpvl: Array = __rpv.lines_for(target_id)
	if __rpvl.size() == 2:
		if detail == "":
			detail = String(__rpvl[0])
		if extra == "":
			extra = String(__rpvl[1])
var __rpc = Engine.get_meta(&"hood_rp_cases") if Engine.has_meta(&"hood_rp_cases") else null
if __rpc != null and is_instance_valid(__rpc) and target_id != 0 and detail == "" and extra == "":
	var __rpcl: Array = __rpc.lines_for(target_id)
	if __rpcl.size() == 2:
		detail = String(__rpcl[0])
		extra = String(__rpcl[1])
