extends Node
## Tester checks for crypto wallets (J87: client parts/crypto_wallets.gd and views/stash_window.gd, server
## modules/crypto_wallets.gd), run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/crypto.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. Skips while `crypto` is off.
##
## Checks (CHECKS, normal mode):
##   wallet_items           the three wallet items are known here, have no resale value, never stack, and are green, blue and red.
##   wallet_banker_entry    the Lucky 14 cashier's CRYPTO offers CRYPTO WALLETS (action wallets); the bank has MY WALLETS under
##                          VAULT AND CASES.
##   wallet_engine          wallet_selftest: the server's own checks on scratch data all pass (ENGINE_CHECKS): free
##                          issue, collecting needs the matching wallet, coins moved not copied, a wrong coin refused,
##                          bank and withdraw, the stash slots take only their own coin, spending converts and refuses
##                          when short, buying coins to spend them gains nothing, a refund returns the same coins once,
##                          theft keeps the balance with the item, supply unchanged, save and load.
##   wallet_refused_away    away from a counter, wallet_get, wallet_bank and wallet_vault answer "Only at the bank counter".
##   wallet_pay_route       with a wallet switched on (the tester's own state, nothing sent) the game's shop functions
##                          count only the wallet: funds, split, refusal, the pay line; off again, they count cash.
##   wallet_window          the window really shows a card per coin in its frame colour, PAY WITH THIS, the amount
##                          field, TOP UP, MOVE TO BLOCKCHAIN, PUT IN VAULT, a vault wallet's TAKE OUT and GET WALLET: every one visible, with a size, on the screen.
##   wallet_stash_slots     the Stash window (the tester's own contents) really shows three framed wallet slots.
## Officer mode (OFFICER_CHECKS):
##   wallet_police_refused  wallet_open answers ok false for police.

const CHECKS := ["wallet_items", "wallet_banker_entry", "wallet_engine", "wallet_refused_away", "wallet_pay_route",
	"wallet_window", "wallet_stash_slots", "wallet_police_refused"]
