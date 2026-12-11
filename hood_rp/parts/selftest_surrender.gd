extends Node
## Tester checks for surrender (hold H; server modules/hands_up.gd, client views/hands_up.gd, docs/robbery.md
## "Surrender"), run by parts/selftest.gd through its has_check and run_check. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as
## parts/selftest_trash.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). The tester ends where it started: surrender_release always asks to stop surrendering.
##
## Checks (CHECKS), in this order:
##   surrender_hold           holding the hands up key HOLD_SECONDS (an InputEventAction press, a wait, a release)
##                            surrenders: the server lists us in the shared `surrendered` and in `hands_up`. When the
##                            headless game gives the key no gameplay focus, the hold's own request
##                            (views/hands_up.gd surrender(true)) is sent instead, and the data says so (via).
##   surrender_move_refused   while surrendered: a tap's hands {up: false} is refused (we stay in `surrendered`, the
##                            server sends the hands.surrendered alert); a held move_forward is let go on our own game
##                            (the freeze); and the server's hands_state says surrendered, with its anchor.
##   surrender_pull_back      our body set 3 m away, as a modified client would. When the server sees the move
##                            (hands_state server_at more than SERVER_SAW m from its anchor, or pulls > 0), it must
##                            pull us back within HOLD_PULL m of the spot. When the server never sees it (server_at
##                            stays at the anchor while we stand 3 m off), the check is a skip with that reason: the
##                            headless tester's own movement does not reach the server (its saved spawn stays where
##                            the server last put it), so the pull-back can only be seen with a real client. A server
##                            that sees the move and does not pull back fails. We are put back on the spot afterwards.
##   surrender_release        holding the key again (or the hold's request, as above) ends it: we leave `surrendered`
##                            and `hands_up`, and our body's crouch_hold is off again.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["surrender_hold", "surrender_move_refused", "surrender_pull_back", "surrender_release"]
const SELFTEST_ARG := "--hood-rp-selftest="
const ACTION := &"hood_rp_hands_up"
const GAP := 0.7                      # between requests (the server takes one hands request per 500 ms)
const WAIT := 6.0
const HOLD_SECONDS := 1.4             # a little over views/hands_up.gd HOLD_SECONDS
const PUSH := Vector3(3.0, 0.0, 0.0)  # how far "a modified client" moves us
const HOLD_PULL := 0.8                # metres (flat) from the spot that count as pulled back
const SERVER_SAW := 0.5               # metres (flat) the server's view must move to count as having seen it

