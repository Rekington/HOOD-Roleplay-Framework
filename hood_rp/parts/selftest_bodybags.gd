extends Node
## Tester checks for body bags (server modules/body_bags.gd, docs/body_bags.md), run by parts/selftest.gd through
## its has_check and run_check. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as parts/selftest_trash.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Nothing here changes the world: no body is bagged (the tester stands at the bank; bodies now stay
## until bagged, so the officer check first looks for one near us and skips rather than bag a real body).
##
## Checks (CHECKS):
##   bodybag_state             `body_bags` {op: "state"} answers `body_bag_state` with feature, can_bag, bags, pay
##                             (feature off: an answer with feature false still counts).
##   bodybag_rules             both runs. The feature is on (on by default since 2026-12-11; off: skipped), the
##                             state carries the waiting-body count, the cap and the collect window, and the bodies
##                             waiting are within the cap.
##   bodybag_refused_civilian  normal mode. {op: "bag"} is refused "Only police on duty ..."; can_bag is false.
##                             Skipped while the feature is off.
##   bodybag_officer_no_body   officer mode. On police duty (at the bank, where the police checks leave us),
##                             body_bag_state says can_bag true, and {op: "bag"} is refused for want of a body
##                             ("No dead body within reach ..."), not for the duty. Goes off police duty again.
##                             Skipped when a dead NPC lies within reach (it would really be bagged).
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["bodybag_state", "bodybag_rules", "bodybag_refused_civilian", "bodybag_officer_no_body"]
const SELFTEST_ARG := "--hood-rp-selftest="
const GAP := 0.6                      # between requests (the server takes one per 400 ms)
const WAIT := 8.0
const BODY_NEAR := 6.0                # metres: a dead NPC this close makes the officer check skip

