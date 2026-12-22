extends Node
## Tester checks for the illegal jobs (F9.1; server modules/illegal_jobs.gd and illegal_runs.gd, this client's
## parts/illegal_jobs.gd and the "Other work" page of views/jobs_levels.gd), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. No job is taken.
##
## Checks:
##   illjob_engine  illegal_jobs_selftest: the frame and the three kinds pass on a made-up kind, accounts and table.
##   illjob_hud     the bar of a hand over: visible, a size, on the screen, half full at half; gone after.
##   illjob_page    with a made-up job held: the row under the blocks and the page with Drop, each with a size; none without.

const CHECKS := ["illjob_engine", "illjob_hud", "illjob_page"]
const ENGINE_CHECKS := ["illjob_rules", "illjob_take", "illjob_pay", "illjob_talk", "illjob_runs_pay", "illjob_runs_route",
	"illjob_runs_goods", "illjob_runs_numbers"]
const HUD_FIELDS: Array[StringName] = [&"_step", &"_hud", &"_label", &"_back", &"_fill"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0

var net: Node
var _on := false
var _engine: Array = []


func setup(_hood, net_in: Node) -> void:
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("illegal_jobs_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"illjob_engine":
			return await _check_engine()
		"illjob_hud":
			return await _check_hud()
		"illjob_page":
			return await _check_page()
	return _done(["no such check"], "")


func _part() -> Node:
	for node: Node in get_parent().get_children():
		var script: Script = node.get_script()
		if script != null and script.resource_path.get_file() == "illegal_jobs.gd":
			return node
	return null


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("illegal_jobs_selftest", {}):
		return _done(["could not ask (RP not active)"], "")
	var waited := 0.0
	while _engine.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.size() <= since:
		return _done(["no answer within %.0f s" % WAIT], "")
	var bad: Array = []
	var seen: Array = []
	for r: Dictionary in _engine[since].get("results", []):
		seen.append(String(r["name"]))
		if not bool(r["ok"]):
			bad.append("%s: %s" % [r["name"], r["detail"]])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks" % seen.size())


func _check_hud() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/illegal_jobs.gd is not there"], "")
	var held := {}
	for field: StringName in HUD_FIELDS:
		held[field] = part.get(field)
	var root: Control = part.call(&"_make_hud")
	var layer := CanvasLayer.new()
	layer.add_child(root)
	get_tree().root.add_child(layer)
	part.call(&"_on_step", {"on": true, "seconds": 10.0, "done": 0.5, "label": "Handing it over", "stop": "walk off to stop"})
	await get_tree().process_frame
	await get_tree().process_frame
	var bad: Array = []
	var screen := root.get_viewport_rect()
	for name_of: String in ["_label", "_back", "_fill"]:
		var control: Control = part.get(StringName(name_of))
		if not control.is_visible_in_tree():
			bad.append("%s is not visible" % name_of)
		elif control.size.x < 4.0 or control.size.y < 4.0:
			bad.append("%s has the size %s" % [name_of, control.size])
		elif not screen.encloses(control.get_global_rect()):
			bad.append("%s is off the screen: %s" % [name_of, control.get_global_rect()])
	var back: Control = part.get(&"_back")
	var fill: Control = part.get(&"_fill")
	if fill.size.x < back.size.x * 0.45 or fill.size.x > back.size.x * 0.7:
		bad.append("half done shows %.0f of %.0f" % [fill.size.x, back.size.x])
	part.call(&"_on_step", {"on": false})
	if root.visible:
		bad.append("it stays on the screen")
	layer.queue_free()
	for field: StringName in HUD_FIELDS:
		part.set(field, held[field])
	part.call(&"_show")
	return _done(bad, "a step")


func _check_page() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/illegal_jobs.gd is not there"], "")
	var held_state: Variant = part.get(&"_state")
	var bad: Array = []
	part.set(&"_state", {"on": true, "held": {}, "barred": 0})
	if not (part.call(&"front_rows", func() -> void: pass) as Array).is_empty():
		bad.append("a row shows with nothing held")
	part.set(&"_state", {"on": true, "barred": 0, "held": {"kind": "courier", "name": "Carrying things", "legal": "courier",
		"skill": "logistics", "text": "Pick up a bag of cash at The Low Stool, hand it over at Last Call.", "place": "The Low Stool",
		"at": [], "pay": 640, "left": 300}})
	part.set(&"_got_ms", Time.get_ticks_msec())
	var rows: Array = part.call(&"front_rows", func() -> void: pass)
	var page: Array = part.call(&"page")
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(300, 0)
	var layer := CanvasLayer.new()
	layer.add_child(box)
	get_tree().root.add_child(layer)
	for c: Variant in rows + page:
		box.add_child(c as Control)
	await get_tree().process_frame
	await get_tree().process_frame
	if rows.size() != 1:
		bad.append("%d rows under the blocks" % rows.size())
	var drop: Control = null
	for c: Variant in page:
		if (c as Control).get_meta(&"rp_id", "") == "illegal_drop":
			drop = c as Control
	if drop == null:
		bad.append("no Drop on the page")
	for c: Variant in rows + page:
		var control := c as Control
		if not control.is_visible_in_tree() or control.size.x < 4.0 or control.size.y < 4.0:
			bad.append("%s has the size %s" % [control.name, control.size])
	layer.queue_free()
	part.set(&"_state", held_state)
	part.call(&"_pin")
	return _done(bad, "%d rows on the page" % page.size())


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
