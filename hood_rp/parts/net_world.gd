extends Node
## The home network in the world (feature `home_network`; messages: docs/home_network.md, design: docs/research/hood_2000.md
## section 10). Copyright (c) 2026 Rekington. MIT licence.
##
## Nothing is decided here: this part asks the server (channel `net_world`) and draws its answers.
##   - the Line socket: a small plate right of a home's fuse box, with a light (_sync_plates)
##   - a shop a player runs is a place like a home, "shop:<id>" (docs/shop_network.md): a Router instead of a Home Hub, and
##     the computer the shop came with has a socket too, `till:<id>`, where the server says it is (_sync_tills)
##   - port markers on every device within PORT_METRES while Network Cables are in hand: green free, grey used
##   - plugging, as with the game's own wires: left click on a port (or on the device: the nearest free one), then on walls
##     and ceilings for clips, then on the other device. Right click takes the last clip off, then puts the cable back, or
##     pulls the cable of the port it is on. With empty hands right click or E on a used port unplugs. The game's own
##     wiring never sees a click with our cable in hand (patches/net_cable_aim.gd), so a rack is never wired for power
##   - a jack on every rack and computer, and the lights at the ports: lit where both ends of the cable have power
##   - the cables everyone sees: the game's own wiring look (its cable shader, shape and sag) in blue, built once each, no
##     collision, gone past CABLE_METRES. With broadband on a pale light runs out along them from the Line socket, like
##     the water in the game's pipes (_sync_flow). They
##     come from the rows the server pushes for homes nearby (`net_place`), so a late joiner gets them the same way
##   - the line under a printer's look prompt: linked through a Switch, or what is missing (patches/net_prompt.gd asks
##     line_for). Only for who may plug there. A miner's line says less to somebody KASTEL doesn't know
##   - a Managed Rack Switch in a rack (server switch `rack_vlans`): with the Networking and Diagnostic Tools in hand, left click on a rack
##     fits one, then finishes the managed rack; right click takes it out again, or stops the bar (rack_offer)
##   - at a box only the hand works (Rekington, 2026-12-22): E on a Home Hub, Switch or Router holds its reset button, E on a
##     Desk Printer puts in the Paper or Ink in the hand or takes out what is in it (the server answers both), E on a used
##     internet slot pulls its cable. No page opens: what a box does and its settings are on a computer (Network Map, Printers)
##
## What a device is, its ports and where they are come from net_item.gd, the same file the server uses. Without it, off, or
## on a server that isn't ours: no spot, no plate, no cable, no line in a prompt.
##
## Every E spot is a game Interactable (gameplay/interactable.gd) inside a small Node3D of ours, a child of the device (its
## own body never hides it, and it moves and goes with it), on this client only: the game's interact call finds no such
## node on the server and stops there. hold_time shows the game's own bar, on keyboard and pad.
##
## Game parts used: Interactable, MoneyPrinter, WorldRuntime.current, ApartmentZone (GROUP, property_id, contains_point),
## Player (camera, held_item_id, carry), UIManager.local_player, gameplay_has_focus, is_chat_composing, Sfx.

const META := &"hood_rp_net_world"
const SCREEN_META := &"hood_rp_computer_screen"
const FEATURE := "home_network"
const BONUS := "net_bonus"
const CHANNEL := "net_world"
const BOXES := ["hub", "switch", "router", "printer"]   # E on the box itself means a hand at it (box_words)
const LINED := ["hub", "router"]             # port 0 is the Line port
const OFFICE_PORT := 4                       # of a Router in a shop (server data/shop_net.gd)
const USE := &"use_item"
const ALT := &"alt_use_item"
const WAIT_MS := 2500                        # no second plug while the server answers the first
const MINER := "hood_rp_miner_"
const TOOLS := "hood_rp_tools_net"           # pc_catalog.gd TOOLS_NET
const RACK_OPS := ["rack_in", "rack_done", "rack_out"]
const PROP := "pp_"                          # nid "p:57" is the node pp_57
const PAPER := "hood_rp_paper"               # net_item.gd: what E at a printer puts in from the hand
const INK := "hood_rp_ink"

const LOOK_EVERY := 0.2
const PORT_METRES := 6.0
const UNPLUG_METRES := 3.5
const REACH := 2.8
const RANGE := 16.0
const ASK_GAP_MS := 1100                     # the server takes one ask a second
const VIEW_GAP_MS := 2300                    # and one `view` in two
const VIEW_KEEP_MS := 15000                  # a list nobody looks at any more is closed again
const HOME_KEEP_MS := 2000                   # how long the home of a device is remembered

const CABLE_METRES := 40.0
const CABLE_FORGET := 46.0
const CABLES_A_LOOK := 12                    # built in one look, so a full home never costs one long frame
const CABLE_RADIUS := 0.016                   # the game's water pipe (circuit_net.gd PIPE_RADIUS)
const CABLE_SIDES := 6
const CABLE_SEGMENTS := 10
const STEP_METRES := 3.0                      # the light starts this much later on each cable further out
const CABLE_SHADER := "res://shaders/power_cable.gdshader"   # the game's wires and water pipes
const CABLE_COLOR := Color(0.06, 0.3, 0.85)
const HELD_COLOR := Color(0.25, 0.62, 1.0)      # the cable being run: bright and unshaded, as the game's yellow one
const HELD_METRES := 1.4                      # its end in front of the eyes while the crosshair is on nothing
const FLOW_COLOR := Color(0.55, 0.82, 1.0)     # the water's, circuit_net.gd PIPE_FLOW_COLOR
const DARK_COLOR := Color(0.07, 0.07, 0.08)
const HOLDER := "RPNetCables"

const FREE_COLOR := Color(0.3, 0.9, 0.42)
const USED_COLOR := Color(0.42, 0.43, 0.46)
const MARK_SIZE := 0.032
const PLATE_SIZE := Vector3(0.1, 0.07, 0.014)
const PLATE_COLOR := Color(0.86, 0.82, 0.7)
const JACK_SIZE := Vector3(0.074, 0.06, 0.02)


## The host of one E spot: the game's Interactable calls activate_local on its parent when interact goes through.
class Spot extends Node3D:
	var part: Object
	var what := ""          # "port" (E unplugs), "mark" (only the marker) or "line"
	var nid := ""
	var port := 0
	var area: Interactable
	var mark: MeshInstance3D

	func activate_local(_player: Node) -> void:
		if part != null and is_instance_valid(part):
			part.call(&"_press", self)


