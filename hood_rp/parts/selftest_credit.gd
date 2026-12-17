extends Node
## Tester checks for credit and loans (J52; server modules/credit.gd, docs/credit.md, screens and windows in views/credit.gd),
## run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE).
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Nothing is lent or paid: the rules run on scratch books, the windows and screens on made-up answers.
##
## Checks:
##   credit_engine    credit_selftest: the server's rules on scratch books all pass (ENGINE_CHECKS; worst_case is the most
##                    somebody can keep by borrowing and never coming back).
##   credit_refused   a bank loan away from the counter, made-up terms, a loan to nobody, answers nobody asked for and paying
##                    what isn't yours are refused and cost nothing. While `credit` is off: the state says so.
##   credit_windows   the clerk's terms, the offer you write, the offer you get, the question for your record and a record:
##                    every line and button on the screen.
##   credit_walk      on: Agreements has the Loans button, its four screens open and Back comes back. Off: no button.
##   credit_long      every state of a loan, as borrower and as lender, with the longest texts: nothing cut, every step asks first.
##
## Uses the walking helpers of parts/selftest_phone_economy.gd (_open_app, _look, _press, _back_to, _all_text).

const CHECKS := ["credit_engine", "credit_refused", "credit_windows", "credit_walk", "credit_long"]
const ENGINE_CHECKS := ["terms", "history", "worst_case", "pool", "kept", "early", "late", "player_late", "record", "offers",
	"dirty", "crash_cash", "crash_bank", "restart"]
const FEATURE := "credit"
const VIEW_META := &"hood_rp_credit"
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0
const LONG := "Maximiliano Featherstonehaugh"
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
	for pair: Array in [["credit_selftest_result", _engine], ["credit_state", _states], ["credit_result", _answers]]:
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
		"credit_engine":
			return await _check_engine()
		"credit_refused":
			return await _check_refused()
		"credit_windows":
			return await _check_windows()
		"credit_walk", "credit_long":
			return await _on_phone(check)
	return _fail("no credit check named " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("credit_selftest", {}):
		return _fail("could not ask credit_selftest (RP not active)")
	if not await _wait_for(_engine, since):
		return _fail("no credit_selftest_result within %.0f s (server without modules/credit.gd?)" % WAIT)
	var d: Dictionary = _engine[since]
	var seen: Array = []
	var worst := ""
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String(r.get("name", "")))
		if not bool(r.get("ok", false)):
			return _fail("%s: %s" % [r.get("name", "?"), r.get("detail", "")], d)
		if String(r.get("name", "")) == "worst_case":
			worst = String(r.get("detail", ""))
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's loan checks all pass: %s. Worst case: %s" % [", ".join(PackedStringArray(seen)), worst], d)


func _check_refused() -> Dictionary:
	if not net.feature_on(FEATURE):
		var since := _states.size()
		net.request("credit", {"op": "state"})
		if not await _wait_for(_states, since):
			return _fail("no credit_state within %.0f s" % WAIT)
		if bool((_states[since] as Dictionary).get("ok", true)):
			return _fail("credit is off and the server still answers", _states[since])
		return _pass("off: the server says there are no loans")
	var player = hood.player()
	var before: int = GameState.cash_count(player) if player != null else 0
	for ask: Dictionary in [{"op": "bank", "amount": 7, "total": 7}, {"op": "bank", "amount": "500"},
			{"op": "offer", "to": 999999, "amount": 10, "charge": 0, "payments": 1, "minutes": 84},
			{"op": "offer", "to": 999999, "amount": -10, "charge": 0, "payments": 1, "minutes": 84}, {"op": "ask", "to": 999999},
			{"op": "answer", "id": "o0", "yes": true}, {"op": "agree", "id": "o0", "total": 1}, {"op": "pay", "id": "l0", "amount": 1},
			{"op": "all", "id": "l0", "amount": 1}, {"op": "got", "id": "l0", "amount": 1}, {"op": "forgive", "id": "l0"}]:
		await get_tree().create_timer(0.5, true, false, true).timeout   # one request of a kind per 0.4 s
		var since := _answers.size()
		net.request("credit", ask)
		if not await _wait_for(_answers, since):
			return _fail("no credit_result for %s within %.0f s" % [ask, WAIT])
		if bool((_answers[since] as Dictionary).get("ok", true)):
			return _fail("%s was not refused" % str(ask), _answers[since])
	var after: int = GameState.cash_count(player) if player != null else 0
	if after != before:
		return _fail("the refusals changed the pocket cash from %d to %d" % [before, after])
	return _pass("made-up terms, a loan to nobody, answers nobody asked for and loans that aren't yours are refused, and cost nothing")


