extends Node
## Tester checks for the power callouts (F9.3; server modules/power_callouts.gd, this client's parts/power_callouts.gd), run
## by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. No fault is made, nobody is paid.
##
## Checks:
##   callout_engine   power_callouts_selftest: the server's rules all pass on made-up numbers and spots, and it finds
##                    stations, power boxes or pylons in this city.
##   callout_state    `power_callout` {op: state} answers power_callout_state; off duty, a repair is refused.
##   callout_hud      the repair's line and bar: visible, a size, on the screen, about half full half way; gone after.

const CHECKS := ["callout_engine", "callout_state", "callout_hud"]
const ENGINE_CHECKS := ["callouts_gap", "callouts_kind", "callouts_time", "callouts_pay", "callouts_dark", "callouts_clear",
	"callouts_unpaid", "callouts_sites"]
const HUD_FIELDS: Array[StringName] = [&"_working", &"_hud", &"_label", &"_back", &"_fill"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "power_callouts"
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
		net.on("power_callouts_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))
		net.on("power_callout_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return {"status": "skip", "data": {}, "detail": "not a selftest run"}
	match check:
		"callout_engine":
			return await _check_engine()
		"callout_state":
			return await _check_state()
		"callout_hud":
			return await _check_hud()
	return _done(["no such check"], "")


## parts/power_callouts.gd
func _part() -> Node:
	for node: Node in get_parent().get_children():
		var script: Script = node.get_script()
		if script != null and script.resource_path.get_file() == "power_callouts.gd":
			return node
	return null


func _wait(list: Array, since: int) -> bool:
	var waited := 0.0
	while list.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	return list.size() > since


func _check_engine() -> Dictionary:
	if not net.feature_on(FEATURE):
		return {"status": "skip", "data": {}, "detail": "power_callouts is off on this server"}
	var since := _engine.size()
	if not net.request("power_callouts_selftest", {}):
		return _done(["could not ask (RP not active)"], "")
	if not await _wait(_engine, since):
		return _done(["no answer within %.0f s" % WAIT], "")
	var bad: Array = []
	var seen: Array = []
	var sites := ""
	for r: Dictionary in _engine[since].get("results", []):
		seen.append(String(r["name"]))
		if String(r["name"]) == "callouts_sites":
			sites = String(r["detail"])
		if not bool(r["ok"]):
			bad.append("%s: %s" % [r["name"], r["detail"]])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks, %s" % [seen.size(), sites])


func _check_state() -> Dictionary:
	var since := _states.size()
	if not net.request("power_callout", {"op": "state"}):
		return _done(["could not ask (RP not active)"], "")
	if not await _wait(_states, since):
		return _done(["no power_callout_state within %.0f s" % WAIT], "")
	var first: Dictionary = _states[since]
	var on: bool = net.feature_on(FEATURE) and net.feature_on("power_grid")
	var bad: Array = []
	if bool(first.get("feature", false)) != on:
		bad.append("feature says %s, the switches %s" % [first.get("feature"), on])
	for key: String in ["feature", "duty", "rows", "working", "refused"]:
		if not first.has(key):
			bad.append("no %s in the answer" % key)
	if on and not bool(first.get("duty", false)):
		await get_tree().create_timer(0.5, true, false, true).timeout
		since = _states.size()
		net.request("power_callout", {"op": "repair", "id": "nothing"})
		if not await _wait(_states, since):
			bad.append("no answer to a repair")
		elif String((_states[since] as Dictionary).get("refused", "")) == "":
			bad.append("a repair off duty was not refused")
		elif not ((_states[since] as Dictionary).get("working") as Dictionary).is_empty():
			bad.append("a repair off duty runs")
	return _done(bad, "%d faults open" % (first.get("rows", []) as Array).size())


func _check_hud() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/power_callouts.gd is not there"], "")
	var held := {}   # its own, put back below
	for field: StringName in HUD_FIELDS:
		held[field] = part.get(field)
	var root: Control = part.call(&"_make_hud")   # a scratch one: the player's own may be hidden with the rest of the screen
	var layer := CanvasLayer.new()
	layer.add_child(root)
	get_tree().root.add_child(layer)
	part.call(&"_on_state", {"feature": true, "duty": true, "rows": [], "working": {"id": "x1", "seconds": 40.0, "left": 20.0},
		"refused": ""})
	await get_tree().process_frame
	await get_tree().process_frame
	var bad: Array = []
	var screen := root.get_viewport_rect()
	for name_of: String in ["_label", "_back", "_fill"]:
		var control: Control = part.get(StringName(name_of))
		if not control.is_visible_in_tree():
			bad.append("%s is not visible" % name_of)
		elif control.size.x < 4.0 or control.size.y < 4.0:
			bad.append("%s has the size %s" % [name_of, control.size])
		elif not screen.encloses(control.get_global_rect()):
			bad.append("%s is off the screen: %s" % [name_of, control.get_global_rect()])
	var back: Control = part.get(&"_back")
	var fill: Control = part.get(&"_fill")
	if fill.size.x < back.size.x * 0.4 or fill.size.x > back.size.x * 0.65:
		bad.append("half way shows %.0f of %.0f" % [fill.size.x, back.size.x])
	part.call(&"_on_state", {"feature": true, "duty": false, "rows": [], "working": {}, "refused": ""})
	if root.visible:
		bad.append("it stays on the screen")
	layer.queue_free()
	for field: StringName in HUD_FIELDS:
		part.set(field, held[field])
	part.call(&"_show")
	net.request("power_callout", {"op": "state"})   # the real duty and spots back
	return _done(bad, "a repair half done")


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
