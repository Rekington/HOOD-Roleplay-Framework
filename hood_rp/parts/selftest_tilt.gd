extends Node
## Tester checks for built tilt (J80; parts/build_tilt.gd, patches/build_tilt_*.gd, parts/binds.gd build_tilt, server
## modules/build_tilt.gd), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as parts/selftest_cases.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Nothing is placed: the checks that step the tilt put the player's own tilt back.
##
## Checks (CHECKS):
##   tilt_bind         the action hood_rp_build_tilt exists and has a key (N unless binds.json moved it).
##   tilt_rules        the shared value build_tilt: on, max 45, steps 5 and 1, and a list of kinds that may tilt.
##   tilt_patch_live   our own BuildController carries the tilt helpers (patches/build_tilt_helpers.gd) and the
##                     wheel, level key, reset and preview prepends answer (a helper call gives the game's values back
##                     with no tilt).
##   tilt_steps        parts/build_tilt.gd: nine 5 degree steps reach 45, the tenth is refused; 35 forward then 35 to
##                     the side is refused (over 45 in total); the tilted basis keeps its yaw (get_euler) and its
##                     lowest corner rests on the floor (lift); reset is level.
##   tilt_engine       the server's scratch checks (build_tilt_selftest): tilt_level_free, tilt_max, tilt_total,
##                     tilt_level_kinds, tilt_scale, tilt_wall_kept, tilt_save_round_trip, tilt_table.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["tilt_bind", "tilt_rules", "tilt_patch_live", "tilt_steps", "tilt_engine"]
const SELFTEST_ARG := "--hood-rp-selftest="
const ENGINE_CHECKS := ["tilt_level_free", "tilt_max", "tilt_total", "tilt_level_kinds", "tilt_scale",
	"tilt_wall_kept", "tilt_save_round_trip", "tilt_table"]
const HELPERS := [&"__hood_rp_tilt", &"__hood_rp_tilt_basis", &"__hood_rp_tilt_lift", &"__hood_rp_tilt_reset",
	&"__hood_rp_tilt_yaw_from"]
