extends HBoxContainer
## HOOD 2000: Network Map: the home's network as boxes and lines, the Line socket on top and every row one cable further
## from it. A press on a box tells what it is, port by port; boxes may be dragged, which only this PC remembers. Names and the
## wireless of a Home Hub are changed here, and the settings of a device in a box of their own (netmap_set.gd): cables are
## plugged by hand in the world. A box has no page of its own (Rekington, 2026-12-22): all it tells and all it sets is here.
## MIT License, Copyright (c) 2026 Rekington. Design 3.21 and 10.6.
##
## It asks `net_view` (server modules/netmap.gd) and os_shell.gd gives the answer to net_seen(). docs/home_network.md has
## the fields. With `act` in it a device can be the target (netmap_target.gd); with that, or with machines that have an address of their
## own (`inside`), there is also a list by kind. Without both it is the map alone.

const BOX := Vector2(92, 58)
const ROW := 86.0
const COLUMN := 102.0
const SIDE := 184.0
const PULL := 4.0
const WAY_HIGH := 22.0
const LINE := "line"
const ICONS := {"hub": "net_hub", "switch": "net_switch", "router": "net_router", "line": "net_line", "pc": "net_pc", "rack": "net_rack", "printer": "net_printer", "till": "net_pc"}
const KINDS := {"hub": "Home Hub", "switch": "Switch", "router": "Router", "line": "Line socket", "pc": "Computer", "rack": "Rack", "printer": "Desk Printer", "till": "Shop computer"}
const STATES := {"online": "Online", "network": "On the network, no internet", "off": "Not wired", "dark": "No power", "outside": "Touched at the power box"}
const WORDS := {
	"line": "Where the broadband comes into the home. A cable goes from here to the Home Hub.",
	"hub": "Brings the broadband to what is plugged into it, and by Wi-Fi to a computer with a Wireless Card whose cable fails.",
	"switch": "More sockets for the same network. A plain Switch can not split it: every device has an address on 192.168.10. Racks plugged in here are read by the computer.",
	"managed": "Eight ports with a VLAN each. Automatic is like a plain Switch. Access puts what is plugged in there into one VLAN. Trunk carries several: for a cable to the box or another switch, and for a computer, which then has an address in each. Two VLANs do not see each other, and each has the internet.",
	"managed_hub": "A Home Hub that serves only the VLANs you list in its Settings. With none listed it is a plain Home Hub.",
	"managed_router": "A Router that serves only the VLANs you list in its Settings: 30 is the front, 40 the office. With none listed it is a plain Router.",
	"router": "For a business. A home needs a Home Hub.",
	"pc": "One cable, into a Home Hub or a Switch. A Home Hub in the home also reaches it by wireless.",
	"rack": "Plug it into a Switch, then a computer can read its machines.",
	"printer": "Prints for every computer it is joined to by cable. Sheets wait in its tray: take them out before you pack it up, what is inside is lost. Paper and Ink go in by hand, at the printer.",
}
const SHOP_WORDS := {
	"line": "Where the broadband comes into the shop. A cable goes from here to the Router.",
	"router": "Brings the broadband to the shop. Front ports 1 to 3 take a Switch, port 4 is the office. The two sides never see each other.",
	"switch": "More sockets. It belongs to the side its cable leads to: the front or the office.",
	"pc": "The back room computer. One cable, into the Office port or an office Switch.",
	"till": "The computer the shop runs on. One cable, into a Switch of the front.",
	"printer": "Prints for the computers on its own side. Sheets wait in its tray: take them out before you pack it up, what is inside is lost.",
}
const VLAN_WORDS := [
	"A plain Switch is only more sockets. Everything plugged into it is one network: 192.168.10.",
	"The computers, the racks and the Home Hub all have an address there. Nothing has to be set.",
	"A VLAN is a network of its own on the same boxes. Devices in two VLANs do not see each other.",
	"Only a Managed Switch can keep VLANs apart: you give each of its ports a VLAN, here in its Settings.",
	"A plain Switch behind a Managed one is whole in the VLAN of the port it hangs on.",
]

const GROUPS := [["hub", "Home Hubs"], ["router", "Routers"], ["switch", "Switches"], ["pc", "Computers"], ["till", "Shop computers"], ["rack", "Racks"], ["printer", "Desk Printers"]]
const OPEN_MOST := 8           # a list of more devices than this starts with its kinds shut

static var _told := {}         # pid -> the Network Setup Wizard opened by itself here

