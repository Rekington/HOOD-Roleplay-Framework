extends Node
## Tester checks for hands up (walk only) and grabbing (server modules/hands_up.gd and kidnap.gd, client
## views/hands_up.gd and kidnap.gd, docs/robbery.md "Hands up", docs/kidnap.md), run by parts/selftest.gd through its
## has_check and run_check. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as parts/selftest_surrender.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). The tester is alone on the server, so a real grab (it needs a second player) is out of reach; these
## check what one player can: the walk only rule, the refusals, and the server's range rule through its probe.
##
## Checks (CHECKS), in this order:
##   kidnap_hands_walk_only   hands {up: true}: the server lists us in `hands_up` and its hands_state says walk_only
##                            (not surrendered); on our own game a held sprint and jump are let go (views/hands_up.gd
##                            WALK_ONLY) while a held move_forward is not; our body moved 3 m (as walking would) and
##                            the hands are still up a second later (the old "moved" rule is gone).
##   kidnap_grab_refused      kidnap grab on ourselves and on a peer that is not there are refused
##                            (kidnap.refused alerts), release with nobody held is refused, and kidnap_state says we
##                            hold nobody and nobody holds us.
##   kidnap_grab_far_refused  kidnap probe: the server's own range rule refuses a body 6 m in front of us and accepts
##                            one 1 m in front (the same function a grab runs on the server's view of both bodies).
##   kidnap_release           hands {up: false}: we leave `hands_up`, and kidnap_state still holds nobody.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["kidnap_hands_walk_only", "kidnap_grab_refused", "kidnap_grab_far_refused", "kidnap_release"]
const SELFTEST_ARG := "--hood-rp-selftest="
const GAP := 0.7          # between requests (hands: one per 500 ms; kidnap: one per 400 ms)
const WAIT := 6.0
const PUSH := Vector3(3.0, 0.0, 0.0)
const FAR := 6.0
const NEAR := 1.0
const NOBODY := 987654    # a peer id nobody has

