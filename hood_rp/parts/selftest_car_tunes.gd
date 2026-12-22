extends Node
## Tester checks for car tunes (J45, J46: parts/car_tunes.gd, server modules/car_tunes.gd), run by parts/selftest.gd.
## MIT, by Rekington. Docs: docs/car_tunes.md. Same shape as parts/selftest_plates.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## cartune_saved and cartune_timed need a car of our own on the server: feature `car_keys` and rp_admin/plates_test.json,
## as the plate checks (run_tester.py writes it).
##
## Checks (CHECKS, normal mode; all skip while `car_tunes` is off):
##   cartune_rows      every car of the game has ACCELERATION, TOP SPEED, STEERING, BRAKES and TYRES on Car Pimp's
##                     performance list, ours once each with DEFAULT and three tiers, at the server's prices (the self
##                     service ones while car_garage is on) and figures.
##   cartune_cut_once  a real car of this world: its top speed and pull are the game's own less the server's cut, and
##                     stay the same after the tune is written ten more times.
##   cartune_tiers     the same car, on this side only, with Race brakes and tyres: brake_force, wheel_grip, the slide
##                     grips and the wheels themselves change by the tier; Race top speed is at least the car's pace
##                     without our cut; with the parts off again every figure is back where it was.
##   cartune_saved     on the server our test car is tuned, saved as the save file does, wiped and restored: the same
##                     parts and figures come back, at the right price.
##   cartune_timed     on the server a timed Race tune lifts that car, has time left, leaves what the owner bought
##                     alone, and the owner's figures are back when it ends.
##   cartune_window    Car Pimp's real window on a real car: the BRAKES and TYRES rows are drawn, with a size and whole on
##                     the screen, and picking Race brakes puts their price in the basket. Nothing is bought.
##   cartune_dealer    the car dealer's top speeds are the game's own less the cut.
##   cartune_cuts      the server's cuts on scratch settings: Basic Car, Mail Van and Hatchback 10%, the rest 20%, a
##                     server's own numbers win.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["cartune_rows", "cartune_cut_once", "cartune_tiers", "cartune_saved", "cartune_timed",
	"cartune_window", "cartune_dealer", "cartune_cuts"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "car_tunes"
const PART := &"hood_rp_car_tunes"
const WINDOW := &"car_customize"
const PERF_IDS := ["accel", "speed", "steer", "brakes", "tyres"]
const WAIT := 10.0
const GAP := 0.6

