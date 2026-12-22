extends Node
## Tester checks for Crypto (client parts/miners.gd, views/crypto.gd, server modules/crypto.gd, banker_talk.gd),
## run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/crypto.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Every check skips while the server has `crypto` off.
##
## Checks (CHECKS, normal mode):
##   crypto_banker_entry    (I3, J62) the Lucky 14 cashier's talk has CRYPTO, open, on the KASTEL Network, and TRADE
##                          COINS opens the KASTEL app's exchange (action kastel_crypto); the
##                          bank clerk's talk has no crypto option (coins are the Lucky 14's).
##   crypto_items           the three miner items and their per coin ids (hood_rp_miner_large_harbourium) are known
##                          here, the game takes each as a printer of its size (the client patches are live), as
##                          contraband, and with a greyer tint than its printer.
##                          M11 (Q20): a model under a miner of each coin gets parts/miners.gd's coin stripe in that
##                          coin's colour, round its middle and a little wider than it.
##   crypto_miner_tick      crypto_info: the miner pass runs every 60 s (four times lighter than the printers' 15 s),
##                          one tick's output per size and coin is per_hour x tick / 3600, every size and coin is worth
##                          its value_per_hour at base price, at most 70 % of a printer of its size, and the pass counter
##                          is there.
##   crypto_coin_key        the coin switch is the miner's own interaction (J81): no HOOD RP key (no InputMap action
##                          hood_rp_miner_coin, no miner_coin in binds.gd ACTIONS, so C is free), parts/miners.gd
##                          switches on the game's alt_use_item, and a miner's look prompt line reads exactly
##                          "[alt_use_item] Change coin"
##                          (the look prompt draws [action] as the game's keycap).
##   crypto_devalue_key     (J42) the devalue setting: every miner id with a devalued coin
##                          (hood_rp_miner_large_harbourium_chromecoin) reads back its size, coin and devalued coin here
##                          (the same coin twice is no miner), shift + the right mouse is a devalue press and a plain one
##                          is not, and the prompt's devalue line reads exactly "Shift + [alt_use_item] Push coin down".
##   crypto_state           crypto_open is answered: ok, the three coins with a price at or over their floor (a coin
##                          nobody has mined sits at it, I1) and a history,
##                          and none of the keys that could carry the week ahead anywhere in the message.
##   crypto_engine          crypto_selftest: the server's own checks on scratch data all pass: miner_tick,
##                          miner_rates, coin_switch, coin_output, price_bias, week_drawn_once, buy_sell_round_trip,
##                          crash_relaunch, future_never_sent, and the exchange's (G2) exchange_moves_price,
##                          supply_tracking, supply_floor (I1), network_day, network_live (J27), devalue_ids,
##                          devalue_bias (J42), exchange_trickle (G2: a sell lowers every holder's value, coins out
##                          and stopped miners trickle the push and the network down).
##   crypto_network_live    (F1.4) every coin's network in crypto_state is the number of miners running on it right
##                          now (its `rigs`), a whole number, never the exchange's slow average.
##   crypto_trade_refused_away  a buy of 1 coin away from a Lucky 14 cashier is refused with a reason (skipped at one).
## Officer mode (OFFICER_CHECKS):
##   crypto_police_hidden   for police the Lucky 14 cashier's talk has no Crypto option, and crypto_open is refused.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["crypto_banker_entry", "crypto_items", "crypto_miner_tick", "crypto_coin_key", "crypto_devalue_key", "crypto_state",
	"crypto_engine", "crypto_network_live", "crypto_trade_refused_away", "crypto_police_hidden"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "crypto"
const WAIT := 8.0
const TICK_SECONDS := 60.0
const MINER_SHARE_MAX := 0.7   # modules/crypto.gd MINER_SHARE_MAX: a miner makes at most this share of a printer
const IDS := ["kastelkoin", "harbourium", "chromecoin"]
## M11: equal to parts/miners.gd COIN_TINTS (and parts/crypto_wallets.gd TINTS).
const COIN_TINTS := {"kastelkoin": Color(0.2, 0.75, 0.35), "harbourium": Color(0.2, 0.5, 0.95),
	"chromecoin": Color(0.9, 0.22, 0.2)}