var _mode := "map"             # map, list or target
var _slot := -1                # the machine picked in the list, on the picked rack
var _paper: PanelContainer
var _tree: Control
var _target: Control
var _list_button: Button
var _target_button: Button
var _tidy_button: Button
var _os
var _view := {}
var _nodes := {}               # nid -> its row, the Line socket too
var _picked := ""
var _canvas: Canvas
var _about: Label
var _where: Label              # address and VLAN, in HOODCMD's letters: in the desktop's own a 5 looks like an S
var _wrong: Label
var _name: Label
var _drag := {}
var _rename_button: Button
var _set_button: Button
var _setting: RefCounted       # netmap_set.gd while its box is up
var _check := true             # the side shows what the internet needs, until a box is pressed
var _list: VBoxContainer
var _pay: Button


class Canvas extends Control:
	var page

	func _draw() -> void:
		page.draw_lines(self)


## One box: a picture and a name.
class Node2 extends Button:
	var page
	var row := {}

	func _draw() -> void:
		page.draw_box(self)


func setup(os, _id: String) -> void:
	_os = os
	add_theme_constant_override(&"separation", 6)
	var paper := PanelContainer.new()
	paper.name = "Paper"
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper.add_theme_stylebox_override(&"panel", os.bevel(os.CONTENT, true))
	add_child(paper)
	_paper = paper
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	paper.add_child(scroll)
	_canvas = Canvas.new()
	_canvas.name = "Canvas"
	_canvas.page = self
	_canvas.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(_canvas)
	var side := VBoxContainer.new()
	side.name = "Side"
	side.custom_minimum_size.x = SIDE * (1.2 if os.large else 1.0)
	add_child(side)
	_name = os.bold("", 16, os.TEXT)
	_name.name = "Name"
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	side.add_child(_name)
	_where = _figures("Where", os.TEXT)
	side.add_child(_where)
	_wrong = _figures("Wrong", os.BAD)
	side.add_child(_wrong)
	var words := ScrollContainer.new()
	words.name = "About"
	words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	words.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(words)
	_about = os.label("", 15, os.TEXT)
	_about.name = "Words"
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_child(_about)
	_list = VBoxContainer.new()
	_list.name = "Steps"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 3)
	words.remove_child(_about)
	var both := VBoxContainer.new()
	both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	both.add_child(_about)
	both.add_child(_list)
	words.add_child(both)
	_pay = os.button("Activate", _activate, Vector2(120, 34))
	_pay.name = "Activate"
	_pay.visible = false
	side.add_child(_pay)
	if not os.net_view.is_empty():
		net_seen(os.net_view)
	else:
		_tell()
	_ask()


func _figures(called: String, ink: Color) -> Label:
	var out: Label = _os.label("", 18, ink)
	out.name = called
	out.add_theme_font_override(&"font", _os.font("terminal"))
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.custom_minimum_size.x = 100
	out.visible = false
	return out


func fill_toolbar(box: HBoxContainer) -> void:
	var again: Button = _os.tool_button("", "Refresh", _ask, "Look again")
	again.name = "Again"
	box.add_child(again)
	var check: Button = _os.tool_button("", "Check", _show_check, "What this computer needs to be online")
	check.name = "Check"
	box.add_child(check)
	var tidy: Button = _os.tool_button("", "Line Up", _tidy, "Every box back in its row")
	tidy.name = "Tidy"
	box.add_child(tidy)
	_tidy_button = tidy
	_list_button = _os.tool_button("", "List", _swap, "The devices by kind, or as a map")
	_list_button.name = "List"
	box.add_child(_list_button)
	_target_button = _os.tool_button("", "Target", _aim, "Work with the picked device")
	_target_button.name = "Target"
	box.add_child(_target_button)
	_rename_button = _os.tool_button("", "Rename", _rename, "Give the picked device a name")
	_rename_button.name = "Rename"
	box.add_child(_rename_button)
	_set_button = _os.tool_button("", "Settings", _settings, "The address or the ports of the picked device")
	_set_button.name = "Settings"
	_set_button.visible = bool(_view.get("set", false))
	box.add_child(_set_button)
	_tell()


func menus() -> Array:
	return [{"title": "View", "items": func() -> Array:
		return [_os.word("refresh", _ask), {"id": "check", "text": "Check", "do": _show_check}, {"id": "tidy", "text": "Line Up", "do": _tidy}] + (
			[{"id": "map", "text": "Map", "do": _show.bind("map")}, {"id": "list", "text": "List", "do": _show.bind("list")}] if _has_list() else [])},
		{"title": "Network", "items": func() -> Array: return ([{"id": "target", "text": "Target...", "enabled": _may_aim(), "do": _aim}] if _acts() else []) + [{"id": "rename_device", "text": "Rename...", "enabled": _may_rename(), "do": _rename}, {"id": "wireless", "text": "Wireless Off..." if _wifi_now() else "Wireless On...", "enabled": _may_wifi(), "do": _wifi}, {"id": "settings", "text": "Settings...", "enabled": _may_set(), "do": _settings}, _os.word("wizard", func() -> void: _os.open_program("network_wizard"), {"enabled": _os.can_open("network_wizard")})] + ([{"id": "upgrade", "text": "Upgrade Wizard...", "do": func() -> void: _os.open_program("network_upgrade")}] if _os.can_open("network_upgrade") else [])},
		{"title": "Help", "items": [_os.word("help_topics", func() -> void: _os.open_program("help")), {"id": "vlan_help", "text": "What is a VLAN?", "do": _vlan_help}]}]


