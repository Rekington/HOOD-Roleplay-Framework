extends Node
## Tester checks for the bankers' talk (I3: hood_rp_server modules/banker_talk.gd, data/banker_lines.gd; client
## views/banker.gd), run by parts/selftest.gd. Copyright (c) 2026 Rekington. Same shape as
## parts/selftest_atm.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). The tester can't press a button in the game's dialogue window, so it reads each banker's tree
## (banker_lines {kind} -> banker_lines_state, the options as this player would get them) and runs options with
## banker_try {kind, option} (test: accounts only, the same code and checks as picking it in the talk).
##
## Checks (CHECKS, normal mode):
##   banker_options      the bank clerk's first buttons are exactly BANK_ROOT, the Lucky 14 cashier's LUCKY_ROOT (minus
##                       Crypto for police), each then Leave; every option a node offers exists in its own tree.
##   banker_legal_clean  no bank line, greeting or button uses a word of ILLEGAL_WORDS, no bank id is a Lucky 14 id
##                       (rpl_) and the other way round; bank actions are only vault, deposit, withdraw, shares,
##                       phone_buy; the Lucky 14's only stash. Gang Investments has no action (not open yet).
##   banker_cross_refused  a Lucky 14 option sent to the bank (banker_try bank rpl_show_vault) does nothing: no action,
##                       the bank's "Anything else" reply; and a bank option sent to the Lucky 14 likewise.
##   banker_teller_amount  "I'd like to deposit or withdraw." answers with Deposit, Withdraw and Something else; away
##                       from the clerk's counter Withdraw is refused ("Come up to the counter") and no amount window
##                       opens (skipped when we stand at the counter).
##   banker_show_vault   (last, it may move us) "Show me the vault." runs the stash action: run_tester.py brings us to
##                       the cashier (banker_lines_state.at) and the stash must open (stash_contents with rows, not
##                       closed); with no token or no cashier in the world, the server must refuse it away from the
##                       counter (stash_contents closed, away) and the check skips.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)` -> {status, detail, data}. parts/selftest.gd
## sets `step_fn` and `has_token` before each check.

const CHECKS := ["banker_options", "banker_legal_clean", "banker_cross_refused", "banker_teller_amount",
	"banker_show_vault"]
const SELFTEST_ARG := "--hood-rp-selftest="
const BANK_ROOT := ["rpb_money", "rpb_vault", "rpb_licences", "rpb_phones", "rpb_shares", "rpb_cards", "leave"]
const LUCKY_ROOT := ["rpl_stash_info", "rpl_show_vault", "rpl_crypto", "rpl_invest", "leave"]
## hood_rp_server data/banker_lines.gd ILLEGAL_WORDS: never in a bank line.
const ILLEGAL_WORDS := ["stash", "crypto", "coin", "kastel", "gang", "illegal", "lucky", "downstairs", "bet "]
const BANK_ACTIONS := ["vault", "deposit", "withdraw", "shares", "phone_buy"]
const LUCKY_ACTIONS := ["stash"]
const TIMEOUT := 6.0
const GAP := 0.4
const BRING_WAIT := 90.0

