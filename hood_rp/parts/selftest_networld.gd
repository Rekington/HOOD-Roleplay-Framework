extends Node
## Tester checks for the home network in the world (parts/net_world.gd, views/net_hub.gd, docs/home_network.md), run by
## parts/selftest.gd (prefix networld_). MIT, by Rekington. The server's own rules are checked by its `selftest` op.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Nothing is bought, plugged or named: the windows show made-up answers and their buttons send nothing.
##
## Checks:
##   networld_off     with the switch off: no plate, marker, cable or line in a prompt, and the pages stay shut
##   networld_words   the line under a printer's prompt; a miner's tells somebody KASTEL has not let in nothing more
##   networld_cable   a cable hangs, ends on its ports, never goes under the floor and is a few hundred triangles
##   networld_hub     the Home Hub page: every control is on the screen and asks for the right thing
##   networld_wire    the Switch page: its ports, what is in them, what a VLAN is; nothing on it changes a cable
##   networld_devices the list of 40 devices scrolls and stays on the screen; a read only page has no buttons to change it
##   networld_slot    the Line socket's box in its three states; activating asks twice
##   networld_printer the Desk Printer's window: tray, paper, ink, a jam, no power; and a Printed Sheet held up

const CHECKS := ["networld_off", "networld_words", "networld_cable", "networld_hub", "networld_wire", "networld_devices",
	"networld_slot", "networld_printer"]
const FEATURE := "home_network"
const VIEW_META := &"hood_rp_net_hub"
const WORLD_META := &"hood_rp_net_world"
const WINDOW := &"hood_rp_net_hub"
const SLOT := &"hood_rp_net_line"
const SELFTEST_ARG := "--hood-rp-selftest="
const HUB := "p:1"
const LONG := "Wolfeschlegelsteinhausen"   # 24, the longest name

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
		"networld_hub":
			return await _check_hub(view)
		"networld_wire":
			return await _check_wire(view)
		"networld_devices":
			return await _check_devices(view)
		"networld_slot":
			return await _check_slot(view)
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


func _check_hub(view: Object) -> Dictionary:
	var data := {}
	var bad := PackedStringArray()
	var w: Variant = await _show(view, _made_up({}), "home")
	_want(w, ["Title", "Power", "Broadband", "Port_0", "Devices", "NameField", "SaveName", "Wireless", "Close"], data, bad)
	var field: Node = (w as Node).find_child("NameField", true, false) if w is Node else null
	if field is LineEdit:
		(field as LineEdit).text = LONG
		(field as LineEdit).text_changed.emit(LONG)
	await _sends(view, w, "SaveName", {"op": "hub", "hub": HUB, "name": LONG}, bad)
	await _sends(view, w, "Wireless", {"op": "hub", "hub": HUB, "wifi": false}, bad)
	for row: Array in [[{"on": false, "used": false}, "fuse box"], [{"on": true, "used": false}, "line port"]]:
		view.call(&"preview", _made_up({"line": row[0]}), "home")
		await _wait(0.3)
		if not String(_shown(w, "Broadband")["text"]).contains(String(row[1])):
			bad.append("broadband reads: %s" % _shown(w, "Broadband")["text"])
	for row: Array in [[[], "Not set up yet", false], [[10, 20], "Serves VLAN 10, 20", true]]:   # a Managed Home Hub
		var nodes: Array = (_made_up({})["nodes"] as Array).duplicate(true)
		nodes[0].merge({"managed": true, "dhcp": true, "lans": row[0]}, true)
		view.call(&"preview", _made_up({"nodes": nodes, "set": true}), "home")
		await _wait(0.3)
		_want(w, ["Settings", "Lans"], data, bad)
		if not String(_shown(w, "Lans")["text"]).contains(String(row[1])) or bool(_shown(w, "Reset")["ok"]) != bool(row[2]):
			bad.append("a Managed Home Hub reads: %s, a reset button: %s" % [_shown(w, "Lans")["text"], _shown(w, "Reset")["ok"]])
	return await _end(view, bad, data, "the Home Hub page is on screen and asks for the right thing")


