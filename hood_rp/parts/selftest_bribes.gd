extends Node
## Tester checks for offering cash to an officer (F10.5; server hood_rp_server modules/police_bribes.gd, client
## views/police_bribes.gd), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. Nothing is offered or paid.
##
## Checks:
##   bribe_engine  police_bribes_selftest: the server's own checks all pass (refusals, the steps, the parts of the cash,
##                 the chances with Persuasion, the bank, the city, the record, the hooks into other modules).
##   bribe_window  the three screens of views/police_bribes.gd drawn into a scratch box: every button and line visible,
##                 with a size, on the screen; no word names a bribe.
##   bribe_menu    OFFER CASH is on the Z ring's INTERACT list, and shown only while the switch is on.

const CHECKS := ["bribe_engine", "bribe_window", "bribe_menu"]
const ENGINE_CHECKS := ["bribes_rules", "bribes_steps", "bribes_parts", "bribes_chance", "bribes_bank", "bribes_calm",
	"bribes_record", "bribes_hooks"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0

var net: Node
var _on := false
var _engine: Array = []


func setup(_hood, net_in: Node) -> void:
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("police_bribes_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"bribe_engine":
			return await _check_engine()
		"bribe_window":
			return await _check_window()
		"bribe_menu":
			return _check_menu()
	return _done(["no such check"], "")


## views/police_bribes.gd
func _view() -> Node:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	return (views as Dictionary).get("police_bribes") if views is Dictionary else null


func _check_engine() -> Dictionary:
	_engine.clear()
	if not net.request("police_bribes_selftest", {}):
		return _done(["RP is not active"], "")
	var waited := 0.0
	while _engine.is_empty() and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.is_empty():
		return _done(["no answer within %.0f s" % WAIT], "")
	var answer: Dictionary = _engine.back()
	var bad: Array = []
	var seen: Array = []
	for r: Variant in answer.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(str((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			bad.append("%s: %s" % [(r as Dictionary).get("name"), (r as Dictionary).get("detail")])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks, switch %s" % [seen.size(), "on" if bool(answer.get("on", false)) else "off"])


func _check_window() -> Dictionary:
	var view := _view()
	if view == null:
		return _done(["views/police_bribes.gd is not there"], "")
	var held := [view.get(&"_view"), view.get(&"_box"), view.get(&"_field")]
	var bad: Array = []
	var screens := {"offer": [{"view": "offer", "to": 0}, ["HOLD OUT"]],
		"waiting": [{"view": "waiting", "id": "selftest", "amount": 500, "to": "Somebody"}, ["PUT IT AWAY"]],
		"asked": [{"view": "asked", "id": "selftest", "amount": 500, "from": "Somebody"}, ["TAKE", "REFUSE", "REPORT IT"]]}
	for key: String in screens:
		var box := VBoxContainer.new()
		box.custom_minimum_size = Vector2(380, 0)
		var layer := CanvasLayer.new()
		layer.add_child(box)
		get_tree().root.add_child(layer)
		view.set(&"_box", box)
		view.set(&"_view", (screens[key][0] as Dictionary).duplicate())
		view.call(&"_draw")
		await get_tree().process_frame
		await get_tree().process_frame
		var screen := box.get_viewport_rect()
		var buttons: Array = []
		for c: Node in box.find_children("*", "", true, false):
			if not c is Control:
				continue
			var control := c as Control
			var words := ""
			if control is Button:
				words = (control as Button).text
				buttons.append(words)
			elif control is Label:
				words = (control as Label).text
			if words.to_lower().contains("bribe"):
				bad.append("%s says %s" % [key, words])
			if not (control is Button or control is Label or control is LineEdit):
				continue
			if not control.is_visible_in_tree() or control.size.x < 4.0 or control.size.y < 4.0:
				bad.append("%s: %s has the size %s" % [key, control.name, control.size])
			elif not screen.encloses(control.get_global_rect()):
				bad.append("%s: %s is off the screen" % [key, control.name])
		for want: String in screens[key][1]:
			if not buttons.any(func(t: Variant) -> bool: return str(t).to_upper() == want):
				bad.append("%s has no %s (has %s)" % [key, want, ", ".join(PackedStringArray(buttons.map(func(t: Variant) -> String: return str(t))))])
		layer.queue_free()
	view.set(&"_view", held[0])
	view.set(&"_box", held[1])
	view.set(&"_field", held[2])
	return _done(bad, "offer, waiting and asked screens")


func _check_menu() -> Dictionary:
	var menu: Object = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu == null:
		return _done(["no Z ring"], "")
	var bad: Array = []
	var actions: Variant = menu.get(&"_actions")
	if not actions is Dictionary or not (actions as Dictionary).has("offer_cash"):
		bad.append("OFFER CASH is not registered")
	elif String(((actions as Dictionary)["offer_cash"] as Dictionary).get("label", "")) != "OFFER CASH":
		bad.append("the label is %s" % ((actions as Dictionary)["offer_cash"] as Dictionary).get("label", ""))
	var shown: Array = (menu.call(&"entries", "player") as Array).map(func(e: Dictionary) -> String: return String(e.get("id", "")))
	if not net.feature_on("police_bribes") and shown.has("offer_cash"):
		bad.append("offered while the switch is off")
	return _done(bad, "switch %s" % ("on" if net.feature_on("police_bribes") else "off"))


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
