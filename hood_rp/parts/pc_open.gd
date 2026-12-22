extends Node
## Working on a computer by hand (feature `pc_open_case`; server modules/pc_open.gd; docs/computer_parts.md). MIT License, Copyright
## (c) 2026 Rekington.
##
## With the Precision Computing Tools in the hand the key of a cargo case (O) takes the side off the computer in front of you and puts it back.
## While it is off everybody near sees the board that stands beside the tower, with the parts that are in it. Whoever opened it looks at a
## part and holds nothing: the game's interact key takes it out, or puts one from the pockets in an empty socket; O at an empty socket picks
## the next part that goes in there. Every step is one bar, and the server runs the clock: walking off or putting the tools away stops it.
## With the Networking and Diagnostic Tools O tests the computer.
##
## A Rack Rig that lies on the ground is worked on the same way: its board stands over it, larger, with a last socket, Finish (parts/rigs.gd).
##
## Nothing is decided here. Also: the items (pc_catalog.gd) and their prices on this client, and the word for a computer that does not start
## (dead_text, for parts/computer_screen.gd). On a server that isn't ours nothing is drawn, no key does anything and prices are the game's.

const META := &"hood_rp_pc_open"
const FEATURE := "pc_open_case"
const CHANNEL := "pc_case"
const SHARE := "pc_cases_open"
const DEAD := "pc_dead"
const LOOK_EVERY := 0.2
const SEE_METRES := 14.0
const REACH := 2.6
const AIM := 0.55               # radians off the crosshair, for O
## The board that stands beside the tower, in the computer's own space (+Z is the player's side), and where each socket is on it.
const BOARD_AT := Vector3(0.5, 1.09, 0.1)
const BOARD_SIZE := Vector3(0.44, 0.38, 0.012)
const SPOTS := {
	"b0.board": [Vector2(-0.165, -0.14), Vector2(0.07, 0.05)], "b0.cpu.0": [Vector2(-0.05, 0.08), Vector2(0.075, 0.075)], "fan.0": [Vector2(-0.15, 0.1), Vector2(0.07, 0.07)],
	"b0.ram.0": [Vector2(0.03, 0.09), Vector2(0.02, 0.13)], "b0.ram.1": [Vector2(0.07, 0.09), Vector2(0.02, 0.13)], "b0.ram.2": [Vector2(0.11, 0.09), Vector2(0.02, 0.13)],
	"b0.ram.3": [Vector2(0.15, 0.09), Vector2(0.02, 0.13)], "b0.gpu.0": [Vector2(-0.07, -0.025), Vector2(0.18, 0.03)], "b0.card.0": [Vector2(-0.05, -0.075), Vector2(0.12, 0.026)],
	"b0.card.1": [Vector2(-0.05, -0.112), Vector2(0.12, 0.026)], "b0.card.2": [Vector2(-0.05, -0.149), Vector2(0.12, 0.026)],
	"bay.0": [Vector2(0.13, -0.03), Vector2(0.12, 0.04)], "bay.1": [Vector2(0.13, -0.085), Vector2(0.12, 0.04)], "bay.2": [Vector2(0.13, -0.14), Vector2(0.12, 0.04)],
}
const THICK := {"cpu": 0.025, "fan": 0.05, "ram": 0.045, "gpu": 0.06, "card": 0.05, "drive": 0.03, "board": 0.01, "link": 0.03, "print": 0.07}
const EMPTY_COLOR := Color(0.05, 0.05, 0.06)
const PLATE_COLOR := Color(0.3, 0.31, 0.33)
const WORDS := {"open": "Opening the case", "close": "Closing the case", "fit": "Fitting the part", "out": "Taking the part out", "test": "Testing", "finish": "Finishing the rig"}


## The host of one socket's prompt: the game's Interactable calls activate_local on its parent.
class Socket extends Node3D:
	var part: Object
	var place := ""
	var path := ""

	func activate_local(_player: Node) -> void:
		if part != null and is_instance_valid(part):
			part.call(&"_press", self)


