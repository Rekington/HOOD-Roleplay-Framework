extends Node
## Tester checks for Stocks and Shares (client views/shares.gd, server modules/stocks.gd, banker_talk.gd and
## data/price_engine.gd), run by parts/selftest.gd. Copyright (c) 2026 Rekington. Docs: docs/stocks.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Every check skips while the server has `stocks` off.
##
## Checks (CHECKS, normal mode):
##   stocks_banker_entry    (I3, J62) the bank clerk's talk has STOCKS AND SHARES then SHOW THE MARKET (action shares,
##                          not soon); the Lucky 14 cashier's talk never opens the legal market (no shares id, no
##                          shares action): its INVESTMENTS leads to TRADE STOCKS (kastel_stocks, the KASTEL market).
##   stocks_state           stocks_open is answered: ok, the three companies (M-VIDI-YAR, BRRT Rockets, OUT-SPEAK)
##                          with a price over their floor, a history of past days, and none of the keys that could
##                          carry the week ahead (week, steps, target, pos, from, weeks) anywhere in the message.
##   stocks_engine          stocks_selftest: the server runs its engine checks on scratch markets and every one
##                          passes: week_drawn_once, daily_cap, bankruptcy_bailout_split, warned_before_bankruptcy,
##                          buy_sell_round_trip, future_never_sent, and the orders (J63, data/stock_orders.gd):
##                          stop_loss_fill, take_profit_fill, short_round_trip, short_bounded, orders_checked,
##                          orders_on_bankruptcy, trade_moves_price (J63b: trades push the price, the draw on top).
##   stocks_window          (J63) the clerk's window through its hooks (views/shares.gd): the market page has one
##                          button per company (name and tag) and a position line for each ("You: ..."); a company
##                          page has BACK TO THE MARKET, Your position and Orders, and BUY and SHORT at the counter (or
##                          the come-to-the-counter line away from it); stocks_orders without a position (or away) is
##                          refused with a reason.
##   stocks_trade_refused_away  a buy of 1 share from where the tester stands (not at the clerk's counter) is refused
##                          (stocks_result ok false with a reason); skipped if the tester stands at the counter.
##   stocks_phone_section   (G4) Economy > Stock market on the phone: the three companies as the only presses (each
##                          with a price), a MARKET NEWS caption, the line that trading is at the bank clerk, no
##                          BUY or SELL anywhere on the screen, and the state the phone drew from carries none of the
##                          week-ahead keys.
## Officer mode (OFFICER_CHECKS, after police_duty_bank leaves the tester at the bank):
##   stocks_round_trip      at the counter with cash in the account: buy 1 share of OUT-SPEAK, then sell all of it;
##                          the account ends lower by the two fees only. Skipped away from the counter or without cash.
##   stocks_short_round_trip  (J63) at the counter: short 1 OUT-SPEAK (collateral and fee taken), a stop loss under
##                          the price refused, a stop over it and a take under it accepted and shown in the state,
##                          then cover all: no position left, the account down by the two fees only.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["stocks_banker_entry", "stocks_state", "stocks_engine", "stocks_trade_refused_away",
	"stocks_phone_section", "stocks_window", "stocks_round_trip", "stocks_short_round_trip"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "stocks"
const WAIT := 8.0
const NAMES := ["M-VIDI-YAR", "BRRT Rockets", "OUT-SPEAK"]
const FUTURE_KEYS := ["week", "steps", "target", "pos", "from", "weeks"]   # modules/stocks.gd FUTURE_KEYS
const ECONOMY_APP := "hood_rp_economy"   # views/bank_app.gd APP_ID
const ECONOMY_PIECE := "bank_app"
const ECONOMY_STOCKS_ROW := 4             # the hub's Stock market row (parts/selftest_economy.gd STOCKS_ROW)
const ENGINE_CHECKS := ["week_drawn_once", "daily_cap", "bankruptcy_bailout_split", "warned_before_bankruptcy",
	"buy_sell_round_trip", "future_never_sent", "stop_loss_fill", "take_profit_fill", "short_round_trip",
	"short_bounded", "orders_checked", "orders_on_bankruptcy", "trade_moves_price"]

