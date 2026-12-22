## HOOD RP (hood_rp mod.json, city bins): the line under a dumpster's "Dispose" prompt, from parts/bin_gate.gd line_for.
## "" adds nothing. MIT License, Copyright (c) 2026 Rekington.
var __rpbg = Engine.get_meta(&"hood_rp_bin_gate") if Engine.has_meta(&"hood_rp_bin_gate") else null
if __rpbg != null and is_instance_valid(__rpbg) and target_id != 0 and extra == "":
	extra = __rpbg.line_for(target_id)
