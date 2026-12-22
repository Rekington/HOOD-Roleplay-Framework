extends Node
## Tester checks for lease setups (J71) and rigs back to the vault at 80/20 (J28): server modules/lease_setups.gd and
## vault.gd, the Leases app (views/lease_window.gd). Run by parts/selftest.gd. MIT License, Copyright (c) 2026
## Rekington. Same shape as parts/selftest_cases.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
##
## Checks (CHECKS):
##   leasesetup_engine     lease_setup {op: "selftest"}: the server's own checks on scratch data all pass:
##                         rig_payout_80_20 (J28: $1001 keeps $800, coins keep 80 % rounded down, nothing stays
##                         nothing), setup_settings_only (no contents in a saved state), setup_mounts (a rack's
##                         printers and miners, no tray), setup_miner_any_coin, setup_plan_missing (only what the
##                         vaults hold is placed, the rest is listed), setup_xform_round_trip (a tilt on all three
##                         axes comes back exactly), and setup_crash_*: a crash between our save and the world save,
##                         simulated in a scratch folder (data/pocket_moves.gd run_setup_selftest). Of
##                         data/left_pieces.gd: setup_pieces_found (low, tall, wall, ceiling and door pieces in every
##                         flat, garage and The Crib are found in that home alone), setup_pieces_packed (each goes into a
##                         vault once, none stays, and a crash gives them back), setup_sweep_owner.
##   leasesetup_refused    SAVE SETUP on a place we do not lease is refused (lease_setup_result ok false); skipped if
##                         every listing is ours or the feature is off.
##   leasesetup_view       the Leases app has the setup part (views/lease_window.gd _fill_setup, _setup_op).
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["leasesetup_engine", "leasesetup_refused", "leasesetup_view"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "lease_setups"
const WAIT := 6.0
const ENGINE_CHECKS := ["rig_payout_80_20", "setup_settings_only", "setup_mounts", "setup_miner_any_coin",
	"setup_plan_missing", "setup_xform_round_trip", "setup_crash_load", "setup_crash_lease_end", "setup_crash_many",
	"setup_crash_compact", "setup_crash_bag", "setup_link_types", "setup_sweep_owner", "setup_pieces_found", "setup_pieces_packed"]
## Server files these cover besides lease_setups.gd, for tools/tester/pick_checks.py.
const COVERS := ["left_pieces.gd", "flat_to_ceiling.gd", "leases.gd", "vault.gd", "pocket_moves.gd"]

var hood
var net: Node
var _on := false
var _engine: Array = []
var _results: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("lease_setups_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))
	net.on("lease_setup_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	match check:
		"leasesetup_engine":
			return await _check_engine()
		"leasesetup_refused":
			return await _check_refused()
		"leasesetup_view":
			return _check_view()
	return _fail("no lease setup check named " + check)


func _check_engine() -> Dictionary:
	await get_tree().create_timer(1.2).timeout   # the server takes one lease_setup a second
	var since := _engine.size()
	net.request("lease_setup", {"op": "selftest"})
	if not await _wait(func() -> bool: return _engine.size() > since):
		return _fail("no lease_setups_selftest_result within %.0f s" % WAIT)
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
	return _pass("the server's checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_refused() -> Dictionary:
	if not net.feature_on(FEATURE):
		return _skip("feature %s is off" % FEATURE)
	var listings: Variant = net.shared("listings", {})
	var leases: Variant = net.shared("leases", {})
	var pid := ""
	if listings is Dictionary:
		for key: Variant in listings:
			var entry: Variant = (leases as Dictionary).get(key) if leases is Dictionary else null
			var holder := String((entry as Dictionary).get("holder", "")) if entry is Dictionary else ""
			if holder == "" or not net.is_mine(holder):
				pid = String(key)
				break
	if pid == "":
		return _skip("every listing is ours")
	await get_tree().create_timer(1.2).timeout
	var since := _results.size()
	net.request("lease_setup", {"op": "save", "property_id": pid})
	if not await _wait(func() -> bool: return _results.size() > since):
		return _fail("no lease_setup_result within %.0f s" % WAIT)
	var d: Dictionary = _results[since]
	if bool(d.get("ok", true)):
		return _fail("saving a setup of %s, not ours, was accepted" % pid, d)
	return _pass("refused on %s: %s" % [pid, String(d.get("text", ""))], d)


func _check_view() -> Dictionary:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var view: Variant = (views as Dictionary).get("lease_window") if views is Dictionary else null
	if not view is Object:
		return _fail("views/lease_window.gd is not loaded")
	if not view.has_method(&"_fill_setup") or not view.has_method(&"_setup_op"):
		return _fail("views/lease_window.gd has no setup part")
	var was := [view._pid, view._setup_pid, view._setup]
	view._pid = "selftest"
	view._setup_pid = "selftest"
	view._setup = {"saved": true, "items": 3, "types": [{"id": "power", "n": 5, "open": 2}, {"id": "network", "n": 8, "open": 0}]}
	var said := PackedStringArray()
	for made: Control in view._fill_setup():
		for label: Node in [made] + made.find_children("*", "Label", true, false):
			if label is Label:
				said.append((label as Label).text)
		made.free()
	view._pid = was[0]
	view._setup_pid = was[1]
	view._setup = was[2]
	if not said.has("Power wires") or not said.has("5, 2 to put in") or not said.has("Network cables") or not said.has("8") or said.has("Water pipes"):
		return _fail("the kinds of links are told as %s" % ", ".join(said))
	return _pass("the Leases app has SAVE SETUP and LOAD SETUP, and tells the kinds of links apart")


func _wait(done: Callable) -> bool:
	var waited := 0.0
	while waited < WAIT and not bool(done.call()):
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	return bool(done.call())


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