var hood
var net: Node
var Catalog: GDScript
var _boards := {}              # path -> {root: Node3D, has: the parts it was drawn with, mine: bool}
var _pick := {}                # socket -> how many times O was pressed there
var _job := {}                 # {what, from, long}
var _stood := {}               # path of an open rig -> where its board stands
var scratch := {}              # the self test's own open cases (selftest_pccase.gd)
var _left := 0.0
var _was_prices := {}
var _hud: Control
var _label: Label
var _back: ColorRect
var _fill: ColorRect


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	Catalog = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("pc_catalog.gd"))
	Catalog.register(hood, "hood_rp")
	hood.ui.add_hud(_make_hud, "hood_rp")
	net.on(CHANNEL, _on_said)
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features":
			_prices()
		if key == SHARE:
			_left = 0.0)
	net.active_changed.connect(func(on: bool) -> void:
		_prices()
		if not on:
			_job = {}
			_clear())


func _exit_tree() -> void:
	_clear()
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


## As the server does (modules/pc_cases.gd): what a part and a computer cost, and whether the network cards go in.
func _prices() -> void:
	Catalog.set_net_cards(_net_cards())
	var cases: bool = net.active and net.feature_on("pc_cases") and net.feature_on("pc_logon") and net.feature_on("pc_shell") and net.feature_on("computers")
	Catalog.set_prices(cases, cases and net.feature_on("pc_part_items") and net.feature_on("pc_parts") and net.feature_on("home_network"), _was_prices)


func is_on() -> bool:
	return net != null and net.active and net.feature_on(FEATURE) and net.feature_on("pc_part_items") and net.feature_on("pc_cases")


func _net_cards() -> bool:
	return net.active and net.feature_on("net_cards")


## parts/rigs.gd, null when it is not there.
func _rigs() -> Node:
	var rigs: Variant = Engine.get_meta(&"hood_rp_rigs") if Engine.has_meta(&"hood_rp_rigs") else null
	return rigs as Node if rigs is Object and is_instance_valid(rigs) else null


## "small", "medium" or "large" for an open Rack Rig, "" for a computer.
func _size(path: String) -> String:
	return String((_shared(SHARE).get(path, {}) as Dictionary).get("size", "")) if _rigs() != null else ""


func _shared(key: String) -> Dictionary:
	if key == SHARE and not scratch.is_empty():
		return scratch
	var table: Variant = net.shared(key, {}) if net != null and net.active else {}
	return table if table is Dictionary else {}


## Why this computer does not start, "" when it does.
func dead_text(node: Node) -> String:
	if not is_on() or node == null or not node.is_inside_tree():
		return ""
	var path := String(node.get_path())
	return "The case is open" if _shared(SHARE).has(path) else String(_shared(DEAD).get(path, ""))


## What O does at this computer now, for the end of its prompt, "" for nothing.
func prompt_part(node: Node) -> String:
	var hand := _hand()
	if not is_on() or node == null or not node.is_inside_tree() or hand == "":
		return ""
	if hand == String(Catalog.TOOLS_NET):
		return "%s: test it" % _key()
	if hand != String(Catalog.TOOLS_PC):
		return ""
	return "%s: close the case" % _key() if _shared(SHARE).has(String(node.get_path())) else "%s: open the case" % _key()


func _key() -> String:
	var binds: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	return String((binds as Object).call(&"key_text", "case_open")) if binds is Object and is_instance_valid(binds) else "O"


func _me() -> Player:
	var me: Variant = UIManager.local_player
	if me == null or not is_instance_valid(me) or not me is Player:
		return null
	var player := me as Player
	return player if player.is_inside_tree() and not player.is_dead() and not player.is_in_vehicle() and player.camera != null else null


func _hand() -> String:
	var me := _me()
	return String(me.held_item_id) if me != null else ""


# ------------------------------------------------------------------ the second key

