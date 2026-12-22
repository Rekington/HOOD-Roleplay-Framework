extends Node
## The pages of the home network (feature `home_network`; messages: docs/home_network.md, design: docs/research/hood_2000.md
## 10.2 and 10.4). MIT License, Copyright (c) 2026 Rekington. The server (modules/netmap.gd) decides everything.
##
## 1. E on a Home Hub, Switch or Router: the server answers the holder with `net_view` {open: true} and this page opens.
##    It only shows: power, every port with what is plugged in there, and on a Managed Switch the VLAN of each (page vlan of a
##    plain one says what that would be). A Home Hub also has its name, its wireless and a list of the devices. Cables
##    are plugged and unplugged by hand in the world, never from a page (Rekington, 2026-12-18).
## 2. E on the Line socket (parts/net_world.gd open_line): a small box with what the slot is doing, and "Activate", which
##    asks twice.
## 3. The bar of the server's timer (`net_job`) low on the screen, for a cable plugged or unplugged by hand, and on the
##    page while that is open.
##
## Asks go through parts/net_world.gd ask(), which keeps the server's one a second. Answers show as its toasts.
## Tester: preview(state, page), preview_line(row), preview_job(job), preview_sent().
## Game and loader pieces used: hood.ui.window / open / close / text / rule / button / add_hud, UIManager.find_window,
## GameState.format_money, UITheme. Buttons, ticks and the name field are plain controls, so the pad's menu steps work.

const META := &"hood_rp_net_hub"
const WORLD_META := &"hood_rp_net_world"
const WINDOW := &"hood_rp_net_hub"
const SLOT := &"hood_rp_net_line"
const FEATURE := "home_network"
const NAME_MAX := 24
const PRICE := 150                # until a net_view has told the server's
const LIST_HEIGHT := 260.0        # past this the devices scroll
const STATES := {"online": "online", "network": "no internet", "off": "not wired", "dark": "no power"}
const VLAN_WORDS := [
	"A plain Switch is only more sockets. Everything plugged into it is one network: 192.168.10.",
	"The computers, the racks and the Home Hub all have an address there. Nothing has to be set.",
	"A VLAN is a network of its own on the same boxes. Devices in two VLANs do not see each other.",
	"Only a Managed Switch can keep VLANs apart: you give each of its ports a VLAN, from a computer.",
	"A plain Switch behind a Managed one is whole in the VLAN of the port it hangs on.",
]

var hood
var net: Node
var _box: VBoxContainer
var _slot_box: VBoxContainer
var _data := {}                   # the net_view of the open page
var _page := "home"
var _sure := ""                   # the button that was pressed once: "line"
var _typed := ""                  # the name being typed, kept when the page is drawn again
var _job := {}                    # {seconds, from_ms, text, n, of}
var _slot_pid := ""
var _price := PRICE
var _hud: Control
var _hud_label: Label
var _hud_back: ColorRect
var _hud_fill: ColorRect
var _page_fill: ColorRect
var _page_back: ColorRect
var _preview := false
var _preview_row := {}
var _sent: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Network", _build, {"width": 460, "on_open": func(_w: Node) -> void: _draw(),
		"on_close": _on_close})
	hood.ui.window(SLOT, "Internet slot", _build_slot, {"width": 360, "on_open": func(_w: Node) -> void: _draw_slot(),
		"on_close": func(_w: Node) -> void:
			_sure = ""
			_send({"op": "close"})})
	hood.ui.add_hud(_make_hud, "hood_rp")
	net.on("net_view", _on_view)
	net.on("net_place", _on_place)
	net.on("net_job", _on_job)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_shut_all())
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features" and not net.feature_on(FEATURE):
			_shut_all())
	set_process(false)


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_open() -> bool:
	return _shown(WINDOW)


static func _shown(id: StringName) -> bool:
	var w: Variant = UIManager.find_window(id)
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


