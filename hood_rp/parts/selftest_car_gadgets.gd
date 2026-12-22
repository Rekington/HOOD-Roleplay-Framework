extends Node
## Tester checks for remote locks and trackers (server modules/car_gadgets.gd, client parts/car_gadgets.gd,
## docs/car_tunes.md "Remote locks and trackers"), run by parts/selftest.gd through its has_check and run_check (prefix
## gadget_). MIT License, Copyright (c) 2026 Rekington. Same shape as parts/selftest_cartheft.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## gadget_car needs rp_admin/plates_test.json to name this account, as the plate checks.
##
## Checks (CHECKS), in this order:
##   gadget_off     only with the feature off: Car Pimp has no row of ours and the Quick menu no LOCK CAR.
##   gadget_engine  the server's own checks (car_gadgets_selftest, ENGINE lists them) on scratch data.
##   gadget_car     a real test car on the server's real functions (CAR lists them): locked by hand and from afar, saved,
##                  tracked, stolen, sold on, and the tracker cut out.
##   gadget_rows    every car lists REMOTE LOCKS and TRACKER last, one step each, at the server's self service price.
##   gadget_garage  the GARAGE window with all seven rows, whole on the screen, and the page of a row of one step.
##   gadget_chop    the chop shop's CUT TRACKER, whole on the screen with the other three, and greyed without a tracker.
##   gadget_app     Vehicles on the phone with made-up cars: Show on map, Signal lost, no row without one, and New at Car Pimp.
##   gadget_pins    the game's pin list: a tracked car stands where the server says, `off` has no pin.
##   gadget_slice   LOCK CAR and UNLOCK CAR are on the Quick menu, hidden without a car with remote locks near.

const CHECKS := ["gadget_off", "gadget_engine", "gadget_car", "gadget_rows", "gadget_garage", "gadget_chop", "gadget_app",
	"gadget_pins", "gadget_slice"]
## The server's checks (hood_rp_server modules/car_gadgets.gd run_selftest and _on_test), all required.
const ENGINE := ["sale", "fit_saved", "owner_only", "reach", "who_sees_it", "plain_pin", "app_facts", "settings"]
const CAR := ["lock_by_hand", "lock_remote", "saved", "tracked", "cut"]
const SELFTEST_ARG := "--hood-rp-selftest="
const GADGETS := ["remote", "tracker"]
const SLICES := ["car_lock", "car_unlock"]
const GARAGE_WINDOW := &"hood_rp_car_garage"
const CHOP_WINDOW := &"hood_rp_chop_shop"
const VEHICLES_APP := "hood_rp_vehicles"
const WAIT := 10.0
const GAP := 0.6