const SIZES := ["small", "medium", "large"]
const COIN_LINE := "[alt_use_item] Change coin"
const DEVALUE_LINE := "Shift + [alt_use_item] Push coin down"
const FUTURE_KEYS := ["week", "steps", "target", "pos", "from", "weeks"]   # modules/crypto.gd FUTURE_KEYS
const ENGINE_CHECKS := ["miner_tick", "miner_rates", "coin_switch", "coin_output", "price_bias", "week_drawn_once",
	"buy_sell_round_trip", "crash_relaunch", "future_never_sent", "exchange_moves_price", "supply_tracking",
	"supply_floor", "network_day", "network_live", "devalue_ids", "devalue_bias", "exchange_trickle"]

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
			return await _check_entry()
		"crypto_items":
			return _check_items()
		"crypto_miner_tick":
			return await _check_tick()
		"crypto_coin_key":
			return _check_coin_key()
		"crypto_devalue_key":
			return _check_devalue_key()
		"crypto_state":
			return await _check_state()
		"crypto_engine":
			return await _check_engine()
		"crypto_network_live":
			return await _check_network_live()
		"crypto_trade_refused_away":
			return await _check_refused_away()
		"crypto_police_hidden":
			return await _check_police()
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ checks


func _police_phone() -> bool:
	var phone = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return phone != null and phone.has_method(&"police_phone") and bool(phone.police_phone())


func _check_entry() -> Dictionary:
	if _police_phone():
		return _skip("this is a police phone (crypto_police_hidden checks it)")
	var bank := await _banker_tree("bank")
	var lucky := await _banker_tree("lucky14")
	if bank.is_empty() or lucky.is_empty():
		return _fail("no banker_lines_state for the bank or the Lucky 14 (server without banker_talk.gd?)")
	var node: Dictionary = (lucky.get("nodes", {}) as Dictionary).get("rpl_crypto", {})
	var data := {"lucky14_crypto": node}
	if node.is_empty() or bool(node.get("soon", true)) or not String(node.get("line", "")).contains("KASTEL"):
		return _fail("the Lucky 14 cashier's CRYPTO talk is missing, not open, or not about the KASTEL Network", data)
	var trade: Dictionary = (lucky.get("nodes", {}) as Dictionary).get("rpl_crypto_open", {})
	data["lucky14_trade"] = trade
	if not (node.get("options", []) as Array).has("rpl_crypto_open") or String(trade.get("action", "")) != "kastel_crypto":
		return _fail("the Lucky 14 cashier's CRYPTO does not offer TRADE COINS (kastel_crypto)", data)
	for id: Variant in (bank.get("nodes", {}) as Dictionary):
		if String(id).contains("crypto"):
			return _fail("the bank clerk talks about crypto (%s)" % id, data)
	return _pass("the Lucky 14 cashier talks crypto and points to the KASTEL Network app; the bank has no crypto talk",
		data)


## A banker's tree from the server (parts/selftest_bankers.gd tree(): banker_lines -> banker_lines_state), {} if none.
func _banker_tree(kind: String) -> Dictionary:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var piece: Variant = (views as Dictionary).get("selftest_bankers") if views is Dictionary else null
	if not piece is Object or not (piece as Object).has_method(&"tree"):
		return {}
	var t: Dictionary = await (piece as Object).call(&"tree", kind)
	return t


func _check_items() -> Dictionary:
	var rows := {}
	for one: String in _miner_ids():
		var id := StringName(one)
		var size := String(one).trim_prefix("hood_rp_miner_").get_slice("_", 0)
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
		rows[one] = {"name": String(item.display_name), "tint": str(tint)}
	var bands := _check_stripes()
	if bands.has("bad"):
		return _fail("M11 coin stripe: %s" % bands["bad"], bands)
	rows["coin_stripes"] = bands
	return _pass("%d miner ids (three sizes, plain and per coin) known, printers of their size here, contraband, greyer than the printers, each coin's stripe in its colour" %
		rows.size(), rows)


## M11: a scratch model (a 0.4 x 0.3 x 1.2 box under Model) gets each coin's stripe from parts/miners.gd stripe().
func _check_stripes() -> Dictionary:
	var miners = Engine.get_meta(&"hood_rp_miners") if Engine.has_meta(&"hood_rp_miners") else null
	if miners == null or not miners.has_method(&"stripe"):
		return {"bad": "parts/miners.gd has no stripe()"}
	var out := {}
	for coin: String in IDS:
		var node := Node3D.new()
		var model := Node3D.new()
		model.name = "Model"
		node.add_child(model)
		var body := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.4, 0.3, 1.2)
		body.mesh = mesh
		body.position.y = 0.15
		model.add_child(body)
		add_child(node)
		var laid: bool = bool(miners.stripe(node, "hood_rp_miner_small_" + coin))
		var band := model.get_node_or_null(^"HoodRpCoinStripe") as MeshInstance3D
		var want: Color = COIN_TINTS[coin]
		var got: Variant = band.get_meta(&"hood_rp_coin_colour") if band != null and band.has_meta(&"hood_rp_coin_colour") else null
		var size: Vector3 = (band.mesh as BoxMesh).size if band != null and band.mesh is BoxMesh else Vector3.ZERO
		out[coin] = {"laid": laid, "colour": str(got), "size": str(size), "y": band.position.y if band != null else -1.0}
		node.queue_free()
		if not laid or band == null:
			out["bad"] = "no stripe on a %s miner" % coin
			return out
		if not got is Color or not (got as Color).is_equal_approx(want):
			out["bad"] = "the %s stripe is %s, not %s" % [coin, str(got), str(want)]
			return out
		if size.x <= 0.4 or size.z <= 1.2 or size.y <= 0.0 or size.y >= 0.3 or band.position.y <= 0.0 or band.position.y >= 0.3:
			out["bad"] = "the %s stripe is not a band round the model's middle (%s at %s)" % [coin, str(size), band.position.y]
			return out
	return out


