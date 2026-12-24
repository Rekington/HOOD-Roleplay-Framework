extends Node
## Tester checks for crimes against people, run by parts/selftest.gd. MIT, by Rekington. Same shape as
## parts/selftest_people.gd. Server: modules/player_crimes.gd (docs/player_crimes.md), which also runs the checks of
## modules/people_hurt.gd (clerks), modules/body_bags.gd, modules/kidnap.gd and modules/downed.gd. Client: views/kidnap.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The server's checks use scratch data and change nothing. A real blow, grab or bag needs a second player: docs/
## TESTING_handchecks.md HARM.
##
## Checks (harm_selftest):
##   harm_players   who started it, self defence, officers, a staff event, a heist's crew; grabs, bags and stolen cars
##                  through the log events the other modules write; witnesses have words for all of it
##   harm_clerks    who counts as at work, who hears of it; and a clerk's body: its longest wait, and no mark afterwards
##   harm_captive   the struggle in a car counts as on foot, and our own H sends it
##   harm_medic     a refused revive only says EMS was called when a medic is on duty
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["harm_players", "harm_clerks", "harm_captive", "harm_medic"]
const WANTED := {"harm_players": ["harm_rule", "harm_events", "harm_words", "harm_live"], "harm_clerks": ["harm_clerk", "harm_clerk_body"],
	"harm_captive": ["harm_struggle"], "harm_medic": ["harm_medic"]}
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0
const GAP := 3.2   # the server answers one ask per 3 s

var hood
var net: Node
var _on := false
var _answers: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("harm_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if WANTED.has(check):
		await get_tree().create_timer(GAP, true, false, true).timeout
		if check == "harm_captive":
			var bad := _check_keys()
			if bad != "":
				return _fail(bad)
		return await _check(WANTED[check])
	return _fail("no harm check named " + check)


## Our own side of the struggle: put in a made-up captor's car, H counts and E stays shut; out of it, neither.
func _check_keys() -> String:
	var view = Engine.get_meta(&"hood_rp_kidnap") if Engine.has_meta(&"hood_rp_kidnap") else null
	if view == null:
		return "views/kidnap.gd is not there"
	var bad: String = view.key_check()
	return bad


func _check(wanted: Array) -> Dictionary:
	var since := _answers.size()
	if not net.request("harm_selftest", {}):
		return _fail("could not ask harm_selftest (RP not active)")
	if not await _wait_for(_answers, since):
		return _fail("no harm_selftest_result within %.0f s (server without modules/player_crimes.gd?)" % WAIT)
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
	return _pass(details[0] if details.size() == 1 else "the server's checks all pass: %s" % ", ".join(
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
