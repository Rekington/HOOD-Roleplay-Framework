extends Node
## Tester checks for the city's ATMs on an RP server (G12, parts/atm.gd, patches/atm_vault_*.gd, server
## modules/economy.gd bank_open / bank_move), run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington.
## Same shape as parts/selftest_economy.gd and selftest_police.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). It reads the ATM part through main.gd `views` (piece "atm") and the game's ATM window
## (UIManager.find_window(&"atm"), the patched scripts/ui/atm_window.gd) without opening it.
##
## Checks (CHECKS, normal mode, last in the run: atm_withdraw moves the tester to an ATM):
##   atm_patch_live      the ATM window has our helpers (__hood_rp_atm_bank: the mod.json patches are live) and
##                       Engine meta hood_rp_atm is our part, and on RP the helper hands back the part.
##   atm_balance_server  bank_open is answered (bank_state ok) and the ATM window's balance helper gives exactly the
##                       server's `vault` (never the shared family bank), and its balance line reads that amount.
##   atm_refused         a bank_move with amount -5 is answered with move {ok false, reason "didn't understand"} and
##                       the vault is unchanged; away from every ATM and the bank, a withdraw of $1 is answered with
##                       move {ok false, reason naming the bank or an ATM} and the vault is unchanged (that half is
##                       skipped when we spawned next to one).
##   atm_withdraw        run_tester.py brings us beside the nearest working world ATM (admin step "bring"); bank_state
##                       says where "atm" (or "bank"). If the vault is empty and we carry cash, $1 is deposited first
##                       (move ok, amount 1, vault +1, pocket -1). Then $1 is withdrawn: move ok, amount 1, the vault
##                       down 1, the pocket up 1, and the ATM window's balance helper shows the new vault. With no cash
##                       anywhere: the withdraw must be refused ("no cash in your vault") and the check skips.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)` -> {status, detail, data}. parts/selftest.gd
## sets `step_fn` and `has_token` before each check (as for the police checks).

const CHECKS := ["atm_patch_live", "atm_balance_server", "atm_refused", "atm_withdraw"]
const SELFTEST_ARG := "--hood-rp-selftest="
const PIECE := "atm"
const WINDOW := &"atm"
const META := &"hood_rp_atm"
const ATM_GROUP := &"atm"
const REACH := 4.5            # props/atm.gd REACH, the server's ATM_REACH
const GAP := 0.5              # between two requests of one kind (the server takes one per 0.4 s)
const TIMEOUT := 6.0
const BRING_WAIT := 90.0