func _shut_all() -> void:
	_job = {}
	_draw_bar()
	for id: StringName in [WINDOW, SLOT]:
		if _shown(id):
			hood.ui.close(id)


func _world() -> Object:
	var world: Variant = Engine.get_meta(WORLD_META) if Engine.has_meta(WORLD_META) else null
	return world as Object if world is Object and is_instance_valid(world) else null


func _send(ask: Dictionary) -> void:
	if _preview:
		_sent.append(ask)
		return
	var world := _world()
	if world != null:
		world.call(&"ask", ask)


# ------------------------------------------------------------------ the server

func _on_view(value: Variant) -> void:
	if _preview or not value is Dictionary or not net.feature_on(FEATURE):
		return
	var d: Dictionary = value
	var line: Variant = d.get("line")
	if line is Dictionary and int((line as Dictionary).get("price", 0)) > 0:
		_price = int(line["price"])
		if _shown(SLOT) and _sure == "":
			_draw_slot()
	if bool(d.get("open", false)):
		_data = d
		_go_fresh()
		hood.ui.open(WINDOW)
		return
	if is_open() and String(d.get("nid", "")) == String(_data.get("nid", "")):
		_data = d
		_draw()


func _on_place(value: Variant) -> void:
	if _preview or not value is Dictionary or String((value as Dictionary).get("pid", "")) != _slot_pid or not _shown(SLOT):
		return
	if bool((value as Dictionary).get("gone", false)):
		hood.ui.close(SLOT)
	else:
		_sure = ""
		_draw_slot.call_deferred()   # parts/net_world.gd keeps the row: let it take it first


func _on_job(value: Variant) -> void:
	if not value is Dictionary or not (_preview or net.feature_on(FEATURE)):
		return
	var d: Dictionary = value
	var seconds := float(d.get("seconds", 0.0))
	var was: bool = _job.is_empty()
	if seconds <= 0.0:
		_job = {}
	else:
		_job = {"seconds": seconds, "from_ms": Time.get_ticks_msec(), "text": String(d.get("text", "")), "n": int(d.get("n", 1)),
			"of": int(d.get("of", 1))}
	if is_open() and was != _job.is_empty():
		_draw()
	_draw_bar()


func _on_close(_w: Node) -> void:
	_data = {}
	_sure = ""
	_send({"op": "close"})


# ------------------------------------------------------------------ the bar

func _process(_delta: float) -> void:
	_draw_bar()


func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpNetHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -160.0
	box.offset_right = 160.0
	box.offset_top = -190.0
	box.offset_bottom = -150.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_hud_label = hood.ui.text("", false)
	_hud_label.name = "Line"
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_hud_label)
	var pair := _make_bar()
	_hud_back = pair[0]
	_hud_fill = pair[1]
	_hud_back.custom_minimum_size.x = 320.0
	box.add_child(_hud_back)
	root.visible = false
	_hud = root
	return root


func _make_bar() -> Array:
	var back := ColorRect.new()
	back.name = "Bar"
	back.color = UITheme.PANEL_LIGHT
	back.custom_minimum_size = Vector2(0, 8)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := ColorRect.new()
	fill.name = "Fill"
	fill.color = UITheme.ACCENT
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(fill)
	return [back, fill]


## One bar for the whole job: cable n of `of`, and how far that one is.
func _draw_bar() -> void:
	set_process(not _job.is_empty())
	var page := is_open()
	if is_instance_valid(_hud):
		_hud.visible = not _job.is_empty() and not page
	if _job.is_empty():
		return
	var part := clampf((Time.get_ticks_msec() - int(_job["from_ms"])) / (float(_job["seconds"]) * 1000.0), 0.0, 1.0)
	var of := maxi(int(_job["of"]), 1)
	var done := clampf((float(int(_job["n"]) - 1) + part) / float(of), 0.0, 1.0)
	if page:
		if is_instance_valid(_page_fill) and is_instance_valid(_page_back):
			_page_fill.size = Vector2(_page_back.size.x * done, _page_back.size.y)
		var line: Node = _box.get_node_or_null(^"JobLine") if is_instance_valid(_box) else null
		if line is Label:
			(line as Label).text = _job_words()
	elif is_instance_valid(_hud):
		_hud_label.text = _job_words()
		_hud_fill.size = Vector2(_hud_back.size.x * done, _hud_back.size.y)


