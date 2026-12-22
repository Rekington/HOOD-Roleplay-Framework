extends Node
## Tester checks for insurance (J51; server modules/insurance.gd, docs/insurance.md, screens in views/bank_app.gd), run by
## parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The engine and the long texts are checked whether `insurance` is on or off; nothing is bought or claimed.
##
## Checks:
##   insurance_engine    insurance_selftest: the server's rules on scratch books all pass (ENGINE_CHECKS).
##   insurance_refused   paying, cancelling and claiming something that isn't yours, and insuring a made up car, are
##                       refused and cost nothing. While `insurance` is off: the state says so.
##   insurance_walk      on: Agreements has the Insurance button, its four screens open, fit, and Back comes back. Off: no
##                       button.
##   insurance_long      every screen with the longest texts and every claim state: nothing cut, every button on the
##                       screen; take out, pay, cancel and claim ask before they do anything.
##
## Uses the walking helpers of parts/selftest_phone_economy.gd (_open_app, _look, _press, _back_to, _all_text).

const CHECKS := ["insurance_engine", "insurance_refused", "insurance_walk", "insurance_long"]
const ENGINE_CHECKS := ["terms", "premiums", "excess", "before_cover", "proof_of_loss", "double_claim", "car_returns", "caps",
	"home_fund", "no_profit", "restart", "settings"]
