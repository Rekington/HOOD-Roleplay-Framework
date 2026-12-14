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
##   parking_bottom_first   parking_state preview: the floors the next 3 cars would come out on (vehicles.gd
##                          parking_preview, nothing spawned). The garage has at least 2 levels, the first car goes
##                          on floor 1 (the bottom; skipped if the bottom is full), and the floors never go down.
##                          Before 2026-12-11 cars came out on the roof.
##   parking_attendant_ground  the attendant's spot (attendant_at, source floor) is on the lowest floor found
##                          (parking_state floors, last), within 1 m: he stands on the ground floor (G7).
##   parking_clear_of_attendant  none of the spots the next cars would come out on (preview at) is within 3.2 m (flat)
##                          of the attendant's spot on his floor (J4: a car came out on him).
##   parking_away_rules     vehicles {op: "state"} carries the away timer's minutes (away_minutes, default 5) and a
##                          notices array of {at, text, kind} (the WHILE YOU WERE AWAY rows). The timer itself, the
##                          tow on a ticket and the login notice need a second player: hand checks PARK-06 to PARK-10.
##   parking_phone_cars     the phone's Vehicles app (J3): vehicles_state cars each carry a status (out, stored,
##                          ticketed, impounded), a plate string and upgrades, an array of {slot, label} strings.
##   parking_phone_no_bring vehicles {op: "bring"} from the phone is refused (vehicles_result ok false with a reason):
##                          no remote spawn, a stored car comes out at the parking attendant only.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["parking_pin", "parking_attendant", "parking_cars", "parking_bring_refused", "parking_bottom_first",
	"parking_away_rules", "parking_attendant_ground", "parking_clear_of_attendant", "parking_phone_cars",
	"parking_phone_no_bring"]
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
var _vstates: Array = []   # every vehicles_state
var _vresults: Array = []  # every vehicles_result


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
	net.on("vehicles_state", func(d: Variant) -> void:
		if d is Dictionary:
			_vstates.append((d as Dictionary).duplicate(true)))
	net.on("vehicles_result", func(d: Variant) -> void:
		if d is Dictionary:
			_vresults.append((d as Dictionary).duplicate(true)))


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
		"parking_bottom_first":
			return await _check_bottom_first()
		"parking_away_rules":
			return await _check_away_rules()
		"parking_attendant_ground":
			return await _check_attendant_ground()
		"parking_clear_of_attendant":
			return await _check_clear_of_attendant()
		"parking_phone_cars":
			return await _check_phone_cars()
		"parking_phone_no_bring":
			return await _check_phone_no_bring()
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


func _check_attendant_ground() -> Dictionary:
	var d := await _ask_state()
	if d.is_empty():
		return _fail("no parking_state within %.0f s" % WAIT)
	if not bool(d.get("found", false)) or String(d.get("source", "")) != "floor":
		return _skip("no attendant spot found from the floors (not placed yet or an admin spot)", d)
	var at: Variant = _vec(d.get("attendant_at"))
	var floors: Array = d.get("floors", []) if d.get("floors") is Array else []
	if at == null or floors.is_empty():
		return _fail("parking_state has no attendant_at or floors", d)
	var low := float(floors[floors.size() - 1])
	if absf((at as Vector3).y - low) > 1.0:
		return _fail("the attendant stands at %.1f m, the lowest floor is at %.1f m: not on the ground floor" % [
			(at as Vector3).y, low], d)
	return _pass("the attendant stands on the ground floor (%.1f m, lowest floor %.1f m)" % [(at as Vector3).y, low], d)


func _check_clear_of_attendant() -> Dictionary:
	var d := await _ask_state()
	if d.is_empty():
		return _fail("no parking_state within %.0f s" % WAIT)
	var at: Variant = _vec(d.get("attendant_at"))
	if at == null:
		return _skip("no attendant spot yet", d)
	var preview: Variant = d.get("preview")
	var spots: Array = (preview as Dictionary).get("at", []) if preview is Dictionary and (preview as Dictionary).get("at") is Array else []
	if spots.is_empty():
		return _skip("no free spot to look at", d)
	for row: Variant in spots:
		var p: Variant = _vec(row)
		if p != null and Vector2((p as Vector3).x - (at as Vector3).x, (p as Vector3).z - (at as Vector3).z).length() < 3.2 \
				and absf((p as Vector3).y - (at as Vector3).y) < 3.0:
			return _fail("a car would come out %.1f m from the attendant" % Vector2((p as Vector3).x - (at as Vector3).x,
				(p as Vector3).z - (at as Vector3).z).length(), d)
	return _pass("none of the %d next spots is on the attendant" % spots.size(), d)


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


