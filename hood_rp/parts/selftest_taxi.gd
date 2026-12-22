extends Node
## Tester checks for player taxis (server modules/taxi.gd, docs/taxi.md "Listings, price levels and free rides"),
## run by parts/selftest.gd through its has_check and run_check (prefix cabbie_; taxi_ was taken by an older check).
## MIT, by Rekington. Same shape as parts/selftest_trash.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Nothing here changes the world: a refused request changes nothing, and anything that did go through
## (a listing, a call) is undone at once.
##
## What a headless tester can't do, so it isn't checked here:
## - Going on duty for real: the server wants the driver's seat of a taxi (or of their own car with the tick box on),
##   and the tester has no car. So the listing itself, its price level once listed (x1 / x1.5 / x2 on the meter), a price
##   above the Cabbie level ("You can list at ... up to level n", checked after the car), the NPC duty fares and the
##   out-of-car grace are not reached. cabbie_duty_refused checks them only if the tester does sit in a taxi.
## - Anything with a second player: rows in the caller's driver list, ringing a named driver, and that driver's call
##   never reaching another driver (offers to another driver, the call going to everyone after a give-back). The
##   tester never calls a listed driver: on a live server that would ring a real player.
## - A paid or free ride (needs a driver and a car), so taxi_fare_free and the top-up are not seen.
##
## Checks (CHECKS):
##   cabbie_state               `taxi` {op: state} answers `taxi_state` with the listing fields: price (0 while not
##                              listed), max_price (1-3), price_mult (the x1 / x1.5 / x2 defaults), free_rides,
##                              list, duty_job ({} while not listed), away_left (-1 while not listed).
##   cabbie_max_price           max_price is the Cabbie level (job_levels), stepped down while that level's licence is
##                              missing (careers), 3 with job_levels off.
##   cabbie_free_rides          free_rides is true exactly when the character has under 2 hours of playtime
##                              (statistics; false with statistics off).
##   cabbie_duty_refused        duty {mode: duty, price: 3} without a car is refused with a reason (taxi.refused alert
##                              = duty_why) and leaves the tester unlisted.
##   cabbie_own_box             the tick box "use my own vehicle": taxi_state own {on, can, why, line}; under Cabbie
##                              level 2 a tick is refused with the reason, from level 2 it is kept, then put back.
##   cabbie_own_rule            the server's own scratch checks of the rule at Cabbie levels 1, 2 and 3, of the kept
##                              tick and of the vans (taxi_selftest -> taxi_selftest_result); pair_hour: the city's
##                              limit per caller and driver lasts a real hour, also over a restart; local_riders:
##                              a fare who lives here has a reason for the ride (local_fares).
##   cabbie_driver_list         the caller's list: rows have peer, name, level, price, metres, busy; never ourselves;
##                              drivers (free) = the rows that are not busy.
##   cabbie_direct_call_refused a call to a named driver who isn't listed (our own peer) is refused with "isn't taking
##                              calls" and makes no call.
##   cabbie_no_wage             the duty wage is gone: no key with "wage" anywhere in taxi_state (run_tester.py adds
##                              the server side: no taxi_duty_wage log row, none in the installed taxi.gd).
##   cabbie_one_duty            one GO ON DUTY: taxi_state has one_duty and npc_mult (a gentle ladder), duty mode "auto"
##                              with no car is refused with a taxi.refused alert (or lists, then is switched off).
##   cabbie_per_fare            J5b: taxi_state per_fare matches one_duty (duty fares pay on the spot, no end of shift
##                              collect); earned_shift is never negative.
##   cabbie_officer_refused     officer mode: on police duty, taxi duty is refused for the duty.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["cabbie_state", "cabbie_max_price", "cabbie_free_rides", "cabbie_duty_refused",
	"cabbie_driver_list", "cabbie_direct_call_refused", "cabbie_no_wage", "cabbie_officer_refused", "cabbie_one_duty", "cabbie_per_fare",
	"cabbie_own_box", "cabbie_own_rule"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "taxi"