func _job_words() -> String:
	var text := String(_job.get("text", ""))
	if text == "":
		text = hood.t("Working")
	return "%s (%d / %d)" % [text, int(_job["n"]), int(_job["of"])] if int(_job["of"]) > 1 else text


# ------------------------------------------------------------------ the page of a Home Hub, Switch or Router

func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _go_fresh() -> void:
	_page = "home"
	_sure = ""
	_typed = String(_me_row().get("name", "")) if _me_row().get("kind") == "hub" else ""


func _go(page: String) -> void:
	_page = page
	_sure = ""
	_draw()


func _nodes() -> Array:
	var out: Array = []
	var rows: Variant = _data.get("nodes")
	for row: Variant in (rows if rows is Array else []):
		if row is Dictionary:
			out.append(row)
	return out


## The row of the device the page is about.
func _me_row() -> Dictionary:
	for row: Dictionary in _nodes():
		if String(row.get("nid", "")) == String(_data.get("nid", "")):
			return row
	return {}


func _draw() -> void:
	if not is_instance_valid(_box) or _data.is_empty():
		return
	var focus := _focused_name()
	_empty(_box)
	_page_fill = null
	_page_back = null
	if not _job.is_empty():
		_line(_box, "JobLine", _job_words())
		var pair := _make_bar()
		_page_back = pair[0]
		_page_fill = pair[1]
		_box.add_child(_page_back)
		_button(_box, "Stop", hood.t("STOP"), _send.bind({"op": "stop"}))
		_box.add_child(hood.ui.rule())
	if _page == "devices":
		_draw_devices()
	elif _page == "vlan":
		_draw_vlan()
	else:
		_page = "home"
		_draw_home()
	if _page != "home":
		_button(_box, "Back", hood.t("BACK"), _go.bind("home"))
	_button(_box, "Close", hood.t("CLOSE"), func() -> void: hood.ui.close(WINDOW))
	_focus_again(focus)
	_draw_bar()


