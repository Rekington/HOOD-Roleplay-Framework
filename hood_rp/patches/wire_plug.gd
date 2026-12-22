## HOOD RP (hood_rp mod.json, wire_runs): the far end of a wire over tacks (parts/wire_runs.gd). MIT, by Rekington.
var __rpw = Engine.get_meta(&"hood_rp_wire_runs") if Engine.has_meta(&"hood_rp_wire_runs") else null
if __rpw != null and is_instance_valid(__rpw) and is_linking() and player != null and __rpw.plug(node):
	return true