## Every miner id: per size the plain one and one per coin.
func _miner_ids() -> Array:
	var out: Array = []
	for size: String in SIZES:
		out.append("hood_rp_miner_" + size)
		for coin: String in IDS:
			out.append("hood_rp_miner_%s_%s" % [size, coin])
			for down: String in IDS:
				if down != coin:
					out.append("hood_rp_miner_%s_%s_%s" % [size, coin, down])
	return out


func _check_tick() -> Dictionary:
	var first := await _ask_info()
	if first.is_empty():
		return _fail("no crypto_info within %.0f s (server without modules/crypto.gd?)" % WAIT)
	var secs := float(first.get("tick_seconds", 0.0))
	if absf(secs - TICK_SECONDS) > 0.001:
		return _fail("the miner tick is %.1f s, want %.0f s" % [secs, TICK_SECONDS], first)
	var per_hour: Dictionary = first.get("per_hour", {}) if first.get("per_hour") is Dictionary else {}
	var per_tick: Dictionary = first.get("per_tick", {}) if first.get("per_tick") is Dictionary else {}
	var value: Dictionary = first.get("value_per_hour", {}) if first.get("value_per_hour") is Dictionary else {}
	var printer: Dictionary = first.get("printer_per_hour", {}) if first.get("printer_per_hour") is Dictionary else {}
	for size: String in SIZES:
		if not per_hour.get(size) is Dictionary or not per_tick.get(size) is Dictionary:
			return _fail("crypto_info has no %s rates per coin (an old server?)" % size, first)
		var dollars := float(value.get(size, 0.0))
		if dollars <= 0.0:
			return _fail("a %s miner is worth nothing an hour" % size, first)
		var cash := float(printer.get(size, 0.0))
		if cash > 0.0 and dollars > cash * MINER_SHARE_MAX + 0.001:
			return _fail("a %s miner makes $%.2f an hour, over %d%% of a printer's $%.2f" % [size, dollars,
				roundi(MINER_SHARE_MAX * 100.0), cash], first)
		for coin: String in IDS:
			var hour := float((per_hour[size] as Dictionary).get(coin, -1.0))
			var want := hour * secs / 3600.0
			if hour <= 0.0 or absf(float((per_tick[size] as Dictionary).get(coin, -2.0)) - want) > 1e-9:
				return _fail("one %s tick on %s is %s, want %.6f" % [size, coin,
					str((per_tick[size] as Dictionary).get(coin)), want], first)
	var passes := int(first.get("passes", -1))
	if passes < 0:
		return _fail("no pass count", first)
	var large: Dictionary = per_hour["large"]
	return _pass("a miner pass every %.0f s; an hour at base prices: small $%d, medium $%d, large $%d; a large miner makes %.2f KKN, %.2f HBR or %.2f CHRM an hour; %d passes, %d miners running, %d printers" % [
		secs, roundi(float(value.get("small", 0.0))), roundi(float(value.get("medium", 0.0))),
		roundi(float(value.get("large", 0.0))), float(large.get("kastelkoin", 0.0)), float(large.get("harbourium", 0.0)),
		float(large.get("chromecoin", 0.0)), passes, int(first.get("miners", 0)), int(first.get("printers", 0))], first)


