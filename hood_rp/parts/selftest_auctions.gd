extends Node
## Tester checks for car sales and auctions (J54; server modules/car_sales.gd and auctions.gd, views/car_sales.gd and
## auctions.gd, docs/car_sales.md and docs/auctions.md), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE).
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Nothing is sold, bid or paid: the rules run on scratch books, the windows on made-up answers.
##
## Checks:
##   sale_engine    car_sale_selftest: the server's rules on scratch data all pass (SALE_CHECKS).
##   sale_refused   selling a made-up car, answering an offer that isn't there and paying what isn't yours are refused and cost
##                  nothing. While `car_sales` is off: the state says so.
##   sale_window    every page of the window with the longest texts: each control is shown, has a size and is on the screen;
##                  a money button asks first.
##   auct_engine    auctions_selftest: the same for AUCT_CHECKS.
##   auct_refused   a bid on no lot, putting up nothing and fetching nothing are refused and cost nothing. Off: says so.
##   auct_walk      on: the Market has the Auctions button, it opens and Back comes back. Off: no button.
##   auct_long      every auction screen with the longest texts: nothing cut, a bid asks first.
##
## Uses the walking helpers of parts/selftest_phone_economy.gd (_open_app, _look, _press, _back_to, _all_text).

const CHECKS := ["sale_engine", "sale_refused", "sale_window", "auct_engine", "auct_refused", "auct_walk", "auct_long"]
const SALE_CHECKS := ["refusals", "crash", "parts", "late", "claim", "settings", "saved"]
const AUCT_CHECKS := ["bids", "held", "late", "ends", "no_names", "goods", "pound", "crash", "restart"]
const SALE_META := &"hood_rp_car_sales"
const AUCT_META := &"hood_rp_auctions"
const SALE_WINDOW := &"hood_rp_car_sales"
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0
const LONG := "Retired Euro Sedan of the Upper Heights"
const LONG_NAME := "Bartholomew Featherstonehaugh"
const BIG := 99999999

