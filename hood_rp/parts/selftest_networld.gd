extends Node
## Tester checks for the home network in the world (parts/net_world.gd, views/net_hub.gd, views/desk_printer.gd,
## docs/home_network.md), run by parts/selftest.gd (prefix networld_). MIT, by Rekington. The server's own rules are checked
## by its `selftest` op.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Nothing is bought, plugged or named.
##
## Checks:
##   networld_off     with the switch off: no plate, marker, cable or line in a prompt
##   networld_words   the line under a printer's prompt; a miner's tells somebody KASTEL has not let in nothing more
##   networld_cable   a cable hangs, ends on its ports, never goes under the floor and is a few hundred triangles
##   networld_hands   E on each kind of box offers only what a hand does there (Rekington, 2026-12-22): the reset button of a
##                    Home Hub, Switch or Router, paper, ink or the sheets of a Desk Printer; no port list, name, wireless,
##                    DHCP or VLAN, no page of a box, the internet slot or a printer; the bar of the hand's work
##   networld_printer a Printed Sheet held up, and the Desk Printer has no window of its own

const CHECKS := ["networld_off", "networld_words", "networld_cable", "networld_hands", "networld_printer"]
const FEATURE := "home_network"
const VIEW_META := &"hood_rp_net_hub"
const WORLD_META := &"hood_rp_net_world"
const GONE := [&"hood_rp_net_hub", &"hood_rp_net_line", &"hood_rp_desk_printer"]   # the windows a box had until 2026-12-22
const SELFTEST_ARG := "--hood-rp-selftest="

var hood
var net: Node
var _on := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	var world := _piece(WORLD_META)
	var view := _piece(VIEW_META)
	if world == null or view == null:
		return _fail("parts/net_world.gd or views/net_hub.gd is not loaded")
	match check:
		"networld_off":
			return _check_off(world, view)
		"networld_words":
			return _check_words(world)
		"networld_cable":
			return _check_cable(world)
		"networld_hands":
			return await _check_hands(world, view)
		"networld_printer":
			return await _check_printer(_piece(&"hood_rp_desk_printer"))
	return _fail("no networld check named " + check)


func _check_off(world: Object, view: Object) -> Dictionary:
	var seen: Dictionary = world.call(&"report")
	if net.feature_on(FEATURE):
		return _skip("home_network is on", seen)
	for key: String in ["places", "plates", "cables", "spots", "marks", "built"]:
		if int(seen.get(key, 0)) != 0:
			return _fail("off, and there are %s" % key, seen)
	if bool(view.call(&"is_open")) or String(world.call(&"line_for", world.get_instance_id())) != "":
		return _fail("off, and a page or a prompt line still shows", seen)
	return _pass("off: the world is as it was", seen)


func _check_words(world: Object) -> Dictionary:
	var bad := PackedStringArray()
	var all := {}
	for wired: bool in [false, true]:
		for linked: bool in [false, true]:
			for bonus: bool in [false, true]:
				for member: bool in [false, true]:
					for miner: bool in [false, true]:
						var line := String(world.call(&"rack_line", wired, linked, bonus, miner, member))
						all["%s %s %s %s %s" % [wired, linked, bonus, miner, member]] = line
						if miner and not member:
							for word: String in ["mine", "coin", "crypto", "wallet", "print"]:
								if line.to_lower().contains(word):
									bad.append("a stranger reads: %s" % line)
						if not bonus and line.contains("more"):
							bad.append("no bonus, and it promises more: %s" % line)
						if bonus and wired and linked and not line.begins_with("Linked"):
							bad.append("linked reads: %s" % line)
						if bonus and not wired and not line.contains("Switch"):
							bad.append("not wired, and it doesn't say what it needs: %s" % line)
	for row: Array in [["", 0, "", ""], ["", 1, "rack_in", ""], ["open", 1, "rack_done", "rack_out"], ["managed", 1, "", "rack_out"]]:   # the tools at a rack
		var does: Dictionary = world.call(&"rack_offer", row[0], row[1])
		var words: Dictionary = world.call(&"rack_words", does)
		if does["op"] != row[2] or does["back"] != row[3] or String(words["head"]) == "" or String(words["keys"]).contains("alt_use_item") != (row[3] != ""):
			bad.append("a rack '%s' with %d switches: %s" % [row[0], row[1], does])
	return _pass("every line is right", all) if bad.is_empty() else _fail("; ".join(bad), all)