func _unhandled_input(event: InputEvent) -> void:
	if not is_on() or _me() == null or not event.is_pressed() or event.is_echo():
		return
	var binds: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if not binds is Object or not is_instance_valid(binds) or not bool((binds as Object).call(&"pressed", event, "case_open")) or not UIManager.gameplay_has_focus():
		return
	var hand := _hand()
	if hand != String(Catalog.TOOLS_PC) and hand != String(Catalog.TOOLS_NET):
		return
	var socket := _socket_ahead()
	var node: Node3D = get_node_or_null(NodePath(socket.path)) as Node3D if socket != null else null
	if node == null:
		node = _rigs().ahead(_me(), _shared(SHARE)) if _rigs() != null else null
	if node == null:
		node = _computer_ahead()
	if node == null:
		return
	get_viewport().set_input_as_handled()
	var path := String(node.get_path())
	if hand == String(Catalog.TOOLS_NET):
		_ask({"op": "test", "path": path})
		return
	if socket != null and socket.path == path and choices(path, socket.place).size() > 1:
		_pick[socket.place] = int(_pick.get(socket.place, 0)) + 1   # another of the parts that go in there
		return
	_ask({"op": "stop"} if not _job.is_empty() else {"op": "close" if _shared(SHARE).has(path) else "open", "path": path})


func _ask(data: Dictionary) -> void:
	net.request(CHANNEL, data)


## The computer of ours the crosshair is on or nearest to, within reach.
func _computer_ahead() -> Node3D:
	var me := _me()
	var screens: Variant = Engine.get_meta(&"hood_rp_computer_screen") if Engine.has_meta(&"hood_rp_computer_screen") else null
	if me == null or not screens is Object or not is_instance_valid(screens):
		return null
	var eye: Transform3D = me.camera.global_transform
	var best: Node3D = null
	var least := AIM
	for node: Node in get_tree().get_nodes_in_group(&"placed_prop"):
		if not node is Desk or String(screens.Item.device_of((node as Desk).item_id)) == "":
			continue
		var at := (node as Node3D).global_transform * Vector3(0.45, 1.1, 0.0)
		if me.global_position.distance_to((node as Node3D).global_position) > REACH + 0.4:
			continue
		var off := (-eye.basis.z).angle_to(at - eye.origin)
		if off < least:
			least = off
			best = node as Node3D
	return best


func _socket_ahead() -> Socket:
	var me := _me()
	var spot: Variant = me.interaction.focused if me != null and me.interaction != null else null
	return (spot as Node).get_parent() as Socket if is_instance_valid(spot) and spot is Node else null


# ------------------------------------------------------------------ the sockets

## The parts in our pockets that go in this socket: [item id].
func choices(path: String, place: String) -> Array:
	var me := _me()
	var out: Array = []
	if me == null or me.inventory == null:
		return out
	var h := _holder(path)
	if place == "finish":
		return _rigs().coins(h) if _rigs() != null else out
	for slot: Dictionary in me.inventory.slots:
		var id := String(slot.get("id", ""))
		if not out.has(id) and Catalog.kind_of(id) != "" and String(slot.get("unpaid", "")) == "" and String(_rules(path).why_not_in(h, place, id)) == "":
			out.append(id)
	return out


## Who says what fits: the catalog, for a rig its own rules on top.
func _rules(path: String) -> Object:
	return _rigs().Rules if _size(path) != "" else Catalog


## The open case as the catalog reads it, from what the server shares: item ids, no serials.
func _holder(path: String) -> Dictionary:
	var h: Dictionary = _rigs().Rules.shape(_size(path)) if _size(path) != "" else Catalog.holder()
	var has: Variant = (_shared(SHARE).get(path, {}) as Dictionary).get("has", {})
	for place: Variant in has if has is Dictionary else {}:
		if Catalog.has_socket(h, str(place)):
			Catalog.put(h, str(place), {"id": str(has[place]), "sn": str(place)})
	return h


func _chosen(path: String, place: String) -> String:
	var all := choices(path, place)
	return String(all[int(_pick.get(place, 0)) % all.size()]) if not all.is_empty() else ""


func prompt_for(_player: Node, socket: Socket) -> String:
	if not _job.is_empty():
		return "One thing at a time"
	var h := _holder(socket.path)
	if socket.place == "finish":
		return String(_rigs().finish_line(h, _chosen(socket.path, "finish"), _key())) if _rigs() != null else ""
	var there := String((Catalog.at(h, socket.place) as Dictionary).get("id", ""))
	if there != "":
		var why := String(_rules(socket.path).why_not_out(h, socket.place))
		return "%s. %s" % [ItemDB.display_name(StringName(there)), why if why != "" else "Take it out"]
	var id := _chosen(socket.path, socket.place)
	if id == "":
		return "%s: empty" % Catalog.KINDS[Catalog.takes(socket.place)]
	return "Fit %s%s" % [ItemDB.display_name(StringName(id)), "   %s: another" % _key() if choices(socket.path, socket.place).size() > 1 else ""]


