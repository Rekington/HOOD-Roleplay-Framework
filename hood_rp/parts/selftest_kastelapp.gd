extends Node
## Tester checks for the KASTEL Network app (G1) and the crypto exchange (G2): client views/darkweb.gd (the Dark web
## app downstairs), views/phone_layout.gd (set_app_label, the "kastel" look), views/stash_window.gd; server
## modules/underground.gd (stash_open {app}), modules/crypto.gd (crypto_quote, the exchange), run by
## parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/kastel_network.md, docs/crypto.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). The downstairs checks need tools/tester/run_tester.py (the steps underground_in and underground_out
## write rp_admin/underground_test.json so the server counts the tester as downstairs); without it they skip.
##
## Checks (CHECKS, normal mode):
##   kastelapp_unlock     (J25) the unlock, server modules/kastel_network.gd: the tester is made a stranger again
##                        (kastel_test {op: "forget"}, tester only); placed downstairs the app stays the Dark web, the
##                        server refuses crypto_quote and kastel_stocks_open with the "talk to the cashier" line and
##                        the app stash is refused; then kastel_test {op: "visit"} (the tester's stand-in for the
##                        cashier's talk, allowed only downstairs and only for the test: account named in
##                        rp_admin/underground_test.json or gear_test.json) unlocks it: kastel_access {unlocked,
##                        first}, the app turns KASTEL Network and a quote is no longer refused for the unlock. Every
##                        later downstairs check unlocks the same way (_down), so the tester is never left locked.
##   kastelapp_swap       up top the app is the Dark web (label, no Kastel rows); downstairs it turns KASTEL Network
##                        (icon label, the phone's "kastel" look and no second KASTEL NETWORK strip over it, the
##                        drilldowns: Illegal banking, Crypto and Stocks
##                        while their features are on, no Licences since J35); back up it is the Dark web again.
##   kastelapp_stash      downstairs, stash_open {app: true} opens the stash without a cashier; up top the same
##                        request is refused (closed, away), and a stash opened downstairs closes on the way out.
##   kastelapp_exchange   downstairs, ChromeCoin (I1: a buy comes out of the exchange's book, the coins sold to it;
##                        the supply moves only with mining): a buy of one coin over the book is refused for the book
##                        ("holds"), whatever the tester's cash; with coins in the wallet, sell 1 then buy it back;
##                        else with coins in the book, buy 1 then SELL ALL. Each leg: the quote moves the price the
##                        right way (its change), fills between before and after, keeps the supply and moves the book
##                        by the coins; the confirmed trade does the same in the state (pressure). A buy the cash
##                        can't cover is noted in the detail, never a skip or a fail (I1c). (The server's own
##                        exchange_moves_price, supply_tracking, supply_floor and network_day run in crypto_engine.)
##   kastelapp_views      (I1) downstairs, through the app's hooks (drawn, open_kastel, type_amount): the crypto
##                        screen opens with the wallet heading pinned on top and no wallet row, a Recent transactions
##                        row that opens; ChromeCoin's Price, Last days and Supply rows open their screens (a day by
##                        day list; a "what moved it" news section and the off the floor row; supply, the exchange's
##                        coins, off the floor), a Buy row; the amount screen has its box and keeps typed digits only
##                        ("12a3" -> 123, empty = nothing); the stocks screen has your shares pinned on top and the
##                        three companies opening; a company's Price, Last days and Buy open. Back up top: no KASTEL
##                        screen left.
##   kastelapp_supply_network  (G2, J42) downstairs, the crypto screen's row for every coin names its circulating supply
##                        (the wallets) and its network in rigs, both as crypto_state has them; ChromeCoin's Supply
##                        screen has In circulation, Network and Pushed down (the rigs set to devalue it) rows whose
##                        chips match the state.
##   kastelapp_stocks     (I1) the illegal market: downstairs kastel_stocks_open has Lenny's Greatest Hits, Harbour
##                        Boys Security and Gaul Suedman's Firm with trading open; with the cash, buy 1 Harbour Boys
##                        share and sell all of it (the holding follows); up top a trade is refused.
##   kastelapp_stocks_engine  kastel_stocks_selftest: the server's checks on scratch markets all pass (week drawn
##                        once, bankruptcy and bailout, warned first, round trip, nothing ahead sent, the companies,
##                        and J63's orders: ks_stop_loss_fill, ks_take_profit_fill, ks_short_round_trip,
##                        ks_short_bounded, ks_orders_checked, ks_orders_on_bankruptcy, ks_trade_moves_price).
##   kastelapp_stocks_orders  (J63) downstairs: orders without a position refused; with the cash, short 1 Harbour Boys
##                        share (the state shows it and a forced cover price over the price), a stop under the price
##                        refused, a stop over and a take under accepted and shown; the company page has Cover and
##                        Orders rows that open; cover all leaves no position. Up top an orders request is refused.
## Officer mode (OFFICER_CHECKS):
##   kastelapp_police     a police phone never turns KASTEL (downstairs too, when the tester can be placed): no
##                        Kastel rows, no "kastel" look, no KASTEL label; the server refuses crypto_quote, the
##                        illegal stock market (kastel_stocks_open: no companies) and the app's stash_open.
##   kastelapp_shutout_engine  (J34) kastel_shutout_selftest, the server's checks on scratch gangs: marked is refused,
##                        exactly 7 days, only that gang's members, the time left in words, the same after a save and
##                        a load, open again by itself at the end.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["kastelapp_unlock", "kastelapp_swap", "kastelapp_stash", "kastelapp_exchange", "kastelapp_views",
	"kastelapp_supply_network", "kastelapp_stocks",
	"kastelapp_stocks_engine", "kastelapp_stocks_orders", "kastelapp_police",
	"kastelapp_shutout_engine"]
const SHUTOUT_CHECKS := ["shutout_marked", "shutout_week", "shutout_only_them", "shutout_told", "shutout_restart",
	"shutout_ends", "shutout_joiner", "shutout_leaver", "shutout_disband", "shutout_character"]
const KS_ORDER_CHECKS := ["ks_stop_loss_fill", "ks_take_profit_fill", "ks_short_round_trip", "ks_short_bounded",
	"ks_orders_checked", "ks_orders_on_bankruptcy", "ks_trade_moves_price"]
