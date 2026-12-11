extends Node
## Tester checks for car keys and licence plates (views/plates.gd, server modules/plates.gd), run by
## parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Design: docs/research/car_keys_plates.md. Same shape as
## parts/selftest_calls.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). The server needs feature `car_keys` on (and `police` for plate_lookup_officer), and for the checks
## that need a car of our own rp_admin/plates_test.json naming the tester's account:
##   {"account": "test:hood-rp-tester"}
## The server then answers `plates` {op: "test_car"} with a Basic Car of ours 5 m ahead, plated at once, and
## {op: "test_done"} (or leaving) removes it and its plate again.
##
## Checks (CHECKS):
##   plate_lookup_refused_civilian  (normal mode) running plate QQQ 000 is refused with code not_police (off_duty is
##                                  also a pass: the account is police but not on duty). Needs no car.
##   plate_assigned                 (normal mode) our test car gets a plate "ABC 123" (3 letters, 3 or 4 digits), the
##                                  shared `plates` table shows it on that car (what the look prompt reads), and
##                                  car_keys_state lists the car as ours, so we hold its key.
##   plate_lookup_officer           (officer mode) on duty, running our test car's plate answers found, kind private,
##                                  the owner is our character name; QQQ 000 answers found false. Off duty again.
##   plate_world_car                (normal mode) a PARKED car placed in the map (the game's own street parking, not
##                                  under props_root: what v0.2.104 missed) has a plate in the server state (`plates`
##                                  {op: "test_world_car"}: the nearest map-placed car anywhere, never a spawned one),
##                                  seen "parked", with a model and an owner; that car exists here under the same key
##                                  (its path from the world root), views/plates.gd works out that same key for it
##                                  (what the look prompt uses), and the shared `plates` table shows the plate on it.
##   plate_world_lookup_officer     (officer mode) on duty, running that parked car's plate answers found, kind world,
##                                  the same model and owner. Off duty again.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["plate_lookup_refused_civilian", "plate_assigned", "plate_lookup_officer", "plate_world_car",
	"plate_world_lookup_officer"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "car_keys"
const UNKNOWN_PLATE := "QQQ 000"      # Q is never used in a plate (modules/plates.gd LETTERS)
const PLATE_PATTERN := "^[A-Z]{3} [0-9]{3,4}$"
const GAP := 0.5                      # between two requests of one op (the server takes one per 400 ms)

