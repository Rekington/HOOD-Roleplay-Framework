extends Node
## Tester checks for the casino downstairs (server modules/underground.gd, feature `underground`; docs/underground.md),
## run by parts/selftest.gd. MIT, by Rekington. Same shape as parts/selftest_kastel.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Every check skips while the server has `underground` off.
##
## Checks (CHECKS):
##   underground_banker_entries  (I3, J62) the casino cashier's first buttons in the game's chat box are CASINO
##                               (INFO: STASH, OPEN THE STASH, CRYPTO, INVESTMENTS, FAKE PLATES, Leave), OPEN THE STASH opens the
##                               stash and INVESTMENTS leads to TRADE STOCKS (the KASTEL market); the bank clerk's are
##                               BANK. Read from the server (banker_lines).
##   underground_stash_refused   stash_open from where the tester stands (not at the cashier's counter) is refused:
##                               stash_contents {closed: true, away: true}, and the server sends no rows.
##   underground_stash_buy_refused  (J65) stash_buy {to: 0} from where the tester stands (not at the counter, no
##                               stash open) is refused: stash_contents {closed, away}, no rows, and the pocket cash
##                               does not move.
##   underground_engine          the server's own checks on scratch stashes (ENGINE): stashes from before J65 keep every
##                               item, one over the base size moves to 5 rows for free and only once, and the sizes.
##   underground_phone_refused   (normal mode, needs run_tester.py) step underground_in makes run_tester.py write
##                               rp_admin/underground_test.json, so the server counts the tester as downstairs; the
##                               server must send underground_state {inside: true, network: "KASTEL NETWORK"}, the
##                               phone must show the Kastel network (views/underground.gd network(), not jammed), a
##                               normal text_send and call_dial to the test line must both be refused with "Only the
##                               Kastel network gets through down here.", and the Kastel line's text (the server's
##                               TEST_KASTEL_TEXT for a placed test account) must arrive (text_new with KASTEL).
##                               Step underground_out removes the file: inside goes false and the banner goes.
##   underground_police_jammed   (officer mode, needs run_tester.py and an on duty officer with a working police radio)
##                               the same steps; downstairs the server must say jammed, the police radio must get
##                               tx_block "jammed" and hear no channel, a Police app op (roster) must be refused with
##                               "Jammed.", and call_dial must be refused with "Jammed"; on the way out the radio's
##                               tx_block is no longer "jammed".
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["underground_banker_entries", "underground_stash_refused", "underground_stash_buy_refused",
	"underground_engine",
	"underground_phone_refused",
	"underground_police_jammed"]
