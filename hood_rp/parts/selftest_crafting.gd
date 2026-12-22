extends Node
## Tester checks for the crafting pipeline (J67; server modules/crafting.gd, the bench window views/blueprints.gd,
## docs/crafting.md), run by parts/selftest.gd through its has_check and run_check (prefix craft_). MIT, by Rekington.
## The window helpers are those of parts/selftest_blueprints.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Nothing is crafted: the server's checks run on scratch pockets, the window shows a made-up printer.
##
## Checks (CHECKS), in this order:
##   craft_engine        the server's own checks (crafting_selftest, ENGINE lists them), feature on or off: nothing
##                       changes while off, the items, the recipes and their parts' sources, gun parts never cross over,
##                       blueprints kept, every missing part named, no profit, the margin under the shops, every step of
##                       every recipe, set down or nothing lost, settings.
##   craft_items         this game knows the parts with the server's fields, and the closed list fits the switch.
##   craft_bench_window  the steps are listed, done ones marked, CRAFT then STEP 2, a running step's name and seconds,
##                       a missing transponder says so; every control is truly on screen.
##   craft_sound         a bench somebody works at is heard, a place without one is not.
##   craft_bench_hold    the server's own checks (bench_hold_selftest, modules/bench_hold.gd): a finished thing on the
##                       game's bench stays its maker's over a restart, others wait, and the three patches are in.

