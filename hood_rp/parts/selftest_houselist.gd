extends Node
## Tester checks for the house list and boxes filled back (step 6; server modules/house_list.gd, this client's
## parts/house_list.gd and the "Stored here" screens of views/lease_window.gd), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. Nothing is filled or moved.
##
## Checks:
##   houselist_engine  house_list {op: "selftest"}: the server's checks pass on scratch data (no cash saved, a thing keeps
##                     its shelf and spot, what a box lacks, adding up, two fridges told apart, the step's length, and a
##                     fill takes only what the vault has and lists the rest).
##   houselist_view    the Leases app with a made-up home: Everything and each box with its count, a box opened shows each
##                     thing with how many, every row visible with a size.
##   houselist_hud     the bar while a box is filled: visible, a size, on the screen, half full at half; gone after.

const CHECKS := ["houselist_engine", "houselist_view", "houselist_hud"]
const ENGINE_CHECKS := ["houselist_keeps_no_cash", "houselist_lacking", "houselist_sums", "houselist_numbers",
	"houselist_step", "houselist_spot_round_trip", "houselist_fill_from_vault"]
const HUD_FIELDS: Array[StringName] = [&"_step", &"_hud", &"_label", &"_back", &"_fill"]
## Server files these cover besides house_list.gd, for tools/tester/pick_checks.py.
const COVERS := ["house_list.gd", "lease_setups.gd", "lease_window.gd"]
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
		net.on("house_list_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return {"status": "skip", "detail": "not a selftest run", "data": {}}
	match check:
		"houselist_engine":
			return await _check_engine()
		"houselist_view":
			return await _check_view()
		"houselist_hud":
			return await _check_hud()
	return _done(["no such check"], "")


func _part() -> Node:
	for node: Node in get_parent().get_children():
		var script: Script = node.get_script()
		if script != null and script.resource_path.get_file() == "house_list.gd":
			return node
	return null


func _check_engine() -> Dictionary:
	await get_tree().create_timer(1.0, true, false, true).timeout   # the server takes one request in 0.8 s
	var since := _engine.size()
	if not net.request("house_list", {"op": "selftest"}):
		return _done(["could not ask (RP not active)"], "")
	var waited := 0.0
	while _engine.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.size() <= since:
		return _done(["no answer within %.0f s" % WAIT], "")
	var bad: Array = []
	var seen: Array = []
	for r: Variant in (_engine[since] as Dictionary).get("results", []):
		if not r is Dictionary:
			continue
		seen.append(str((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			bad.append("%s: %s" % [r.get("name", "?"), r.get("detail", "")])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks" % seen.size())


func _check_view() -> Dictionary:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var view: Variant = (views as Dictionary).get("lease_window") if views is Dictionary else null
	if not view is Object or not (view as Object).has_method(&"_fill_stored"):
		return _done(["views/lease_window.gd has no Stored here screens"], "")
	var was := [view._pid, view._house, view._box]
	view._pid = "selftest_home"
	view._house = {"property_id": "selftest_home", "boxes": [
		{"key": "Fridge 1", "name": "Fridge 1", "count": 3, "fresh": false, "things": [{"name": "Canned beans", "count": 3, "cash": false}]},
		{"key": "Stash", "name": "Stash", "count": 0, "fresh": true, "things": []}],
		"all": {"count": 3, "things": [{"name": "Canned beans", "count": 3, "cash": false}]}, "saved": {}}
	var rows: Array = view._fill_stored()
	view._box = "Fridge 1"
	var inside: Array = view._fill_box()
	view._pid = was[0]
	view._house = was[1]
	view._box = was[2]
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(300, 0)
	var layer := CanvasLayer.new()
	layer.add_child(box)
	get_tree().root.add_child(layer)
	for c: Variant in rows + inside:
		box.add_child(c as Control)
	await get_tree().process_frame
	await get_tree().process_frame
	var said := PackedStringArray()
	var bad: Array = []
	for c: Variant in rows + inside:
		var control := c as Control
		for label: Node in [control] + control.find_children("*", "Label", true, false):
			if label is Label:
				said.append((label as Label).text)
		if not control.is_visible_in_tree() or control.size.x < 4.0 or control.size.y < 4.0:
			bad.append("%s has the size %s" % [control.name, control.size])
	layer.queue_free()
	for want: String in ["Everything", "Fridge 1", "3 things", "Not opened", "Canned beans", "x3"]:
		if not said.has(want):
			bad.append("no \"%s\" (said: %s)" % [want, ", ".join(said)])
	return _done(bad, "%d rows, %d in the fridge" % [rows.size(), inside.size()])


func _check_hud() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/house_list.gd is not there"], "")
	var held := {}
	for field: StringName in HUD_FIELDS:
		held[field] = part.get(field)
	var root: Control = part.call(&"_make_hud")
	var layer := CanvasLayer.new()
	layer.add_child(root)
	get_tree().root.add_child(layer)
	part.call(&"_on_step", {"on": true, "seconds": 10.0, "done": 0.5, "label": "Filling the fridge", "stop": "leave the home to stop"})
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


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
