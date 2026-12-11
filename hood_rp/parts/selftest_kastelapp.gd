extends Node
## Tester checks for the KASTEL Network app (G1) and the crypto exchange (G2): client views/darkweb.gd (the Dark web
## app downstairs), views/phone_layout.gd (set_app_label, the "kastel" look), views/stash_window.gd; server
## modules/underground.gd (stash_open {app}), modules/crypto.gd (crypto_quote, the exchange), run by
## parts/selftest.gd. Copyright (c) 2026 Rekington. Docs: docs/kastel_network.md, docs/crypto.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). The downstairs checks need tools/tester/run_tester.py (the steps underground_in and underground_out
## write rp_admin/underground_test.json so the server counts the tester as downstairs); without it they skip.
##
## Checks (CHECKS, normal mode):
##   kastelapp_swap       up top the app is the Dark web (label, no Kastel rows); downstairs it turns KASTEL Network
##                        (icon label, the phone's "kastel" look, the drilldowns: Illegal banking, Crypto, Stocks,
##                        Licences while their features are on); back up it is the Dark web again.
##   kastelapp_stash      downstairs, stash_open {app: true} opens the stash without a cashier; up top the same
##                        request is refused (closed, away), and a stash opened downstairs closes on the way out.
##   kastelapp_exchange   downstairs: a buy quote of 1 ChromeCoin raises the price and the supply by one coin, fills
##                        between before and after; with the cash for it the trade is made from the quote and the
##                        coin's supply and price follow, then SELL ALL takes the supply back and shorts the price.
##                        Without the cash only the quote is checked. (The server's own exchange_moves_price,
##                        supply_tracking and network_day run in crypto_engine.)
## Officer mode (OFFICER_CHECKS):
##   kastelapp_police     a police phone never turns KASTEL (downstairs too, when the tester can be placed): no
##                        Kastel rows, no "kastel" look, no KASTEL label; the server refuses crypto_quote and the
##                        app's stash_open.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["kastelapp_swap", "kastelapp_stash", "kastelapp_exchange", "kastelapp_police"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 10.0
const PLACE_WAIT := 30.0
const UNIT := 1000000
const APP_ID := "hood_rp_darkweb"
const LABEL_KASTEL := "KASTEL Network"
const LABEL_DARK := "Dark web"
const COIN := "chromecoin"

var hood
var net: Node
var _on := false
var _states: Array = []      # every underground_state
var _stash: Array = []       # every stash_contents
var _crypto: Array = []      # every crypto_state
var _quotes: Array = []      # every crypto_quote
var _results: Array = []     # every crypto_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("underground_state", func(d: Variant) -> void: _states.append(d))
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
		"kastelapp_swap":
			return await _check_swap()
		"kastelapp_stash":
			return await _check_stash()
		"kastelapp_exchange":
			return await _check_exchange()
		"kastelapp_police":
			return await _check_police()
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ checks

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
	await _up()
	await _wait(func() -> bool: return not bool(app.call(&"kastel")), 5.0)
	data["back_kastel"] = bool(app.call(&"kastel"))
	data["back_label"] = _label_now()
	data["back_look"] = _look()
	if not bool(data["down_kastel"]):
		return _fail("downstairs the app did not turn into KASTEL Network", data)
	if String(data["down_label"]) != LABEL_KASTEL:
		return _fail("downstairs the icon label is not %s" % LABEL_KASTEL, data)
	if String(data["down_look"]) != "kastel":
		return _fail("downstairs the phone did not take the kastel look", data)
	var want: Array = []
	for pair: Array in [["bank", "underground"], ["crypto", "crypto"], ["stocks", "stocks"], ["licences", "careers"]]:
		if net.feature_on(String(pair[1])):
			want.append(pair[0])
	if data["down_rows"] != want:
		return _fail("the KASTEL front page rows are %s, want %s" % [data["down_rows"], want], data)
	if bool(data["back_kastel"]) or String(data["back_label"]) != LABEL_DARK or String(data["back_look"]) == "kastel":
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


