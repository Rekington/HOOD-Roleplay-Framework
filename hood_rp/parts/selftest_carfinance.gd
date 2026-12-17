extends Node
## Tester checks for car finance (J53; server modules/car_finance.gd, docs/car_finance.md, the dealer's button in
## views/car_finance.gd, the screens in views/bank_app.gd), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE).
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Nothing is bought or paid: the rules run on scratch books, the windows on made-up answers.
##
## Checks:
##   carfin_engine    car_finance_selftest: the server's rules on scratch books all pass (ENGINE_CHECKS).
##   carfin_refused   a made-up car, terms that aren't the server's, and paying what isn't yours are refused and cost
##                    nothing. While `car_finance` is off: the state says so.
##   carfin_window    the dealer's window: no FINANCE button while off; with made-up terms it is there beside BUY, opens the
##                    terms over the photo, and every figure and AGREE are on the screen.
##   carfin_walk      on: Agreements has the Car finance button, its screen opens and Back comes back. Off: no button.
##   carfin_long      every state of an agreement with the longest texts: nothing cut, paying asks before it does anything.
##
## Uses the walking helpers of parts/selftest_phone_economy.gd (_open_app, _look, _press, _back_to, _all_text).

const CHECKS := ["carfin_engine", "carfin_refused", "carfin_window", "carfin_walk", "carfin_long"]
const ENGINE_CHECKS := ["terms", "missed", "paying_late", "paid_off", "taking", "held", "ways_out", "old_debt",
	"insurer_first", "no_profit", "restart", "settings"]
const FEATURE := "car_finance"
const WINDOW := &"car_dealer"
const VIEW_META := &"hood_rp_car_finance"
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0
const LONG := "Retired Euro Sedan of the Upper Heights"
const BIG := 99999999