func refresh(_state: Dictionary) -> void:
	if _mode == "target":   # the map has its own answer: net_seen()
		_target.again()


func status_text() -> String:
	if _view.is_empty():
		return "Asking"
	var many := _nodes.size() - 1
	var cables := (_view["edges"] as Array).size()
	return "%d device%s, %d cable%s, %s" % [many, "" if many == 1 else "s", cables, "" if cables == 1 else "s",
		"broadband" if bool((_view["line"] as Dictionary).get("on", false)) else "no broadband"]


func _ask() -> void:
	_os.ask("net_view")


func _tidy() -> void:
	var kept: Dictionary = (_os.store.machine["map"] as Dictionary).duplicate()
	for nid: String in _nodes:
		kept.erase(nid)
	_os.store.put("map", kept)
	_lay()


# ------------------------------------------------------------------ the answer

func net_seen(view: Dictionary) -> void:
	if not view.get("nodes") is Array or not view.get("edges") is Array or not view.get("line") is Dictionary:
		return
	_view = view
	_nodes = {}
	for row: Dictionary in view["nodes"]:
		_nodes[String(row["nid"])] = row
	var line: Dictionary = view["line"]
	_nodes[LINE] = {"nid": LINE, "kind": LINE, "name": KINDS[LINE], "used": int(bool(line.get("used", false))), "ports": 1,
		"state": "online" if bool(line.get("on", false)) else "off"}
	if str(line.get("street", "")) != "":
		# The power box (server modules/line_box.gd): the Line socket in red with what happened there.
		_nodes[LINE]["name"] = "%s: %s" % [KINDS[LINE], str(line.get("street", ""))]
		_nodes[LINE]["state"] = "outside"
	if not _nodes.has(_picked):
		_picked = String(view.get("here", "")) if _nodes.has(String(view.get("here", ""))) else LINE
		_slot = -1
	_lay()
	if _mode != "map":
		_show(_mode)
	_tell()
	_os.write_status()
	_first_time()


## A place with no box yet: the Network Setup Wizard says what it needs, once.
func _first_time() -> void:
	var pid := String(_view.get("pid", ""))
	if _told.has(pid) or not bool(_view.get("mine", false)) or String(_view.get("here", "")) == "" or bool((_view["line"] as Dictionary).get("on", false)) \
			or not _os.can_open("network_wizard") or _nodes.values().any(func(row: Dictionary) -> bool: return String(row["kind"]) in ["hub", "router"]):
		return
	_told[pid] = true
	_os.open_program.call_deferred("network_wizard", {"basic": true})


# ------------------------------------------------------------------ the list and the target

## May this computer work with a device from here?
func _acts() -> bool:
	return _view.get("act") is Dictionary


func _has_list() -> bool:
	return _acts() or _nodes.values().any(func(row: Dictionary) -> bool: return not inside_of(row).is_empty())


## The machines of a rack that have an address of their own, [] when the server sends none.
static func inside_of(row: Dictionary) -> Array:
	return (row["inside"] as Array).filter(func(one: Variant) -> bool: return one is Dictionary) if row.get("inside") is Array else []


func _may_aim() -> bool:
	return _acts() and _nodes.has(_picked) and _picked != LINE


func _swap() -> void:
	_show("list" if _mode == "map" else "map")


func _aim() -> void:
	if _may_aim():
		_check = false
		_show("target")
		_tell()


## Which of the three the paper shows.
func _show(mode: String) -> void:
	if (mode == "list" and not _has_list()) or (mode == "target" and not _may_aim()):
		mode = "map"
	_mode = mode
	if mode == "list":
		if _tree == null:
			_tree = _os.tree([], _pick_row)
			_tree.name = "Devices"
			_paper.add_child(_tree)
		_tree.call(&"set_rows", list_rows(_view["nodes"]))
		_tree.call(&"pick", "slot|%s|%d" % [_picked, _slot] if _slot >= 0 else "dev|" + _picked)
	elif mode == "target":
		if _target == null:
			_target = _os._part("netmap_target.gd")
			_target.name = "TargetPanel"
			_target.setup(_os, self)
			_paper.add_child(_target)
		_target.show_for(_nodes[_picked], _slot)
		_slot = -1
	(_paper.get_node(^"Scroll") as Control).visible = mode == "map"
	if _tree != null:
		_tree.visible = mode == "list"
	if _target != null:
		_target.visible = mode == "target"
	_tools()