func _check_bottom_first() -> Dictionary:
	var d := await _ask_state()
	if d.is_empty():
		return _fail("no parking_state within %.0f s" % WAIT)
	if not d.get("preview") is Dictionary:
		return _fail("parking_state has no preview (server without vehicles.gd parking_preview?)", d)
	var preview: Dictionary = d["preview"]
	var floors: Array = preview.get("floors", []) if preview.get("floors") is Array else []
	var levels := int(preview.get("levels", 0))
	if levels < 2:
		return _fail("the garage shows %d level(s); a multi-storey car park needs 2 or more" % levels, d)
	if floors.is_empty():
		return _fail("no free spot on any of the %d levels" % levels, d)
	for i in range(1, floors.size()):
		if int(floors[i]) < int(floors[i - 1]):
			return _fail("the spots go down a floor: %s" % str(floors), d)
	if int(floors[0]) != 1:
		return _skip("the first free spot is on floor %d of %d (the bottom floor is full right now)" % [int(floors[0]),
			levels], d)
	return _pass("the next cars come out on floors %s of %d, bottom first" % [str(floors), levels], d)


func _check_away_rules() -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	var since := _vstates.size()
	net.request("vehicles", {"op": "state"})
	var waited := 0.0
	while waited < WAIT and _vstates.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	if _vstates.size() == since:
		return _fail("no vehicles_state within %.0f s" % WAIT)
	var d: Dictionary = _vstates[since]
	if not bool(d.get("on", false)):
		return _skip("the server says vehicle storage is off", d)
	var minutes: Variant = d.get("away_minutes")
	if not (minutes is int or minutes is float) or float(minutes) <= 0.0:
		return _fail("vehicles_state has no away_minutes", d)
	if not d.get("notices") is Array:
		return _fail("vehicles_state has no notices array", d)
	for n: Variant in d["notices"]:
		if not n is Dictionary or not (n as Dictionary).get("text") is String or not (n as Dictionary).has("at"):
			return _fail("a notice is not {at, text, kind}", d)
	return _pass("away timer %.1f real min; %d notice(s) for the tester" % [float(minutes), (d["notices"] as Array).size()],
		{"away_minutes": minutes, "notices": d["notices"]})


func _check_phone_cars() -> Dictionary:
	var d := await _ask_vstate()
	if d.is_empty():
		return _fail("no vehicles_state within %.0f s" % WAIT)
	if not bool(d.get("on", false)):
		return _skip("the server says vehicle storage is off", d)
	if not d.get("cars") is Array:
		return _fail("vehicles_state has no cars array", d)
	var ups := 0
	for car: Variant in d["cars"]:
		if not car is Dictionary:
			return _fail("a car row is not a dictionary", d)
		var c: Dictionary = car
		if not ["out", "stored", "ticketed", "impounded"].has(String(c.get("status", ""))):
			return _fail("a car has no known status (%s)" % str(c.get("status")), d)
		if not c.get("plate") is String:
			return _fail("a car has no plate string (server without J3?)", d)
		if not c.get("upgrades") is Array:
			return _fail("a car has no upgrades array (server without J3?)", d)
		for up: Variant in c["upgrades"]:
			if not up is Dictionary or not (up as Dictionary).get("slot") is String \
					or not (up as Dictionary).get("label") is String:
				return _fail("an upgrade is not {slot, label}", d)
			ups += 1
	return _pass("%d car(s) with status, plate and upgrades (%d upgrade(s))" % [(d["cars"] as Array).size(), ups],
		{"cars": d["cars"]})


func _check_phone_no_bring() -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	var since := _vresults.size()
	net.request("vehicles", {"op": "bring", "node": "tv_0"})
	var waited := 0.0
	while waited < WAIT and _vresults.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	if _vresults.size() == since:
		return _fail("no vehicles_result within %.0f s" % WAIT)
	var d: Dictionary = _vresults[since]
	if bool(d.get("ok", true)):
		return _fail("a bring from the phone was accepted (remote spawn)", d)
	if String(d.get("reason", "")) == "":
		return _fail("refused without a reason", d)
	return _pass("the phone can't bring a car out: %s" % String(d["reason"]), d)


# ------------------------------------------------------------------ helpers

## vehicles {op: "state"} -> the next vehicles_state, or {} after WAIT seconds.
func _ask_vstate() -> Dictionary:
	await get_tree().create_timer(0.5).timeout
	var since := _vstates.size()
	net.request("vehicles", {"op": "state"})
	var waited := 0.0
	while waited < WAIT and _vstates.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	return _vstates[since] if _vstates.size() > since else {}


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