func _check_wire(view: Object) -> Dictionary:
	var data := {}
	var bad := PackedStringArray()
	var plugs := [["p:1", 2, "p:2", 0, "cable", []], ["p:2", 3, "p:3", 0, "cable", []]]
	var w: Variant = await _show(view, _made_up({"nid": "p:2", "edges": plugs}), "home")
	_want(w, ["Title", "Power", "Port_0", "Port_3", "Vlan", "WhyVlan", "Close"], data, bad)
	for row: Array in [["Port_0", "Port 1: Hall Hub, online"], ["Port_1", "Port 2: free"], ["Port_3", ", linked"], ["Vlan", "192.168.10"]]:
		if not String(_shown(w, String(row[0]))["text"]).contains(String(row[1])):
			bad.append("%s reads: %s" % [row[0], _shown(w, String(row[0]))["text"]])
	if String(_shown(w, "Port_3")["text"]).contains("VLAN"):
		bad.append("a plain switch speaks of VLANs: %s" % _shown(w, "Port_3")["text"])
	for id: String in ["Wire", "Unplug", "NameField", "Wireless"]:
		if bool(_shown(w, id)["ok"]):
			bad.append("the switch's page still has %s" % id)
	_press(w, "WhyVlan")
	await _wait(0.3)
	_want(w, ["Why0", "Why4", "Back", "Close"], data, bad)
	var nodes: Array = (_made_up({})["nodes"] as Array).duplicate(true)
	nodes[1].merge({"managed": true, "set_ports": [["auto", 0], ["auto", 0], ["auto", 0], ["access", 20], ["auto", 0], ["auto", 0], ["auto", 0], ["auto", 0]]}, true)
	nodes[2]["vlan"] = 20
	view.call(&"preview", _made_up({"nid": "p:2", "edges": plugs, "nodes": nodes, "set": true}), "home")
	await _wait(0.3)
	if not String(_shown(w, "Port_3")["text"]).contains("VLAN 20, linked") or not String(_shown(w, "Port_3")["text"]).contains("access VLAN 20"):
		bad.append("a Managed Switch's port reads: %s" % _shown(w, "Port_3")["text"])
	nodes[1]["state"] = "dark"
	view.call(&"preview", _made_up({"nid": "p:2", "nodes": nodes}), "home")
	await _wait(0.3)
	if not String(_shown(w, "Power")["text"]).contains("splitter"):
		bad.append("a switch without power reads: %s" % _shown(w, "Power")["text"])
	if not (view.call(&"preview_sent") as Array).is_empty():
		bad.append("looking at a switch asks for something: %s" % [view.call(&"preview_sent")])
	return await _end(view, bad, data, "a switch shows its ports and what is in them, a Managed one their VLANs too, and changes nothing")


func _check_devices(view: Object) -> Dictionary:
	var data := {}
	var bad := PackedStringArray()
	var many: Array = (_made_up({})["nodes"] as Array).duplicate()
	for i in 35:
		many.append({"nid": "p:%d" % (100 + i), "kind": "rack", "name": LONG, "used": 0, "ports": 1, "state": "off", "wire": true})
	var w: Variant = await _show(view, _made_up({"nodes": many}), "devices")
	_want(w, ["Scroll", "Dev_p_1", "Back", "Close"], data, bad)
	view.call(&"preview", _made_up({"mine": false}), "home")
	await _wait(0.3)
	_want(w, ["Title", "Devices", "Close"], data, bad)
	for id: String in ["NameField", "SaveName", "Wireless"]:
		if bool(_shown(w, id)["ok"]):
			bad.append("a read only page shows %s" % id)
	return await _end(view, bad, data, "forty devices fit, and a read only page changes nothing")


func _check_slot(view: Object) -> Dictionary:
	var data := {}
	var bad := PackedStringArray()
	var row := {"pid": "flat_test", "mine": true, "name": LONG, "devices": 9, "line": {"on": false, "used": false}}
	view.call(&"preview_line", row)
	await _wait_for(_open.bind(SLOT), 3.0)
	await _wait(0.8)
	var w: Variant = UIManager.find_window(SLOT)
	_want(w, ["Say", "Where", "Close"], data, bad)
	row["line"] = {"on": true, "used": false}
	view.call(&"preview_line", row)
	await _wait(0.3)
	_want(w, ["Say", "Close"], data, bad)
	if bool(_shown(w, "Where")["ok"]):
		bad.append("an active slot still says how to activate it")
	row["line"] = {"on": true, "used": true}
	view.call(&"preview_line", row)
	await _wait(0.3)
	_want(w, ["Say", "Online", "Close"], data, bad)
	return await _end(view, bad, data, "the slot says what it is doing and where broadband is activated")