var hood
var net: Node
var _on := false
var _alerts: Array = []
var _hands: Array = []    # every hands_state
var _kidnap: Array = []   # every kidnap_state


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
				_hands.append((d as Dictionary).duplicate(true)))
		net.on("kidnap_state", func(d: Variant) -> void:
			if d is Dictionary:
				_kidnap.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"kidnap_hands_walk_only":
			return await _check_walk_only()
		"kidnap_grab_refused":
			return await _check_refused()
		"kidnap_grab_far_refused":
			return await _check_far()
		"kidnap_release":
			return await _check_release()
	return _fail("unknown check " + check)


func _check_walk_only() -> Dictionary:
	var body := _body()
	if body == null:
		return _fail("no local player body")
	await _wait(GAP)
	if _listed("surrendered"):
		net.request("hands", {"surrender": false})
		await _wait_for(func() -> bool: return not _listed("surrendered"), WAIT)
		await _wait(GAP)
	if not _listed("hands_up"):
		net.request("hands", {"up": true})
		if not await _wait_for(func() -> bool: return _listed("hands_up"), WAIT):
			return _fail("hands {up: true}: the server never listed us in `hands_up`",
				{"alerts": _alerts.slice(maxi(0, _alerts.size() - 3))})
	var data := {}
	var st := await _hands_state()
	data["state"] = st
	if st.is_empty():
		return _fail("no hands_state from the server within %d s" % int(WAIT), data)
	if not bool(st.get("walk_only", false)) or bool(st.get("surrendered", true)):
		return _fail("hands_state does not say walk_only (and not surrendered)", data)
	# our own game: sprint and jump let go, walking kept
	var keys := {}
	for action: StringName in [&"sprint", &"jump", &"move_forward"]:
		if not InputMap.has_action(action):
			continue
		Input.action_press(action)
		await get_tree().physics_frame
		await get_tree().physics_frame
		keys[String(action)] = Input.is_action_pressed(action)
		Input.action_release(action)
	data["held_after_two_frames"] = keys
	if bool(keys.get("sprint", false)) or bool(keys.get("jump", false)):
		return _fail("sprint or jump stayed pressed with the hands up (views/hands_up.gd WALK_ONLY)", data)
	if keys.has("move_forward") and not bool(keys["move_forward"]):
		return _fail("move_forward was let go with the hands up: walking must still work", data)
	# moving no longer lowers the hands
	var from := body.global_position
	body.global_position = from + PUSH
	await _wait(1.2)
	body.global_position = from
	data["still_up_after_move"] = _listed("hands_up")
	if not _listed("hands_up"):
		return _fail("the hands came down after we moved (the old rule should be gone)", data)
	return _pass("walk only: server says walk_only (run limit %s m/s), sprint and jump let go, walking kept, hands "
		% str(st.get("run_limit", "?")) + "stay up after moving", data)


func _check_refused() -> Dictionary:
	var me := multiplayer.get_unique_id()
	var data := {}
	await _wait(GAP)
	var from := _alerts.size()
	net.request("kidnap", {"op": "grab", "target": me})
	data["self"] = await _refusal(from)
	await _wait(GAP)
	from = _alerts.size()
	net.request("kidnap", {"op": "grab", "target": NOBODY})
	data["nobody"] = await _refusal(from)
	await _wait(GAP)
	from = _alerts.size()
	net.request("kidnap", {"op": "release"})
	data["release_nobody"] = await _refusal(from)
	var st := await _kidnap_state({"op": "state"})
	data["state"] = st
	for k: String in ["self", "nobody", "release_nobody"]:
		if (data[k] as Dictionary).is_empty():
			return _fail("no kidnap.refused alert for %s" % k, data)
	if st.is_empty():
		return _fail("no kidnap_state from the server within %d s" % int(WAIT), data)
	if int(st.get("holding", -1)) != 0 or int(st.get("held_by", -1)) != 0:
		return _fail("kidnap_state says we hold someone or are held", data)
	if _listed("kidnap"):
		return _fail("the shared `kidnap` table lists us as held", data)
	var menu: Object = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu != null and menu.has_method(&"entries"):
		var ids: Array = []
		for e: Dictionary in (menu.call(&"entries", "player") as Array):
			ids.append(String(e.get("id", "")))
		data["radial"] = ids
		var police: bool = menu.has_method(&"police_phone") and bool(menu.call(&"police_phone"))
		if not police and not ids.has("grab"):
			return _fail("the Z radial has no GRAB entry (views/kidnap.gd)", data)
		if police and ids.has("grab"):
			return _fail("GRAB on the Z radial of a police phone (a crime is never offered to the police)", data)
		if ids.has("kidnap_car") or ids.has("kidnap_shield"):
			return _fail("PUT IN CAR or HUMAN SHIELD on the radial while we hold nobody", data)
	return _pass("refused: self (%s), nobody (%s), release (%s); we hold nobody" % [
		String((data["self"] as Dictionary).get("text", "")), String((data["nobody"] as Dictionary).get("text", "")),
		String((data["release_nobody"] as Dictionary).get("text", ""))], data)


func _check_far() -> Dictionary:
	var far := await _kidnap_state({"op": "probe", "distance": FAR})
	var near := await _kidnap_state({"op": "probe", "distance": NEAR})
	var data := {"far": far, "near": near}
	if far.is_empty() or near.is_empty():
		return _fail("no kidnap_state probe answer from the server within %d s" % int(WAIT), data)
	if not far.has("probe") or not near.has("probe"):
		return _fail("kidnap_state has no probe answer (no body on the server?)", data)
	if String(far["probe"]) == "":
		return _fail("the range rule accepted a body %.0f m away" % FAR, data)
	if String(near["probe"]) != "":
		return _fail("the range rule refused a body %.0f m away: %s" % [NEAR, String(near["probe"])], data)
	return _pass("range rule (%.1f m): %.0f m refused (%s), %.0f m accepted" % [float(far.get("range", 0.0)), FAR,
		String(far["probe"]), NEAR], data)


func _check_release() -> Dictionary:
	await _wait(GAP)
	if _listed("hands_up"):
		net.request("hands", {"up": false})
	var down := await _wait_for(func() -> bool: return not _listed("hands_up"), WAIT)
	var st := await _kidnap_state({"op": "state"})
	var data := {"hands_up": net.shared("hands_up", {}), "state": st}
	if not down:
		return _fail("hands {up: false}: still listed in `hands_up`", data)
	if st.is_empty():
		return _fail("no kidnap_state from the server within %d s" % int(WAIT), data)
	if int(st.get("holding", -1)) != 0 or int(st.get("held_by", -1)) != 0:
		return _fail("kidnap_state says we hold someone or are held", data)
	return _pass("hands down, nobody held", data)


# ------------------------------------------------------------------ helpers

func _refusal(from: int) -> Dictionary:
	await _wait_for(func() -> bool: return not _alert_since(from, "kidnap.refused").is_empty(), WAIT)
	return _alert_since(from, "kidnap.refused")


func _hands_state() -> Dictionary:
	await _wait(0.25)
	var n := _hands.size()
	net.request("hands", {"op": "state"})
	if not await _wait_for(func() -> bool: return _hands.size() > n, WAIT):
		return {}
	return _hands[_hands.size() - 1]


func _kidnap_state(req: Dictionary) -> Dictionary:
	await _wait(0.25)
	var n := _kidnap.size()
	net.request("kidnap", req)
	if not await _wait_for(func() -> bool: return _kidnap.size() > n, WAIT):
		return {}
	return _kidnap[_kidnap.size() - 1]


func _listed(key: String) -> bool:
	var table: Variant = net.shared(key, {})
	return table is Dictionary and (table as Dictionary).has(str(multiplayer.get_unique_id()))


func _body() -> Node3D:
	var b: Variant = UIManager.local_player
	return b as Node3D if b is Node3D and is_instance_valid(b) else null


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
