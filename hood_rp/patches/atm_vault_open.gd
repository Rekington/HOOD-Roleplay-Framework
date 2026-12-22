## HOOD RP (hood_rp mod.json, parts/atm.gd): on an RP server the ATM screen asks the server for this player's vault
## balance as it opens. MIT License, Copyright (c) 2026 Rekington.
var __rpatm_o: Object = __hood_rp_atm()
if __rpatm_o != null:
	__rpatm_o.call(&"opened", self)