func _check_printer(view: Object) -> Dictionary:
	if view == null:
		return _fail("views/desk_printer.gd is not loaded")
	var id := &"hood_rp_desk_printer"
	var data := {}
	var bad := PackedStringArray()
	var row := {"nid": "p:4", "open": true, "name": LONG, "power": true, "jam": false, "paper": 12, "ink": 30, "tray": 3, "queue": 1, "has_paper": 2, "has_ink": 0}
	view.call(&"preview", row)
	await _wait_for(_open.bind(id), 3.0)
	await _wait(0.8)
	var w: Variant = UIManager.find_window(id)
	_want(w, ["Title", "State", "Paper", "Take", "LoadPaper", "LoadInk", "Close"], data, bad)
	if not bool(_shown(w, "LoadInk")["disabled"]) or bool(_shown(w, "Jam")["ok"]):
		bad.append("ink one does not have goes in, or a jam shows without one")
	_press(w, "Take")
	_press(w, "LoadPaper")
	if view.get(&"sent") != [{"op": "take", "nid": "p:4"}, {"op": "load", "nid": "p:4", "what": "paper"}]:
		bad.append("the buttons send %s" % [view.get(&"sent")])
	view.call(&"preview", row.merged({"jam": true, "tray": 0}, true))
	await _wait(0.3)
	_want(w, ["Jam", "Close"], data, bad)
	if not bool(_shown(w, "Take")["disabled"]):
		bad.append("an empty tray can be taken")
	view.call(&"preview", row.merged({"power": false}, true))
	await _wait(0.3)
	if not String(_shown(w, "State")["text"]).contains("splitter"):
		bad.append("without power it reads: %s" % _shown(w, "State")["text"])
	view.call(&"preview", {})
	view.call(&"preview_sheet", {"title": "W".repeat(40), "text": "W".repeat(1800), "day": 200, "by": "Dee Holt", "draft": false})
	var page := &"hood_rp_printed_sheet"
	await _wait_for(_open.bind(page), 3.0)
	await _wait(0.8)
	w = UIManager.find_window(page)
	_want(w, ["Page", "Day", "Close"], data, bad)
	if not String(_shown(w, "Day")["text"]).contains("Dee Holt"):
		bad.append("the police do not read who printed it")
	view.call(&"preview_sheet", {})
	await _wait_for(func() -> bool: return not _open(page) and not _open(id), 3.0)
	return _pass("the printer takes paper and gives sheets, and a sheet can be read", data) if bad.is_empty() else _fail("; ".join(bad), data)


# ------------------------------------------------------------------ helpers

## A net_view with everything in it, and `more` over it.
func _made_up(more: Dictionary) -> Dictionary:
	var out := {"pid": "flat_test", "open": true, "nid": HUB, "here": "", "mine": true, "cables": 7,
		"line": {"on": true, "used": true, "price": 150}, "edges": [],
		"nodes": [{"nid": HUB, "kind": "hub", "name": "Hall Hub", "used": 3, "ports": 5, "state": "online", "wifi": true},
			{"nid": "p:2", "kind": "switch", "name": "", "used": 2, "ports": 8, "state": "online"},
			{"nid": "p:3", "kind": "rack", "name": "", "used": 1, "ports": 1, "state": "online", "linked": true},
			{"nid": "p:4", "kind": "pc", "name": "", "used": 0, "ports": 1, "state": "off", "wire": true},
			{"nid": "p:5", "kind": "rack", "name": "", "used": 0, "ports": 1, "state": "off", "wire": true}]}
	out.merge(more, true)
	return out


## Presses a button: it must ask the server for exactly this, once.
func _sends(view: Object, w: Variant, id: String, want: Dictionary, bad: PackedStringArray) -> void:
	var before: int = (view.call(&"preview_sent") as Array).size()
	_press(w, id)
	await _wait(0.1)
	var sent: Array = view.call(&"preview_sent")
	if sent.size() != before + 1 or sent[-1] != want:
		bad.append("%s sends %s" % [id, str(sent.slice(before))])


func _end(view: Object, bad: PackedStringArray, data: Dictionary, good: String) -> Dictionary:
	view.call(&"preview", {})
	await _wait_for(func() -> bool: return not _open(WINDOW) and not _open(SLOT), 3.0)
	return _pass(good, data) if bad.is_empty() else _fail("; ".join(bad), data)


func _want(w: Variant, ids: Array, data: Dictionary, bad: PackedStringArray) -> void:
	for id: String in ids:
		var seen := _shown(w, id)
		data[id] = seen
		if not bool(seen["ok"]):
			bad.append("%s: %s" % [id, seen["why"]])


func _show(view: Object, state: Dictionary, page: String) -> Variant:
	view.call(&"preview", state, page)
	await _wait_for(_open.bind(WINDOW), 3.0)
	await _wait(0.8)
	return UIManager.find_window(WINDOW)


func _press(w: Variant, id: String) -> void:
	var button: Node = (w as Node).find_child(id, true, false) if w is Node else null
	if button is BaseButton and not (button as BaseButton).disabled:
		(button as BaseButton).pressed.emit()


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