const COMPANY := "harbourboys"   # the cheapest illegal share (modules/kastel_stocks.gd)
const COMPANIES := ["lennys", "harbourboys", "suedman"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 10.0
const PLACE_WAIT := 30.0
const UNIT := 1000000
const APP_ID := "hood_rp_darkweb"
const LABEL_KASTEL := "KASTEL Network"
const LABEL_DARK := "Dark web"
const COIN := "chromecoin"
const LOCKED_WORD := "cashier"   # modules/kastel_network.gd LOCKED: "... Talk to the cashier at the Lucky 14 first."
const MAX_COINS := 1000   # modules/crypto.gd MAX_TRADE: a buy over it is refused for that, not the book

var hood
var net: Node
var _on := false
var _states: Array = []      # every underground_state
var _stash: Array = []       # every stash_contents
var _crypto: Array = []      # every crypto_state
var _quotes: Array = []      # every crypto_quote
var _results: Array = []     # every crypto_result
var _ks: Array = []          # every kastel_stocks_state
var _ks_results: Array = []  # every kastel_stocks_result
var _ks_engine: Array = []   # every kastel_stocks_selftest_result
var _access: Array = []      # every kastel_access (J25)
var _shutout: Array = []     # every kastel_shutout_selftest_result (J34)


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("underground_state", func(d: Variant) -> void: _states.append(d))
	net.on("kastel_access", func(d: Variant) -> void:
		if d is Dictionary:
			_access.append((d as Dictionary).duplicate(true)))
	net.on("kastel_shutout_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_shutout.append((d as Dictionary).duplicate(true)))
	net.on("stash_contents", func(d: Variant) -> void: _stash.append(d))
	net.on("crypto_state", func(d: Variant) -> void:
		if d is Dictionary:
			_crypto.append((d as Dictionary).duplicate(true)))
	net.on("crypto_quote", func(d: Variant) -> void:
		if d is Dictionary:
			_quotes.append((d as Dictionary).duplicate(true)))
	net.on("crypto_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append((d as Dictionary).duplicate(true)))
	net.on("kastel_stocks_state", func(d: Variant) -> void:
		if d is Dictionary:
			_ks.append((d as Dictionary).duplicate(true)))
	net.on("kastel_stocks_result", func(d: Variant) -> void:
		if d is Dictionary:
			_ks_results.append((d as Dictionary).duplicate(true)))
	net.on("kastel_stocks_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_ks_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if not net.feature_on("underground"):
		return _skip("the server has underground off (no downstairs, no KASTEL Network)")
	match check:
		"kastelapp_unlock":
			return await _check_unlock()
		"kastelapp_swap":
			return await _check_swap()
		"kastelapp_stash":
			return await _check_stash()
		"kastelapp_exchange":
			return await _check_exchange()
		"kastelapp_views":
			return await _check_views()
		"kastelapp_supply_network":
			return await _check_supply_network()
		"kastelapp_stocks":
			return await _check_stocks()
		"kastelapp_stocks_engine":
			return await _check_stocks_engine()
		"kastelapp_shutout_engine":
			return await _check_shutout_engine()
		"kastelapp_stocks_orders":
			return await _check_stocks_orders()
		"kastelapp_police":
			return await _check_police()
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ checks

## J25: locked until the cashier, then unlocked by the tester's visit (see the header).
func _check_unlock() -> Dictionary:
	var app: Object = _app()
	if app == null:
		return _fail("views/darkweb.gd is not loaded (no hood_rp_darkweb meta)")
	if _police_phone():
		return _skip("a police phone has no KASTEL Network (officer mode checks kastelapp_police)")
	if not net.feature_on("crypto") or not net.feature_on("stocks"):
		return _skip("the server has crypto or stocks off (the refusals checked here are theirs)")
	if not await _down(false):
		return _skip("needs run_tester.py to place the tester downstairs")
	var data := {}
	_access.clear()
	net.request("kastel_test", {"op": "forget"})
	await _wait(func() -> bool: return not _access.is_empty())
	data["forget"] = _access[-1] if not _access.is_empty() else {}
	if not _access_is(data["forget"], false):
		await _up()
		return _fail("kastel_test forget did not lock the tester (rp_admin/underground_test.json must name this account)",
			data)
	await get_tree().create_timer(1.0).timeout
	data["locked_kastel"] = bool(app.call(&"kastel"))
	data["locked_unlocked"] = bool(app.call(&"unlocked"))
	data["locked_quote"] = await _quote("buy", 1)
	var ks: Dictionary = await _ks_state()
	data["locked_stocks"] = ks
	await get_tree().create_timer(0.5).timeout
	_stash.clear()
	net.request("stash_open", {"app": true})
	await _wait(func() -> bool: return not _stash.is_empty())
	data["locked_stash"] = _stash[-1] if not _stash.is_empty() else {}
	var unlocked: bool = await _visit()
	data["visit"] = _access[-1] if not _access.is_empty() else {}
	await _wait(func() -> bool: return bool(app.call(&"kastel")), 5.0)
	data["open_kastel"] = bool(app.call(&"kastel"))
	data["open_quote"] = await _quote("buy", 1)
	await _up()
	if bool(data["locked_kastel"]) or bool(data["locked_unlocked"]):
		return _fail("downstairs and locked, the app still turned KASTEL Network", data)
	if bool((data["locked_quote"] as Dictionary).get("ok", false)) \
			or not String((data["locked_quote"] as Dictionary).get("why", "")).contains(LOCKED_WORD):
		return _fail("locked, crypto_quote was not refused with the talk to the cashier line", data)
	if ks.is_empty() or bool(ks.get("ok", false)) or not String(ks.get("reason", "")).contains(LOCKED_WORD):
		return _fail("locked, the illegal stock market was not refused with the talk to the cashier line", data)
	if not _closed(data["locked_stash"]):
		return _fail("locked, the app opened the stash", data)
	if not unlocked or not bool((data["visit"] as Dictionary).get("first", false)):
		return _fail("kastel_test visit did not unlock the tester for the first time", data)
	if not bool(data["open_kastel"]):
		return _fail("unlocked downstairs, the app did not turn KASTEL Network", data)
	if String((data["open_quote"] as Dictionary).get("why", "")).contains(LOCKED_WORD):
		return _fail("unlocked, crypto_quote is still refused for the unlock", data)
	return _pass("locked: Dark web downstairs, quote, illegal stocks and app stash refused; after the visit: unlocked, "
		+ "KASTEL Network", data)


func _access_is(row: Variant, want: bool) -> bool:
	return row is Dictionary and not (row as Dictionary).has("refused") \
		and bool((row as Dictionary).get("unlocked", not want)) == want


## The tester's stand-in for the cashier's talk (downstairs only): true once the server says unlocked.
func _visit() -> bool:
	_access.clear()
	net.request("kastel_test", {"op": "visit"})
	await _wait(func() -> bool: return not _access.is_empty())
	return not _access.is_empty() and _access_is(_access[-1], true)


func _check_swap() -> Dictionary:
	var app: Object = _app()
	if app == null:
		return _fail("views/darkweb.gd is not loaded (no hood_rp_darkweb meta)")
	if _police_phone():
		return _skip("a police phone has no Dark web (officer mode checks kastelapp_police)")
	var data := {"up_kastel": bool(app.call(&"kastel")), "up_label": _label_now()}
	if bool(data["up_kastel"]):
		return _fail("the app is KASTEL Network before the tester went downstairs", data)
	if not await _down():
		return _skip("needs run_tester.py to place the tester downstairs", data)
	await _wait(func() -> bool: return bool(app.call(&"kastel")), 5.0)
	data["down_kastel"] = bool(app.call(&"kastel"))
	data["down_label"] = _label_now()
	data["down_rows"] = app.call(&"kastel_rows")
	data["down_look"] = _look()
	var under = Engine.get_meta(&"hood_rp_underground") if Engine.has_meta(&"hood_rp_underground") else null
	data["down_second_banner"] = under != null and under.has_method(&"banner_wanted") and bool(under.banner_wanted())
	await _up()
	await _wait(func() -> bool: return not bool(app.call(&"kastel")), 5.0)
	data["back_kastel"] = bool(app.call(&"kastel"))
	data["back_label"] = _label_now()
	data["back_look"] = _look()
	if not bool(data["down_kastel"]):
		return _fail("downstairs the app did not turn into KASTEL Network", data)
	if String(data["down_label"]) != LABEL_KASTEL.to_upper():
		return _fail("downstairs the app's name on the phone is not %s" % LABEL_KASTEL.to_upper(), data)
	if String(data["down_look"]) != "kastel":
		return _fail("downstairs the phone did not take the kastel look", data)
	if bool(data["down_second_banner"]):
		return _fail("downstairs the KASTEL NETWORK strip shows on top of the red header (a double header)", data)
	var want: Array = []
	for pair: Array in [["bank", "underground"], ["crypto", "crypto"], ["stocks", "stocks"]]:
		if net.feature_on(String(pair[1])):
			want.append(pair[0])
	if data["down_rows"] != want:
		return _fail("the KASTEL front page rows are %s, want %s" % [data["down_rows"], want], data)
	if bool(data["back_kastel"]) or String(data["back_label"]) != LABEL_DARK.to_upper() or String(data["back_look"]) == "kastel":
		return _fail("back up top the app did not turn back into the Dark web", data)
	return _pass("Dark web up top, KASTEL Network downstairs (label, look, rows %s), Dark web again on the way out" %
		[want], data)


func _check_stash() -> Dictionary:
	_stash.clear()
	net.request("stash_open", {"app": true})
	if not await _wait(func() -> bool: return not _stash.is_empty()):
		return _fail("no stash_contents within %d s for an app open up top" % int(WAIT))
	var data := {"up": _stash[-1]}
	if not _closed_away(_stash[-1]):
		return _fail("the app opened the stash up top", data)
	if not await _down():
		return _skip("needs run_tester.py to place the tester downstairs (up top refused)", data)
	await get_tree().create_timer(0.5).timeout   # past the stash's request gap
	_stash.clear()
	net.request("stash_open", {"app": true})
	await _wait(func() -> bool: return not _stash.is_empty())
	data["down"] = _stash[-1] if not _stash.is_empty() else {}
	_stash.clear()
	await _up()
	await _wait(func() -> bool: return not _stash.is_empty(), 5.0)
	data["left"] = _stash[-1] if not _stash.is_empty() else {}
	var down: Variant = data["down"]
	if not down is Dictionary or bool((down as Dictionary).get("closed", false)) or not (down as Dictionary).has("rows"):
		return _fail("downstairs the app did not open the stash", data)
	if not _closed(data["left"]):
		return _fail("the stash opened from the app stayed open after the tester left the Lucky 14", data)
	return _pass("stash from the app: refused up top, open downstairs without a cashier (%d rows), closed on the way out"
		% ((down as Dictionary)["rows"] as Array).size(), data)


func _check_exchange() -> Dictionary:
	if not net.feature_on("crypto"):
		return _skip("the server has crypto off")
	if not await _down():
		return _skip("needs run_tester.py to place the tester downstairs")
	var data := {}
	var out: Dictionary = await _exchange(data)
	await _up()
	return out


## I1: a buy comes out of the exchange's book (coins sold to it), the supply (every coin in existence) never moves
## with a trade, only with mining. So: an empty book refuses a buy; with coins in the book, buy 1 then sell it back;
## with an empty book and coins in the tester's wallet, sell 1 then buy it back. Prices are in cents and 1 coin on a
## cheap coin moves it under a cent, so each move is judged by the quote's change and the state's pressure (the
## exchange's push - 1), the shown price only "not the wrong way".
func _exchange(data: Dictionary) -> Dictionary:
	var before: Dictionary = await _coin_state()
	data["before"] = before
	if before.is_empty():
		return _fail("no crypto_state with %s within %d s" % [COIN, int(WAIT)], data)
	if int(before.get("supply", 0)) <= 0 and float(before.get("price", 0.0)) > float(before.get("floor", 0.0)) + 0.001:
		return _fail("nothing mined, yet %s is over its floor" % COIN, data)
	var book := int(before.get("book", 0))
	var held := int(before.get("held", 0))
	var notes := PackedStringArray()
	# I1c: never hangs on the tester's cash. A buy of one coin more than the exchange holds is refused for the book
	# whatever the pockets hold (the book is checked first); then the trade legs that need no cash run, and a buy
	# that the cash can't cover is noted, not failed.
	var over := floori(float(book) / float(UNIT)) + 1
	if over <= MAX_COINS:
		var q0: Dictionary = await _quote("buy", over)
		data["quote_over_book"] = q0
		if q0.is_empty():
			return _fail("no crypto_quote within %d s" % int(WAIT), data)
		if bool(q0.get("ok", false)) or not String(q0.get("why", "")).contains("holds"):
			return _fail("the exchange holds %s, yet a buy of %d was not refused for it" % [str(book), over], data)
		notes.append("a buy of %d over a book of %s refused" % [over, _coin_text(book)])
	if held >= UNIT:
		await get_tree().create_timer(0.5).timeout
		var sold: Dictionary = await _leg("sell", 1, before, data, "sell1")
		if sold.has("fail"):
			return sold["fail"]
		notes.append("sold 1: pressure %s -> %s, book +1, supply kept" % [before.get("pressure"),
			(sold["state"] as Dictionary).get("pressure")])
		await get_tree().create_timer(0.5).timeout
		var back: Dictionary = await _leg("buy", 1, sold["state"], data, "buyback")
		if back.has("fail"):
			return back["fail"]
		if back.has("cash"):
			notes.append("buy back not tried: %s" % String(back["cash"]).left(50))
		else:
			notes.append("bought it back: -> %s" % (back["state"] as Dictionary).get("pressure"))
		return _pass("; ".join(notes), data)
	if book >= UNIT:
		await get_tree().create_timer(0.5).timeout
		var bought: Dictionary = await _leg("buy", 1, before, data, "buy1")
		if bought.has("fail"):
			return bought["fail"]
		if bought.has("cash"):
			notes.append("buy 1 not tried (%s) and nothing held to sell" % String(bought["cash"]).left(50))
			return _pass("; ".join(notes), data)
		notes.append("bought 1: pressure %s -> %s, book -1" % [before.get("pressure"),
			(bought["state"] as Dictionary).get("pressure")])
		await get_tree().create_timer(0.5).timeout
		var sold_all: Dictionary = await _leg("sell", 0, bought["state"], data, "sellall")
		if sold_all.has("fail"):
			return sold_all["fail"]
		notes.append("sold all: -> %s" % (sold_all["state"] as Dictionary).get("pressure"))
		return _pass("; ".join(notes), data)
	notes.append("nothing held and nothing at the exchange: the trade legs wait for mined coins")
	return _pass("; ".join(notes), data)


func _coin_text(u: int) -> String:
	return str(floori(float(u) / float(UNIT))) if u % UNIT == 0 else "%.6f" % (float(u) / float(UNIT))


## One trade from a quote, then the state after: {state}, {cash: why} (a buy the tester's cash can't cover: nothing
## sent) or {fail: the check's result}.
func _leg(side: String, coins: int, was: Dictionary, data: Dictionary, key: String) -> Dictionary:
	var buy := side == "buy"
	var q: Dictionary = await _quote(side, coins)
	data["quote_" + key] = q
	if q.is_empty():
		return {"fail": _fail("no crypto_quote within %d s" % int(WAIT), data)}
	if not bool(q.get("ok", false)):
		if String(q.get("why", "")).contains("costs"):
			return {"cash": String(q.get("why", ""))}
		return {"fail": _fail("downstairs a %s quote was refused: %s" % [side, q.get("why")], data)}
	var moved := int(q.get("u", 0))
	var wrong_way: bool = (float(q["change"]) <= 0.0 or float(q["after"]) < float(q["price"])) if buy \
		else (float(q["change"]) >= 0.0 or float(q["after"]) > float(q["price"]))
	if wrong_way:
		return {"fail": _fail("selling did not short the price" if not buy else "a buy quote does not raise the price",
			data)}
	if int(q["supply_after"]) != int(q["supply"]) \
			or int(q["book_after"]) != int(q["book"]) + (-moved if buy else moved):
		return {"fail": _fail("the %s quote moves the supply, or the book by other than the coins traded" % side, data)}
	var lo := minf(float(q["price"]), float(q["after"])) - 0.0001
	var hi := maxf(float(q["price"]), float(q["after"])) + 0.0001
	if float(q["fill"]) < lo or float(q["fill"]) > hi:
		return {"fail": _fail("the quoted fill is not between the price before and after", data)}
	_results.clear()
	net.request("crypto_trade", {"id": COIN, "side": side, "coins": coins, "fill": q["fill"]})
	await _wait(func() -> bool: return not _results.is_empty())
	data[key] = _results[-1] if not _results.is_empty() else {}
	if not bool((data[key] as Dictionary).get("ok", false)):
		return {"fail": _fail("the confirmed %s was refused: %s" % [side,
			(data[key] as Dictionary).get("text", "no answer")], data)}
	var now: Dictionary = await _coin_state()
	data["after_" + key] = now
	if int(now.get("supply", -1)) != int(was.get("supply", 0)):
		return {"fail": _fail("a %s moved the supply from %s to %s (only mining may)" % [side, was.get("supply"),
			now.get("supply")], data)}
	if int(now.get("book", -1)) != int(was.get("book", 0)) + (-moved if buy else moved):
		return {"fail": _fail("after the %s the book is %s, was %s" % [side, now.get("book"), was.get("book")], data)}
	var p0 := float(was.get("pressure", 0.0))
	var p1 := float(now.get("pressure", 0.0))
	var bad: bool = (p1 <= p0 or float(now.get("price", 0.0)) < float(was.get("price", 0.0))) if buy \
		else (p1 >= p0 or float(now.get("price", 0.0)) > float(was.get("price", 0.0)))
	if bad:
		return {"fail": _fail("a %s did not move the coin %s (price %s -> %s, pressure %s -> %s)" % [side,
			"up" if buy else "down", was.get("price"), now.get("price"), p0, p1], data)}
	return {"state": now}


## I1 screens, through the app's own hooks (drawn(): what the screen shows, rows with whether a tap opens anything).
func _check_views() -> Dictionary:
	var app: Object = _app()
	if app == null:
		return _fail("views/darkweb.gd is not loaded (no hood_rp_darkweb meta)")
	if _police_phone():
		return _skip("a police phone has no KASTEL Network (officer mode checks kastelapp_police)")
	if not net.feature_on("crypto") or not net.feature_on("stocks"):
		return _skip("needs crypto and stocks on")
	if not await _down():
		return _skip("needs run_tester.py to place the tester downstairs")
	await _wait(func() -> bool: return bool(app.call(&"kastel")), 5.0)
	var data := {}
	var out: Dictionary = await _views(app, data)
	await _up()
	await _wait(func() -> bool: return not bool(app.call(&"kastel")), 5.0)
	data["back_view"] = String(app.call(&"view"))
	if out.is_empty() and ["crypto", "coin", "stocks", "company", "amount"].has(data["back_view"]):
		return _fail("back up top the app still shows a KASTEL screen (%s)" % data["back_view"], data)
	return out if not out.is_empty() else _pass(("wallet pinned on top (no wallet row), Recent transactions; a coin's " +
		"Price, Last days, Supply open their details; the amount box takes typed digits only; the illegal market's " +
		"three companies, shares pinned on top, Price and Last days open"), data)


## G2, J42: circulating supply and network per coin on the crypto screen, and the Supply screen's rows (see the header).
func _check_supply_network() -> Dictionary:
	var app: Object = _app()
	if app == null:
		return _fail("views/darkweb.gd is not loaded (no hood_rp_darkweb meta)")
	if _police_phone():
		return _skip("a police phone has no KASTEL Network (officer mode checks kastelapp_police)")
	if not net.feature_on("crypto"):
		return _skip("needs crypto on")
	if not await _down():
		return _skip("needs run_tester.py to place the tester downstairs")
	await _wait(func() -> bool: return bool(app.call(&"kastel")), 5.0)
	var data := {}
	var out: Dictionary = await _supply_network(app, data)
	await _up()
	return out if not out.is_empty() else _pass("every coin row shows its circulating supply and network; Supply shows In circulation, Network and Pushed down", data)


func _supply_network(app: Object, data: Dictionary) -> Dictionary:
	var state := await _coin_state()
	var coins: Array = []
	var last: Dictionary = _crypto[-1] if not _crypto.is_empty() and _crypto[-1] is Dictionary else {}
	for c: Variant in last.get("coins", []):
		if c is Dictionary:
			coins.append(c)
	data["state_coin"] = state
	if coins.is_empty():
		return _fail("no crypto_state with coins", data)
	app.call(&"open_kastel", "crypto")
	if not await _wait(func() -> bool: return _has_section(app.call(&"drawn"), "COINS")):
		data["crypto"] = app.call(&"drawn")
		return _fail("the crypto screen never drew its coins", data)
	await get_tree().create_timer(0.5).timeout
	var crypto: Array = app.call(&"drawn")
	data["crypto"] = crypto
	for c: Dictionary in coins:
		var row := _row(crypto, "%s %s" % [String(c.get("name", "")), String(c.get("tag", ""))])
		var sub := String(row.get("sub", ""))
		if row.is_empty() or not sub.contains("circulating") or not sub.contains("network"):
			return _fail("%s's row does not show circulating supply and network (%s)" % [c.get("name", "?"), sub], data)
		var wallets := String(app.call(&"_coins", int(c.get("wallets", 0))))
		if not sub.contains(" %s circulating" % wallets):
			return _fail("%s's row shows \"%s\", the state has %s in wallets" % [c.get("name", "?"), sub, wallets], data)
	app.call(&"open_kastel", "coin", COIN)
	app.call(&"open_kastel", "supply", "", "", "coin")
	var supply: Array = app.call(&"drawn")
	data["supply"] = supply
	for title: String in ["In circulation", "Network", "Pushed down"]:
		if _row(supply, title).is_empty():
			return _fail("Supply has no %s row" % title, data)
	if String(_row(supply, "Pushed down").get("chip", "")) != str(int(state.get("devaluing", 0))):
		return _fail("Pushed down shows %s, the state has %d" % [_row(supply, "Pushed down").get("chip", ""),
			int(state.get("devaluing", 0))], data)
	return {}


## {} when every screen is right, else the failing result.
func _views(app: Object, data: Dictionary) -> Dictionary:
	app.call(&"open_kastel", "crypto")
	if not await _wait(func() -> bool: return _has_section(app.call(&"drawn"), "COINS ON THE BLOCKCHAIN")):
		data["crypto"] = app.call(&"drawn")
		return _fail("the crypto screen never drew the wallet heading", data)
	var crypto: Array = app.call(&"drawn")
	data["crypto"] = crypto
	if not crypto[0] is Dictionary or String((crypto[0] as Dictionary).get("section", "")) != "COINS ON THE BLOCKCHAIN":
		return _fail("the wallet is not pinned at the top of the crypto screen", data)
	if not _row(crypto, "Your wallet").is_empty():
		return _fail("the wallet is still a row in the menu", data)
	if not bool(_row(crypto, "Recent transactions").get("open", false)):
		return _fail("no Recent transactions row that opens", data)
	app.call(&"open_kastel", "coin", COIN)
	var coin: Array = app.call(&"drawn")
	data["coin"] = coin
	for title: String in ["Price", "Last days", "Supply"]:
		if not bool(_row(coin, title).get("open", false)):
			return _fail("the coin's %s row opens nothing" % title, data)
	if _row_starting(coin, "Buy ").is_empty():
		return _fail("no Buy row on the coin page", data)
	app.call(&"open_kastel", "days", "", "", "coin")
	data["days"] = app.call(&"drawn")
	if String(app.call(&"view")) != "days" or (data["days"] as Array).is_empty():
		return _fail("Last days opened no day by day list", data)
	app.call(&"open_kastel", "price", "", "", "coin")
	data["price"] = app.call(&"drawn")
	if not _has_section(data["price"], "WHAT MOVED IT") or _row(data["price"], "Off the floor").is_empty():
		return _fail("Price shows no news section or no off the floor row", data)
	app.call(&"open_kastel", "supply", "", "", "coin")
	data["supply"] = app.call(&"drawn")
	for title: String in ["Supply", "At the exchange", "Off the floor"]:
		if _row(data["supply"], title).is_empty():
			return _fail("Supply has no %s row" % title, data)
	app.call(&"open_kastel", "amount", COIN, "buy", "coin")
	var amount: Array = app.call(&"drawn")
	data["amount"] = amount
	var has_field := false
	for d: Variant in amount:
		if d is Dictionary and (d as Dictionary).has("field"):
			has_field = true
	if not has_field:
		return _fail("the amount screen has no box to type into", data)
	data["typed"] = String(app.call(&"type_amount", "12a3"))
	data["count"] = int(app.call(&"amount_count"))
	if String(data["typed"]) != "123" or int(data["count"]) != 123:
		return _fail("typing 12a3 left %s (%d), want 123" % [data["typed"], int(data["count"])], data)
	app.call(&"type_amount", "")
	if int(app.call(&"amount_count")) != -1:
		return _fail("an empty box counts as an amount", data)
	app.call(&"open_kastel", "stocks")
	if not await _wait(func() -> bool: return _has_section(app.call(&"drawn"), "COMPANIES")):
		data["stocks"] = app.call(&"drawn")
		return _fail("the stocks screen never drew its companies", data)
	var stocks: Array = app.call(&"drawn")
	data["stocks"] = stocks
	if not stocks[0] is Dictionary or String((stocks[0] as Dictionary).get("section", "")) != "YOUR SHARES":
		return _fail("your shares are not pinned at the top of the stocks screen", data)
	for shown: String in ["Lenny's Greatest Hits LGH", "Harbour Boys Security HBS", "Gaul Suedman's Firm GSF"]:
		if not bool(_row(stocks, shown).get("open", false)):
			return _fail("no %s row that opens" % shown, data)
	app.call(&"open_kastel", "company", COMPANY)
	var company: Array = app.call(&"drawn")
	data["company"] = company
	for title: String in ["Price", "Last days"]:
		if not bool(_row(company, title).get("open", false)):
			return _fail("the company's %s row opens nothing" % title, data)
	if not bool(_row_starting(company, "Buy ").get("open", false)):
		return _fail("no Buy row that opens on the company page", data)
	return {}


func _has_section(drawn: Variant, title: String) -> bool:
	for d: Variant in (drawn if drawn is Array else []):
		if d is Dictionary and String((d as Dictionary).get("section", "")) == title:
			return true
	return false


func _row(drawn: Variant, title: String) -> Dictionary:
	for d: Variant in (drawn if drawn is Array else []):
		if d is Dictionary and String((d as Dictionary).get("title", "")) == title:
			return d
	return {}


func _row_starting(drawn: Variant, prefix: String) -> Dictionary:
	for d: Variant in (drawn if drawn is Array else []):
		if d is Dictionary and String((d as Dictionary).get("title", "")).begins_with(prefix):
			return d
	return {}


## The illegal market: downstairs the state has the three companies and trading is open; with the cash, buy 1 share
## of the cheapest and sell all of it back (the holding follows); up top a trade is refused.
func _check_stocks() -> Dictionary:
	if not net.feature_on("stocks"):
		return _skip("the server has stocks off")
	if _police_phone():
		return _skip("officer mode checks kastelapp_police")
	if not await _down():
		return _skip("needs run_tester.py to place the tester downstairs")
	var data := {}
	var out: Dictionary = await _stocks(data)
	await _up()
	await get_tree().create_timer(1.0).timeout
	_ks_results.clear()
	net.request("kastel_stocks_trade", {"id": COMPANY, "side": "buy", "shares": 1})
	await _wait(func() -> bool: return not _ks_results.is_empty())
	data["up_trade"] = _ks_results[-1] if not _ks_results.is_empty() else {}
	if not out.is_empty():
		return out
	if bool((data["up_trade"] as Dictionary).get("ok", true)):
		return _fail("up top a share trade went through (or no answer)", data)
	return _pass("downstairs: %s; up top refused (\"%s\")" % [String(data.get("traded", "state only")),
		String((data["up_trade"] as Dictionary).get("text", "")).left(50)], data)


func _stocks(data: Dictionary) -> Dictionary:
	var st: Dictionary = await _ks_state()
	data["state"] = st
	if not bool(st.get("ok", false)):
		return _fail("downstairs kastel_stocks_open was refused: %s" % st.get("reason", "no answer"), data)
	var ids: Array = []
	for c: Variant in st.get("companies", []):
		if c is Dictionary:
			ids.append(String((c as Dictionary).get("id", "")))
	if ids != COMPANIES or not bool(st.get("at_counter", false)):
		return _fail("downstairs the market shows %s (at_counter %s), want %s" % [ids, st.get("at_counter"), COMPANIES],
			data)
	var row := _company_of(st)
	var held := int(row.get("held", 0))
	if int(st.get("cash", 0)) < ceili(float(row.get("price", 0.0))) + 5:
		data["traded"] = "too little cash to trade"
		return {}
	await get_tree().create_timer(0.5).timeout
	_ks_results.clear()
	net.request("kastel_stocks_trade", {"id": COMPANY, "side": "buy", "shares": 1})
	await _wait(func() -> bool: return not _ks_results.is_empty())
	data["buy"] = _ks_results[-1] if not _ks_results.is_empty() else {}
	if not bool((data["buy"] as Dictionary).get("ok", false)):
		return _fail("downstairs a buy of 1 share was refused: %s" % (data["buy"] as Dictionary).get("text", "no answer"),
			data)
	var mid := _company_of(await _ks_state())
	data["mid"] = mid
	if int(mid.get("held", 0)) != held + 1000:
		return _fail("after buying 1 share the holding is %s, was %s" % [mid.get("held"), held], data)
	await get_tree().create_timer(0.5).timeout
	_ks_results.clear()
	net.request("kastel_stocks_trade", {"id": COMPANY, "side": "sell", "shares": 0})
	await _wait(func() -> bool: return not _ks_results.is_empty())
	data["sell"] = _ks_results[-1] if not _ks_results.is_empty() else {}
	var end := _company_of(await _ks_state())
	data["end"] = end
	if not bool((data["sell"] as Dictionary).get("ok", false)) or int(end.get("held", -1)) != 0:
		return _fail("sell all did not empty the holding (%s)" % end.get("held"), data)
	data["traded"] = "bought 1 HBS share and sold it back"
	return {}


func _company_of(st: Dictionary) -> Dictionary:
	for c: Variant in st.get("companies", []):
		if c is Dictionary and String((c as Dictionary).get("id", "")) == COMPANY:
			return c
	return {}


func _ks_state() -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	_ks.clear()
	net.request("kastel_stocks_open", {})
	await _wait(func() -> bool: return not _ks.is_empty())
	return _ks[-1] if not _ks.is_empty() else {}


## The server's own checks on scratch markets (modules/kastel_stocks.gd run_selftest).
func _check_stocks_engine() -> Dictionary:
	if not net.feature_on("stocks"):
		return _skip("the server has stocks off")
	_ks_engine.clear()
	net.request("kastel_stocks_selftest", {})
	if not await _wait(func() -> bool: return not _ks_engine.is_empty()):
		return _fail("no kastel_stocks_selftest_result within %d s" % int(WAIT))
	var res: Dictionary = _ks_engine[-1]
	var names := PackedStringArray()
	for r: Variant in res.get("results", []):
		if r is Dictionary:
			names.append(String((r as Dictionary).get("name", "")))
			if not bool((r as Dictionary).get("ok", false)):
				return _fail("%s: %s" % [(r as Dictionary).get("name"), (r as Dictionary).get("detail")], res)
	if names.size() < 6:
		return _fail("only %d engine checks came back" % names.size(), res)
	for want: String in KS_ORDER_CHECKS:   # J63: the orders run on the server too
		if not names.has(want):
			return _fail("the server did not run %s" % want, res)
	return _pass("all pass: %s" % ", ".join(names), res)


## J34: a traitorous gang is shut out for 7 days, on the server's scratch data (see the header).
func _check_shutout_engine() -> Dictionary:
	_shutout.clear()
	net.request("kastel_shutout_selftest", {})
	if not await _wait(func() -> bool: return not _shutout.is_empty()):
		return _fail("no kastel_shutout_selftest_result within %d s (old server?)" % int(WAIT))
	var res: Dictionary = _shutout[-1]
	var names := PackedStringArray()
	for r: Variant in res.get("results", []):
		if r is Dictionary:
			names.append(String((r as Dictionary).get("name", "")))
			if not bool((r as Dictionary).get("ok", false)):
				return _fail("%s: %s" % [(r as Dictionary).get("name"), (r as Dictionary).get("detail")], res)
	for want: String in SHUTOUT_CHECKS:
		if not names.has(want):
			return _fail("the server did not run %s" % want, res)
	return _pass("all pass: %s" % ", ".join(names), res)


## J63: shorts and orders on the illegal market, downstairs (see the header).
func _check_stocks_orders() -> Dictionary:
	if not net.feature_on("stocks"):
		return _skip("the server has stocks off")
	if _police_phone():
		return _skip("officer mode checks kastelapp_police")
	if not await _down():
		return _skip("needs run_tester.py to place the tester downstairs")
	var data := {}
	var out: Dictionary = await _orders_down(data)
	await _up()
	await get_tree().create_timer(1.0).timeout
	data["up_orders"] = await _ks_send("kastel_stocks_orders", {"id": COMPANY, "stop": 1.0, "take": 0.0})
	if not out.is_empty():
		return out
	if bool((data["up_orders"] as Dictionary).get("ok", true)):
		return _fail("up top an orders request went through (or no answer)", data)
	return _pass("downstairs: %s; up top refused" % String(data.get("done", "")), data)


func _orders_down(data: Dictionary) -> Dictionary:
	var st: Dictionary = await _ks_state()
	if not bool(st.get("ok", false)):
		return _fail("downstairs kastel_stocks_open was refused: %s" % st.get("reason", "no answer"), data)
	var row := _company_of(st)
	if int(row.get("held", 0)) > 0 or int(row.get("short", 0)) > 0:
		data["done"] = "the tester already has a Harbour Boys position, orders left alone"
		return {}
	var none := await _ks_send("kastel_stocks_orders", {"id": COMPANY, "stop": 1.0, "take": 0.0})
	data["no_position"] = none
	if bool(none.get("ok", true)):
		return _fail("orders without a position were accepted (or no answer)", data)
	var price := float(row.get("price", 0.0))
	if int(st.get("cash", 0)) < ceili(price) + 5:
		data["done"] = "orders without a position refused; too little cash to short"
		return {}
	var opened := await _ks_send("kastel_stocks_trade", {"id": COMPANY, "side": "short", "shares": 1})
	data["short"] = opened
	if not bool(opened.get("ok", false)):
		return _fail("a short of 1 share was refused: %s" % opened.get("text", "no answer"), data)
	var mid := _company_of(await _ks_state())
	data["mid"] = mid
	var wrong := await _ks_send("kastel_stocks_orders", {"id": COMPANY, "stop": snappedf(price * 0.9, 0.01), "take": 0.0})
	var good := await _ks_send("kastel_stocks_orders", {"id": COMPANY, "stop": snappedf(price * 1.1, 0.01),
		"take": snappedf(price * 0.9, 0.01)})
	data["wrong"] = wrong
	data["good"] = good
	var set_row := _company_of(await _ks_state())
	data["set"] = set_row
	var app: Object = _app()
	var page: Array = []
	if app != null:
		app.call(&"open_kastel", "company", COMPANY)
		page = app.call(&"drawn")
	data["page"] = page
	var covered := await _ks_send("kastel_stocks_trade", {"id": COMPANY, "side": "cover", "shares": 0})
	data["cover"] = covered
	var end := _company_of(await _ks_state())
	data["end"] = end
	if int(mid.get("short", 0)) != 1000 or float(mid.get("forced", 0.0)) <= price:
		return _fail("after the short: short %s, forced at %s" % [mid.get("short"), mid.get("forced")], data)
	if bool(wrong.get("ok", true)):
		return _fail("a stop under the price was accepted on a short", data)
	if not bool(good.get("ok", false)) or float(set_row.get("stop", 0.0)) <= price \
			or float(set_row.get("take", 0.0)) >= price:
		return _fail("good orders on the short were refused or not shown", data)
	if not bool(_row(page, "Cover " + String(row.get("tag", ""))).get("open", false)) or not bool(_row(page, "Orders").get("open", false)):
		return _fail("the company page has no Cover or Orders row that opens", data)
	if not bool(covered.get("ok", false)) or int(end.get("short", -1)) != 0:
		return _fail("cover all left a short", data)
	data["done"] = "shorted 1 HBS, orders checked both ways, the page drew Cover and Orders, covered"
	return {}


## Send `channel` and wait for the next kastel_stocks_result ({} after WAIT).
func _ks_send(channel: String, req: Dictionary) -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	_ks_results.clear()
	net.request(channel, req)
	await _wait(func() -> bool: return not _ks_results.is_empty())
	return _ks_results[-1] if not _ks_results.is_empty() else {}


func _check_police() -> Dictionary:
	var app: Object = _app()
	if not _police_phone():
		return _skip("not a police phone (officer mode only)")
	var data := {}
	_quotes.clear()
	net.request("crypto_quote", {"id": COIN, "side": "buy", "coins": 1})
	await _wait(func() -> bool: return not _quotes.is_empty())
	data["quote"] = _quotes[-1] if not _quotes.is_empty() else {}
	if bool((data["quote"] as Dictionary).get("ok", false)) or (data["quote"] as Dictionary).is_empty():
		return _fail("the server answered a police crypto_quote", data)
	var ks: Dictionary = await _ks_state()
	data["kastel_stocks"] = ks
	if ks.is_empty() or bool(ks.get("ok", false)) or ks.has("companies"):
		return _fail("the server showed the illegal stock market to an officer", data)
	var placed: bool = await _down()
	data["placed"] = placed
	if placed:
		await get_tree().create_timer(2.0).timeout
	await get_tree().create_timer(0.5).timeout
	_stash.clear()
	net.request("stash_open", {"app": true})
	await _wait(func() -> bool: return not _stash.is_empty())
	data["stash"] = _stash[-1] if not _stash.is_empty() else {}
	data["kastel"] = app != null and bool(app.call(&"kastel"))
	data["rows"] = app.call(&"kastel_rows") if app != null else []
	data["label"] = _label_now()
	data["look"] = _look()
	if placed:
		await _up()
	if bool(data["kastel"]) or not (data["rows"] as Array).is_empty() or String(data["look"]) == "kastel" \
			or String(data["label"]).to_upper().begins_with(LABEL_KASTEL.to_upper()):
		return _fail("a police phone turned KASTEL Network", data)
	if not _closed(data["stash"]):
		return _fail("the server opened the app stash for an officer", data)
	return _pass("police see none of it (%s): no KASTEL app, crypto quote, illegal stocks and app stash refused" %
		("downstairs too" if placed else "up top only, the tester could not be placed"), data)


# ------------------------------------------------------------------ helpers

func _coin_state() -> Dictionary:
	await get_tree().create_timer(0.5).timeout   # past the crypto request gap
	_crypto.clear()
	net.request("crypto_open", {})
	await _wait(func() -> bool: return not _crypto.is_empty())
	if _crypto.is_empty():
		return {}
	for c: Variant in (_crypto[-1] as Dictionary).get("coins", []):
		if c is Dictionary and String((c as Dictionary).get("id", "")) == COIN:
			return c
	return {}


func _quote(side: String, coins: int) -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	_quotes.clear()
	net.request("crypto_quote", {"id": COIN, "side": side, "coins": coins})
	await _wait(func() -> bool: return not _quotes.is_empty())
	return _quotes[-1] if not _quotes.is_empty() else {}


## Placed downstairs by run_tester.py; false when there is no run_tester.py or the server never said so.
## Placed downstairs by run_tester.py; with unlock (J25) the tester then meets the network (kastel_test visit), as a
## player who talked to the cashier. Police are never unlocked: the visit is answered locked and the check goes on.
func _down(unlock := true) -> bool:
	var selftest: Object = _piece("selftest")
	if selftest == null or String(selftest.get(&"_announce_token")) == "":
		return false
	_states.clear()
	selftest.call(&"_step", "underground_in")
	var placed: bool = await _wait(func() -> bool: return _last_inside() == 1, PLACE_WAIT)
	if not placed:
		selftest.call(&"_step", "underground_out")
	elif unlock and not _police_phone():
		await _visit()
	return placed


func _up() -> void:
	var selftest: Object = _piece("selftest")
	if selftest == null:
		return
	selftest.call(&"_step", "underground_out")
	await _wait(func() -> bool: return _last_inside() == 0, PLACE_WAIT)


func _last_inside() -> int:
	if _states.is_empty() or not _states[-1] is Dictionary:
		return -1
	return 1 if bool((_states[-1] as Dictionary).get("inside", false)) else 0


func _closed(row: Variant) -> bool:
	return row is Dictionary and bool((row as Dictionary).get("closed", false))


func _closed_away(row: Variant) -> bool:
	return _closed(row) and bool((row as Dictionary).get("away", false)) and not (row as Dictionary).has("rows")


func _app() -> Object:
	return Engine.get_meta(&"hood_rp_darkweb") if Engine.has_meta(&"hood_rp_darkweb") else null


func _layout() -> Object:
	return Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null


func _police_phone() -> bool:
	var layout := _layout()
	return layout != null and layout.has_method(&"police_phone") and bool(layout.call(&"police_phone"))


func _look() -> String:
	var layout := _layout()
	return String(layout.call(&"look")) if layout != null and layout.has_method(&"look") else ""


## The Dark web app's label in the phone's app list (what a built or rebuilt icon shows).
## The label the player really sees: the phone's bottom label (AppName) while the pointer is over the app's icon
## (the game shows an app's name nowhere else). Hovers the icon (its mouse_entered, as the game wires it), reads the
## label, leaves it. Falls back to the app list's entry with no phone built, marked "(list)".
func _label_now() -> String:
	var layout = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	var phones: Variant = layout.get(&"_phones") if layout != null else null
	if phones is Array:
		for phone in phones:
			if not is_instance_valid(phone) or not layout.has_method(&"icon_of"):
				continue
			var icon: Variant = layout.icon_of(phone, APP_ID)
			var shown: Variant = phone.get(&"_app_name")
			if not icon is Control or not shown is Label:
				continue
			(icon as Control).mouse_entered.emit()
			var text := (shown as Label).text
			(icon as Control).mouse_exited.emit()
			return text
	for app: Dictionary in hood.phone.app_list():
		if String(app.get("id", "")) == APP_ID:
			return String(app.get("label", "")) + " (list)"
	return ""


## Another part or view, from main.gd `views`.
func _piece(piece: String) -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var node: Variant = (views as Dictionary).get(piece) if views is Dictionary else null
	return node as Object if node is Object else null


func _wait(cond: Callable, seconds: float = WAIT) -> bool:
	var left := seconds
	while left > 0.0:
		if bool(cond.call()):
			return true
		await get_tree().create_timer(0.1).timeout
		left -= 0.1
	return bool(cond.call())


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
