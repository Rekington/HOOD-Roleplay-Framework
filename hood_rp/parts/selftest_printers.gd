extends Node
## Tester checks for the money printers on a slow tick (server modules/printers.gd, feature `printers`), run by
## parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Same shape as parts/selftest_power.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Every check skips while the server has `printers` off.
##
## Checks (CHECKS), all from `printers` {op: state} -> `printers_state`:
##   printers_tick_interval  the server's tick is TICK_SECONDS (15 s) and its pass counter goes up by one, not more,
##                           over one interval; no printer rack runs the game's own per frame tick (racks_ticking 0)
##   printers_per_tick       one tick's output per printer size is per_hour x tick / 3600, and with the default rates
##                           (the game's own $375, $750, $1,500 an hour) that is $1.5625, $3.125, $6.25
##   printers_running_count  the running count is a whole number, the sum of its sizes, and no smaller than the
##                           count that printed at the last pass
##   printers_no_pops        over one tick no green dollar pop and no printing sound played here
##                           (MoneyPrinterRack.fx_floaters / fx_sounds stay put)
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["printers_tick_interval", "printers_per_tick", "printers_running_count", "printers_no_pops"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "printers"
const TICK_SECONDS := 15.0
const PER_HOUR := {"small": 375.0, "medium": 750.0, "large": 1500.0}
const PER_TICK := {"small": 1.5625, "medium": 3.125, "large": 6.25}

var hood
var net: Node
var _on := false
var _states: Array = []   # every printers_state, in order
var _asked_msec := -100000   # the server answers one ask a second per player


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("printers_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if not net.feature_on(FEATURE):
		return _skip("the server has %s off" % FEATURE)
	match check:
		"printers_tick_interval":
			return await _check_interval()
		"printers_per_tick":
			return await _check_per_tick()
		"printers_running_count":
			return await _check_running()
		"printers_no_pops":
			return await _check_no_pops()
	return _fail("no printers check named " + check)


func _check_interval() -> Dictionary:
	var first := await _ask()
	if first.is_empty():
		return _fail("no printers_state within 10 s")
	var tick := float(first.get("tick_seconds", 0.0))
	if not is_equal_approx(tick, TICK_SECONDS):
		return _fail("the printer tick is %s s, not %s s (rp_admin/printers.json?)" % [tick, TICK_SECONDS], first)
	if int(first.get("racks_ticking", -1)) != 0:
		return _fail("%d printer rack(s) still run the game's own tick" % int(first.get("racks_ticking", -1)), first)
	await get_tree().create_timer(tick + 1.5).timeout
	var second := await _ask()
	if second.is_empty():
		return _fail("no second printers_state within 10 s")
	var passes := int(second.get("passes", 0)) - int(first.get("passes", 0))
	var data := {"first": first, "second": second, "passes": passes}
	if passes < 1:
		return _fail("no printer pass in %s s" % str(tick + 1.5), data)
	if passes > 2:
		return _fail("%d printer passes in %s s: the tick runs too often" % [passes, str(tick + 1.5)], data)
	return _pass("one printer pass every %s s, no rack ticks on its own" % str(tick), data)


func _check_per_tick() -> Dictionary:
	var got := await _ask()
	if got.is_empty():
		return _fail("no printers_state within 10 s")
	var tick := float(got.get("tick_seconds", 0.0))
	var rates: Dictionary = got.get("per_hour", {})
	var ticks: Dictionary = got.get("per_tick", {})
	for size: String in PER_HOUR:
		var want := float(rates.get(size, -1.0)) * tick / 3600.0
		if not is_equal_approx(float(ticks.get(size, -1.0)), want):
			return _fail("%s printer: %s a tick, want per_hour x tick / 3600 = %s" % [size,
				str(ticks.get(size)), str(want)], got)
	var defaults := true
	for size: String in PER_HOUR:
		defaults = defaults and is_equal_approx(float(rates.get(size, -1.0)), float(PER_HOUR[size]))
	if defaults and is_equal_approx(tick, TICK_SECONDS):
		for size: String in PER_TICK:
			if not is_equal_approx(float(ticks.get(size, -1.0)), float(PER_TICK[size])):
				return _fail("%s printer: %s a tick, want %s" % [size, str(ticks.get(size)), str(PER_TICK[size])], got)
		return _pass("per tick small $%s, medium $%s, large $%s (the game's hourly rates)" % [
			str(ticks.get("small")), str(ticks.get("medium")), str(ticks.get("large"))], got)
	return _pass("per tick matches the server's own hourly rates (not the defaults)", got)


func _check_running() -> Dictionary:
	var got := await _ask()
	if got.is_empty():
		return _fail("no printers_state within 10 s")
	var running: Variant = got.get("running")
	var by_size: Variant = got.get("running_by_size")
	if not (running is int or running is float) or float(running) < 0.0 or float(running) != floorf(float(running)):
		return _fail("the running count is not a whole number", got)
	if not by_size is Dictionary:
		return _fail("no running_by_size", got)
	var total := 0
	for size: String in PER_HOUR:
		total += int((by_size as Dictionary).get(size, 0))
	if total != int(running):
		return _fail("running %d is not the sum of its sizes (%d)" % [int(running), total], got)
	if int(got.get("printing", 0)) > int(running):
		return _fail("more printers printed than are running", got)
	return _pass("%d printer(s) running on the server (%d rack(s))" % [int(running), int(got.get("racks", 0))], got)


func _check_no_pops() -> Dictionary:
	var floaters := int(MoneyPrinterRack.fx_floaters)
	var sounds := int(MoneyPrinterRack.fx_sounds)
	var near := 0
	for rack: Node in get_tree().get_nodes_in_group(&"money_printer_rack"):
		if rack.has_method(&"running_count"):
			near += int(rack.call(&"running_count"))
	await get_tree().create_timer(TICK_SECONDS + 1.5).timeout
	var data := {"floaters": int(MoneyPrinterRack.fx_floaters) - floaters,
		"sounds": int(MoneyPrinterRack.fx_sounds) - sounds, "running_here": near}
	if int(data["floaters"]) > 0 or int(data["sounds"]) > 0:
		return _fail("printer pops or sounds played here over one tick", data)
	return _pass("no printer pop or sound over one tick (%d running printer(s) in our world)" % near, data)


## Asked once more when nothing comes back: the server drops an ask that reaches it under a second after the last.
func _ask() -> Dictionary:
	var got := await _ask_once()
	return got if not got.is_empty() else await _ask_once()


func _ask_once() -> Dictionary:
	var wait_ms := _asked_msec + 1100 - Time.get_ticks_msec()
	if wait_ms > 0:
		await get_tree().create_timer(float(wait_ms) / 1000.0).timeout
	_asked_msec = Time.get_ticks_msec()
	var from := _states.size()
	net.request("printers", {"op": "state"})
	var end := Time.get_ticks_msec() + 10000
	while _states.size() <= from and Time.get_ticks_msec() < end:
		await get_tree().create_timer(0.25).timeout
	if _states.size() <= from:
		return {}
	return _states[from]


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
