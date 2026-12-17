extends Node
## Tester checks for stolen cars and the car pins (J97; server modules/car_theft.gd, client parts/car_pins.gd, the
## Vehicles app), run by parts/selftest.gd through its has_check and run_check (prefix cartheft_). By Rekington. All rights reserved (private test build, see LICENSE).
## Docs: docs/vehicles.md "Stolen cars". Same shape as parts/selftest_chopshop.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## cartheft_pins needs rp_admin/plates_test.json to name this account (run_tester.py writes it), as the plate checks.
##
## Checks (CHECKS), in this order:
##   cartheft_engine   the server's own checks (car_theft_selftest, ENGINE lists them) on scratch rows and a scratch wall.
##   cartheft_pins     the game's own pin list (CompassCatalog.owned_car_marks, through our patch) with a car of ours and
##                     one somebody else bought: ours is pinned, theirs is not, and no buyer is named. Ours is pinned at
##                     the place the server named, follows the car while a key holder drives, and stays when it is gone.
##   cartheft_window   Vehicles on the phone with a made-up stolen car and one at the pound: the REPORT row, STOLEN, where
##                     it was left, and FREE are truly on the screen. Nothing is sent.

const CHECKS := ["cartheft_engine", "cartheft_pins", "cartheft_window"]
## The server's checks (hood_rp_server modules/car_theft.gd run_selftest), all required.
const ENGINE := ["place_kept", "key_moves_it", "thief_moves_it", "game_moves_it", "look_yes", "look_too_far",
	"look_wrong_way", "look_wall", "look_once", "recovered", "fee_free", "fee_normal", "fee_abuse", "pin_position"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "car_keys"
const VEHICLES_APP := "hood_rp_vehicles"
const WAIT := 10.0
const GAP := 0.6

var hood
var net: Node
var _on := false
var _engine: Array = []
var _tests: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("car_theft_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))
		net.on("plates_test", func(d: Variant) -> void:
			if d is Dictionary:
				_tests.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active or not net.feature_on(FEATURE):
		return _fail("RP is not active or the feature car_keys is off on the server")
	match check:
		"cartheft_engine":
			return await _check_engine()
		"cartheft_pins":
			return await _check_pins()
		"cartheft_window":
			return await _check_window()
	return _fail("no car theft check named " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("car_theft_selftest", {}):
		return _fail("could not ask car_theft_selftest (RP not active)")
	if not await _wait_for(func() -> bool: return _engine.size() > since, WAIT):
		return _fail("no car_theft_selftest_result within %.0f s (server without modules/car_theft.gd?)" % WAIT)
	var d: Dictionary = _engine[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			return _fail("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")], d)
	for want: String in ENGINE:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's car theft checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_pins() -> Dictionary:
	var part: Object = Engine.get_meta(&"hood_rp_car_pins") if Engine.has_meta(&"hood_rp_car_pins") else null
	if part == null:
		return _fail("parts/car_pins.gd is not loaded")
	var mine := await _ask("test_car")
	await _wait(GAP)
	var other := await _ask("test_other_car")
	var data := {"mine": mine, "other": other}
	var problems: Array[String] = []
	var my_node := String(mine.get("node", ""))
	var other_node := String(other.get("node", ""))
	if not bool(mine.get("ok", false)) or not bool(other.get("ok", false)):
		problems.append("no test cars: %s, %s (rp_admin/plates_test.json must name this account)" % [
			mine.get("reason", "no answer"), other.get("reason", "no answer")])
	elif not await _wait_for(func() -> bool: return _bought(my_node) and _bought(other_node), WAIT):
		problems.append("the two test cars never showed up here as bought cars")
	else:
		var was: Dictionary = part.get(&"_places")
		var car := _car(my_node)
		part.call(&"set_places", {})
		if not _pin(my_node).get("world", Vector3.INF).is_equal_approx(car.global_position):
			problems.append("our own car is not pinned where it stands")
		if not _pin(other_node).is_empty():
			problems.append("somebody else's car is pinned")
		for mark: Dictionary in CompassCatalog.owned_car_marks(get_tree()):
			if not bool(mark.get("mine", false)) or String(mark.get("body", "")).contains("Somebody Else"):
				problems.append("a pin that isn't ours: %s, %s" % [mark.get("title", ""), mark.get("body", "")])
		for mark: Dictionary in CompassCatalog.places(get_tree()):
			if String(mark.get("id", "")) == other_node:
				problems.append("the map's list still has somebody else's car")
		var left := car.global_position + Vector3(40, 0, 0)
		var at := [left.x, left.y, left.z]
		part.call(&"set_places", {my_node: {"live": false, "at": at, "name": "Sedan", "keep": true}})
		if not _pin(my_node).get("world", Vector3.INF).is_equal_approx(left):
			problems.append("the pin is not at the last known place")
		part.call(&"set_places", {my_node: {"live": true}})
		if _pin(my_node).get("world", Vector3.INF).distance_to(car.global_position) > 1.0:
			problems.append("the pin does not follow a key holder")
		part.call(&"set_places", {"tv_gone": {"live": false, "at": at, "name": "Sedan", "keep": true}})
		var ghost := _pin("tv_gone")
		if ghost.is_empty() or not ghost["world"].is_equal_approx(left) or not is_instance_valid(ghost["node"]):
			problems.append("a taken car that is gone lost its pin")
		part.call(&"set_places", {})
		part.set(&"_places", was)
	await _wait(GAP)
	data["done"] = await _ask("test_done")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("only our own car is pinned, at its last known place; nobody else's car or name", data)


func _check_window() -> Dictionary:
	if not net.feature_on("vehicles"):
		return _skip("the vehicles feature is off on this server")
	var vehicles: Object = Engine.get_meta(&"hood_rp_vehicles") if Engine.has_meta(&"hood_rp_vehicles") else null
	var plates: Object = Engine.get_meta(&"hood_rp_plates") if Engine.has_meta(&"hood_rp_plates") else null
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	if vehicles == null or plates == null or layout == null or phone == null:
		return _fail("no Vehicles app, plates view, phone layout or built phone")
	var was_open := bool(phone.get(&"is_open"))
	UIManager.open(&"phone")
	await _wait(0.8)
	if not bool(phone.get(&"is_open")):
		return _skip("the phone does not open (no phone carried?), so the page can't be looked at")
	if layout.has_method(&"clear_came_from"):
		layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	await _wait(0.1)
	layout.call(&"open_app", phone, VEHICLES_APP)
	var problems: Array[String] = []
	var data := {}
	if not await _wait_for(func() -> bool: return not (vehicles.get(&"_state") as Dictionary).is_empty(), WAIT):
		problems.append("no vehicles_state")
	else:
		await _wait(1.0)
		var state: Dictionary = vehicles.get(&"_state")
		var keys: Dictionary = plates.get(&"_keys_state")
		var car := {"node": "tv_test_a", "name": "Sedan", "state": "out", "status": "stolen", "left": 0, "due": false,
			"fee": 0, "where": "", "plate": "ABC 123", "upgrades": [], "place": "Midtown", "driven": false}
		var pound := {"node": "tv_test_b", "name": "Hatchback", "state": "impounded", "status": "impounded", "left": 0,
			"due": false, "fee": 0, "where": "", "plate": "ABC 124", "upgrades": [], "theft": true}
		var fake := state.duplicate()
		fake["on"] = true
		fake["notices"] = []
		fake["officer"] = false
		fake["cars"] = [car, pound]
		# the open app asks again every 3 s: every picture below is taken two frames after it is drawn
		vehicles.set(&"_ask_left", 1000.0)
		vehicles.set(&"_state", fake)
		plates.set(&"_keys_state", {"cars": {"tv_test_a": {"name": "Sedan", "plate": "ABC 123", "told": true,
			"stolen": false, "where": "out"}}, "held": []})
		vehicles.call(&"_refresh")
		await _frames()
		for text: String in [hood.t("%s stolen") % "Sedan", hood.t("Report"), hood.t("Stolen"),
				"ABC 123. " + hood.t("Left in %s") % "Midtown"]:
			_want_shown(phone as Node, text, problems, data)
		vehicles.set(&"_mode", "car")
		vehicles.set(&"_node", "tv_test_b")
		vehicles.set(&"_state", fake)
		vehicles.call(&"_refresh")
		await _frames()
		for text: String in [hood.t("Get it back"), hood.t("Free"), hood.t("It was stolen: no fee")]:
			_want_shown(phone as Node, text, problems, data)
		vehicles.set(&"_state", state)
		plates.set(&"_keys_state", keys)
		vehicles.set(&"_ask_left", 0.0)
		vehicles.call(&"_go", "home", "")
	phone.call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("the stolen car, its report and the free pound are on the screen", data)


# ------------------------------------------------------------------ helpers

func _car(node_name: String) -> Vehicle:
	for node: Node in get_tree().get_nodes_in_group(Vehicle.GROUP):
		if String(node.name) == node_name and not node.is_queued_for_deletion():
			return node as Vehicle
	return null


func _bought(node_name: String) -> bool:
	var car := _car(node_name)
	return car != null and car.net_owned and not car.net_buyer.is_empty()


## The game's own pin for this car, through our patch, or {}.
func _pin(node_name: String) -> Dictionary:
	for mark: Dictionary in CompassCatalog.owned_car_marks(get_tree()):
		if String(mark.get("id", "")) == node_name:
			return mark
	return {}


## Is a label or button with this text really on the screen: it and everything above it visible, with a size?
func _want_shown(phone: Node, text: String, problems: Array[String], data: Dictionary) -> void:
	var why := "is not there"
	for c: Node in phone.find_children("*", "Control", true, false):
		if not (c is Label or c is Button) or c.is_queued_for_deletion() or not String(c.get(&"text")).contains(text):
			continue
		var control := c as Control
		why = ""
		if not control.is_visible_in_tree() or control.modulate.a < 0.05:
			why = "is hidden"
		elif control.size.x < 1.0 or control.size.y < 1.0:
			why = "has no size"
		elif not control.get_viewport().get_visible_rect().intersects(control.get_global_rect()):
			why = "is off the screen"
		data[text] = str(control.get_global_rect())
		if why == "":
			return
	problems.append("'%s' %s" % [text, why])


func _frames() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


## One tester op of modules/plates.gd; its plates_test, or {} after WAIT.
func _ask(op: String) -> Dictionary:
	var from := _tests.size()
	net.request("plates", {"op": op})
	var answer := func() -> Dictionary:
		for i in range(from, _tests.size()):
			if String((_tests[i] as Dictionary).get("op", "")) == op:
				return _tests[i]
		return {}
	await _wait_for(func() -> bool: return not (answer.call() as Dictionary).is_empty(), WAIT)
	return answer.call()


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
