extends Node
## Tester checks for car indicators and hazard lights (F12.5; server modules/car_indicators.gd, client
## parts/car_indicators.gd, keys in parts/binds.gd and keys.json), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. No real car is touched.
##
## Checks:
##   indicator_engine  car_indicators_selftest: the server's own checks all pass (every press, the settings and their
##                     limits, the shared value on and off).
##   indicator_shared  the shared value `car_indicators` is {on, blink, cars} and `on` follows the switch.
##   indicator_lamps   on a stand-in car (a box, never in the world's car group): four lamps at its corners, two a
##                     side, front and back; left lights only the left two, hazards all four, the dark half none.
##   indicator_hud     the two arrows: visible, a size, on the screen; hazards light both, left only the left one.
##   indicator_keys    Left, Right and Down are HOOD RP keys in the InputMap, no longer reserved, in keys.json, no clash.

const CHECKS := ["indicator_engine", "indicator_shared", "indicator_lamps", "indicator_hud", "indicator_keys"]
const ENGINE_CHECKS := ["indicator_states", "indicator_numbers", "indicator_value"]
const HUD_FIELDS: Array[StringName] = [&"_hud", &"_arrow_l", &"_arrow_r"]
const KEYS := {"indicator_left": KEY_LEFT, "indicator_right": KEY_RIGHT, "hazards": KEY_DOWN}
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
		net.on("car_indicators_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"indicator_engine":
			return await _check_engine()
		"indicator_shared":
			return _check_shared()
		"indicator_lamps":
			return await _check_lamps()
		"indicator_hud":
			return await _check_hud()
		"indicator_keys":
			return _check_keys()
	return _done(["no such check"], "")


## parts/car_indicators.gd
func _part() -> Node:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	return (views as Dictionary).get("car_indicators") if views is Dictionary else null


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("car_indicators_selftest", {}):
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
	var value: Variant = net.shared("car_indicators", null)
	if value == null:
		return _done([], "not shared yet (an older server)") if not net.feature_on("car_indicators") \
			else _done(["nothing shared while on"], "")
	if not value is Dictionary or not (value as Dictionary).get("on") is bool \
			or not (value as Dictionary).get("cars") is Dictionary:
		return _done(["the shared value is %s" % str(value)], "")
	var d: Dictionary = value
	var bad: Array = []
	if bool(d["on"]) != net.feature_on("car_indicators"):
		bad.append("on says %s, the switch %s" % [d["on"], net.feature_on("car_indicators")])
	var blink: Variant = d.get("blink")
	if not (blink is float or blink is int) or float(blink) < 0.2 or float(blink) > 1.0:
		bad.append("blink is %s" % str(blink))
	if not bool(d["on"]) and not (d["cars"] as Dictionary).is_empty():
		bad.append("cars shown while off")
	return _done(bad, "%d car(s) blinking" % (d["cars"] as Dictionary).size())


func _check_lamps() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/car_indicators.gd is not there"], "")
	var car := Node3D.new()
	car.name = "HoodRpIndicatorTestCar"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.8, 1.4, 4.4)
	shape.shape = box
	shape.position = Vector3(0.0, 0.7, 0.0)
	car.add_child(shape)
	get_tree().root.add_child(car)
	car.global_position = Vector3(0.0, -500.0, 0.0)
	var row: Dictionary = part.call(&"build_lamps", car)
	var bad: Array = []
	var lamps: Array = row.get("lamps", [])
	if lamps.size() != 4:
		bad.append("%d lamps" % lamps.size())
	else:
		var sides := {}
		for lamp: Array in lamps:
			var mesh: Node3D = lamp[1]
			var at := mesh.position
			sides[String(lamp[0])] = int(sides.get(String(lamp[0]), 0)) + 1
			if absf(at.z) < 2.0 or absf(at.z) > 2.4:
				bad.append("a lamp is not at the front or back: %s" % at)
			if absf(at.x) < 0.5 or absf(at.x) > 0.95:
				bad.append("a lamp is not at a side: %s" % at)
			if at.y < 0.3 or at.y > 1.0:
				bad.append("a lamp is at height %.2f" % at.y)
			# nose on +Z: the car's left is +X
			if (String(lamp[0]) == "l") != (at.x > 0.0):
				bad.append("a %s lamp sits at x %.2f" % [lamp[0], at.x])
		if sides.get("l", 0) != 2 or sides.get("r", 0) != 2:
			bad.append("sides %s" % str(sides))
		part.call(&"show_state", row, "l", true)
		var lit := _lit(lamps)
		if lit != ["l", "l"]:
			bad.append("left lit %s" % str(lit))
		part.call(&"show_state", row, "h", true)
		if _lit(lamps).size() != 4:
			bad.append("hazards lit %d" % _lit(lamps).size())
		part.call(&"show_state", row, "h", false)
		if not _lit(lamps).is_empty():
			bad.append("the dark half lit %d" % _lit(lamps).size())
	car.queue_free()
	await get_tree().process_frame
	return _done(bad, "four lamps, left, hazards and dark")


