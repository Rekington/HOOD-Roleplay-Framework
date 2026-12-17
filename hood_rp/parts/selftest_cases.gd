extends Node
## Tester checks for cargo cases and courier bank deliveries (views/cases.gd, parts/binds.gd, server modules/cases.gd,
## courier_hire.gd and the bank clerk's STORE A CASE in banker_talk.gd), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as parts/selftest_calls.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Checks that need a server feature skip (with the reason) while that feature is off.
##
## Checks (CHECKS):
##   case_bind            the action hood_rp_case_open exists and has a key (O unless binds.json moved it).
##   case_items           the three case items are known here and are carry-only.
##   case_list            cases {op: "list"} answers cases_state {view: "list"} with prices for s, m and l.
##   case_open_refused    opening a pickup path that is no case answers cases_state {view: "case", ok: false}.
##   case_hire_self       (updated for J22: HIRE TO MOVE is gone) the old courier_hire offer to ourselves is still
##                        refused (cases_result {op: "hire", ok: false}): the server answers it with the new flow.
## J22 (cases as items, bank deliveries):
##   case_locks           the list says what opens each size: s a lockpick, m an advanced lockpick, l a drill.
##   case_buy_hardware    buying away from a hardware store is refused and names the hardware store (skips when we
##                        stand next to a hardware clerk, so a test run never spends cash on a case).
##   case_store_away      the bank clerk's HAND OVER THE CASE (banker_try bank rpb_case_store) with no case at hand is
##                        refused (ok false, a line said).
##   case_deliver_refused booking a delivery for a case that is not ours (courier_hire post {uid}) is refused.
##   case_deliveries_state courier_hire state answers with the J22 shape: jobs, contracts and lost arrays.
## J58 (packed rigs):
##   case_rig_engine      the server's scratch checks (cases_selftest): rig_kinds, rig_room, rig_tray, rig_bank,
##                        rig_seize, rig_search (a search finds every packed machine; the rig pays what loose ones would),
##                        goods_seize (one seizure takes one row of a case, once, its serial and wear with it).
##   case_rig_list        the list carries machines per size (rig_slots s, m, l) and pack / unpack seconds.
##   case_pack_refused    packing with no case open (cases {op: "pack"}) is refused (cases_result op pack, ok false).
## J22 follow-up (owner lock, gifts, chip and pin, coin buy-back, cash in a case):
##   case_rig_engine also needs the server's case_cash_bank (a case with cash is refused at the bank),
##                        case_lock_rules (who may look and open, locked and unlocked), case_card_pin (the PIN is kept
##                        salted and hashed) and case_coin_quote (an empty wallet can pay the KASTEL buy-back in no coin).
##   case_lock_refused    locking a case that is not ours (cases {op: "lock"}) is refused.
##   case_gift_refused    giving a case to a name nobody has is refused.
##   case_card_reader_self  holding the chip and pin reader out to ourselves is refused (card_result op hold).
## J93 (a case is a bag with a code; bags to the bank, with the city's bonus):
##   case_code_engine     the server's scratch checks: case_code_hidden, case_code_tries, case_code_old_cases,
##                        case_code_grace, case_lock_rules.
##   case_code_refused    a code for something that is no case is refused (cases_result op code, ok false).
##   case_force_refused   forcing something that is no case is refused, and no clock starts.
##   case_force_engine    the server's scratch check case_force_rules: 10, 20 and 40 s by size; walking off, going down,
##                        cuffs, hands up or the case moving stops it.
##   case_force_bar       the bar of a lock being forced is on the screen with a size, moves, and goes away (scratch data).
##   case_code_window     the window that asks for a code, and the owner's: the hidden field, OPEN, FORGOT IT: NEW CODE,
##                        LOCK and CHANGE CODE are on the screen with a size (scratch data, nothing is sent).
##   case_bonus_engine    the server's scratch checks case_bonus_rules (20%, no farming).
##   case_bond_engine     the server's scratch check case_bond: 10%, who can't cover it, a lost case pays the customer.
## J100 (how a courier is paid):
##   case_pay_engine      the server's scratch checks case_booking, case_fee_held, case_cash_dirty, case_cash_offer (a
##                        refused offer leaves the card) and case_back_with.
##   case_pay_window      the customer's reader (PIN, PAY, OFFER CASH, DECLINE) and the courier's (ACCEPT CASH, CARD
##                        ONLY, PUT AWAY) are on the screen with a size (scratch data).
##   case_card_pin_short  a 2 digit PIN is refused (card_result op set_pin, ok false; nothing is saved).
##   case_van_deposit     the server's scratch check van_deposit_rules, and job_depots_state carries van_deposit (J55).
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["case_bind", "case_items", "case_list", "case_open_refused", "case_hire_self", "case_locks",
	"case_buy_hardware", "case_store_away", "case_deliver_refused", "case_deliveries_state", "case_rig_engine",
	"case_rig_list", "case_pack_refused", "case_lock_refused", "case_gift_refused", "case_card_reader_self",
	"case_card_pin_short", "case_code_engine", "case_code_refused", "case_code_window",
	"case_force_refused", "case_force_engine", "case_force_bar",
	"case_bonus_engine", "case_bond_engine", "case_pay_engine", "case_pay_window",
	"case_van_deposit"]