## The toolbar has room for five words: Rename and Settings are on the target's own page, Line Up is in the View menu.
func _tools() -> void:
	if _list_button == null:
		return
	_list_button.visible = _has_list()
	_list_button.text = "List" if _mode == "map" else "Map"
	_tidy_button.visible = not _has_list()
	_target_button.visible = _acts()
	_target_button.disabled = not _may_aim() or _mode == "target"
	_rename_button.visible = not _acts()


## The devices by kind, and under a rack its machines. Pure.
static func list_rows(nodes: Array) -> Array:
	var out: Array = []
	for group: Array in GROUPS:
		var under: Array = nodes.filter(func(row: Variant) -> bool: return row is Dictionary and str(row.get("kind", "")) == group[0])
		if under.is_empty():
			continue
		out.append({"id": "kind|" + str(group[0]), "text": "%s (%d)" % [group[1], under.size()], "icon": ICONS[group[0]], "open": nodes.size() <= OPEN_MOST, "rows": under.map(func(row: Dictionary) -> Dictionary:
			var nid := str(row["nid"])
			return {"id": "dev|" + nid, "text": str(row.get("name", "")) + (", " + str(row["ip"]) if str(row.get("ip", "")) != "" else ""), "icon": "", "open": false,
				"rows": inside_of(row).map(func(one: Dictionary) -> Dictionary: return {"id": "slot|%s|%d" % [nid, int(one.get("slot", 0))], "text": machine_line(one), "icon": ""})})})
	return out


static func machine_line(one: Dictionary) -> String:
	return "%s: %s, VLAN %d" % [str(one.get("name", "")), str(one.get("address", "")), int(one.get("vlan", 0))]


func _pick_row(id: String) -> void:
	if id.begins_with("kind|"):
		return
	_pick(id.get_slice("|", 1))
	_slot = int(id.get_slice("|", 2)) if id.begins_with("slot|") else -1
	_tell()


func data_seen(d: Dictionary) -> void:
	if _target != null:
		_target.heard(d)


## Both ends of a cable, as ids of _nodes. The Line socket is the end that is no device.
func _ends(edge: Array) -> Array:
	var a := String(edge[0])
	var b := String(edge[2])
	return [a if _nodes.has(a) else LINE, b if _nodes.has(b) else LINE]


## Which row each box is in: how many cables from the Line socket; what has no cable is in the last one. Pure.
static func rows_of(ids: Array, pairs: Array, first: String) -> Array:
	var rows: Array = [[first]]
	var seen := {first: true}
	while not (rows.back() as Array).is_empty():
		var next: Array = []
		for pair: Array in pairs:
			for way: int in 2:
				if (rows.back() as Array).has(pair[way]) and not seen.has(pair[1 - way]):
					seen[pair[1 - way]] = true
					next.append(pair[1 - way])
		rows.append(next)
	rows.pop_back()
	var rest := ids.filter(func(id: String) -> bool: return not seen.has(id))
	if not rest.is_empty():
		rows.append(rest)
	return rows


func _lay() -> void:
	_drag = {}
	var grow := 1.2 if _os.large else 1.0
	var kept: Dictionary = _os.store.machine["map"]
	var room := 440.0
	var across := maxi(floori((room - 8.0) / (COLUMN * grow)), 1)
	var at := {}
	var top := WAY_HIGH * grow if _way() != "" else 0.0   # the way from the internet is written above the boxes
	var y := 8.0 + top
	for row: Array in rows_of(_nodes.keys(), (_view["edges"] as Array).map(_ends), LINE):
		for i: int in row.size():
			var in_line := mini(row.size() - i / across * across, across)
			var left := (room - in_line * COLUMN * grow) * 0.5
			at[row[i]] = Vector2(left + i % across * COLUMN * grow, y + i / across * ROW * grow).floor()
		y += ceilf(float(row.size()) / across) * ROW * grow
	var far := Vector2.ZERO
	for nid: String in _nodes:
		var mine: Variant = kept.get(nid)
		if mine is Array and (mine as Array).size() == 2 and (mine[0] is float or mine[0] is int) and (mine[1] is float or mine[1] is int):
			at[nid] = Vector2(clampf(float(mine[0]), 0.0, 1600.0), clampf(float(mine[1]), top, 1600.0))
	for child: Node in _canvas.get_children():
		if not _nodes.has(String(child.get_meta(&"nid"))):
			_canvas.remove_child(child)
			child.queue_free()
	for nid: String in _nodes:
		var b := _box_of(nid)
		if b == null:
			b = Node2.new()
			b.name = "Device_" + nid.validate_node_name()
			b.set_meta(&"nid", nid)
			b.page = self
			b.focus_mode = Control.FOCUS_ALL
			b.gui_input.connect(_on_box.bind(b))
			for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
				b.add_theme_stylebox_override(part, StyleBoxEmpty.new())
			b.pressed.connect(_pick.bind(nid))
			_canvas.add_child(b)
		b.row = _nodes[nid]
		b.position = at[nid]
		b.size = BOX * grow
		_os.tip(b, String(b.row["name"]))
		far = far.max(b.position + b.size)
		b.queue_redraw()
	_canvas.custom_minimum_size = far + Vector2(8, 8)
	_canvas.queue_redraw()