var hood
var net: Node
var _on := false
var _engine: Array = []
var _cars: Array = []
var _tests: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("car_gadgets_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))
		net.on("car_gadgets_test", func(d: Variant) -> void:
			if d is Dictionary:
				_cars.append((d as Dictionary).duplicate(true)))
		net.on("plates_test", func(d: Variant) -> void:
			if d is Dictionary:
				_tests.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	var part := _part()
	if part == null:
		return _fail("parts/car_gadgets.gd is not loaded")
	if check == "gadget_off":
		return await _check_off(part)
	if not bool(part.call(&"is_on")):
		return _skip("car_gadgets, car_tunes, car_garage or car_keys is off on this server")
	match check:
		"gadget_engine":
			return await _check_engine()
		"gadget_car":
			return await _check_car()
		"gadget_rows":
			return await _check_rows(part)
		"gadget_garage":
			return await _check_garage()
		"gadget_chop":
			return await _check_chop()
		"gadget_app":
			return await _check_app(part)
		"gadget_pins":
			return await _check_pins()
		"gadget_slice":
			return _check_slice()
	return _fail("no gadget check named " + check)


func _part() -> Object:
	var part: Object = Engine.get_meta(&"hood_rp_car_gadgets") if Engine.has_meta(&"hood_rp_car_gadgets") else null
	return part if part != null and is_instance_valid(part) else null


func _check_off(part: Object) -> Dictionary:
	if bool(part.call(&"is_on")):
		return _skip("the feature is on, the other checks run")
	await _wait(1.0)
	for key: Variant in CarModCatalog.MODELS:
		for id: String in _perf_ids(String(key)):
			if GADGETS.has(id):
				return _fail("%s still lists %s" % [String(key).get_file(), id])
	for id: String in _ring():
		if SLICES.has(id):
			return _fail("the Quick menu shows %s" % id)
	if not (part.call(&"car_rows", {"node": "x", "gadgets": {"tracker": true}}) as Array).is_empty() \
			or String(part.call(&"door_tip", "x", true, "L")) != "":
		return _fail("the Vehicles app still has something of ours")
	return _pass("nothing of it shows")


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("car_gadgets_selftest", {}):
		return _fail("could not ask car_gadgets_selftest (RP not active)")
	if not await _wait_for(func() -> bool: return _engine.size() > since, WAIT):
		return _fail("no car_gadgets_selftest_result within %.0f s" % WAIT)
	return _judge(_engine[since], ENGINE)


func _check_car() -> Dictionary:
	var mine := await _ask("test_car")
	if not bool(mine.get("ok", false)):
		return _fail("no test car: %s (rp_admin/plates_test.json must name this account)" % mine.get("reason", "no answer"), mine)
	await _wait(GAP)
	var since := _cars.size()
	net.request("car_gadgets", {"op": "test", "node": String(mine.get("node", ""))})
	var came := await _wait_for(func() -> bool: return _cars.size() > since, WAIT)
	var out: Dictionary = _judge(_cars[since], CAR) if came else _fail("no car_gadgets_test within %.0f s" % WAIT)
	await _wait(GAP)
	await _ask("test_done")
	return out


## Every result ok and every name of `wanted` among them?
func _judge(d: Dictionary, wanted: Array) -> Dictionary:
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			return _fail("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")], d)
	for want: String in wanted:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_rows(part: Object) -> Dictionary:
	await _wait(1.0)   # the views write prices and rows every half second
	var shared: Variant = net.shared("car_garage", {})
	var prices: Dictionary = (shared as Dictionary).get("prices", {}) if shared is Dictionary else {}
	var problems: Array[String] = []
	var keys: Array = CarModCatalog.MODELS.keys()
	keys.append_array(part.get(&"PLAIN_MODELS"))
	for key: Variant in keys:
		var ids := _perf_ids(String(key))
		if ids.slice(-2) != GADGETS or ids.count("remote") != 1 or ids.count("tracker") != 1:
			problems.append("%s lists %s" % [String(key).get_file(), ids])
			continue
		for category: Dictionary in CarModCatalog.categories_for(String(key)):
			if String(category["id"]) != "performance":
				continue
			for row: Dictionary in (category["slots"] as Array).slice(-2):
				var options: Array = row["options"]
				var price := int((prices.get(String(row["id"]), {}) as Dictionary).get("fitted", -1))
				if options.size() != 2 or int(options[1]["price"]) != price:
					problems.append("%s %s: %s, the server asks $%d" % [String(key).get_file(), row["id"], options, price])
	if not problems.is_empty():
		return _fail("; ".join(problems), {"prices": prices})
	return _pass("%d cars list both at the server's prices" % keys.size(), {"prices": prices})


func _check_garage() -> Dictionary:
	var view: Object = Engine.get_meta(&"hood_rp_car_garage") if Engine.has_meta(&"hood_rp_car_garage") else null
	if view == null:
		return _fail("views/car_garage.gd is not loaded")
	var rows: Array = []
	for id: String in ["accel", "speed", "steer", "brakes", "tyres"]:
		rows.append({"id": id, "label": id.to_upper(), "tiers": []})
	for id: String in GADGETS:
		rows.append({"id": id, "label": "REMOTE LOCKS" if id == "remote" else "TRACKER", "tiers": [{"id": "fitted",
			"label": "FITTED", "price": 1500, "pay": 150, "why": "", "parts": [{"name": "Just Screws", "count": 2}]}]})
	view.call(&"preview", {"ok": true, "reason": "", "level": 2, "car": {"key": "selftest", "name": "Tester's Sedan",
		"mine": false}, "rows": rows, "shelf": []}, {})
	await _wait_for(_is_open.bind(GARAGE_WINDOW), 3.0)
	await _wait(0.8)
	var w: Node = UIManager.find_window(GARAGE_WINDOW)
	var data := {}
	var bad := _not_shown(w, ["Row_accel", "Row_speed", "Row_steer", "Row_brakes", "Row_tyres", "Row_remote", "Row_tracker",
		"Shelf", "Close"], data)
	var button: Node = w.find_child("Row_tracker", true, false) if w != null else null
	if button is BaseButton:
		(button as BaseButton).pressed.emit()
		await _wait(0.3)
		bad.append_array(_not_shown(w, ["RowTitle", "Tier_fitted", "Back"], data))
	view.call(&"preview", {}, {})
	await _wait_for(func() -> bool: return not _is_open(GARAGE_WINDOW), 3.0)
	if not bad.is_empty():
		return _fail("; ".join(bad), data)
	return _pass("seven rows, SHELF and CLOSE, and the one step of TRACKER are on screen", data)


