extends Node
## Tester checks for lean (J76; parts/lean.gd, parts/binds.gd lean_left, lean_right and mode "lean", server
## modules/lean.gd), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as parts/selftest_tilt.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Every check puts the player's own binds.json back and ends upright.
##
## Checks (CHECKS):
##   lean_bind   hood_rp_lean_left and hood_rp_lean_right are live actions with keys (Q and E unless binds.json moved
##               them), no longer RESERVED; lean has a hold or toggle mode; held: both keys is upright; toggled: a
##               press leans, the other side's press leans that way, the same side again straightens.
##   lean_rules  the shared value lean is on with the numbers (0.35 m, 15 degrees, 0.15 s); the server's rules table
##               refuses each state on its own (lean_rules_table: downed, ragdolled, vehicle, seated, skateboard,
##               sprinting, cuffed, surrendered, carried, carrying a body); here, with a window open the client's own block says
##               so; five asks in one frame end on the last (the server keeps the latest, rate limited).
##   lean_wall   the server's wall probe on scratch geometry: open air is a full lean, a wall 0.45 m away shortens
##               it, the other side stays full, a wall 0.2 m away refuses it (lean_wall_*).
##   lean_sync   a real lean through the client (toggled, so no key is held): the server's eye (aim_origin) moves
##               SHIFT x target to the side and rolls, the head hit sphere sits on the eye, the drawn body leans as
##               far (on the server too, where it draws bodies); this client's camera pivot matches the server's;
##               upright again, the sphere is gone. The side with room is used; walls on both sides skip.
##   lean_enemies  the server on scratch walls: an enemy behind an edge leans out on the open side, behind a wide wall
##               or in the open it doesn't; the helpers that let enemies see, aim at and fire from a leaning head are
##               in HostileNpc, PoliceNpc and NpcCombat (lean_npc_*). A real fight is a hand check.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["lean_bind", "lean_rules", "lean_wall", "lean_sync", "lean_enemies"]
const SELFTEST_ARG := "--hood-rp-selftest="
const ENGINE_RULES := ["lean_rules_table"]
const ENGINE_WALL := ["lean_wall_clear", "lean_wall_short", "lean_wall_side", "lean_wall_blocked"]
const ENGINE_NPC := ["lean_npc_cover", "lean_npc_patches"]
const KEYS_WINDOW := &"hood_rp_keys"
const WANT := {"shift": 0.35, "roll_deg": 15.0, "seconds": 0.15}
const WAIT := 5.0