var hood
var net: Node
var _on := false
var _results: Array = []      # every plates_result, in order
var _tests: Array = []        # every plates_test, in order
var _keys_states: Array = []  # every car_keys_state, in order
var _police_states: Array = []   # every police_state, in order


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("plates_result", func(d: Variant) -> void:
			if d is Dictionary:
				_results.append((d as Dictionary).duplicate(true)))
		net.on("plates_test", func(d: Variant) -> void:
			if d is Dictionary:
				_tests.append((d as Dictionary).duplicate(true)))
		net.on("car_keys_state", func(d: Variant) -> void:
			if d is Dictionary:
				_keys_states.append((d as Dictionary).duplicate(true)))
		net.on("police_state", func(d: Variant) -> void:
			if d is Dictionary:
				_police_states.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"plate_lookup_refused_civilian":
			return await _check_refused()
		"plate_assigned":
			return await _check_assigned()
		"plate_lookup_officer":
			return await _check_officer()
		"plate_world_car":
			return await _check_world_car()
		"plate_world_lookup_officer":
			return await _check_world_officer()
	return _fail("no plates check named " + check)


# ------------------------------------------------------------------ checks

func _check_refused() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	var got := await _lookup(UNKNOWN_PLATE)
	var data := {"answer": got}
	if got.is_empty():
		return _fail("no plates_result within 10 s", data)
	if bool(got.get("ok", false)):
		return _fail("running a plate as a civilian was answered ok (found %s)" % str(got.get("found", false)), data)
	var code := String(got.get("code", ""))
	if code == "not_police":
		return _pass("refused: %s" % got.get("reason", ""), data)
	if code == "off_duty":
		return _pass("refused as police off duty (this account is on the roster): %s" % got.get("reason", ""), data)
	return _fail("refused with code %s, expected not_police: %s" % [code, got.get("reason", "")], data)


func _check_assigned() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	var car := await _test_car()
	var data := {"test_car": car}
	if not bool(car.get("ok", false)):
		return _fail("no test car: %s (rp_admin/plates_test.json must name this account)" % car.get("reason", "no answer"),
			data)
	var node := String(car.get("node", ""))
	var plate := String(car.get("plate", ""))
	var problems: Array[String] = []
	var re := RegEx.new()
	re.compile(PLATE_PATTERN)
	if re.search(plate) == null:
		problems.append("plate %s is not like ABC 123" % plate)
	var view: Object = Engine.get_meta(&"hood_rp_plates") if Engine.has_meta(&"hood_rp_plates") else null
	if view == null:
		problems.append("views/plates.gd is not loaded")
	else:
		var shown := await _wait_for(func() -> bool: return String(view.call(&"plate_of_node", node)) == plate, 10.0)
		data["shared_plate"] = String(view.call(&"plate_of_node", node))
		if not shown:
			problems.append("the shared plates table never showed %s on %s (got %s)" % [plate, node, data["shared_plate"]])
	var from := _keys_states.size()
	net.request("car_keys", {"op": "state"})
	var ours := func() -> bool:
		for i in range(from, _keys_states.size()):
			var cars: Variant = (_keys_states[i] as Dictionary).get("cars", {})
			if cars is Dictionary and (cars as Dictionary).get(node) is Dictionary \
					and String(((cars as Dictionary)[node] as Dictionary).get("plate", "")) == plate:
				return true
		return false
	var listed := await _wait_for(ours, 3.0)
	for _retry in 3:
		if listed:
			break
		net.request("car_keys", {"op": "state"})   # the server takes one state per peer per gap; ask again
		listed = await _wait_for(ours, 3.0)
	if not listed:
		problems.append("car_keys_state never listed %s with plate %s as ours" % [node, plate])
	elif view != null and not bool(view.call(&"holds_key", node)):
		problems.append("views/plates.gd does not count %s as a car we hold a key to" % node)
	data["done"] = await _test_done()
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("%s has plate %s, shared and ours" % [node, plate], data)


func _check_officer() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	if not net.feature_on("police"):
		return _fail("police is off on the server")
	var car := await _test_car()
	var data := {"test_car": car}
	if not bool(car.get("ok", false)):
		return _fail("no test car: %s (rp_admin/plates_test.json must name this account)" % car.get("reason", "no answer"),
			data)
	var plate := String(car.get("plate", ""))
	var from := _police_states.size()
	await _wait(GAP)   # the server takes one duty request per 400 ms; the check before may have just gone off duty
	net.request("police", {"op": "duty", "on": true})
	var duty_seen := func() -> bool:
		for i in range(from, _police_states.size()):
			if bool((_police_states[i] as Dictionary).get("on_duty", false)):
				return true
		return false
	var on_duty := await _wait_for(duty_seen, 3.0)
	for _retry in 3:   # a dropped request: ask again
		if on_duty:
			break
		net.request("police", {"op": "duty", "on": true})
		on_duty = await _wait_for(duty_seen, 3.0)
	var problems: Array[String] = []
	if not on_duty:
		problems.append("never went on duty (is the account police? run_tester.py --officer)")
	else:
		await _wait(GAP)
		var got := await _lookup(plate)
		data["lookup"] = got
		var record: Dictionary = got.get("record", {}) if got.get("record") is Dictionary else {}
		var me := _my_name()
		if got.is_empty():
			problems.append("no plates_result for %s within 10 s" % plate)
		elif not bool(got.get("ok", false)) or not bool(got.get("found", false)):
			problems.append("%s: ok %s, found %s, code %s: %s" % [plate, got.get("ok"), got.get("found"), got.get("code", ""),
				got.get("reason", "")])
		elif String(record.get("kind", "")) != "private":
			problems.append("%s is kind %s, expected private" % [plate, record.get("kind", "")])
		elif me != "" and String(record.get("owner", "")) != me:
			problems.append("%s is registered to %s, expected our character %s" % [plate, record.get("owner", ""), me])
		elif record.has("account"):
			problems.append("the record carries the owner's account (only the legal name may go to officers)")
		await _wait(GAP)
		var none := await _lookup(UNKNOWN_PLATE)
		data["unknown"] = none
		if not bool(none.get("ok", false)) or bool(none.get("found", true)):
			problems.append("%s answered ok %s, found %s; expected ok, not found" % [UNKNOWN_PLATE, none.get("ok"),
				none.get("found")])
	net.request("police", {"op": "duty", "on": false})
	data["done"] = await _test_done()
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("on duty, %s is registered to %s; %s has no record" % [plate,
		String(((data["lookup"] as Dictionary).get("record", {}) as Dictionary).get("owner", "")), UNKNOWN_PLATE], data)


func _check_world_car() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	var car := await _test_car("test_world_car")
	var data := {"world_car": car}
	if not bool(car.get("ok", false)):
		data["done"] = await _test_done()
		return _fail("no parked map car with a plate: %s" % car.get("reason", "no answer"), data)
	var node := String(car.get("node", ""))
	var plate := String(car.get("plate", ""))
	var problems: Array[String] = []
	var re := RegEx.new()
	re.compile(PLATE_PATTERN)
	if re.search(plate) == null:
		problems.append("plate %s is not like ABC 123" % plate)
	if not bool(car.get("placed", false)) or String(car.get("seen", "")) != "parked":
		problems.append("the server's car %s is not a parked map car (placed %s, seen %s)" % [node, car.get("placed"),
			car.get("seen", "")])
	var here: Node = WorldRuntime.current.get_node_or_null(NodePath(node)) if WorldRuntime.current != null else null
	if here == null or not here.is_in_group(Vehicle.GROUP):
		problems.append("no car at %s in this client's world" % node)
	if String(car.get("model", "")) == "":
		problems.append("the server row has no model")
	if String(car.get("owner", "")) == "":
		problems.append("the server row has no owner")
	var view: Object = Engine.get_meta(&"hood_rp_plates") if Engine.has_meta(&"hood_rp_plates") else null
	if view == null:
		problems.append("views/plates.gd is not loaded")
	else:
		if here != null:
			data["client_key"] = String(view.call(&"key_of_car", here))
			if String(data["client_key"]) != node:
				problems.append("the look prompt would read key %s, the server shares %s" % [data["client_key"], node])
		var shown := await _wait_for(func() -> bool: return String(view.call(&"plate_of_node", node)) == plate, 10.0)
		data["shared_plate"] = String(view.call(&"plate_of_node", node))
		if not shown:
			problems.append("the shared plates table never showed %s on %s (got %s)" % [plate, node, data["shared_plate"]])
	data["done"] = await _test_done()
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("parked map car %s (%s, owner %s, %s m away) has plate %s, shared under the key the prompt reads" % [
		node, car.get("model", ""), car.get("owner", ""), car.get("distance", 0), plate], data)


func _check_world_officer() -> Dictionary:
	var off := _off_reason()
	if off != "":
		return _fail(off)
	if not net.feature_on("police"):
		return _fail("police is off on the server")
	var car := await _test_car("test_world_car")
	var data := {"world_car": car}
	if not bool(car.get("ok", false)):
		data["done"] = await _test_done()
		return _fail("no parked map car with a plate: %s" % car.get("reason", "no answer"), data)
	var plate := String(car.get("plate", ""))
	var problems: Array[String] = []
	if not await _go_on_duty():
		problems.append("never went on duty (is the account police? run_tester.py --officer)")
	else:
		await _wait(GAP)
		var got := await _lookup(plate)
		data["lookup"] = got
		var record: Dictionary = got.get("record", {}) if got.get("record") is Dictionary else {}
		if got.is_empty():
			problems.append("no plates_result for %s within 10 s" % plate)
		elif not bool(got.get("ok", false)) or not bool(got.get("found", false)):
			problems.append("%s: ok %s, found %s, code %s: %s" % [plate, got.get("ok"), got.get("found"), got.get("code", ""),
				got.get("reason", "")])
		elif String(record.get("kind", "")) != "world":
			problems.append("%s is kind %s, expected world" % [plate, record.get("kind", "")])
		elif String(record.get("name", "")) != String(car.get("model", "")):
			problems.append("%s model %s, the server row says %s" % [plate, record.get("name", ""), car.get("model", "")])
		elif String(record.get("owner", "")) != String(car.get("owner", "")) or String(record.get("owner", "")) == "":
			problems.append("%s owner %s, the server row says %s" % [plate, record.get("owner", ""), car.get("owner", "")])
	net.request("police", {"op": "duty", "on": false})
	data["done"] = await _test_done()
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	var rec: Dictionary = (data["lookup"] as Dictionary).get("record", {})
	return _pass("on duty, parked map car %s: %s, %s, owner %s" % [plate, rec.get("name", ""), rec.get("colour", ""),
		rec.get("owner", "")], data)


# ------------------------------------------------------------------ helpers

## Goes on duty (police app); true once a police_state says on_duty.
func _go_on_duty() -> bool:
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
	return on_duty


func _off_reason() -> String:
	if net == null or not net.active:
		return "RP is not active"
	if not net.feature_on(FEATURE):
		return "feature car_keys is off on the server (rp_admin/features.json)"
	return ""


## Runs a plate; the first plates_result after the request, or {} after 10 s.
func _lookup(plate: String) -> Dictionary:
	var from := _results.size()
	net.request("plates", {"op": "lookup", "plate": plate})
	if not await _wait_for(func() -> bool: return _results.size() > from, 10.0):
		return {}
	return _results[from]


## Asks for a test car (op test_car, or test_world_car: a world car); the plates_test answer, or {} after 10 s.
func _test_car(op: String = "test_car") -> Dictionary:
	var from := _tests.size()
	net.request("plates", {"op": op})
	if not await _wait_for(func() -> bool: return not _answer_after(from, op).is_empty(), 10.0):
		return {}
	return _answer_after(from, op)


func _test_done() -> Dictionary:
	await _wait(GAP)
	var from := _tests.size()
	net.request("plates", {"op": "test_done"})
	if not await _wait_for(func() -> bool: return not _answer_after(from, "test_done").is_empty(), 10.0):
		return {}
	return _answer_after(from, "test_done")


func _answer_after(from: int, op: String) -> Dictionary:
	for i in range(from, _tests.size()):
		if String((_tests[i] as Dictionary).get("op", "")) == op:
			return _tests[i]
	return {}


## Our character's name from the shared `names` table (characters), or "".
func _my_name() -> String:
	# Our own card (views/id_card.gd): the shared names table shows strangers a description, not the name.
	var card_view: Object = Engine.get_meta(&"hood_rp_id_card") if Engine.has_meta(&"hood_rp_id_card") else null
	if card_view != null and is_instance_valid(card_view):
		var mine: Variant = card_view.get(&"_mine")
		if mine is Dictionary and String((mine as Dictionary).get("first", "")) != "":
			return ("%s %s" % [(mine as Dictionary).get("first", ""), (mine as Dictionary).get("last", "")]).strip_edges()
	var names: Variant = net.shared("names", {})
	if not names is Dictionary:
		return ""
	return String((names as Dictionary).get(str(multiplayer.get_unique_id()), ""))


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
