extends Node
## Tester checks for the bankers' talk (I3: hood_rp_server modules/banker_talk.gd, data/banker_lines.gd; client
## views/banker.gd), run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Same shape as
## parts/selftest_atm.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). The tester can't press a button in the game's dialogue window, so it reads each banker's tree
## (banker_lines {kind} -> banker_lines_state, the options as this player would get them) and runs options with
## banker_try {kind, option} (test: accounts only, the same code and checks as picking it in the talk).
##
## Checks (CHECKS, normal mode):
##   banker_options      the bank clerk's first buttons are exactly BANK_ROOT, the Lucky 14 cashier's LUCKY_ROOT (minus
##                       CRYPTO and INVESTMENTS for police), each then Leave; every option a node offers exists in its
##                       own tree.
##   banker_command_words  (J62) the first buttons read exactly BANK_LABELS and LUCKY_LABELS (command words: WITHDRAW,
##                       DEPOSIT, VAULT INFORMATION, ..., INFO: STASH, OPEN THE STASH, CRYPTO, INVESTMENTS); no line
##                       tells you to open an app on your phone; BANK CARD runs nothing; the clerk's SHOW THE
##                       LICENCES runs licences; the cashier's INVESTMENTS offers TRADE STOCKS (kastel_stocks) and
##                       INFO: GANG INVESTMENTS, CRYPTO offers TRADE COINS (kastel_crypto) (not for police); the
##                       client can open those pages (Services open_careers, the KASTEL app's open_screen).
##   banker_legal_clean  no bank line, greeting or button uses a word of ILLEGAL_WORDS, no bank id is a Lucky 14 id
##                       (rpl_) and the other way round; bank actions are only vault, deposit, withdraw, shares,
##                       licences, phone_buy; the Lucky 14's only stash, kastel_crypto, kastel_stocks. INFO: GANG
##                       INVESTMENTS has no action (not open yet).
##   banker_cross_refused  a Lucky 14 option sent to the bank (banker_try bank rpl_show_vault) does nothing: no action,
##                       the bank's "Anything else" reply; and a bank option sent to the Lucky 14 likewise.
##   banker_teller_amount  WITHDRAW and DEPOSIT are first buttons of their own (actions withdraw, deposit); away from
##                       the clerk's counter WITHDRAW is refused ("Come up to the counter") and no amount window opens
##                       (skipped when we stand at the counter).
##   banker_show_vault   (last, it may move us) OPEN THE STASH runs the stash action: run_tester.py brings us to
##                       the cashier (banker_lines_state.at) and the stash must open (stash_contents with rows, not
##                       closed); with no token or no cashier in the world, the server must refuse it away from the
##                       counter (stash_contents closed, away) and the check skips.
##   banker_stash_window (J65, right after banker_show_vault, still at the cashier) OPEN THE STASH asks on the
##                       server, so the answer comes unasked: it must carry `open: true` and the Stash window
##                       (views/stash_window.gd) must open from it; the answer carries owned, level, slots and price
##                       (not owned: 0 slots and the setup price; owned: slots of its rows, the next upgrade's price).
##                       Skips away from a cashier, like banker_show_vault.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)` -> {status, detail, data}. parts/selftest.gd
## sets `step_fn` and `has_token` before each check.

const CHECKS := ["banker_options", "banker_command_words", "banker_legal_clean", "banker_cross_refused",
	"banker_teller_amount", "banker_show_vault", "banker_stash_window", "banker_back_up", "banker_crypto_talk"]
const SELFTEST_ARG := "--hood-rp-selftest="
## Where we stood before banker_show_vault brought us to a Lucky 14 cashier; banker_back_up (the run's last banker
## check) brings us back there, so the tester never stays saved downstairs (no phone service, already "downstairs")
## and the next run starts up top.
var _before_vault := Vector3.INF
## J22: rpb_case (STORE A CASE) in the vault's group, shown always (with cargo_cases off it says so). The client folds
## them into groups (docs/talk_menu.md).
const BANK_ROOT := ["rpb_withdraw", "rpb_deposit", "rpb_vault_open", "rpb_case", "rpb_vault", "rpb_shares", "rpb_licences",
	"rpb_cards", "rpb_phones", "leave"]