var hood
var net: Node
var Item: GDScript             # net_item.gd, null while this build has none
var _left := 0.0
var _devices := {}             # nid -> {id: instance id, kind, item}
var _homes := {}               # nid -> [pid, ms]
var _places := {}              # pid -> the server's net_place row
var _views := {}               # pid -> {rev, nodes: {nid: row}} from net_view
var _used := {}                # "nid|port" -> true
var _spots := {}               # key -> Spot
var _plates := {}              # pid -> Node3D
var _tills := {}               # pid of a shop -> the socket on its own computer
var _cables := {}              # "pid|a|ap|b|bp" -> {mesh, from, to}
var _from := {}                # the end already plugged: {nid, port}
var _via: Array = []           # its clips so far, net_item.gd clip_row
var _loose_via: Array = []
var _wait_until := 0
var _rack_job := false         # the bar of a rack step of ours runs
var _hint: Control
var _hint_now := {}
var _loose: MeshInstance3D
var _loose_ends: Array = [Vector3.INF, Vector3.INF]
var _member := false           # the server's last kastel_access: this character has been let in
var _asked_ms := -100000
var _view_ms := -100000
var _wanted_ms := -100000      # when a printer's line was last looked at
var _watching := ""            # the place whose list the server keeps fresh for the prompts
var _queue: Array = []
var _built := 0                # cables built so far (the tester: a cable is built once)
var _flow_old := false         # a cable or a place changed: work the light out again
var _cable_mat: Material
var _held_mat: StandardMaterial3D
var _dark_mat: StandardMaterial3D
var _plate_mat: StandardMaterial3D
var _free_mat: StandardMaterial3D
var _used_mat: StandardMaterial3D


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	_cable_mat = _cable_look()
	_held_mat = _flat(HELD_COLOR, true)
	_held_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_dark_mat = _flat(DARK_COLOR, false)
	_plate_mat = _flat(PLATE_COLOR, false)
	_free_mat = _flat(FREE_COLOR, true)
	_used_mat = _flat(USED_COLOR, true)
	var file: String = (get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("net_item.gd")
	if FileAccess.file_exists(file) or ResourceLoader.exists(file):
		Item = load(file)
	if Item == null:
		set_process(false)
		set_process_input(false)
		return
	hood.ui.add_hud(_make_hint, "hood_rp")
	net.on("net_place", _on_place)
	net.on("net_view", _on_view)
	net.on("net_world_result", _on_result)
	net.on("net_job", func(data: Variant) -> void:
		if data is Dictionary:
			_rack_job = RACK_OPS.has(str((data as Dictionary).get("op", ""))) and float((data as Dictionary).get("seconds", 0.0)) > 0.0)
	net.on("kastel_access", func(data: Variant) -> void:
		if data is Dictionary:
			_member = bool((data as Dictionary).get("unlocked", false)))
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_member = false
			_forget())
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features" and not is_on():
			_forget())
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	_forget()
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	return Item != null and net != null and net.active and net.feature_on(FEATURE)


## The server's row of a place, {} without one.
func place(pid: String) -> Dictionary:
	return _places.get(pid, {})


func label_of(kind: String) -> String:
	return String(Item.label(kind)) if Item != null else kind


func _process(delta: float) -> void:
	if not _queue.is_empty() and Time.get_ticks_msec() - _asked_ms >= ASK_GAP_MS:
		_asked_ms = Time.get_ticks_msec()
		net.request(CHANNEL, _queue.pop_front())
	_hand()
	_left -= delta
	if _left > 0.0:
		return
	_left = LOOK_EVERY
	_look()


## The cable in hand, every frame: what the crosshair is on, its words and the loose end.
func _hand() -> void:
	var me := _me()
	if _tools_in_hand(me) and _can_click(me):
		if not _from.is_empty():
			_let_go()
		_show_hint(rack_words(_rack_offer_at(_aim(me))))
		return
	if not (_cable_in_hand(me) and _can_click(me)):
		_show_hint({})
		if not _from.is_empty() and not _cable_in_hand(me):
			_let_go()
		return
	var aim := _aim(me)
	_show_hint(hint_words(aim))
	if not _from.is_empty():
		_follow_hand(me, aim)


## Has the server said that this device gets no power?
func is_dark(nid: String) -> bool:
	return _list(place(place_of(nid)).get("dark")).has(nid)


## The same for anything else in the world (parts/computer_screen.gd).
func dark_node(node: Node) -> bool:
	return is_on() and node != null and String(node.name).begins_with(PROP) and is_dark("p:" + String(node.name).trim_prefix(PROP))


func _look() -> void:
	if not is_on() or _world() == null or _places.is_empty():
		if not (_spots.is_empty() and _plates.is_empty() and _cables.is_empty() and _from.is_empty()):
			_clear()
		return
	_sync_plates()
	_sync_tills()
	_sync_cables()
	_sync_spots()
	if _watching != "" and Time.get_ticks_msec() - _wanted_ms > VIEW_KEEP_MS:
		_watching = ""
		ask({"op": "close"})


func _clear() -> void:
	for group: Dictionary in [_spots, _plates, _tills]:
		for node: Variant in group.values():
			if is_instance_valid(node):
				(node as Node).queue_free()
		group.clear()
	for row: Dictionary in _cables.values():
		_drop_cable(row)
	_cables.clear()
	_let_go()


func _forget() -> void:
	_places.clear()
	_views.clear()
	_homes.clear()
	_used.clear()
	_queue.clear()
	_rack_job = false
	_watching = ""
	_clear()


# ------------------------------------------------------------------ the server

## Every ask of this part and of the page. The server takes one a second: a quicker one waits its turn here.
func ask(data: Dictionary) -> void:
	if ["stop", "close", "view"].has(String(data.get("op", ""))):
		net.request(CHANNEL, data)
	elif _queue.size() < 3 and not _queue.has(data):
		_queue.append(data)


func _on_place(data: Variant) -> void:
	if not data is Dictionary or not is_on():
		return
	var row: Dictionary = data
	var pid := String(row.get("pid", ""))
	if pid == "":
		return
	if bool(row.get("gone", false)):
		_places.erase(pid)
		_views.erase(pid)
	else:
		_places[pid] = row
	_flow_old = true
	_homes.clear()
	var screens: Variant = Engine.get_meta(SCREEN_META) if Engine.has_meta(SCREEN_META) else null
	if screens is Object and is_instance_valid(screens):
		(screens as Object).call_deferred(&"_paint_all")   # a computer without power is black
	_used.clear()
	for one: Dictionary in _places.values():
		for edge: Array in _edges(one):
			_used[_end_key(String(edge[0]), int(edge[1]))] = true
			_used[_end_key(String(edge[2]), int(edge[3]))] = true
	if not _from.is_empty() and _used.has(_end_key(String(_from["nid"]), int(_from["port"]))):
		_let_go()   # it is plugged, or somebody else took the port
	_left = 0.0