func _check_chop() -> Dictionary:
	var view: Object = Engine.get_meta(&"hood_rp_chop_shop") if Engine.has_meta(&"hood_rp_chop_shop") else null
	if view == null or not net.feature_on("chop_shop"):
		return _skip("the chop shop is off on this server")
	var data := {}
	var bad: Array[String] = []
	for why: String in ["", "No tracker on it."]:
		view.call(&"preview", {"ok": true, "reason": "", "car": {"key": "selftest", "name": "Tester's Sedan", "how": "",
			"player_car": true}, "stock": [], "strip": {"why": "", "parts": [{"name": "Sheet Metal", "count": 3}]},
			"dispose": {"why": "", "pay": 100}, "tune": {"why": "", "price": 750, "minutes": 10.0, "tier": 2, "parts": []},
			"untrack": {"why": why, "seconds": 12}})
		await _wait_for(_is_open.bind(CHOP_WINDOW), 3.0)
		await _wait(0.8)
		var w: Node = UIManager.find_window(CHOP_WINDOW)
		bad.append_array(_not_shown(w, ["Strip", "Dispose", "Tune", "Untrack", "UntrackLine", "Shelf", "Close"], data))
		var button: Node = w.find_child("Untrack", true, false) if w != null else null
		if not button is BaseButton or (button as BaseButton).disabled != (why != ""):
			bad.append("CUT TRACKER is %s with '%s'" % ["not greyed" if why != "" else "greyed", why])
	view.call(&"preview", {})
	await _wait_for(func() -> bool: return not _is_open(CHOP_WINDOW), 3.0)
	if not bad.is_empty():
		return _fail("; ".join(bad), data)
	return _pass("CUT TRACKER is on screen, greyed without a tracker", data)


func _check_app(part: Object) -> Dictionary:
	if not net.feature_on("vehicles"):
		return _skip("the vehicles feature is off on this server")
	var vehicles: Object = Engine.get_meta(&"hood_rp_vehicles") if Engine.has_meta(&"hood_rp_vehicles") else null
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	if vehicles == null or layout == null or phone == null:
		return _fail("no Vehicles app, phone layout or built phone")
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
		var tracks: Dictionary = part.get(&"_tracks")
		var fake := state.duplicate()
		fake.merge({"on": true, "notices": [], "officer": false, "gadget_news": true, "cars": [
			_made_up("tv_test_a", {"remote": true, "tracker": true, "lost": false}),
			_made_up("tv_test_b", {"remote": false, "tracker": false, "lost": true}),
			_made_up("tv_test_c", {"remote": false, "tracker": false, "lost": false})]}, true)
		vehicles.set(&"_ask_left", 1000.0)
		for screen: Array in [["home", "", [hood.t("New at Car Pimp"), hood.t("Remote locks and trackers")], []],
				["car", "tv_test_a", [hood.t("Tracker"), hood.t("Show on map"), hood.t("Live in %s") % "Midtown"], []],
				["car", "tv_test_b", [hood.t("Signal lost"), hood.t("Car Pimp fits a new one")], [hood.t("Show on map")]],
				["car", "tv_test_c", [], [hood.t("Show on map"), hood.t("Signal lost")]],
				["gadgets", "", [hood.t("Remote locks"), hood.t("Where to get them")], []]]:
			part.call(&"set_tracks", {"tv_test_a": {"at": [1.0, 0.0, 1.0], "area": "Midtown", "name": "Sedan", "mine": true}})
			vehicles.set(&"_mode", screen[0])
			vehicles.set(&"_node", screen[1])
			vehicles.set(&"_state", fake)
			vehicles.call(&"_refresh")
			await _frames()
			for text: String in screen[2]:
				_want_shown(phone as Node, text, problems, data)
			for text: String in screen[3]:
				var none: Array[String] = []
				_want_shown(phone as Node, text, none, {})
				if none.is_empty():
					problems.append("'%s' shows on %s" % [text, screen[1]])
		part.set(&"_tracks", tracks)
		_pins().call(&"set_tracks", tracks, 200.0)
		vehicles.set(&"_state", state)
		vehicles.set(&"_ask_left", 0.0)
		vehicles.call(&"_go", "home", "")
	phone.call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("Show on map, Signal lost and what changed are on the phone, only where they belong", data)