const FEATURE := "insurance"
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
	for pair: Array in [["insurance_selftest_result", _engine], ["insurance_state", _states], ["insurance_result", _answers]]:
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
		"insurance_engine":
			return await _check_engine()
		"insurance_refused":
			return await _check_refused()
		"insurance_walk", "insurance_long":
			return await _on_phone(check)
	return _fail("no insurance check named " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("insurance_selftest", {}):
		return _fail("could not ask insurance_selftest (RP not active)")
	if not await _wait_for(_engine, since):
		return _fail("no insurance_selftest_result within %.0f s (server without modules/insurance.gd?)" % WAIT)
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
	return _pass("the server's insurance checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_refused() -> Dictionary:
	if not net.feature_on(FEATURE):
		var since := _states.size()
		net.request("insurance", {"op": "state"})
		if not await _wait_for(_states, since):
			return _fail("no insurance_state within %.0f s" % WAIT)
		if bool((_states[since] as Dictionary).get("ok", true)):
			return _fail("insurance is off and the server still answers", _states[since])
		return _pass("off: the server says there is no insurer")
	var player = hood.player()
	var before: int = GameState.cash_count(player) if player != null else 0
	for ask: Dictionary in [{"op": "pay", "id": "p0"}, {"op": "cancel", "id": "p0"}, {"op": "claim", "id": "c0"},
			{"op": "take", "kind": "car", "ref": "selftest_car", "premium": 1}, {"op": "take", "kind": "boat", "ref": "x"}]:
		await get_tree().create_timer(0.5, true, false, true).timeout   # one request of a kind per 0.4 s
		var since := _answers.size()
		net.request("insurance", ask)
		if not await _wait_for(_answers, since):
			return _fail("no insurance_result for %s within %.0f s" % [ask, WAIT])
		if bool((_answers[since] as Dictionary).get("ok", true)):
			return _fail("%s was not refused" % str(ask), _answers[since])
	var after: int = GameState.cash_count(player) if player != null else 0
	if after != before:
		return _fail("the refusals changed the pocket cash from %d to %d" % [before, after])
	return _pass("paying, cancelling, claiming and insuring what isn't yours are refused, and cost nothing")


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
	if check == "insurance_walk":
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
	var btn: Node = list.find_child("Insurance", true, false) if list != null else null
	if not net.feature_on(FEATURE):
		if btn != null:
			bad.append("insurance is off and Agreements has its button")
		return
	await eco.call(&"_press", "Insurance", "insurance", "Insurance", bad, walked)
	for step: Array in [["Cover", "ins_cover", "Your cover"], ["Claims", "ins_claims", "Claims"],
			["InsureCar", "ins_cars", "Insure a car"], ["InsureHome", "ins_homes", "Insure a home"]]:
		await eco.call(&"_press", step[0], step[1], step[2], bad, walked)
		await eco.call(&"_back_to", "insurance", bad)
	await eco.call(&"_back_to", "agreements", bad)


func _long(eco: Object, bad: Array[String], walked: Array) -> void:
	var bank: Object = eco.call(&"_bank")
	bank.call(&"show_made_up", _made_up())
	for step: Array in [["insurance", "Insurance"], ["ins_cover", "Your cover"], ["ins_claims", "Claims"],
			["ins_cars", "Insure a car"], ["ins_homes", "Insure a home"]]:
		bank.call(&"_go", step[0])
		await eco.call(&"_look", step[0], step[1], bad, walked)
	for step: Array in [["ins_policy", "p0", ["Ins_pay", "Ins_cancel"]], ["ins_policy", "p1", ["Ins_cancel"]],
			["ins_car", "car", ["Ins_take"]], ["ins_home", "home", ["Ins_take"]], ["ins_claim", "c0", []], ["ins_claim", "c1", []],
			["ins_claim", "c2", ["Ins_claim"]], ["ins_claim", "c3", []], ["ins_claim", "c4", []], ["ins_claim", "c5", []],
			["ins_claim", "c6", []]]:
		bank.call(&"_open_ins", step[0], step[1])
		await eco.call(&"_look", step[0], "", bad, walked)
		for button: String in step[2]:
			await _asks_first(eco, bank, button, String(step[0]), bad, walked)
		var found: Array = []
		for btn: Variant in bank.call(&"screen_rows"):
			found.append(String((btn as Node).name))
		if found.size() != (step[2] as Array).size():
			bad.append("%s %s has the buttons %s, want %s" % [step[0], step[1], found, step[2]])
	bank.call(&"_open_ins", "ins_policy", "p0")   # the second press sends, and then nothing can be pressed
	for i in 2:
		await eco.call(&"_look", "ins_policy", "", bad, walked)
		var pay: Button = (bank.call(&"shown_list") as Node).find_child("Ins_pay", true, false) as Button
		if pay != null:
			pay.pressed.emit()
	await eco.call(&"_look", "ins_policy", "", bad, walked)
	if not String(eco.call(&"_all_text")).contains("Sent...") or not (bank.call(&"screen_rows") as Array).is_empty():
		bad.append("a paid policy doesn't wait with Sent... and no buttons")
	bank.call(&"show_made_up", {})
	bank.call(&"_go", "home")


## One press must ask and nothing else; the question still fits.
func _asks_first(eco: Object, bank: Object, button: String, mode: String, bad: Array[String], walked: Array) -> void:
	var list: Node = bank.call(&"shown_list")
	var btn: Button = list.find_child(button, true, false) as Button if list != null else null
	if btn == null:
		bad.append("%s has no %s button" % [mode, button])
		return
	btn.pressed.emit()
	await eco.call(&"_look", mode, "", bad, walked)
	var text := String(eco.call(&"_all_text"))
	if not text.contains("Sure?") and not text.contains("Pay $"):
		bad.append("one press on %s does not ask first" % button)


func _made_up() -> Dictionary:
	var policy := {"id": "p0", "kind": "car", "name": LONG, "detail": "WWW 888", "cover": BIG, "excess": BIG, "premium": BIG,
		"hours": 23, "due": true, "can_pay": true, "starts": 0}
	var far: Dictionary = policy.duplicate()
	far.merge({"id": "p1", "kind": "home", "hours": 670, "due": false, "can_pay": false, "starts": 15}, true)
	var claims: Array = []
	var states := ["report", "wait", "ready", "ready", "checking", "paid", "refused"]
	for i in states.size():
		claims.append({"id": "c%d" % i, "kind": "car", "name": LONG, "cause": ["theft", "wreck", "break_in"][i % 3],
			"state": states[i], "amount": BIG, "why": "You reached your claim limit for now." if i == 3 else "", "minutes": 30,
			"days": 7, "items": [{"name": LONG, "count": 99}] if i % 3 == 2 else [], "back_for": BIG if i == 5 else 0})
	var offer := {"ref": "car", "name": LONG, "detail": "WWW 888", "value": BIG, "cover": BIG, "excess": BIG, "premium": BIG,
		"why": ""}
	var refused: Dictionary = offer.duplicate()
	refused.merge({"ref": "other", "why": "Pay the insurer back first."}, true)
	var home: Dictionary = offer.duplicate()
	home.merge({"ref": "home", "detail": ""}, true)
	return {"bank": {"ok": true, "pocket": BIG, "vault": BIG, "history": []},
		"insurance": {"ok": true, "cover": [policy, far], "cars": [offer, refused], "homes": [home], "claims": claims,
			"claims_left": 2, "money_left": BIG, "cap_days": 7, "fund": BIG, "wait": 15, "period": 7}}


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
