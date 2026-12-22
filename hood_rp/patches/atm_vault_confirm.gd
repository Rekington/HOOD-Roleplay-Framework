## HOOD RP (hood_rp mod.json, parts/atm.gd): on an RP server DEPOSIT and WITHDRAW on the ATM screen go to the server
## (bank_move); Working... stays up until the server answers. MIT License, Copyright (c) 2026 Rekington.
var __rpatm_c: Object = __hood_rp_atm()
if __rpatm_c != null:
	__rpatm_c.call(&"confirm", self)
	return