## What the device is and what hangs on it. Only to look at: cables are plugged and unplugged by hand, in the world. A Home
## Hub also has its name and its wireless here.
func _draw_home() -> void:
	var row := _me_row()
	var kind := String(row.get("kind", ""))
	_line(_box, "Title", "%s, %s" % [_name_of(row), hood.t("%d of %d ports used") % [int(row.get("used", 0)), int(row.get("ports", 0))]])
	if String(row.get("state", "")) == "dark":
		_line(_box, "Power", hood.t("No power. Run a wire from a splitter to the socket at its back."))
	else:
		_line(_box, "Power", hood.t("Power is on."))
	if kind == "router":
		if _in_shop():
			_line(_box, "Broadband", _broadband_words())
			_line(_box, "Sides", hood.t("Front: ports 1 to 3, for the shop computer and its printers, through a Switch. Office: port 4, for the back room computer. The two never see each other."))
		else:
			_line(_box, "Broadband", hood.t("A Router is for a business. A home needs a Home Hub."))
	elif kind == "hub":
		_line(_box, "Broadband", _broadband_words())
	_box.add_child(hood.ui.rule())
	_draw_ports(row)
	if kind == "switch" and _in_shop():
		_line(_box, "Sides", hood.t({"front": "This Switch is on the front.", "office": "This Switch is on the Office side."}.get(String(row.get("side", "")), "This Switch is not on the Router yet.")))
	elif kind == "switch" and not bool(row.get("managed", false)):
		_box.add_child(hood.ui.rule())
		_line(_box, "Vlan", hood.t("One network for everything in it: 192.168.10. Nothing to set."))
		_button(_box, "WhyVlan", hood.t("WHAT IS A VLAN"), _go.bind("vlan"))
	elif kind == "hub" or (kind == "router" and _in_shop()):
		var online := _nodes().filter(func(r: Dictionary) -> bool: return String(r.get("state", "")) == "online").size()
		_button(_box, "Devices", hood.t("DEVICES: %d OF %d ONLINE") % [online, _nodes().size()], _go.bind("devices"))
	if bool(_data.get("set", false)) and (row.get("set_ports") is Array or row.get("dhcp") is bool):
		_box.add_child(hood.ui.rule())
		_line(_box, "Settings", hood.t("Its ports are set from a computer: Network Map, Settings.") if row.get("set_ports") is Array
			else hood.t("It hands out addresses (DHCP).") if bool(row["dhcp"]) else hood.t("It hands out no addresses (DHCP is off)."))
		if row.get("lans") is Array:
			var lans: Array = row["lans"]
			_line(_box, "Lans", hood.t("Not set up yet: it is a plain box. Set it from a computer: Network Map, Settings.") if lans.is_empty()
				else hood.t("Serves VLAN %s.") % ", ".join(PackedStringArray(lans.map(func(v: Variant) -> String: return str(int(v))))))
		if _is_set(row):
			_button(_box, "Reset", hood.t("HOLD THE RESET BUTTON"), func() -> void: _send({"op": "reset", "hub": String(_data.get("nid", ""))}))
	if kind == "hub" and bool(_data.get("mine", false)):
		_box.add_child(hood.ui.rule())
		var field := LineEdit.new()
		field.name = "NameField"
		field.text = _typed
		field.max_length = NAME_MAX
		field.placeholder_text = hood.t("Name your network")
		field.custom_minimum_size.y = 34.0
		field.text_changed.connect(func(text: String) -> void: _typed = text)
		field.text_submitted.connect(func(_text: String) -> void: _save_name())
		_box.add_child(field)
		_button(_box, "SaveName", hood.t("SAVE THE NAME"), _save_name)
		var wifi := bool(row.get("wifi", false))
		_button(_box, "Wireless", hood.t("WIRELESS IS ON: TURN OFF") if wifi else hood.t("WIRELESS IS OFF: TURN ON"),
			func() -> void: _send({"op": "hub", "hub": String(_data.get("nid", "")), "wifi": not wifi}))


## Is anything on this box not as it came from the shop?
static func _is_set(row: Dictionary) -> bool:
	if row.get("set_ports") is Array:
		return (row["set_ports"] as Array).any(func(how: Variant) -> bool: return how is Array and str(how[0]) != "auto")
	return (row.get("dhcp") is bool and not bool(row["dhcp"])) or (row.get("lans") is Array and not (row["lans"] as Array).is_empty())


## Its setting of one port: "access VLAN 50", "trunk", or "" for automatic.
func _port_set(row: Dictionary, port: int) -> String:
	var how: Variant = (row["set_ports"] as Array)[port] if row.get("set_ports") is Array and port < (row["set_ports"] as Array).size() else null
	if not how is Array or str(how[0]) == "auto":
		return ""
	if str(how[0]) == "access":
		return ", " + hood.t("access VLAN %d") % int(how[1])
	var list: Array = how[1]
	return ", " + (hood.t("trunk, every VLAN") if list.is_empty() else hood.t("trunk VLAN %s") % ", ".join(PackedStringArray(list.map(func(v: Variant) -> String: return str(int(v))))))


func _in_shop() -> bool:
	return String(_data.get("pid", "")).begins_with("shop:")


func _broadband_words() -> String:
	var line: Dictionary = _data.get("line", {}) if _data.get("line") is Dictionary else {}
	if not bool(line.get("on", false)):
		return hood.t("No broadband yet: use the internet slot by your fuse box.")
	if not bool(line.get("used", false)):
		return hood.t("Broadband is on. Plug a Network Cable from the slot into the line port.")
	return hood.t("Broadband is on.")


