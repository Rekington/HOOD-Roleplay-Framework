extends Node
## Tester checks for the illegal Locksmith and Maintenance (docs/illegal_trades.md), run by parts/selftest.gd. MIT, by
## Rekington. Covers the server's modules/illegal_trades.gd (and its lamps in modules/power_grid.gd), and the bar they
## show through views/door_knock.gd.
##
## Inert for players: it only answers run_check(), and only in a --hood-rp-selftest run. The server's checks use made up
## facts and change nothing, so they also run while the switch is off.
##
##   itrade_engine   illegal_trades_selftest: every way a step goes, the numbers, both offers, the goods, a gang's marks.
##   itrade_bar      the longest label of these bars shows, has a size, is on the screen, and goes after.

const CHECKS := ["itrade_engine", "itrade_bar"]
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
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if not _on:
		return
	net.on("illegal_trades_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _out("skip", "not a selftest run")
	match check:
		"itrade_engine":
			return await _server(["itrade_judge", "itrade_numbers", "itrade_offers", "itrade_goods", "itrade_angry"])
		"itrade_bar":
			var view := _meta(&"hood_rp_door_knock")
			if view == null:
				return _out("fail", "views/door_knock.gd is not running")
			return await _bar(view)
	return _out("fail", "no illegal trade check named " + check)


func _server(wanted: Array) -> Dictionary:
	var since := _answers.size()
	if not net.request("illegal_trades_selftest", {}):
		return _out("fail", "could not ask illegal_trades_selftest (RP not active)")
	var waited := 0.0
	while _answers.size() <= since and waited < WAIT:
		await _wait(0.2)
		waited += 0.2
	if _answers.size() <= since:
		return _out("fail", "no illegal_trades_selftest_result within %.0f s" % WAIT)
	var seen: Array = []
	for row: Dictionary in _answers[since].get("results", []):
		seen.append(String(row["name"]))
		if not bool(row["ok"]):
			return _out("fail", "%s: %s" % [row["name"], row["detail"]])
	for want: String in wanted:
		if not seen.has(want):
			return _out("fail", "the server did not run " + want)
	return _out("pass", "passed on the server: " + ", ".join(PackedStringArray(seen)))


func _bar(view: Object) -> Dictionary:
	view.call(&"_on_step", {"on": true, "seconds": 20.0, "label": "Searching the flat"})
	await _wait(0.6)
	var hud := view.get(&"_hud") as Control
	if hud == null:
		return _out("fail", "there is no bar")
	var back := (view.get(&"_hud_back") as Control).get_global_rect()
	var label := view.get(&"_hud_label") as Label
	var shown: bool = hud.visible and back.size.x > 100.0 and hud.get_viewport_rect().encloses(back) \
		and label != null and String(label.text) != "" and hud.get_viewport_rect().encloses(label.get_global_rect())
	view.call(&"_on_step", {"on": false})
	if not shown or hud.visible:
		return _out("fail", "the bar is at %s, its words %s, gone after: %s" % [back, str(label.get_global_rect()) if label != null else "none", not hud.visible])
	return _out("pass", "the bar shows its words and goes")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


static func _out(status: String, detail: String) -> Dictionary:
	return {"status": status, "detail": detail, "data": {}}