var hood
var net: Node
var _on := false
var _states: Array = []               # every body_bag_state, in order
var _results: Array = []              # every body_bag_result, in order
var _police_states: Array = []        # every police_state, in order


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("body_bag_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))
		net.on("body_bag_result", func(d: Variant) -> void:
			if d is Dictionary:
				_results.append((d as Dictionary).duplicate(true)))
		net.on("police_state", func(d: Variant) -> void:
			if d is Dictionary:
				_police_states.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"bodybag_state":
			return await _check_state()
		"bodybag_rules":
			return await _check_rules()
		"bodybag_refused_civilian":
			return await _check_civilian()
		"bodybag_officer_no_body":
			return await _check_officer()
	return _fail("unknown check " + check)


func _check_state() -> Dictionary:
	await _wait(GAP)
	var st := await _state()
	if st.is_empty():
		return _fail("no body_bag_state within %d s" % int(WAIT))
	for key: String in ["feature", "can_bag", "bags", "pay"]:
		if not st.has(key):
			return _fail("body_bag_state has no " + key, st)
	return _pass("state answered (feature %s, %d bag(s) out)" % ["on" if bool(st["feature"]) else "off",
		int(st["bags"])], st)


func _check_rules() -> Dictionary:
	await _wait(GAP)
	var st := await _state()
	if st.is_empty():
		return _fail("no body_bag_state within %d s" % int(WAIT))
	if not bool(st.get("feature", false)):
		return _skip("body_bags is off on this server (it is on by default)", st)
	for key: String in ["bodies", "max_bodies", "bag_minutes"]:
		if not st.has(key):
			return _fail("body_bag_state has no " + key + " (old server?)", st)
	var most := int(st["max_bodies"])
	var minutes := int(st["bag_minutes"])
	if most < 1 or most > 100:
		return _fail("body cap out of range: %d" % most, st)
	if minutes < 1 or minutes > 1440:
		return _fail("collect window out of range: %d min" % minutes, st)
	if int(st["bodies"]) > most:
		return _fail("%d bodies waiting, over the cap of %d" % [int(st["bodies"]), most], st)
	return _pass("%d body(ies) waiting (cap %d), bags dissolve %d min uncollected" % [int(st["bodies"]), most,
		minutes], st)


func _check_civilian() -> Dictionary:
	await _wait(GAP)
	var st := await _state()
	if st.is_empty():
		return _fail("no body_bag_state within %d s" % int(WAIT))
	if not bool(st.get("feature", false)):
		return _skip("body_bags is off on this server", st)
	if bool(st.get("can_bag", false)):
		return _fail("a civilian is told they may bag bodies", st)
	await _wait(GAP)
	var res := await _bag()
	if res.is_empty():
		return _fail("no body_bag_result within %d s" % int(WAIT))
	if bool(res.get("ok", false)):
		return _fail("a civilian bagged a body", res)
	var why := String(res.get("reason", ""))
	if not why.begins_with("Only police on duty"):
		return _fail("refused for something else: " + why, res)
	return _pass("refused: " + why, res)


func _check_officer() -> Dictionary:
	await _wait(GAP)
	var first := await _state()
	if first.is_empty():
		return _fail("no body_bag_state within %d s" % int(WAIT))
	if not bool(first.get("feature", false)):
		return _skip("body_bags is off on this server", first)
	if not net.feature_on("police"):
		return _fail("police is off on the server")
	if _body_near():
		return _skip("a dead NPC lies within %d m of the tester: not bagging a real body from a test" % int(BODY_NEAR))
	var from := _police_states.size()
	await _wait(GAP)
	net.request("police", {"op": "duty", "on": true})
	var duty_seen := func() -> bool:
		for i in range(from, _police_states.size()):
			if bool((_police_states[i] as Dictionary).get("on_duty", false)):
				return true
		return false
	var on_duty := await _wait_for(duty_seen, 3.0)
	for _retry in 3:
		if on_duty:
			break
		net.request("police", {"op": "duty", "on": true})
		on_duty = await _wait_for(duty_seen, 3.0)
	if not on_duty:
		await _police_off()
		return _fail("never went on police duty (is the account police and at the bank? run_tester.py --officer)")
	# the server's 1 s tick pushes can_bag after a duty change
	var can_seen := func() -> bool:
		return not _states.is_empty() and bool((_states[_states.size() - 1] as Dictionary).get("can_bag", false))
	var can := await _wait_for(can_seen, 4.0)
	await _wait(GAP)
	var res := await _bag()
	var back_off: bool = await _police_off()
	if not can:
		return _fail("on police duty, but body_bag_state never said can_bag", _states.back() if not _states.is_empty() else {})
	if res.is_empty():
		return _fail("no body_bag_result within %d s" % int(WAIT))
	if bool(res.get("ok", false)):
		return _fail("bagged a body at the bank (there should be none)", res)
	var why := String(res.get("reason", ""))
	if not why.begins_with("No dead body"):
		return _fail("on police duty, refused for something else: " + why, res)
	if not back_off:
		return _fail("could not go off police duty again", res)
	return _pass("on duty, can_bag true, refused: " + why, res)


## A dead NPC body near the local player (bodies now wait until police bag them).
func _body_near() -> bool:
	var me = UIManager.local_player
	if me == null or not is_instance_valid(me) or not me is Node3D:
		return false
	for node: Node in get_tree().get_nodes_in_group(&"npc"):
		if not is_instance_valid(node) or not node.has_method(&"is_dead") or not node.has_method(&"ragdoll_grab_position"):
			continue
		if bool(node.call(&"is_dead")) and (me as Node3D).global_position.distance_to(node.call(&"ragdoll_grab_position")) <= BODY_NEAR:
			return true
	return false


func _police_off() -> bool:
	await _wait(GAP)
	var from := _police_states.size()
	var off_seen := func() -> bool:
		for i in range(from, _police_states.size()):
			if not bool((_police_states[i] as Dictionary).get("on_duty", true)):
				return true
		return false
	var off: bool = false
	for _try in 3:
		net.request("police", {"op": "duty", "on": false})
		off = await _wait_for(off_seen, 3.0)
		if off:
			break
		await _wait(GAP)
	await _wait(GAP)
	return off


func _state() -> Dictionary:
	var n := _states.size()
	net.request("body_bags", {"op": "state"})
	return await _next(_states, n)


func _bag() -> Dictionary:
	var n := _results.size()
	net.request("body_bags", {"op": "bag"})
	return await _next(_results, n)


func _next(list: Array, n: int) -> Dictionary:
	var waited := 0.0
	while waited < WAIT:
		if list.size() > n:
			return list[n]
		await _wait(0.2)
		waited += 0.2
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