## One line a port, as on the front of the box: what is plugged in there, its VLAN on a switch, and whether it answers.
func _draw_ports(row: Dictionary) -> void:
	var nid := String(row.get("nid", ""))
	var kind := String(row.get("kind", ""))
	var there := {}
	for edge: Variant in (_data.get("edges") if _data.get("edges") is Array else []):
		if edge is Array and (edge as Array).size() >= 4:
			if String(edge[0]) == nid:
				there[int(edge[1])] = String(edge[2])
			elif String(edge[2]) == nid:
				there[int(edge[3])] = String(edge[0])
	var list := _list_box()
	var lined := kind == "hub" or kind == "router"
	for port: int in int(row.get("ports", 0)):
		var label: String = hood.t("Line port") if lined and port == 0 else hood.t("Port %d") % (port if lined else port + 1)
		if kind == "router" and port > 0 and _in_shop():
			label = hood.t("Office port") if port == 4 else hood.t("Front port %d") % port
		_line(list, "Port_%d" % port, "%s: %s%s" % [label, _port_words(String(there.get(port, "")), kind), _port_set(row, port)])


func _port_words(other: String, kind: String) -> String:
	if other == "":
		return hood.t("free")
	if other.begins_with("line:"):
		return hood.t("Internet slot")
	for row: Dictionary in _nodes():
		if String(row.get("nid", "")) != other:
			continue
		var words := PackedStringArray([_name_of(row)])
		var here := _me_row()
		var vlan := int(row.get("vlan", 0))
		if kind == "switch" and not _in_shop() and vlan > 0 and not String(row.get("kind", "")) in ["switch", "hub"] and (bool(here.get("managed", false)) or vlan != 10):
			words.append("VLAN %d" % vlan)
		words.append(hood.t("linked, earns more") if bool(row.get("linked", false)) else _state_words(row))
		return ", ".join(words)
	return hood.t("something that left")


func _state_words(row: Dictionary) -> String:
	return hood.t(String(STATES.get(String(row.get("state", "")), "not wired")))


func _draw_vlan() -> void:
	for i: int in VLAN_WORDS.size():
		_line(_box, "Why%d" % i, hood.t(String(VLAN_WORDS[i])))


func _save_name() -> void:
	_send({"op": "hub", "hub": String(_data.get("nid", "")), "name": _typed.strip_edges()})


func _draw_devices() -> void:
	var list := _list_box()
	for row: Dictionary in _nodes():
		var text := "%s: %s" % [_name_of(row), _state_words(row)]
		if bool(row.get("linked", false)):
			text += ", " + hood.t("linked, earns more")
		elif String(row.get("kind", "")) == "rack" and net.feature_on("net_bonus"):
			text += ", " + hood.t("needs a Switch")
		_line(list, "Dev_" + _safe(row), text)
	if _nodes().is_empty():
		_line(list, "None", hood.t("Nothing here to wire."))


func _name_of(row: Dictionary) -> String:
	var given := String(row.get("name", ""))
	if given != "":
		return given
	var world := _world()
	return String(world.call(&"label_of", String(row.get("kind", "")))) if world != null else hood.t("Device")


static func _safe(row: Dictionary) -> String:
	return String(row.get("nid", "")).replace(":", "_").validate_node_name()


# ------------------------------------------------------------------ the Line socket

## parts/net_world.gd: E on the Line socket of a place the player may wire.
func open_line(pid: String) -> void:
	_slot_pid = pid
	_sure = ""
	hood.ui.open(SLOT)
	_send({"op": "view", "pid": pid})   # the price is the server's


func _build_slot(box: VBoxContainer, _w: Node) -> void:
	_slot_box = box


