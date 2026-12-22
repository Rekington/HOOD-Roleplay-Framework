## HOOD RP (hood_rp mod.json, wire_runs): the wire being run is drawn over all its tacks (parts/wire_runs.gd). MIT, by Rekington.
var __rpw = Engine.get_meta(&"hood_rp_wire_runs") if Engine.has_meta(&"hood_rp_wire_runs") else null
if __rpw != null and is_instance_valid(__rpw) and __rpw.ghost():
	return
