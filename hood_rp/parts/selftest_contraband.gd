extends Node
## Tester checks for printers and miners as Black Market contraband, searches and seizure rewards (server
## modules/market.gd and modules/contraband.gd, client views/market.gd and views/police.gd), run by parts/selftest.gd. All rights reserved (private test build, see LICENSE).,
## Copyright (c) 2026 Rekington. Docs: docs/market.md "Printers and miners", docs/police.md "Searches".
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check().
##
## Checks (CHECKS, normal mode):
##   contraband_client_sort  the client's own rule (views/market.gd _classify) puts every printer and miner size on
##                           the Black Market, never the Market (what the sell list shows). Skips without the
##                           market view.
##   contraband_server       contraband_selftest: the server's own checks all pass: black_market_only (classify),
##                           legal_refused, kept_listings (a printer and, with crypto on, a miner always on the Black
##                           Market), kept_never_expires, found_kinds (a search finds printers, miners, guns and drugs
##                           with their reward kind, and not legal goods), whole_kit_listed (a search lists every Kit and
##                           Disguise piece, the legal ones marked and not for seizing), reward_rules (no reward for your own goods,
##                           from police, the same goods twice, a gun serial twice or past the hourly cap),
##                           case_goods_found (guns, ammo and drugs in a case are finds one by one, in the hands, a trunk
##                           and a cargo bay), case_goods_once (each is seized once, only that one), case_goods_moved
##                           (moved or swapped between search and SEIZE).
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["contraband_client_sort", "contraband_server"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0
const SIZES := ["small", "medium", "large"]
const SERVER_CHECKS := ["black_market_only", "legal_refused", "kept_listings", "kept_never_expires", "found_kinds",
	"whole_kit_listed", "reward_rules", "case_goods_found", "case_goods_once", "case_goods_moved"]

var hood
var net: Node
var _on := false
var _engine: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("contraband_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	match check:
		"contraband_client_sort":
			return _check_client_sort()
		"contraband_server":
			return await _check_server()
	return _fail("no check named %s" % check)


func _market_view() -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	return (views as Dictionary).get("market") if views is Dictionary else null


func _check_client_sort() -> Dictionary:
	var view := _market_view()
	if view == null or not view.has_method(&"_classify"):
		return _skip("views/market.gd is not loaded")
	var rows := {}
	for size: String in SIZES:
		for id: String in ["money_printer_" + size, "hood_rp_miner_" + size]:
			if ItemDB.get_item(StringName(id)) == null:
				continue
			var sort: Dictionary = view.call(&"_classify", StringName(id))
			rows[id] = sort
			if String(sort.get("market", "")) != "black":
				return _fail("the sell list puts %s on \"%s\" (%s)" % [id, sort.get("market", ""), sort.get("why", "")],
					rows)
	if rows.size() < 3:
		return _fail("only %d printers and miners known here" % rows.size(), rows)
	return _pass("%d printers and miners list on the Black Market only" % rows.size(), rows)


func _check_server() -> Dictionary:
	var from := _engine.size()
	net.request("contraband_selftest", {})
	var t := 0.0
	while _engine.size() <= from and t < WAIT:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	if _engine.size() <= from:
		return _fail("no contraband_selftest_result within %.0f s (server without modules/contraband.gd?)" % WAIT)
	var d: Dictionary = _engine.back()
	var names: Array = []
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			names.append(String((r as Dictionary).get("name", "")))
			if not bool((r as Dictionary).get("ok", false)):
				return _fail("server check %s: %s" % [(r as Dictionary).get("name", "?"),
					(r as Dictionary).get("detail", "")], d)
	for want: String in SERVER_CHECKS:
		if not names.has(want):
			return _fail("the server ran no %s check" % want, d)
	return _pass("server: %s all pass" % ", ".join(PackedStringArray(names)), d)


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
