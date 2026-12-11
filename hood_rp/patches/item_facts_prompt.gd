## HOOD RP (hood_rp mod.json, item facts): an item lying in the world shows its facts in the look prompt's empty detail
## line and its verdict (green Legal, red Illegal) in the empty status line, from parts/item_facts.gd. All rights reserved (private test build, see LICENSE).,
## Copyright (c) 2026 Rekington.
var __rpif = Engine.get_meta(&"hood_rp_item_facts") if Engine.has_meta(&"hood_rp_item_facts") else null
if __rpif != null and is_instance_valid(__rpif) and target_id != 0 and detail == "" and status == "":
	var __rpifl: Array = __rpif.prompt_lines(target_id)
	if __rpifl.size() == 3:
		detail = String(__rpifl[0])
		status = String(__rpifl[1])
		status_color = __rpifl[2]
