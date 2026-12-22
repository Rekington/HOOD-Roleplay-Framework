extends Node
## Tester checks for the three street bars (F8.4; server modules/bars.gd, data/shop_rows.gd, this client's parts/bars.gd and
## shop_rows.gd), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. No bar is touched.
##
## Checks:
##   bars_engine   bars_selftest: the server's rules all pass, on made-up gangs and a made-up table.
##   bars_shared   what everybody is sent: three bars while `bars` is on, none while it is off, and no word of a gang.
##   bars_hud      the step's line and bar and the orders of who pours: visible, a size, on the screen; gone after.
##   bars_wreck    a scratch bar: every stage breaks more, stage 0 puts everything back where it was.

const CHECKS := ["bars_engine", "bars_shared", "bars_hud", "bars_wreck"]
const ENGINE_CHECKS := ["bars_rules", "bars_goods", "bars_lost", "bars_smash", "bars_secret"]
const FIELDS := ["at", "broken", "name", "node", "open", "serving", "smashing", "territory"]
const HUD_FIELDS: Array[StringName] = [&"_step", &"_orders", &"_hud", &"_label", &"_back", &"_fill", &"_panel", &"_panel_text"]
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
		net.on("bars_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"bars_engine":
			return await _check_engine()
		"bars_shared":
			return _check_shared()
		"bars_hud":
			return await _check_hud()
		"bars_wreck":
			return _check_wreck()
	return _done(["no such check"], "")


func _part() -> Node:
	for node: Node in get_parent().get_children():
		var script: Script = node.get_script()
		if script != null and script.resource_path.get_file() == "bars.gd":
			return node
	return null


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("bars_selftest", {}):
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


func _check_shared() -> Dictionary:
	var bad: Array = []
	var on: bool = net.feature_on("bars")
	var bars: Variant = net.shared("bars", {})
	if not bars is Dictionary:
		return _done(["the shared value is %s" % str(bars)], "")
	if (bars as Dictionary).size() != (3 if on else 0):
		bad.append("%d bars, switched on: %s" % [(bars as Dictionary).size(), on])
	for id: String in bars:
		var row: Dictionary = bars[id]
		var fields: Array = row.keys()
		fields.sort()
		if fields != FIELDS:
			bad.append("%s has %s" % [id, str(fields)])
		if String(row.get("name", "")) == "" or String(row.get("territory", "")) == "":
			bad.append("%s has no name or no district" % id)
		if WorldRuntime.current != null and WorldRuntime.current.get_node_or_null(NodePath("City/Props/" + String(row.get("node", "?")))) == null:
			bad.append("%s doesn't stand in this city" % id)
	return _done(bad, "%d bars" % (bars as Dictionary).size())


func _check_hud() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/bars.gd is not there"], "")
	var held := {}   # its own, put back below
	for field: StringName in HUD_FIELDS:
		held[field] = part.get(field)
	var root: Control = part.call(&"_make_hud")   # a scratch one: the player's own may be hidden with the rest of the screen
	var layer := CanvasLayer.new()
	layer.add_child(root)
	get_tree().root.add_child(layer)
	part.call(&"_on_step", {"on": true, "seconds": 10.0, "done": 0.5, "label": "Pouring", "stop": "walk off to stop"})
	part.call(&"_on_orders", {"on": true, "name": "The Low Stool", "rows": [["Whisky", 40], ["Champagne", 60]]})
	await get_tree().process_frame
	await get_tree().process_frame
	var bad: Array = []
	var screen := root.get_viewport_rect()
	for name_of: String in ["_label", "_back", "_fill", "_panel", "_panel_text"]:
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
	var text := String((part.get(&"_panel_text") as Label).text)
	if not text.contains("$40") or not text.contains("$60"):
		bad.append("the orders read: %s" % text.replace("\n", " / "))
	part.call(&"_on_step", {"on": false})
	part.call(&"_on_orders", {"on": false})
	if root.visible:
		bad.append("it stays on the screen")
	layer.queue_free()
	for field: StringName in HUD_FIELDS:
		part.set(field, held[field])
	part.call(&"_show")
	return _done(bad, "a step and two orders")


func _check_wreck() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/bars.gd is not there"], "")
	var bad: Array = []
	var constants: Dictionary = (part.get_script() as Script).get_script_constant_map()
	var bar := Node3D.new()
	var models: Array = []
	var glasses: Array = []
	for title: String in constants["SEATS"]:
		var seat := Node3D.new()
		seat.name = title
		var model := Node3D.new()
		model.name = "Model"
		model.position = Vector3(0.1, 0.4, 0)
		seat.add_child(model)
		bar.add_child(seat)
		models.append(model)
	for title: String in constants["GLASS"]:
		var glass := Node3D.new()
		glass.name = title
		bar.add_child(glass)
		glasses.append(glass)
	add_child(bar)
	var place := (models[0] as Node3D).transform
	var last := 0
	for stage: int in [1, 2, 3, 4]:
		part.call(&"wreck", bar, stage)
		var broken := models.filter(func(m: Node3D) -> bool: return m.transform != place).size() \
			+ glasses.filter(func(g: Node3D) -> bool: return not g.visible).size()
		if broken <= last:
			bad.append("stage %d breaks %d things, the one before %d" % [stage, broken, last])
		last = broken
	if last != models.size() + glasses.size():
		bad.append("%d of %d are broken at the end" % [last, models.size() + glasses.size()])
	part.call(&"wreck", bar, 0)
	if not models.all(func(m: Node3D) -> bool: return m.transform == place) or not glasses.all(func(g: Node3D) -> bool: return g.visible):
		bad.append("it doesn't come back as it was")
	bar.free()
	# the real ones have these things
	for id: String in net.shared("bars", {}):
		var real: Node = null
		if WorldRuntime.current != null:
			real = WorldRuntime.current.get_node_or_null(NodePath("City/Props/" + String(net.shared("bars", {})[id]["node"])))
		if real == null:
			continue
		for title: String in constants["SEATS"]:
			var seat := real.find_child(title, true, false)
			if seat == null or seat.get_node_or_null(^"Model") == null or seat.get_node_or_null(^"Interactable") == null:
				bad.append("%s has no %s as expected" % [id, title])
		for title: String in constants["GLASS"]:
			if real.find_child(title, true, false) == null:
				bad.append("%s has no %s" % [id, title])
	return _done(bad, "%d things break" % last)


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