const CHECKS := ["craft_engine", "craft_items", "craft_bench_window", "craft_sound", "craft_bench_hold"]
## The server's checks (hood_rp_server modules/crafting.gd run_selftest), all required.
const ENGINE := ["off", "items", "rows", "sources", "apart", "kept", "missing", "profit", "margin", "steps",
	"put_down", "settings", "guns_shut", "bench_lists"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _engine: Array = []   # every crafting_selftest_result, in order
var _hold: Array = []     # every bench_hold_selftest_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("crafting_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))
		net.on("bench_hold_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_hold.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on("blueprints"):
		return _skip("blueprints are off on this server")
	match check:
		"craft_engine":
			return await _check_engine()
		"craft_items":
			return _check_items()
		"craft_bench_window":
			return await _check_window()
		"craft_sound":
			return _check_sound()
		"craft_bench_hold":
			return await _check_hold()
	return _fail("no crafting check named " + check)


func _check_hold() -> Dictionary:
	var since := _hold.size()
	if not net.request("bench_hold_selftest", {}):
		return _fail("could not ask bench_hold_selftest (RP not active)")
	var end := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while _hold.size() <= since:
		if Time.get_ticks_msec() > end:
			return _fail("no bench_hold_selftest_result within %.0f s (server without modules/bench_hold.gd?)" % WAIT)
		await _wait(0.1)
	var d: Dictionary = _hold[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			seen.append(String((r as Dictionary).get("name", "")))
			if not bool((r as Dictionary).get("ok", false)):
				return _fail("%s: %s" % [r.get("name", "?"), r.get("detail", "")], d)
	for want: String in ["restart", "others", "patched"]:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("what lies on the bench stays its maker's, over a restart too", d)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("crafting_selftest", {}):
		return _fail("could not ask crafting_selftest (RP not active)")
	var end := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while _engine.size() <= since:
		if Time.get_ticks_msec() > end:
			return _fail("no crafting_selftest_result within %.0f s (server without modules/crafting.gd?)" % WAIT)
		await _wait(0.1)
	var d: Dictionary = _engine[since]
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
	return _pass("the server's crafting checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_items() -> Dictionary:
	var view := _piece("blueprints")
	if view == null:
		return _fail("views/blueprints.gd is not loaded")
	var items: Variant = view.get(&"CRAFT_ITEMS")
	if not items is Dictionary or (items as Dictionary).size() != 4:
		return _fail("the crafting items are not listed")
	for id: String in items:
		var item: ItemData = ItemDB.get_item(StringName(id))
		if item == null:
			return _fail("this game does not know %s" % id)
		var fields: Dictionary = items[id]["fields"]
		for field: String in fields:
			if item.get(field) != fields[field]:
				return _fail("%s: %s is %s, want %s" % [id, field, item.get(field), fields[field]])
	var on: bool = net.feature_on("crafting_pipeline")
	var closed: Variant = net.shared("blueprint_items", [])
	if not closed is Array or (closed as Array).has("money_printer_small") != on:
		return _fail("the pipeline is %s, but the bench's closed list says otherwise" % ("on" if on else "off"), closed)
	return _pass("the GPU and the gun parts are known; the pipeline is %s" % ("on" if on else "off"))


func _check_window() -> Dictionary:
	var view := _piece("blueprints")
	var tools := _piece("selftest_blueprints")
	if view == null or tools == null:
		return _fail("views/blueprints.gd or parts/selftest_blueprints.gd is not loaded")
	var data := {}
	var bad := PackedStringArray()
	var w: Variant = await tools.call(&"_show", view, _made_up(0, "", {}))
	await tools.call(&"_tap", w, "Group_PRINTERS")
	await tools.call(&"_tap", w, "Recipe_printer")
	tools.call(&"_want", w, ["Title", "Materials", "Skills", "Steps", "Act", "Back", "Close"], data, bad)
	if _text(tools, w, "Act") != "CRAFT" or not _text(tools, w, "Steps").contains("1. Cut the case, 20 s"):
		bad.append("the first step reads '%s', '%s'" % [_text(tools, w, "Act"), _text(tools, w, "Steps")])
	view.call(&"preview", _made_up(1, "", {}))
	await _wait(0.3)
	tools.call(&"_want", w, ["Steps", "Act"], data, bad)
	if not _text(tools, w, "Act").contains("2") or not _text(tools, w, "Steps").contains("Cut the case, done"):
		bad.append("after step one it reads '%s', '%s'" % [_text(tools, w, "Act"), _text(tools, w, "Steps")])
	await tools.call(&"_tap", w, "Act")
	var sent: Array = view.call(&"preview_sent")
	if sent.size() != 1 or String(sent[0].get("op", "")) != "craft" or String(sent[0].get("recipe", "")) != "printer":
		bad.append("STEP 2 would send %s" % [sent])
	view.call(&"preview", _made_up(1, "", {"id": "printer", "left": 20.0, "total": 25.0, "step": 1}))
	await _wait(0.3)
	tools.call(&"_want", w, ["Job", "Stop"], data, bad)
	if not _text(tools, w, "Job").begins_with("Wire the boards"):
		bad.append("the running step reads '%s'" % _text(tools, w, "Job"))
	view.call(&"preview", _made_up(0, "No transponders in town.", {}))
	await _wait(0.3)
	tools.call(&"_want", w, ["Why"], data, bad)
	if _text(tools, w, "Why") != hood.t("No transponders in town."):
		bad.append("a missing transponder reads '%s'" % _text(tools, w, "Why"))
	await tools.call(&"_hide", view)
	if not bad.is_empty():
		return _fail("; ".join(bad), data)
	return _pass("the steps, STEP 2, the running step and what is missing are on screen", data)


## A bare node stands in for a bench, far below the city and only during this call.
func _check_sound() -> Dictionary:
	var view := _piece("blueprints")
	if view == null:
		return _fail("views/blueprints.gd is not loaded")
	var at := Vector3(0.0, -900.0, 0.0)
	if view.call(&"work_sound", at) != null:
		return _fail("a place without a bench is heard")
	if not Sfx.master_enabled:
		return _skip("sounds are off in this game")
	var bench := Node3D.new()
	add_child(bench)
	bench.global_position = at
	bench.add_to_group(&"crafting_station")
	var heard: Variant = view.call(&"work_sound", at)
	bench.remove_from_group(&"crafting_station")
	bench.queue_free()
	if heard == null:
		return _fail("the game's bench sound does not play (crafting_table_craft gone from Sfx?)")
	return _pass("work at a bench is heard there")


## A blueprints_state with one made-up printer.
func _made_up(step: int, why: String, job: Dictionary) -> Dictionary:
	return {"ok": true, "reason": "", "mode": "bench", "job": job, "recipes": [
		{"id": "printer", "name": "Small Money Printer", "group": "PRINTERS", "price": 0, "owned": true,
			"engineering": 1, "lockwork": 0, "seconds": 60, "why": why, "step": step,
			"steps": [{"name": "Cut the case", "seconds": 20}, {"name": "Wire the boards", "seconds": 25},
				{"name": "Fit the transponder", "seconds": 15}],
			"materials": [{"name": "ATM Transponder", "count": 1, "have": 0 if why != "" else 1},
				{"name": "Circuit Board", "count": 2, "have": 2}, {"name": "Electrical Component", "count": 8, "have": 8},
				{"name": "Wire", "count": 6, "have": 6}, {"name": "Sheet Metal", "count": 3, "have": 3},
				{"name": "Just Screws", "count": 8, "have": 8}, {"name": "Gear", "count": 9, "have": 9},
				{"name": "Power Cell", "count": 3, "have": 3}, {"name": "Splitter", "count": 2, "have": 2}]}]}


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