var hood
var net: Node
var step_fn: Callable         # set by parts/selftest.gd: _step(step, args) for run_tester.py
var has_token := false        # set by parts/selftest.gd: run_tester.py acts on our steps
var _on := false
var _states: Array = []       # every bank_state heard, in order


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("bank_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if net == null or not net.active:
		return _fail("RP is not active")
	match check:
		"atm_patch_live":
			return _check_patch_live()
		"atm_balance_server":
			return await _check_balance_server()
		"atm_refused":
			return await _check_refused()
		"atm_withdraw":
			return await _check_withdraw()
	return _fail("no atm check named " + check)


# ------------------------------------------------------------------ checks

func _check_patch_live() -> Dictionary:
	var win := _window()
	var part := _view(PIECE)
	var data := {"window": win != null, "part": part != null}
	if win == null:
		return _fail("the game's ATM window (atm) is not in the UI", data)
	if part == null:
		return _fail("parts/atm.gd is not loaded", data)
	for fn: String in ["__hood_rp_atm", "__hood_rp_atm_bank", "__hood_rp_atm_room", "__hood_rp_atm_money"]:
		if not win.has_method(StringName(fn)):
			return _fail("the ATM window has no %s: the mod.json patches are not live" % fn, data)
	var meta: Variant = Engine.get_meta(META) if Engine.has_meta(META) else null
	data["meta_is_part"] = meta == part
	if meta != part:
		return _fail("Engine meta hood_rp_atm is not parts/atm.gd", data)
	if win.call(&"__hood_rp_atm") != part:
		return _fail("on RP the window's __hood_rp_atm() did not hand back parts/atm.gd", data)
	return _pass("ATM window patched; helpers reach parts/atm.gd", data)


func _check_balance_server() -> Dictionary:
	var st := await _fresh_state()
	var data := {"state": _brief(st)}
	if st.is_empty():
		return _fail("no bank_state within %d s of bank_open" % int(TIMEOUT), data)
	if not bool(st.get("ok", false)):
		return _fail("bank_state ok false: %s" % st.get("reason", ""), data)
	var win := _window()
	if win == null:
		return _fail("the game's ATM window (atm) is not in the UI", data)
	var vault := int(st.get("vault", -1))
	var shown := int(win.call(&"__hood_rp_atm_bank"))
	var line := String(win.call(&"__hood_rp_atm_money", 0))
	data["shown"] = shown
	data["line"] = line
	data["family_bank"] = GameState.bank_balance()
	if shown != vault:
		return _fail("the ATM shows %d, the server's vault is %d" % [shown, vault], data)
	if line != GameState.format_money(vault):
		return _fail("the ATM balance line reads \"%s\", expected %s" % [line, GameState.format_money(vault)], data)
	return _pass("the ATM shows the server's vault: %s" % line, data)


func _check_refused() -> Dictionary:
	var part := _view(PIECE)
	if part == null:
		return _fail("parts/atm.gd is not loaded")
	var before := await _fresh_state()
	var data := {"before": _brief(before)}
	if not bool(before.get("ok", false)):
		return _fail("no bank_state with ok true", data)
	var problems: Array[String] = []
	await _wait(GAP)
	var bad := await _move({"dir": "withdraw", "amount": -5})
	data["bad_request"] = bad
	if bad.is_empty():
		problems.append("bank_move with amount -5 got no move answer")
	elif bool(bad.get("ok", true)) or not String(bad.get("reason", "")).contains("didn't understand"):
		problems.append("amount -5: ok %s, reason \"%s\"" % [bad.get("ok"), bad.get("reason", "")])
	if String(before.get("where", "")) != "":
		data["away"] = "skipped: we stand at %s" % before.get("where")
	else:
		await _wait(GAP)
		var away := await _move({"dir": "withdraw", "amount": 1})
		data["away"] = away
		if away.is_empty():
			problems.append("withdraw away from every ATM got no move answer")
		elif bool(away.get("ok", true)) or int(away.get("amount", -1)) != 0 \
				or not String(away.get("reason", "")).contains("ATM"):
			problems.append("withdraw away: ok %s, amount %s, reason \"%s\"" % [away.get("ok"), away.get("amount"),
				away.get("reason", "")])
	var after := await _fresh_state()
	data["after"] = _brief(after)
	if int(after.get("vault", -1)) != int(before.get("vault", -2)):
		problems.append("the vault changed on a refused move: %s -> %s" % [before.get("vault"), after.get("vault")])
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("refused moves answered ok false with the reason; vault unchanged", data)


func _check_withdraw() -> Dictionary:
	var part := _view(PIECE)
	var win := _window()
	if part == null or win == null:
		return _fail("parts/atm.gd or the ATM window is missing")
	var atm := _nearest_atm()
	var data := {}
	if atm == null:
		return _fail("no working world ATM (group atm) in the world", data)
	data["atm"] = str(atm.global_position)
	data["start_distance"] = snappedf(_distance_to(atm.global_position), 0.1)
	var st := await _fresh_state()
	if String(st.get("where", "")) == "":
		if not has_token or not step_fn.is_valid():
			return _skip("not at an ATM and no run_tester.py token to bring us to one", data)
		for side: float in [1.5, -1.5]:
			var spot := atm.global_position + atm.global_transform.basis.z.normalized() * side
			step_fn.call("bring", "%.2f %.2f %.2f" % [spot.x, spot.y + 0.3, spot.z])
			await _wait_for(func() -> bool: return _distance_to(atm.global_position) < REACH, BRING_WAIT)
			await _wait(1.0)
			st = await _fresh_state()
			if String(st.get("where", "")) != "":
				break
		data["distance"] = snappedf(_distance_to(atm.global_position), 0.1)
		if String(st.get("where", "")) == "":
			return _fail("brought beside the ATM but the server does not count us at an ATM", data)
	data["where"] = st.get("where", "")
	data["before"] = _brief(st)
	var vault := int(st.get("vault", 0))
	var pocket := int(st.get("pocket", 0))
	if vault <= 0 and pocket > 0:
		await _wait(GAP)
		var dep := await _move({"dir": "deposit", "amount": 1})
		data["deposit"] = dep
		var after_dep := await _fresh_state()
		data["after_deposit"] = _brief(after_dep)
		if not bool(dep.get("ok", false)) or int(dep.get("amount", 0)) != 1:
			return _fail("deposit $1 at the ATM: ok %s, reason \"%s\"" % [dep.get("ok"), dep.get("reason", "")], data)
		if int(after_dep.get("vault", 0)) != vault + 1 or int(after_dep.get("pocket", 0)) != pocket - 1:
			return _fail("deposit $1 moved vault %d -> %s, pocket %d -> %s" % [vault, after_dep.get("vault"), pocket,
				after_dep.get("pocket")], data)
		vault = int(after_dep.get("vault", 0))
		pocket = int(after_dep.get("pocket", 0))
	await _wait(GAP)
	var wd := await _move({"dir": "withdraw", "amount": 1})
	data["withdraw"] = wd
	var after := await _fresh_state()
	data["after"] = _brief(after)
	if vault <= 0:
		if bool(wd.get("ok", true)) or not String(wd.get("reason", "")).contains("no cash in your vault"):
			return _fail("withdraw from an empty vault: ok %s, reason \"%s\"" % [wd.get("ok"), wd.get("reason", "")],
				data)
		return _skip("no cash in the vault or the pockets to move; the empty-vault refusal is right", data)
	if not bool(wd.get("ok", false)) or int(wd.get("amount", 0)) != 1:
		return _fail("withdraw $1 at the ATM: ok %s, amount %s, reason \"%s\"" % [wd.get("ok"), wd.get("amount"),
			wd.get("reason", "")], data)
	if int(after.get("vault", 0)) != vault - 1 or int(after.get("pocket", 0)) != pocket + 1:
		return _fail("withdraw $1 moved vault %d -> %s, pocket %d -> %s" % [vault, after.get("vault"), pocket,
			after.get("pocket")], data)
	var shown := int(win.call(&"__hood_rp_atm_bank"))
	data["shown"] = shown
	if shown != int(after.get("vault", -1)):
		return _fail("after the withdraw the ATM shows %d, the server's vault is %s" % [shown, after.get("vault")], data)
	return _pass("at the ATM: withdraw $1 moved the vault %d -> %d and the pocket %d -> %d; the ATM shows %d" % [
		vault, vault - 1, pocket, pocket + 1, shown], data)


# ------------------------------------------------------------------ helpers

## bank_open, then the next bank_state ({} if none within TIMEOUT).
func _fresh_state() -> Dictionary:
	var from := _states.size()
	net.request("bank_open", {})
	if not await _wait_for(func() -> bool: return _states.size() > from, TIMEOUT):
		return {}
	return _states.back()


## bank_move through parts/atm.gd's own route (its req numbering); returns the answer's `move` ({} if none).
func _move(req: Dictionary) -> Dictionary:
	var part := _view(PIECE)
	var from := _states.size()
	var amount: int = int(req.get("amount", 0))
	var id := 0
	if amount > 0:
		id = int(part.call(&"send_move", String(req.get("dir", "")), amount))
	else:
		id = 900000 + from
		net.request("bank_move", {"dir": req.get("dir", ""), "amount": amount, "req": id})
	if id == 0:
		return {}
	var found := {}
	var end := Time.get_ticks_msec() + int(TIMEOUT * 1000.0)
	while Time.get_ticks_msec() < end:
		for i in range(from, _states.size()):
			var m: Variant = (_states[i] as Dictionary).get("move", null)
			if m is Dictionary and int((m as Dictionary).get("req", 0)) == id:
				found = m
		if not found.is_empty():
			return found
		await _wait(0.1)
	return found


func _brief(st: Dictionary) -> Dictionary:
	return {"ok": st.get("ok"), "vault": st.get("vault"), "pocket": st.get("pocket"), "where": st.get("where")}


func _nearest_atm() -> Node3D:
	var me := UIManager.local_player as Node3D
	if me == null:
		return null
	var best: Node3D = null
	for node: Node in get_tree().get_nodes_in_group(ATM_GROUP):
		var atm := node as Node3D
		if atm == null or atm.has_meta(&"prop_item_id"):
			continue
		if atm.has_method(&"is_broken") and bool(atm.call(&"is_broken")):
			continue
		if best == null or me.global_position.distance_to(atm.global_position) \
				< me.global_position.distance_to(best.global_position):
			best = atm
	return best


func _distance_to(to: Vector3) -> float:
	var me := UIManager.local_player as Node3D
	if me == null or not is_instance_valid(me):
		return INF
	return me.global_position.distance_to(to)


func _window() -> Object:
	return UIManager.find_window(WINDOW) if UIManager != null else null


func _view(piece: String) -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var node: Variant = (views as Dictionary).get(piece) if views is Dictionary else null
	return node if node is Object else null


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