const ENGINE_CHECKS := ["wallet_issue", "wallet_price", "wallet_collect_needs", "wallet_collect_moves", "wallet_wrong_coin",
	"wallet_bank_withdraw", "wallet_vault_slots", "wallet_spend", "wallet_spend_no_gain", "wallet_refund",
	"wallet_theft", "wallet_supply", "wallet_save_load"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "crypto"
const WAIT := 8.0
const COINS := ["kastelkoin", "harbourium", "chromecoin"]
const WINDOW := &"hood_rp_wallets"
const STASH_WINDOW := &"hood_rp_stash"
const SELLER := &"gas_vendor"
const AWAY := "Only at the bank counter"
const SERIAL := 10000001

var hood
var net: Node
var _on := false
var _states: Array = []
var _engine: Array = []
var _alerts: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("wallet_state", func(d: Variant) -> void:
		if d is Dictionary:
			_states.append((d as Dictionary).duplicate(true)))
	net.on("wallet_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))
	net.on("alert", func(d: Variant) -> void:
		if d is Dictionary and String((d as Dictionary).get("id", "")) == "crypto.wallet":
			_alerts.append(String((d as Dictionary).get("text", ""))))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if not net.feature_on(FEATURE):
		return _skip("the crypto feature is off on this server")
	match check:
		"wallet_items":
			return _check_items()
		"wallet_banker_entry":
			return await _check_entry()
		"wallet_engine":
			return await _check_engine()
		"wallet_refused_away":
			return await _check_away()
		"wallet_pay_route":
			return _check_pay_route()
		"wallet_window":
			return await _check_window()
		"wallet_stash_slots":
			return await _check_stash()
		"wallet_police_refused":
			return await _check_police()
	return _fail("no check named %s" % check)


func _check_items() -> Dictionary:
	var rows := {}
	for coin: String in COINS:
		var item = ItemDB.get_item(StringName("hood_rp_wallet_" + coin))
		if item == null:
			return _fail("ItemDB does not know the %s wallet" % coin)
		var tint: Color = item.tint
		rows[coin] = str(tint)
		if bool(item.illegal):
			return _fail("the %s wallet is marked illegal" % coin, rows)
		if int(item.buy_price) != 0 or int(item.sell_value) != 0 or int(item.max_stack) != 1:
			return _fail("the %s wallet has a price or stacks" % coin, rows)
		var strongest: float = maxf(tint.r, maxf(tint.g, tint.b))
		var own: float = tint.g if coin == "kastelkoin" else (tint.b if coin == "harbourium" else tint.r)
		if own < strongest:
			return _fail("the %s wallet has the wrong colour %s" % [coin, str(tint)], rows)
	return _pass("three wallets, free, one a slot, green, blue and red", rows)


func _check_entry() -> Dictionary:
	if _police():
		return _skip("police are not served coin talk")
	var bankers: Variant = _piece("selftest_bankers")
	if bankers == null:
		return _fail("parts/selftest_bankers.gd is not loaded")
	var lucky: Dictionary = await bankers.tree("lucky14")
	var bank: Dictionary = await bankers.tree("bank")
	if lucky.is_empty() or bank.is_empty():
		return _fail("no banker_lines_state for the bank or the Lucky 14")
	var nodes: Dictionary = lucky.get("nodes", {})
	var crypto: Dictionary = nodes.get("rpl_crypto", {})
	var entry: Dictionary = nodes.get("rpl_wallets", {})
	var data := {"entry": entry, "options": crypto.get("options", [])}
	if not (crypto.get("options", []) as Array).has("rpl_wallets") or String(entry.get("action", "")) != "wallets":
		return _fail("the cashier's CRYPTO does not offer CRYPTO WALLETS", data)
	for id: Variant in bank.get("nodes", {}):
		if String(id).contains("wallet") and id != "rpb_wallets":
			return _fail("the bank talks about wallets (%s)" % id, data)
	data["bank"] = (bank.get("nodes", {}) as Dictionary).get("rpb_wallets", {})
	if (data["bank"] as Dictionary).is_empty() and ((await _ask()).get("carried", []) as Array).is_empty():
		return _skip("the cashier has CRYPTO WALLETS; the bank offers this tester none (no wallet, never met him)")
	if String((data["bank"] as Dictionary).get("action", "")) != "wallets" \
			or not ((bank.get("root", []) as Array).any(func(o: Variant) -> bool:
				return String(o.get("id", "")) == "rpb_wallets" and String(o.get("group", "")) != "")):
		return _fail("the bank's MY WALLETS is missing, or not with the vault's", data)
	return _pass("CRYPTO WALLETS at the cashier, MY WALLETS under the bank's vault", data)


func _check_engine() -> Dictionary:
	var from := _engine.size()
	net.request("wallet_selftest", {})
	if not await _wait(func() -> bool: return _engine.size() > from):
		return _fail("no wallet_selftest_result within %.0f s" % WAIT)
	var seen := {}
	var bad := PackedStringArray()
	for r: Variant in (_engine[from] as Dictionary).get("results", []):
		if r is Dictionary:
			seen[String(r.get("name", ""))] = String(r.get("detail", ""))
			if not bool(r.get("ok", false)):
				bad.append("%s: %s" % [r.get("name", "?"), r.get("detail", "")])
	for check: String in ENGINE_CHECKS:
		if not seen.has(check):
			bad.append("%s did not run" % check)
	if not bad.is_empty():
		return _fail("; ".join(bad), seen)
	return _pass("%d wallet checks pass on the server's scratch data" % seen.size(), seen)


func _check_away() -> Dictionary:
	var state := await _ask()
	if state.is_empty():
		return _fail("no wallet_state within %.0f s" % WAIT)
	if not bool(state.get("ok", false)):
		return _skip("no wallets for this account: %s" % state.get("reason", ""))
	if bool(state.get("at_cashier", false)):
		return _skip("the tester stands at the cashier")
	if bool(state.get("at_bank", false)):
		return _skip("the tester stands at the bank's counter")
	var data := {}
	for req: Array in [["wallet_get", {"coin": "kastelkoin"}], ["wallet_bank", {"op": "bank", "serial": SERIAL, "all": true}],
			["wallet_vault", {"op": "put", "serial": SERIAL}]]:
		var from := _alerts.size()
		net.request(String(req[0]), req[1])
		if not await _wait(func() -> bool: return _alerts.size() > from):
			return _fail("%s away from the cashier was not answered" % req[0], data)
		data[req[0]] = _alerts[from]
		if String(_alerts[from]) != AWAY:
			return _fail("%s away from the cashier said \"%s\"" % [req[0], _alerts[from]], data)
	var after := await _ask()
	if after.get("carried") != state.get("carried") or after.get("coins") != state.get("coins"):
		return _fail("the refused requests changed something", {"before": state, "after": after})
	return _pass("no wallet, no top up and no vault away from a counter", data)


## The tester's own state: one KKN wallet with 2 coins, worth $50.
func _fake(at_cashier: bool, paying: bool) -> Dictionary:
	var on := {"serial": SERIAL, "coin": "kastelkoin", "name": "KastelKoin", "tag": "KKN", "worth": 50}
	return {"ok": true, "reason": "", "at_cashier": at_cashier, "at_bank": at_cashier, "price": 100, "coins": [
		{"id": "kastelkoin", "name": "KastelKoin", "tag": "KKN", "banked": 1500000},
		{"id": "harbourium", "name": "Harbourium", "tag": "HBR", "banked": 0},
		{"id": "chromecoin", "name": "ChromeCoin", "tag": "CHRM", "banked": 0}],
		"carried": [{"serial": SERIAL, "coin": "kastelkoin", "u": 2000000, "worth": 50}],
		"vaulted": [{"serial": SERIAL + 1, "coin": "harbourium", "u": 1000000, "worth": 20}],
		"paying": on if paying else {}}


func _check_pay_route() -> Dictionary:
	var part = _wallets()
	if part == null:
		return _fail("parts/crypto_wallets.gd is not loaded")
	part.test_state(_fake(false, true))
	var line := PayLine.new()
	line.show_for(40, SELLER)
	var split := GameState.pay_split(40, SELLER)
	var short := GameState.pay_split(60, SELLER)
	var data := {"funds": GameState.funds_for(SELLER), "split": split, "short": short,
		"refusal": GameState.pay_refusal(60, SELLER), "cash_only": GameState.cash_only_short(60, SELLER),
		"text": GameState.pay_split_text(40, SELLER), "line": line.text()}
	line.free()
	part.test_state(_fake(false, false))
	var cash := GameState.cash_count()
	data["funds_off"] = GameState.funds_for(SELLER)
	part.test_end()
	if int(data["funds"]) != 50 or int(split["cash"]) != 0 or int(split["card"]) != 40 or not bool(split["ok"]) \
			or bool(short["ok"]):
		return _fail("the shops do not count the wallet alone", data)
	if not String(data["refusal"]).contains("wallet short") or bool(data["cash_only"]) \
			or String(data["text"]) != "$40 KKN" or String(data["line"]) != "$40 KKN":
		return _fail("the shop texts do not name the wallet", data)
	if int(data["funds_off"]) < cash:
		return _fail("with the wallet off the shops do not count the cash", data)
	return _pass("a $50 wallet pays $40 in KKN and refuses $60; switched off, cash counts again", data)


func _check_window() -> Dictionary:
	if _police():
		return _skip("police have no wallets")
	var part = _wallets()
	if part == null:
		return _fail("parts/crypto_wallets.gd is not loaded")
	part.test_state(_fake(true, false))
	hood.ui.open(WINDOW)
	var opened := await _wait(_open.bind(WINDOW), 3.0)
	await _settle()
	var w: Node = UIManager.find_window(WINDOW)
	var data := {}
	var bad := "" if opened else "the window did not open"
	for coin: String in COINS:
		if bad == "":
			bad = _frame_problem(w, "WalletCard_" + coin, part.TINTS[coin], data)
	for control: String in ["WalletPay_%d" % SERIAL, "WalletAmount_%d" % SERIAL, "WalletBank_%d" % SERIAL,
			"WalletWithdraw_%d" % SERIAL, "WalletVault_%d" % SERIAL,
			"WalletVault_%d" % (SERIAL + 1), "WalletGet_harbourium", "WalletGet_chromecoin"]:
		if bad == "":
			bad = _shown(w, control, data)
	if bad == "" and w.find_child("WalletGet_kastelkoin", true, false) != null:
		bad = "a second KKN wallet is offered while one is carried"
	if bad == "" and w.find_child("WalletPay_%d" % (SERIAL + 1), true, false) != null:
		bad = "a wallet in the vault can pay"
	hood.ui.close(WINDOW)
	part.test_end()
	if bad != "":
		return _fail(bad, data)
	return _pass("green, blue and red cards; pay, amount, top up, blockchain, vault and get are all on the screen", data)


func _check_stash() -> Dictionary:
	var stash: Variant = Engine.get_meta(&"hood_rp_stash") if Engine.has_meta(&"hood_rp_stash") else null
	var part = _wallets()
	if stash == null or part == null:
		return _fail("views/stash_window.gd or parts/crypto_wallets.gd is not loaded")
	if _open(STASH_WINDOW):
		hood.ui.close(STASH_WINDOW)
		await _settle()
	stash._on_contents({"holder": "test", "owned": true, "level": 0, "max_level": 3, "slots": 18, "setup_slots": 18,
		"columns": 6, "price": 0, "rows": [], "open": true, "wallets": [
			{"coin": "kastelkoin", "name": "KastelKoin Wallet", "id": "hood_rp_wallet_kastelkoin", "text": "2 KKN"},
			{"coin": "harbourium", "name": "Harbourium Wallet"}, {"coin": "chromecoin", "name": "ChromeCoin Wallet"}]})
	var opened := await _wait(_open.bind(STASH_WINDOW), 3.0)
	await _settle()
	var w: Node = UIManager.find_window(STASH_WINDOW)
	var data := {}
	var bad := "" if opened else "the Stash window did not open"
	for coin: String in COINS:
		if bad == "":
			bad = _frame_problem(w, "WalletSlot_" + coin, part.TINTS[coin], data)
		if bad == "" and w.find_child("WalletSlot_" + coin, true, false).get_child_count() != 1:
			bad = "the %s slot is an empty frame" % coin
	hood.ui.close(STASH_WINDOW)
	if bad != "":
		return _fail(bad, data)
	return _pass("the stash shows a green, a blue and a red wallet slot on the screen", data)


func _check_police() -> Dictionary:
	if not _police():
		return _skip("not a police phone")
	var state := await _ask()
	if state.is_empty():
		return _fail("no wallet_state within %.0f s" % WAIT)
	if bool(state.get("ok", true)) or not (state.get("carried", []) as Array).is_empty():
		return _fail("police got a wallet state", state)
	return _pass("police are refused: %s" % state.get("reason", ""), state)


# ------------------------------------------------------------------ helpers

## "" when the named frame is on the screen with this edge colour, else what is wrong.
func _frame_problem(w: Node, node_name: String, colour: Color, data: Dictionary) -> String:
	var bad := _shown(w, node_name, data)
	if bad != "":
		return bad
	var frame := w.find_child(node_name, true, false) as PanelContainer
	var style := frame.get_theme_stylebox("panel") as StyleBoxFlat if frame != null else null
	if style == null or not style.border_color.is_equal_approx(colour) or style.border_width_left < 1:
		return "%s has no frame in its coin's colour" % node_name
	return ""


## "" when the named control is really drawn: it and every parent up to the window visible, not faded out and with a
## size, and on the screen (as selftest_interact.gd _ring_shown).
func _shown(w: Node, node_name: String, data: Dictionary) -> String:
	var control: Control = w.find_child(node_name, true, false) as Control if w != null else null
	if control == null:
		return "%s is not there" % node_name
	data[node_name] = str(control.get_global_rect())
	var n: Node = control
	while n != null:
		if n is CanvasItem and (not (n as CanvasItem).visible or (n as CanvasItem).modulate.a < 0.05):
			return "%s: %s is hidden" % [node_name, n.name]
		if n is Control and ((n as Control).size.x < 1.0 or (n as Control).size.y < 1.0):
			return "%s: %s has no size" % [node_name, n.name]
		if n == w:
			break
		n = n.get_parent()
	if not get_viewport().get_visible_rect().intersects(control.get_global_rect()):
		return "%s is off the screen at %s" % [node_name, data[node_name]]
	return ""


func _settle() -> void:
	await get_tree().create_timer(0.6).timeout   # the window's open animation


func _open(window: StringName) -> bool:
	var w = UIManager.find_window(window)
	return w != null and bool(w.is_open)


func _wallets():
	return Engine.get_meta(&"hood_rp_wallets") if Engine.has_meta(&"hood_rp_wallets") else null


func _piece(piece: String) -> Variant:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	return (views as Dictionary).get(piece) if views is Dictionary else null


func _police() -> bool:
	var phone = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return phone != null and phone.has_method(&"police_phone") and bool(phone.police_phone())


func _ask() -> Dictionary:
	await get_tree().create_timer(0.4).timeout   # the server takes one wallet_open per 0.3 s
	var from := _states.size()
	net.request("wallet_open", {})
	await _wait(func() -> bool: return _states.size() > from)
	return _states[_states.size() - 1] if _states.size() > from else {}


func _wait(done: Callable, seconds := WAIT) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		if bool(done.call()):
			return true
		await get_tree().create_timer(0.1).timeout
	return bool(done.call())


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
