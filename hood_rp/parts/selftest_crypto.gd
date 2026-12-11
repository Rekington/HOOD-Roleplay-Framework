extends Node
## Tester checks for Crypto (client parts/miners.gd, views/crypto.gd and views/banker.gd, server modules/crypto.gd),
## run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/crypto.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Every check skips while the server has `crypto` off.
##
## Checks (CHECKS, normal mode):
##   crypto_banker_entry    the Lucky 14 cashier's banker list has CRYPTO live (not coming soon); the bank clerk has
##                          no Crypto row (coins are the Lucky 14's).
##   crypto_items           the three miner items are known here, the game takes each as a printer of its size (the
##                          client patches are live), as contraband, and with a greyer tint than its printer.
##   crypto_miner_tick      crypto_info: the miner pass runs every 60 s (four times lighter than the printers' 15 s),
##                          one tick's output per size is per_hour x tick / 3600, and the pass counter moves.
##   crypto_state           crypto_open is answered: ok, the three coins with a price over their floor and a history,
##                          and none of the keys that could carry the week ahead anywhere in the message.
##   crypto_engine          crypto_selftest: the server's own checks on scratch data all pass: miner_tick,
##                          coin_output, price_bias, week_drawn_once, buy_sell_round_trip, crash_relaunch,
##                          future_never_sent.
##   crypto_trade_refused_away  a buy of 1 coin away from a Lucky 14 cashier is refused with a reason (skipped at one).
## Officer mode (OFFICER_CHECKS):
##   crypto_police_hidden   on a police phone the Lucky 14 list has no Crypto row, and crypto_open is refused.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["crypto_banker_entry", "crypto_items", "crypto_miner_tick", "crypto_state", "crypto_engine",
	"crypto_trade_refused_away", "crypto_police_hidden"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "crypto"
const WAIT := 8.0
const TICK_SECONDS := 60.0
const IDS := ["kastelkoin", "harbourium", "chromecoin"]
const SIZES := ["small", "medium", "large"]
const FUTURE_KEYS := ["week", "steps", "target", "pos", "from", "weeks"]   # modules/crypto.gd FUTURE_KEYS
const ENGINE_CHECKS := ["miner_tick", "coin_output", "price_bias", "week_drawn_once", "buy_sell_round_trip",
	"crash_relaunch", "future_never_sent"]

