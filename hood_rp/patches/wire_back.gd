## HOOD RP (hood_rp mod.json, wire_runs): right click takes the newest tack off first (parts/wire_runs.gd). MIT, by Rekington.
var __rpw = Engine.get_meta(&"hood_rp_wire_runs") if Engine.has_meta(&"hood_rp_wire_runs") else null
if __rpw != null and is_instance_valid(__rpw) and __rpw.back():
	return true
