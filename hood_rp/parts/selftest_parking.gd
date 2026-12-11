extends Node
## Tester checks for the public parking (client views/place_readout.gd pin, server modules/parking.gd attendant and
## modules/vehicles.gd), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Docs: docs/vehicles.md, "The parking
## attendant". Same shape as parts/selftest_services.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check().
##
## Checks (CHECKS, normal mode; each skips while the `vehicles` feature is off):
##   parking_pin            the game's map and compass list a "Public parking" place (CompassCatalog.places, the same
##                          list map_window.gd pins and the compass draws) within 10 m (flat) of the server's deck
##                          point (parking_state deck), and that point comes from the game's roof-car quest sockets on
##                          the Deck Street garage (deck_from "socket:..."), not the fallback. Through v0.2.106 both
##                          stood at (31, 25), another block.
##   parking_attendant      parking {op: "state"} is answered (parking_state) with found true: the server placed the
##                          attendant (source "floor": on the lowest floor it found under the public parking, below
##                          the top deck when there are two or more floors; source "admin": the admin's spot). A
##                          spawned attendant must be alive within 2 m of his spot; none spawned must say why.
##   parking_cars           the same answer carries the car list: cars is an array of {node, name} strings (the
##                          tester's stored cars, often none) and impounded a whole number.
##   parking_bring_refused  parking {op: "bring", node: "tv_0"} from far away is refused (parking_result ok false
##                          with a reason): cars are picked at the attendant only.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["parking_pin", "parking_attendant", "parking_cars", "parking_bring_refused"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "vehicles"
const PIN_KIND := &"hood_rp_public_parking"   # views/place_readout.gd PARKING_ID
const PIN_TITLE := "Public parking"
const GARAGE := Vector2(-75.3, 114.7)          # the Deck Street garage on HOOD 0.14.38 (vehicles.gd PUBLIC_PARKING)
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _states: Array = []    # every parking_state
var _results: Array = []   # every parking_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("parking_state", func(d: Variant) -> void:
		if d is Dictionary:
			_states.append((d as Dictionary).duplicate(true)))
	net.on("parking_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on(FEATURE):
		return _skip("the vehicles feature is off on this server")
	match check:
		"parking_pin":
			return await _check_pin()
		"parking_attendant":
			return await _check_attendant()
		"parking_cars":
			return await _check_cars()
		"parking_bring_refused":
			return await _check_bring_refused()
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ checks

func _check_pin() -> Dictionary:
	var state := await _ask_state()
	var garage := GARAGE
	var deck: Variant = state.get("deck")
	if deck is Array and (deck as Array).size() == 2:
		garage = Vector2(float(deck[0]), float(deck[1]))
		if not String(state.get("deck_from", "")).begins_with("socket:"):
			return _fail("the server's public parking point is its fallback (%.1f, %.1f), not the garage's quest sockets" %
				[garage.x, garage.y], state)
	elif not state.is_empty():
		return _fail("parking_state has no deck point", state)
	var waited := 0.0
	var seen: Array = []
	while waited < WAIT:
		seen.clear()
		for mark: Dictionary in CompassCatalog.places(get_tree()):
			if StringName(mark.get("kind", &"")) != PIN_KIND:
				continue
			var at: Vector3 = mark.get("world", Vector3.ZERO)
			seen.append({"title": String(mark.get("title", "")), "at": [at.x, at.y, at.z]})
			var flat := Vector2(at.x, at.z).distance_to(garage)
			if String(mark.get("title", "")) == PIN_TITLE and flat <= 10.0:
				return _pass("the map and compass list \"%s\" %.1f m from the Deck Street garage" % [PIN_TITLE, flat],
					{"marks": seen})
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	if seen.is_empty():
		return _fail("no public parking place on the map or compass within %.0f s" % WAIT)
	return _fail("a public parking place is listed, but not titled \"%s\" within 10 m of the garage (%.1f, %.1f)" % [
		PIN_TITLE, garage.x, garage.y], {"marks": seen, "state": state})


func _check_attendant() -> Dictionary:
	var d := await _ask_state()
	if d.is_empty():
		return _fail("no parking_state within %.0f s (server without modules/parking.gd?)" % WAIT)
	if not bool(d.get("on", false)):
		return _skip("the server says the car park is off", d)
	if not bool(d.get("found", false)):
		var why := String(d.get("why", "no reason"))
		if why.begins_with("waiting for a player"):   # the car park sleeps on the server until a player is near
			return _skip("not placed yet: %s (checked by hand at the car park)" % why, d)
		return _fail("the server placed no attendant: %s" % why, d)
	var at: Variant = _vec(d.get("attendant_at"))
	if at == null:
		return _fail("parking_state has no attendant_at", d)
	var source := String(d.get("source", ""))
	if source == "floor":
		var floors: Array = d.get("floors", []) if d.get("floors") is Array else []
		if floors.is_empty():
			return _fail("source floor but no floors listed", d)
		if floors.size() >= 2 and (at as Vector3).y >= float(floors[0]) - 1.0:
			return _fail("the attendant stands on the top deck (%.1f m), not the bottom floor" % (at as Vector3).y, d)
	elif source != "admin":
		return _fail("unknown attendant source %s" % source, d)
	if bool(d.get("spawned", false)):
		var stand: Variant = _vec(d.get("standing"))
		if not bool(d.get("alive", false)) or stand == null:
			return _fail("an attendant is spawned but not alive", d)
		var off := Vector2((stand as Vector3).x - (at as Vector3).x, (stand as Vector3).z - (at as Vector3).z).length()
		if off > 2.0:
			return _fail("the attendant stands %.1f m from his spot" % off, d)
		return _pass("attendant placed (%s) at height %.1f and standing there" % [source, (at as Vector3).y], d)
	if String(d.get("why", "")) == "":
		return _fail("no attendant spawned and no reason given", d)
	return _pass("attendant placed (%s) at height %.1f; not spawned yet: %s" % [source, (at as Vector3).y,
		String(d["why"])], d)


func _check_cars() -> Dictionary:
	var d := await _ask_state()
	if d.is_empty():
		return _fail("no parking_state within %.0f s" % WAIT)
	if not bool(d.get("on", false)):
		return _skip("the server says the car park is off", d)
	if not d.get("cars") is Array:
		return _fail("parking_state has no cars array", d)
	for row: Variant in d["cars"]:
		if not row is Dictionary or not (row as Dictionary).get("node") is String \
				or not (row as Dictionary).get("name") is String or String(row["node"]) == "":
			return _fail("a car row is not {node, name}", d)
	var pound: Variant = d.get("impounded")
	if not (pound is int or (pound is float and float(pound) == floorf(float(pound)))):
		return _fail("impounded is not a whole number", d)
	return _pass("the car list answers with %d stored car(s), %d in the pound" % [(d["cars"] as Array).size(),
		int(pound)], d)


func _check_bring_refused() -> Dictionary:
	var since := _results.size()
	net.request("parking", {"op": "bring", "node": "tv_0"})
	var waited := 0.0
	while waited < WAIT and _results.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	if _results.size() == since:
		return _fail("no parking_result within %.0f s" % WAIT)
	var d: Dictionary = _results[since]
	if bool(d.get("ok", true)):
		return _fail("a bring from far away was accepted", d)
	if String(d.get("reason", "")) == "":
		return _fail("refused without a reason", d)
	return _pass("refused away from the attendant: %s" % String(d["reason"]), d)


# ------------------------------------------------------------------ helpers

## parking {op: "state"} -> the next parking_state, or {} after WAIT seconds. Waits out the server's 400 ms gap.
func _ask_state() -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	var since := _states.size()
	net.request("parking", {"op": "state"})
	var waited := 0.0
	while waited < WAIT and _states.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	return _states[since] if _states.size() > since else {}


func _vec(v: Variant) -> Variant:
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