const LUCKY_ROOT := ["rpl_show_vault", "rpl_crypto", "rpl_investments", "rpl_plates", "rpl_blueprints", "rpl_stash_info", "leave"]
## J62 command words: the first buttons' labels, in order (Leave is the game's own).
const BANK_LABELS := ["WITHDRAW", "DEPOSIT", "OPEN MY VAULT", "STORE A CASE", "VAULT INFORMATION", "STOCKS AND SHARES", "LICENCES",
	"BANK CARD", "PHONE SERVICES", "Leave"]
const LUCKY_LABELS := ["OPEN THE STASH", "CRYPTO", "INVESTMENTS", "FAKE PLATES", "BLUEPRINTS", "INFO: STASH", "Leave"]
## Words that send the player to the phone instead of the banker doing it (J62: never in a line or a label).
const PHONE_WORDS := ["on your phone", "open the app", "app on your"]
## hood_rp_server data/banker_lines.gd ILLEGAL_WORDS: never in a bank line.
const ILLEGAL_WORDS := ["stash", "crypto", "coin", "kastel", "gang", "illegal", "lucky", "downstairs", "bet "]
const BANK_ACTIONS := ["vault", "deposit", "withdraw", "shares", "licences", "phone_buy", "case_store", "card_pin", "loan", "wallets", "number"]
const LUCKY_ACTIONS := ["stash", "kastel_crypto", "kastel_stocks", "wallets", "fake_plate", "blueprints", "tunnel_card", "usb_look", "usb_sell", "number"]
## J64: the cashier's coin talk: option id, the coin's name, and what a line must never say.
const COIN_ASKS := {"rpl_ask_kastelkoin": "KastelKoin", "rpl_ask_harbourium": "Harbourium", "rpl_ask_chromecoin": "ChromeCoin"}
const CERTAIN_WORDS := ["guarantee", "sure thing", "can't lose", "cannot lose", "for certain", "definitely will"]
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
		"banker_command_words":
			return await _check_command_words()
		"banker_legal_clean":
			return await _check_legal_clean()
		"banker_cross_refused":
			return await _check_cross()
		"banker_teller_amount":
			return await _check_teller_amount()
		"banker_show_vault":
			return await _check_show_vault()
		"banker_stash_window":
			return await _check_stash_window()
		"banker_back_up":
			return await _check_back_up()
		"banker_crypto_talk":
			return await _check_crypto_talk()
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
		want_lucky.erase("rpl_investments")
		want_lucky.erase("rpl_plates")
		want_lucky.erase("rpl_blueprints")
	elif net.feature_on("web_hidden"):
		want_lucky.insert(want_lucky.find("rpl_stash_info"), "rpl_tunnel")
	var problems: Array[String] = []
	var want_bank := _with_more(BANK_ROOT, "rpb_loan", "rpb_wallets", bank)
	if _root_ids(bank) != want_bank:
		problems.append("bank buttons %s, expected %s" % [_root_ids(bank), want_bank])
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
	return _pass("bank: %d buttons, Lucky 14: %d buttons; every next option exists" % [want_bank.size(),
		want_lucky.size()], data)


## J52: BANK LOAN stands after STOCKS AND SHARES while `credit` is on; MY WALLETS after OPEN MY VAULT for who has one.
func _with_more(root: Array, loan: String, wallets: String, bank: Dictionary) -> Array:
	var out := root.duplicate()
	if net.feature_on("credit"):
		out.insert(6, loan)
	if (bank.get("nodes", {}) as Dictionary).has("rpb_wallets"):
		out.insert(3, wallets)
	return out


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
		problems.append("INFO: GANG INVESTMENTS should explain itself and run nothing (not open yet)")
	if not problems.is_empty():
		return _fail("; ".join(problems), {"problems": problems})
	return _pass("the bank says nothing illegal; each banker runs only its own actions; gang investments only talk")