const WAIT := 5.0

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
	if _on:
		net.on("build_tilt_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"tilt_bind":
			return _check_bind()
		"tilt_rules":
			return _check_rules()
		"tilt_patch_live":
			return _check_patch_live()
		"tilt_steps":
			return _check_steps()
		"tilt_engine":
			return await _check_engine()
	return _fail("no tilt check named " + check)


func _check_bind() -> Dictionary:
	var binds: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if not binds is Object:
		return _fail("parts/binds.gd is not loaded")
	if not InputMap.has_action(&"hood_rp_build_tilt"):
		return _fail("no InputMap action hood_rp_build_tilt")
	var key: int = int((binds as Object).call(&"key_of", "build_tilt"))
	if key == KEY_NONE:
		return _fail("hood_rp_build_tilt has no key")
	return _pass("build_tilt on %s" % OS.get_keycode_string(key), {"key": OS.get_keycode_string(key),
		"default": key == KEY_N, "clash": ((binds as Object).call(&"clashes") as Dictionary).get("build_tilt", [])})


func _check_rules() -> Dictionary:
	if not net.feature_on("build_tilt"):
		return _skip("feature build_tilt is off")
	var s: Variant = net.shared("build_tilt", {})
	if not s is Dictionary or (s as Dictionary).is_empty():
		return _fail("no shared build_tilt value")
	var d: Dictionary = s
	var ids: Array = d.get("ids", [])
	var problems: Array = []
	if not bool(d.get("on", false)):
		problems.append("on is false with the feature on")
	if not is_equal_approx(float(d.get("max_deg", 0.0)), 45.0):
		problems.append("max_deg is %s" % str(d.get("max_deg")))
	if not is_equal_approx(float(d.get("step_deg", 0.0)), 5.0) or not is_equal_approx(float(d.get("fine_deg", 0.0)), 1.0):
		problems.append("steps are %s and %s" % [str(d.get("step_deg")), str(d.get("fine_deg"))])
	if ids.is_empty():
		problems.append("no kind may tilt")
	for id: Variant in ids:
		var item: ItemData = ItemDB.get_item(StringName(String(id)))
		if item == null or not item.is_placeable() or item.allow_walls or item.wall_only or item.floor_cover:
			problems.append("%s should not be in the list" % id)
	if not problems.is_empty():
		return _fail("; ".join(PackedStringArray(problems)), d)
	return _pass("%d kinds may tilt, 45 degrees at most, 5 (fine 1) a step" % ids.size(), {"ids": ids})


func _check_patch_live() -> Dictionary:
	var me: Variant = UIManager.local_player
	if not me is Player:
		return _fail("no local player")
	var b: Variant = (me as Player).get(&"builder")
	if not b is Object or not is_instance_valid(b):
		return _fail("the local player has no BuildController")
	var builder := b as Object
	var gone: Array = []
	for m: StringName in HELPERS:
		if not builder.has_method(m):
			gone.append(String(m))
	if not gone.is_empty():
		return _fail("BuildController lacks %s: patches/build_tilt_helpers.gd is not in the game" % ", ".join(
			PackedStringArray(gone)))
	var part := _part()
	if part == null:
		return _fail("parts/build_tilt.gd is not loaded")
	var keep: Vector2 = part.get(&"tilt")
	part.set(&"tilt", Vector2.ZERO)
	var level := Basis(Vector3.UP, 0.7)
	var got: Variant = builder.call(&"__hood_rp_tilt_basis", level, Vector3.UP)
	var lift: Variant = builder.call(&"__hood_rp_tilt_lift")
	builder.call(&"__hood_rp_tilt_reset")
	var after: Vector2 = part.get(&"tilt")
	part.set(&"tilt", keep)
	var got_basis: Basis = got if got is Basis else Basis()
	if not got is Basis or not got_basis.is_equal_approx(level):
		return _fail("with no tilt the basis helper changed the game's basis (%s)" % str(got))
	var lift_vec: Vector3 = lift if lift is Vector3 else Vector3.ONE
	if not lift_vec.is_zero_approx():
		return _fail("with no tilt the lift helper gave %s" % str(lift))
	if after != Vector2.ZERO:
		return _fail("the reset helper left a tilt of %s" % str(after))
	return _pass("BuildController has the tilt helpers; no tilt gives the game's own basis; reset is level",
		{"ghost_patch_seen": bool(part.get(&"live"))})


func _check_steps() -> Dictionary:
	var part := _part()
	if part == null:
		return _fail("parts/build_tilt.gd is not loaded")
	var keep: Vector2 = part.get(&"tilt")
	var problems: Array = []
	part.call(&"reset")
	var ok_steps := 0
	for i: int in 9:
		if bool(part.call(&"step", 0, 5.0)):
			ok_steps += 1
	if ok_steps != 9:
		problems.append("only %d of nine 5 degree steps went" % ok_steps)
	if bool(part.call(&"step", 0, 5.0)):
		problems.append("a tenth step went past 45")
	part.call(&"reset")
	part.call(&"step", 0, 35.0)
	if bool(part.call(&"step", 1, 35.0)):
		problems.append("35 forward and 35 to the side (%.1f in total) went" % float(
			part.call(&"total_deg", Vector2(deg_to_rad(35.0), deg_to_rad(35.0)))))
	part.call(&"reset")
	part.call(&"step", 0, 20.0)
	part.call(&"step", 1, -10.0)
	var t: Vector2 = part.get(&"tilt")
	var yaw := deg_to_rad(60.0)
	var b := Basis(Vector3.UP, yaw) * Basis.from_euler(Vector3(t.x, 0.0, t.y))
	var e := b.get_euler()
	if not is_equal_approx(e.y, yaw) or not is_equal_approx(e.x, t.x) or not is_equal_approx(e.z, t.y):
		problems.append("yaw and tilt did not read back (%s)" % str(e))
	var size := Vector3(1.0, 0.8, 0.6)
	var lift := float(part.call(&"lift_of", b, size))
	var lowest := INF
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.5, 0.5]:
			lowest = minf(lowest, (b * Vector3(sx * size.x, 0.0, sz * size.z)).y)
	if not is_equal_approx(lift, -lowest) or lift <= 0.0:
		problems.append("lift %.3f, lowest corner %.3f" % [lift, lowest])
	part.call(&"reset")
	var level_after: Vector2 = part.get(&"tilt")
	if level_after != Vector2.ZERO:
		problems.append("reset left %s" % str(level_after))
	part.set(&"tilt", keep)
	if not problems.is_empty():
		return _fail("; ".join(PackedStringArray(problems)))
	return _pass("nine steps reach 45, the tenth is refused; 45 in total is the cap; yaw and tilt read back; the "
		+ "lowest corner rests on the floor (lift %.3f)" % lift)


func _check_engine() -> Dictionary:
	var from := _engine.size()
	net.request("build_tilt_selftest", {})
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		if _engine.size() > from:
			var d: Dictionary = _engine[_engine.size() - 1]
			var results: Array = d.get("results", [])
			var names := PackedStringArray()
			for r: Variant in results:
				if r is Dictionary:
					names.append(String((r as Dictionary).get("name", "")))
					if not bool((r as Dictionary).get("ok", false)):
						return _fail("%s: %s" % [String(r["name"]), String(r.get("detail", ""))], d)
			for want: String in ENGINE_CHECKS:
				if not names.has(want):
					return _fail("the server ran no %s check" % want, d)
			return _pass("%d server checks pass: %s" % [results.size(), ", ".join(names)], d)
		await get_tree().create_timer(0.2).timeout
	return _fail("no build_tilt_selftest_result within %d s" % int(WAIT))


# ------------------------------------------------------------------ helpers

func _part() -> Object:
	var t: Variant = Engine.get_meta(&"hood_rp_build_tilt") if Engine.has_meta(&"hood_rp_build_tilt") else null
	return t as Object if t is Object and is_instance_valid(t) else null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