func _on_view(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	var pid := String(d.get("pid", ""))
	var rows := {}
	for node: Variant in _list(d.get("nodes")):
		if node is Dictionary:
			rows[String((node as Dictionary).get("nid", ""))] = node
	_views[pid] = {"rev": int(place(pid).get("rev", -1)), "nodes": rows}


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	var ok := bool(d.get("ok", false))
	if String(d.get("op", "")) == "plug":
		_wait_until = 0
		if ok:
			_let_go()
	if String(d.get("text", "")) != "":
		hood.ui.toast(String(d["text"]), 1 if ok else 2)


## The cables of a place's row, only the whole ones.
static func _edges(row: Dictionary) -> Array:
	var out: Array = []
	for edge: Variant in _list(row.get("edges")):
		if edge is Array and (edge as Array).size() >= 4:
			out.append(edge)
	return out


static func _list(value: Variant) -> Array:
	return value if value is Array else []


static func _end_key(nid: String, port: int) -> String:
	return "%s|%d" % [nid, port]


static func _vec(value: Variant, fallback: Vector3) -> Vector3:
	var row := _list(value)
	return Vector3(float(row[0]), float(row[1]), float(row[2])) if row.size() >= 3 else fallback


# ------------------------------------------------------------------ the devices

func _world() -> Node3D:
	var world: Variant = WorldRuntime.current
	if world == null or not is_instance_valid(world) or not (world as Node).is_inside_tree():
		return null
	return world as Node3D


## Runs for every node of the world: a type and a name test for nearly all of them.
func _on_node_added(node: Node) -> void:
	if node is StaticBody3D and String(node.name).begins_with(PROP):
		_meet.call_deferred(node.get_instance_id())


func _meet(id: int) -> void:
	var node: Node3D = instance_from_id(id) as Node3D if is_instance_id_valid(id) else null
	if node == null or not node.is_inside_tree() or not node.has_meta(&"prop_item_id") or node.has_meta(&"build_ghost"):
		return
	var item := StringName(String(node.get_meta(&"prop_item_id")))
	var kind := String(Item.kind_of(item))
	if kind == "":
		return
	var nid := "p:" + String(node.name).trim_prefix(PROP)
	_devices[nid] = {"id": id, "kind": kind, "item": item}
	_homes.erase(nid)
	_flow_old = true
	if kind == "rack" or kind == "pc":
		_add_jack(node, item)
	var area := node.get_node_or_null(^"Interactable") as Interactable
	if BOXES.has(kind) and area != null and not area.prompt_provider.is_valid():
		area.prompt_provider = _box_prompt.bind(nid)
		area.info_provider = func(_player: Node) -> bool: return kind != "printer" and not _mine(nid)   # no key where E does nothing


## The network socket of a rack or a computer: a small plate with a black hole, where the cable goes in.
func _add_jack(node: Node3D, item: StringName) -> void:
	if node.has_node(^"RPNetJack"):
		return
	var jack := _make_jack()
	node.add_child(jack)
	jack.position = Item.port_local(item, 0)


func _make_jack() -> Node3D:
	var jack := Node3D.new()
	jack.name = "RPNetJack"
	jack.add_child(_box("Plate", JACK_SIZE, Vector3(0.0, 0.0, -JACK_SIZE.z * 0.5), _plate_mat))
	jack.add_child(_box("Hole", Vector3(0.026, 0.02, 0.004), Vector3.ZERO, _dark_mat))
	jack.add_child(_box("Light", Vector3(0.008, 0.006, 0.004), Vector3(0.026, 0.0, 0.0), _dark_mat))
	var words := Label3D.new()
	words.name = "Words"
	words.text = "LAN"
	words.font_size = 48
	words.pixel_size = 0.00035
	words.outline_size = 0
	words.modulate = Color(0.16, 0.15, 0.13)
	words.position = Vector3(0.0, 0.021, 0.002)
	words.visibility_range_end = 6.0
	jack.add_child(words)
	return jack


func _node_of(nid: String) -> Node3D:
	var id := int((_devices.get(nid, {}) as Dictionary).get("id", 0))
	if id == 0:
		return null
	var node: Node3D = instance_from_id(id) as Node3D if is_instance_id_valid(id) else null
	if node == null or not node.is_inside_tree() or node.is_queued_for_deletion():
		_devices.erase(nid)
		return null
	return node


func _kind(nid: String) -> String:
	if nid.begins_with("till:"):
		return "till"
	return "line" if nid.begins_with("line:") else String((_devices.get(nid, {}) as Dictionary).get("kind", ""))


## Where a port is in the world, Vector3.INF while its device has not arrived here.
func port_at(nid: String, port: int) -> Vector3:
	if nid.begins_with("line:"):
		var line := _line(nid.trim_prefix("line:"))
		if not line.has("at"):
			return Vector3.INF
		return _vec(line["at"], Vector3.INF) + _vec(line.get("out"), Vector3.ZERO) * PLATE_SIZE.z
	if nid.begins_with("till:"):
		return _vec(_till(place_of(nid)).get("at"), Vector3.INF)
	var node := _node_of(nid)
	return Item.port_point(node, port) if node != null else Vector3.INF


func _till(pid: String) -> Dictionary:
	var till: Variant = place(pid).get("till")
	return till if till is Dictionary else {}


func _line(pid: String) -> Dictionary:
	var line: Variant = place(pid).get("line")
	return line if line is Dictionary else {}


## The leased home a device stands in, "" for none the server told us about.
func place_of(nid: String) -> String:
	if nid.begins_with("line:"):
		return nid.trim_prefix("line:")
	if nid.begins_with("till:"):
		return "shop:" + nid.trim_prefix("till:")
	var now := Time.get_ticks_msec()
	var known: Variant = _homes.get(nid)
	if known is Array and now - int((known as Array)[1]) < HOME_KEEP_MS:
		return String((known as Array)[0])
	var node := _node_of(nid)
	if node == null:
		return ""
	var pid := ""
	var point := node.global_position + Vector3.UP * 0.2
	for zone: Node in get_tree().get_nodes_in_group(ApartmentZone.GROUP):
		var home := zone as ApartmentZone
		if home == null:
			continue
		var id := "shop:" + String(home.business_id) if home.business_id != &"" else String(home.property_id)
		if _places.has(id) and home.contains_point(point):
			pid = id
			break
	_homes[nid] = [pid, now]
	return pid


func _cables_in(nid: String) -> int:
	var count := 0
	for port in int(Item.ports(_kind(nid))):
		if _used.has(_end_key(nid, port)):
			count += 1
	return count


# ------------------------------------------------------------------ the Line socket

func _sync_plates() -> void:
	for pid: String in _plates.keys():
		if is_instance_valid(_plates[pid]) and _line(pid).has("at"):
			continue
		if is_instance_valid(_plates[pid]):
			(_plates[pid] as Node).queue_free()
		_plates.erase(pid)
	for pid: String in _places:
		var line := _line(pid)
		if not line.has("at"):
			continue
		if not _plates.has(pid):
			var made := _make_plate()
			_holder().add_child(made)
			_plates[pid] = made
		var plate: Node3D = _plates[pid]
		var out := _vec(line.get("out"), Vector3.BACK)
		out.y = 0.0
		out = out.normalized() if out.length_squared() > 0.0001 else Vector3.BACK
		plate.global_transform = Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), _vec(line["at"], Vector3.ZERO))
		(plate.get_node(^"Light") as MeshInstance3D).material_override = _free_mat if bool(line.get("on", false)) else _dark_mat


## The socket on the computer a shop came with: the game makes that computer on every side by itself, so it hangs where the
## server says.
func _sync_tills() -> void:
	for pid: String in _tills.keys():
		if is_instance_valid(_tills[pid]) and _till(pid).has("at"):
			continue
		if is_instance_valid(_tills[pid]):
			(_tills[pid] as Node).queue_free()
		_tills.erase(pid)
	for pid: String in _places:
		if not _till(pid).has("at"):
			continue
		if not _tills.has(pid):
			_tills[pid] = _make_jack()
			_holder().add_child(_tills[pid])
		var out := _vec(_till(pid).get("out"), Vector3.BACK)
		out.y = 0.0
		out = out.normalized() if out.length_squared() > 0.0001 else Vector3.BACK
		(_tills[pid] as Node3D).global_transform = Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), _vec(_till(pid)["at"], Vector3.ZERO))


## A cream wall plate with LINE on it, its socket and a small light. Drawn here, like everything else of the network.
func _make_plate() -> Node3D:
	var plate := Node3D.new()
	plate.name = "LineSocket"
	plate.add_child(_box("Plate", PLATE_SIZE, Vector3.ZERO, _plate_mat))
	plate.add_child(_box("Socket", Vector3(0.022, 0.018, 0.004), Vector3(0.0, -0.013, PLATE_SIZE.z * 0.5), _dark_mat))
	plate.add_child(_box("Light", Vector3(0.007, 0.007, 0.004), Vector3(0.036, 0.022, PLATE_SIZE.z * 0.5), _dark_mat))
	var words := Label3D.new()
	words.name = "Words"
	words.text = "LINE"
	words.font_size = 48
	words.pixel_size = 0.0004
	words.outline_size = 0
	words.modulate = Color(0.16, 0.15, 0.13)
	words.position = Vector3(-0.008, 0.019, PLATE_SIZE.z * 0.5 + 0.001)
	words.visibility_range_end = 8.0
	plate.add_child(words)
	return plate


