extends Node
## Tester checks for Stocks and Shares (client views/shares.gd, server modules/stocks.gd, banker_talk.gd and
## data/price_engine.gd), run by parts/selftest.gd. Copyright (c) 2026 Rekington. Docs: docs/stocks.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Every check skips while the server has `stocks` off.
##
## Checks (CHECKS, normal mode):
##   stocks_banker_entry    (I3) the bank clerk's talk has Show me the market (action shares, not soon); the Lucky 14
##                          cashier's talk has no shares option at all (its Gang Investments are not open yet).
##   stocks_state           stocks_open is answered: ok, the three companies (M-VIDI-YAR, BRRT Rockets, OUT-SPEAK)
##                          with a price over their floor, a history of past days, and none of the keys that could
##                          carry the week ahead (week, steps, target, pos, from, weeks) anywhere in the message.
##   stocks_engine          stocks_selftest: the server runs its engine checks on scratch markets and every one
##                          passes: week_drawn_once, daily_cap, bankruptcy_bailout_split, warned_before_bankruptcy,
##                          buy_sell_round_trip, future_never_sent.
##   stocks_trade_refused_away  a buy of 1 share from where the tester stands (not at the clerk's counter) is refused
##                          (stocks_result ok false with a reason); skipped if the tester stands at the counter.
## Officer mode (OFFICER_CHECKS, after police_duty_bank leaves the tester at the bank):
##   stocks_round_trip      at the counter with cash in the account: buy 1 share of OUT-SPEAK, then sell all of it;
##                          the account ends lower by the two fees only. Skipped away from the counter or without cash.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["stocks_banker_entry", "stocks_state", "stocks_engine", "stocks_trade_refused_away",
	"stocks_round_trip"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "stocks"
const WAIT := 8.0
const NAMES := ["M-VIDI-YAR", "BRRT Rockets", "OUT-SPEAK"]
const FUTURE_KEYS := ["week", "steps", "target", "pos", "from", "weeks"]   # modules/stocks.gd FUTURE_KEYS
const ENGINE_CHECKS := ["week_drawn_once", "daily_cap", "bankruptcy_bailout_split", "warned_before_bankruptcy",
	"buy_sell_round_trip", "future_never_sent"]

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
		return _fail("the bank clerk's Show me the market is missing or not open", data)
	for id: Variant in (lucky.get("nodes", {}) as Dictionary):
		if String(id).contains("shares"):
			return _fail("the Lucky 14 cashier talks about shares (%s)" % id, data)
	return _pass("the bank clerk opens legal Stocks and Shares; the Lucky 14 has no shares talk", data)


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
	if lost < fees or lost > fees + 1:
		return _fail("the round trip cost %d, the two fees are %d (the price may have moved)" % [lost, fees], data)
	return _pass("bought and sold 1 OUT-SPEAK share at %.2f: the account is down %d, the two fees" % [price, lost],
		data)


# ------------------------------------------------------------------ helpers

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
