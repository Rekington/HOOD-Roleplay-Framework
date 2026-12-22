extends Node
## Tester checks for the map's own computers going away (J56; server modules/map_computers.gd, parts/map_computers.gd,
## docs/map_computers.md), run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Same shape as
## parts/selftest_ledgerline.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## There is no window to check: the feature takes something away and adds no control.
##
## Checks:
##   mappc_engine   the server: the rule, a made up computer and till go and come back, the shops' computers now, the
##                  Mission Planner untouched, no item places a computer of the game.
##   mappc_world    every shop computer this player has is as the rule asks: away (nothing on the desk shown, no prompt,
##                  the desk there and solid) or whole.
##   mappc_back     a made up computer and till: the parts that were shown, and only those, come back.
##   mappc_heist    the Mission Planner in the Kastel HQ is whole and opens its window.

const CHECKS := ["mappc_engine", "mappc_world", "mappc_back", "mappc_heist"]
const ENGINE := ["rule", "there_and_back", "map", "heist", "sold"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0
const GROUP := &"store_computer"
const HEIST_GROUP := &"heist_computer"
const SCENES := ["res://scenes/props/store_computer.tscn", "res://scenes/props/store_till.tscn"]
const ON_DESK := ["Monitor", "Keyboard", "Tower", "Screen", "ScreenLight"]

var net: Node
var _on := false
var _engine: Array = []


func setup(_hood, net_in: Node) -> void:
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("map_computers_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if _part() == null:
		return _fail("parts/map_computers.gd is not loaded")
	match check:
		"mappc_engine":
			return await _check_engine()
		"mappc_world":
			return _check_world()
		"mappc_back":
			return _check_back()
		"mappc_heist":
			return _check_heist()
	return _fail("no map computer check named " + check)


func _part() -> Object:
	return Engine.get_meta(&"hood_rp_map_computers") if Engine.has_meta(&"hood_rp_map_computers") else null


func _check_engine() -> Dictionary:
	await get_tree().create_timer(0.6).timeout
	var since := _engine.size()
	net.request("map_computers_selftest", {})
	var waited := 0.0
	while waited < WAIT and _engine.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	if _engine.size() == since:
		return _fail("no map_computers_selftest_result within %.0f s" % WAIT)
	var d: Dictionary = _engine[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			return _fail("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")], d)
	for want: String in ENGINE:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_world() -> Dictionary:
	var on: bool = net.feature_on("map_computers_gone") and net.feature_on("computers")
	var run_by: Variant = net.shared("businesses", {})
	var all := 0
	var away := 0
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var id := String(node.get(&"business"))
		var want: bool = on and not (run_by is Dictionary and (run_by as Dictionary).has(id))
		var bad := _problem(node, want)
		if bad != "":
			return _fail("%s: %s" % [id, bad])
		all += 1
		if want:
			away += 1
	if all == 0:
		return _fail("this player has no shop computer at all: the game changed its scenes")
	return _pass("%d of %d shop computers are away%s" % [away, all, "" if on else " (switched off)"])


## "" when this computer is wholly away, or wholly there.
func _problem(node: Node, away: bool) -> String:
	var visual := node.get_node_or_null(^"Visual") as Node3D
	var area := node.get_node_or_null(^"Interactable") as Interactable
	if visual == null or area == null or visual.get_node_or_null(^"Monitor") == null:
		return "it has no monitor or no E volume"
	for part: String in ON_DESK:
		var piece := visual.get_node_or_null(NodePath(part)) as Node3D
		if piece != null and piece.visible == away:
			return "%s is shown: %s" % [part, piece.visible]
	if area.can_interact(null) == away:
		return "it can be used: %s" % [not away]
	if away:
		for part: String in ["Backing", "Screen"]:   # ours, from parts/computer_screen.gd
			var ours := node.get_node_or_null(NodePath(part)) as Node3D
			if ours != null and ours.visible:
				return "our own screen hangs in the air"
	var desk := visual.get_node_or_null(^"Desk") as Node3D
	var shape := node.get_node_or_null(^"Shape") as CollisionShape3D
	if desk != null and (not visual.visible or not desk.visible or shape == null or shape.disabled):
		return "its desk is not there or not solid"
	return ""


func _check_back() -> Dictionary:
	var part := _part()
	for path: String in SCENES:
		var scene := load(path) as PackedScene
		var node: Node = scene.instantiate() if scene != null else null
		if node == null:
			return _fail("%s is gone from the game" % path)
		var light := node.get_node_or_null(^"Visual/ScreenLight") as Node3D
		if light != null:
			light.visible = false   # it was dark before: it must not be lit afterwards
		part.set_away(node, true)
		part.set_away(node, true)
		var monitor := node.get_node_or_null(^"Visual/Monitor") as Node3D
		var area := node.get_node_or_null(^"Interactable") as Interactable
		var bad := ""
		if monitor == null or area == null or monitor.visible or area.enabled:
			bad = "it is not away"
		part.set_away(node, false)
		part.set_away(node, false)
		if bad == "" and (not monitor.visible or not area.enabled):
			bad = "it does not come back"
		if bad == "" and light != null and light.visible:
			bad = "a part that was hidden before came back with it"
		node.free()
		if bad != "":
			return _fail("%s: %s" % [path.get_file(), bad])
	return _pass("the computer and the till go away and come back as they were")


func _check_heist() -> Dictionary:
	var found := 0
	for node: Node in get_tree().get_nodes_in_group(HEIST_GROUP):
		found += 1
		var area := node.get_node_or_null(^"Interactable") as Interactable
		var monitor := node.get_node_or_null(^"Visual/Monitor") as Node3D
		if area == null or monitor == null or not area.enabled or not monitor.visible \
				or area.opens_window != &"mission_planner":
			return _fail("the Mission Planner is not whole")
	if found == 0:
		return _skip("no Mission Planner on this player's side")
	return _pass("the Mission Planner is whole and opens its window")


# ------------------------------------------------------------------ helpers

func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