func _box_of(nid: String) -> Node2:
	for child: Node in _canvas.get_children():
		if String(child.get_meta(&"nid")) == nid:
			return child as Node2
	return null


# ------------------------------------------------------------------ drawing

## "Internet  >  Power box, floor 1  >  Line socket", "" while the server names no power box.
func _way() -> String:
	var line: Dictionary = _view["line"] if _view.get("line") is Dictionary else {}
	if str(line.get("box", "")) == "":
		return ""
	return "Internet  >  %s%s  >  Line socket" % [str(line["box"]).rsplit(", ", true, 1)[0], " (no power)" if bool(line.get("out", false)) else ""]


func draw_lines(on: Control) -> void:
	if _view.is_empty():
		return
	if _way() != "":
		var type: Font = _os.font("main")
		on.draw_string(type, Vector2(8, 4.0 + type.get_ascent(_os.fs(14))), _way(), HORIZONTAL_ALIGNMENT_LEFT, maxf(on.size.x - 16.0, 100.0), _os.fs(14),
			_os.BAD if bool((_view["line"] as Dictionary).get("out", false)) else _os.TEXT)
	var wired := {}
	for edge: Array in _view["edges"]:
		var pair := _ends(edge)
		wired[pair[0]] = true
		wired[pair[1]] = true
		var live: bool = String(_nodes[pair[0]]["state"]) == "online" and String(_nodes[pair[1]]["state"]) == "online"
		_join(on, pair[0], pair[1], _os.GOOD if live else _os.SHADE, false)
	for nid: String in _nodes:   # on the network with no cable: by wireless
		if (wired.has(nid) and str(_nodes[nid].get("air", "")) != "on") or nid == LINE or not ["online", "network"].has(String(_nodes[nid]["state"])):
			continue
		for hub: String in _nodes:
			if bool((_nodes[hub] as Dictionary).get("wifi", false)) and hub != nid:
				_join(on, hub, nid, _os.GOOD if String(_nodes[nid]["state"]) == "online" else _os.SHADE, true)
				break


## Down, across and down again, so that lines do not cross boxes more than they must. `dotted`: wireless.
func _join(on: Control, a: String, b: String, ink: Color, dotted: bool) -> void:
	var one := _box_of(a)
	var two := _box_of(b)
	if one == null or two == null:
		return
	if one.position.y > two.position.y:
		var swap := one
		one = two
		two = swap
	var from := (one.position + Vector2(one.size.x * 0.5, one.size.y * 0.5)).floor()
	var to := (two.position + Vector2(two.size.x * 0.5, two.size.y * 0.5)).floor()
	var mid := floorf((one.position.y + one.size.y + two.position.y) * 0.5) if two.position.y > one.position.y + one.size.y else from.y
	for leg: Array in [[from, Vector2(from.x, mid)], [Vector2(from.x, mid), Vector2(to.x, mid)], [Vector2(to.x, mid), to]]:
		var box := Rect2(leg[0], (leg[1] as Vector2) - (leg[0] as Vector2)).abs()
		if not dotted:
			on.draw_rect(Rect2(box.position, box.size + Vector2(2, 2)), ink)
			continue
		for i: int in range(0, int(maxf(box.size.x, box.size.y)) + 1, 6):
			on.draw_rect(Rect2(box.position + (Vector2(i, 0) if box.size.x > 0.0 else Vector2(0, i)), Vector2(3, 2) if box.size.x > 0.0 else Vector2(2, 3)), ink)