# ------------------------------------------------------------------ the windows

func _check_windows() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/credit.gd is not loaded")
	for id: StringName in [&"hood_rp_loan", &"hood_rp_loan_ask"]:
		var w: Variant = UIManager.find_window(id)
		if w is Object and bool((w as Object).get(&"is_open")):
			return _skip("a loan window is in use")
	var record := {"kept_bank": 3, "closed": 1, "kept": 12, "late": 2, "missed": 4, "open": 5, "owed": BIG, "behind": 20,
		"rows": _record_rows()}
	var terms := {"amount": 1000, "charge": 100, "total": 1100, "per": 275, "count": 4}
	var bad: Array[String] = []
	view.call(&"preview", _made_up())
	# [window, its view, buttons, texts]
	for step: Array in [
			["mine", {"view": "bank", "pick": 0, "why": ""}, ["Sum0", "Sum1", "Sum2", "Agree", "Done"],
				[_money(500), _money(50), _money(110), _money(550), "84 min"]],
			["mine", {"view": "lend", "to": 0, "why": "Stand next to each other."}, ["Field_amount", "Field_charge", "Field_payments",
				"Field_minutes", "Offer", "Done"], ["Stand next"]],
			["mine", {"view": "wait"}, ["Back"], []],
			["mine", {"view": "record", "face": LONG, "record": record}, ["Done"], [LONG, "12", _money(BIG)]],
			["asked", terms.merged({"view": "offer", "id": "o0", "face": LONG, "minutes": 84}), ["Agree", "No"],
				[LONG, _money(1000), _money(100), _money(275), _money(1100), "84 min"]],
			["asked", {"view": "ask", "id": "o0", "face": LONG}, ["Agree", "No"], [LONG]]]:
		var what := "%s/%s" % [step[0], (step[1] as Dictionary)["view"]]
		view.call(&"preview_window", step[0], step[1])
		await get_tree().create_timer(0.6).timeout
		var box: Variant = view.get(&"_mine_box" if String(step[0]) == "mine" else &"_ask_box")
		if not box is Control or not is_instance_valid(box) or not (box as Control).is_visible_in_tree():
			bad.append("%s does not open" % what)
			continue
		for name_in: String in step[2]:
			_seen((box as Node).find_child(name_in, true, false), "%s %s" % [what, name_in], bad)
		var texts := ""
		for label: Node in (box as Node).find_children("*", "Label", true, false):
			if not label.is_queued_for_deletion():
				texts += (label as Label).text + "\n"
				if not _scrolls(label):
					_seen(label, "%s '%s'" % [what, (label as Label).text], bad)
		for button: Node in (box as Node).find_children("*", "Button", true, false):
			texts += (button as Button).text + "\n"
		for want: String in step[3]:
			if not texts.contains(want):
				bad.append("%s doesn't show %s" % [what, want])
	view.call(&"preview", {})
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)))
	return _pass("the clerk's terms, both sides of an offer, the question for a record and a record are all on the screen")


func _money(amount: int) -> String:
	return GameState.format_money(amount)


## In a list that scrolls a line may be below the edge.
func _scrolls(node: Node) -> bool:
	var at := node.get_parent()
	while at != null:
		if at is ScrollContainer and at.get_parent() is VBoxContainer:
			return true
		if at is Window or at is CanvasLayer:
			return false
		at = at.get_parent()
	return false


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
	var view := _view()
	if view == null:
		return _fail("views/credit.gd is not loaded")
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
	if check == "credit_walk":
		await _walk(eco, bad, walked)
	else:
		await _long(eco, view, bad, walked)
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
	var btn: Node = list.find_child("Loans", true, false) if list != null else null
	if not net.feature_on(FEATURE):
		if btn != null:
			bad.append("credit is off and Agreements has the Loans button")
		return
	await eco.call(&"_press", "Loans", "credit", "Loans", bad, walked)
	await get_tree().create_timer(1.0).timeout
	for screen: Array in [["Loan_owe", "You owe"], ["Loan_lent", "You lent"], ["Loan_bank", "Bank loan"],
			["Loan_record", "Your loan record"]]:
		await eco.call(&"_press", screen[0], "credit", screen[1], bad, walked)
		await eco.call(&"_back_to", "credit", bad)
		await eco.call(&"_look", "credit", "Loans", bad, walked)
	await eco.call(&"_back_to", "agreements", bad)