## The sides of the lamps that show now (mesh and light both).
func _lit(lamps: Array) -> Array:
	var out: Array = []
	for lamp: Array in lamps:
		if (lamp[1] as Node3D).visible and (lamp[2] as Node3D).visible:
			out.append(String(lamp[0]))
	return out


func _check_hud() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/car_indicators.gd is not there"], "")
	var held := {}
	for field: StringName in HUD_FIELDS:
		held[field] = part.get(field)
	var root: Control = part.call(&"_make_hud")   # a scratch one: the player's own shows only inside a car
	var left: Label = part.get(&"_arrow_l")
	var right: Label = part.get(&"_arrow_r")
	part.call(&"draw_arrows", "h", true)
	var both := [left.get_theme_color(&"font_color"), right.get_theme_color(&"font_color")]
	part.call(&"draw_arrows", "l", true)
	var one := [left.get_theme_color(&"font_color"), right.get_theme_color(&"font_color")]
	for field: StringName in HUD_FIELDS:
		part.set(field, held[field])
	root.visible = true
	var layer := CanvasLayer.new()
	layer.add_child(root)
	get_tree().root.add_child(layer)
	await get_tree().process_frame
	await get_tree().process_frame
	var bad: Array = []
	var screen := root.get_viewport_rect()
	for pair: Array in [["left", left], ["right", right]]:
		var control: Control = pair[1]
		if not control.is_visible_in_tree():
			bad.append("the %s arrow is not visible" % pair[0])
		elif control.size.x < 4.0 or control.size.y < 4.0:
			bad.append("the %s arrow has the size %s" % [pair[0], control.size])
		elif not screen.encloses(control.get_global_rect()):
			bad.append("the %s arrow is off the screen: %s" % [pair[0], control.get_global_rect()])
	var on_color: Color = (part.get_script() as Script).get_script_constant_map()["HUD_ON"]
	if both[0] != on_color or both[1] != on_color:
		bad.append("hazards do not light both arrows")
	if one[0] != on_color or one[1] == on_color:
		bad.append("left lights %s and %s" % [one[0], one[1]])
	layer.queue_free()
	return _done(bad, "two arrows")


func _check_keys() -> Dictionary:
	var binds: Object = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds == null:
		return _done(["parts/binds.gd is not running"], "")
	var c: Dictionary = (binds.get_script() as Script).get_script_constant_map()
	var bad: Array = []
	var defaults := {}
	for row: Array in c["ACTIONS"]:
		defaults[String(row[0])] = int(row[1])
	for row: Array in c["RESERVED"]:
		if KEYS.has(String(row[0])) or String(row[0]).begins_with("indicator"):
			bad.append("%s is still reserved" % row[0])
	var clashes: Dictionary = binds.call(&"clashes")
	var guide: Dictionary = binds.call(&"guide")
	var text := JSON.stringify(guide)
	for id: String in KEYS:
		if int(defaults.get(id, KEY_NONE)) != int(KEYS[id]):
			bad.append("%s defaults to %s" % [id, OS.get_keycode_string(int(defaults.get(id, KEY_NONE)))])
		if not InputMap.has_action(StringName("hood_rp_" + id)):
			bad.append("hood_rp_%s is not in the InputMap" % id)
		if clashes.has(id):
			bad.append("%s clashes with %s" % [id, str(clashes[id])])
		if not text.contains("\"%s\"" % id):
			bad.append("%s is not in keys.json" % id)
	return _done(bad, "Left, Right and Down")


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