func draw_box(b: Node2) -> void:
	var nid := String(b.row["nid"])
	var lit := nid == _picked
	var state := String(b.row["state"])
	b.draw_style_box(_os.thin(_os.PANEL, false), Rect2(Vector2.ZERO, b.size))
	var px := 32
	b.draw_texture(_os.icon(ICONS.get(String(b.row["kind"]), "net_pc"), px), Vector2(floorf((b.size.x - px) * 0.5), 3))
	var lamp: Color = {"online": _os.GOOD, "network": _os.TITLE_OFF_FROM, "dark": _os.BAD, "outside": _os.BAD}.get(state, _os.SHADE)
	b.draw_rect(Rect2(b.size.x - 11.0, 5, 6, 6), _os.TEXT)
	b.draw_rect(Rect2(b.size.x - 10.0, 6, 4, 4), lamp)
	var type: Font = _os.font("main")
	var size_of: int = _os.fs(14)
	var high := type.get_height(size_of)
	var strip := Rect2(2, b.size.y - high - 2.0, b.size.x - 4.0, high)
	if lit:
		b.draw_rect(strip, _os.look["select"])
	var line := TextLine.new()
	line.add_string(String(b.row["name"]), type, size_of)
	line.width = strip.size.x - 4.0
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.draw(b.get_canvas_item(), strip.position + Vector2(2, 0), _os.look["select_text"] if lit else _os.TEXT)


# ------------------------------------------------------------------ picking and dragging

func _show_check() -> void:
	_check = true
	if _mode == "target":
		_show("map")
	_ask()
	_tell()


func _steps() -> Array:
	return _view["steps"] if _view.get("steps") is Array else []


## Every step with yes or no, and under the first No what to do.
func _tell_steps() -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var steps := _steps()
	_list.visible = _check and not steps.is_empty()
	var line: Dictionary = _view["line"] if _view.get("line") is Dictionary else {}
	_pay.visible = _list.visible and bool(_view.get("mine", false)) and not bool(line.get("on", false))
	_pay.disabled = not bool(_view.get("ready", false))
	_pay.text = "Activate, $%d" % int(line.get("price", 150))
	if not _list.visible:
		return
	var told := false
	for step: Variant in steps:
		if not step is Dictionary:
			continue
		var ok := bool(step.get("ok", false))
		var row := HBoxContainer.new()
		row.name = "Step_" + str(step.get("id", ""))
		row.add_theme_constant_override(&"separation", 4)
		var mark: Label = _os.bold("Yes" if ok else "No", 15, _os.GOOD if ok else _os.BAD)
		mark.custom_minimum_size.x = 30.0
		mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(mark)
		var fix := "" if ok or told else str(step.get("fix", ""))
		told = told or not ok
		var said: Label = _os.label(str(step.get("text", "")) + ("" if fix == "" else "\n" + fix), 15, _os.TEXT)
		said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if str(step.get("id", "")) in ["vlan", "address", "dns"]:
			said.add_theme_font_override(&"font", _os.font("terminal"))
			said.add_theme_font_size_override(&"font_size", _os.fs(18))
		row.add_child(said)
		_list.add_child(row)


func answered(ok: bool, op: String) -> void:
	if ok and op == "net_broadband":
		_ask()
		if _os.can_open("network_upgrade"):   # the basic network is done: what more there is, once
			_os.open_program.call_deferred("network_upgrade", {"first": true})
	if ok and op == "net_wifi":
		_ask()
	if ok and op == "net_set" and _setting != null:
		_setting.shut()
		_setting = null


func _activate() -> void:
	var price := int((_view["line"] as Dictionary).get("price", 150))
	_os.message("ask", "Broadband", "Activate broadband here for $%d? You pay once." % price, [["Activate", func() -> void: _os.ask_for(_pay, "net_broadband")], ["Cancel", Callable()]])


func _pick(nid: String) -> void:
	_check = false
	_slot = -1
	_picked = nid
	for child: Node in _canvas.get_children():
		(child as Control).queue_redraw()
	_tell()


func _on_box(event: InputEvent, b: Node2) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			_drag = {"at": button.global_position, "from": b.position, "on": false}
		elif not _drag.is_empty():
			if bool(_drag["on"]):
				var kept: Dictionary = (_os.store.machine["map"] as Dictionary).duplicate()
				kept[String(b.row["nid"])] = [b.position.x, b.position.y]
				_os.store.put("map", kept)
				_canvas.custom_minimum_size = _canvas.custom_minimum_size.max(b.position + b.size + Vector2(8, 8))
			_drag = {}
		return
	var motion := event as InputEventMouseMotion
	if motion == null or _drag.is_empty():
		return
	if motion.button_mask & MOUSE_BUTTON_MASK_LEFT == 0:
		_drag = {}
		return
	var by: Vector2 = motion.global_position - (_drag["at"] as Vector2)
	if bool(_drag["on"]) or by.length() >= PULL:
		_drag["on"] = true
		b.position = ((_drag["from"] as Vector2) + by).clamp(Vector2.ZERO, Vector2(1600, 1600)).floor()
		_canvas.queue_redraw()


## The holder names what is picked; the Line socket is the city's.
func _may_rename() -> bool:
	return not (_check and _list != null and _list.visible) and bool(_view.get("mine", false)) and _nodes.has(_picked) and _picked != LINE


func _may_set() -> bool:
	return _may_rename() and bool(_view.get("set", false)) and _Set().can(_nodes[_picked])