func _exchange(data: Dictionary) -> Dictionary:
	var before: Dictionary = await _coin_state()
	data["before"] = before
	if before.is_empty():
		return _fail("no crypto_state with %s within %d s" % [COIN, int(WAIT)], data)
	var q: Dictionary = await _quote("buy", 1)
	data["quote_buy"] = q
	if q.is_empty():
		return _fail("no crypto_quote within %d s" % int(WAIT), data)
	if not bool(q.get("ok", false)):
		if String(q.get("why", "")).contains("costs"):
			return _skip("the tester has too little cash to quote a buy: %s" % q.get("why"), data)
		return _fail("downstairs a buy quote was refused: %s" % q.get("why"), data)
	if float(q["after"]) < float(q["price"]) or int(q["supply_after"]) != int(q["supply"]) + UNIT:
		return _fail("a buy quote does not raise the price and the supply by one coin", data)
	if float(q["fill"]) < float(q["price"]) - 0.0001 or float(q["fill"]) > float(q["after"]) + 0.0001:
		return _fail("the quoted fill is not between the price before and after", data)
	_results.clear()
	net.request("crypto_trade", {"id": COIN, "side": "buy", "coins": 1, "fill": q["fill"]})
	await _wait(func() -> bool: return not _results.is_empty())
	data["buy"] = _results[-1] if not _results.is_empty() else {}
	if not bool((data["buy"] as Dictionary).get("ok", false)):
		return _fail("the confirmed buy was refused: %s" % (data["buy"] as Dictionary).get("text", "no answer"), data)
	var mid: Dictionary = await _coin_state()
	data["after_buy"] = mid
	if int(mid.get("supply", -1)) != int(before.get("supply", 0)) + UNIT:
		return _fail("after buying 1 the supply is %s, was %s" % [mid.get("supply"), before.get("supply")], data)
	if float(mid.get("price", 0.0)) < float(before.get("price", 0.0)):
		return _fail("a buy lowered the price", data)
	await get_tree().create_timer(0.5).timeout
	var qs: Dictionary = await _quote("sell", 0)
	data["quote_sell"] = qs
	if not bool(qs.get("ok", false)):
		return _fail("a sell all quote was refused: %s" % qs.get("why", "no answer"), data)
	if float(qs["after"]) >= float(qs["price"]):
		return _fail("selling did not short the price", data)
	_results.clear()
	net.request("crypto_trade", {"id": COIN, "side": "sell", "coins": 0, "fill": qs["fill"]})
	await _wait(func() -> bool: return not _results.is_empty())
	data["sell"] = _results[-1] if not _results.is_empty() else {}
	if not bool((data["sell"] as Dictionary).get("ok", false)):
		return _fail("the confirmed sell was refused: %s" % (data["sell"] as Dictionary).get("text", "no answer"), data)
	var end: Dictionary = await _coin_state()
	data["after_sell"] = end
	if int(end.get("supply", -1)) != int(mid.get("supply", 0)) - int(qs.get("u", 0)):
		return _fail("after selling the supply is %s" % end.get("supply"), data)
	if float(end.get("price", 0.0)) >= float(mid.get("price", 0.0)):
		return _fail("selling did not lower the price", data)
	return _pass("buy 1 CHRM: %.2f -> %.2f, supply +1; sell all: -> %.2f, supply back to %s" % [
		float(before["price"]), float(mid["price"]), float(end["price"]), str(end.get("supply"))], data)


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
			or String(data["label"]) == LABEL_KASTEL:
		return _fail("a police phone turned KASTEL Network", data)
	if not _closed(data["stash"]):
		return _fail("the server opened the app stash for an officer", data)
	return _pass("police see none of it (%s): no KASTEL app, quote and app stash refused" %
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
func _down() -> bool:
	var selftest: Object = _piece("selftest")
	if selftest == null or String(selftest.get(&"_announce_token")) == "":
		return false
	_states.clear()
	selftest.call(&"_step", "underground_in")
	var placed: bool = await _wait(func() -> bool: return _last_inside() == 1, PLACE_WAIT)
	if not placed:
		selftest.call(&"_step", "underground_out")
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
func _label_now() -> String:
	for app: Dictionary in hood.phone.app_list():
		if String(app.get("id", "")) == APP_ID:
			return String(app.get("label", ""))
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