func _check_coin_key() -> Dictionary:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds == null:
		return _fail("parts/binds.gd is not loaded")
	var ids: Array = []
	for row: Array in (binds.get_script() as Script).get_script_constant_map().get("ACTIONS", []):
		ids.append(String(row[0]))
	var data := {"bind_ids": ids, "old_action": InputMap.has_action(&"hood_rp_miner_coin")}
	if ids.has("miner_coin") or InputMap.has_action(&"hood_rp_miner_coin"):
		return _fail("the old coin key (miner_coin, C) is still a HOOD RP key", data)
	var miners = Engine.get_meta(&"hood_rp_miners") if Engine.has_meta(&"hood_rp_miners") else null
	if miners == null:
		return _fail("parts/miners.gd is not loaded", data)
	var action := String((miners.get_script() as Script).get_script_constant_map().get("ACTION", ""))
	data["action"] = action
	if action != "alt_use_item" or not InputMap.has_action(StringName(action)):
		return _fail("the coin switch is on %s, not the game's alt_use_item" % action, data)
	var line := String(miners.switch_line())
	data["line"] = line
	if line != COIN_LINE:
		return _fail("the miner prompt line reads \"%s\"" % line, data)
	if InputHints.split_keys("Hold  " + line).size() != 3:
		return _fail("the look prompt does not split the line into text, keycap, text", data)
	var key_text := String(GameConfig.format_event(GameConfig.action_event(action)))
	return _pass("coin switch on the miner's own interaction (%s); C is free; the miner prompt says: %s" % [key_text,
		line.replace("[alt_use_item]", "[%s]" % key_text)], data)


## J42: the devalue setting on this client (see the header).
func _check_devalue_key() -> Dictionary:
	var miners = Engine.get_meta(&"hood_rp_miners") if Engine.has_meta(&"hood_rp_miners") else null
	if miners == null or not miners.has_method(&"devalue_line"):
		return _fail("parts/miners.gd has no devalue setting (devalue_line)")
	var data := {}
	for size: String in SIZES:
		for coin: String in IDS:
			for down: String in IDS:
				var id := "hood_rp_miner_%s_%s_%s" % [size, coin, down]
				var got := [String(miners.size_of(id)), String(miners.coin_in_id(id)), String(miners.devalue_in_id(id))]
				var want: Array = ["", "", ""] if down == coin else [size, coin, down]
				if got != want:
					return _fail("%s reads %s, want %s" % [id, str(got), str(want)])
	if String(miners.devalue_in_id("hood_rp_miner_large_harbourium")) != "":
		return _fail("a miner with no devalue reads one")
	var shift := InputEventMouseButton.new()
	shift.button_index = MOUSE_BUTTON_RIGHT
	shift.pressed = true
	shift.shift_pressed = true
	var plain := InputEventMouseButton.new()
	plain.button_index = MOUSE_BUTTON_RIGHT
	plain.pressed = true
	if not bool(miners.devalue_press(shift)) or bool(miners.devalue_press(plain)):
		return _fail("shift + right mouse is not the devalue press, or a plain right mouse is")
	var line := String(miners.devalue_line())
	data["line"] = line
	if line != DEVALUE_LINE:
		return _fail("the devalue prompt line reads \"%s\"" % line, data)
	return _pass("ids with a devalued coin read back; shift + right mouse sets it; prompt: %s" % line, data)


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
		# at the floor is fine (I1: a coin nobody has mined sits there), under it is not
		if float(row.get("price", 0.0)) < float(row.get("floor", 0.0)):
			return _fail("%s trades under its floor" % row.get("name", "?"), d)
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


## F1.4: the network players see is the number of miners running, no more and no less.
func _check_network_live() -> Dictionary:
	var info := await _ask_info()
	if info.is_empty():
		return _fail("no crypto_info within %.0f s" % WAIT)
	var d := await _ask_state()
	if d.is_empty() or not bool(d.get("ok", false)):
		return _skip("no crypto_state here (%s)" % String(d.get("reason", "no answer")))
	var by_coin: Dictionary = info.get("miners_by_coin", {}) if info.get("miners_by_coin") is Dictionary else {}
	var rows := {}
	for c: Variant in d.get("coins", []):
		if not c is Dictionary:
			continue
		var row: Dictionary = c
		var id := String(row.get("id", ""))
		if not row.has("rigs"):
			return _fail("crypto_state has no rigs for %s (an old server?)" % id, d)
		var rigs := int(row.get("rigs", 0))
		var shown := float(row.get("network", 0.0))
		rows[id] = {"network": shown, "rigs": rigs, "info": int(by_coin.get(id, 0))}
		if shown != float(rigs):
			return _fail("%s shows a network of %.1f with %d rigs running on it" % [id, shown, rigs], rows)
	return _pass("every coin's network is its running rigs: %s (at the last miner pass %d)" % [str(rows),
		int(info.get("miners", 0))], rows)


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
	if not _police_phone():
		return _skip("not a police phone (officer mode only)")
	var lucky := await _banker_tree("lucky14")
	if lucky.is_empty():
		return _fail("no banker_lines_state for the Lucky 14")
	if (lucky.get("nodes", {}) as Dictionary).has("rpl_crypto"):
		return _fail("the Lucky 14 cashier still offers police the Crypto talk", lucky.get("root", []))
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