func _check_command_words() -> Dictionary:
	var bank := await tree("bank")
	var lucky := await tree("lucky14")
	if bank.is_empty() or lucky.is_empty():
		return _fail("no banker_lines_state for the bank or the Lucky 14")
	var police := _police()
	var want_lucky: Array = LUCKY_LABELS.duplicate()
	if police:
		want_lucky.erase("CRYPTO")
		want_lucky.erase("INVESTMENTS")
		want_lucky.erase("FAKE PLATES")
		want_lucky.erase("BLUEPRINTS")
	elif net.feature_on("web_hidden"):
		want_lucky.insert(want_lucky.find("INFO: STASH"), "TUNNEL CARD")
	var data := {"bank": _root_labels(bank), "lucky14": _root_labels(lucky)}
	var problems: Array[String] = []
	var want_bank := _with_more(BANK_LABELS, "BANK LOAN", "MY WALLETS", bank)
	if _root_labels(bank) != want_bank:
		problems.append("bank buttons read %s, expected %s" % [_root_labels(bank), want_bank])
	if _root_labels(lucky) != want_lucky:
		problems.append("Lucky 14 buttons read %s, expected %s" % [_root_labels(lucky), want_lucky])
	for t: Dictionary in [bank, lucky]:
		for id: String in (t.get("nodes", {}) as Dictionary):
			var node: Dictionary = t["nodes"][id]
			var label := String(node.get("label", ""))
			if label != label.to_upper():
				problems.append("%s is not a command word: %s" % [id, label])
			var low := (label + " " + String(node.get("line", ""))).to_lower()
			for word: String in PHONE_WORDS:
				if low.contains(word):
					problems.append("%s sends you to the phone (\"%s\")" % [id, word])
	var bn: Dictionary = bank.get("nodes", {})
	# J22 follow-up: BANK CARD explains chip and pin and offers SET CARD PIN (action card_pin); itself it runs nothing
	if String((bn.get("rpb_cards", {}) as Dictionary).get("action", "x")) != "":
		problems.append("BANK CARD should run nothing itself")
	if String((bn.get("rpb_card_pin", {}) as Dictionary).get("action", "")) != "card_pin":
		problems.append("SET CARD PIN should run card_pin")
	var lic: Dictionary = bn.get("rpb_licences_open", {})
	if not bool(lic.get("soon", false)) and String(lic.get("action", "")) != "licences":
		problems.append("the clerk's SHOW THE LICENCES does not run licences")
	if not police:
		var ln: Dictionary = lucky.get("nodes", {})
		var inv: Dictionary = ln.get("rpl_investments", {})
		if not (inv.get("options", []) as Array).has("rpl_stocks_open") \
				or not (inv.get("options", []) as Array).has("rpl_invest"):
			problems.append("INVESTMENTS does not offer TRADE STOCKS and INFO: GANG INVESTMENTS: %s" % [inv.get("options")])
		var st: Dictionary = ln.get("rpl_stocks_open", {})
		if not bool(st.get("soon", false)) and String(st.get("action", "")) != "kastel_stocks":
			problems.append("TRADE STOCKS does not run kastel_stocks")
		var cr: Dictionary = ln.get("rpl_crypto_open", {})
		if net.feature_on("crypto") and String(cr.get("action", "")) != "kastel_crypto":
			problems.append("TRADE COINS does not run kastel_crypto")
	var services: Object = Engine.get_meta(&"hood_rp_services") if Engine.has_meta(&"hood_rp_services") else null
	var app: Object = Engine.get_meta(&"hood_rp_darkweb") if Engine.has_meta(&"hood_rp_darkweb") else null
	if services == null or not services.has_method(&"open_careers"):
		problems.append("the client has no Services open_careers for SHOW THE LICENCES")
	if not police and (app == null or not app.has_method(&"open_screen")):
		problems.append("the client has no KASTEL open_screen for TRADE COINS and TRADE STOCKS")
	if not problems.is_empty():
		data["problems"] = problems
		return _fail("; ".join(problems), data)
	return _pass("bank: %s; Lucky 14: %s; no line sends you to the phone" % [", ".join(want_bank),
		", ".join(want_lucky)], data)


