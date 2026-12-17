extends Node
## Tester checks for cracking ATMs (J66; server modules/atm_cracking.gd, client parts/atm.gd, docs/atm_cracking.md),
## run by parts/selftest.gd through its has_check and run_check (prefix atmcrack_). By Rekington. All rights reserved (private test build, see LICENSE). Same shape as
## parts/selftest_chopshop.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## No ATM is cracked: the server's checks run on scratch tables, the words and the bar on made-up rows.
##
## Checks (CHECKS), in this order:
##   atmcrack_engine    the server's own checks (atm_crack_selftest, ENGINE lists them): the stages in order, each with
##                      its tool, everything that stops a step, tumblers nobody opened, the limits, paid once, a restart,
##                      out of order and whole again, police, payouts, settings, the transponder, every ATM's socket.
##   atmcrack_item      this game knows the ATM Transponder, with the server's fields.
##   atmcrack_words     the prompt and the machine's screen for a whole, opened, stripped, emptied and busy ATM.
##   atmcrack_bar       the bar of a running step is on screen with a size, its fill grows, and it goes away.
##   atmcrack_dressed   feature on: every street ATM here has its drill socket and reads ATM or OUT OF ORDER; feature
##                      off: no ATM is touched.

const CHECKS := ["atmcrack_engine", "atmcrack_item", "atmcrack_words", "atmcrack_bar", "atmcrack_dressed"]
## The server's checks (hood_rp_server modules/atm_cracking.gd run_selftest), all required.
const ENGINE := ["stages", "tools", "stops", "offer", "limits", "paid_once", "restart", "expire", "police", "payouts",
	"settings", "transponder", "city"]
const SELFTEST_ARG := "--hood-rp-selftest="
const META := &"hood_rp_atm"
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _engine: Array = []   # every atm_crack_selftest_result, in order


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("atm_crack_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"atmcrack_engine":
			return await _check_engine()
		"atmcrack_item":
			return _check_item()
		"atmcrack_words":
			return _check_words()
		"atmcrack_bar":
			return await _check_bar()
		"atmcrack_dressed":
			return await _check_dressed()
	return _fail("no ATM cracking check named " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("atm_crack_selftest", {}):
		return _fail("could not ask atm_crack_selftest (RP not active)")
	if not await _wait_for(func() -> bool: return _engine.size() > since, WAIT):
		return _fail("no atm_crack_selftest_result within %.0f s (server without modules/atm_cracking.gd?)" % WAIT)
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
	return _pass("the server's ATM checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_item() -> Dictionary:
	var part: Variant = _part()
	if part == null:
		return _fail("parts/atm.gd is not loaded")
	var item: ItemData = ItemDB.get_item(part.TRANSPONDER)
	if item == null:
		return _fail("no item %s" % part.TRANSPONDER)
	var want: Dictionary = part.TRANSPONDER_FIELDS
	for field: String in want:
		if str(item.get(field)) != str(want[field]):
			return _fail("%s is %s, not %s" % [field, item.get(field), want[field]])
	return _pass("%s is there" % item.display_name)


func _check_words() -> Dictionary:
	var part: Variant = _part()
	if part == null:
		return _fail("parts/atm.gd is not loaded")
	var bad := PackedStringArray()
	# [stage, busy, tier of the pick in hand, prompt]
	for row: Array in [[0, false, 1, ""], [1, false, 0, ""], [1, false, 1, "Needs an advanced lockpick"],
			[1, false, 2, "Take the transponder"], [2, false, 1, "Drill the stockpile"], [3, false, 2, "Cleaned out"],
			[1, true, 2, "Someone is at it"]]:
		var got: String = part.stage_prompt({"stage": row[0], "busy": row[1]}, int(row[2]))
		if got != String(row[3]):
			bad.append("stage %d, pick %d: '%s'" % [row[0], row[2], got])
	for row: Array in [[false, false, "ATM"], [false, true, "OUT OF ORDER"], [true, false, "TAMPER ALARM"],
			[true, true, "TAMPER ALARM"]]:
		var got: String = part.screen_text({"busy": row[0]}, bool(row[1]))
		if got != String(row[2]):
			bad.append("screen busy %s broken %s: '%s'" % [row[0], row[1], got])
	if not bad.is_empty():
		return _fail("; ".join(bad))
	return _pass("prompts and screens name every state")


func _check_bar() -> Dictionary:
	var part: Variant = _part()
	if part == null:
		return _fail("parts/atm.gd is not loaded")
	var bad := PackedStringArray()
	part._on_step({"on": true, "stage": 2, "seconds": 10.0})
	await _wait(1.0)
	var first := 0.0
	if not is_instance_valid(part._step_hud):
		bad.append("there is no bar")
	else:
		for control: Control in [part._step_label, part._step_back, part._step_fill]:
			var why := _hidden_why(control)
			if why != "":
				bad.append("%s %s" % [control.name, why])
		first = part._step_fill.size.x
		await _wait(1.0)
		if part._step_fill.size.x <= first:
			bad.append("the bar stands still")
		if String(part._step_label.text) == "":
			bad.append("the bar says nothing")
	part._on_step({"on": false, "stage": 2})
	await _wait(0.3)
	if is_instance_valid(part._step_hud) and part._step_hud.visible:
		bad.append("the bar stays when the step is over")
	if not bad.is_empty():
		return _fail("; ".join(bad))
	return _pass("the bar shows, grows and goes away")


func _check_dressed() -> Dictionary:
	var part: Variant = _part()
	if part == null:
		return _fail("parts/atm.gd is not loaded")
	await _wait(1.5)   # one pass of the part
	var live: bool = part.cracking_on()
	var bad := PackedStringArray()
	var count := 0
	for node: Node in get_tree().get_nodes_in_group(&"atm"):
		if not node is Node3D or node.has_meta(&"prop_item_id") or node.has_meta(&"build_ghost"):
			continue
		count += 1
		var socket := node.get_node_or_null(NodePath(String(part.DRILL_HOST) + "/DrillSocket"))
		if (socket != null) != live:
			bad.append("%s %s a drill socket" % [node.name, "has" if socket != null else "has not"])
	if not bad.is_empty():
		return _fail("cracking is %s: %s" % ["on" if live else "off", "; ".join(bad)])
	if count == 0:
		return _skip("no street ATM is loaded here")
	return _pass("cracking is %s: %d ATMs as they should be" % ["on" if live else "off", count])


# ------------------------------------------------------------------ helpers

func _part() -> Variant:
	var part: Variant = Engine.get_meta(META) if Engine.has_meta(META) else null
	return part if is_instance_valid(part) and (part as Object).has_method(&"stage_prompt") else null


## Why a control is not truly on screen, or "": it and all above it visible, not faded out, with a size, inside.
func _hidden_why(control: Control) -> String:
	if not is_instance_valid(control) or not control.is_visible_in_tree():
		return "is hidden"
	if control.size.x < 1.0 or control.size.y < 1.0:
		return "has no size"
	if not get_viewport().get_visible_rect().encloses(control.get_global_rect()):
		return "is off screen at %s" % str(control.get_global_rect())
	var n: Node = control
	while n != null:
		if n is CanvasItem and (n as CanvasItem).modulate.a < 0.05:
			return "is faded out by %s" % n.name
		n = n.get_parent()
	return ""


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
