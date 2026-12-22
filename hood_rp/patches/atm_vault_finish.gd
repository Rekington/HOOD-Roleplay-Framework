## HOOD RP (hood_rp mod.json, parts/atm.gd): on an RP server the game's working timer running out means the server
## has not answered: back to the choice with a toast, never Success. MIT License, Copyright (c) 2026 Rekington.
var __rpatm_f: Object = __hood_rp_atm()
if __rpatm_f != null:
	__rpatm_f.call(&"timed_out", self)
	return