const GAP := 0.6                      # between requests (the server takes one of each op per 300 ms)
const WAIT := 8.0
const DEFAULT_PRICE_MULT := [1.0, 1.5, 2.0]
const NEW_PLAYER_SECONDS := 2.0 * 3600.0   # taxi.gd DUTY_DEFAULTS new_player_hours
const OWN_RESULTS := ["own_level_1", "own_level_2", "own_level_3", "own_kept", "own_vans", "pair_hour", "local_riders"]   # taxi.gd run_selftest
const STATE_KEYS := ["on", "drivers", "duty", "duty_why", "own", "price", "max_price", "price_mult",
	"free_rides", "away_left", "list", "duty_job", "call", "ride", "offers"]
const ROW_KEYS := ["peer", "name", "level", "price", "metres", "busy"]
const POLICE_DUTY_TEXT := "Police on duty can't drive a taxi."

var hood
var net: Node
var _on := false
var _states: Array = []               # every taxi_state, in order
var _alerts: Array = []               # every taxi.* alert, in order
var _levels: Array = []               # every job_levels answer
var _stats: Array = []                # every stats answer
var _police_states: Array = []        # every police_state
var _rules: Array = []                # every taxi_selftest_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("taxi_state", func(d: Variant) -> void:
		if d is Dictionary:
			_states.append((d as Dictionary).duplicate(true)))
	net.on("alert", func(d: Variant) -> void:
		if d is Dictionary and String((d as Dictionary).get("id", "")).begins_with("taxi."):
			_alerts.append((d as Dictionary).duplicate(true)))
	net.on("job_levels", func(d: Variant) -> void:
		if d is Dictionary:
			_levels.append((d as Dictionary).duplicate(true)))
	net.on("stats", func(d: Variant) -> void:
		if d is Dictionary:
			_stats.append((d as Dictionary).duplicate(true)))
	net.on("taxi_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_rules.append((d as Dictionary).duplicate(true)))
	net.on("police_state", func(d: Variant) -> void:
		if d is Dictionary:
			_police_states.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if net == null or not net.active:
		return _fail("RP is not active")
	if not net.feature_on(FEATURE):
		return _skip("the taxi feature is off on this server (rp_admin/features.json)")
	match check:
		"cabbie_state":
			return await _check_state()
		"cabbie_max_price":
			return await _check_max_price()
		"cabbie_free_rides":
			return await _check_free_rides()
		"cabbie_duty_refused":
			return await _check_duty_refused()
		"cabbie_one_duty":
			return await _check_one_duty()
		"cabbie_driver_list":
			return await _check_driver_list()
		"cabbie_direct_call_refused":
			return await _check_direct_call()
		"cabbie_no_wage":
			return await _check_no_wage()
		"cabbie_officer_refused":
			return await _check_officer()
		"cabbie_per_fare":
			return await _check_per_fare()
		"cabbie_own_box":
			return await _check_own_box()
		"cabbie_own_rule":
			return await _check_own_rule()
	return _fail("unknown check " + check)


# ------------------------------------------------------------------ checks

func _check_state() -> Dictionary:
	var st: Dictionary = await _state()
	if st.is_empty():
		return _fail("no taxi_state within %d s" % int(WAIT))
	if not bool(st.get("on", false)):
		return _fail("taxi_state says on false while the taxi feature is on", st)
	var missing: Array = STATE_KEYS.filter(func(k: String) -> bool: return not st.has(k))
	if not missing.is_empty():
		return _fail("taxi_state has no %s" % ", ".join(missing), st)
	var problems: Array[String] = []
	if String(st["duty"]) != "":
		problems.append("listed as %s at the start (an earlier run left the tester on duty?)" % st["duty"])
	else:
		if int(st["price"]) != 0:
			problems.append("price %s while not listed, expected 0" % st["price"])
		if int(st["away_left"]) != -1:
			problems.append("away_left %s while not listed, expected -1" % st["away_left"])
		if not (st["duty_job"] is Dictionary and (st["duty_job"] as Dictionary).is_empty()):
			problems.append("duty_job %s while not listed, expected {}" % str(st["duty_job"]))
	var top := int(st["max_price"])
	if top < 1 or top > 3:
		problems.append("max_price %d is not a price level 1-3" % top)
	if not _mult_ok(st["price_mult"]):
		problems.append("price_mult %s is not the x1 / x1.5 / x2 default (rp_admin/taxi.json price_mult?)" % str(st["price_mult"]))
	if not st["free_rides"] is bool:
		problems.append("free_rides is %s, not a bool" % type_string(typeof(st["free_rides"])))
	if not st["list"] is Array:
		problems.append("list is %s, not an array" % type_string(typeof(st["list"])))
	if not problems.is_empty():
		return _fail("; ".join(problems), st)
	return _pass("not listed, max price level %d, meter x%s, free rides %s, %d drivers listed" % [top,
		" / x".join(PackedStringArray((st["price_mult"] as Array).map(func(m: Variant) -> String: return _num(m)))),
		str(st["free_rides"]), (st["list"] as Array).size()], _brief(st))


func _check_max_price() -> Dictionary:
	var st: Dictionary = await _state()
	if st.is_empty():
		return _fail("no taxi_state within %d s" % int(WAIT))
	var got := int(st.get("max_price", 0))
	if not net.feature_on("job_levels"):
		if got != 3:
			return _fail("job_levels is off, so every level is open: max_price should be 3, got %d" % got, _brief(st))
		return _pass("job_levels off: max_price 3", _brief(st))
	var from := _levels.size()
	net.request("job_levels_get", {})
	if not await _wait_for(func() -> bool: return _levels.size() > from, WAIT):
		return _fail("no job_levels answer within %d s" % int(WAIT))
	var levels: Dictionary = (_levels.back() as Dictionary).get("levels", {})
	var taxi: Dictionary = levels.get("taxi", {}) if levels.get("taxi") is Dictionary else {}
	if taxi.is_empty():
		return _fail("job_levels has no taxi row", {"jobs": levels.keys()})
	var level := int(taxi.get("level", 0))
	var tiers: Array = taxi.get("tiers", [])
	var want := clampi(level, 1, 3)
	while want > 1 and tiers.size() >= want and bool((tiers[want - 1] as Dictionary).get("needs_licence", false)):
		want -= 1
	var data := {"taxi_level": level, "max_price": got, "expected": want,
		"needs_licence": tiers.map(func(t: Variant) -> bool: return bool((t as Dictionary).get("needs_licence", false)))}
	if got != want:
		return _fail("max_price %d, but Cabbie level %d with these licences allows %d" % [got, level, want], data)
	return _pass("Cabbie level %d: may list up to price level %d (x%s)" % [level, got,
		_num((st.get("price_mult", DEFAULT_PRICE_MULT) as Array)[got - 1])], data)


func _check_free_rides() -> Dictionary:
	var st: Dictionary = await _state()
	if st.is_empty():
		return _fail("no taxi_state within %d s" % int(WAIT))
	var free := bool(st.get("free_rides", false))
	if not net.feature_on("statistics"):
		if free:
			return _fail("statistics is off, so there is no playtime: free_rides should be false", _brief(st))
		return _pass("statistics off: no free rides", _brief(st))
	var stats := {}
	for _try in 4:   # statistics answers one stats_get per peer every few seconds; ask again if it said nothing
		var from := _stats.size()
		net.request("stats_get", {})
		if await _wait_for(func() -> bool: return _stats.size() > from, 3.0):
			stats = _stats.back()
			break
	if stats.is_empty():
		return _fail("no stats answer to stats_get (4 tries)")
	if not bool(stats.get("ok", false)):
		return _fail("stats_get refused: %s" % stats.get("reason", "?"), stats)
	var values: Dictionary = stats.get("values", {})
	if not values.has("playtime"):
		if free:
			return _fail("no playtime in statistics, so free_rides should be false", values)
		return _pass("no playtime yet: no free rides", values)
	var playtime := float(values["playtime"])
	var want := playtime < NEW_PLAYER_SECONDS
	var data := {"playtime_s": playtime, "free_rides": free, "expected": want}
	if free != want:
		return _fail("free_rides %s with %.1f h of playtime (under 2 h rides free; rp_admin/taxi.json new_player_hours?)"
			% [str(free), playtime / 3600.0], data)
	return _pass("%.1f h of playtime: free rides %s" % [playtime / 3600.0, "yes" if free else "no"], data)


## Duty asked for without a car. If the tester does sit in a taxi (never in a normal run), the listing
## is checked instead (price level kept within max_price) and switched off again.
func _check_duty_refused() -> Dictionary:
	var first: Dictionary = await _state()
	if first.is_empty():
		return _fail("no taxi_state within %d s" % int(WAIT))
	if String(first.get("duty", "")) != "":
		await _wait(GAP)
		await _ask({"op": "duty", "mode": ""})
	var top := int(first.get("max_price", 1))
	var data := {"max_price": top}
	await _wait(GAP)
	var alerts_from := _alerts.size()
	var st: Dictionary = await _ask({"op": "duty", "mode": "duty", "price": 3})
	data["duty"] = _brief(st)
	if st.is_empty():
		return _fail("no taxi_state after asking for taxi duty")
	if String(st.get("duty", "")) == "duty":
		await _wait(GAP)
		var off: Dictionary = await _ask({"op": "duty", "mode": ""})
		data["off"] = _brief(off)
		if top < 3:
			return _fail("listed at price level 3 with max_price %d (the cap was not applied)" % top, data)
		if int(st.get("price", 0)) != 3:
			return _fail("asked for price level 3, listed at %s" % st.get("price"), data)
		if off.is_empty() or String(off.get("duty", "x")) != "":
			return _fail("listed, but going off duty did not answer duty \"\"", data)
		return _pass("listed at price level 3 (the tester sits in a taxi), then off again", data)
	var refused: Dictionary = _alert_since(alerts_from, "taxi.refused")
	data["alert"] = refused
	var why := String(refused.get("text", ""))
	var problems: Array[String] = []
	if why == "":
		problems.append("taxi duty was not taken and no taxi.refused alert said why")
	elif why != String(st.get("duty_why", "")):
		problems.append("the refusal (%s) is not the state's duty_why (%s)" % [why, st.get("duty_why", "")])
	if int(st.get("price", -1)) != 0:
		problems.append("price %s after a refused listing, expected 0" % st.get("price"))
	if top < 3 and why.contains("up to level"):
		return _pass("price level 3 refused above max_price %d: %s" % [top, why], data)
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("not in a car, so not listed (the price level is only checked once in a taxi): %s" % why, data)


## The tick box: what taxi_state says about it, and what the server does with a tick. Put back after.
func _check_own_box() -> Dictionary:
	var first: Dictionary = await _state()
	var own: Dictionary = first.get("own", {}) if first.get("own") is Dictionary else {}
	for key: String in ["on", "can", "why", "line"]:
		if not own.has(key):
			return _fail("taxi_state own has no %s" % key, _brief(first))
	if String(first.get("duty", "")) != "":
		return _skip("the tester is on taxi duty, the box is fixed then")
	var was := bool(own["on"])
	var can := bool(own["can"])
	var data := {"before": own}
	if can != (String(own["why"]) == ""):
		return _fail("the box can%s be ticked, but why is \"%s\"" % ["" if can else "'t", own["why"]], data)
	await _wait(GAP)
	var alerts_from := _alerts.size()
	var want: bool = not was if can else true
	var st: Dictionary = await _ask({"op": "duty", "own": want})
	var now: Dictionary = st.get("own", {}) if st.get("own") is Dictionary else {}
	data["after"] = now
	var why := String(_alert_since(alerts_from, "taxi.refused").get("text", ""))
	if not can:
		if bool(now.get("on", true)):
			return _fail("the box can't be ticked, but the server ticked it", data)
		if why != String(own["why"]):
			return _fail("a refused tick said \"%s\", expected \"%s\"" % [why, own["why"]], data)
		return _pass("the tick is refused: %s" % why, data)
	await _wait(GAP)
	var back: Dictionary = await _ask({"op": "duty", "own": was})
	var end: Dictionary = back.get("own", {}) if back.get("own") is Dictionary else {}
	data["back"] = end
	if now.is_empty() or bool(now.get("on", was)) != want:
		return _fail("the server did not keep the tick", data)
	if end.is_empty() or bool(end.get("on", want)) != was:
		return _fail("the tick could not be put back", data)
	return _pass("the server keeps the tick (%s), put back" % own["line"], data)


## The rule itself at each level, on the server's scratch cars.
func _check_own_rule() -> Dictionary:
	var from := _rules.size()
	net.request("taxi_selftest", {})
	if not await _wait_for(func() -> bool: return _rules.size() > from, WAIT):
		return _fail("no taxi_selftest_result within %d s" % int(WAIT))
	var answer: Dictionary = _rules.back()
	var rows: Array = answer.get("results", []) if answer.get("results") is Array else []
	var problems: Array[String] = []
	var seen: Array = []
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var row_name := String((row as Dictionary).get("name", ""))
		seen.append(row_name)
		if not bool((row as Dictionary).get("ok", false)):
			problems.append("%s: %s" % [row_name, (row as Dictionary).get("detail", "")])
	for want: String in OWN_RESULTS:
		if not seen.has(want):
			problems.append("no result %s" % want)
	if not problems.is_empty():
		return _fail("; ".join(problems), answer)
	return _pass("own vehicle rule right at levels 1, 2 and 3, tick kept, vans refused", answer)


## J5: one GO ON DUTY. State says one_duty and a sane NPC pay ladder; "auto" with no car is refused like duty.
func _check_one_duty() -> Dictionary:
	var first: Dictionary = await _state()
	if first.is_empty():
		return _fail("no taxi_state within %d s" % int(WAIT))
	if not first.has("one_duty") or not first.has("npc_mult"):
		return _fail("taxi_state has no one_duty / npc_mult", _brief(first))
	var mult: Array = first["npc_mult"] if first["npc_mult"] is Array else []
	if mult.size() != 3 or float(mult[0]) < 1.0 or float(mult[1]) < float(mult[0]) or float(mult[2]) < float(mult[1]) \
			or float(mult[2]) > 1.75 * float(mult[0]):
		return _fail("npc_mult %s is not a gentle ladder (1 <= t1 <= t2 <= t3 <= 1.75 x t1)" % str(mult), _brief(first))
	if String(first.get("duty", "")) != "":
		return _pass("already listed as %s, ladder %s" % [first["duty"], str(mult)], _brief(first))
	await _wait(GAP)
	var alerts_from := _alerts.size()
	var st: Dictionary = await _ask({"op": "duty", "mode": "auto"})
	if String(st.get("duty", "")) != "":
		await _wait(GAP)
		await _ask({"op": "duty", "mode": ""})
		return _pass("auto went on duty as %s (the tester sits in a car), ladder %s" % [st["duty"], str(mult)], _brief(st))
	if String(_alert_since(alerts_from, "taxi.refused").get("text", "")) == "":
		return _fail("auto duty was not taken and no taxi.refused alert said why", _brief(st))
	return _pass("auto duty refused with a reason, ladder %s, one_duty %s" % [str(mult), str(first["one_duty"])], _brief(st))


## J5b: duty fares pay per fare, on the spot (job_depots, no hand-in), so state says per_fare whenever one_duty is on.
func _check_per_fare() -> Dictionary:
	var st: Dictionary = await _state()
	if st.is_empty():
		return _fail("no taxi_state within %d s" % int(WAIT))
	if not st.has("per_fare"):
		return _fail("taxi_state has no per_fare", _brief(st))
	if bool(st["per_fare"]) != bool(st.get("one_duty", false)):
		return _fail("per_fare %s but one_duty %s" % [st["per_fare"], st.get("one_duty")], _brief(st))
	var job: Dictionary = st["duty_job"] if st.get("duty_job") is Dictionary else {}
	if int(job.get("earned_shift", 0)) < 0:
		return _fail("earned_shift is negative", _brief(st))
	return _pass("per_fare %s, earned this shift %d" % [st["per_fare"], int(job.get("earned_shift", 0))], _brief(st))


func _check_driver_list() -> Dictionary:
	var st: Dictionary = await _state()
	if st.is_empty():
		return _fail("no taxi_state within %d s" % int(WAIT))
	var list: Variant = st.get("list")
	if not list is Array:
		return _fail("taxi_state has no list array", _brief(st))
	var me: int = multiplayer.get_unique_id()
	var problems: Array[String] = []
	var free := 0
	for row: Variant in list:
		if not row is Dictionary:
			problems.append("a row is not a dictionary: %s" % str(row))
			continue
		var r: Dictionary = row
		var missing: Array = ROW_KEYS.filter(func(k: String) -> bool: return not r.has(k))
		if not missing.is_empty():
			problems.append("row %s has no %s" % [r.get("name", "?"), ", ".join(missing)])
			continue
		if int(r["peer"]) == me:
			problems.append("the list shows ourselves")
		var too_high: bool = bool(net.feature_on("job_levels")) and int(r["price"]) > int(r["level"])
		if int(r["level"]) < 1 or int(r["level"]) > 3 or int(r["price"]) < 1 or too_high:
			problems.append("%s: level %s, price level %s (price must be 1 up to the level)" % [r["name"], r["level"], r["price"]])
		if not bool(r["busy"]):
			free += 1
	if int(st.get("drivers", -1)) != free:
		problems.append("drivers says %s free, the list has %d not busy" % [st.get("drivers"), free])
	if not problems.is_empty():
		return _fail("; ".join(problems), {"list": list, "drivers": st.get("drivers")})
	if (list as Array).is_empty():
		return _pass("no drivers listed, drivers 0 (rows need a second player on duty)", {"list": list})
	return _pass("%d drivers listed, %d free, rows complete" % [(list as Array).size(), free], {"list": list})


## A direct call to a peer who isn't a listed driver (our own: we are never listed here). The server's order is:
## already calling, on duty, jail, dead, wanted, cash (none needed for free rides), then the named driver.
func _check_direct_call() -> Dictionary:
	var first: Dictionary = await _state()
	if first.is_empty():
		return _fail("no taxi_state within %d s" % int(WAIT))
	if String(first.get("duty", "")) != "":
		return _fail("the tester is listed as a driver (%s); can't test calling" % first["duty"], _brief(first))
	if not (first.get("call", {}) as Dictionary).is_empty():
		await _wait(GAP)
		await _ask({"op": "cancel"})
	await _wait(GAP)
	var me: int = multiplayer.get_unique_id()
	var alerts_from := _alerts.size()
	var st: Dictionary = await _ask({"op": "call", "driver_peer": me})
	var why := String(_alert_since(alerts_from, "taxi.refused").get("text", ""))
	var data := {"driver_peer": me, "why": why, "state": _brief(st)}
	if st.is_empty():
		return _fail("no taxi_state after the call")
	if not (st.get("call", {}) as Dictionary).is_empty():
		await _wait(GAP)
		await _ask({"op": "cancel"})
		return _fail("a call to a driver who isn't listed went through (cancelled again)", data)
	if why == "":
		return _fail("no call was made and no taxi.refused alert said why", data)
	if why.contains("in cash"):
		return _skip("refused for cash first (the tester has under the flag fall and no free rides): " + why, data)
	if why.contains("cops are chasing"):
		return _skip("refused for being wanted first: " + why, data)
	if not why.contains("isn't taking calls"):
		return _fail("refused, but not because the driver isn't listed: " + why, data)
	return _pass("direct call refused: " + why, data)


func _check_no_wage() -> Dictionary:
	var st: Dictionary = await _state()
	if st.is_empty():
		return _fail("no taxi_state within %d s" % int(WAIT))
	var found: Array = []
	_find_wage(st, "", found)
	if not found.is_empty():
		return _fail("taxi_state still carries a wage: %s" % ", ".join(found), _brief(st))
	return _pass("no wage in taxi_state (duty_job: %s)" % str(st.get("duty_job", {})))


func _check_officer() -> Dictionary:
	if not net.feature_on("police"):
		return _fail("police is off on the server")
	var from := _police_states.size()
	await _wait(GAP)   # the check before may have just gone off police duty
	net.request("police", {"op": "duty", "on": true})
	var duty_seen := func() -> bool:
		for i in range(from, _police_states.size()):
			if bool((_police_states[i] as Dictionary).get("on_duty", false)):
				return true
		return false
	var on_duty: bool = await _wait_for(duty_seen, 3.0)
	for _retry in 3:   # a dropped request: ask again
		if on_duty:
			break
		net.request("police", {"op": "duty", "on": true})
		on_duty = await _wait_for(duty_seen, 3.0)
	if not on_duty:
		await _police_off()
		return _fail("never went on police duty (is the account police? run_tester.py --officer)")
	await _wait(GAP)
	var alerts_from := _alerts.size()
	var st: Dictionary = await _ask({"op": "duty", "mode": "duty", "price": 1})
	var why := String(_alert_since(alerts_from, "taxi.refused").get("text", ""))
	var back_off: bool = await _police_off()
	var data := {"why": why, "state": _brief(st), "police_off_again": back_off}
	if st.is_empty():
		return _fail("no taxi_state after asking for taxi duty")
	if not back_off:
		return _fail("could not go off police duty again (police_state never said off duty)", data)
	if String(st.get("duty", "")) != "":
		await _wait(GAP)
		await _ask({"op": "duty", "mode": ""})
		return _fail("an officer on duty went on taxi duty", data)
	var problems: Array[String] = []
	if why != POLICE_DUTY_TEXT:
		problems.append("taxi duty refused with \"%s\", expected \"%s\"" % [why, POLICE_DUTY_TEXT])
	if String(st.get("duty_why", "")) != POLICE_DUTY_TEXT:
		problems.append("duty_why \"%s\"" % st.get("duty_why", ""))
	if not problems.is_empty():
		return _fail("on police duty: " + "; ".join(problems), data)
	return _pass("on police duty, taxi duty refused: " + why, data)


# ------------------------------------------------------------------ helpers

## Asks for the state; the next taxi_state, or {}.
func _state() -> Dictionary:
	await _wait(GAP)
	return await _ask({"op": "state"})


## Sends a taxi request and returns the next taxi_state, or {} after WAIT seconds.
func _ask(data: Dictionary) -> Dictionary:
	var n := _states.size()
	net.request("taxi", data)
	if not await _wait_for(func() -> bool: return _states.size() > n, WAIT):
		return {}
	return _states.back()


func _alert_since(from: int, id: String) -> Dictionary:
	for i in range(from, _alerts.size()):
		if String((_alerts[i] as Dictionary).get("id", "")) == id:
			return _alerts[i]
	return {}


func _mult_ok(mult: Variant) -> bool:
	if not mult is Array or (mult as Array).size() != DEFAULT_PRICE_MULT.size():
		return false
	for i in DEFAULT_PRICE_MULT.size():
		if not is_equal_approx(float((mult as Array)[i]), float(DEFAULT_PRICE_MULT[i])):
			return false
	return true


func _find_wage(value: Variant, path: String, found: Array) -> void:
	if value is Dictionary:
		for key: Variant in value:
			var p: String = ("%s.%s" % [path, str(key)]) if path != "" else str(key)
			if str(key).to_lower().contains("wage"):
				found.append(p)
			_find_wage((value as Dictionary)[key], p, found)
	elif value is Array:
		for i in (value as Array).size():
			_find_wage((value as Array)[i], "%s[%d]" % [path, i], found)


## The listing fields of a taxi_state, for the report.
func _brief(st: Dictionary) -> Dictionary:
	var out := {}
	for key: String in ["on", "drivers", "duty", "duty_why", "own", "price", "max_price", "price_mult",
			"free_rides", "away_left", "list", "call"]:
		if st.has(key):
			out[key] = st[key]
	return out


func _num(v: Variant) -> String:
	var f := float(v)
	return ("%d" % int(f)) if is_equal_approx(f, roundf(f)) else ("%.2f" % f).rstrip("0")


## Goes off police duty and waits until police_state says so, then one more gap, so the next check's own police duty
## request is not dropped by the server's one-per-400 ms limit.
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