func _place_row() -> Dictionary:
	if _preview:
		return _preview_row
	var world := _world()
	return world.call(&"place", _slot_pid) if world != null else {}


func _draw_slot() -> void:
	if not is_instance_valid(_slot_box):
		return
	_empty(_slot_box)
	var row := _place_row()
	var line: Dictionary = row.get("line", {}) if row.get("line") is Dictionary else {}
	if not bool(line.get("on", false)):
		_line(_slot_box, "Say", hood.t("Broadband is not active here."))
		if bool(row.get("mine", false)):
			_line(_slot_box, "Where", hood.t("Run a cable from here to your %s, give every box power, then activate broadband on your computer: Network Map, %s.")
				% [hood.t("Router") if _slot_pid.begins_with("shop:") else hood.t("Home Hub"), GameState.format_money(_price)])
	elif not bool(line.get("used", false)):
		_line(_slot_box, "Say", hood.t("Broadband is active. Plug a Router in here.") if _slot_pid.begins_with("shop:") else hood.t("Broadband is active. Plug a Home Hub in here."))
	else:
		var given := String(row.get("name", ""))
		_line(_slot_box, "Say", hood.t("Broadband is active: %s") % (given if given != "" else (hood.t("your Router") if _slot_pid.begins_with("shop:") else hood.t("your Home Hub"))))
		_line(_slot_box, "Online", hood.t("%d devices online") % int(row.get("devices", 0)))
	_button(_slot_box, "Close", hood.t("CLOSE"), func() -> void: hood.ui.close(SLOT))


# ------------------------------------------------------------------ helpers

func _empty(box: Node) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _line(box: Node, id: String, text: String) -> void:
	var label: Label = hood.ui.text(text, true)
	label.name = id
	box.add_child(label)


func _button(box: Node, id: String, text: String, press: Callable, off := false) -> void:
	var button: Button = hood.ui.button(text, press)
	button.name = id
	_off(button, off)
	box.add_child(button)


func _off(button: Button, off: bool) -> void:
	button.disabled = off
	button.modulate.a = 0.45 if off else 1.0


## A list of devices: as high as it is, scrolling once it is long.
func _list_box() -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.name = "List"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_box.add_child(scroll)
	list.minimum_size_changed.connect(func() -> void:
		scroll.custom_minimum_size.y = minf(list.get_combined_minimum_size().y, LIST_HEIGHT))
	return list


## Keeps the name field's caret and the pad's place when the server's news draws the page again.
func _focused_name() -> String:
	var owner_now := _box.get_viewport().gui_get_focus_owner() if _box.is_inside_tree() else null
	return String(owner_now.name) if owner_now != null and _box.is_ancestor_of(owner_now) else ""


func _focus_again(id: String) -> void:
	if id == "":
		return
	var found := _box.find_child(id, true, false) as Control
	if found == null or found.focus_mode == Control.FOCUS_NONE:
		return
	found.grab_focus()
	if found is LineEdit:
		(found as LineEdit).caret_column = (found as LineEdit).text.length()


# ------------------------------------------------------------------ for the tester

## Shows a made-up net_view without asking the server; {} ends it.
func preview(state: Dictionary, page := "home") -> void:
	_sent = []
	if state.is_empty():
		_job = {}
		_shut_all()
		_preview = false
		_preview_row = {}
		return
	_preview = true
	_data = state.duplicate(true)
	_go_fresh()
	if not is_open():
		hood.ui.open(WINDOW)
	_go(page)


## Shows the Line socket's box for a made-up net_place row.
func preview_line(row: Dictionary) -> void:
	_sent = []
	_preview = true
	_preview_row = row.duplicate(true)
	_slot_pid = String(row.get("pid", ""))
	_sure = ""
	if _shown(SLOT):
		_draw_slot()
	else:
		hood.ui.open(SLOT)


func preview_job(job: Dictionary) -> void:
	_on_job(job)


func preview_sent() -> Array:
	return _sent