func _check_cable(world: Object) -> Dictionary:
	var a := Vector3(10.0, 1.0, 4.0)
	var b := Vector3(18.0, 0.3, 9.0)
	var floor_y := 0.1
	var points: PackedVector3Array = world.call(&"cable_points", a, b, floor_y)
	var low := INF
	for p: Vector3 in points:
		low = minf(low, p.y)
	var mesh: ArrayMesh = world.call(&"tube", points, 0.016)
	var triangles := (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var data := {"points": points.size(), "low": low, "triangles": triangles}
	if not points[0].is_equal_approx(a) or not points[points.size() - 1].is_equal_approx(b):
		return _fail("the cable does not end on its ports", data)
	if points[points.size() / 2].y > a.lerp(b, 0.5).y - 0.05:
		return _fail("the cable does not hang", data)
	if low < floor_y - 0.001:
		return _fail("the cable goes through the floor", data)
	if triangles > 400:
		return _fail("the cable is too heavy", data)
	var ends: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	if ends.is_empty() or ends[0].x != 0.0 or absf(ends[-1].x - ends[-1].y) > 0.001 or ends[-1].y < a.distance_to(b):
		return _fail("the light in the cable has no length to run along", data)
	if not world.get(&"_cable_mat") is ShaderMaterial:
		return _fail("the cable does not have the look of the game's wiring", data)
	var joined: Dictionary = world.call(&"flow", [["line:x", 0, "h", 0], ["s", 0, "h", 1], ["s", 1, "r", 0], ["t", 0, "u", 0]], "line:x")
	if joined != {"line:x": 0, "h": 1, "s": 2, "r": 3}:
		return _fail("the light runs to the wrong devices: %s" % joined, data)
	var held: PackedVector3Array = world.call(&"cable_points", a, b, floor_y, [Vector3(12.0, 2.4, 5.0), Vector3(16.0, 2.4, 8.0)])
	if not held.has(Vector3(12.0, 2.4, 5.0)) or not held.has(Vector3(16.0, 2.4, 8.0)) or not held[-1].is_equal_approx(b):
		return _fail("the cable does not run over its clips", data)
	var pairs := [["line:x", 0, "h", 0], ["s", 0, "h", 1], ["s", 1, "r", 0]]
	if (world.call(&"live_edges", pairs, ["s"], "") as Array).size() != 1 or not (world.call(&"live_edges", pairs, ["s"], "line:x") as Array).is_empty():
		return _fail("a cable to a box without power is lit", data)
	var same: ArrayMesh = world.call(&"tube", world.call(&"cable_points", a, a), 0.016)
	if same == null or same.get_surface_count() != 1:
		return _fail("two ports on one spot break the drawing", data)
	return _pass("the game's wiring in blue: it hangs, ends on its ports, stays above the floor and the light runs from the socket", data)


## E on a box from the player's side: the prompt of each kind for its holder and for anybody else, with every hand, with and
## without power, as parts/net_world.gd gives it to the game's Interactable. Then: no page of a box opens, and the bar of a hand's
## work shows and goes.
func _check_hands(world: Object, view: Object) -> Dictionary:
	var bad := PackedStringArray()
	var all := {}
	for kind: String in ["hub", "switch", "router", "printer"]:
		var label := String(world.call(&"label_of", kind))
		if String(world.call(&"box_words", kind, false, true, 0, false, "")) != label:
			bad.append("a %s outside a place reads more than its name" % kind)
		for mine: bool in [true, false]:
			for held: String in ["", "hood_rp_paper", "hood_rp_ink", "hood_rp_net_cable"]:
				for dark: bool in [false, true]:
					var said := String(world.call(&"box_words", kind, true, mine, 3, dark, held))
					all["%s, %s, '%s', %s" % [kind, "holder" if mine else "other", held, "dark" if dark else "lit"]] = said
					var low := said.to_lower()
					for word: String in ["port 1", "devices", "wireless", "dhcp", "vlan", "name", "open", "settings", "broadband"]:
						if low.contains(word):
							bad.append("%s reads '%s'" % [kind, said])
					var act := "hold the reset button" if mine else "3 cables in"
					if kind == "printer":
						act = {"hood_rp_paper": "put paper in", "hood_rp_ink": "change the ink"}.get(held, "take out the sheets")
					if not said.begins_with(label) or not said.contains(act) or said.contains("splitter") != dark:
						bad.append("%s for %s with '%s': '%s'" % [kind, "the holder" if mine else "another", held, said])
	if bool(view.call(&"is_open")) or view.has_method(&"preview") or view.has_method(&"open_line"):
		bad.append("views/net_hub.gd still has a page")
	for id: StringName in GONE:
		if _open(id):
			bad.append("the window %s is open" % id)
	view.call(&"preview_job", {"seconds": 5.0, "left": 5.0, "n": 1, "of": 1, "text": "Holding the reset button"})
	await _wait(0.3)
	var seen: Dictionary = view.call(&"report")
	all["bar"] = seen
	if not bool(seen.get("bar", false)) or String(seen.get("text", "")) != "Holding the reset button":
		bad.append("the bar of the reset button: %s" % seen)
	view.call(&"preview_job", {"seconds": 0.0})
	await _wait(0.1)
	if bool((view.call(&"report") as Dictionary).get("bar", false)):
		bad.append("the bar stays after the hand is done")
	return _pass("a box only takes a hand: its reset button, paper, ink, the sheets; nothing opens", all) if bad.is_empty() else _fail("; ".join(bad.slice(0, 8)), all)


func _check_printer(view: Object) -> Dictionary:
	if view == null:
		return _fail("views/desk_printer.gd is not loaded")
	var data := {}
	var bad := PackedStringArray()
	if view.has_method(&"preview") or UIManager.find_window(&"hood_rp_desk_printer") != null:
		bad.append("the Desk Printer still has a window of its own")
	view.call(&"preview_sheet", {"title": "W".repeat(40), "text": "W".repeat(1800), "day": 200, "by": "Dee Holt", "draft": false})
	var page := &"hood_rp_printed_sheet"
	await _wait_for(_open.bind(page), 3.0)
	await _wait(0.8)
	var w: Variant = UIManager.find_window(page)
	_want(w, ["Page", "Day", "Close"], data, bad)
	if not String(_shown(w, "Day")["text"]).contains("Dee Holt"):
		bad.append("the police do not read who printed it")
	view.call(&"preview_sheet", {})
	await _wait_for(func() -> bool: return not _open(page), 3.0)
	return _pass("a sheet can be read, and the printer has no window", data) if bad.is_empty() else _fail("; ".join(bad), data)


# ------------------------------------------------------------------ helpers

func _want(w: Variant, ids: Array, data: Dictionary, bad: PackedStringArray) -> void:
	for id: String in ids:
		var seen := _shown(w, id)
		data[id] = seen
		if not bool(seen["ok"]):
			bad.append("%s: %s" % [id, seen["why"]])


func _open(id: StringName) -> bool:
	var w: Variant = UIManager.find_window(id)
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


## Is the control really drawn: visible up to the window, not faded out, not zero sized, wholly inside the screen?
func _shown(w: Variant, id: String) -> Dictionary:
	var out := {"ok": false, "why": "", "text": "", "disabled": false}
	if not w is Node:
		out["why"] = "no window"
		return out
	var found := (w as Node).find_child(id, true, false) as Control
	if found == null:
		out["why"] = "not there"
		return out
	out["text"] = str(found.get(&"text"))
	out["disabled"] = found is BaseButton and (found as BaseButton).disabled
	var why := ""
	var n: Node = found
	while n != null and why == "":
		if n is CanvasItem and (not (n as CanvasItem).visible or (n as CanvasItem).modulate.a < 0.05):
			why = "%s hidden" % n.name
		elif n is Control and ((n as Control).size.x < 1.0 or (n as Control).size.y < 1.0):
			why = "%s has no size" % n.name
		if n == w:
			break
		n = n.get_parent()
	if why == "" and not get_viewport().get_visible_rect().encloses(found.get_global_rect()):
		why = "off screen at %s" % str(found.get_global_rect())
	out["ok"] = why == ""
	out["why"] = why
	return out


func _piece(meta: StringName) -> Object:
	var piece: Variant = Engine.get_meta(meta) if Engine.has_meta(meta) else null
	return piece as Object if piece is Object and is_instance_valid(piece) else null


func _wait_for(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not bool(done.call()):
		if Time.get_ticks_msec() > end:
			return false
		await _wait(0.1)
	return true


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