var hood
var net: Node
var _on := false
var _engine: Array = []
var _states: Array = []
var _answers: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	for pair: Array in [["car_finance_selftest_result", _engine], ["car_finance_state", _states], ["car_finance_result", _answers]]:
		var list: Array = pair[1]
		net.on(String(pair[0]), func(d: Variant) -> void:
			if d is Dictionary:
				list.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"carfin_engine":
			return await _check_engine()
		"carfin_refused":
			return await _check_refused()
		"carfin_window":
			return await _check_window()
		"carfin_walk", "carfin_long":
			return await _on_phone(check)
	return _fail("no car finance check named " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("car_finance_selftest", {}):
		return _fail("could not ask car_finance_selftest (RP not active)")
	if not await _wait_for(_engine, since):
		return _fail("no car_finance_selftest_result within %.0f s (server without modules/car_finance.gd?)" % WAIT)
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
	return _pass("the server's car finance checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_refused() -> Dictionary:
	if not net.feature_on(FEATURE):
		var since := _states.size()
		net.request("car_finance", {"op": "state"})
		if not await _wait_for(_states, since):
			return _fail("no car_finance_state within %.0f s" % WAIT)
		if bool((_states[since] as Dictionary).get("ok", true)):
			return _fail("car finance is off and the server still answers", _states[since])
		return _pass("off: the server says there is no car finance")
	var player = hood.player()
	var before: int = GameState.cash_count(player) if player != null else 0
	for ask: Dictionary in [{"op": "buy", "car": "selftest_car", "deposit": 1, "per": 1, "total": 2},
			{"op": "buy", "car": "sedan", "deposit": 1, "per": 1, "total": 2}, {"op": "buy", "car": 7},
			{"op": "pay", "id": "f0", "amount": 1}, {"op": "all", "id": "f0", "amount": 1}]:
		await get_tree().create_timer(0.5, true, false, true).timeout   # one request of a kind per 0.4 s
		var since := _answers.size()
		net.request("car_finance", ask)
		if not await _wait_for(_answers, since):
			return _fail("no car_finance_result for %s within %.0f s" % [ask, WAIT])
		if bool((_answers[since] as Dictionary).get("ok", true)):
			return _fail("%s was not refused" % str(ask), _answers[since])
	var after: int = GameState.cash_count(player) if player != null else 0
	if after != before:
		return _fail("the refusals changed the pocket cash from %d to %d" % [before, after])
	return _pass("a made-up car, made-up terms and paying what isn't yours are refused, and cost nothing")


# ------------------------------------------------------------------ the dealer's window

func _check_window() -> Dictionary:
	var view: Variant = Engine.get_meta(VIEW_META) if Engine.has_meta(VIEW_META) else null
	if not view is Object or not is_instance_valid(view):
		return _fail("views/car_finance.gd is not loaded")
	var w: Variant = UIManager.find_window(WINDOW)
	if not w is Object:
		return _skip("the car dealer's window isn't registered")
	if bool((w as Object).get(&"is_open")):
		return _skip("the car dealer's window is in use")
	UIManager.open(WINDOW)
	(w as Node).set_process(false)   # it closes itself without a salesman beside us
	await get_tree().create_timer(0.8).timeout
	if not bool((w as Object).get(&"is_open")):
		return _skip("the car dealer's window does not stay open here")
	var bad: Array[String] = []
	var c: Dictionary = (view as Object).call(&"controls")
	if not net.feature_on(FEATURE) and c["button"] != null and (c["button"] as Button).is_visible_in_tree():
		bad.append("car finance is off and the dealer shows FINANCE")
	(view as Object).call(&"preview", _offers(String((w as Object).call(&"picked_id"))))
	await get_tree().create_timer(0.5).timeout
	c = (view as Object).call(&"controls")
	if c["button"] == null:
		bad.append("no FINANCE button in the dealer's window")
	else:
		_seen(c["button"], "FINANCE", bad)
		for pair: Array in [["BUY", &"_buy"], ["LEAVE", &"_leave"]]:
			var theirs: Variant = (w as Object).get(pair[1])
			if theirs is Button:
				_seen(theirs, String(pair[0]), bad)
		(c["button"] as Button).pressed.emit()
		await get_tree().create_timer(0.5).timeout
		_seen(c["terms"], "the terms", bad)
		_seen(c["agree"], "AGREE", bad)
		_seen(c["note"], "the line under the terms", bad)
		if (c["agree"] as Button).disabled:
			bad.append("AGREE can't be pressed")
		var texts := ""
		for label: Node in (c["terms"] as Node).find_children("*", "Label", true, false):
			if not label.is_queued_for_deletion():
				_seen(label, "'%s'" % (label as Label).text, bad)
				texts += (label as Label).text + "\n"
		for want: String in [GameState.format_money(7200), GameState.format_money(1800), GameState.format_money(594),
				GameState.format_money(7740), "10", "84 min"]:
			if not texts.contains(want):
				bad.append("the terms don't show %s" % want)
		(c["button"] as Button).pressed.emit()
		await get_tree().create_timer(0.3).timeout
		if (c["terms"] as Control).is_visible_in_tree():
			bad.append("HIDE TERMS does not hide them")
	(view as Object).call(&"preview", {})
	UIManager.close(WINDOW)
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)))
	return _pass("FINANCE stands beside BUY, and the price, deposit, payments, total and AGREE are all on the screen")


## Made-up terms for the car on show: the Sedan's figures.
func _offers(car_id: String) -> Dictionary:
	return {"ok": true, "why": "", "every": 84, "deals": [], "offers": [{"id": car_id, "name": "Sedan", "price": 7200,
		"deposit": 1800, "owed": 5940, "per": 594, "count": 10, "total": 7740}]}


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
	var was_open: bool = bool(eco.call(&"_phone").get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await get_tree().create_timer(0.8).timeout
	if not bool(eco.call(&"_phone").get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var bad: Array[String] = []
	var walked: Array = []
	await eco.call(&"_open_app")
	if check == "carfin_walk":
		await _walk(eco, bad, walked)
	else:
		await _long(eco, bad, walked)
	eco.call(&"_phone").call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)), {"walked": walked})
	return _pass("%d screens, every one on the screen and nothing cut" % walked.size(), {"walked": walked})


