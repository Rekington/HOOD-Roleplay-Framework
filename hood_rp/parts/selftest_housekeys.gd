extends Node
## Tester checks for house keys (M9; server modules/house_keys.gd, this client's parts/house_keys.gd and the Keys screen of
## views/lease_window.gd), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. No key is cut, no lock changed.
##
## Checks:
##   housekey_engine  house_keys_selftest: the server's checks pass on scratch tables (a key opens its home only, new locks
##                    and an ended lease kill keys, a renewal does not, the most keys per home, only the holder cuts keys or
##                    changes locks, the item's words name no place).
##   housekey_item    the item is registered with the server's fields and has its own picture.
##   housekey_hud     the bar while a key is cut: visible, a size, on the screen, half full at half; gone after.
##   housekey_view    the Leases app's Keys screen with a made-up home: the button, each key by number, every row visible.

const CHECKS := ["housekey_engine", "housekey_item", "housekey_hud", "housekey_view"]
const ENGINE_CHECKS := ["housekey_live", "housekey_locks", "housekey_lease_end", "housekey_cap", "housekey_holder_only",
	"housekey_words"]
const HUD_FIELDS: Array[StringName] = [&"_step", &"_hud", &"_label", &"_back", &"_fill"]
## Files these cover besides house_keys.gd, for tools/tester/pick_checks.py.
const COVERS := ["house_keys.gd", "lease_window.gd", "door_key.gd", "leases.gd", "contraband.gd", "cases_counter.gd"]
const ITEM_ID := &"hood_rp_house_key"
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
		net.on("house_keys_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return {"status": "skip", "detail": "not a selftest run", "data": {}}
	match check:
		"housekey_engine":
			return await _check_engine()
		"housekey_item":
			return _check_item()
		"housekey_hud":
			return await _check_hud()
		"housekey_view":
			return await _check_view()
	return _done(["no such check"], "")


func _part() -> Node:
	for node: Node in get_parent().get_children():
		var script: Script = node.get_script()
		if script != null and script.resource_path.get_file() == "house_keys.gd":
			return node
	return null


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("house_keys_selftest", {}):
		return _done(["could not ask (RP not active)"], "")
	var waited := 0.0
	while _engine.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.size() <= since:
		return _done(["no answer within %.0f s" % WAIT], "")
	var bad: Array = []
	var seen: Array = []
	for r: Variant in (_engine[since] as Dictionary).get("results", []):
		if not r is Dictionary:
			continue
		seen.append(str((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			bad.append("%s: %s" % [r.get("name", "?"), r.get("detail", "")])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks" % seen.size())


func _check_item() -> Dictionary:
	var bad: Array = []
	var part := _part()
	if part == null:
		return _done(["parts/house_keys.gd is not there"], "")
	var item: Variant = ItemDB.get_item(ITEM_ID)
	if item == null:
		return _done(["the item is not registered"], "")
	var fields: Dictionary = (part.get_script() as GDScript).get_script_constant_map().get("ITEM_FIELDS", {})
	if String((item as Object).get(&"display_name")) != String(fields.get("display_name", "?")) or int((item as Object).get(&"max_stack")) != 1:
		bad.append("the item is %s, %d to a slot" % [(item as Object).get(&"display_name"), int((item as Object).get(&"max_stack"))])
	var picture := (get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("assets/items/%s.png" % ITEM_ID)
	if not FileAccess.file_exists(picture):
		bad.append("no picture at %s" % picture)
	elif not (item as Object).get(&"icon") is ImageTexture:
		bad.append("the item does not show its picture")
	if (part.call(&"menu_entries", 0, &"hood_rp_phone") as Array).size() != 0:
		bad.append("Look at key is offered on another item")
	return _done(bad, String(fields.get("display_name", "?")))


func _check_hud() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/house_keys.gd is not there"], "")
	var held := {}
	for field: StringName in HUD_FIELDS:
		held[field] = part.get(field)
	var root: Control = part.call(&"_make_hud")
	var layer := CanvasLayer.new()
	layer.add_child(root)
	get_tree().root.add_child(layer)
	part.call(&"_on_step", {"on": true, "seconds": 10.0, "done": 0.5, "label": "Cutting a key", "stop": "walk away to stop"})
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
	if fill.size.x < back.size.x * 0.45 or fill.size.x > back.size.x * 0.7:
		bad.append("half done shows %.0f of %.0f" % [fill.size.x, back.size.x])
	part.call(&"_on_step", {"on": false})
	if root.visible:
		bad.append("it stays on the screen")
	layer.queue_free()
	for field: StringName in HUD_FIELDS:
		part.set(field, held[field])
	part.call(&"_show")
	return _done(bad, "a step")


func _check_view() -> Dictionary:
	var part := _part()
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var view: Variant = (views as Dictionary).get("lease_window") if views is Dictionary else null
	if part == null or not view is Object or not (view as Object).has_method(&"_open_keys"):
		return _done(["parts/house_keys.gd or the Keys screen of views/lease_window.gd is not there"], "")
	var states: Dictionary = part.get(&"_states")
	var was: Variant = states.get("selftest_home")
	states["selftest_home"] = {"property_id": "selftest_home", "on": true, "mine": true, "max": 3, "copy_price": 40,
		"locks_price": 150, "locks_seconds": 30, "keys": [{"no": 1, "made_text": "cut 2 days ago"}, {"no": 3, "made_text": "cut just now"}]}
	(part.get(&"_asked") as Dictionary)["selftest_home"] = Time.get_ticks_msec()   # no question to the server for it
	var rows: Array = part.call(&"fill_keys", "selftest_home", view.get(&"_Row"))
	var text := String(part.call(&"keys_text", "selftest_home"))
	if was == null:
		states.erase("selftest_home")
	else:
		states["selftest_home"] = was
	(part.get(&"_asked") as Dictionary).erase("selftest_home")
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(300, 0)
	var layer := CanvasLayer.new()
	layer.add_child(box)
	get_tree().root.add_child(layer)
	for c: Variant in rows:
		box.add_child(c as Control)
	await get_tree().process_frame
	await get_tree().process_frame
	var said := PackedStringArray()
	var bad: Array = []
	for c: Variant in rows:
		var control := c as Control
		for node: Node in [control] + control.find_children("*", "", true, false):
			if node is Label:
				said.append((node as Label).text)
			elif node is Button:
				said.append((node as Button).text)
		if not control.is_visible_in_tree() or control.size.x < 4.0 or control.size.y < 4.0:
			bad.append("%s has the size %s" % [control.name, control.size])
	layer.queue_free()
	var all := " | ".join(said)
	for want: String in ["Change the locks", "Key No. 1", "Key No. 3", "cut 2 days ago", "2 of 3"]:
		if not all.contains(want):
			bad.append("no \"%s\" (said: %s)" % [want, all.left(300)])
	if text != "2 of 3 out":
		bad.append("the row says %s" % text)
	return _done(bad, "%d rows" % rows.size())


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