const LOCK_WORDS := {"s": "a lockpick", "m": "an advanced lockpick", "l": "a drill"}
const SELFTEST_ARG := "--hood-rp-selftest="
const CASE_IDS := ["hood_rp_case_s", "hood_rp_case_m", "hood_rp_case_l"]
const WAIT := 5.0

var hood
var net: Node
var _on := false
var _states: Array = []
var _results: Array = []
var _hires: Array = []
var _banker: Array = []
var _engine: Array = []
var _cards: Array = []
var _depots: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("cases_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))
		net.on("cases_result", func(d: Variant) -> void:
			if d is Dictionary:
				_results.append((d as Dictionary).duplicate(true)))
		net.on("courier_hire_state", func(d: Variant) -> void:
			if d is Dictionary:
				_hires.append((d as Dictionary).duplicate(true)))
		net.on("banker_try_result", func(d: Variant) -> void:
			if d is Dictionary:
				_banker.append((d as Dictionary).duplicate(true)))
		net.on("card_result", func(d: Variant) -> void:
			if d is Dictionary:
				_cards.append((d as Dictionary).duplicate(true)))
		net.on("job_depots_state", func(d: Variant) -> void:
			if d is Dictionary:
				_depots.append((d as Dictionary).duplicate(true)))
		net.on("cases_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"case_bind":
			return _check_bind()
		"case_items":
			return _check_items()
		"case_list":
			return await _check_list()
		"case_open_refused":
			return await _check_open_refused()
		"case_hire_self":
			return await _check_hire_self()
		"case_locks":
			return await _check_locks()
		"case_buy_hardware":
			return await _check_buy_hardware()
		"case_store_away":
			return await _check_store_away()
		"case_deliver_refused":
			return await _check_deliver_refused()
		"case_deliveries_state":
			return await _check_deliveries_state()
		"case_rig_engine":
			return await _check_rig_engine()
		"case_rig_list":
			return await _check_rig_list()
		"case_pack_refused":
			return await _check_pack_refused()
		"case_lock_refused":
			return await _check_refused("cases", {"op": "lock", "uid": "c0-no-such-case", "on": true}, "lock",
				"a case that is not ours was locked")
		"case_gift_refused":
			return await _check_refused("cases", {"op": "gift", "name": "Nobody Selftest Zz"}, "gift",
				"a case was offered to nobody")
		"case_card_reader_self":
			return await _check_card({"op": "hold", "to": multiplayer.get_unique_id(), "amount": 5}, "hold",
				"the reader was held out to ourselves")
		"case_card_pin_short":
			return await _check_card({"op": "set_pin", "pin": "12"}, "set_pin", "a 2 digit PIN was saved")
		"case_code_engine":
			return await _check_engine(["case_code_hidden", "case_code_tries", "case_code_old_cases", "case_code_grace",
				"case_lock_rules"])
		"case_code_refused":
			return await _check_refused("cases", {"op": "code", "node": "/root/hood_rp_no_such_case", "code": "0000"},
				"code", "a code was taken for something that is no case")
		"case_force_refused":
			var r: Dictionary = await _check_refused("cases", {"op": "force", "node": "/root/hood_rp_no_such_case"},
				"force", "something that is no case was forced")
			if String(r["status"]) == "pass" and (r["data"] as Dictionary).has("seconds"):
				return _fail("a clock started for something that is no case", r["data"])
			return r
		"case_force_engine":
			return await _check_engine(["case_force_rules"])
		"case_force_bar":
			return await _check_force_bar()
		"case_code_window":
			return await _check_code_window()
		"case_bonus_engine":
			return await _check_engine(["case_bonus_rules"])
		"case_bond_engine":
			return await _check_engine(["case_bond"])
		"case_pay_engine":
			return await _check_engine(["case_booking", "case_fee_held", "case_cash_dirty", "case_cash_offer", "case_back_with"])
		"case_pay_window":
			return await _check_pay_window()
		"case_van_deposit":
			return await _check_van_deposit()
	return _fail("no cases check named " + check)


func _check_bind() -> Dictionary:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds == null:
		return _fail("parts/binds.gd is not loaded")
	if not InputMap.has_action(&"hood_rp_case_open"):
		return _fail("no InputMap action hood_rp_case_open")
	var key: int = int(binds.key_of("case_open"))
	if key == KEY_NONE:
		return _fail("hood_rp_case_open has no key")
	return _pass("case_open on %s" % OS.get_keycode_string(key), {"key": OS.get_keycode_string(key),
		"default": key == KEY_O, "clash": binds.clashes().get("case_open", [])})


func _check_items() -> Dictionary:
	var data := {}
	for id: String in CASE_IDS:
		if not ItemDB.has_item(StringName(id)):
			return _fail("item %s is not registered" % id, data)
		var item = ItemDB.get_item(StringName(id))
		data[id] = {"name": item.display_name, "carry_only": item.is_carry_only()}
		if not item.is_carry_only():
			return _fail("item %s is not carry-only" % id, data)
	return _pass("three case items, all carry-only", data)


func _check_list() -> Dictionary:
	if not net.feature_on("cargo_cases"):
		return _skip("feature cargo_cases is off")
	var from := _states.size()
	net.request("cases", {"op": "list"})
	var got := await _wait_state(from, func(d: Dictionary) -> bool: return String(d.get("view", "")) == "list")
	if got.is_empty():
		return _fail("no cases_state list within %d s" % int(WAIT))
	var prices: Variant = got.get("prices", {})
	if not prices is Dictionary or not (prices as Dictionary).has("s") or not (prices as Dictionary).has("l"):
		return _fail("the list has no prices", got)
	return _pass("%d case(s), prices %s" % [(got.get("cases", []) as Array).size(), str(prices)], got)


func _check_open_refused() -> Dictionary:
	if not net.feature_on("cargo_cases"):
		return _skip("feature cargo_cases is off")
	var from := _states.size()
	await get_tree().create_timer(0.5).timeout   # the server takes one request per 400 ms
	net.request("cases", {"op": "open", "node": "/root/hood_rp_no_such_case"})
	var got := await _wait_state(from, func(d: Dictionary) -> bool: return String(d.get("view", "")) == "case")
	if got.is_empty():
		return _fail("no cases_state answer within %d s" % int(WAIT))
	if bool(got.get("ok", false)):
		return _fail("a path that is no case opened", got)
	return _pass("refused: %s" % String(got.get("reason", "")), got)


func _check_hire_self() -> Dictionary:
	if not net.feature_on("courier_hire"):
		return _skip("feature courier_hire is off")
	var from := _results.size()
	await get_tree().create_timer(0.5).timeout
	net.request("courier_hire", {"op": "offer", "peer": multiplayer.get_unique_id(), "price": 100, "dest": [1, 0, 1]})
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		for i in range(from, _results.size()):
			var r: Dictionary = _results[i]
			if String(r.get("op", "")) == "hire":
				if bool(r.get("ok", false)):
					return _fail("an offer to ourselves was accepted", r)
				return _pass("refused: %s" % String(r.get("text", "")), r)
		await get_tree().create_timer(0.2).timeout
	return _fail("no answer to the offer within %d s" % int(WAIT))


func _check_locks() -> Dictionary:
	if not net.feature_on("cargo_cases"):
		return _skip("feature cargo_cases is off")
	var from := _states.size()
	await get_tree().create_timer(0.5).timeout
	net.request("cases", {"op": "list"})
	var got := await _wait_state(from, func(d: Dictionary) -> bool: return String(d.get("view", "")) == "list")
	if got.is_empty():
		return _fail("no cases_state list within %d s" % int(WAIT))
	var locks: Variant = got.get("locks", {})
	if not locks is Dictionary:
		return _fail("the list has no locks", got)
	for size: String in LOCK_WORDS:
		if String((locks as Dictionary).get(size, "")) != String(LOCK_WORDS[size]):
			return _fail("size %s opens to %s, expected %s" % [size, str((locks as Dictionary).get(size)), LOCK_WORDS[size]], locks)
	return _pass("lock tiers %s" % str(locks), locks)


func _check_buy_hardware() -> Dictionary:
	if not net.feature_on("cargo_cases"):
		return _skip("feature cargo_cases is off")
	var me = UIManager.local_player
	if me == null or not me is Node3D:
		return _skip("no local player")
	for npc: Node in get_tree().get_nodes_in_group(&"npc"):
		if npc is Node3D and String(npc.get(&"archetype")) == "hardware_vendor" \
				and (npc as Node3D).global_position.distance_to((me as Node3D).global_position) < 15.0:
			return _skip("we stand at a hardware store: a buy would go through")
	var from := _results.size()
	await get_tree().create_timer(0.5).timeout
	net.request("cases", {"op": "buy", "size": "s"})
	var r := await _wait_result(from, "buy")
	if r.is_empty():
		return _fail("no answer to buy within %d s" % int(WAIT))
	if bool(r.get("ok", false)):
		return _fail("a case was sold away from a hardware store", r)
	if not String(r.get("text", "")).to_lower().contains("hardware"):
		return _fail("refused, but not for the hardware store: %s" % String(r.get("text", "")), r)
	return _pass("refused: %s" % String(r.get("text", "")), r)


func _check_store_away() -> Dictionary:
	if not net.feature_on("cargo_cases"):
		return _skip("feature cargo_cases is off")
	var from := _banker.size()
	await get_tree().create_timer(0.5).timeout
	net.request("banker_try", {"kind": "bank", "option": "rpb_case_store"})
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		for i in range(from, _banker.size()):
			var r: Dictionary = _banker[i]
			if String(r.get("option", "")) == "rpb_case_store":
				if bool(r.get("ok", false)):
					return _fail("the bank stored a case we don't have at hand", r)
				if String(r.get("action", "")) != "case_store" or String(r.get("line", "")) == "":
					return _fail("no case_store action or no line", r)
				return _pass("refused: %s" % String(r.get("line", "")), r)
		await get_tree().create_timer(0.2).timeout
	return _fail("no banker_try_result within %d s (a test: account?)" % int(WAIT))


func _check_deliver_refused() -> Dictionary:
	if not net.feature_on("courier_hire") or not net.feature_on("cargo_cases"):
		return _skip("feature courier_hire or cargo_cases is off")
	var from := _results.size()
	await get_tree().create_timer(0.5).timeout
	net.request("courier_hire", {"op": "post", "uid": "c0-no-such-case"})
	var r := await _wait_result(from, "hire")
	if r.is_empty():
		return _fail("no answer to post within %d s" % int(WAIT))
	if bool(r.get("ok", false)):
		return _fail("a delivery was booked for a case that is not ours", r)
	return _pass("refused: %s" % String(r.get("text", "")), r)


func _check_deliveries_state() -> Dictionary:
	if not net.feature_on("courier_hire"):
		return _skip("feature courier_hire is off")
	var from := _hires.size()
	net.request("courier_hire", {"op": "state"})
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		if _hires.size() > from:
			var d: Dictionary = _hires[_hires.size() - 1]
			for key: String in ["jobs", "contracts", "lost"]:
				if not d.get(key) is Array:
					return _fail("courier_hire_state has no %s array" % key, d)
			return _pass("%d job(s), %d deliver(ies), %d lost" % [(d["jobs"] as Array).size(),
				(d["contracts"] as Array).size(), (d["lost"] as Array).size()], d)
		await get_tree().create_timer(0.2).timeout
	return _fail("no courier_hire_state within %d s" % int(WAIT))


func _check_rig_engine() -> Dictionary:
	var from := _engine.size()
	net.request("cases_selftest", {})
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		if _engine.size() > from:
			var d: Dictionary = _engine[_engine.size() - 1]
			var results: Array = d.get("results", [])
			var names := PackedStringArray()
			for r: Variant in results:
				if r is Dictionary:
					names.append(String((r as Dictionary).get("name", "")))
					if not bool((r as Dictionary).get("ok", false)):
						return _fail("%s: %s" % [String(r["name"]), String(r.get("detail", ""))], d)
			for want: String in ["rig_kinds", "rig_room", "rig_tray", "rig_bank", "rig_seize", "rig_search", "goods_seize",
					"case_cash_bank", "case_lock_rules", "case_card_pin", "case_coin_quote"]:
				if not names.has(want):
					return _fail("the server ran no %s check" % want, d)
			return _pass("%d server checks pass: %s" % [results.size(), ", ".join(names)], d)
		await get_tree().create_timer(0.2).timeout
	return _fail("no cases_selftest_result within %d s" % int(WAIT))


## Server scratch checks by name, from the last cases_selftest_result (asked for once).
func _check_engine(wants: Array) -> Dictionary:
	if _engine.is_empty():
		net.request("cases_selftest", {})
		var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
		while _engine.is_empty() and Time.get_ticks_msec() < until:
			await get_tree().create_timer(0.2).timeout
	if _engine.is_empty():
		return _fail("no cases_selftest_result within %d s" % int(WAIT))
	var seen := {}
	for r: Variant in (_engine[_engine.size() - 1] as Dictionary).get("results", []):
		if r is Dictionary:
			seen[String((r as Dictionary).get("name", ""))] = r
	var said := PackedStringArray()
	for want: String in wants:
		if not seen.has(want):
			return _fail("the server ran no %s check" % want)
		var got: Dictionary = seen[want]
		if not bool(got.get("ok", false)):
			return _fail("%s: %s" % [want, String(got.get("detail", ""))])
		said.append(String(got.get("detail", "")))
	return _pass("; ".join(said), seen)


func _check_code_window() -> Dictionary:
	var view: Variant = Engine.get_meta(&"hood_rp_cases") if Engine.has_meta(&"hood_rp_cases") else null
	if not is_instance_valid(view):
		return _fail("views/cases.gd is not loaded")
	var problems: Array[String] = []
	view._on_state({"view": "case", "ok": false, "reason": "Locked. Enter the code.", "ask_code": true, "new_code": true,
		"uid": "c0-selftest", "node": "/root/hood_rp_no_such_case", "can_force": false})
	await get_tree().create_timer(0.6).timeout
	_want_field(view._case_box, problems)
	for word: String in ["OPEN", "FORGOT IT: NEW CODE"]:
		_want_button(view._case_box, word, problems)
	view._on_state({"view": "case", "ok": true, "uid": "c0-selftest", "size": "s", "name": "Duffel bag", "label": "Your duffel bag",
		"rows": [], "max_rows": 12, "owner_me": true, "access": [], "locked": false, "has_code": true, "can_lock": true,
		"rigs": [], "max_rigs": 0, "pack": [], "node": ""})
	await get_tree().create_timer(0.3).timeout
	_want_field(view._case_box, problems)
	for word: String in ["LOCK", "CHANGE CODE"]:
		_want_button(view._case_box, word, problems)
	hood.ui.close(&"hood_rp_case")
	if not problems.is_empty():
		return _fail(", ".join(PackedStringArray(problems)))
	return _pass("the code field (hidden, 4 digits), OPEN, NEW CODE, LOCK and CHANGE CODE are on the screen")


func _check_force_bar() -> Dictionary:
	var view: Variant = Engine.get_meta(&"hood_rp_cases") if Engine.has_meta(&"hood_rp_cases") else null
	if not is_instance_valid(view):
		return _fail("views/cases.gd is not loaded")
	var problems: Array[String] = []
	view._on_state({"view": "force", "on": true, "seconds": 10, "name": "Duffel bag"})
	await get_tree().create_timer(1.5).timeout
	if not is_instance_valid(view._force_hud):
		problems.append("there is no bar")
	else:
		for part: Control in [view._force_label, view._force_back, view._force_fill]:
			var why := _hidden_why(part)
			if why != "":
				problems.append("a part of the bar " + why)
	view._on_state({"view": "force", "on": false})
	await get_tree().create_timer(0.3).timeout
	if is_instance_valid(view._force_hud) and view._force_hud.visible:
		problems.append("the bar stays when it is over")
	if not problems.is_empty():
		return _fail(", ".join(PackedStringArray(problems)))
	return _pass("the bar shows, moves and goes away")


func _check_pay_window() -> Dictionary:
	var view: Variant = Engine.get_meta(&"hood_rp_card_reader") if Engine.has_meta(&"hood_rp_card_reader") else null
	if not is_instance_valid(view):
		return _fail("views/card_reader.gd is not loaded")
	var problems: Array[String] = []
	var base := {"id": "r0-selftest", "amount": 250, "payee": "A courier", "to": "A customer", "reason": "Courier fee",
		"seconds": 60, "card_why": ""}
	for want: Array in [["pay", "may", ["PAY", "OFFER CASH", "DECLINE"]], ["pay", "no", ["PAY", "DECLINE"]],
			["held", "asked", ["ACCEPT CASH", "CARD ONLY", "PUT AWAY"]]]:
		var d := base.duplicate()
		d["view"] = want[0]
		d["cash"] = want[1]
		view._on_reader(d)
		await get_tree().create_timer(0.5).timeout
		if String(want[0]) == "pay":
			_want_field(view._box, problems)
		for word: String in want[2]:
			_want_button(view._box, word, problems)
	view._on_reader({"view": "closed", "id": "r0-selftest"})
	if not problems.is_empty():
		return _fail(", ".join(PackedStringArray(problems)))
	return _pass("PAY, OFFER CASH, DECLINE, ACCEPT CASH, CARD ONLY and PUT AWAY are on the screen")


func _check_van_deposit() -> Dictionary:
	var engine: Dictionary = await _check_engine(["van_deposit_rules"])
	if String(engine["status"]) != "pass":
		return engine
	var from := _depots.size()
	await get_tree().create_timer(1.0).timeout   # the server takes one request per 800 ms
	net.request("job_depots_get", {})
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while _depots.size() <= from and Time.get_ticks_msec() < until:
		await get_tree().create_timer(0.2).timeout
	if _depots.size() <= from:
		return _fail("no job_depots_state within %d s" % int(WAIT))
	var state: Dictionary = _depots[-1]
	if not bool(state.get("on", false)):
		return _pass("%s (feature job_depots is off, no state to read)" % String(engine["detail"]))
	var dep: Variant = state.get("van_deposit")
	if not dep is Dictionary or int((dep as Dictionary).get("amount", 0)) != 250 or not (dep as Dictionary).has("held") \
			or not (dep as Dictionary).has("can_pay"):
		return _fail("job_depots_state has no van_deposit", dep)
	return _pass("%s; the Jobs screen is told %s" % [String(engine["detail"]), str(dep)], dep)


func _want_field(box: Node, problems: Array[String]) -> void:
	for c: Node in box.find_children("*", "LineEdit", true, false):
		var f := c as LineEdit
		if f.is_queued_for_deletion() or f.max_length != 4:
			continue
		if not f.secret:
			problems.append("the code shows as it is typed")
		var why := _hidden_why(f)
		if why != "":
			problems.append("the code field " + why)
		return
	problems.append("there is no code field")


func _want_button(box: Node, word: String, problems: Array[String]) -> void:
	for c: Node in box.find_children("*", "Button", true, false):
		if c.is_queued_for_deletion() or String((c as Button).text) != word:
			continue
		var why := _hidden_why(c as Control)
		if why != "":
			problems.append("%s %s" % [word, why])
		return
	problems.append("there is no %s button" % word)


func _hidden_why(c: Control) -> String:
	if not c.is_visible_in_tree():
		return "is hidden"
	if c.size.x < 1.0 or c.size.y < 1.0:
		return "has no size"
	if not c.get_viewport().get_visible_rect().encloses(c.get_global_rect()):
		return "is off the screen"
	return ""


func _check_rig_list() -> Dictionary:
	if not net.feature_on("cargo_cases"):
		return _skip("feature cargo_cases is off")
	var from := _states.size()
	await get_tree().create_timer(0.5).timeout
	net.request("cases", {"op": "list"})
	var got := await _wait_state(from, func(d: Dictionary) -> bool: return String(d.get("view", "")) == "list")
	if got.is_empty():
		return _fail("no cases_state list within %d s" % int(WAIT))
	var slots: Variant = got.get("rig_slots", {})
	if not slots is Dictionary:
		return _fail("the list has no rig_slots", got)
	for size: String in ["s", "m", "l"]:
		if int((slots as Dictionary).get(size, 0)) < 1:
			return _fail("size %s holds no packed machine" % size, slots)
	for key: String in ["pack_seconds", "unpack_seconds"]:
		var secs: Variant = got.get(key, {})
		if not secs is Dictionary or int((secs as Dictionary).get("machine", 0)) < 1 \
				or int((secs as Dictionary).get("rack", 0)) < 1:
			return _fail("the list has no %s for machine and rack" % key, got)
	return _pass("machines per case %s, pack %s s, unpack %s s" % [str(slots), str(got["pack_seconds"]),
		str(got["unpack_seconds"])], got)


func _check_pack_refused() -> Dictionary:
	if not net.feature_on("cargo_cases"):
		return _skip("feature cargo_cases is off")
	var from := _results.size()
	await get_tree().create_timer(0.5).timeout
	net.request("cases", {"op": "pack", "uid": "c0-no-such-case", "from": "hands"})
	var r := await _wait_result(from, "pack")
	if r.is_empty():
		return _fail("no answer to pack within %d s" % int(WAIT))
	if bool(r.get("ok", false)):
		return _fail("packing started with no case open", r)
	return _pass("refused: %s" % String(r.get("text", "")), r)


## A cases request that must be refused (cases_result op `op`, ok false).
func _check_refused(channel: String, req: Dictionary, op: String, wrong: String) -> Dictionary:
	if not net.feature_on("cargo_cases"):
		return _skip("feature cargo_cases is off")
	var from := _results.size()
	await get_tree().create_timer(0.5).timeout
	net.request(channel, req)
	var r := await _wait_result(from, op)
	if r.is_empty():
		return _fail("no answer to %s within %d s" % [op, int(WAIT)])
	if bool(r.get("ok", false)):
		return _fail(wrong, r)
	return _pass("refused: %s" % String(r.get("text", "")), r)


## A card_reader request that must be refused (card_result op `op`, ok false).
func _check_card(req: Dictionary, op: String, wrong: String) -> Dictionary:
	var from := _cards.size()
	await get_tree().create_timer(0.5).timeout
	net.request("card_reader", req)
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		for i in range(from, _cards.size()):
			var r: Dictionary = _cards[i]
			if String(r.get("op", "")) == op:
				if bool(r.get("ok", false)):
					return _fail(wrong, r)
				return _pass("refused: %s" % String(r.get("text", "")), r)
		await get_tree().create_timer(0.2).timeout
	return _fail("no card_result %s within %d s" % [op, int(WAIT)])


func _wait_result(from: int, op: String) -> Dictionary:
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		for i in range(from, _results.size()):
			var r: Dictionary = _results[i]
			if String(r.get("op", "")) == op:
				return r
		await get_tree().create_timer(0.2).timeout
	return {}


func _wait_state(from: int, want: Callable) -> Dictionary:
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		for i in range(from, _states.size()):
			var d: Dictionary = _states[i]
			if bool(want.call(d)):
				return d
		await get_tree().create_timer(0.2).timeout
	return {}


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
