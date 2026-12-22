extends Node
## Tester checks for the people of the city (step 4), run by parts/selftest.gd. MIT, by Rekington. Same shape as
## parts/selftest_witnesses.gd. Server: modules/people_hurt.gd (docs/people_hurt.md), which also runs the checks of
## modules/city_people.gd (docs/city_people.md). Client: views/people_hurt.gd. The fares are taxi.gd's own check
## (cabbie_own_rule), what a Local keeps in mind is witness_engine's.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The server's checks use scratch data and change nothing, so they also run while the switches are off.
##
## Checks (city_people_selftest):
##   people_wounds    the wound table: cars never kill, fists knock out, one roll for a gun, a blade or a blast; what a hit
##                    is; and that nothing runs while `people_hurt` is off
##   people_favour    the favour: what the text says and leaves out, who settles it, and that it pays once
##   people_street    only Locals on the street: the switch, one home one person
##   people_help      people_hurt help from somebody who is no medic, or stands at nobody, starts nothing
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["people_wounds", "people_favour", "people_street", "people_help"]
const WANTED := {"people_wounds": ["hurt_wounds", "hurt_kinds", "hurt_switch"], "people_favour": ["hurt_words", "hurt_favour"],
	"people_street": ["people_switch", "people_homes"]}
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0
const GAP := 3.2   # the server answers one ask per 3 s

var hood
var net: Node
var _on := false
var _answers: Array = []
var _bars: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("city_people_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))
	net.on("territory_step", func(d: Variant) -> void:
		if d is Dictionary:
			_bars.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if WANTED.has(check):
		await get_tree().create_timer(GAP, true, false, true).timeout
		return await _check(WANTED[check])
	if check == "people_help":
		return await _check_help()
	return _fail("no people check named " + check)


## The tester is no medic at an injured person: no bar may start.
func _check_help() -> Dictionary:
	var since := _bars.size()
	if not net.request("people_hurt", {"op": "help"}):
		return _fail("could not ask people_hurt (RP not active)")
	await get_tree().create_timer(1.5, true, false, true).timeout
	for bar: Dictionary in _bars.slice(since):
		if bool(bar.get("on", false)):
			return _fail("a bar started with nobody hurt", bar)
	return _pass("nothing starts without somebody hurt and a medic")


func _check(wanted: Array) -> Dictionary:
	var since := _answers.size()
	if not net.request("city_people_selftest", {}):
		return _fail("could not ask city_people_selftest (RP not active)")
	if not await _wait_for(_answers, since):
		return _fail("no city_people_selftest_result within %.0f s (server without modules/people_hurt.gd?)" % WAIT)
	var d: Dictionary = _answers[since]
	var found := {}
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			found[String((r as Dictionary).get("name", ""))] = r
	var details: Array = []
	for want: String in wanted:
		if not found.has(want):
			return _fail("the server did not run %s" % want, d)
		var row: Dictionary = found[want]
		if not bool(row.get("ok", false)):
			return _fail("%s: %s" % [want, row.get("detail", "")], d)
		details.append(String(row.get("detail", "")))
	return _pass(details[0] if details.size() == 1 else "the server's people checks all pass: %s" % ", ".join(
		PackedStringArray(wanted)), d)


func _wait_for(list: Array, since: int) -> bool:
	var waited := 0.0
	while list.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	return list.size() > since


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