const ENGINE := ["stash_migration", "stash_sizes"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "underground"
const KASTEL_ONLY := "Only the Kastel network"   # modules/calls.gd, texts.gd KASTEL_ONLY
const JAMMED := "Jammed"                         # modules/underground.gd JAMMED, JAMMED_PHONE
const NETWORK := "KASTEL NETWORK"
const KASTEL_LINE := "KASTEL"                    # modules/texts.gd KASTEL_LINE
const WAIT := 15.0
const TEST_NUMBER := "555-0099"   # modules/calls.gd TEST_NUMBER
## I3: the bankers' first buttons (hood_rp_server data/banker_lines.gd), each then the game's Leave.
const CASINO := ["rpl_show_vault", "rpl_crypto", "rpl_investments", "rpl_plates", "rpl_blueprints", "rpl_stash_info",
	"leave"]
const BANK := ["rpb_withdraw", "rpb_deposit", "rpb_vault_open", "rpb_case", "rpb_vault", "rpb_shares", "rpb_licences", "rpb_cards", "rpb_phones",
	"leave"]
const CASINO_LABELS := ["OPEN THE STASH", "CRYPTO", "INVESTMENTS", "FAKE PLATES", "BLUEPRINTS", "INFO: STASH", "Leave"]

var hood
var net: Node
var _on := false
var _states: Array = []        # every underground_state
var _stash: Array = []         # every stash_contents
var _texts: Array = []         # every text_result
var _calls: Array = []         # every call_state
var _text_new: Array = []      # every text_new
var _radio: Array = []         # every radio_state
var _engine: Array = []        # every underground_selftest_result
var _police: Array = []        # every police_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("underground_state", func(d: Variant) -> void: _states.append(d))
	net.on("stash_contents", func(d: Variant) -> void: _stash.append(d))
	net.on("text_result", func(d: Variant) -> void: _texts.append(d))
	net.on("call_state", func(d: Variant) -> void: _calls.append(d))
	net.on("text_new", func(d: Variant) -> void: _text_new.append(d))
	net.on("radio_state", func(d: Variant) -> void: _radio.append(d))
	net.on("underground_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append(d))
	net.on("police_result", func(d: Variant) -> void: _police.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if not net.feature_on(FEATURE):
		return _skip("the server has %s off" % FEATURE)
	match check:
		"underground_banker_entries":
			return await _check_entries()
		"underground_stash_refused":
			return await _check_stash()
		"underground_stash_buy_refused":
			return await _check_stash_buy()
		"underground_engine":
			return await _check_engine()
		"underground_phone_refused":
			return await _check_phone()
		"underground_police_jammed":
			return await _check_police()
	return _fail("no check named %s" % check)


func _check_engine() -> Dictionary:
	var from := _engine.size()
	net.request("underground_selftest", {})
	var t := 0.0
	while _engine.size() <= from and t < WAIT:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	if _engine.size() <= from:
		return _fail("no underground_selftest_result within %.0f s" % WAIT)
	var d: Dictionary = _engine.back()
	var names: Array = []
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			names.append(String((r as Dictionary).get("name", "")))
			if not bool((r as Dictionary).get("ok", false)):
				return _fail("server check %s: %s" % [(r as Dictionary).get("name", "?"),
					(r as Dictionary).get("detail", "")], d)
	for want: String in ENGINE:
		if not names.has(want):
			return _fail("the server ran no %s check" % want, d)
	return _pass("server: %s all pass" % ", ".join(PackedStringArray(names)), d)


func _check_entries() -> Dictionary:
	var casino := await _banker_tree("lucky14")
	var bank := await _banker_tree("bank")
	var casino_ids := _only_ids(casino.get("root", []))
	var bank_ids := _only_ids(bank.get("root", []))
	var data := {"lucky14": casino_ids, "bank": bank_ids}
	if casino.is_empty() or bank.is_empty():
		return _fail("no banker_lines_state for the bank or the Lucky 14 (server without banker_talk.gd?)", data)
	var want := CASINO.duplicate()
	var want_labels := CASINO_LABELS.duplicate()
	if net.feature_on("web_hidden"):
		want.insert(want.find("rpl_stash_info"), "rpl_tunnel")
		want_labels.insert(want_labels.find("INFO: STASH"), "TUNNEL CARD")
	if casino_ids != want:
		return _fail("the casino cashier's buttons are not %s" % [want], data)
	var want_bank: Array = BANK.duplicate()
	if bank_ids.has("rpb_loan"):   # the loan button, only while loans are on
		want_bank.insert(want_bank.find("rpb_shares") + 1, "rpb_loan")
	if bank_ids.has("rpb_wallets"):   # only for somebody who may have one
		want_bank.insert(want_bank.find("rpb_vault_open") + 1, "rpb_wallets")
	if bank_ids != want_bank:
		return _fail("the bank clerk's buttons are not %s" % [want_bank], data)
	var show: Dictionary = (casino.get("nodes", {}) as Dictionary).get("rpl_show_vault", {})
	if String(show.get("action", "")) != "stash":
		return _fail("the cashier's OPEN THE STASH does not open the stash", data)
	var labels: Array = []
	for b: Variant in casino.get("root", []):
		if b is Dictionary and String((b as Dictionary).get("id", "")) != "rpl_number":
			labels.append(String((b as Dictionary).get("label", "")))
	data["lucky14_labels"] = labels
	if labels != want_labels:
		return _fail("the casino cashier's buttons read %s, not %s" % [labels, want_labels], data)
	var invest: Dictionary = (casino.get("nodes", {}) as Dictionary).get("rpl_investments", {})
	if not (invest.get("options", []) as Array).has("rpl_stocks_open"):
		return _fail("the cashier's INVESTMENTS does not lead to TRADE STOCKS", data)
	return _pass("casino cashier and bank clerk offer their own buttons in the game's chat box", data)


## A banker's tree from the server (parts/selftest_bankers.gd tree(): banker_lines -> banker_lines_state), {} if none.
func _banker_tree(kind: String) -> Dictionary:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var piece: Variant = (views as Dictionary).get("selftest_bankers") if views is Dictionary else null
	if not piece is Object or not (piece as Object).has_method(&"tree"):
		return {}
	var t: Dictionary = await (piece as Object).call(&"tree", kind)
	return t


func _check_stash() -> Dictionary:
	_stash.clear()
	if not net.request("stash_open", {}):
		return _fail("stash_open could not be sent")
	if not await _wait(func() -> bool: return not _stash.is_empty()):
		return _fail("no stash_contents within %d s" % int(WAIT))
	var got: Dictionary = _stash[0] if _stash[0] is Dictionary else {}
	if bool(got.get("closed", false)) and bool(got.get("away", false)) and not got.has("rows"):
		return _pass("stash_open away from the counter is refused", got)
	return _fail("the stash opened away from the counter", got)


## J65: buying or growing the stash away from the counter costs nothing and opens nothing.
func _check_stash_buy() -> Dictionary:
	await get_tree().create_timer(0.5).timeout   # past the stash's request gap
	var player = hood.player()
	var before: int = GameState.cash_count(player) if player != null else -1
	_stash.clear()
	if not net.request("stash_buy", {"to": 0}):
		return _fail("stash_buy could not be sent")
	if not await _wait(func() -> bool: return not _stash.is_empty()):
		return _fail("no stash_contents within %d s" % int(WAIT))
	await get_tree().create_timer(0.5).timeout
	var got: Dictionary = _stash[0] if _stash[0] is Dictionary else {}
	var after: int = GameState.cash_count(player) if player != null else -1
	var data := {"got": got, "cash_before": before, "cash_after": after}
	if not (bool(got.get("closed", false)) and bool(got.get("away", false)) and not got.has("rows")):
		return _fail("stash_buy away from the counter was not refused", data)
	if after != before:
		return _fail("the pocket cash moved on a refused stash_buy", data)
	return _pass("stash_buy away from the counter is refused, no cash taken", data)


func _check_phone() -> Dictionary:
	var selftest: Object = _selftest()
	if selftest == null or String(selftest.get(&"_announce_token")) == "":
		return _skip("needs run_tester.py (normal mode) to place the tester downstairs")
	var calls_piece: Object = _piece("selftest_calls")
	if calls_piece != null and calls_piece.has_method(&"_phone_ready"):
		var no_phone: String = await calls_piece.call(&"_phone_ready")
		if no_phone != "":
			return _skip("the tester has no phone with a number: %s" % no_phone)
	_states.clear()
	_text_new.clear()
	selftest.call(&"_step", "underground_in")
	var placed: bool = await _wait(func() -> bool: return _last_inside() == 1, 30.0)
	var data := {"states": _states.duplicate()}
	if not placed:
		selftest.call(&"_step", "underground_out")
		return _fail("the server never said the tester is downstairs (underground_in)", data)
	var view = Engine.get_meta(&"hood_rp_underground") if Engine.has_meta(&"hood_rp_underground") else null
	data["network"] = String(view.network()) if view != null and view.has_method(&"network") else ""
	data["jammed"] = view != null and view.has_method(&"jammed") and bool(view.jammed())
	await _wait(func() -> bool: return _kastel_text() != null)
	data["kastel_text"] = _kastel_text() if _kastel_text() != null else {}
	_texts.clear()
	net.request("text_send", {"to": TEST_NUMBER, "body": "selftest from downstairs"})
	await _wait(func() -> bool: return not _texts.is_empty())
	data["text"] = _texts[0] if not _texts.is_empty() else {}
	await get_tree().create_timer(0.5).timeout   # past the calls module's request gap
	_calls.clear()
	net.request("call_dial", {"to": TEST_NUMBER})
	await _wait(func() -> bool: return not _calls.is_empty())
	data["call"] = _calls[0] if not _calls.is_empty() else {}
	selftest.call(&"_step", "underground_out")
	var left: bool = await _wait(func() -> bool: return _last_inside() == 0, 30.0)
	data["left"] = left
	data["network_after"] = String(view.network()) if view != null and view.has_method(&"network") else ""
	var text_ok := _refused_with(data["text"], "reason", KASTEL_ONLY)
	var call_ok := _refused_with(data["call"], "text", KASTEL_ONLY) \
		and String((data["call"] as Dictionary).get("state", "")) == "refused"
	if not text_ok:
		return _fail("a normal text_send downstairs was not refused with the Kastel only line", data)
	if not call_ok:
		return _fail("a normal call_dial downstairs was not refused with the Kastel only line", data)
	if String(data["network"]) != NETWORK or bool(data["jammed"]):
		return _fail("the phone view did not switch to the Kastel network banner", data)
	if (data["kastel_text"] as Dictionary).is_empty():
		return _fail("the Kastel line's text did not get through downstairs", data)
	if not left or String(data["network_after"]) != "":
		return _fail("the server never said the tester left (underground_out), or the banner stayed", data)
	return _pass("downstairs: normal texts and calls refused, the Kastel line got through, the phone showed the "
		+ "Kastel network; back to normal on the way out", data)


func _check_police() -> Dictionary:
	var selftest: Object = _selftest()
	if selftest == null or String(selftest.get(&"_announce_token")) == "":
		return _skip("needs run_tester.py to place the tester downstairs")
	var radio_now: Dictionary = _radio[-1] if not _radio.is_empty() and _radio[-1] is Dictionary else {}
	if not bool(radio_now.get("on", false)) or String(radio_now.get("kind", "")) != "police":
		net.request("radio", {"op": "state"})
		await _wait(func() -> bool: return not _radio.is_empty() and _radio[-1] is Dictionary, 5.0)
		radio_now = _radio[-1] if not _radio.is_empty() and _radio[-1] is Dictionary else {}
	if not bool(radio_now.get("on", false)) or String(radio_now.get("kind", "")) != "police":
		return _skip("the tester has no working police radio on duty", {"radio": radio_now})
	_states.clear()
	_radio.clear()
	selftest.call(&"_step", "underground_in")
	var placed: bool = await _wait(func() -> bool: return _last_inside() == 1, 30.0)
	var data := {"states": _states.duplicate()}
	if not placed:
		selftest.call(&"_step", "underground_out")
		return _fail("the server never said the tester is downstairs (underground_in)", data)
	var jammed: bool = await _wait(func() -> bool: return _last_jammed(), 5.0)
	data["jammed"] = jammed
	var radio_jammed: bool = await _wait(func() -> bool: return _radio_block() == "jammed", 10.0)
	data["radio"] = _radio[-1] if not _radio.is_empty() else {}
	_police.clear()
	net.request("police", {"op": "roster"})
	await _wait(func() -> bool: return not _police.is_empty())
	data["police"] = _police[0] if not _police.is_empty() else {}
	var calls_piece: Object = _piece("selftest_calls")
	var no_phone := ""
	if calls_piece != null and calls_piece.has_method(&"_phone_ready"):
		no_phone = await calls_piece.call(&"_phone_ready")
	data["no_phone"] = no_phone
	if no_phone == "":
		await get_tree().create_timer(0.5).timeout
		_calls.clear()
		net.request("call_dial", {"to": TEST_NUMBER})
		await _wait(func() -> bool: return not _calls.is_empty())
	data["call"] = _calls[0] if no_phone == "" and not _calls.is_empty() else {}
	selftest.call(&"_step", "underground_out")
	var left: bool = await _wait(func() -> bool: return _last_inside() == 0, 30.0)
	var radio_back: bool = await _wait(func() -> bool: return _radio_block() != "jammed", 10.0)
	data["left"] = left
	data["radio_back"] = radio_back
	if not jammed:
		data["states"] = _states.duplicate()
		return _skip("the server did not count the tester as an officer on duty downstairs (not on duty?)", data)
	if not radio_jammed or _hears_any(data["radio"]):
		return _fail("the police radio was not jammed downstairs (tx_block jammed, no channel heard)", data)
	if not _refused_with(data["police"], "reason", JAMMED):
		return _fail("the Police app's roster was not refused with Jammed.", data)
	if no_phone == "" and not _refused_with(data["call"], "text", JAMMED):
		return _fail("call_dial by a jammed officer was not refused with Jammed", data)
	if not left or not radio_back:
		return _fail("on the way out the tester was not told it left, or the radio stayed jammed", data)
	return _pass("an officer on duty downstairs: radio, Police app and phone jammed; all back on the way out", data)


## The newest text_new from the Kastel line, or null.
func _kastel_text() -> Variant:
	for i in range(_text_new.size() - 1, -1, -1):
		var row: Variant = _text_new[i]
		if row is Dictionary and String((row as Dictionary).get("with", "")) == KASTEL_LINE:
			return row
	return null


func _last_jammed() -> bool:
	return not _states.is_empty() and _states[-1] is Dictionary and bool((_states[-1] as Dictionary).get("jammed", false))


func _radio_block() -> String:
	if _radio.is_empty() or not _radio[-1] is Dictionary:
		return ""
	return String((_radio[-1] as Dictionary).get("tx_block", ""))


static func _hears_any(state: Variant) -> bool:
	if not state is Dictionary:
		return false
	for row: Variant in (state as Dictionary).get("channels", []):
		if row is Dictionary and bool((row as Dictionary).get("hear", false)):
			return true
	return false


func _refused_with(row: Variant, key: String, line: String) -> bool:
	return row is Dictionary and not bool((row as Dictionary).get("ok", false)) \
		and String((row as Dictionary).get(key, "")).contains(line)


## 1 inside, 0 outside, -1 nothing heard yet.
func _last_inside() -> int:
	if _states.is_empty() or not _states[-1] is Dictionary:
		return -1
	return 1 if bool((_states[-1] as Dictionary).get("inside", false)) else 0


func _selftest() -> Object:
	return _piece("selftest")


## Another part or view, from main.gd `views`.
func _piece(piece: String) -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var node: Variant = (views as Dictionary).get(piece) if views is Dictionary else null
	return node as Object if node is Object else null


static func _only_ids(rows: Array) -> Array:
	var out: Array = []
	for row: Dictionary in rows:
		if not String(row["id"]).ends_with("_number"):   # only until the phone has it
			out.append(String(row["id"]))
	return out


static func _ids(list: Array) -> Array:
	var out: Array = []
	for e: Variant in list:
		if e is Dictionary:
			out.append({"id": String(e.get("id", "")), "label": String(e.get("label", "")),
				"soon": bool(e.get("soon", false))})
	return out


func _wait(cond: Callable, seconds: float = WAIT) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not bool(cond.call()):
		if Time.get_ticks_msec() >= until:
			return false
		await get_tree().create_timer(0.25).timeout
	return true


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