func _long(eco: Object, view: Object, bad: Array[String], walked: Array) -> void:
	var bank: Object = eco.call(&"_bank")
	bank.call(&"show_made_up", {"bank": {"ok": true, "pocket": BIG, "vault": BIG, "history": []}})
	view.call(&"preview", _made_up())
	bank.call(&"_go", "agreements")
	await eco.call(&"_look", "agreements", "Agreements", bad, walked)
	bank.call(&"_go", "credit")
	await eco.call(&"_look", "credit", "Loans", bad, walked)
	for screen: String in ["bank", "owe", "lent", "record"]:
		view.call(&"preview_screen", screen)
		bank.call(&"_refresh", true)
		await eco.call(&"_look", "credit", "", bad, walked)
	# [loan, its buttons]: the last payment is the same as all of it
	for step: Array in [["ok", ["Loan_pay", "Loan_all"]], ["due", ["Loan_pay", "Loan_all"]], ["late", ["Loan_pay", "Loan_all"]],
			["closed", ["Loan_pay", "Loan_all"]], ["last", ["Loan_all"]], ["lent", ["Loan_got", "Loan_forgive"]], ["gone", []]]:
		view.call(&"preview_screen", "loan", step[0])
		bank.call(&"_refresh", true)
		await eco.call(&"_look", "credit", "", bad, walked)
		var found: Array = []
		for btn: Variant in bank.call(&"screen_rows"):
			found.append(String((btn as Node).name))
		if found != step[1]:
			bad.append("%s has the buttons %s, want %s" % [step[0], found, step[1]])
		for button: String in step[1]:
			await _asks_first(eco, bank, button, bad, walked)
	view.call(&"preview", {})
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
	await eco.call(&"_look", "credit", "", bad, walked)
	if not String(eco.call(&"_all_text")).contains("?"):
		bad.append("one press on %s does not ask first" % button)


func _record_rows() -> Array:
	var rows: Array = []
	for what: String in ["kept", "early", "late", "missed", "closed", "forgiven"]:
		rows.append({"days": 365, "kind": "bank" if what == "closed" else "player", "what": what, "amount": BIG})
		rows.append({"days": 0, "kind": "bank", "what": what, "amount": 500})
	return rows


func _made_up() -> Dictionary:
	var loans: Array = []
	for stage: String in ["ok", "due", "late", "closed", "last", "lent"]:
		loans.append({"id": stage, "side": "lent" if stage == "lent" else "owe", "kind": "bank" if stage == "closed" else "player",
			"name": LONG, "amount": BIG, "charge": BIG, "owed": 999 if stage == "last" else BIG, "next": 999, "payments": 20,
			"count": 20, "stage": "ok" if stage == "last" or stage == "lent" else stage, "behind": 20, "minutes": 1440, "every": 1440})
	var offers: Array = []
	for amount: int in [500, 250, 100]:
		offers.append({"amount": amount, "charge": amount / 10, "total": amount + amount / 10, "per": (amount + amount / 10) / 5, "count": 5})
	return {"ok": true, "loans": loans, "bank": {"why": "", "limit": 500, "offers": offers, "every": 84, "late": 24, "city": 5,
		"city_need": 6, "pay": 4999, "pay_need": 5000, "bills": 999, "finance": 99},
		"record": {"kept_bank": 99, "closed": 9, "kept": 99, "late": 9, "missed": 99, "open": 6, "owed": BIG, "behind": 99,
			"rows": _record_rows()}, "limits": {"most": 100000, "charge": 0.5}}


# ------------------------------------------------------------------ helpers

func _view() -> Object:
	var view: Variant = Engine.get_meta(VIEW_META) if Engine.has_meta(VIEW_META) else null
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


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