## J64: CRYPTO opens to one ASK entry per coin; each answer names its own coin (never another), reacts to the live
## market (a price in it), never promises, and varies between asks. Skips with crypto off or for police.
func _check_crypto_talk() -> Dictionary:
	if _police():
		return _skip("police are not served coin talk")
	var lucky := await tree("lucky14")
	if lucky.is_empty():
		return _fail("no banker_lines_state for the Lucky 14")
	var nodes: Dictionary = lucky.get("nodes", {})
	var crypto: Dictionary = nodes.get("rpl_crypto", {})
	if bool(crypto.get("soon", false)):
		return _skip("crypto is off on this server")
	var problems: Array[String] = []
	for id: String in COIN_ASKS:
		if not (crypto.get("options", []) as Array).has(id):
			problems.append("CRYPTO does not offer %s" % id)
	var seen := {}
	for id: String in COIN_ASKS:
		var name: String = COIN_ASKS[id]
		var lines := {}
		for i in 6:
			var r := await _try("lucky14", id)
			var line := String(r.get("line", ""))
			lines[line] = true
			if line == "":
				problems.append("%s gave no line" % id)
				break
			if not line.contains(name):
				problems.append("%s: the line never names %s: %s" % [id, name, line.left(70)])
			for other: String in COIN_ASKS.values():
				if other != name and line.contains(other):
					problems.append("%s: the line names %s: %s" % [id, other, line.left(70)])
			var crashed := line.contains("crash") or line.contains("went under")   # those lines carry no price
			if not line.contains("$") and not crashed:
				problems.append("%s: no live price in the line: %s" % [id, line.left(70)])
			for w: String in CERTAIN_WORDS:
				if line.to_lower().contains(w):
					problems.append("%s: promises (\"%s\")" % [id, w])
			if String(r.get("action", "")) != "" or not (r.get("options", []) as Array).has("rpl_back"):
				problems.append("%s should talk on with a way back" % id)
		seen[id] = lines.size()
		if lines.size() < 2:
			problems.append("%s said the same thing 6 times" % id)
	if not problems.is_empty():
		return _fail("; ".join(problems.slice(0, 6)), {"problems": problems, "variants": seen})
	return _pass("each coin's ASK names only its coin, quotes the price, never promises, and varies", {"variants": seen})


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
	var bank := await tree("bank")
	var nodes: Dictionary = bank.get("nodes", {})
	var data := {"withdraw_node": nodes.get("rpb_withdraw", {}), "deposit_node": nodes.get("rpb_deposit", {})}
	if bank.is_empty():
		return _fail("no banker_lines_state for the bank", data)
	var root := _root_ids(bank)
	if not root.has("rpb_withdraw") or not root.has("rpb_deposit") \
			or String((nodes.get("rpb_withdraw", {}) as Dictionary).get("action", "")) != "withdraw" \
			or String((nodes.get("rpb_deposit", {}) as Dictionary).get("action", "")) != "deposit":
		return _fail("WITHDRAW and DEPOSIT are not first buttons running withdraw and deposit", data)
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
	return _pass("WITHDRAW and DEPOSIT are first buttons; away from the counter: %s" %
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
		var me := UIManager.local_player as Node3D
		if me != null:
			_before_vault = me.global_position
		step_fn.call("bring", "%.2f %.2f %.2f" % [spot.x + 1.2, spot.y + 0.3, spot.z])
		brought = await _wait_for(func() -> bool: return _distance_to(spot) < 3.0, BRING_WAIT)
		await _wait(1.5)
	data["brought"] = brought
	var from := _stash.size()
	var r := await _try("lucky14", "rpl_show_vault")
	data["try"] = r
	if String(r.get("action", "")) != "stash":
		return _fail("OPEN THE STASH did not run the stash action", data)
	await _wait_for(func() -> bool: return _stash.size() > from, TIMEOUT)
	var got: Dictionary = _stash[from] if _stash.size() > from else {}
	data["stash"] = {"closed": got.get("closed"), "away": got.get("away"), "rows": got.has("rows")}
	if got.is_empty():
		return _fail("no stash_contents after OPEN THE STASH", data)
	var open := got.has("rows") and not bool(got.get("closed", false))
	if brought:
		if not open:
			return _fail("at the cashier, OPEN THE STASH did not open the stash", data)
		_close_stash()
		return _pass("at the cashier, OPEN THE STASH opened the stash", data)
	if open:
		_close_stash()
		return _pass("OPEN THE STASH opened the stash (we already stood at a cashier)", data)
	if not bool(got.get("closed", false)):
		return _fail("away from the cashier the stash answer was not a refusal", data)
	return _skip("not brought to a cashier (no token or no cashier in the world); away it is refused as it should be",
		data)


## J65: the cashier's answer comes without the client asking; it must open the Stash window itself.
func _check_stash_window() -> Dictionary:
	if not net.feature_on("underground"):
		return _skip("underground is off on this server")
	_close_stash()
	await _wait(0.5)
	var from := _stash.size()
	var r := await _try("lucky14", "rpl_show_vault")
	var data := {"try": r}
	await _wait_for(func() -> bool: return _stash.size() > from, TIMEOUT)
	var got: Dictionary = _stash[from] if _stash.size() > from else {}
	var shown := got.duplicate()
	shown.erase("rows")
	data["stash"] = shown
	if got.is_empty():
		return _fail("no stash_contents after OPEN THE STASH", data)
	if bool(got.get("closed", false)):
		return _skip("not at a cashier (banker_show_vault brings us there); away it is refused", data)
	if not bool(got.get("open", false)):
		return _fail("the cashier's stash answer has no open: true, so the window can't open from it", data)
	var opened := await _wait_for(_stash_window_open, 3.0)
	data["window"] = opened
	if not opened:
		return _fail("the Stash window did not open from the cashier's answer", data)
	var owned := bool(got.get("owned", true))
	var slots := int(got.get("slots", -1))
	var price := int(got.get("price", -1))
	var level := int(got.get("level", -1))
	_close_stash()
	if not got.has("owned") or not got.has("level") or not got.has("price"):
		return _fail("the stash answer has no owned, level or price (J65)", data)
	if not owned and (slots != 0 or price <= 0 or (got.get("rows", []) as Array).size() > 0):
		return _fail("a stash not bought yet must show 0 slots, no rows and the setup price", data)
	if owned and (slots != int(got.get("setup_slots", 0)) + level * 12 or price < 0):
		return _fail("an owned stash's slots do not match its level (setup + 12 a level)", data)
	return _pass("the cashier's OPEN THE STASH opened the Stash window (%s, %d slots, next $%d)" %
		["owned, upgrades %d" % level if owned else "not bought yet", slots, price], data)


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


func _root_labels(t: Dictionary) -> Array:
	var out: Array = []
	for b: Variant in t.get("root", []):
		if b is Dictionary and not String((b as Dictionary).get("id", "")).ends_with("_number"):
			out.append(String((b as Dictionary).get("label", "")))
	return out


func _root_ids(t: Dictionary) -> Array:
	var out: Array = []
	for b: Variant in t.get("root", []):
		if b is Dictionary and not String((b as Dictionary).get("id", "")).ends_with("_number"):   # only until the phone has it
			out.append(String((b as Dictionary).get("id", "")))
	return out


func _stash_window_open() -> bool:
	var w = UIManager.find_window(&"hood_rp_stash")
	return w != null and w.is_open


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


func _check_back_up() -> Dictionary:
	if _before_vault == Vector3.INF:
		return _skip("banker_show_vault did not move us")
	if not has_token or not step_fn.is_valid():
		return _skip("no run_tester.py step line to bring us back")
	var to := _before_vault
	step_fn.call("bring", "%.2f %.2f %.2f" % [to.x, to.y + 0.3, to.z])
	var back: bool = await _wait_for(func() -> bool: return _distance_to(to) < 3.0, BRING_WAIT)
	if not back:
		return _fail("not back where we stood before the vault (%s)" % str(to), {"to": [to.x, to.y, to.z]})
	return _pass("back up top where we stood before the vault", {"to": [to.x, to.y, to.z]})