var hood
var net: Node
var _on := false
var _states: Array = []    # every stocks_state
var _results: Array = []   # every stocks_result
var _engine: Array = []    # every stocks_selftest_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("stocks_state", func(d: Variant) -> void:
		if d is Dictionary:
			_states.append((d as Dictionary).duplicate(true)))
	net.on("stocks_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append((d as Dictionary).duplicate(true)))
	net.on("stocks_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on(FEATURE):
		return _skip("the stocks feature is off on this server")
	match check:
		"stocks_banker_entry":
			return await _check_entry()
		"stocks_state":
			return await _check_state()
		"stocks_engine":
			return await _check_engine()
		"stocks_trade_refused_away":
			return await _check_refused_away()
		"stocks_round_trip":
			return await _check_round_trip()
		"stocks_phone_section":
			return await _check_phone_section()
		"stocks_window":
			return await _check_window()
		"stocks_short_round_trip":
			return await _check_short_round_trip()
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ checks

func _check_entry() -> Dictionary:
	var bank := await _banker_tree("bank")
	var lucky := await _banker_tree("lucky14")
	if bank.is_empty() or lucky.is_empty():
		return _fail("no banker_lines_state for the bank or the Lucky 14 (server without banker_talk.gd?)")
	var node: Dictionary = (bank.get("nodes", {}) as Dictionary).get("rpb_shares_open", {})
	var data := {"bank_shares": node, "lucky14_ids": (lucky.get("nodes", {}) as Dictionary).keys()}
	if node.is_empty() or bool(node.get("soon", true)) or String(node.get("action", "")) != "shares":
		return _fail("the bank clerk's SHOW THE MARKET is missing or not open", data)
	var head: Dictionary = (bank.get("nodes", {}) as Dictionary).get("rpb_shares", {})
	if String(head.get("label", "")) != "STOCKS AND SHARES":
		return _fail("the bank clerk's market button does not read STOCKS AND SHARES", data)
	for id: Variant in (lucky.get("nodes", {}) as Dictionary):
		var n: Dictionary = lucky["nodes"][id]
		if String(id).contains("shares") or String(n.get("action", "")) == "shares":
			return _fail("the Lucky 14 cashier opens the legal market (%s)" % id, data)
	var trade: Dictionary = (lucky.get("nodes", {}) as Dictionary).get("rpl_stocks_open", {})
	data["lucky14_trade"] = trade
	var for_police := not (lucky.get("nodes", {}) as Dictionary).has("rpl_investments")   # no_police: left out
	if not for_police and String(trade.get("action", "")) != "kastel_stocks":
		return _fail("the Lucky 14 cashier's TRADE STOCKS does not open the KASTEL market", data)
	return _pass("the bank clerk opens legal Stocks and Shares; the Lucky 14's INVESTMENTS opens the KASTEL market",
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


func _check_state() -> Dictionary:
	var d := await _ask_state()
	if d.is_empty():
		return _fail("no stocks_state within %.0f s (server without modules/stocks.gd?)" % WAIT)
	if not bool(d.get("ok", false)):
		return _fail("stocks_state refused: %s" % String(d.get("reason", "")), d)
	var found := _future_key(d)
	if found != "":
		return _fail("stocks_state carries \"%s\": the week ahead must never reach a client" % found, d)
	var names: Array = []
	for c: Variant in d.get("companies", []):
		if not c is Dictionary:
			return _fail("a company row is not an object", d)
		var row: Dictionary = c
		names.append(String(row.get("name", "")))
		if float(row.get("price", 0.0)) <= float(row.get("floor", 0.0)):
			return _fail("%s trades at or under its floor" % row.get("name", "?"), d)
		if not row.get("history") is Array or (row["history"] as Array).is_empty():
			return _fail("%s has no price history" % row.get("name", "?"), d)
	if names != NAMES:
		return _fail("the companies are %s, want %s" % [names, NAMES], d)
	if not d.get("news") is Array:
		return _fail("stocks_state has no news list", d)
	return _pass("three companies with prices and history, %d news stories, nothing about the week ahead" %
		(d["news"] as Array).size(), {"day": d.get("day"), "companies": names})


func _check_engine() -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	var since := _engine.size()
	net.request("stocks_selftest", {})
	var waited := 0.0
	while waited < WAIT and _engine.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	if _engine.size() == since:
		return _fail("no stocks_selftest_result within %.0f s" % WAIT)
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
	return _pass("the server's engine checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_refused_away() -> Dictionary:
	var state := await _ask_state()
	if bool(state.get("at_counter", false)):
		return _skip("the tester stands at the clerk's counter")
	var r := await _trade({"id": "outspeak", "side": "buy", "shares": 1})
	if r.is_empty():
		return _fail("no stocks_result within %.0f s" % WAIT)
	if bool(r.get("ok", true)):
		return _fail("a buy away from the counter went through", r)
	if String(r.get("text", "")) == "":
		return _fail("refused without a reason", r)
	return _pass("refused away from the counter: %s" % String(r["text"]), r)


func _check_round_trip() -> Dictionary:
	var before := await _ask_state()
	if before.is_empty() or not bool(before.get("ok", false)):
		return _fail("no stocks_state", before)
	if not bool(before.get("at_counter", false)):
		return _skip("the tester is not at the clerk's counter (checked by hand)")
	var row := _company(before, "outspeak")
	var price := float(row.get("price", 0.0))
	var cash := int(before.get("cash", 0))
	var held := int(row.get("held", 0))
	if cash < ceili(price) + 10:
		return _skip("not enough cash in the account for one share (%d)" % cash)
	if held > 0:
		return _skip("the tester already holds OUT-SPEAK shares (sell all would sell those too)")
	var bought := await _trade({"id": "outspeak", "side": "buy", "shares": 1})
	if not bool(bought.get("ok", false)):
		return _fail("the buy was refused: %s" % String(bought.get("text", "")), bought)
	var sold := await _trade({"id": "outspeak", "side": "sell", "shares": 0})
	if not bool(sold.get("ok", false)):
		return _fail("the sell was refused: %s" % String(sold.get("text", "")), sold)
	var after := await _ask_state()
	var lost := cash - int(after.get("cash", 0))
	var fee := float(before.get("fee", 0.0))
	var min_fee := int(before.get("min_fee", 0))
	var fees := 2 * maxi(min_fee, ceili(price * fee - 0.0001))
	var data := {"price": price, "cash_before": cash, "cash_after": after.get("cash"), "fees": fees}
	if int(_company(after, "outspeak").get("held", 0)) != 0:
		return _fail("shares left after selling all", data)
	if lost < fees or lost > fees + 2:   # +2: whole dollar rounding and the trade's own push (J63b)
		return _fail("the round trip cost %d, the two fees are %d (the price may have moved)" % [lost, fees], data)
	return _pass("bought and sold 1 OUT-SPEAK share at %.2f: the account is down %d, the two fees" % [price, lost],
		data)


## Economy > Stock market: prices, news and holdings read only, trading left to the bank clerk.
func _check_phone_section() -> Dictionary:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var app: Variant = (views as Dictionary).get(ECONOMY_PIECE) if views is Dictionary else null
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if not app is Object or phone == null or layout == null:
		return _fail("no Economy view, built phone or phone layout")
	if not hood.phone.apps.has(ECONOMY_APP):
		return _skip("Economy is not registered (RP off?)")
	var since := int(((app as Object).call(&"stocks_info") as Dictionary).get("ms", -1))
	await get_tree().create_timer(0.5).timeout   # past the server's 0.4 s request gap
	if layout.has_method(&"clear_came_from"):
		layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	await get_tree().process_frame
	layout.call(&"open_app", phone, ECONOMY_APP)
	for i in 4:
		await get_tree().process_frame
	var hub: Array = (app as Object).call(&"screen_rows")
	if hub.size() <= ECONOMY_STOCKS_ROW:
		phone.call(&"show_page", &"menu")
		return _fail("the Economy hub has no Stock market row")
	(hub[ECONOMY_STOCKS_ROW] as Button).pressed.emit()
	var waited := 0.0
	var info: Dictionary = (app as Object).call(&"stocks_info")
	while waited < WAIT and int(info.get("ms", -1)) == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
		info = (app as Object).call(&"stocks_info")
	for i in 3:
		await get_tree().process_frame
	var state: Dictionary = info.get("state", {})
	var rows: Array = (app as Object).call(&"screen_rows")
	var presses: Array = []
	var labels: Array = []
	if not rows.is_empty() and (rows[0] as Node).get_parent() != null:
		for label: Node in (rows[0] as Node).get_parent().find_children("*", "Label", true, false):
			labels.append((label as Label).text)
	for row: Variant in rows:
		if (row as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			var parts := PackedStringArray()
			for label: Node in (row as Node).find_children("*", "Label", true, false):
				parts.append((label as Label).text)
			presses.append(" | ".join(parts))
	var mode := String((app as Object).call(&"current_mode"))
	phone.call(&"show_page", &"menu")
	var data := {"mode": mode, "presses": presses, "labels": labels}
	if int(info.get("ms", -1)) == since:
		return _fail("no stocks_state within %.0f s" % WAIT, data)
	if not bool(state.get("ok", false)):
		return _fail("stocks_state not ok: %s" % String(state.get("reason", "")), data)
	var problems: Array = []
	var found := _future_key(state)
	if found != "":
		problems.append("the state the phone drew from carries \"%s\"" % found)
	if mode != "stocks":
		problems.append("the Stock market row opened %s" % mode)
	if presses.size() != NAMES.size():
		problems.append("%d presses, not the %d companies" % [presses.size(), NAMES.size()])
	for company_name: String in NAMES:
		if not presses.any(func(t: String) -> bool: return t.contains(company_name) and t.contains("$")):
			problems.append("no row for %s with a price" % company_name)
	var all_text := "\n".join(PackedStringArray(labels))
	if not all_text.contains("MARKET NEWS"):
		problems.append("no MARKET NEWS caption")
	if not all_text.contains("bank counter"):
		problems.append("no line saying trading is at the bank clerk")
	for word: String in ["BUY", "SELL"]:
		if all_text.contains(word):
			problems.append("%s on the phone's stock screen" % word)
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("three companies with prices, market news, trading left to the clerk, nothing about the week ahead",
		data)


## J63: the clerk's window, market page and a company page, through views/shares.gd's hooks.
func _check_window() -> Dictionary:
	var view: Object = Engine.get_meta(&"hood_rp_shares") if Engine.has_meta(&"hood_rp_shares") else null
	if view == null:
		return _fail("no views/shares.gd (Engine meta hood_rp_shares)")
	var state := await _ask_state()   # also fills the window's data
	if not bool(state.get("ok", false)):
		return _fail("no stocks_state", state)
	view.call(&"open_company", "")
	await get_tree().create_timer(1.0).timeout
	view.call(&"ask_open")
	var waited := 0.0
	var w: Object = UIManager.find_window(&"hood_rp_shares") if UIManager != null else null
	while waited < WAIT and (w == null or not bool(w.get(&"is_open"))):
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
		w = UIManager.find_window(&"hood_rp_shares")
	if w == null or not bool(w.get(&"is_open")):
		return _fail("the Stocks and Shares window did not open")
	await get_tree().process_frame
	var market: Dictionary = view.call(&"drawn")
	var data := {"market": market}
	var problems: Array = []
	for c: Variant in state.get("companies", []):
		var co: Dictionary = c
		var button := "%s (%s)" % [String(co.get("name", "")), String(co.get("tag", ""))]
		if not (market.get("buttons", []) as Array).has(button):
			problems.append("no %s button on the market page" % button)
	var positions := (market.get("labels", []) as Array).filter(func(t: Variant) -> bool:
		return String(t).begins_with("You:") or String(t) == "Close to its floor")
	if positions.size() != NAMES.size():
		problems.append("%d position lines, want %d" % [positions.size(), NAMES.size()])
	view.call(&"open_company", "outspeak")
	await get_tree().process_frame
	var page: Dictionary = view.call(&"drawn")
	data["company"] = page
	var buttons: Array = page.get("buttons", [])
	var labels: Array = page.get("labels", [])
	if String(view.call(&"page")) != "outspeak" or not buttons.has("BACK TO THE MARKET"):
		problems.append("the company page did not open with BACK TO THE MARKET")
	for title: String in ["Your position", "Orders"]:
		if not labels.any(func(t: Variant) -> bool: return String(t).to_lower() == title.to_lower()):
			problems.append("no %s heading on the company page" % title)
	var row := _company(state, "outspeak")
	if bool(state.get("at_counter", false)):
		if int(row.get("short", 0)) <= 0 and not buttons.has("BUY"):
			problems.append("no BUY at the counter")
		if int(row.get("held", 0)) <= 0 and not buttons.has("SHORT"):
			problems.append("no SHORT at the counter")
	elif not labels.any(func(t: Variant) -> bool: return String(t).contains("clerk's counter")):
		problems.append("away from the counter, no line saying where to trade")
	view.call(&"open_company", "")
	hood.ui.close(&"hood_rp_shares")
	if int(row.get("held", 0)) <= 0 and int(row.get("short", 0)) <= 0:
		await get_tree().create_timer(0.5).timeout
		var since := _results.size()
		net.request("stocks_orders", {"id": "outspeak", "stop": 1.0, "take": 0.0})
		var left := WAIT
		while left > 0.0 and _results.size() == since:
			await get_tree().create_timer(0.2).timeout
			left -= 0.2
		var r: Dictionary = _results[since] if _results.size() > since else {}
		data["orders"] = r
		if r.is_empty() or bool(r.get("ok", true)) or String(r.get("text", "")) == "":
			problems.append("stocks_orders without a position was not refused with a reason")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("market page: a button and a position line per company; company page: back, position, orders, trade",
		data)


## J63, officer mode at the counter: short 1 OUT-SPEAK, orders on it, cover all; down by the two fees only.
func _check_short_round_trip() -> Dictionary:
	var before := await _ask_state()
	if before.is_empty() or not bool(before.get("ok", false)):
		return _fail("no stocks_state", before)
	if not bool(before.get("at_counter", false)):
		return _skip("the tester is not at the clerk's counter (checked by hand)")
	var row := _company(before, "outspeak")
	var price := float(row.get("price", 0.0))
	var cash := int(before.get("cash", 0))
	if int(row.get("held", 0)) > 0 or int(row.get("short", 0)) > 0:
		return _skip("the tester already has an OUT-SPEAK position")
	if cash < ceili(price) + 10:
		return _skip("not enough cash in the account to short one share (%d)" % cash)
	var opened := await _trade({"id": "outspeak", "side": "short", "shares": 1})
	if not bool(opened.get("ok", false)):
		return _fail("the short was refused: %s" % String(opened.get("text", "")), opened)
	var data := {"price": price, "cash_before": cash, "short": opened}
	var wrong := await _orders({"id": "outspeak", "stop": snappedf(price * 0.9, 0.01), "take": 0.0})
	data["wrong"] = wrong
	var good := await _orders({"id": "outspeak", "stop": snappedf(price * 1.1, 0.01),
		"take": snappedf(price * 0.9, 0.01)})
	data["good"] = good
	var mid := _company(await _ask_state(), "outspeak")
	data["mid"] = mid
	var covered := await _trade({"id": "outspeak", "side": "cover", "shares": 0})
	data["cover"] = covered
	var after := await _ask_state()
	var end := _company(after, "outspeak")
	var lost := cash - int(after.get("cash", 0))
	var fees := 2 * maxi(int(before.get("min_fee", 0)), ceili(price * float(before.get("fee", 0.0)) - 0.0001))
	data["lost"] = lost
	if int(mid.get("short", 0)) != 1000 or float(mid.get("forced", 0.0)) <= price:
		return _fail("after the short the state shows short %s, forced at %s" % [mid.get("short"), mid.get("forced")],
			data)
	if bool(wrong.get("ok", true)):
		return _fail("a stop loss under the price was accepted on a short", data)
	if not bool(good.get("ok", false)) or float(mid.get("stop", 0.0)) <= price or float(mid.get("take", 0.0)) >= price:
		return _fail("good orders on the short were refused or not shown", data)
	if not bool(covered.get("ok", false)) or int(end.get("short", -1)) != 0 or float(end.get("stop", -1.0)) != 0.0:
		return _fail("cover all left a position or orders", data)
	if lost < fees or lost > fees + 2:   # +2: whole dollar rounding and the trade's own push (J63b)
		return _fail("the short round trip cost %d, the two fees are %d (the price may have moved)" % [lost, fees], data)
	return _pass("shorted and covered 1 OUT-SPEAK at %.2f with orders on it: the account is down %d, the two fees" % [
		price, lost], data)


# ------------------------------------------------------------------ helpers

func _orders(req: Dictionary) -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	var since := _results.size()
	net.request("stocks_orders", req)
	var waited := 0.0
	while waited < WAIT and _results.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	return _results[since] if _results.size() > since else {}


## stocks_open -> the next stocks_state, or {} after WAIT seconds. Waits out the server's 400 ms gap.
func _ask_state() -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	var since := _states.size()
	net.request("stocks_open", {})
	var waited := 0.0
	while waited < WAIT and _states.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	return _states[since] if _states.size() > since else {}


func _trade(req: Dictionary) -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	var since := _results.size()
	net.request("stocks_trade", req)
	var waited := 0.0
	while waited < WAIT and _results.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	return _results[since] if _results.size() > since else {}


func _company(state: Dictionary, id: String) -> Dictionary:
	for c: Variant in state.get("companies", []):
		if c is Dictionary and String((c as Dictionary).get("id", "")) == id:
			return c
	return {}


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