## The wireless of the picked Home Hub or Router: switched here, never at the box.
func _may_wifi() -> bool:
	return _may_rename() and _nodes[_picked].has("wifi")


func _wifi_now() -> bool:
	return _nodes.has(_picked) and bool((_nodes[_picked] as Dictionary).get("wifi", true))


func _wifi() -> void:
	if not _may_wifi() or _rename_button == null:
		return
	var nid := _picked
	var on := not _wifi_now()
	var said := "Turn on the wireless of %s?" if on else "Turn off the wireless of %s? A computer on Wi-Fi loses the network."
	_os.message("ask", "Wireless", said % String(_nodes[nid]["name"]), [["OK", func() -> void: _os.ask_for(_rename_button, "net_wifi", {"nid": nid, "wifi": on})], ["Cancel", Callable()]])


func _vlan_help() -> void:
	_os.message("info", "What is a VLAN?", "\n\n".join(PackedStringArray(VLAN_WORDS)))


## One line a port of a box, as its front shows it: what is plugged in there and, on a Managed Switch, how the port is set.
func port_lines(nid: String) -> PackedStringArray:
	var out := PackedStringArray()
	var row: Dictionary = _nodes.get(nid, {})
	var kind := String(row.get("kind", ""))
	if kind == LINE or int(row.get("ports", 0)) < 2:
		return out
	var there := {}
	for edge: Array in _view["edges"]:
		var ends := _ends(edge)
		for way: int in 2:
			if String(ends[way]) == nid:
				there[int(edge[1 + way * 2])] = String(ends[1 - way])
	var lined := kind == "hub" or kind == "router"
	var shop := String(_view.get("pid", "")).begins_with("shop:")
	var set_ports: Array = row["set_ports"] if row.get("set_ports") is Array else []
	for port: int in int(row["ports"]):
		var label := "Port %d" % (port if lined else port + 1)
		if lined and port == 0:
			label = "Line port"
		elif kind == "router" and shop:
			label = "Office port" if port == 4 else "Front port %d" % port
		var other := String(there.get(port, ""))
		var what := "free"
		if other == LINE:
			what = "Internet slot"
		elif other != "":
			var them: Dictionary = _nodes[other]
			what = "%s, %s" % [String(them["name"]), String(STATES.get(String(them["state"]), "")).to_lower()]
		if port < set_ports.size() and set_ports[port] is Array and str(set_ports[port][0]) == "access":
			what += ", access VLAN %d" % int(set_ports[port][1])
		elif port < set_ports.size() and set_ports[port] is Array and str(set_ports[port][0]) == "trunk":
			var list: Array = set_ports[port][1] if set_ports[port][1] is Array else []
			what += ", trunk, every VLAN" if list.is_empty() else ", trunk VLAN " + ", ".join(PackedStringArray(list.map(func(v: Variant) -> String: return str(int(v)))))
		out.append("%s: %s" % [label, what])
	return out


func _Set() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().path_join("netmap_set.gd"))


func _settings() -> void:
	if not _may_set():
		return
	var plugged := {}
	for edge: Array in _view["edges"]:
		var ends := _ends(edge)
		for way: int in 2:
			if String(ends[way]) == _picked:
				plugged[int(edge[1 + way * 2])] = String(_nodes[ends[1 - way]]["name"])
	_setting = _Set().new()
	_setting.open(_os, self, _nodes[_picked], plugged)


func send_settings(ask: Dictionary) -> void:
	_os.ask_for(_set_button, "net_set", ask)


## With plain boxes a home is one network, and nobody has to read about VLANs.
func _has_vlans() -> bool:
	return String(_view.get("pid", "")).begins_with("shop:") or _nodes.values().any(func(row: Dictionary) -> bool:
		return bool(row.get("managed", false)) or (int(row.get("vlan", 10)) != 10 and String(row["kind"]) != LINE))


func _rename() -> void:
	if not _may_rename():
		return
	var nid := _picked
	_os.ask_name(self, "Name of this Device", String(_nodes[nid]["name"]), func(text: String) -> String:
		_os.ask_for(_rename_button, "net_name", {"nid": nid, "name": text})
		return "")


