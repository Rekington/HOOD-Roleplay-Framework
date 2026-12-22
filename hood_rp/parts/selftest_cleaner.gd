extends Node
## Tester checks for the cleaner (F9.2; server modules/cleaner.gd, client views/cleaner.gd), run by parts/selftest.gd.
## MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. Nothing is bagged.
##
## Checks:
##   cleaner_engine  cleaner_selftest: the server's own checks all pass (refusals, hold times and states, coins, the
##                   kit's bags, settings, the kit item).
##   cleaner_shared  the shared value `cleaner` is {on, busy} and `on` follows the switch.
##   cleaner_hud     the bar and its line: visible, a size, on the screen, about half full at half; gone after.
##   cleaner_menu    BODY BAG and STOP THEM are on the Z ring's list while the switch is on, the body hook is set, and
##                   neither is offered to us without a kit or a cleaner in front.
##   cleaner_item    the Body Bag Kit is registered here with the server's fields and has its own picture.

const CHECKS := ["cleaner_engine", "cleaner_shared", "cleaner_hud", "cleaner_menu", "cleaner_item"]
const ENGINE_CHECKS := ["cleaner_refusals", "cleaner_hold", "cleaner_numbers", "cleaner_item"]
const HUD_FIELDS: Array[StringName] = [&"_step", &"_hud", &"_label", &"_back", &"_fill"]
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
		net.on("cleaner_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"cleaner_engine":
			return await _check_engine()
		"cleaner_shared":
			return _check_shared()
		"cleaner_hud":
			return await _check_hud()
		"cleaner_menu":
			return _check_menu()
		"cleaner_item":
			return _check_item()
	return _done(["no such check"], "")


## views/cleaner.gd
func _view() -> Node:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	return (views as Dictionary).get("cleaner") if views is Dictionary else null


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("cleaner_selftest", {}):
		return _done(["could not ask (RP not active)"], "")
	var waited := 0.0
	while _engine.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.size() <= since:
		return _done(["no answer within %.0f s" % WAIT], "")
	var bad: Array = []
	var seen: Array = []
	for r: Dictionary in _engine[since].get("results", []):
		seen.append(String(r["name"]))
		if not bool(r["ok"]):
			bad.append("%s: %s" % [r["name"], r["detail"]])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks" % seen.size())


func _check_shared() -> Dictionary:
	var value: Variant = net.shared("cleaner", null)
	if value == null:
		return _done([], "not shared yet (an older server)") if not net.feature_on("cleaner") else _done(["nothing shared while on"], "")
	if not value is Dictionary or not (value as Dictionary).get("busy") is Array or not (value as Dictionary).get("on") is bool:
		return _done(["the shared value is %s" % str(value)], "")
	var bad: Array = []
	if bool((value as Dictionary)["on"]) != net.feature_on("cleaner"):
		bad.append("on says %s, the switch %s" % [(value as Dictionary)["on"], net.feature_on("cleaner")])
	return _done(bad, "%d at work" % ((value as Dictionary)["busy"] as Array).size())


func _check_hud() -> Dictionary:
	var view := _view()
	if view == null:
		return _done(["views/cleaner.gd is not there"], "")
	var held := {}
	for field: StringName in HUD_FIELDS:
		held[field] = view.get(field)
	var root: Control = view.call(&"_make_hud")   # a scratch one: the player's own may be hidden with the rest of the screen
	var layer := CanvasLayer.new()
	layer.add_child(root)
	get_tree().root.add_child(layer)
	view.call(&"_on_step", {"on": true, "seconds": 20.0, "done": 0.5, "label": "Bagging the body", "stop": "move to stop"})
	await get_tree().process_frame
	await get_tree().process_frame
	var bad: Array = []
	var screen := root.get_viewport_rect()
	for name_of: String in ["_label", "_back", "_fill"]:
		var control: Control = view.get(StringName(name_of))
		if not control.is_visible_in_tree():
			bad.append("%s is not visible" % name_of)
		elif control.size.x < 4.0 or control.size.y < 4.0:
			bad.append("%s has the size %s" % [name_of, control.size])
		elif not screen.encloses(control.get_global_rect()):
			bad.append("%s is off the screen: %s" % [name_of, control.get_global_rect()])
	var back: Control = view.get(&"_back")
	var fill: Control = view.get(&"_fill")
	if fill.size.x < back.size.x * 0.45 or fill.size.x > back.size.x * 0.7:
		bad.append("half done shows %.0f of %.0f" % [fill.size.x, back.size.x])
	if not String((view.get(&"_label") as Label).text).contains("BAGGING"):
		bad.append("the line reads %s" % (view.get(&"_label") as Label).text)
	view.call(&"_on_step", {"on": false})
	if root.visible:
		bad.append("it stays on the screen")
	layer.queue_free()
	for field: StringName in HUD_FIELDS:
		view.set(field, held[field])
	view.call(&"_show")
	return _done(bad, "a step and its bar")


func _check_menu() -> Dictionary:
	var menu: Object = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	var view := _view()
	if menu == null or view == null:
		return _done(["no Z ring or no views/cleaner.gd"], "")
	var bad: Array = []
	var actions: Variant = menu.get(&"_actions")
	var hooks: Variant = menu.get(&"_no_target")
	if not actions is Dictionary or not (actions as Dictionary).has("cleaner_bag") or not (actions as Dictionary).has("cleaner_stop"):
		bad.append("BODY BAG or STOP THEM is not registered")
	if not hooks is Dictionary or not (hooks as Dictionary).has("cleaner"):
		bad.append("no Z hook for a body")
	var shown: Array = (menu.call(&"entries", "player") as Array).map(func(e: Dictionary) -> String: return String(e.get("id", "")))
	var has_kit := bool(view.call(&"_has_kit"))
	if not net.feature_on("cleaner") and (shown.has("cleaner_bag") or shown.has("cleaner_stop")):
		bad.append("offered while the switch is off")
	if net.feature_on("cleaner") and shown.has("cleaner_bag") != has_kit and not bool(menu.call(&"police_phone")):
		bad.append("BODY BAG shown %s with a kit %s" % [shown.has("cleaner_bag"), has_kit])
	if bool(view.call(&"_busy", 0)):
		bad.append("nobody counts as bagging")
	return _done(bad, "kit carried: %s" % has_kit)


func _check_item() -> Dictionary:
	var view := _view()
	if view == null:
		return _done(["views/cleaner.gd is not there"], "")
	var constants: Dictionary = (view.get_script() as Script).get_script_constant_map()
	var id: StringName = constants["KIT_ITEM"]
	var item: ItemData = ItemDB.get_item(id)
	var bad: Array = []
	if item == null:
		return _done(["the kit is not registered"], "")
	var fields: Dictionary = constants["KIT_FIELDS"]
	if String(item.display_name) != String(fields["display_name"]) or int(item.max_stack) != 1 \
			or int(item.buy_price) != int(fields["buy_price"]) or int(item.sell_value) != int(fields["sell_value"]):
		bad.append("fields: %s, %d, $%d, $%d" % [item.display_name, item.max_stack, item.buy_price, item.sell_value])
	if not ItemDB.is_contraband(id):
		bad.append("not contraband")
	if item.icon == null:
		bad.append("no picture")
	return _done(bad, String(item.display_name))


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