func _walk(eco: Object, bad: Array[String], walked: Array) -> void:
	await get_tree().create_timer(1.5).timeout   # the server's answers
	await eco.call(&"_press", "Agreements", "agreements", "Agreements", bad, walked)
	var list: Node = eco.call(&"_bank").call(&"shown_list")
	var btn: Node = list.find_child("Finance", true, false) if list != null else null
	if not net.feature_on(FEATURE):
		if btn != null:
			bad.append("car finance is off and Agreements has its button")
		return
	await eco.call(&"_press", "Finance", "finance", "Car finance", bad, walked)
	await eco.call(&"_back_to", "agreements", bad)


func _long(eco: Object, bad: Array[String], walked: Array) -> void:
	var bank: Object = eco.call(&"_bank")
	bank.call(&"show_made_up", _made_up())
	bank.call(&"_go", "finance")
	await eco.call(&"_look", "finance", "Car finance", bad, walked)
	# [agreement, its buttons]: at the pound it is paid there, and the last payment is the same as all of it
	for step: Array in [["ok", ["Fin_pay", "Fin_all"]], ["due", ["Fin_pay", "Fin_all"]], ["late", ["Fin_pay", "Fin_all"]],
			["take", ["Fin_pay", "Fin_all"]], ["held", []], ["old", ["Fin_pay", "Fin_all"]], ["last", ["Fin_all"]]]:
		bank.call(&"_open_deal", step[0])
		await eco.call(&"_look", "fin_deal", "", bad, walked)
		var found: Array = []
		for btn: Variant in bank.call(&"screen_rows"):
			found.append(String((btn as Node).name))
		if found != step[1]:
			bad.append("%s has the buttons %s, want %s" % [step[0], found, step[1]])
		for button: String in step[1]:
			await _asks_first(eco, bank, button, bad, walked)
	bank.call(&"_open_ins", "ins_claim", "c0")   # a claim that went to the bank first
	await eco.call(&"_look", "ins_claim", "", bad, walked)
	bank.call(&"show_made_up", {})
	bank.call(&"_go", "home")


## One press must ask and nothing else; the question still fits.
func _asks_first(eco: Object, bank: Object, button: String, bad: Array[String], walked: Array) -> void:
	var list: Node = bank.call(&"shown_list")
	var btn: Button = list.find_child(button, true, false) as Button if list != null else null
	if btn == null:
		bad.append("no %s button" % button)
		return
	btn.pressed.emit()
	await eco.call(&"_look", "fin_deal", "", bad, walked)
	var text := String(eco.call(&"_all_text"))
	if not text.contains("Pay $") or not text.contains("?"):
		bad.append("one press on %s does not ask first" % button)


func _made_up() -> Dictionary:
	var deals: Array = []
	for stage: String in ["ok", "due", "late", "take", "held", "old", "last"]:
		deals.append({"id": stage, "name": LONG, "price": BIG, "deposit": BIG, "total": BIG, "owed": 999 if stage == "last" else BIG,
			"next": 999, "payments": 50, "count": 50, "stage": "ok" if stage == "last" else stage, "minutes": 1440})
	return {"bank": {"ok": true, "pocket": BIG, "vault": BIG, "history": []},
		"finance": {"ok": true, "deals": deals, "offers": [], "why": "Pay your old car debt first.", "every": 84},
		"insurance": {"ok": true, "cover": [], "cars": [], "homes": [], "claims": [{"id": "c0", "kind": "car", "name": LONG,
			"cause": "wreck", "state": "paid", "amount": BIG, "lender": BIG, "why": "", "minutes": 0, "days": 0, "items": [],
			"back_for": BIG}], "claims_left": 2, "money_left": BIG, "cap_days": 7, "fund": BIG, "wait": 15, "period": 7}}


# ------------------------------------------------------------------ helpers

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


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
