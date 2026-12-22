

## HOOD RP (hood_rp mod.json, parts/atm.gd, docs/vault_bank.md "ATMs"). MIT License, Copyright (c) 2026 Rekington.
## On an RP server the ATM screen shows and moves this player's own vault cash, as the server holds it, instead of
## the shared family bank. Off an RP server every helper gives the game's own value, so the screen is the game's.
## The fallbacks go through call(): mod.json rewrites every literal call of the game's bank_balance and
## atm_week_remaining in this script to these helpers, which would then call themselves.
func __hood_rp_atm() -> Object:
	var a: Object = null
	if Engine.has_meta(&"hood_rp_atm"):
		a = Engine.get_meta(&"hood_rp_atm")
	if a != null and is_instance_valid(a) and bool(a.call(&"on")):
		return a
	return null


## The balance: the server's vault cash on RP, else the game's bank_balance.
func __hood_rp_atm_bank() -> int:
	var a: Object = __hood_rp_atm()
	if a == null:
		return int(GameState.call(&"bank_balance"))
	return int(a.call(&"bank"))


## Deposit room: no weekly cap on RP (the vault has none), else the game's atm_week_remaining.
func __hood_rp_atm_room(player: Player) -> int:
	var a: Object = __hood_rp_atm()
	if a == null:
		return int(GameState.call(&"atm_week_remaining", player))
	return int(a.call(&"room"))


## The balance line: "..." on RP until the server answered, else GameState.format_money(amount).
func __hood_rp_atm_money(amount: int) -> String:
	var a: Object = __hood_rp_atm()
	if a == null:
		return GameState.format_money(amount)
	return String(a.call(&"bank_text"))