var hood
var net: Node
var _on := false
var _engine: Array = []
var _states: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("lean_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))
		net.on("lean_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	var binds := _binds()
	if binds == null:
		return _fail("parts/binds.gd is not loaded")
	match check:
		"lean_bind":
			return _check_bind(binds)
		"lean_rules":
			return await _check_rules()
		"lean_wall":
			return await _check_engine(ENGINE_WALL)
		"lean_enemies":
			return await _check_engine(ENGINE_NPC)
		"lean_sync":
			return await _check_sync(binds)
	return _fail("no lean check named " + check)


func _check_bind(binds: Object) -> Dictionary:
	var c := (binds.get_script() as Script).get_script_constant_map()
	var file := String(c["FILE"])
	var had := FileAccess.file_exists(file)
	var old := FileAccess.get_file_as_string(file) if had else ""
	var problems: Array = []
	var keys := {}
	for id: String in ["lean_left", "lean_right"]:
		if not InputMap.has_action(StringName("hood_rp_" + id)):
			problems.append("hood_rp_%s is not in the InputMap" % id)
		var key := int(binds.call(&"key_of", id))
		keys[id] = OS.get_keycode_string(key)
		if key == KEY_NONE:
			problems.append("%s has no key" % id)
		for row: Array in c["RESERVED"]:
			if String(row[0]) == id:
				problems.append("%s is still RESERVED" % id)
	if not (c["MODES"] as Array).has("lean"):
		problems.append("lean has no hold or toggle mode")
	var both := int(binds.call(&"lean_from", true, true))
	var left := int(binds.call(&"lean_from", true, false))
	var right := int(binds.call(&"lean_from", false, true))
	if both != 0 or left != -1 or right != 1:
		problems.append("held: both %d, left %d, right %d (want 0, -1, 1)" % [both, left, right])
	binds.call(&"set_mode", "lean", "toggle")
	var steps: Array = []
	for id: String in ["lean_left", "lean_right", "lean_right"]:
		var press := InputEventAction.new()
		press.action = StringName("hood_rp_" + id)
		press.pressed = true
		binds.call(&"_input", press)
		steps.append(int(binds.call(&"lean_dir")))
	var saved := _read_file(file)
	binds.call(&"set_mode", "lean", "hold")
	_put_back(file, had, old)
	binds.call(&"load_binds")
	if steps != [-1, 1, 0]:
		problems.append("toggled: Q, E, E gave %s (want [-1, 1, 0])" % str(steps))
	if String(saved.get("lean_mode", "")) != "toggle":
		problems.append("lean_mode was not saved")
	var data := {"keys": keys, "toggle_steps": steps, "default": keys.get("lean_left") == "Q" and keys.get("lean_right") == "E"}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("lean on %s and %s; both held is upright; toggled Q, E, E leans left, right, straight; saved" % [
		keys["lean_left"], keys["lean_right"]], data)


func _check_rules() -> Dictionary:
	var r: Variant = net.shared("lean", {})
	if not net.feature_on("lean"):
		return _skip("feature lean is off")
	if not r is Dictionary or not bool((r as Dictionary).get("on", false)):
		return _fail("no shared lean value, or it is off", {"shared": r})
	var problems: Array = []
	for k: String in WANT:
		if not is_equal_approx(float((r as Dictionary).get(k, -1.0)), float(WANT[k])):
			problems.append("%s is %s, want %s" % [k, str((r as Dictionary).get(k)), str(WANT[k])])
	var engine := await _engine_run()
	problems.append_array(_engine_problems(engine, ENGINE_RULES))
	var part := _part()
	var me: Variant = UIManager.local_player
	var block_open := ""
	var block_now := ""
	if part != null and me is Player:
		block_now = String(part.call(&"local_block", me))
		hood.ui.open(KEYS_WINDOW)
		await _frames(6)
		block_open = String(part.call(&"local_block", me))
		hood.ui.close(KEYS_WINDOW)
		await _frames(4)
		if block_open != "a window is open":
			problems.append("with the KEYS window open the client's block is '%s'" % block_open)
	else:
		problems.append("parts/lean.gd is not loaded or no local player")
	for dir: int in [1, -1, 1, -1, 1]:
		net.request("lean", {"dir": dir})
	await _wait(0.5)
	var state := await _ask_state()
	net.request("lean", {"dir": 0})
	await _wait(0.4)
	if state.is_empty():
		problems.append("no lean_state answer")
	elif int(state.get("dir", 0)) != 1:
		problems.append("after asks 1, -1, 1, -1, 1 the server keeps dir %d" % int(state.get("dir", 0)))
	var data := {"shared": r, "block_before": block_now, "block_window": block_open, "state": state, "engine": engine}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("shared numbers right; the server refuses each state; a window blocks here; the last of five asks won (%s)"
		% ("leaning" if String(state.get("why", "")) == "" else "refused: " + String(state.get("why", ""))), data)


func _check_engine(names: Array) -> Dictionary:
	if not net.feature_on("lean"):
		return _skip("feature lean is off")
	var engine := await _engine_run()
	var problems := _engine_problems(engine, names)
	if not problems.is_empty():
		return _fail("; ".join(problems), engine)
	var lines := PackedStringArray()
	for r: Variant in engine.get("results", []):
		if r is Dictionary and names.has(String(r.get("name", ""))):
			lines.append(String(r.get("detail", "")))
	return _pass("; ".join(lines), engine)


func _check_sync(binds: Object) -> Dictionary:
	if not net.feature_on("lean"):
		return _skip("feature lean is off")
	var part := _part()
	var me: Variant = UIManager.local_player
	if part == null or not me is Player:
		return _fail("parts/lean.gd is not loaded or no local player")
	var p := me as Player
	if String(part.call(&"local_block", p)) != "":
		return _skip("the client blocks lean here: %s" % part.call(&"local_block", p))
	var r: Dictionary = part.call(&"rules")
	var shift := float(r.get("shift", 0.0))
	var roll := float(r.get("roll_deg", 0.0))
	var c := (binds.get_script() as Script).get_script_constant_map()
	var file := String(c["FILE"])
	var had := FileAccess.file_exists(file)
	var old := FileAccess.get_file_as_string(file) if had else ""
	var before := await _ask_state()
	var tried: Array = []
	var leaned := {}
	var local_side := 0.0
	var body_out := 0.0
	binds.call(&"set_mode", "lean", "toggle")
	for dir: int in [1, -1]:
		binds.set(&"_latched", {"lean": dir})
		await _wait(0.6)
		var s := await _ask_state()
		tried.append({"dir": dir, "why": s.get("why", ""), "target": s.get("target", 0.0)})
		if String(s.get("why", "x")) == "" and absf(float(s.get("target", 0.0))) > 0.0:
			leaned = s
			local_side = p.camera_pivot.position.x
			body_out = float(part.call(&"body_out", p))
			break
	binds.set(&"_latched", {"lean": 0})
	await _wait(0.6)
	var after := await _ask_state()
	binds.call(&"set_mode", "lean", "hold")
	_put_back(file, had, old)
	binds.call(&"load_binds")
	var data := {"before": before, "tried": tried, "leaned": leaned, "after": after, "local_pivot_x": local_side, "local_body_out": body_out}
	if leaned.is_empty():
		var walls := tried.filter(func(t: Dictionary) -> bool: return String(t["why"]) == "wall")
		if walls.size() == 2:
			return _skip("walls on both sides of the tester's spot", data)
		return _fail("the server leaned neither way: %s" % str(tried), data)
	var target := float(leaned.get("target", 0.0))
	var problems: Array = []
	var want_side := shift * target
	if absf(float(leaned.get("aim_side", 0.0)) - want_side) > 0.03:
		problems.append("server eye %.3f m to the side, want %.3f" % [float(leaned.get("aim_side", 0.0)), want_side])
	if absf(float(leaned.get("roll_deg", 0.0)) + roll * target) > 1.5:
		problems.append("server roll %.1f degrees, want %.1f" % [float(leaned.get("roll_deg", 0.0)), -roll * target])
	if not bool(leaned.get("head_sphere", false)):
		problems.append("no head hit sphere while leaning")
	elif float(leaned.get("head_sphere_gap", 1.0)) > float(r.get("head_radius", 0.0)):
		problems.append("the head sphere is %.2f m from the eye" % float(leaned.get("head_sphere_gap", 1.0)))
	if absf(body_out - want_side) > 0.08:
		problems.append("the body drawn here leans %.3f m, want %.3f" % [body_out, want_side])
	var server_body := float(leaned.get("body_out", 0.0))
	if server_body != 0.0 and absf(server_body - want_side) > 0.08:
		problems.append("the server's body leans %.3f m, want %.3f" % [server_body, want_side])
	if absf(local_side - want_side) > 0.05:
		problems.append("this client's camera pivot is %.3f m to the side, the server's %.3f" % [local_side, want_side])
	if absf(float(after.get("aim_side", 1.0))) > 0.01 or bool(after.get("head_sphere", true)):
		problems.append("upright again the eye is %.3f m out (head sphere %s)" % [float(after.get("aim_side", 1.0)),
			after.get("head_sphere")])
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("leaned %s %.2f: the server's eye %.3f m out and rolled %.1f, head sphere on the eye; this camera and body match; upright again" % [
		"right" if target > 0.0 else "left", absf(target), float(leaned.get("aim_side", 0.0)),
		float(leaned.get("roll_deg", 0.0))], data)


# ------------------------------------------------------------------ helpers

func _engine_run() -> Dictionary:
	var from := _engine.size()
	net.request("lean_selftest", {})
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < until:
		if _engine.size() > from:
			return _engine[_engine.size() - 1]
		await get_tree().create_timer(0.2).timeout
	return _engine[_engine.size() - 1] if not _engine.is_empty() else {}   # an earlier run (asks within 2 s are dropped)


func _engine_problems(engine: Dictionary, names: Array) -> Array:
	if engine.is_empty():
		return ["no lean_selftest_result within %d s" % int(WAIT)]
	var out: Array = []
	var seen: Array = []
	for r: Variant in engine.get("results", []):
		if not r is Dictionary or not names.has(String(r.get("name", ""))):
			continue
		seen.append(String(r["name"]))
		if not bool(r.get("ok", false)):
			out.append("%s: %s" % [r["name"], r.get("detail", "")])
	for n: String in names:
		if not seen.has(n):
			out.append("the server ran no %s check" % n)
	return out


func _ask_state() -> Dictionary:
	await _wait(0.25)   # the server answers one state ask per 0.2 s
	var from := _states.size()
	net.request("lean", {"op": "state"})
	var until := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < until:
		if _states.size() > from:
			return _states[_states.size() - 1]
		await get_tree().process_frame
	return {}


func _binds() -> Object:
	var b: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	return b if b is Object and is_instance_valid(b) else null


func _part() -> Object:
	var l: Variant = Engine.get_meta(&"hood_rp_lean") if Engine.has_meta(&"hood_rp_lean") else null
	return l if l is Object and is_instance_valid(l) else null


func _read_file(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	return parsed if parsed is Dictionary else {}


func _put_back(file: String, had: bool, old: String) -> void:
	if had:
		var f := FileAccess.open(file, FileAccess.WRITE)
		if f != null:
			f.store_string(old)
			f.close()
	else:
		DirAccess.remove_absolute(file)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