var hood
var net: Node
var step_fn: Callable
var has_token := false
var _on := false
var _tries: Array = []     # every banker_try_result
var _stash: Array = []     # every stash_contents
var _amounts: Array = []   # every teller_amount


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("banker_try_result", func(d: Variant) -> void:
			if d is Dictionary:
				_tries.append((d as Dictionary).duplicate(true)))
		net.on("stash_contents", func(d: Variant) -> void:
			if d is Dictionary:
				_stash.append((d as Dictionary).duplicate(true)))
		net.on("teller_amount", func(d: Variant) -> void: _amounts.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if net == null or not net.active:
		return _fail("RP is not active")
	match check:
		"banker_options":
			return await _check_options()
		"banker_legal_clean":
			return await _check_legal_clean()
		"banker_cross_refused":
			return await _check_cross()
		"banker_teller_amount":
			return await _check_teller_amount()
		"banker_show_vault":
			return await _check_show_vault()
	return _fail("no banker check named " + check)


# ------------------------------------------------------------------ checks

func _check_options() -> Dictionary:
	var bank := await tree("bank")
	var lucky := await tree("lucky14")
	var data := {"bank_root": _root_ids(bank), "lucky14_root": _root_ids(lucky)}
	if bank.is_empty() or lucky.is_empty():
		return _fail("no banker_lines_state for the bank or the Lucky 14 (server without banker_talk.gd?)", data)
	var want_lucky: Array = LUCKY_ROOT.duplicate()
	if _police():
		want_lucky.erase("rpl_crypto")
	var problems: Array[String] = []
	if _root_ids(bank) != BANK_ROOT:
		problems.append("bank buttons %s, expected %s" % [_root_ids(bank), BANK_ROOT])
	if _root_ids(lucky) != want_lucky:
		problems.append("Lucky 14 buttons %s, expected %s" % [_root_ids(lucky), want_lucky])
	for t: Dictionary in [bank, lucky]:
		var nodes: Dictionary = t.get("nodes", {})
		for id: String in nodes:
			for next: Variant in (nodes[id] as Dictionary).get("options", []):
				if not nodes.has(String(next)):
					problems.append("%s offers %s, which is not in its tree" % [id, next])
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("bank: %d buttons, Lucky 14: %d buttons; every next option exists" % [BANK_ROOT.size(),
		want_lucky.size()], data)


func _check_legal_clean() -> Dictionary:
	var bank := await tree("bank")
	var lucky := await tree("lucky14")
	if bank.is_empty() or lucky.is_empty():
		return _fail("no banker_lines_state for the bank or the Lucky 14")
	var problems: Array[String] = []
	var texts: Array = (bank.get("greet", []) as Array).duplicate()
	for id: String in (bank.get("nodes", {}) as Dictionary):
		var node: Dictionary = bank["nodes"][id]
		texts.append(String(node.get("label", "")))
		texts.append(String(node.get("line", "")))
		if id.begins_with("rpl_"):
			problems.append("the bank has the Lucky 14 option %s" % id)
		var action := String(node.get("action", ""))
		if action != "" and not BANK_ACTIONS.has(action):
			problems.append("bank option %s runs %s" % [id, action])
	for text: Variant in texts:
		var low := String(text).to_lower()
		for word: String in ILLEGAL_WORDS:
			if low.contains(word):
				problems.append("a bank line says \"%s\": %s" % [word.strip_edges(), String(text).left(60)])
	for id: String in (lucky.get("nodes", {}) as Dictionary):
		var node: Dictionary = lucky["nodes"][id]
		if id.begins_with("rpb_"):
			problems.append("the Lucky 14 has the bank option %s" % id)
		var action := String(node.get("action", ""))
		if action != "" and not LUCKY_ACTIONS.has(action):
			problems.append("Lucky 14 option %s runs %s" % [id, action])
	var invest: Dictionary = (lucky.get("nodes", {}) as Dictionary).get("rpl_invest", {})
	if invest.is_empty() or String(invest.get("action", "")) != "" or String(invest.get("line", "")) == "":
		problems.append("Gang Investments should explain itself and run nothing (not open yet)")
	if not problems.is_empty():
		return _fail("; ".join(problems), {"problems": problems})
	return _pass("the bank says nothing illegal; each banker runs only its own actions; Gang Investments only talks")


func _check_cross() -> Dictionary:
	var a := await _try("bank", "rpl_show_vault")
	await _wait(GAP)
	var b := await _try("lucky14", "rpb_withdraw")
	var data := {"bank_got_rpl": a, "lucky_got_rpb": b}
	if a.is_empty() or b.is_empty():
		return _fail("no banker_try_result (needs a test: account)", data)
	if String(a.get("action", "")) != "" or String(b.get("action", "")) != "":
		return _fail("an option of the other banker ran an action", data)
	return _pass("options of the other banker do nothing", data)


func _check_teller_amount() -> Dictionary:
	var money := await _try("bank", "rpb_money")
	var data := {"money": money}
	if money.is_empty():
		return _fail("no banker_try_result for rpb_money", data)
	if money.get("options", []) != ["rpb_deposit", "rpb_withdraw", "rpb_back"]:
		return _fail("\"deposit or withdraw\" offers %s" % [money.get("options")], data)
	var bank := await tree("bank")
	var at: Variant = bank.get("at", null)
	if at is Array and _distance_to(_vec(at)) < 3.0:
		return _skip("we stand at the clerk's counter: the away refusal can't be checked here", data)
	await _wait(GAP)
	var before := _amounts.size()
	var wd := await _try("bank", "rpb_withdraw")
	data["withdraw"] = wd
	await _wait(0.5)
	var banker = Engine.get_meta(&"hood_rp_banker") if Engine.has_meta(&"hood_rp_banker") else null
	if bool(wd.get("ok", true)) or not String(wd.get("line", "")).contains("counter"):
		return _fail("withdraw away from the counter: ok %s, line \"%s\"" % [wd.get("ok"), wd.get("line", "")], data)
	if _amounts.size() > before or (banker != null and bool(banker.call(&"amount_open"))):
		return _fail("the amount window was asked for away from the counter", data)
	return _pass("deposit or withdraw offers Deposit, Withdraw, Something else; away from the counter: %s" %
		String(wd.get("line", "")), data)


func _check_show_vault() -> Dictionary:
	if not net.feature_on("underground"):
		return _skip("underground is off on this server")
	var lucky := await tree("lucky14")
	var at: Variant = lucky.get("at", null)
	var data := {"at": at}
	var brought := false
	if at is Array and has_token and step_fn.is_valid():
		var spot := _vec(at)
		step_fn.call("bring", "%.2f %.2f %.2f" % [spot.x + 1.2, spot.y + 0.3, spot.z])
		brought = await _wait_for(func() -> bool: return _distance_to(spot) < 3.0, BRING_WAIT)
		await _wait(1.5)
	data["brought"] = brought
	var from := _stash.size()
	var r := await _try("lucky14", "rpl_show_vault")
	data["try"] = r
	if String(r.get("action", "")) != "stash":
		return _fail("\"Show me the vault.\" did not run the stash action", data)
	await _wait_for(func() -> bool: return _stash.size() > from, TIMEOUT)
	var got: Dictionary = _stash[from] if _stash.size() > from else {}
	data["stash"] = {"closed": got.get("closed"), "away": got.get("away"), "rows": got.has("rows")}
	if got.is_empty():
		return _fail("no stash_contents after Show me the vault", data)
	var open := got.has("rows") and not bool(got.get("closed", false))
	if brought:
		if not open:
			return _fail("at the cashier, Show me the vault did not open the stash", data)
		_close_stash()
		return _pass("at the cashier, Show me the vault opened the stash", data)
	if open:
		_close_stash()
		return _pass("Show me the vault opened the stash (we already stood at a cashier)", data)
	if not bool(got.get("closed", false)):
		return _fail("away from the cashier the stash answer was not a refusal", data)
	return _skip("not brought to a cashier (no token or no cashier in the world); away it is refused as it should be",
		data)


# ------------------------------------------------------------------ helpers

## The banker's tree as banker_lines_state ({} if no answer). Public: other selftest pieces may use it.
func tree(kind: String) -> Dictionary:
	var banker = Engine.get_meta(&"hood_rp_banker") if Engine.has_meta(&"hood_rp_banker") else null
	if banker == null or not banker.has_method(&"ask_lines"):
		return {}
	await _wait(GAP)
	banker.call(&"ask_lines", kind)
	await _wait_for(func() -> bool: return not (banker.call(&"lines", kind) as Dictionary).is_empty(), TIMEOUT)
	var t: Dictionary = banker.call(&"lines", kind)
	return t if bool(t.get("ok", false)) else {}


func _try(kind: String, option: String) -> Dictionary:
	await _wait(GAP)   # the server takes one banker_try per 0.3 s
	var from := _tries.size()
	net.request("banker_try", {"kind": kind, "option": option})
	if not await _wait_for(func() -> bool: return _tries.size() > from, TIMEOUT):
		return {}
	return _tries[from]


func _root_ids(t: Dictionary) -> Array:
	var out: Array = []
	for b: Variant in t.get("root", []):
		if b is Dictionary:
			out.append(String((b as Dictionary).get("id", "")))
	return out


func _close_stash() -> void:
	var w = UIManager.find_window(&"hood_rp_stash")
	if w != null and w.is_open:
		hood.ui.close(&"hood_rp_stash")


func _police() -> bool:
	var phone = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return phone != null and phone.has_method(&"police_phone") and bool(phone.police_phone())


func _vec(v: Variant) -> Vector3:
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.ZERO


func _distance_to(to: Vector3) -> float:
	var me := UIManager.local_player as Node3D
	if me == null or not is_instance_valid(me):
		return INF
	return me.global_position.distance_to(to)


func _wait_for(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not bool(done.call()):
		if Time.get_ticks_msec() > end:
			return false
		await _wait(0.1)
	return true


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