func _box(node_name: String, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	var shape := BoxMesh.new()
	shape.size = size
	mesh.mesh = shape
	mesh.position = at
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.visibility_range_end = CABLE_METRES
	return mesh


## Under the game's world, so a world that goes takes our plates and cables with it.
func _holder() -> Node3D:
	var world := _world()
	var found := world.get_node_or_null(NodePath(HOLDER)) as Node3D
	if found == null:
		found = Node3D.new()
		found.name = HOLDER
		world.add_child(found)
		found.global_transform = Transform3D.IDENTITY
	return found


# ------------------------------------------------------------------ the cables

func _camera() -> Camera3D:
	return net.camera()


func _sync_cables() -> void:
	var cam := _camera()
	if cam == null:
		return
	var eye := cam.global_position
	var live := {}
	var built := 0
	for pid: String in _places:
		for edge: Array in _edges(place(pid)):
			if edge.size() > 4 and String(edge[4]) != "cable":
				continue   # by air: nothing to draw
			var key := "%s|%s|%s|%s|%s" % [pid, edge[0], edge[1], edge[2], edge[3]]
			live[key] = true
			var row: Dictionary = _cables.get(key, {})
			var from := port_at(String(edge[0]), int(edge[1]))
			var to := port_at(String(edge[2]), int(edge[3]))
			var via: Array = Item.clips_of(edge[5]) if edge.size() > 5 else []
			if from == Vector3.INF or to == Vector3.INF:   # a device that has not arrived here, or left
				_drop_cable(row)
				_cables.erase(key)
				continue
			var far := minf(eye.distance_to(from), eye.distance_to(to))
			if not row.is_empty() and is_instance_valid(row["mesh"]):
				if far > CABLE_FORGET:
					_drop_cable(row)
					_cables.erase(key)
					continue
				if from.distance_squared_to(row["from"]) < 0.0001 and to.distance_squared_to(row["to"]) < 0.0001 \
						and row["via"] == via:
					continue
			if far > CABLE_METRES or built >= CABLES_A_LOOK:
				continue
			built += 1
			_drop_cable(row)
			_cables[key] = {"mesh": _draw_cable(from, to, _floor_of(String(edge[0]), String(edge[2])), via), "from": from, "to": to,
				"via": via}
			_flow_old = true
	for key: String in _cables.keys():
		if not live.has(key):
			_drop_cable(_cables[key])
			_cables.erase(key)
	if _flow_old:
		_flow_old = false
		_sync_flow()


## The light in the cables, as in the game's wires: a cable whose two ends have power is live. It runs away from the Line
## socket while broadband is on, else from a box of the network. The small lights at the ports say the same.
func _sync_flow() -> void:
	var lit := {}
	for pid: String in _places:
		var edges := _edges(place(pid))
		var live := live_edges(edges, _list(place(pid).get("dark")), "" if bool(_line(pid).get("on", false)) else "line:" + pid)
		var far := flow(live, "line:" + pid)
		for edge: Array in live:
			lit[_end_key(String(edge[0]), int(edge[1]))] = true
			lit[_end_key(String(edge[2]), int(edge[3]))] = true
			for nid: String in [String(edge[0]), String(edge[2])]:
				if BOXES.has(_kind(nid)) and not far.has(nid):
					far.merge(flow(live, nid))
		for edge: Array in edges:
			var row: Dictionary = _cables.get("%s|%s|%s|%s|%s" % [pid, edge[0], edge[1], edge[2], edge[3]], {})
			if row.is_empty() or not is_instance_valid(row["mesh"]):
				continue
			var mesh: MeshInstance3D = row["mesh"]
			var a := float(far.get(String(edge[0]), INF))
			var b := float(far.get(String(edge[2]), INF))
			var on := live.has(edge) and minf(a, b) < INF
			mesh.set_instance_shader_parameter(&"live", 1.0 if on else 0.0)
			mesh.set_instance_shader_parameter(&"from_m", minf(a, b) * STEP_METRES if on else 0.0)
			mesh.set_instance_shader_parameter(&"flip", 1.0 if b < a else 0.0)


	for nid: String in _devices.keys():
		var node := _node_of(nid)
		if node == null:
			continue
		for port: int in int(Item.ports(_kind(nid))):
			var lamp := node.get_node_or_null(NodePath("Model/Light%d" % port if BOXES.has(_kind(nid)) else "RPNetJack/Light")) as MeshInstance3D
			if lamp != null:
				lamp.material_override = _free_mat if lit.has(_end_key(nid, port)) else _dark_mat
	for pid: String in _tills:
		if is_instance_valid(_tills[pid]):
			((_tills[pid] as Node).get_node(^"Light") as MeshInstance3D).material_override = _free_mat if lit.has(_end_key("till:" + pid.trim_prefix("shop:"), 0)) else _dark_mat


## The cables whose two ends both have power. `shut`: an end that gives nothing, the Line socket without broadband.
static func live_edges(edges: Array, dark: Array, shut: String) -> Array:
	return edges.filter(func(edge: Array) -> bool:
		return not (dark.has(edge[0]) or dark.has(edge[2]) or String(edge[0]) == shut or String(edge[2]) == shut))


## {nid: cables from `source`} for every device joined to it. A device on the air counts too.
static func flow(edges: Array, source: String) -> Dictionary:
	var out := {source: 0}
	var queue: Array[String] = [source]
	while not queue.is_empty():
		var here: String = queue.pop_front()
		for edge: Array in edges:
			for way: Array in [[String(edge[0]), String(edge[2])], [String(edge[2]), String(edge[0])]]:
				if way[0] == here and not out.has(way[1]):
					out[way[1]] = int(out[here]) + 1
					queue.append(way[1])
	return out


func _draw_cable(from: Vector3, to: Vector3, floor_y: float, via: Array) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = "Cable"
	mesh.mesh = tube(cable_points(from, to, floor_y, _holds(via)), CABLE_RADIUS)
	mesh.material_override = _cable_mat
	mesh.extra_cull_margin = 4.0   # as the game's
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holder().add_child(mesh)
	_draw_clips(mesh, via)
	_built += 1
	return mesh


func _drop_cable(row: Dictionary) -> void:
	if is_instance_valid(row.get("mesh")):
		(row["mesh"] as Node).queue_free()


## The height a cable lies down at: just above what the lower of its devices stands on.
func _floor_of(a: String, b: String) -> float:
	var low := INF
	for nid: String in [a, b]:
		var node := _node_of(nid)
		if node != null:
			low = minf(low, node.global_position.y + CABLE_RADIUS)
	return low if low < INF else -INF


## Where the cable runs on each of these clips.
func _holds(via: Array) -> Array:
	return via.map(func(clip: Array) -> Vector3: return Item.clip_hold(clip))


## The clips themselves, as small and black as the game's, under the cable's own node so they go with it.
func _draw_clips(under: MeshInstance3D, via: Array) -> void:
	for old: Node in under.get_children():
		old.queue_free()
	for clip: Array in via:
		var spot := _box("Clip", Vector3.ONE * 0.036, Vector3.ZERO, _dark_mat)
		under.add_child(spot)
		spot.global_position = Item.clip_point(clip) + Item.clip_normal(clip) * 0.018


## The points of a hanging cable, tight on its clips (`holds`). It lies down at `floor_y` instead of going through it.
static func cable_points(from: Vector3, to: Vector3, floor_y := -INF, holds := []) -> PackedVector3Array:
	var all: Array = [from] + holds + [to]
	var out := PackedVector3Array()
	for i: int in range(1, all.size()):
		var part := _stretch(all[i - 1], all[i], floor_y, not holds.is_empty())
		out.append_array(part if i == 1 else part.slice(1))
	return out


static func _stretch(from: Vector3, to: Vector3, floor_y: float, clipped: bool) -> PackedVector3Array:
	var far := from.distance_to(to)
	var sag := minf(far * 0.02, 0.05) if clipped else minf(far * 0.16, 0.55)   # circuit_net.gd _pin_sag, _device_sag
	var out := PackedVector3Array()
	for i in CABLE_SEGMENTS + 1:
		var t := float(i) / float(CABLE_SEGMENTS)
		var p := from.lerp(to, t)
		p.y = maxf(p.y - sag * 4.0 * t * (1.0 - t), minf(floor_y, p.y))
		out.append(p)
	return out


## UV2: metres from the first point and the whole length, which the game's cable shader reads.
static func tube(points: PackedVector3Array, radius: float) -> ArrayMesh:
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
	var along := 0.0
	var uv2s := PackedVector2Array()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in points.size():
		var tangent := points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]
		tangent = tangent.normalized() if tangent.length_squared() > 0.000001 else Vector3.FORWARD
		var side := tangent.cross(Vector3.UP)
		side = side.normalized() if side.length_squared() > 0.0001 else Vector3.RIGHT
		var other := tangent.cross(side).normalized()
		along += points[i].distance_to(points[i - 1]) if i > 0 else 0.0
		for s in CABLE_SIDES:
			uv2s.append(Vector2(along, total))
			var angle := TAU * float(s) / float(CABLE_SIDES)
			var out := side * cos(angle) + other * sin(angle)
			verts.append(points[i] + out * radius)
			norms.append(out)
		if i == 0:
			continue
		var was := (i - 1) * CABLE_SIDES
		var now := i * CABLE_SIDES
		for s in CABLE_SIDES:
			var n := (s + 1) % CABLE_SIDES
			indices.append_array([was + s, now + s, was + n, now + s, now + n, was + n])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The game's wire and water pipe shader in blue; a plain blue one if a game version has none.