var hood
var net: Node
var _on := false
var _got := {}            # channel -> the answers so far


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	for channel: String in ["car_sale_selftest_result", "car_sale_state", "car_sale_result", "auctions_selftest_result",
			"auctions_state", "auctions_result"]:
		var list: Array = []
		_got[channel] = list
		net.on(channel, func(d: Variant) -> void:
			if d is Dictionary:
				list.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"sale_engine":
			return await _check_engine("car_sale_selftest", SALE_CHECKS)
		"auct_engine":
			return await _check_engine("auctions_selftest", AUCT_CHECKS)
		"sale_refused":
			return await _check_refused("car_sales", "car_sale", "car_sale_state", "car_sale_result", [
				{"op": "offer", "car": "selftest_car", "to": 0, "price": 100}, {"op": "accept", "id": 999999, "pay": "cash"},
				{"op": "pay", "id": "f0", "amount": 1}, {"op": "all", "id": "f0", "amount": 1}, {"op": "claim", "id": "f0"}])
		"auct_refused":
			return await _check_refused("auctions", "auctions", "auctions_state", "auctions_result", [
				{"op": "bid", "id": "a0", "amount": 100}, {"op": "put_car", "car": "selftest_car", "reserve": 1, "minutes": 60},
				{"op": "put_goods", "slot": -1, "item": "selftest", "reserve": 1, "minutes": 60},
				{"op": "city_car", "car": "selftest_car", "minutes": 60}, {"op": "city_goods", "slot": -1, "minutes": 60},
				{"op": "collect", "id": "a0"}, {"op": "withdraw", "id": "a0"}])
		"sale_window":
			return await _check_window()
		"auct_walk", "auct_long":
			return await _on_phone(check)
	return _fail("no car sale or auction check named " + check)


func _check_engine(ask: String, want: Array) -> Dictionary:
	var channel := ask + "_result"
	var since := (_got[channel] as Array).size()
	if not net.request(ask, {}):
		return _fail("could not ask %s (RP not active)" % ask)
	if not await _wait_for(_got[channel], since):
		return _fail("no %s within %.0f s (server without the module?)" % [channel, WAIT])
	var d: Dictionary = _got[channel][since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String(r.get("name", "")))
		if not bool(r.get("ok", false)):
			return _fail("%s: %s" % [r.get("name", "?"), r.get("detail", "")], d)
	for check: String in want:
		if not seen.has(check):
			return _fail("the server did not run %s" % check, d)
	return _pass("all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_refused(feature: String, ask: String, state: String, result: String, asks: Array) -> Dictionary:
	if not net.feature_on(feature):
		var since := (_got[state] as Array).size()
		net.request(ask, {"op": "state"})
		if not await _wait_for(_got[state], since):
			return _fail("no %s within %.0f s" % [state, WAIT])
		if bool((_got[state][since] as Dictionary).get("ok", true)):
			return _fail("%s is off and the server still answers" % feature, _got[state][since])
		return _pass("off: the server says so")
	var player = hood.player()
	var before: int = GameState.cash_count(player) if player != null else 0
	for data: Dictionary in asks:
		await get_tree().create_timer(0.5, true, false, true).timeout
		var since := (_got[result] as Array).size()
		net.request(ask, data)
		if not await _wait_for(_got[result], since):
			return _fail("no %s for %s within %.0f s" % [result, data, WAIT])
		if bool((_got[result][since] as Dictionary).get("ok", true)):
			return _fail("%s was not refused" % str(data), _got[result][since])
	var after: int = GameState.cash_count(player) if player != null else 0
	if after != before:
		return _fail("the refusals changed the pocket cash from %d to %d" % [before, after])
	return _pass("%d wrong asks refused, and they cost nothing" % asks.size())


# ------------------------------------------------------------------ the car sale window

func _check_window() -> Dictionary:
	var view := _view(SALE_META)
	if view == null:
		return _fail("views/car_sales.gd is not loaded")
	var state := {"ok": true, "offer": 0, "parts": true, "deposit_share": 0.25, "payments": 50, "minutes": 1440,
		"cars": [{"node": "c1", "name": LONG, "plate": "ABC 1234", "why": ""}, {"node": "c2", "name": LONG, "plate": "ABC 1235",
			"why": "Pay off its finance first."}],
		"people": [{"peer": 2, "name": LONG_NAME}, {"peer": 3, "name": LONG_NAME}],
		"debts": [{"id": "f1", "name": LONG, "mine": true, "owed": BIG, "next": 999999, "payments": 5, "stage": "late", "minutes": 24},
			{"id": "f2", "name": LONG, "mine": false, "owed": BIG, "next": 999999, "payments": 5, "stage": "take", "minutes": 0}]}
	var offer := {"id": 1, "car": LONG, "plate": "ABC 1234", "by": LONG_NAME, "price": BIG, "fuel": 100, "trunk": 99,
		"upgrades": ["Engine: Stage 3", "Brakes: Stage 3", "Tyres: Sport", "Spoiler: Carbon wing"], "parts": true,
		"deposit": BIG, "count": 50, "per": BIG, "minutes": 1440}
	var waiting: Dictionary = state.duplicate(true)
	waiting["offer"] = 1
	var bad: Array[String] = []
	for page: Array in [
			["front", state, {}, "", "", ["Title", "Car_c1", "Car_c2", "Why_c2", "Debts", "Close"]],
			["sell", state, {}, "sell", "c1", ["Title", "Ask", "Who_2", "Who_3", "Price", "Parts", "Terms", "Send", "Back"]],
			["offer", state, offer, "", "", ["OfferTitle", "OfferBy", "OfferUps", "OfferFuel", "OfferOwed", "OfferParts", "Cash", "Bank", "Refuse"]],
			["waiting", waiting, {}, "", "", ["WaitTitle", "WaitLine", "Stop"]],
			["signing", state, {"id": 1, "signing": 6}, "", "", ["WaitTitle", "WaitLine", "Stop"]],
			["debts", state, {}, "debts", "", ["Title", "Debt_f1", "Debt_f2", "Back"]],
			["my debt", state, {}, "debt", "f1", ["Title", "Owed", "Stage", "Do_pay", "Do_all", "Back"]],
			["their debt", state, {}, "debt", "f2", ["Title", "Owed", "Stage", "Do_claim", "Back"]]]:
		view.call(&"preview", page[1], page[2], page[3], page[4])
		await get_tree().create_timer(0.5).timeout
		var w: Variant = UIManager.find_window(SALE_WINDOW)
		if not w is Node or not bool((w as Node).get(&"is_open")):
			bad.append("%s: the window does not open" % page[0])
			break
		for id: String in page[5]:
			_seen((w as Node).find_child(id, true, false), "%s: %s" % [page[0], id], bad)
		if page[0] == "my debt":
			var pay := (w as Node).find_child("Do_pay", true, false) as Button
			if pay != null:
				pay.pressed.emit()
				await get_tree().create_timer(0.2).timeout
				pay = (w as Node).find_child("Do_pay", true, false) as Button
				if pay == null or not pay.text.ends_with("?"):
					bad.append("one press on PAY does not ask first")
	view.call(&"preview", {})
	return _done(bad, "8 pages, every control on the screen and whole")


## On the screen, with a size, and whole.
func _seen(node: Variant, what: String, bad: Array[String]) -> void:
	var c := node as Control
	if c == null or not c.is_visible_in_tree():
		bad.append("%s is not shown" % what)
		return
	if c.size.x < 8.0 or c.size.y < 8.0:
		bad.append("%s is %s" % [what, c.size])
	var need := c.get_combined_minimum_size()
	if c.size.x + 1.0 < need.x or c.size.y + 1.0 < need.y:
		bad.append("%s is cut: %s of %s" % [what, c.size, need])
	if not c.get_viewport_rect().grow(1.0).encloses(c.get_global_rect()):
		bad.append("%s is off the screen at %s" % [what, c.get_global_rect()])


# ------------------------------------------------------------------ on the phone

func _on_phone(check: String) -> Dictionary:
	var eco := _eco()
	if eco == null or eco.call(&"_phone") == null or eco.call(&"_layout") == null or eco.call(&"_bank") == null:
		return _skip("the phone, its layout or the Economy app isn't here")
	if _view(AUCT_META) == null:
		return _fail("views/auctions.gd is not loaded")
	var was_open: bool = bool(eco.call(&"_phone").get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await get_tree().create_timer(0.8).timeout
	if not bool(eco.call(&"_phone").get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var bad: Array[String] = []
	var walked: Array = []
	await eco.call(&"_open_app")
	if check == "auct_walk":
		await _walk(eco, bad, walked)
	else:
		await _long(eco, bad, walked)
	eco.call(&"_phone").call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return _done(bad, "%d screens, every one on the screen and nothing cut" % walked.size())


func _walk(eco: Object, bad: Array[String], walked: Array) -> void:
	await eco.call(&"_press", "Market", "market", "Market", bad, walked)
	var list: Node = eco.call(&"_bank").call(&"shown_list")
	var btn: Node = list.find_child("Auctions", true, false) if list != null else null
	if not net.feature_on("auctions"):
		if btn != null:
			bad.append("auctions are off and the Market has their button")
		return
	await eco.call(&"_press", "Auctions", "auctions", "Auctions", bad, walked)
	await get_tree().create_timer(1.5).timeout   # the server's answer
	for step: Array in [["Cars", "Cars"], ["Goods", "Goods"], ["Mine", "Your lots"], ["Put", "Put something up"]]:
		await eco.call(&"_press", step[0], "auctions", step[1], bad, walked)
		await eco.call(&"_back_to", "auctions", bad)
	await eco.call(&"_back_to", "market", bad)


func _long(eco: Object, bad: Array[String], walked: Array) -> void:
	var bank: Object = eco.call(&"_bank")
	var view := _view(AUCT_META)
	for near: bool in [true, false]:
		view.call(&"preview", _made_up(near))
		bank.call(&"_go", "auctions")
		await eco.call(&"_look", "auctions", "Auctions", bad, walked)
		for screen: String in ["cars", "goods", "mine", "put", "put_cars", "put_goods", "city"]:
			view.call(&"_go", screen)
			await eco.call(&"_look", "auctions", "", bad, walked)
		for lot: Dictionary in _made_up(near)["lots"]:
			view.call(&"_go", "cars")
			view.call(&"_open", String(lot["id"]))
			await eco.call(&"_look", "auctions", "", bad, walked)
			var list: Node = bank.call(&"shown_list")
			var bid: Button = list.find_child("Bid", true, false) as Button if list != null else null
			var may: bool = String(lot["id"]) == "a1"
			if (bid != null) != may:
				bad.append("lot %s: bidding is %s" % [lot["id"], "shown" if bid != null else "not shown"])
			if bid != null and may:
				bid.pressed.emit()
				await eco.call(&"_look", "auctions", "", bad, walked)
				if not String(eco.call(&"_all_text")).contains("?"):
					bad.append("one press on the bid does not ask first")
		for op: String in ["put_car", "city_car"]:
			view.call(&"_terms", {"op": op, "data": {"car": "c1"}, "name": LONG})
			await eco.call(&"_look", "auctions", "", bad, walked)
	view.call(&"preview", {})
	bank.call(&"_go", "home")


func _made_up(near: bool) -> Dictionary:
	var bids: Array = []
	for i in 10:
		bids.append({"amount": BIG - i, "ago": 100 * i, "mine": i == 1})
	var lot := {"id": "a1", "kind": "car", "city": false, "name": LONG, "lines": ["Engine: Stage 3", "Brakes: Stage 3", "Tyres: Sport"],
		"state": "open", "left": 604799, "bid": BIG, "next": BIG, "met": false, "lead": false, "mine": false, "reserve": -1, "bids": bids}
	var lots: Array = []
	for change: Dictionary in [{}, {"id": "a2", "lead": true, "met": true}, {"id": "a3", "mine": true, "reserve": BIG},
			{"id": "a4", "mine": true, "city": true, "bid": 0, "bids": [], "reserve": BIG},
			{"id": "a5", "state": "sold", "lead": true, "left": 0}, {"id": "a6", "state": "unsold", "mine": true, "bid": 0, "bids": [],
			"kind": "goods", "lines": [], "left": 0}]:
		var row: Dictionary = lot.duplicate(true)
		row.merge(change, true)
		lots.append(row)
	return {"ok": true, "near": near, "bank": BIG, "lengths": [15, 60, 240], "lots": lots, "police": true,
		"sell": {"cars": [{"node": "c1", "name": LONG, "why": ""}, {"node": "c2", "name": LONG, "why": "Pay off its finance first."}],
			"goods": [{"slot": 0, "item": "x", "name": "20 " + LONG}]},
		"city": {"cars": [{"node": "c3", "name": LONG}], "goods": [{"slot": 1, "name": LONG}]}}


# ------------------------------------------------------------------ helpers

func _view(meta: StringName) -> Object:
	var view: Variant = Engine.get_meta(meta) if Engine.has_meta(meta) else null
	return view as Object if view is Object and is_instance_valid(view) else null


func _eco() -> Object:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	var node: Variant = (views as Dictionary).get("selftest_phone_economy") if views is Dictionary else null
	return node as Object if node is Object else null


func _wait_for(list: Array, since: int) -> bool:
	var waited := 0.0
	while list.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	return list.size() > since


func _done(bad: Array[String], good: String) -> Dictionary:
	return _pass(good) if bad.is_empty() else _fail("; ".join(PackedStringArray(bad)))


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