var hood
var net: Node
var _on := false
var _alerts: Array = []               # every alert from the server, in order
var _states: Array = []               # every hands_state from the server, in order


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("alert", func(d: Variant) -> void:
			if d is Dictionary:
				_alerts.append((d as Dictionary).duplicate(true)))
		net.on("hands_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"surrender_hold":
			return await _check_hold()
		"surrender_move_refused":
			return await _check_move()
		"surrender_pull_back":
			return await _check_pull_back()
		"surrender_release":
			return await _check_release()
	return _fail("unknown check " + check)


func _check_hold() -> Dictionary:
	var view := _hands_view()
	if view == null:
		return _fail("views/hands_up.gd is not loaded")
	if _body() == null:
		return _fail("no local player body")
	await _wait(GAP)
	if _listed("hands_up"):
		net.request("hands", {"up": false})   # start from hands down
		await _wait_for(func() -> bool: return not _listed("hands_up"), WAIT)
		await _wait(GAP)
	var alerts_from := _alerts.size()
	var via := "key"
	await _hold_key()
	var ok := await _wait_for(func() -> bool: return _listed("surrendered"), 3.0)
	if not ok:
		via = "request (the held key did not reach the game: no gameplay focus headless?)"
		await _wait(GAP)
		view.call(&"surrender", true)
		ok = await _wait_for(func() -> bool: return _listed("surrendered"), WAIT)
	var refused := _alert_since(alerts_from, "hands.surrender_refused")
	var data := {"via": via, "surrendered": net.shared("surrendered", {}), "hands_up": net.shared("hands_up", {}),
		"refused": refused}
	if not ok:
		if not refused.is_empty():
			return _fail("surrender refused: " + String(refused.get("text", "")), data)
		return _fail("the server never listed us in `surrendered`", data)
	if not _listed("hands_up"):
		return _fail("surrendered, but not listed in `hands_up`", data)
	return _pass("surrendered via %s; the server lists us in surrendered and hands_up" % via, data)


func _check_move() -> Dictionary:
	if not _listed("surrendered"):
		return _fail("not surrendered (surrender_hold failed?)")
	var body := _body()
	if body == null:
		return _fail("no local player body")
	var data := {}
	# 1. a tap (hands down) is refused while surrendered
	await _wait(GAP)
	var alerts_from := _alerts.size()
	net.request("hands", {"up": false})
	var told := await _wait_for(func() -> bool: return not _alert_since(alerts_from, "hands.surrendered").is_empty(), WAIT)
	data["tap_alert"] = _alert_since(alerts_from, "hands.surrendered")
	if not _listed("surrendered") or not _listed("hands_up"):
		return _fail("a hands {up: false} request ended the surrender", data)
	if not told:
		return _fail("hands {up: false} while surrendered: no hands.surrendered alert", data)
	# 2. our own game lets go of a held movement key
	var freeze_ok := true
	if InputMap.has_action(&"move_forward"):
		Input.action_press(&"move_forward")
		await get_tree().physics_frame
		await get_tree().physics_frame
		freeze_ok = not Input.is_action_pressed(&"move_forward")
		Input.action_release(&"move_forward")
	data["client_freeze"] = freeze_ok
	if not freeze_ok:
		return _fail("move_forward stayed pressed while surrendered (views/hands_up.gd freeze)", data)
	# 3. the server reports the surrender and its anchor
	var st := await _state()
	data["state"] = st
	if st.is_empty():
		return _fail("no hands_state from the server within %d s" % int(WAIT), data)
	if not bool(st.get("surrendered", false)) or (st.get("anchor", []) as Array).size() != 3:
		return _fail("hands_state does not say surrendered with an anchor", data)
	return _pass("tap refused (%s), keys frozen, server reports surrendered at %s" % [
		String((data["tap_alert"] as Dictionary).get("text", "")), str(st.get("anchor"))], data)


func _check_pull_back() -> Dictionary:
	if not _listed("surrendered"):
		return _fail("not surrendered (surrender_hold failed?)")
	var body := _body()
	if body == null:
		return _fail("no local player body")
	var first := await _state()
	if first.is_empty():
		return _fail("no hands_state from the server within %d s" % int(WAIT))
	var anchor := _vec(first.get("anchor", []))
	var pulls0 := int(first.get("pulls", 0))
	var from := body.global_position
	body.global_position = from + PUSH
	var data := {"anchor": str(anchor), "client_from": str(from), "pushed_to": str(from + PUSH)}
	var t0 := Time.get_ticks_msec()
	var server_far := 0.0
	var pulled := false
	var last := {}
	while Time.get_ticks_msec() - t0 < int(WAIT * 1000.0):
		await _wait(0.15)
		var st := await _state()
		if st.is_empty():
			continue
		last = st
		var at := _vec(st.get("server_at", []))
		server_far = maxf(server_far, Vector2(at.x - anchor.x, at.z - anchor.z).length())
		if int(st.get("pulls", 0)) > pulls0:
			pulled = true
		if pulled and _flat(from) < HOLD_PULL:
			break
	var client_off := _flat(from)
	data["server_far_m"] = snappedf(server_far, 0.01)
	data["pulled"] = pulled
	data["client_off_m"] = snappedf(client_off, 0.01)
	data["last_state"] = last
	data["seconds"] = snappedf((Time.get_ticks_msec() - t0) / 1000.0, 0.1)
	if pulled and client_off < HOLD_PULL:
		return _pass("the server saw the 3 m move and pulled us back in %.1f s" % float(data["seconds"]), data)
	_put_back(from)
	if pulled:
		return _fail("the server pulled back (pulls %d) but our body is still %.1f m off" % [
			int(last.get("pulls", 0)), client_off], data)
	if server_far > SERVER_SAW:
		return _fail("the server saw us %.1f m from the spot and did not pull us back" % server_far, data)
	if not bool(last.get("surrendered", true)):
		return _fail("the move ended the surrender instead of being refused", data)
	var why := "the server never saw this client move (its view stayed %.2f m from the anchor while we stood 3 m off)" \
		% server_far
	return _skip(why + ": the headless tester's movement does not reach the server, so the pull-back needs a real " \
		+ "client (docs/robbery.md two-player test 4d)", data)


## Puts our body back where it was before the push (so the checks after this one start clean).
func _put_back(to: Vector3) -> void:
	var b := _body()
	if b != null:
		b.global_position = to


func _check_release() -> Dictionary:
	var view := _hands_view()
	if view == null:
		return _fail("views/hands_up.gd is not loaded")
	if not _listed("surrendered"):
		return _fail("not surrendered at the start (surrender_hold failed?)")
	await _wait(GAP)
	var via := "key"
	await _hold_key()
	var off := func() -> bool: return not _listed("surrendered")
	var ok := await _wait_for(off, 3.0)
	if not ok:
		via = "request"
		await _wait(GAP)
		view.call(&"surrender", false)
		ok = await _wait_for(off, WAIT)
	await _wait(0.3)
	var body := _body()
	var crouch: bool = body != null and body.get(&"crouch_hold") == true
	var data := {"via": via, "surrendered": net.shared("surrendered", {}), "hands_up": net.shared("hands_up", {}),
		"crouch_hold": crouch}
	if not ok:
		return _fail("still surrendered after asking to stop", data)
	if _listed("hands_up"):
		return _fail("surrender ended, but the hands stayed up", data)
	if crouch:
		return _fail("surrender ended, but our body still crouches (crouch_hold)", data)
	return _pass("released via %s: out of surrendered and hands_up, standing again" % via, data)


# ------------------------------------------------------------------ helpers

## Holds the hands up key like a player: press, HOLD_SECONDS, release.
func _hold_key() -> void:
	if not InputMap.has_action(ACTION):
		return
	var down := InputEventAction.new()
	down.action = ACTION
	down.pressed = true
	Input.parse_input_event(down)
	await _wait(HOLD_SECONDS)
	var up := InputEventAction.new()
	up.action = ACTION
	up.pressed = false
	Input.parse_input_event(up)
	await _wait(0.1)


## Asks hands {op: "state"} and returns the next hands_state, or {} after WAIT seconds.
func _state() -> Dictionary:
	await _wait(0.25)   # the server answers one state request per 200 ms
	var n := _states.size()
	net.request("hands", {"op": "state"})
	var end := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while _states.size() <= n:
		if Time.get_ticks_msec() > end:
			return {}
		await _wait(0.1)
	return _states[_states.size() - 1]


func _vec(v: Variant) -> Vector3:
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return Vector3.ZERO


func _listed(key: String) -> bool:
	var table: Variant = net.shared(key, {})
	return table is Dictionary and (table as Dictionary).has(str(multiplayer.get_unique_id()))


func _hands_view() -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var view: Variant = (views as Dictionary).get("hands_up") if views is Dictionary else null
	return view if view is Object and (view as Object).has_method(&"surrender") else null


func _body() -> Node3D:
	var b: Variant = UIManager.local_player
	return b as Node3D if b is Node3D and is_instance_valid(b) else null


func _flat(to: Vector3) -> float:
	var b := _body()
	if b == null:
		return INF
	return Vector2(b.global_position.x - to.x, b.global_position.z - to.z).length()


func _alert_since(from: int, id: String) -> Dictionary:
	for i in range(from, _alerts.size()):
		if String((_alerts[i] as Dictionary).get("id", "")) == id:
			return _alerts[i]
	return {}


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