func _tell() -> void:
	if _rename_button != null:
		_rename_button.disabled = not _may_rename()
	_where.visible = false
	_wrong.visible = false
	if _set_button != null:
		_set_button.visible = bool(_view.get("set", false)) and not _acts()
		_set_button.disabled = not _may_set()
	_tools()
	if not _nodes.has(_picked):
		_name.text = "Network"
		_about.text = "Asking the network. One moment."
		return
	_tell_steps()
	_about.visible = not _list.visible
	if _list.visible:
		var steps := _steps()
		_name.text = "This computer is online" if steps.all(func(step: Variant) -> bool: return step is Dictionary and bool(step.get("ok", false))) else "Not online yet"
		return
	var row: Dictionary = _nodes[_picked]
	var kind := String(row["kind"])
	var lines := PackedStringArray()
	_name.text = String(row["name"])
	var managed := bool(row.get("managed", false))
	var type := ("Managed " if managed else "") + String(KINDS.get(kind, "Device"))
	if _name.text != type:
		lines.append(type)
	if kind == LINE:
		lines.append("Broadband is on" if String(row["state"]) == "online" else "Broadband is off")
		var line: Dictionary = _view["line"]
		if str(line.get("box", "")) != "":
			lines.append("Its line runs through: %s" % str(line["box"]))
			if bool(line.get("out", false)):
				lines.append("That box has no power, so the line is dead until it is repaired")
	else:
		lines.append(String(STATES.get(String(row["state"]), "")))
	lines.append("%d of %d sockets used" % [int(row["used"]), int(row["ports"])])
	lines.append_array(port_lines(_picked))
	if kind == "hub" or kind == "router":
		var nodes: Array = _view["nodes"]
		lines.append("%d of %d devices online" % [nodes.filter(func(one: Variant) -> bool: return one is Dictionary and String(one.get("state", "")) == "online").size(), nodes.size()])
	if str(row.get("serves", "")) != "":
		lines.append(str(row["serves"]))
	var where := PackedStringArray()
	if str(row.get("ip", "")) != "":
		where.append(str(row["ip"]) + (" fixed" if row.get("net") is Dictionary and not (row["net"] as Dictionary).is_empty() else ""))
	if int(row.get("vlan", 0)) > 0 and not kind in ["hub", "router", "switch"] and _has_vlans():
		where.append("VLAN %d" % int(row["vlan"]))
	for one: Variant in (row["also"] if row.get("also") is Array else []):   # a computer on a trunk
		if one is Array and (one as Array).size() == 2:
			where.append("%s\nVLAN %d" % [str(one[1]), int(one[0])])
	_where.text = "\n".join(where)
	_where.visible = not where.is_empty()
	_wrong.text = str(row.get("wrong", ""))
	_wrong.visible = _wrong.text != ""
	if row.get("dhcp") is bool:
		lines.append("Hands out addresses" if bool(row["dhcp"]) else "Hands out no addresses")
	if row.get("lans") is Array:
		var list: Array = row["lans"]
		lines.append("Not set up: it serves every VLAN" if list.is_empty() else "Serves VLAN " + ", ".join(PackedStringArray(list.map(func(v: Variant) -> String: return str(int(v))))))
	if row.has("wifi"):
		lines.append("Wireless on" if bool(row["wifi"]) else "Wireless off")
	if str(row.get("air", "")) != "":
		lines.append("On Wi-Fi: its cable is down" if str(row["air"]) == "on" else "Wireless Card in it, ready if the cable fails")
	if _picked == String(_view.get("here", "")):
		lines.append("This is the computer you sit at")
	elif kind != LINE and String(_view.get("here", "")) != "":
		lines.append("This computer reaches it" if bool(row.get("reach", false)) else "This computer does not reach it")
	var inside := inside_of(row)
	for one: Dictionary in inside:
		if _slot >= 0 and int(one.get("slot", -1)) == _slot:   # a machine picked in the list
			_name.text = str(one.get("name", ""))
			lines = PackedStringArray(["On %s" % String(row["name"])])
			_where.text = "%s\nVLAN %d" % [str(one.get("address", "")), int(one.get("vlan", 0))]
			_where.visible = true
			_about.text = "\n".join(lines)
			return
	if not inside.is_empty():
		lines.append("Its machines:")
		lines.append_array(PackedStringArray(inside.map(machine_line)))
	if row.has("side"):
		lines.append("On the front" if String(row["side"]) == "front" else "On the office side")
	if bool(row.get("linked", false)):
		lines.append("Linked, in a VLAN of its own: it works faster" if bool(row.get("better", false)) else "Linked: it works a little faster")
	for i: Variant in (_view["spare"] if _view.get("spare") is Array else []):
		if int(i) < (_view["edges"] as Array).size() and _ends(_view["edges"][int(i)]).has(_picked):
			lines.append("One of its cables closes a ring. It waits as a spare")
			break
	if String(row["state"]) == "dark":
		lines.append_array(["", "It needs a power wire from the fuse box."])
	var shop := String(_view.get("pid", "")).begins_with("shop:")
	if managed:
		kind = "managed" if kind == "switch" else "managed_" + kind
	lines.append_array(["", String(SHOP_WORDS.get(kind, WORDS.get(kind, "")) if shop else WORDS.get(kind, ""))])
	_about.text = "\n".join(lines)