var hood
var net: Node
var _on := false
var _tests: Array = []       # every plates_test
var _answers: Array = []     # every car_tunes_test
var _server := {}            # the server's answer, shared by cartune_saved and cartune_timed


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("plates_test", func(d: Variant) -> void:
		if d is Dictionary:
			_tests.append((d as Dictionary).duplicate(true)))
	net.on("car_tunes_test", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on(FEATURE):
		return _skip("the car_tunes feature is off on this server")
	if _part() == null:
		return _fail("parts/car_tunes.gd is not loaded")
	match check:
		"cartune_rows":
			return _check_rows()
		"cartune_cut_once":
			return await _check_cut_once()
		"cartune_tiers":
			return await _check_tiers()
		"cartune_saved":
			return await _check_saved()
		"cartune_timed":
			return await _check_timed()
		"cartune_window":
			return await _check_window()
		"cartune_dealer":
			return await _check_dealer()
		"cartune_cuts":
			return await _check_cuts()
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ checks

func _check_cuts() -> Dictionary:
	if not net.feature_on("car_keys"):
		return _skip("the server's test answer needs the car_keys feature")
	var from := _answers.size()
	net.request("car_tunes", {"op": "cuts"})
	await _wait_for(func() -> bool: return _answers.size() > from, WAIT)
	if _answers.size() <= from:
		return _fail("no car_tunes_test within %.0f s" % WAIT)
	var got: Dictionary = _answers.back()
	if not bool(got.get("ok", false)):
		return _fail("the cuts are wrong: %s" % [got.get("problems", [])], got)
	return _pass("three slow cars 10%, the others 20%, a server's own numbers win", got)


func _check_rows() -> Dictionary:
	var part: Node = _part()
	var shared: Variant = net.shared("car_tunes", {})
	var sold: Dictionary = (shared as Dictionary).get("slots", {}) if shared is Dictionary else {}
	if sold.is_empty():
		return _fail("the server shared no car_tunes table")
	var problems: Array[String] = []
	var keys: Array = CarModCatalog.MODELS.keys()
	keys.append_array(part.PLAIN_MODELS)
	for key: Variant in keys:
		var ids: Array = []
		var rows: Array = []
		for category: Dictionary in CarModCatalog.categories_for(String(key)):
			if String(category["id"]) == "performance":
				rows = category["slots"]
		for row: Dictionary in rows:
			ids.append(String(row["id"]))
			if not sold.has(row["id"]):
				continue
			var here: Array = []
			for option: Dictionary in (row["options"] as Array).slice(1):
				here.append([option["id"], option["price"], option["mult"]])
			var want: Array = []
			for tier: Array in sold[row["id"]]:
				want.append([tier[0], _price(String(row["id"]), String(tier[0]), int(tier[1])), tier[2]])
			if str(here) != str(want) or (row["options"] as Array).size() != 4:
				problems.append("%s %s: here %s, server %s" % [String(key).get_file(), row["id"], here, want])
		if ids.filter(func(id: String) -> bool: return id != "remote" and id != "tracker") != PERF_IDS:   # car_gadgets
			problems.append("%s lists %s" % [String(key).get_file(), ids])
	var data := {"server": shared, "models": keys.size()}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("%d cars list BRAKES and TYRES beside the game's three, at the server's prices" % keys.size(), data)


func _check_cut_once() -> Dictionary:
	var car := await _world_car()
	if car == null:
		return _skip("no car near enough to exist here")
	var part: Node = _part()
	part._look_at(car)
	var first := _figures(car)
	for i: int in 10:
		car.call(&"mods").call(&"apply_owned")
		part._apply(car)
	var again := _figures(car)
	var fitted: Dictionary = CarModCatalog.decode(String(car.get(&"net_mods")))
	var cut := float(part.cut_of(car))
	var data := {"car": String(car.name), "scene": car.scene_file_path, "cut": cut, "first": first, "again": again,
		"max_speed": car.get(&"max_speed"), "top_speed": car.call(&"_top_speed"), "pull": car.call(&"_accel_rate", false)}
	if not _same(first, again):
		return _fail("writing the tune again changed the car", data)
	if not is_equal_approx(float(first["speed"]), CarModCatalog.multiplier(fitted, "speed") * (1.0 - cut)) \
			or not is_equal_approx(float(first["accel"]), CarModCatalog.multiplier(fitted, "accel") * (1.0 - cut)):
		return _fail("the car's multipliers are not the game's less the cut", data)
	if cut <= 0.0:
		return _skip("no cut set for this car on this server", data)
	return _pass("%s loses %d%% once: %.1f m/s at the top" % [car.scene_file_path.get_file().get_basename(),
		roundi(cut * 100.0), float(data["top_speed"])], data)


func _check_tiers() -> Dictionary:
	var car := await _world_car()
	if car == null:
		return _skip("no car near enough to exist here")
	var part: Node = _part()
	var own := String(car.get(&"net_mods"))
	# no await from here to the end: the car's own state is back before the next frame
	car.set(&"net_mods", "")
	part._look_at(car)
	var stock := _figures(car)
	car.set(&"net_mods", CarModCatalog.encode({"brakes": "race", "tyres": "race", "speed": "race"}))
	var race := _figures(car)
	car.set(&"net_mods", CarModCatalog.encode({"brakes": "street"}))
	var street := _figures(car)
	car.set(&"net_mods", "")
	var back := _figures(car)
	car.set(&"net_mods", own)
	var data := {"car": String(car.name), "scene": car.scene_file_path, "stock": stock, "race": race, "street": street,
		"back": back}
	var brakes := float(part.SLOTS[0]["tiers"][2]["mult"])
	var tyres := float(part.SLOTS[1]["tiers"][2]["mult"])
	var problems: Array[String] = []
	if not is_equal_approx(float(race["brake"]), float(stock["brake"]) * brakes):
		problems.append("Race brakes did not change brake_force")
	if not is_equal_approx(float(street["brake"]), float(stock["brake"]) * float(part.SLOTS[0]["tiers"][0]["mult"])):
		problems.append("Street brakes did not change brake_force")
	if not is_equal_approx(float(race["grip"]), float(stock["grip"]) * tyres) \
			or not is_equal_approx(float(race["slide"]), float(stock["slide"]) * tyres):
		problems.append("Race tyres did not change the grips")
	if float(stock["wheel"]) <= 0.0 or not is_equal_approx(float(race["wheel"]), float(race["grip"])):
		problems.append("the front wheel did not get the new grip")
	if float(race["speed"]) < 0.999:
		problems.append("Race top speed stays under the car's pace without our cut (x%.3f)" % float(race["speed"]))
	if not _same(stock, back):
		problems.append("with the parts off the car is not back at its own figures")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("Race: brakes %.1f to %.1f, grip %.1f to %.1f, top speed x%.2f; all back after" % [float(stock["brake"]),
		float(race["brake"]), float(stock["grip"]), float(race["grip"]), float(race["speed"])], data)


func _check_saved() -> Dictionary:
	var got := await _server_test()
	if not bool(got.get("ok", false)):
		return _need(got)
	var stock: Dictionary = got["stock"]
	var tuned: Dictionary = got["tuned"]
	var problems: Array[String] = []
	if not _same(stock, got["again"]):
		problems.append("the cut adds up on the server")
	var price := _price("speed", "race", 9000) + _price("brakes", "race", 6000) + _price("tyres", "sport", 2500)
	if int(got.get("price", 0)) != price:
		problems.append("the server asks %s for Race speed, Race brakes and Sport tyres, not %d" % [got.get("price"), price])
	if not is_equal_approx(float(tuned["brake"]), float(stock["brake"]) * 1.6) \
			or not is_equal_approx(float(tuned["grip"]), float(stock["grip"]) * 1.3):
		problems.append("the tiers do not change the car on the server")
	if not _same(stock, got["wiped"]):
		problems.append("the wiped car is not stock")
	if not _same(tuned, got["restored"]) or got["saved"] != got["restored_mods"] \
			or String((got["saved"] as Dictionary).get("brakes", "")) != "race" \
			or String((got["saved"] as Dictionary).get("tyres", "")) != "sport":
		problems.append("the saved tune did not come back")
	if not problems.is_empty():
		return _fail("; ".join(problems), got)
	return _pass("brakes, tyres and top speed saved with the car and restored, $%d in all" % price, got)


func _check_timed() -> Dictionary:
	var got := await _server_test()
	if not bool(got.get("ok", false)):
		return _need(got)
	var before: Dictionary = got["before_timed"]
	var timed: Dictionary = got["timed"]
	var problems: Array[String] = []
	if not bool(got.get("timed_set", false)) or float(got.get("timed_left", 0.0)) < 50.0:
		problems.append("the timed tune was not set")
	for stat: String in ["speed", "accel", "steer", "brake", "grip"]:
		if float(timed[stat]) <= float(before[stat]):
			problems.append("%s did not go up" % stat)
	if not bool(got.get("timed_kept_owner", false)):
		problems.append("it changed what the owner bought")
	if not bool(got.get("timed_end", false)) or float(got.get("after_left", 1.0)) > 0.0 or not _same(before, got["after_timed"]):
		problems.append("the owner's tune is not back after it")
	if not problems.is_empty():
		return _fail("; ".join(problems), got)
	return _pass("a timed Race tune lifts the car and leaves the owner's Street top speed as it was", got)


func _check_window() -> Dictionary:
	var w: Node = UIManager.find_window(WINDOW)
	if w == null:
		return _fail("the game has no window %s" % WINDOW)
	var car := await _world_car()
	if car == null:
		return _skip("no car near enough to exist here")
	if bool(w.get(&"is_open")):
		return _skip("Car Pimp is already open")
	w.set(&"_car", car)
	UIManager.open(WINDOW)
	w.set_process(false)   # it would close at once: nobody drives this car
	w.call(&"select_category", "performance")
	await _wait(0.8)
	var data := {"car": car.scene_file_path}
	var bad := "" if bool(w.get(&"is_open")) else "the window did not stay open"
	for row: String in ["Slot_accel", "Slot_speed", "Slot_steer", "Slot_brakes", "Slot_tyres"]:
		if bad == "":
			bad = _shown(w, row, data)
	if bad == "":
		w.call(&"reset")
		var from := int(w.call(&"basket_total"))
		w.call(&"pick", "brakes", "race" if CarModCatalog.chosen(w.call(&"selection"), "brakes") != "race" else "street")
		data["basket"] = w.call(&"basket_lines")
		data["total"] = w.call(&"basket_total")
		if from != 0 or not [_price("brakes", "race", 6000), _price("brakes", "street", 1200)].has(int(data["total"])):
			bad = "picking brakes puts $%s in the basket" % str(data["total"])
	if is_instance_valid(w) and bool(w.get(&"is_open")):
		w.call(&"close")
	await _wait(0.6)
	if bad != "":
		return _fail(bad, data)
	return _pass("five performance rows on the screen, brakes priced in the basket", data)


func _check_dealer() -> Dictionary:
	var part: Node = _part()
	await _wait(3.0)   # the part looks at one dealer car every quarter of a second
	var data := {}
	var bad: Array[String] = []
	for id: StringName in CarDealerCatalog.ids():
		var stats: Dictionary = CarDealerCatalog.stats(id)
		var stock := int(stats.get(part.STOCK_KMH, 0))
		var want := roundi(float(stock) * (1.0 - float(part.cut_for(String(CarDealerCatalog.row(id)["scene"])))))
		data[String(id)] = {"stock_kmh": stock, "shown_kmh": stats.get("top_kmh"), "want": want}
		if stock <= 0 or int(stats.get("top_kmh", 0)) != want:
			bad.append(String(id))
	if not bad.is_empty():
		return _fail("the dealer shows the wrong top speed for %s" % ", ".join(bad), data)
	return _pass("%d dealer cars show their cut top speed" % data.size(), data)


# ------------------------------------------------------------------ helpers

func _part() -> Node:
	var part: Variant = Engine.get_meta(PART) if Engine.has_meta(PART) else null
	return part as Node if is_instance_valid(part) else null


## What Car Pimp's own window asks for a tier: the server's self service price (views/car_garage.gd), or the tier's own
## price (`base`) while car_garage is off.
func _price(slot: String, tier: String, base: int) -> int:
	var garage: Variant = net.shared("car_garage", {}) if net.feature_on("car_garage") else {}
	var prices: Variant = (garage as Dictionary).get("prices") if garage is Dictionary else null
	var own: Variant = (prices as Dictionary).get(slot) if prices is Dictionary else null
	return int((own as Dictionary).get(tier, base)) if own is Dictionary else base


## A car of this world, not NPC traffic and not a wreck, or null.
func _world_car() -> Node:
	var end := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while Time.get_ticks_msec() < end:
		for car: Node in get_tree().get_nodes_in_group(&"vehicle"):
			if bool(_part()._is_car(car)) and not bool(car.get(&"net_wrecked")) and not bool(car.call(&"is_ambient_traffic")):
				return car
		await _wait(0.5)
	return null


func _figures(car: Node) -> Dictionary:
	var wheel := 0.0
	for row: Dictionary in car.get(&"_wheels"):
		if bool(row.get("steer", false)) and is_instance_valid(row.get("node")):
			wheel = float((row["node"] as VehicleWheel3D).wheel_friction_slip)
	return {"speed": float(car.get(&"mod_top_speed")), "accel": float(car.get(&"mod_accel")),
		"steer": float(car.get(&"mod_steer")), "brake": float(car.get(&"brake_force")), "grip": float(car.get(&"wheel_grip")),
		"slide": float(car.get(&"drift_handbrake_grip")), "wheel": wheel}


func _same(a: Dictionary, b: Dictionary) -> bool:
	for key: Variant in a:
		if absf(float(a[key]) - float(b.get(key, -1.0))) > 0.001:
			return false
	return true


## Our test car on the server (plates test_car), tuned, saved, restored and timed there; asked once per run.
func _server_test() -> Dictionary:
	if bool(_server.get("ok", false)):
		return _server
	if not net.feature_on("car_keys"):
		return {"skip": "the test car needs the car_keys feature"}
	var from := _tests.size()
	net.request("plates", {"op": "test_car"})
	await _wait_for(func() -> bool: return _tests.size() > from, WAIT)
	var car: Dictionary = _tests.back() if _tests.size() > from else {}
	if not bool(car.get("ok", false)):
		return {"reason": "no test car: %s" % car.get("reason", "no answer")}
	from = _answers.size()
	net.request("car_tunes", {"op": "test", "node": car["node"]})
	await _wait_for(func() -> bool: return _answers.size() > from, WAIT)
	_server = _answers.back() if _answers.size() > from else {"reason": "no car_tunes_test within %.0f s" % WAIT}
	await _wait(GAP)
	net.request("plates", {"op": "test_done"})
	await _wait(GAP)
	return _server


func _need(got: Dictionary) -> Dictionary:
	if got.has("skip"):
		return _skip(String(got["skip"]))
	return _fail("the server could not test: %s" % got.get("reason", "?"), got)


## "" when the control is really drawn: it and its parents up to the window visible, not faded out, with a size, and
## whole on the screen.
func _shown(w: Node, node_name: String, data: Dictionary) -> String:
	var control: Control = w.find_child(node_name, true, false) as Control
	if control == null:
		return "%s is not there" % node_name
	data[node_name] = str(control.get_global_rect())
	var n: Node = control
	while n != null:
		if n is CanvasItem and (not (n as CanvasItem).visible or (n as CanvasItem).modulate.a < 0.05):
			return "%s: %s is hidden" % [node_name, n.name]
		if n is Control and ((n as Control).size.x < 1.0 or (n as Control).size.y < 1.0):
			return "%s: %s has no size" % [node_name, n.name]
		if n == w:
			break
		n = n.get_parent()
	if not get_viewport().get_visible_rect().encloses(control.get_global_rect()):
		return "%s is not whole on the screen at %s" % [node_name, data[node_name]]
	return ""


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
