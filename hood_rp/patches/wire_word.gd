## HOOD RP (hood_rp mod.json, wire_runs): the hint says Tack on a wall (parts/wire_runs.gd). MIT, by Rekington.
var __rpw = Engine.get_meta(&"hood_rp_wire_runs") if Engine.has_meta(&"hood_rp_wire_runs") else null
if __rpw != null and is_instance_valid(__rpw):
	var __rpw_word: String = __rpw.word(player)
	if __rpw_word != "":
		return __rpw_word
