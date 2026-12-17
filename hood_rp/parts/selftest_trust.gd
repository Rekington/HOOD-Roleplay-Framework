extends Node
## Tester checks for the player-driven underground (J35; server modules/underground_trust.gd, docs/underground_trust.md),
## run by parts/selftest.gd through its has_check and run_check (prefix trust_). By Rekington. All rights reserved (private test build, see LICENSE).
## The window helpers are those of parts/selftest_blueprints.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Nothing is bought, vouched for or scratched: the server's checks run on scratch rows, the window shows a made-up gun.
##
## Checks (CHECKS), in this order:
##   trust_engine        the server's own checks (trust_selftest, ENGINE lists them), feature on or off.
##   trust_shelf         the shelf this player gets from the dealer: no trust lock while the feature is off; while it is
##                       on the basics are open and every lock has its words.
##   trust_bench_window  a gun's row in the bench window: SERIALS, the steps, SCRATCH IT then STEP 2, a running step,
##                       what is missing; every control is truly on screen.

const CHECKS := ["trust_engine", "trust_shelf", "trust_bench_window"]
## The server's checks (hood_rp_server modules/underground_trust.gd run_selftest), all required.
const ENGINE := ["off", "history", "prices", "vouch", "voucher_pays", "heat", "robbed", "bench", "gun", "save_load"]
## What the dealer sells anybody who may buy from him at all.
const BASICS := ["pistol", "pistol_ammo", "lockpick", "robber_mask", "body_vest"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _engine: Array = []   # every trust_selftest_result, in order
var _locks: Array = []    # every gun_shop_locks, in order


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("trust_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))
	net.on("gun_shop_locks", func(d: Variant) -> void:
		if d is Dictionary:
			_locks.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"trust_engine":
			return await _check_engine()
		"trust_shelf":
			return await _check_shelf()
		"trust_bench_window":
			return await _check_window()
	return _fail("no trust check named " + check)


## The next answer to a request, or {} when none came.
func _ask(channel: String, into: Array) -> Dictionary:
	var since := into.size()
	if not net.request(channel, {}):
		return {}
	var end := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while into.size() <= since:
		if Time.get_ticks_msec() > end:
			return {}
		await _wait(0.1)
	return into[since]


func _check_engine() -> Dictionary:
	var d := await _ask("trust_selftest", _engine)
	if d.is_empty():
		return _fail("no trust_selftest_result within %.0f s (server without modules/underground_trust.gd?)" % WAIT)
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String(r.get("name", "")))
		if not bool(r.get("ok", false)):
			return _fail("%s: %s" % [r.get("name", "?"), r.get("detail", "")], d)
	for want: String in ENGINE:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's underground checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_shelf() -> Dictionary:
	var locks := await _ask("gun_shop_locks_get", _locks)
	if locks.is_empty():
		return _fail("no gun_shop_locks within %.0f s" % WAIT)
	if not bool(locks.get("ok", false)):
		return _skip("gun markets is off on the server", locks)
	var on: bool = net.feature_on("underground_trust")
	var rows: Dictionary = locks.get("illegal", {})
	var kept := 0
	for id: Variant in rows:
		var row: Dictionary = rows[id]
		if String(row.get("needs", "")) != "trust":
			continue
		kept += 1
		if not on:
			return _fail("%s is kept back while the feature is off" % id, locks)
		if BASICS.has(String(id)):
			return _fail("%s is kept from somebody, it is for anybody" % id, locks)
		if String(row.get("reason", "")) == "" or String(row.get("hint", "")) == "":
			return _fail("the lock on %s says nothing: %s" % [id, row], locks)
	return _pass("%d rows are kept back, the feature is %s" % [kept, "on" if on else "off"], rows)


func _check_window() -> Dictionary:
	if not net.feature_on("blueprints"):
		return _skip("blueprints are off on this server")
	var view := _piece("blueprints")
	var tools := _piece("selftest_blueprints")
	if view == null or tools == null:
		return _fail("views/blueprints.gd or parts/selftest_blueprints.gd is not loaded")
	var data := {}
	var bad := PackedStringArray()
	var w: Variant = await tools.call(&"_show", view, _made_up(0, "", {}))
	tools.call(&"_want", w, ["Group_SERIALS"], data, bad)
	await tools.call(&"_tap", w, "Group_SERIALS")
	tools.call(&"_want", w, ["Recipe_scratch_300042"], data, bad)
	await tools.call(&"_tap", w, "Recipe_scratch_300042")
	tools.call(&"_want", w, ["Title", "Materials", "Skills", "Steps", "Act", "Back", "Close"], data, bad)
	if _text(tools, w, "Act") != hood.t("SCRATCH IT") or not _text(tools, w, "Steps").contains("Grind the number off"):
		bad.append("the first step reads '%s', '%s'" % [_text(tools, w, "Act"), _text(tools, w, "Steps")])
	view.call(&"preview", _made_up(1, "", {}))
	await _wait(0.3)
	if not _text(tools, w, "Act").contains("2"):
		bad.append("after step one it reads '%s'" % _text(tools, w, "Act"))
	await tools.call(&"_tap", w, "Act")
	var sent: Array = view.call(&"preview_sent")
	if sent.size() != 1 or String(sent[0].get("op", "")) != "craft" \
			or String(sent[0].get("recipe", "")) != "scratch_300042":
		bad.append("STEP 2 would send %s" % [sent])
	view.call(&"preview", _made_up(1, "", {"id": "scratch_300042", "left": 20.0, "total": 30.0, "step": 1}))
	await _wait(0.3)
	tools.call(&"_want", w, ["Job", "Stop"], data, bad)
	view.call(&"preview", _made_up(0, "Needs a drill.", {}))
	await _wait(0.3)
	tools.call(&"_want", w, ["Why"], data, bad)
	if _text(tools, w, "Why") != hood.t("Needs a drill."):
		bad.append("a missing drill reads '%s'" % _text(tools, w, "Why"))
	await tools.call(&"_hide", view)
	if not bad.is_empty():
		return _fail("; ".join(bad), data)
	return _pass("the gun, its steps, STEP 2, the running step and what is missing are on screen", data)


## A blueprints_state with one made-up gun.
func _made_up(step: int, why: String, job: Dictionary) -> Dictionary:
	return {"ok": true, "reason": "", "mode": "bench", "job": job, "recipes": [
		{"id": "scratch_300042", "name": "Pistol, serial 300042", "group": "SERIALS", "price": 0, "owned": true,
			"engineering": 2, "lockwork": 2, "seconds": 60, "act": "SCRATCH IT", "why": why, "step": step,
			"steps": [{"name": "Clamp the gun", "seconds": 10}, {"name": "Grind the number off", "seconds": 30},
				{"name": "Polish the metal", "seconds": 20}],
			"materials": [{"name": "Drill", "count": 1, "have": 0 if why != "" else 1}]}]}


func _text(tools: Object, w: Variant, id: String) -> String:
	var seen: Dictionary = tools.call(&"_shown", w, id)
	return String(seen["text"])


func _piece(piece: String) -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var found: Variant = (views as Dictionary).get(piece) if views is Dictionary else null
	return found as Object if found is Object else null


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
