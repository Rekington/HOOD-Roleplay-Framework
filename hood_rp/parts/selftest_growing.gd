extends Node
## Tester checks for growing coca (F12.2; server hood_rp_server modules/growing.gd, client parts/growing.gd), run by
## parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. Nothing is planted or bought.
##
## Checks:
##   growing_engine  growing_selftest: the server's own checks all pass (items, refusals, the crop and the rack's kind
##                   kept in the save states of scratch pots and racks, numbers, blueprints, the drug list, the hooks).
##   growing_item    the five coca items are registered here with the server's fields, are contraband and have their
##                   own pictures.
##   growing_hud     the bar and its line: visible, a size, on the screen, about half full at half; gone after.
##   growing_look    the coca green goes on a scratch plant's meshes and comes off again, and a scratch pot and rack
##                   of ours carry the crop and the kind (hood_rp's patches on canabis_pot.gd and canabis_dry_rack.gd).

## The patches these checks stand on (hood_rp and hood_rp_server mod.json): the pot's growing_pot.gd and
## growing_pot_load.gd, the server's growing_harvest.gd, growing_hang.gd and growing_collect.gd.
const PATCHES := ["growing_pot.gd", "growing_pot_load.gd", "growing_harvest.gd", "growing_hang.gd", "growing_collect.gd"]
const CHECKS := ["growing_engine", "growing_item", "growing_hud", "growing_look"]
const ENGINE_CHECKS := ["growing_items", "growing_refusals", "growing_pot_save", "growing_rack_save", "growing_numbers",
	"growing_hooks"]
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
		net.on("growing_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"growing_engine":
			return await _check_engine()
		"growing_item":
			return await _check_item()
		"growing_hud":
			return await _check_hud()
		"growing_look":
			return _check_look()
	return _done(["no such check"], "")


## parts/growing.gd
func _view() -> Node:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	return (views as Dictionary).get("growing") if views is Dictionary else null


func _ask_engine() -> Dictionary:
	if _engine.is_empty() or not _engine.back() is Dictionary:
		var since := _engine.size()
		if not net.request("growing_selftest", {}):
			return {}
		var waited := 0.0
		while _engine.size() <= since and waited < WAIT:
			await get_tree().create_timer(0.2, true, false, true).timeout
			waited += 0.2
		if _engine.size() <= since:
			return {}
	return _engine.back()


func _check_engine() -> Dictionary:
	_engine.clear()
	var answer: Dictionary = await _ask_engine()
	if answer.is_empty():
		return _done(["no answer within %.0f s (or RP not active)" % WAIT], "")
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
	return _done(bad, "%d checks" % seen.size())


func _check_item() -> Dictionary:
	var view := _view()
	if view == null:
		return _done(["parts/growing.gd is not there"], "")
	var ours: Dictionary = (view.get_script() as Script).get_script_constant_map()["ITEMS"]
	var answer: Dictionary = await _ask_engine()
	var theirs: Variant = answer.get("items")
	var bad: Array = []
	if theirs is Dictionary:
		for id: String in ours:
			var row: Variant = (theirs as Dictionary).get(id)
			if not row is Dictionary or not (row as Dictionary).get("fields") is Dictionary:
				bad.append("the server has no %s" % id)
				continue
			var given: Dictionary = (row as Dictionary)["fields"]
			for key: String in ours[id]["fields"]:
				var want: Variant = ours[id]["fields"][key]
				var got: Variant = given.get(key)
				var same: bool = (got is bool and bool(got) == bool(want)) if want is bool else \
					((got is int or got is float) and int(got) == int(want)) if want is int else str(got) == str(want)
				if not same:
					bad.append("%s %s: here %s, the server %s" % [id, key, want, got])
	for id: String in ours:
		var item: ItemData = ItemDB.get_item(StringName(id))
		var fields: Dictionary = ours[id]["fields"]
		if item == null:
			bad.append("%s is not registered" % id)
			continue
		if item.display_name != String(fields["display_name"]) or item.sell_value != int(fields["sell_value"]) \
				or item.max_stack != int(fields["max_stack"]):
			bad.append("%s: %s, $%d, %d" % [id, item.display_name, item.sell_value, item.max_stack])
		if not ItemDB.is_contraband(StringName(id)):
			bad.append("%s is not contraband" % id)
		if item.icon == null:
			bad.append("%s has no picture" % id)
	return _done(bad, "%d items%s" % [ours.size(), "" if theirs is Dictionary else ", the server sent none"])


func _check_hud() -> Dictionary:
	var view := _view()
	if view == null:
		return _done(["parts/growing.gd is not there"], "")
	var held := {}
	for field: StringName in HUD_FIELDS:
		held[field] = view.get(field)
	var root: Control = view.call(&"_make_hud")   # a scratch one: the player's own may be hidden with the rest of the screen
	var layer := CanvasLayer.new()
	layer.add_child(root)
	get_tree().root.add_child(layer)
	view.call(&"_on_step", {"on": true, "seconds": 20.0, "done": 0.5, "label": "Planting the cutting", "stop": "move to stop"})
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
	if not String((view.get(&"_label") as Label).text).contains("PLANTING"):
		bad.append("the line reads %s" % (view.get(&"_label") as Label).text)
	view.call(&"_on_step", {"on": false})
	if root.visible:
		bad.append("it stays on the screen")
	layer.queue_free()
	for field: StringName in HUD_FIELDS:
		view.set(field, held[field])
	view.call(&"_show")
	return _done(bad, "a step and its bar")


func _check_look() -> Dictionary:
	var view := _view()
	if view == null:
		return _done(["parts/growing.gd is not there"], "")
	var bad: Array = []
	var plant := Node3D.new()
	var leaf := MeshInstance3D.new()
	leaf.mesh = BoxMesh.new()
	plant.add_child(leaf)
	if int(view.call(&"tint", plant, true)) != 1 or leaf.material_overlay == null:
		bad.append("the green does not go on")
	if int(view.call(&"tint", plant, true)) != 0:
		bad.append("the green goes on twice")
	if int(view.call(&"tint", plant, false)) != 1 or leaf.material_overlay != null:
		bad.append("the green does not come off")
	plant.free()
	var pot := CanabisPot.new()
	if not "hood_rp_crop" in pot:
		bad.append("canabis_pot.gd has no hood_rp_crop: the growing_pot patch is missing")
	else:
		pot.set(&"hood_rp_crop", "coca")
		var state: Dictionary = pot.to_save_state()
		var again := CanabisPot.new()
		again.apply_save_state(state)
		if str(again.get(&"hood_rp_crop")) != "coca":
			bad.append("the pot's state does not carry the crop: %s" % JSON.stringify(state))
		again.free()
	pot.free()
	var rack := CanabisDryRack.new()
	rack._slots.assign([{"filled": true, "ready": false, "dry_time": 0.0, "hood_rp_kind": "coca"}])
	var rows: Array = rack.to_save_state().get("slots", [])
	if rows.is_empty() or str((rows[0] as Dictionary).get("hood_rp_kind", "")) != "coca":
		bad.append("the rack's state does not carry the kind")
	rack.free()
	return _done(bad, "green on and off, crop and kind kept")


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