var hood
var net: Node
var _on := false
var _states: Array = []
var _results: Array = []
var _engine: Array = []
var _infos: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("crypto_state", func(d: Variant) -> void:
		if d is Dictionary:
			_states.append((d as Dictionary).duplicate(true)))
	net.on("crypto_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append((d as Dictionary).duplicate(true)))
	net.on("crypto_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))
	net.on("crypto_info", func(d: Variant) -> void:
		if d is Dictionary:
			_infos.append((d as Dictionary).duplicate(true)))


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
		"crypto_banker_entry":
			return _check_entry()
		"crypto_items":
			return _check_items()
		"crypto_miner_tick":
			return await _check_tick()
		"crypto_state":
			return await _check_state()
		"crypto_engine":
			return await _check_engine()
		"crypto_trade_refused_away":
			return await _check_refused_away()
		"crypto_police_hidden":
			return await _check_police()
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ checks

func _banker() -> Object:
	return Engine.get_meta(&"hood_rp_banker") if Engine.has_meta(&"hood_rp_banker") else null


func _police_phone() -> bool:
	var phone = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return phone != null and phone.has_method(&"police_phone") and bool(phone.police_phone())


func _row(kind: String, id: String) -> Dictionary:
	var banker := _banker()
	for e: Dictionary in banker.call(&"entries", kind):
		if String(e.get("id", "")) == id:
			return e
	return {}


func _check_entry() -> Dictionary:
	if _banker() == null:
		return _fail("views/banker.gd is not loaded")
	if _police_phone():
		return _skip("this is a police phone (crypto_police_hidden checks it)")
	var row := _row("lucky14", "crypto_illegal")
	var bank := _row("bank", "crypto_legal")
	var data := {"lucky14": row.get("soon", null), "bank_row": not bank.is_empty()}
	if row.is_empty() or bool(row.get("soon", false)):
		return _fail("the Lucky 14 cashier's CRYPTO row is missing or still coming soon", data)
	if not bank.is_empty():
		return _fail("the bank clerk still lists Crypto", data)
	return _pass("CRYPTO is live at the Lucky 14 cashier, the bank has no Crypto row", data)


func _check_items() -> Dictionary:
	var rows := {}
	for size: String in SIZES:
		var id := StringName("hood_rp_miner_" + size)
		var base := StringName("money_printer_" + size)
		if not ItemDB.has_item(base):
			return _skip("the game has no %s" % base)
		var item = ItemDB.get_item(id)
		if item == null:
			return _fail("ItemDB does not know %s (parts/miners.gd)" % id)
		if not MoneyPrinterCatalog.is_printer(id):
			return _fail("%s is not a printer here: patches/miners_is_printer.gd is not live" % id)
		if String(MoneyPrinterCatalog.size_of(id)) != size:
			return _fail("%s has size %s: patches/miners_size_of.gd is not live" % [id, MoneyPrinterCatalog.size_of(id)])
		if not ItemDB.is_contraband(id):
			return _fail("%s is not contraband" % id)
		var tint: Variant = item.get(&"tint")
		var base_tint: Variant = ItemDB.get_item(base).get(&"tint")
		if tint is Color and base_tint is Color and (tint as Color).s >= (base_tint as Color).s:
			return _fail("%s is no greyer than %s" % [id, base], {"tint": str(tint), "printer": str(base_tint)})
		rows[size] = {"name": String(item.display_name), "tint": str(tint)}
	return _pass("three miners known, printers of their size here, contraband, greyer than the printers", rows)


func _check_tick() -> Dictionary:
	var first := await _ask_info()
	if first.is_empty():
		return _fail("no crypto_info within %.0f s (server without modules/crypto.gd?)" % WAIT)
	var secs := float(first.get("tick_seconds", 0.0))
	if absf(secs - TICK_SECONDS) > 0.001:
		return _fail("the miner tick is %.1f s, want %.0f s" % [secs, TICK_SECONDS], first)
	var per_hour: Dictionary = first.get("per_hour", {})
	var per_tick: Dictionary = first.get("per_tick", {})
	for size: String in SIZES:
		var want := float(per_hour.get(size, -1.0)) * secs / 3600.0
		if absf(float(per_tick.get(size, -2.0)) - want) > 1e-9:
			return _fail("one %s tick is %s, want %.6f" % [size, str(per_tick.get(size)), want], first)
	var passes := int(first.get("passes", -1))
	if passes < 0:
		return _fail("no pass count", first)
	return _pass("a miner pass every %.0f s; a tick makes small %.4f, medium %.4f, large %.4f coins; %d passes, %d miners running, %d printers" % [
		secs, float(per_tick.get("small", 0.0)), float(per_tick.get("medium", 0.0)), float(per_tick.get("large", 0.0)),
		passes, int(first.get("miners", 0)), int(first.get("printers", 0))], first)


func _check_state() -> Dictionary:
	var d := await _ask_state()
	if d.is_empty():
		return _fail("no crypto_state within %.0f s" % WAIT)
	if not bool(d.get("ok", false)):
		return _fail("crypto_state refused: %s" % String(d.get("reason", "")), d)
	var found := _future_key(d)
	if found != "":
		return _fail("crypto_state carries \"%s\": the week ahead must never reach a client" % found, d)
	var ids: Array = []
	for c: Variant in d.get("coins", []):
		if not c is Dictionary:
			return _fail("a coin row is not an object", d)
		var row: Dictionary = c
		ids.append(String(row.get("id", "")))
		if float(row.get("price", 0.0)) <= float(row.get("floor", 0.0)):
			return _fail("%s trades at or under its floor" % row.get("name", "?"), d)
		if not row.get("history") is Array or (row["history"] as Array).is_empty():
			return _fail("%s has no price history" % row.get("name", "?"), d)
	if ids != IDS:
		return _fail("the coins are %s, want %s" % [ids, IDS], d)
	return _pass("three coins with prices and history, the printers are %s, nothing about the week ahead" %
		String(d.get("heat", "?")), {"day": d.get("day"), "coins": ids})


func _check_engine() -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	var since := _engine.size()
	net.request("crypto_selftest", {})
	var waited := 0.0
	while waited < WAIT and _engine.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	if _engine.size() == since:
		return _fail("no crypto_selftest_result within %.0f s" % WAIT)
	var d: Dictionary = _engine[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String(r.get("name", "")))
		if not bool(r.get("ok", false)):
			return _fail("%s: %s" % [r.get("name", "?"), r.get("detail", "")], d)
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's crypto checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_refused_away() -> Dictionary:
	var state := await _ask_state()
	if bool(state.get("at_counter", false)):
		return _skip("the tester stands at a Lucky 14 cashier")
	var r := await _trade({"id": "chromecoin", "side": "buy", "coins": 1})
	if r.is_empty():
		return _fail("no crypto_result within %.0f s" % WAIT)
	if bool(r.get("ok", true)):
		return _fail("a buy away from the cashier went through", r)
	if String(r.get("text", "")) == "":
		return _fail("refused without a reason", r)
	return _pass("refused away from the cashier: %s" % String(r["text"]), r)


func _check_police() -> Dictionary:
	if _banker() == null:
		return _fail("views/banker.gd is not loaded")
	if not _police_phone():
		return _skip("not a police phone (officer mode only)")
	var row := _row("lucky14", "crypto_illegal")
	if not row.is_empty():
		return _fail("a police phone still lists Crypto at the Lucky 14", row)
	var d := await _ask_state()
	if d.is_empty():
		return _fail("no crypto_state within %.0f s" % WAIT)
	if bool(d.get("ok", false)) or d.has("coins"):
		return _fail("crypto_open answered an officer with the coins", d)
	return _pass("no Crypto row on a police phone, and the server refuses: %s" % String(d.get("reason", "")), d)


# ------------------------------------------------------------------ helpers

func _ask_info() -> Dictionary:
	await get_tree().create_timer(1.1).timeout
	var since := _infos.size()
	net.request("crypto_info", {})
	var waited := 0.0
	while waited < WAIT and _infos.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	return _infos[since] if _infos.size() > since else {}


func _ask_state() -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	var since := _states.size()
	net.request("crypto_open", {})
	var waited := 0.0
	while waited < WAIT and _states.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	return _states[since] if _states.size() > since else {}


func _trade(req: Dictionary) -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	var since := _results.size()
	net.request("crypto_trade", req)
	var waited := 0.0
	while waited < WAIT and _results.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	return _results[since] if _results.size() > since else {}


func _future_key(value: Variant) -> String:
	if value is Dictionary:
		for key: Variant in value:
			if String(key) in FUTURE_KEYS:
				return String(key)
			var inner := _future_key(value[key])
			if inner != "":
				return inner
	elif value is Array:
		for item: Variant in value:
			var inner := _future_key(item)
			if inner != "":
				return inner
	return ""


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