func _can_press(socket: Socket) -> bool:
	if not _job.is_empty() or _hand() != String(Catalog.TOOLS_PC):
		return false
	var h := _holder(socket.path)
	if socket.place == "finish":
		return _rigs() != null and String(_rigs().Rules.why_unfinished(h)) == "" and (String(_rigs().Rules.kind_of(h)) == "printer" or _chosen(socket.path, "finish") != "")
	if not (Catalog.at(h, socket.place) as Dictionary).is_empty():
		return String(_rules(socket.path).why_not_out(h, socket.place)) == ""
	return _chosen(socket.path, socket.place) != ""


func _press(socket: Socket) -> void:
	if not _can_press(socket):
		return
	if socket.place == "finish":
		_ask({"op": "finish", "path": socket.path, "id": _chosen(socket.path, "finish")})
		return
	var there: Dictionary = Catalog.at(_holder(socket.path), socket.place)
	_ask({"op": "out", "path": socket.path, "at": socket.place} if not there.is_empty()
		else {"op": "fit", "path": socket.path, "at": socket.place, "id": _chosen(socket.path, socket.place)})


# ------------------------------------------------------------------ the board in the world

func _process(delta: float) -> void:
	_bar()
	_left -= delta
	if _left > 0.0:
		return
	_left = LOOK_EVERY
	_look()


func _look() -> void:
	var table := _shared(SHARE) if is_on() else {}
	var cam: Camera3D = net.camera() as Camera3D if net != null else null
	for path: String in _boards.keys():
		if not table.has(path) or not is_instance_valid(_boards[path]["root"]):
			_drop(path)
	for path: String in _stood.keys():
		if not table.has(path):
			_stood.erase(path)
	if cam == null:
		return
	for path: String in table:
		var row: Dictionary = table[path]
		var node := get_tree().root.get_node_or_null(NodePath(path)) as Node3D
		if node == null or not (node is Desk or (node is ItemPickup and String(row.get("size", "")) != "" and _rigs() != null)) or node.global_position.distance_to(cam.global_position) > SEE_METRES:
			_drop(path)
			continue
		var me := _me()
		var mine: bool = me != null and int(row.get("by", 0)) == me.peer_id and _hand() == String(Catalog.TOOLS_PC)
		if not _boards.has(path) or _boards[path]["has"] != row.get("has", {}) or _boards[path]["mine"] != mine:
			_drop(path)
			_boards[path] = {"root": _build(node, path, row.get("has", {}), mine), "has": (row.get("has", {}) as Dictionary).duplicate(), "mine": mine}


func _drop(path: String) -> void:
	if _boards.has(path) and is_instance_valid(_boards[path]["root"]):
		(_boards[path]["root"] as Node).queue_free()
	_boards.erase(path)


func _clear() -> void:
	for path: String in _boards.keys():
		_drop(path)


