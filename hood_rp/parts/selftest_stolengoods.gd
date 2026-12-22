extends Node
## Tester checks for stolen goods at the pawn shop (J49; server modules/stolen_goods.gd, docs/stolen_goods.md), run by
## parts/selftest.gd. MIT, by Rekington. Same shape as parts/selftest_pawnbox.gd. No window of its own, so no window
## checks: the pawnbroker answers in the game's talk sheet.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Skips while `stolen_goods` is off.
##
## Checks (both read one stolen_goods_selftest answer; scratch data on the server, no sale and no police call):
##   stolen_engine   the three answers, the cooldown, no reroll, one call, the owner, one mark per theft, the record
##                   after a restart, the safe, worn pieces, what the counter and the Market never buy
##   stolen_mark     the mark in real pockets: the patch is live, stacks, splits, storage, a save and a load
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := {
	"stolen_engine": ["stolen_three_answers", "stolen_cooldown", "stolen_no_reroll", "stolen_one_call", "stolen_owner",
		"stolen_one_theft", "stolen_record_restart", "stolen_safe", "stolen_worn", "stolen_counter", "stolen_market_refused"],
	"stolen_mark": ["stolen_key_patch", "stolen_stacks", "stolen_split", "stolen_storage", "stolen_save"]}
const FEATURE := "stolen_goods"
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0

var hood
var net: Node
var _on := false
var _answers: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("stolen_goods_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _result("skip", "not a selftest run")
	if not net.feature_on(FEATURE):
		return _result("skip", "stolen_goods is off on the server")
	if _answers.is_empty():
		if not net.request("stolen_goods_selftest", {}):
			return _result("fail", "could not ask stolen_goods_selftest (RP not active)")
		var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
		while _answers.is_empty() and Time.get_ticks_msec() < until:
			await get_tree().create_timer(0.1, true, false, true).timeout
	if _answers.is_empty():
		return _result("fail", "no stolen_goods_selftest_result within %.0f s" % WAIT)
	var d: Dictionary = _answers[0]
	var seen := {}
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			seen[String((r as Dictionary).get("name", ""))] = r
	for want: String in CHECKS[check]:
		if not seen.has(want):
			return _result("fail", "the server did not run %s" % want, d)
		if not bool((seen[want] as Dictionary).get("ok", false)):
			return _result("fail", "%s: %s" % [want, (seen[want] as Dictionary).get("detail", "")], d)
	return _result("pass", "all pass: %s" % ", ".join(PackedStringArray(CHECKS[check])), d)


func _result(status: String, detail: String, data: Variant = {}) -> Dictionary:
	return {"status": status, "detail": detail, "data": data}
