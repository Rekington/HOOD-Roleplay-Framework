## HOOD RP (hood_rp mod.json, home network): one more line under a printer's or a miner's look prompt, from
## parts/net_world.gd line_for: linked through a Switch, or what is missing. "" adds nothing. MIT License, Copyright (c)
## 2026 Rekington.
var __rpnw = Engine.get_meta(&"hood_rp_net_world") if Engine.has_meta(&"hood_rp_net_world") else null
if __rpnw != null and is_instance_valid(__rpnw) and target_id != 0:
	var __rpnw_line: String = String(__rpnw.line_for(target_id))
	if __rpnw_line != "":
		extra = __rpnw_line if extra == "" else extra + "\n" + __rpnw_line