## The board with its parts, a child of the computer, on this client only. `mine`: with a prompt on every socket.
func _build(node: Node3D, path: String, has: Dictionary, mine: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "RPOpenCase"
	node.add_child(root)
	var rig := _size(path)
	var spots: Dictionary = SPOTS
	var panels: Array = [Vector2.ZERO]
	var plate := BOARD_SIZE
	if rig == "":
		root.position = BOARD_AT
	else:   # over the rig, whichever way it lies; it stays as it was first put
		spots = _rigs().spots(rig, SPOTS)
		panels = _rigs().panels(rig)
		plate = Vector3(_rigs().plate(rig).x, _rigs().plate(rig).y, BOARD_SIZE.z)
		var cam: Camera3D = net.camera() as Camera3D
		if not _stood.has(path):
			_stood[path] = _rigs().stand(node, rig, cam.global_position if cam != null else node.global_position + Vector3.BACK)
		root.top_level = true
		root.global_transform = _stood[path]
	root.add_child(_box(plate, Vector3.ZERO, PLATE_COLOR))
	for b: int in panels.size():
		var under := String(has.get("b%d.board" % b, ""))
		if under != "":
			root.add_child(_box(Vector3(BOARD_SIZE.x * 0.7, BOARD_SIZE.y * 0.86, 0.008), Vector3(panels[b].x - 0.05, panels[b].y + 0.01, 0.009), _color(under)))
	for place: String in spots:
		var at: Vector2 = spots[place][0]
		var size: Vector2 = spots[place][1]
		var last := place == "finish"
		var id := String(has.get(place, ""))
		if place.begins_with("b0.card") and place != "b0.card.0" and id == "" and not _net_cards():
			continue   # the sockets of the network cards
		var thick := float(THICK[Catalog.takes(place)]) if id != "" else (0.02 if last else 0.004)
		var front := 0.014
		if last:
			root.add_child(_box(Vector3(size.x, size.y, thick), Vector3(at.x, at.y, front + thick * 0.5), UITheme.ACCENT))
		elif not place.ends_with(".board"):
			root.add_child(_box(Vector3(size.x, size.y, thick), Vector3(at.x, at.y, front + thick * 0.5), _color(id) if id != "" else EMPTY_COLOR))
		if not mine:
			continue
		var socket := Socket.new()
		socket.name = "Socket_" + place.replace(".", "_")
		socket.part = self
		socket.place = place
		socket.path = path
		var area := Interactable.new()
		area.name = "Interactable"
		area.display_name = "Finish" if last else String(Catalog.KINDS[Catalog.takes(place)])
		area.verb = "Work on"
		area.max_distance = REACH
		area.interact_priority = 3   # the computer's own volume is behind it
		area.sound_on_interact = &""
		area.punch_on_interact = false
		area.prompt_provider = prompt_for.bind(socket)
		area.info_provider = func(_player: Node) -> bool: return not _can_press(socket)
		var shape := CollisionShape3D.new()
		shape.name = "Shape"
		var volume := BoxShape3D.new()
		volume.size = Vector3(maxf(size.x, 0.034), maxf(size.y, 0.034), 0.07)
		shape.shape = volume
		area.add_child(shape)
		socket.add_child(area)
		root.add_child(socket)
		socket.position = Vector3(at.x, at.y, 0.05)
	return root


func _color(id: String) -> Color:
	var item := ItemDB.get_item(StringName(id))
	return item.tint if item != null else PLATE_COLOR


static func _box(size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	out.mesh = mesh
	out.material_override = RetroStyle.material(color, RetroStyle.TextureKind.NOISE)
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.position = at
	return out


# ------------------------------------------------------------------ the bar

func _on_said(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if String(d.get("op", "")) == "job":
		_job = {"what": String(d.get("what", "")), "from": Time.get_ticks_msec(), "long": maxf(float(d.get("long", 1.0)), 0.1)}
		return
	_job = {}
	if String(d.get("text", "")) != "":
		hood.ui.toast(String(d["text"]), 1 if bool(d.get("ok", false)) else 2)


## As the bar of a cargo case that is forced (views/cases.gd).
func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpPcOpen"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -160.0
	box.offset_right = 160.0
	box.offset_top = -190.0
	box.offset_bottom = -150.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_label = hood.ui.text("", false)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_label)
	_back = ColorRect.new()
	_back.color = UITheme.PANEL_LIGHT
	_back.custom_minimum_size = Vector2(320, 8)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_back)
	_fill = ColorRect.new()
	_fill.color = UITheme.ACCENT
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.size = Vector2(0, 8)
	_back.add_child(_fill)
	root.visible = false
	_hud = root
	return root


func _bar() -> void:
	if not is_instance_valid(_hud):
		return
	var done := 0.0
	if not _job.is_empty():
		done = (Time.get_ticks_msec() - int(_job["from"])) / (float(_job["long"]) * 1000.0)
		if done > 2.0:   # the server went quiet
			_job = {}
	_hud.visible = not _job.is_empty()
	if _hud.visible:
		_label.text = hood.t("%s   (walk off to stop)" % String(WORDS.get(_job["what"], "Working")))
		_fill.size = Vector2(_back.size.x * clampf(done, 0.0, 1.0), _back.size.y)