static func _cable_look() -> Material:
	if not ResourceLoader.exists(CABLE_SHADER):
		return _flat(CABLE_COLOR, false)
	var mat := ShaderMaterial.new()
	mat.shader = load(CABLE_SHADER)
	for row: Array in [[&"wire_color", CABLE_COLOR], [&"pulse_color", FLOW_COLOR], [&"pulse_energy", 1.4], [&"period", 2.5],
			[&"speed", 2.2], [&"pulse_len", 0.5]]:
		mat.set_shader_parameter(row[0], row[1])
	return mat


static func _flat(color: Color, bright: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	if bright:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


# ------------------------------------------------------------------ the cable in hand: left click, as with the game's wires

func _me() -> Player:
	var me: Variant = UIManager.local_player
	if me == null or not is_instance_valid(me) or not me is Player:
		return null
	var player := me as Player
	if not player.is_inside_tree() or player.is_dead() or player.is_in_vehicle() or player.camera == null:
		return null
	return player


func _cable_in_hand(me: Player) -> bool:
	return me != null and String(me.held_item_id) == String(Item.CABLE)


func _tools_in_hand(me: Player) -> bool:
	return me != null and String(me.held_item_id) == TOOLS


func _hands_empty(me: Player) -> bool:
	return String(me.held_item_id) == "" and (me.carry == null or not me.carry.is_carrying())


## Do the clicks mean a cable now? Not while building, sitting or in a window.
func _can_click(me: Player) -> bool:
	return me != null and is_on() and not _places.is_empty() and UIManager.gameplay_has_focus() and not UIManager.is_chat_composing() \
		and not me.is_sitting() and not me.is_store_building() \
		and (me.builder == null or not (me.builder.destroy_mode or me.builder.is_building())) and not CircuitNet.is_linking()


## The device something of the world belongs to: a printer is its rack's. "" for none of ours.
func nid_under(hit: Variant) -> String:
	var node: Node = hit as Node if is_instance_valid(hit) else null
	while node != null:
		if String(node.name).begins_with(PROP) and _devices.has("p:" + String(node.name).trim_prefix(PROP)):
			return "p:" + String(node.name).trim_prefix(PROP)
		node = node.get_parent()
	return ""


## What the crosshair means: {nid, port (-1: none that fits), exact: on the port itself}, or {point, normal} of a wall or a
## ceiling that takes a clip, or {}.
func _aim(me: Player) -> Dictionary:
	var from: Vector3 = me.aim_origin()
	var way: Vector3 = me.aim_direction()
	var ask_ray := PhysicsRayQueryParameters3D.create(from, from + way * CircuitNet.PIN_REACH, 1 | 16)
	ask_ray.exclude = [me.get_rid()]
	var hit := me.get_world_3d().direct_space_state.intersect_ray(ask_ray)
	var stop: float = from.distance_to(hit["position"]) if not hit.is_empty() else INF
	var found := port_on(from, way, minf(stop + 0.12, REACH))
	if not found.is_empty():
		return found
	if hit.is_empty():
		return {}
	var nid := nid_under(hit["collider"])
	if nid != "" and place_of(nid) != "":
		return {"nid": nid, "port": free_port(nid, hit["position"]), "exact": false} if stop <= REACH else {}
	var normal := (hit["normal"] as Vector3).normalized()
	if CircuitNet.is_pin_surface(hit["collider"]) and CircuitNet.is_pin_normal(normal):
		return {"point": hit["position"], "normal": normal}
	return {}


## The port a look from `from` along `way` is on, up to `most` metres away.
func port_on(from: Vector3, way: Vector3, most: float) -> Dictionary:
	var best := {}
	var least := INF
	var ends: Array = []
	for nid: String in _devices.keys():
		var node := _node_of(nid)
		if node != null and node.global_position.distance_to(from) < PORT_METRES and place_of(nid) != "":
			for port: int in int(Item.ports(_kind(nid))):
				ends.append([nid, port, 0.03 if int(Item.ports(_kind(nid))) > 1 else 0.09])
	for pid: String in _plates:
		ends.append(["line:" + pid, 0, 0.07])
	for pid: String in _tills:
		ends.append(["till:" + pid.trim_prefix("shop:"), 0, 0.09])
	for row: Array in ends:
		var at := port_at(String(row[0]), int(row[1]))
		var along: float = (at - from).dot(way) if at != Vector3.INF else -1.0
		if along < 0.05 or along > most:
			continue
		var off := at.distance_to(from + way * along)
		if off <= float(row[2]) and off < least:
			least = off
			best = {"nid": row[0], "port": row[1], "exact": true}
	return best


## The free port of a device nearest to `at` that the cable in hand fits in, -1 for none. The Line port is for the Line
## socket's cable alone, and that one goes nowhere else.
func free_port(nid: String, at: Vector3) -> int:
	var kind := _kind(nid)
	if not Item.fits(kind, place_of(nid)):
		return -1
	var from_line: bool = not _from.is_empty() and String(_from["nid"]).begins_with("line:")
	var best := -1
	for port: int in int(Item.ports(kind)):
		if _used.has(_end_key(nid, port)) or (LINED.has(kind) and (port == 0) != from_line):
			continue
		if best < 0 or port_at(nid, port).distance_squared_to(at) < port_at(nid, best).distance_squared_to(at):
			best = port
	return best


func _is_from(nid: String, port: int) -> bool:
	return not _from.is_empty() and String(_from["nid"]) == nid and int(_from["port"]) == port


func _mine(nid: String) -> bool:
	return bool(place(place_of(nid)).get("mine", false))


## "Switch, port 3". A device with one port is just its name; the Line port says so.
func port_name(nid: String, port: int) -> String:
	var kind := _kind(nid)
	if int(Item.ports(kind)) < 2:
		return label_of(kind)
	if port == 0 and LINED.has(kind):
		return "%s, line port" % label_of(kind)
	if kind == "router" and place_of(nid).begins_with("shop:"):
		return "Router, Office port" if port == OFFICE_PORT else "Router, front port %d" % port
	return "%s, port %d" % [label_of(kind), port if LINED.has(kind) else port + 1]


## What the two clicks do on this aim: {use, alt: the words of each, "" for nothing, why: a refusal}.
func offer(aim: Dictionary) -> Dictionary:
	var out := {"use": "", "alt": "", "why": ""}
	var held := not _from.is_empty()
	if held:
		out["alt"] = "Take the last tack off" if not _via.is_empty() else "Stop"
	if aim.has("point"):
		if held:
			if _last_hold().distance_to(Item.clip_hold(Item.clip_row(aim["point"], aim["normal"]))) > RANGE:
				out["why"] = "Too far for the cable"
			elif _via.size() >= int(Item.MAX_CLIPS):
				out["why"] = "That is enough tacks for one cable"
			elif tacks_left() < 1:
				out["why"] = "No Wall Tacks left. The hardware store sells them"
			else:
				out["use"] = "Tack (%d left)" % tacks_left()
		return out
	if not aim.has("nid"):
		return out
	var nid := String(aim["nid"])
	var port := int(aim["port"])
	var label := label_of(_kind(nid))
	if not _mine(nid):
		out["why"] = "%s: not your network" % label
	elif not Item.fits(_kind(nid), place_of(nid)):
		out["why"] = "Home Hub: for a home. A shop needs a Router" if _kind(nid) == "hub" else "%s: for a business. A home needs a Home Hub" % label
	elif held and String(_from["nid"]) == nid:
		out["why"] = "The cable starts here"
	elif port < 0:
		out["why"] = "%s: no free port for this cable" % label
		if not held and _cables_in(nid) > 0:
			out["alt"] = "Unplug"
	elif _used.has(_end_key(nid, port)):
		out["why"] = "%s: in use" % port_name(nid, port)
		if not held:
			out["alt"] = "Unplug"
	elif held and _last_hold().distance_to(port_at(nid, port)) > RANGE:
		out["why"] = "Too far for the cable. Tack it on the way"
	else:
		out["use"] = "Plug in: %s" % port_name(nid, port)
	return out


## Wall Tacks in the bag that this cable has not used yet.
func tacks_left() -> int:
	var me := _me()
	return maxi(int(me.inventory.count_of(Item.TACK)) - _via.size(), 0) if me != null and me.inventory != null else 0


## Where the cable in hand was held last: its newest clip, or its port.
func _last_hold() -> Vector3:
	return Item.clip_hold(_via.back()) if not _via.is_empty() else port_at(String(_from["nid"]), int(_from["port"]))


## Left click on this aim. True when it was ours.
func click_use(aim: Dictionary) -> bool:
	var does := offer(aim)
	if String(does["use"]) == "":
		if String(does["why"]) != "":
			hood.ui.toast(String(does["why"]), 2)
		return not _from.is_empty() or aim.has("nid")
	if Time.get_ticks_msec() < _wait_until:
		return true   # the server is plugging the last one
	if aim.has("point"):
		_via.append(Item.clip_row(aim["point"], aim["normal"]))
		Sfx.play_ui(&"ui_click", -14.0)
	elif _from.is_empty():
		_from = {"nid": aim["nid"], "port": aim["port"]}
		Sfx.play_ui(&"ui_click", -14.0)
	else:
		_wait_until = Time.get_ticks_msec() + WAIT_MS
		ask({"op": "plug", "a": _from["nid"], "ap": _from["port"], "b": aim["nid"], "bp": aim["port"], "via": _via.duplicate(true)})
	_left = 0.0
	return true


## Right click: the last clip off, the cable back, or the cable under the crosshair out of its port.
func click_alt(aim: Dictionary) -> bool:
	if not _from.is_empty():
		if _via.is_empty():
			_let_go()
		else:
			_via.pop_back()
		_left = 0.0
		return true
	if String(offer(aim)["alt"]) == "":
		return false
	var nid := String(aim["nid"])
	var port := int(aim["port"])
	ask({"op": "unplug", "a": nid, "ap": port if _used.has(_end_key(nid, port)) else _first_used(nid)})
	return true


func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var use := event.is_action_pressed(USE)
	if not use and not event.is_action_pressed(ALT):
		return
	var me := _me()
	if not _can_click(me):
		return
	var done := false
	if _cable_in_hand(me):
		var aim := _aim(me)
		done = click_use(aim) if use else (click_alt(aim) or aim.has("nid"))   # never picks a box up with a cable in hand
	elif _tools_in_hand(me):
		done = _click_rack(_aim(me), use)
	elif not use and _hands_empty(me):
		done = _unplug_by_hand(_aim(me))
	if done:
		get_viewport().set_input_as_handled()


## Right click with nothing in hand: on a port its cable comes out. On the rest of a box the game's power wire is first,
## then our cables, and only then the game picks the box up.
func _unplug_by_hand(aim: Dictionary) -> bool:
	if not aim.has("nid") or not _mine(String(aim["nid"])) or _cables_in(String(aim["nid"])) == 0:
		return false
	var nid := String(aim["nid"])
	if bool(aim["exact"]) and _used.has(_end_key(nid, int(aim["port"]))):
		return click_alt(aim)
	if not BOXES.has(_kind(nid)):
		return false
	var node := _node_of(nid)
	var inlet: Node = node.get_node_or_null(^"PowerInlet") if node != null else null
	if inlet != null and not CircuitNet.neighbors_of(inlet).is_empty():
		return false
	ask({"op": "unplug", "a": nid, "ap": _first_used(nid)})
	return true


## What the two clicks do on the rack under the crosshair with the tools in hand, {} for anything else. The server says which racks are ours to
## work on (`racks` of net_place, only while `rack_vlans` is on).
func _rack_offer_at(aim: Dictionary) -> Dictionary:
	if _rack_job:
		return {"head": "Working on the rack", "use": "", "alt": "Stop", "op": "", "back": "stop"}
	var nid := String(aim.get("nid", ""))
	var racks: Variant = place(place_of(nid)).get("racks") if nid != "" and _kind(nid) == "rack" else null
	if not racks is Dictionary or not (racks as Dictionary).has(nid):
		return {}
	var me := _me()
	return rack_offer(str(racks[nid]), int(me.inventory.count_of(Item.RACK_SWITCH)) if me != null and me.inventory != null else 0)


## Pure. {head, use, alt: the words of the clicks, op, back: what they ask for}.
static func rack_offer(state: String, switches: int) -> Dictionary:
	if state == "managed":
		return {"head": "Managed Rack", "use": "", "alt": "Take the rack switch out", "op": "", "back": "rack_out"}
	if state == "open":
		return {"head": "Managed Rack, not finished", "use": "Finish it", "alt": "Take the rack switch out", "op": "rack_done", "back": "rack_out"}
	if switches < 1:
		return {"head": "Rack: needs a Managed Rack Switch", "use": "", "alt": "", "op": "", "back": ""}
	return {"head": "Rack", "use": "Fit a Managed Rack Switch", "alt": "", "op": "rack_in", "back": ""}


static func rack_words(does: Dictionary) -> Dictionary:
	if does.is_empty():
		return {}
	var keys := PackedStringArray()
	if String(does["use"]) != "":
		keys.append("[%s] %s" % [USE, does["use"]])
	if String(does["alt"]) != "":
		keys.append("[%s] %s" % [ALT, does["alt"]])
	return {"head": String(does["head"]), "keys": "  ".join(keys)}


func _click_rack(aim: Dictionary, use: bool) -> bool:
	var does := _rack_offer_at(aim)
	if does.is_empty():
		return false
	var op := String(does["op"] if use else does["back"])
	if op == "stop":
		ask({"op": "stop"})
	elif op != "":
		ask({"op": op, "rack": String(aim["nid"])})
	return true


func _first_used(nid: String) -> int:
	for port: int in int(Item.ports(_kind(nid))):
		if _used.has(_end_key(nid, port)):
			return port
	return 0


# ------------------------------------------------------------------ the words of the two clicks, over the hotbar

func _make_hint() -> Control:
	var root := Control.new()
	root.name = "HoodRpNetHint"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -300.0
	box.offset_right = 300.0
	box.offset_top = -260.0
	box.offset_bottom = -200.0
	root.add_child(box)
	for id: String in ["Head", "Keys"]:
		var label: Label = hood.ui.text("", false)
		label.name = id
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(label)
	root.visible = false
	_hint = root
	return root


## {head, keys} for this aim. `keys` carries the game's own names of the two clicks, which it draws as key caps.
func hint_words(aim: Dictionary) -> Dictionary:
	var does := offer(aim)
	var head := "Network Cable: aim at a port"
	if not _from.is_empty():
		head = "Cable from %s" % port_name(String(_from["nid"]), int(_from["port"]))
		if not _via.is_empty():
			head += ", on %d tack%s" % [_via.size(), "" if _via.size() == 1 else "s"]
	if String(does["why"]) != "":
		head = String(does["why"])
	var keys := PackedStringArray()
	if String(does["use"]) != "":
		keys.append("[%s] %s" % [USE, does["use"]])
	if String(does["alt"]) != "":
		keys.append("[%s] %s" % [ALT, does["alt"]])
	return {"head": head, "keys": "  ".join(keys)}


func _show_hint(words: Dictionary) -> void:
	if not is_instance_valid(_hint):
		return
	_hint.visible = not words.is_empty()
	if words.is_empty() or words == _hint_now:
		return
	_hint_now = words
	(_hint.get_node(^"Box/Head") as Label).text = String(words["head"])
	InputHints.show_in(_hint.get_node(^"Box/Keys") as Label, String(words["keys"]))


# ------------------------------------------------------------------ the markers and the E spots

func _sync_spots() -> void:
	var me := _me()
	var cable := _cable_in_hand(me)
	if not _from.is_empty() and not cable:
		_let_go()
	var want := {}
	if me != null:
		var eye: Vector3 = me.camera.global_position
		if cable or _hands_empty(me):
			for nid: String in _devices.keys():
				var node := _node_of(nid)
				if node != null and node.global_position.distance_to(eye) < PORT_METRES + 2.0:
					_want_device(want, nid, node, eye, cable)
		for pid: String in _plates:
			var plate: Node3D = _plates[pid]
			if plate.global_position.distance_to(eye) < PORT_METRES:
				want["line:%s|line" % pid] = {"what": "line", "nid": "line:%s" % pid, "port": 0, "under": plate,
					"at": Vector3(0.0, 0.0, 0.05), "size": Vector3(0.17, 0.15, 0.1), "priority": 2}
		for pid: String in _tills:
			var nid := "till:" + pid.trim_prefix("shop:")
			var used := _used.has(_end_key(nid, 0)) and _mine(nid)
			if (cable or (_hands_empty(me) and used)) and (_tills[pid] as Node3D).global_position.distance_to(eye) < (PORT_METRES if cable else UNPLUG_METRES):
				want[_end_key(nid, 0)] = {"what": "mark" if cable else "port", "nid": nid, "port": 0, "under": _tills[pid], "at": Vector3.ZERO,
					"size": Vector3.ONE * 0.14, "priority": 4}
	for key: String in _spots.keys():
		var old: Variant = _spots[key]
		if is_instance_valid(old) and want.has(key) and (old as Node).get_parent() == want[key]["under"] \
				and (old as Spot).what == String(want[key]["what"]):
			continue
		_spots.erase(key)
		if is_instance_valid(old):
			(old as Node).queue_free()
	for key: String in want:
		if not _spots.has(key):
			_spots[key] = _make_spot(want[key])
		_dress(_spots[key], cable)


## The spots one device needs now: a marker on every port with a cable in hand, E on the used ones with empty hands.
func _want_device(want: Dictionary, nid: String, node: Node3D, eye: Vector3, cable: bool) -> void:
	if place_of(nid) == "" or not Item.fits(_kind(nid), place_of(nid)):
		return   # not in a place with a network, a Router in a home or a Home Hub in a shop
	var item: StringName = _devices[nid]["item"]
	var ports := int(Item.ports(_kind(nid)))
	for port in ports:
		if not cable and not (_used.has(_end_key(nid, port)) and _mine(nid)):
			continue
		var at: Vector3 = Item.port_local(item, port)
		if (node.global_transform * at).distance_to(eye) > (PORT_METRES if cable else UNPLUG_METRES):
			continue
		want[_end_key(nid, port)] = {"what": "mark" if cable else "port", "nid": nid, "port": port, "under": node, "at": at,
			"size": Vector3.ONE * (0.046 if ports > 1 else 0.14), "priority": 2}


func _make_spot(row: Dictionary) -> Spot:
	var spot := Spot.new()
	spot.name = "RPNet_%s_%d" % [row["what"], int(row["port"])]
	spot.part = self
	spot.what = row["what"]
	spot.nid = row["nid"]
	spot.port = int(row["port"])
	if spot.what != "mark":
		var area := Interactable.new()
		area.name = "Interactable"
		area.display_name = "Port"
		area.verb = "Unplug"
		area.max_distance = REACH
		area.interact_priority = int(row["priority"])
		area.sound_on_interact = &""
		area.punch_on_interact = false
		area.prompt_provider = prompt_for.bind(spot)
		area.info_provider = func(_player: Node) -> bool: return not _can_press(spot)
		var shape := CollisionShape3D.new()
		shape.name = "Shape"
		var box := BoxShape3D.new()
		box.size = row["size"]
		shape.shape = box
		area.add_child(shape)
		spot.add_child(area)
		spot.area = area
	if spot.what != "port":
		spot.mark = _box("Mark", Vector3.ONE * MARK_SIZE, Vector3.ZERO, _free_mat)
		spot.add_child(spot.mark)
	(row["under"] as Node).add_child(spot)
	spot.position = row["at"]
	return spot


func _dress(spot: Spot, cable: bool) -> void:
	if spot.mark != null:
		var used := _used.has(_end_key(spot.nid, spot.port)) or _is_from(spot.nid, spot.port)
		spot.mark.visible = cable
		spot.mark.material_override = _used_mat if used else _free_mat


func _can_press(spot: Spot) -> bool:
	return is_instance_valid(spot) and _mine(spot.nid) and (spot.what != "line" or _used.has(_end_key(spot.nid, 0)))


## What an E spot says. Our words only; the keycaps are the game's.
func prompt_for(_player: Node, spot: Spot) -> String:
	if not is_instance_valid(spot):
		return ""
	var label := "Internet slot" if spot.what == "line" else port_name(spot.nid, spot.port)
	if not _mine(spot.nid):
		return label if spot.what == "line" else "%s: not your network" % label
	if spot.what == "line" and not _used.has(_end_key(spot.nid, 0)):
		return label   # nothing in it to pull; a cable goes in with the cable in hand, broadband is bought on a computer
	return "Unplug: %s" % label


## The look prompt of a Home Hub, Switch, Router or Desk Printer itself.
func _box_prompt(_player: Node, nid: String) -> String:
	var me := _me()
	return box_words(_kind(nid), is_on() and place_of(nid) != "", _mine(nid), _cables_in(nid), is_dark(nid), String(me.held_item_id) if me != null else "")


## What E on the box itself does, in its prompt: only what a hand does there (Rekington, 2026-12-22). The holder of a Home Hub,
## Switch or Router holds its reset button; anybody at a Desk Printer puts in what is in the hand or takes out what is in it.
## Anybody else reads the front of a box. No port list, name, wireless or DHCP: those are on a computer, Network Map.
func box_words(kind: String, placed: bool, mine: bool, cables: int, dark: bool, held: String) -> String:
	var label := label_of(kind)
	if not placed:
		return label
	var said := ""
	if kind == "printer":
		said = "%s: %s" % [label, "put paper in" if held == PAPER else ("change the ink" if held == INK else "take out the sheets")]
	elif mine:
		said = "%s: hold the reset button" % label
	else:
		said = "%s, %s in" % [label, "1 cable" if cables == 1 else "%d cables" % cables]
	return said + ("\nNo power: run a wire from a splitter to its back" if dark else "")


## E went through on one of our spots: the cable of that port, or of the internet slot, comes out.
func _press(spot: Spot) -> void:
	if not is_on() or not _can_press(spot):
		return
	ask({"op": "unplug", "a": spot.nid, "ap": spot.port})
	_left = 0.0


# ------------------------------------------------------------------ the loose end

## The cable from its port over its clips to what the crosshair is on, else to the hand. Every frame.
func _follow_hand(me: Player, aim: Dictionary) -> void:
	var start := port_at(String(_from["nid"]), int(_from["port"]))
	if me == null or start == Vector3.INF or _world() == null or not is_on():
		_let_go()
		return
	var view: Transform3D = me.camera.global_transform
	var end: Vector3 = view * Vector3(0.0, -0.12, -HELD_METRES)
	if _last_hold().distance_to(end) > RANGE + 1.0:
		_let_go()
		hood.ui.toast("Too long. Tack the cable on a wall or the ceiling on the way.", 2)
		return
	if String(offer(aim)["use"]) != "":
		end = port_at(String(aim["nid"]), int(aim["port"])) if aim.has("nid") \
			else Item.clip_hold(Item.clip_row(aim["point"], aim["normal"]))
	var there := _loose != null and is_instance_valid(_loose)
	if there and _loose_via == _via and end.distance_squared_to(_loose_ends[1]) < 0.0004 and start.distance_squared_to(_loose_ends[0]) < 0.0004:
		return
	_loose_ends = [start, end]
	if not there:
		_loose = MeshInstance3D.new()
		_loose.name = "LooseEnd"
		_loose.material_override = _held_mat
		_loose.extra_cull_margin = 4.0
		_loose.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_holder().add_child(_loose)
	_loose.mesh = tube(cable_points(start, end, me.global_position.y + CABLE_RADIUS, _holds(_via)), CABLE_RADIUS)
	if not there or _loose_via != _via:
		_draw_clips(_loose, _via)
	_loose_via = _via.duplicate(true)


func _let_go() -> void:
	_from = {}
	_via = []
	_wait_until = 0
	_loose_via = []
	_loose_ends = [Vector3.INF, Vector3.INF]
	if _loose != null and is_instance_valid(_loose):
		_loose.queue_free()
	_loose = null


# ------------------------------------------------------------------ the line under a printer's prompt

## patches/net_prompt.gd: the network line for whatever the look prompt is on, "" for nothing.
func line_for(target_id: int) -> String:
	if not is_on() or _places.is_empty() or not is_instance_id_valid(target_id):
		return ""
	var node := instance_from_id(target_id) as Node
	var item := ""
	while node != null and not String(node.name).begins_with(PROP):
		if node is MoneyPrinter:
			item = String(node.get(&"item_id"))
		node = node.get_parent()
	if node == null or item == "":
		return ""
	var nid := "p:" + String(node.name).trim_prefix(PROP)
	if _kind(nid) != "rack" or not _mine(nid):
		return ""
	var wired := _used.has(_end_key(nid, 0))
	var pid := place_of(nid)
	if wired:
		_ask_view(pid)
	var row: Dictionary = ((_views.get(pid, {}) as Dictionary).get("nodes", {}) as Dictionary).get(nid, {})
	if wired and String(row.get("rack_why", "")) != "":   # a rack switch that still waits for something
		return "Rack switch: " + String(row["rack_why"])
	return rack_line(wired, bool(row.get("linked", false)), net.feature_on(BONUS), item.begins_with(MINER), _member)


## What a rack's prompt says about the network. A miner never tells somebody KASTEL has not let in what it is for.
static func rack_line(wired: bool, linked: bool, bonus: bool, miner: bool, member: bool) -> String:
	if not bonus:
		return "On the network" if wired else ""
	var quiet := miner and not member
	if wired and linked:
		return "Linked through a Switch" + ("" if quiet else (": mines more" if miner else ": prints more"))
	if wired:
		return "Not linked: needs a Switch and a home computer, all with power"
	return "Not linked: needs a cable to a Switch" + ("" if quiet else (" to mine more" if miner else " to print more"))


## The linked state is only in net_view: asked for once per change of the place.
func _ask_view(pid: String) -> void:
	var now := Time.get_ticks_msec()
	_wanted_ms = now
	if now - _view_ms < VIEW_GAP_MS:
		return
	if _views.has(pid) and int(_views[pid]["rev"]) == int(place(pid).get("rev", -1)):
		return
	_view_ms = now
	_watching = pid
	ask({"op": "view", "pid": pid})


# ------------------------------------------------------------------ for the tester

func report() -> Dictionary:
	var marks := 0
	for spot: Variant in _spots.values():
		if is_instance_valid(spot) and (spot as Spot).mark != null and (spot as Spot).mark.visible:
			marks += 1
	return {"on": is_on(), "item": Item != null, "places": _places.size(), "devices": _devices.size(), "plates": _plates.size(),
		"cables": _cables.size(), "built": _built, "spots": _spots.size(), "marks": marks, "loose": not _from.is_empty()}
