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
##                        rig_seize, rig_search (a search finds every packed machine; the rig pays what loose ones would).
##   case_rig_list        the list carries machines per size (rig_slots s, m, l) and pack / unpack seconds.
##   case_pack_refused    packing with no case open (cases {op: "pack"}) is refused (cases_result op pack, ok false).
## J22 follow-up (owner lock, gifts, chip and pin, coin buy-back, cash in a case):
##   case_rig_engine also needs the server's case_cash_bank (a case with cash is refused at the bank),
##                        case_lock_rules (who may look and open, locked and unlocked), case_card_pin (the PIN is kept
##                        salted and hashed) and case_coin_quote (an empty wallet can pay the KASTEL buy-back in no coin).
##   case_lock_refused    locking a case that is not ours (cases {op: "lock"}) is refused.
##   case_gift_refused    giving a case to a name nobody has is refused.
##   case_card_reader_self  holding the chip and pin reader out to ourselves is refused (card_result op hold).
##   case_card_pin_short  a 2 digit PIN is refused (card_result op set_pin, ok false; nothing is saved).
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["case_bind", "case_items", "case_list", "case_open_refused", "case_hire_self", "case_locks",
	"case_buy_hardware", "case_store_away", "case_deliver_refused", "case_deliveries_state", "case_rig_engine",
	"case_rig_list", "case_pack_refused", "case_lock_refused", "case_gift_refused", "case_card_reader_self",
	"case_card_pin_short"]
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
			for want: String in ["rig_kinds", "rig_room", "rig_tray", "rig_bank", "rig_seize", "rig_search",
					"case_cash_bank", "case_lock_rules", "case_card_pin", "case_coin_quote"]:
				if not names.has(want):
					return _fail("the server ran no %s check" % want, d)
			return _pass("%d server checks pass: %s" % [results.size(), ", ".join(names)], d)
		await get_tree().create_timer(0.2).timeout
	return _fail("no cases_selftest_result within %d s" % int(WAIT))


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
