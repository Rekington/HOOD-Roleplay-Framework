extends Node
## Tester checks for Gaul Suedman and the Harbour Boys Rep at the Lucky 14 (F10.1, F10.2; server modules/lucky14_reps.gd and
## the nudge of modules/kastel_stocks.gd; this client's views/door_knock.gd shows their bar and map mark), run by
## parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. Nothing in the world is touched.
##
## Checks:
##   reps_engine   lucky14_reps_selftest: the server's rules all pass on made-up rows (events read, the book, the nudge,
##                 errands, the words).
##   reps_state    lucky14_reps_state: the answer has its fields, only this player's own numbers, and nothing while off.

const CHECKS := ["reps_engine", "reps_state"]
const ENGINE_CHECKS := ["reps_reading", "reps_book", "reps_nudge", "reps_errand", "reps_words"]
const FIELDS := ["errand", "marks", "on", "rep", "standing", "suedman"]
const ERRAND_FIELDS := ["kind", "left", "step", "steps", "text"]
const FEATURE := "lucky14_reps"
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0

var net: Node
var _on := false
var _engine: Array = []
var _states: Array = []


func setup(_hood, net_in: Node) -> void:
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("lucky14_reps_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))
		net.on("lucky14_reps_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return {"status": "skip", "detail": "not a selftest run", "data": {}}
	match check:
		"reps_engine":
			return await _check_engine()
		"reps_state":
			return await _check_state()
	return _done(["no such check"], "")


func _check_engine() -> Dictionary:
	var got: Variant = await _ask("lucky14_reps_selftest", _engine)
	if not got is Dictionary:
		return _done([String(got)], "")
	var bad: Array = []
	var seen: Array = []
	for r: Variant in (got as Dictionary).get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			bad.append("%s: %s" % [r.get("name", ""), r.get("detail", "")])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks" % seen.size())


func _check_state() -> Dictionary:
	var got: Variant = await _ask("lucky14_reps_state", _states)
	if not got is Dictionary:
		return _done([String(got)], "")
	var state: Dictionary = got
	var bad: Array = []
	var keys: Array = state.keys()
	keys.sort()
	if keys != FIELDS:
		bad.append("fields %s, not %s" % [str(keys), str(FIELDS)])
	var on: bool = net.feature_on(FEATURE)
	if bool(state.get("on", false)) != on:
		bad.append("on is %s, the switch %s" % [state.get("on"), on])
	var standing := int(state.get("standing", 0))
	if standing < -100 or standing > 100 or int(state.get("marks", 0)) < 0:
		bad.append("standing %d, marks %s" % [standing, state.get("marks")])
	var errand: Variant = state.get("errand", {})
	if not errand is Dictionary:
		bad.append("errand is %s" % str(errand))
	elif not (errand as Dictionary).is_empty():
		var ek: Array = (errand as Dictionary).keys()
		ek.sort()
		if ek != ERRAND_FIELDS:
			bad.append("errand fields %s" % str(ek))
	if not on and (standing != 0 or (errand is Dictionary and not (errand as Dictionary).is_empty())):
		bad.append("numbers sent while the switch is off")
	return _done(bad, "on %s, standing %d" % [on, standing])


## Asks once and waits for the answer: the Dictionary, or why not as a String.
func _ask(channel: String, into: Array) -> Variant:
	var since := into.size()
	if not net.request(channel, {}):
		return "could not ask (RP not active)"
	var waited := 0.0
	while into.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if into.size() <= since:
		return "no answer within %.0f s" % WAIT
	return into[since]


func _done(bad: Array, detail: String) -> Dictionary:
	if bad.is_empty():
		return {"status": "pass", "detail": detail, "data": {}}
	return {"status": "fail", "detail": "; ".join(bad), "data": {}}
