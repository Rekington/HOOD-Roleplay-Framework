## HOOD RP (hood_rp mod.json, J80 built tilt): with N held the wheel tilts the build ghost instead of turning it
## (parts/build_tilt.gd decides; without N the game's own turn).
var __rptw_t := __hood_rp_tilt()
if __rptw_t != null and _is_local and bool(__rptw_t.call(&"wheel", _item, direction)):
	return
