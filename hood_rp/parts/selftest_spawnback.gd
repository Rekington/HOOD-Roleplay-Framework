extends Node
## Tester checks for coming back to the server (server modules/spawn_choice.gd, world.gd; this client's
## views/spawn_choice.gd), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it does something only when the game was started with --hood-rp-selftest. The tester is asked at its own
## join like anybody, so this answers the window for it: "Last location", so the other checks start where they always did, or
## "Bank" with the 1 key when these checks were asked for by name (--hood-rp-selftest-only=spawnback).
##
## Checks:
##   spawnback_engine  spawn_choice_selftest: places at the bank and the parking, who gets no choice, a street door for every
##                     place of the Leases app.
##   spawnback_window  the join's own window: every place a button, seen, with a size, on the screen; no BACK.
##   spawnback_moved   what was picked happened, once: the server said so and we stand there.

const CHECKS := ["spawnback_engine", "spawnback_window", "spawnback_moved"]
const ENGINE_CHECKS := ["spawn_places", "spawn_blocked", "spawn_doors"]
const SELFTEST_ARG := "--hood-rp-selftest="
const ONLY_ARG := "--hood-rp-selftest-only="
const WAIT := 20.0
const LOOK := 0.6            # seconds the window is up before it is looked at

var net: Node
var _on := false
var _by_name := false
var _engine: Array = []
var _asks: Array = []
var _done: Array = []
var _stays: Array = []       # alerts spawn.stay: no choice this time
var _open_for := 0.0
var _window := {}            # what the window looked like
var _before := Vector3.INF


func setup(_hood, net_in: Node) -> void:
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
		_by_name = _by_name or (arg.begins_with(ONLY_ARG) and arg.contains("spawnback"))
	set_process(_on)
	if not _on:
		return
	net.on("spawn_choice_selftest_result", func(d: Variant) -> void: _engine.append(d))
	net.on("spawn_ask", func(d: Variant) -> void: _asks.append(d))
	net.on("spawn_done", func(d: Variant) -> void: _done.append(d))
	net.on("alert", func(d: Variant) -> void:
		if d is Dictionary and String((d as Dictionary).get("id", "")) == "spawn.stay":
			_stays.append(d))


func _process(delta: float) -> void:
	var view := _view()
	if view == null or not bool(view.call(&"is_open")) or not _window.is_empty():
		return
	_open_for += delta
	if _open_for < LOOK:
		return
	_window = _look(view)
	_before = (UIManager.local_player as Node3D).global_position if UIManager.local_player != null else Vector3.INF
	if _by_name:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_1
		key.keycode = KEY_1
		key.pressed = true
		view.call(&"_input", key)   # as the 1 key does
	else:
		view.call(&"choose", "last")


func _view() -> Object:
	var views: Variant = get_parent().get(&"views")
	return (views as Dictionary).get("spawn_choice") if views is Dictionary else null


func _look(view: Object) -> Dictionary:
	var screen := get_viewport().get_visible_rect()
	var rows: Array = []
	for b: Button in view.get(&"_buttons"):
		rows.append({"text": b.text, "ok": b.is_visible_in_tree() and b.size.x > 50.0 and b.size.y > 10.0
			and screen.encloses(b.get_global_rect()), "rect": str(b.get_global_rect())})
	var back := false
	var w: Object = UIManager.find_window(&"hood_rp_spawn_choice")
	var around: Node = (w.get(&"content") as Node).get_parent()
	var last := around.get_child(around.get_child_count() - 1)
	back = last is Button and (last as Button).is_visible_in_tree()
	return {"rows": rows, "back": back, "closable": bool(w.get(&"closable"))}


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"spawnback_engine":
			return await _check_engine()
		"spawnback_window":
			return await _check_window()
		"spawnback_moved":
			return await _check_moved()
	return _said(["no such check"], "")


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("spawn_choice_selftest", {}):
		return _said(["could not ask (RP not active)"], "")
	await _wait(func() -> bool: return _engine.size() > since)
	if _engine.size() <= since or not _engine[since] is Dictionary:
		return _said(["no answer within %.0f s" % WAIT], "")
	var bad: Array = []
	var seen: Array = []
	var said: Array = []
	for r: Dictionary in (_engine[since] as Dictionary).get("results", []):
		seen.append(String(r["name"]))
		said.append(String(r["detail"]))
		if not bool(r["ok"]):
			bad.append("%s: %s" % [r["name"], r["detail"]])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _said(bad, "; ".join(PackedStringArray(said)))


## A new character, or one in trouble, is not asked: nothing to look at then.
func _check_window() -> Dictionary:
	await _wait(func() -> bool: return not _window.is_empty() or not _stays.is_empty())
	if not net.feature_on("spawn_choice"):
		return _said(["a window with the switch off"] if not _asks.is_empty() else [], "switched off: not asked")
	if _asks.is_empty():
		return {"status": "skip", "detail": "not asked at this join (new character, or left in trouble): join again", "data": {}}
	if _window.is_empty():
		return _said(["asked, and no window came"], "")
	var bad: Array = []
	var options: Array = (_asks[0] as Dictionary).get("options", [])
	var rows: Array = _window["rows"]
	if rows.size() != options.size():
		bad.append("%d places, %d buttons" % [options.size(), rows.size()])
	for row: Dictionary in rows:
		if not bool(row["ok"]):
			bad.append("%s is not on the screen: %s" % [row["text"], row["rect"]])
	for want: String in ["bank", "parking", "last"]:
		if not options.any(func(o: Dictionary) -> bool: return String(o.get("id", "")) == want):
			bad.append("%s is not offered" % want)
	if bool(_window["back"]) or bool(_window["closable"]):
		bad.append("it can be closed without an answer")
	return _said(bad, ", ".join(PackedStringArray(rows.map(func(r: Dictionary) -> String: return r["text"]))))


func _check_moved() -> Dictionary:
	if _asks.is_empty():
		return {"status": "skip", "detail": "not asked at this join", "data": {}}
	await _wait(func() -> bool: return not _done.is_empty())
	if _done.is_empty():
		return _said(["the server never answered the choice"], "")
	var bad: Array = []
	var done: Dictionary = _done[0]
	var want := "bank" if _by_name else "last"
	if String(done.get("id", "")) != want or not bool(done.get("ok", false)):
		bad.append("picked %s, got %s" % [want, done])
	if _asks.size() != 1 or _done.size() != 1:
		bad.append("asked %d times, answered %d times" % [_asks.size(), _done.size()])
	var view := _view()
	if view == null or bool(view.call(&"is_open")):
		bad.append("the window is still up")
	# a second pick is not heard: no second answer, no move
	var at := (UIManager.local_player as Node3D).global_position
	net.request("spawn_pick", {"id": "parking"})
	await get_tree().create_timer(1.5, true, false, true).timeout
	var now := (UIManager.local_player as Node3D).global_position
	if _done.size() != 1 or now.distance_to(at) > 5.0:
		bad.append("a second choice was heard")
	return _said(bad, "%s, from %s to %s" % [want, _before, at])


func _wait(until: Callable) -> void:
	var waited := 0.0
	while not bool(until.call()) and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2


func _said(bad: Array, good: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail",
		"detail": good if bad.is_empty() else "; ".join(PackedStringArray(bad)), "data": {}}