func _made_up(node_name: String, gadgets: Dictionary) -> Dictionary:
	return {"node": node_name, "name": "Sedan", "state": "out", "status": "out", "left": 0, "due": false, "fee": 0,
		"where": "", "plate": "ABC 123", "upgrades": [], "place": "Midtown", "driven": false, "gadgets": gadgets}


func _check_pins() -> Dictionary:
	var pins := _pins()
	if pins == null:
		return _fail("parts/car_pins.gd is not loaded")
	var problems: Array[String] = []
	var places: Dictionary = pins.get(&"_places")
	var tracks: Dictionary = pins.get(&"_tracks")
	var far := Vector3(30, 0, -200)
	pins.call(&"set_places", {"tv_gone": {"live": false, "at": [1.0, 0.0, 1.0], "name": "Sedan", "keep": true}})
	pins.call(&"set_tracks", {"tv_gone": {"at": far, "area": "", "name": "Sedan", "mine": true}}, 200.0)
	var mark := _pin("tv_gone")
	if mark.is_empty() or not (mark["world"] as Vector3).is_equal_approx(far) or not is_instance_valid(mark["node"]):
		problems.append("a tracked car is not pinned where it is now: %s" % [mark])
	pins.call(&"set_tracks", {}, 200.0)
	if not (_pin("tv_gone").get("world", Vector3.INF) as Vector3).is_equal_approx(Vector3(1, 0, 1)):
		problems.append("without the signal the pin is not back where the car was left")
	pins.call(&"set_places", {"tv_gone": {"live": false, "off": true}})
	if not _pin("tv_gone").is_empty():
		problems.append("a car without a tracker is pinned while somebody drives it")
	pins.set(&"_places", places)
	pins.call(&"set_tracks", tracks, 200.0)
	if not problems.is_empty():
		return _fail("; ".join(problems))
	return _pass("the tracker's place is pinned, and only that of a car with one")


func _check_slice() -> Dictionary:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	var slices: Variant = (menu as Object).get(&"_slice_reg") if menu is Object else null
	if not slices is Dictionary:
		return _fail("views/interact.gd is not loaded")
	for id: String in SLICES:
		if not (slices as Dictionary).has(id):
			return _fail("no %s slice on the Quick menu" % id)
	var part := _part()
	var near: Dictionary = part.get(&"_near")
	if not near.is_empty():
		return _skip("a car with remote locks is near the tester")
	var none := _ring()
	part.set(&"_near", {"node": "x", "name": "Sedan", "locked": false})
	var open := _ring()
	part.set(&"_near", {"node": "x", "name": "Sedan", "locked": true})
	var locked := _ring()
	part.set(&"_near", {})
	var data := {"none": none, "open": open, "locked": locked}
	if none.has("car_lock") or none.has("car_unlock") or not open.has("car_lock") or open.has("car_unlock") \
			or locked.has("car_lock") or not locked.has("car_unlock"):
		return _fail("LOCK CAR and UNLOCK CAR do not follow the car's doors", data)
	return _pass("LOCK CAR for an open car, UNLOCK CAR for a locked one, neither without", data)


# ------------------------------------------------------------------ helpers

func _ring() -> Array:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	var out: Array = []
	if menu is Object:
		for depth: int in [0, 1]:
			out.append_array((menu as Object).call(&"ring_ids", "top", depth))
	return out


func _perf_ids(key: String) -> Array:
	var out: Array = []
	for category: Dictionary in CarModCatalog.categories_for(key):
		if String(category["id"]) == "performance":
			for row: Dictionary in category["slots"]:
				out.append(String(row["id"]))
	return out


func _pins() -> Object:
	return Engine.get_meta(&"hood_rp_car_pins") if Engine.has_meta(&"hood_rp_car_pins") else null


func _is_open(id: StringName) -> bool:
	var w: Variant = UIManager.find_window(id)
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


## Which of these controls of a window are not there, hidden, without a size or not whole on the screen.
func _not_shown(w: Node, ids: Array, data: Dictionary) -> Array[String]:
	var bad: Array[String] = []
	for id: String in ids:
		var c: Control = w.find_child(id, true, false) as Control if w != null else null
		if c == null:
			bad.append("no %s" % id)
			continue
		data[id] = str(c.get_global_rect())
		if not c.is_visible_in_tree() or c.size.x < 1.0 or c.size.y < 1.0 \
				or not get_viewport().get_visible_rect().encloses(c.get_global_rect()):
			bad.append("%s is not whole on the screen at %s" % [id, data[id]])
	return bad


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
