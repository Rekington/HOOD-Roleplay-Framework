extends Node
## Tester checks for the skateboard paywall (server modules/skate.gd; design in docs/skate.md), run by
## parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as parts/selftest_licences.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Skips while `skate_paywall` is off.
##
## Checks:
##   skate_catalogue      (both) skate_locks_get: the boards are the game's skate shop list in order; the street deck's
##                        unlock is $25,000 and price $50,000, and each board after it is 1.5 times the one before,
##                        both ways (rounded to the dollar). A server with rp_admin/skate.json figures skips.
##   skate_gating         (both) a board is locked exactly when the character hasn't unlocked it: locked rows, the
##                        ride refusals and the sale refusals all agree with `owned`, each locked row's button says
##                        "UNLOCK $<unlock>" and its reason names the Curb Kings counter.
##   skate_shop_price     (both) the game's own price for a board at the skate shop (npc.gd price_of through
##                        patches/skate_price.gd) is the server's RP price on this client, for every board; skipped
##                        while no skate shop clerk is loaded near the tester.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["skate_catalogue", "skate_gating", "skate_shop_price"]
const SELFTEST_ARG := "--hood-rp-selftest="
const BOARDS := ["skateboard", "skate_cruiser", "skate_fishtail", "longboard_dancer", "longboard_drop"]
const UNLOCK_BASE := 25000
const PRICE_BASE := 50000
const STEP := 1.5
const VENDOR := &"skate_vendor"
const WAIT := 10.0

var hood
var net: Node
var _on := false
var _locks: Array = []   # every skate_locks


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("skate_locks", func(d: Variant) -> void:
		if d is Dictionary:
			_locks.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on("skate_paywall"):
		return _skip("skate_paywall is off on the server")
	var st := await _ask()
	if st.is_empty():
		return _fail("no skate_locks within %d s (old server?)" % int(WAIT))
	if not bool(st.get("ok", false)):
		return _skip("the skate paywall is off on the server", st)
	match check:
		"skate_catalogue":
			return _check_catalogue(st)
		"skate_gating":
			return _check_gating(st)
		"skate_shop_price":
			return _check_shop_price(st)
	return _fail("no skate check named " + check)


func _check_catalogue(st: Dictionary) -> Dictionary:
	var order: Array = st.get("order", [])
	if order != BOARDS:
		return _fail("the boards are %s, expected %s" % [order, BOARDS], st)
	var unlocks: Dictionary = st.get("unlocks", {})
	var prices: Dictionary = st.get("prices", {})
	if int(unlocks.get(BOARDS[0], 0)) != UNLOCK_BASE or int(prices.get(BOARDS[0], 0)) != PRICE_BASE:
		return _skip("the street deck is unlock $%d, price $%d (not the defaults: rp_admin/skate.json?)" % [
			int(unlocks.get(BOARDS[0], 0)), int(prices.get(BOARDS[0], 0))], st)
	for i in BOARDS.size():
		var board: String = BOARDS[i]
		var want_unlock := roundi(UNLOCK_BASE * pow(STEP, i))
		var want_price := roundi(PRICE_BASE * pow(STEP, i))
		if int(unlocks.get(board, 0)) != want_unlock or int(prices.get(board, 0)) != want_price:
			return _fail("%s is unlock $%d, price $%d; expected $%d and $%d (x1.5 a step)" % [board,
				int(unlocks.get(board, 0)), int(prices.get(board, 0)), want_unlock, want_price], st)
	return _pass("five boards, unlock $25,000 to $%d, price $50,000 to $%d, each 1.5 times the one before" % [
		int(unlocks.get(BOARDS[-1], 0)), int(prices.get(BOARDS[-1], 0))], {"unlocks": unlocks, "prices": prices})


func _check_gating(st: Dictionary) -> Dictionary:
	var owned: Array = st.get("owned", [])
	var locked: Dictionary = st.get("locked", {})
	var ride: Dictionary = st.get("ride", {})
	var sale: Dictionary = st.get("sale", {})
	var unlocks: Dictionary = st.get("unlocks", {})
	for board: Variant in st.get("order", []):
		var id := String(board)
		var open := owned.has(id)
		if locked.has(id) == open:
			return _fail("%s is %s but %s" % [id, "owned" if open else "not owned",
				"drawn locked" if open else "not drawn locked"], st)
		if (String(ride.get(id, "")) == "") != open or (String(sale.get(id, "")) == "") != open:
			return _fail("%s: owned %s, ride refusal '%s', sale refusal '%s'" % [id, open, ride.get(id, ""),
				sale.get(id, "")], st)
		if open:
			continue
		var row: Dictionary = locked[id]
		var hint := String(row.get("hint", ""))
		var amount := int(unlocks.get(id, 0))
		if not hint.begins_with("UNLOCK $") or hint.replace(",", "").trim_prefix("UNLOCK $") != str(amount):
			return _fail("%s's locked button says '%s', expected UNLOCK $%d" % [id, hint, amount], row)
		if not String(row.get("reason", "")).contains("Curb Kings"):
			return _fail("%s's lock reason does not name the Curb Kings counter: %s" % [id, row.get("reason")], row)
	return _pass("locked rows, ride and sale refusals follow the unlocks (owned: %s)" % [owned], {"owned": owned,
		"locked": locked.keys()})


func _check_shop_price(st: Dictionary) -> Dictionary:
	var clerk: Npc = null
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		var npc := node as Npc
		if npc != null and is_instance_valid(npc) and npc.archetype == VENDOR:
			clerk = npc
			break
	if clerk == null:
		return _skip("no skate shop clerk is loaded near the tester (Curb Kings, Bank Plaza)")
	var prices: Dictionary = st.get("prices", {})
	var seen := {}
	for board: Variant in st.get("order", []):
		var item := ItemDB.get_item(StringName(String(board)))
		if item == null:
			continue
		var shown := clerk.price_of(item)
		seen[String(board)] = shown
		if shown != int(prices.get(String(board), -1)):
			return _fail("the shop shows %s at $%d, the server says $%d (patches/skate_price.gd not live?)" % [board,
				shown, int(prices.get(String(board), -1))], {"seen": seen, "prices": prices})
	return _pass("the skate shop shows the RP price for every board", {"seen": seen})


## Sends skate_locks_get and waits for a new skate_locks: the newest one, or {}.
func _ask() -> Dictionary:
	var before := _locks.size()
	if not net.request("skate_locks_get", {}):
		return {}
	var waited := 0.0
	while _locks.size() <= before and waited < WAIT:
		await get_tree().create_timer(0.25, true, false, true).timeout
		waited += 0.25
	return _locks[-1] if _locks.size() > before else {}


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
