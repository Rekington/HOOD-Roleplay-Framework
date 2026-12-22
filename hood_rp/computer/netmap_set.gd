extends RefCounted
## HOOD 2000: the Settings box of a device on the Network Map: the address of a computer or a printer, DHCP of a Home Hub or a
## Router and the VLANs a managed one serves, the ports of a Managed Switch. It only asks (`net_set`); the server keeps a setting and works out what it does
## (hood_rp_server data/net_rules.gd). MIT License, Copyright (c) 2026 Rekington. docs/home_network.md, Settings.

const FIELDS := [["ip", "IP address"], ["mask", "Subnet mask"], ["gate", "Default gateway"], ["dns", "DNS server"]]
const MODES := [["auto", "Automatic"], ["access", "Access"], ["trunk", "Trunk"]]

var _os
var _page: Control
var _row := {}
var _box: Control
var _bad: Label
var _fixed := false
var _fields := {}              # id -> LineEdit
var _dhcp: Button
var _lans: LineEdit            # of a managed box, else null
var _ports: Array = []         # [mode, LineEdit] of each


## Has this device anything to set? `row` is one of net_view's nodes.
static func can(row: Dictionary) -> bool:
	return row.get("net") is Dictionary or row.get("dhcp") is bool or row.get("set_ports") is Array


## `plugged`: {port: name} of what is in a switch's ports.
func open(os, page: Control, row: Dictionary, plugged: Dictionary) -> void:
	_os = os
	_page = page
	_row = row
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 4)
	if row.get("set_ports") is Array:
		_make_ports(body, plugged)
	elif row.get("dhcp") is bool:
		_make_dhcp(body)
	else:
		_make_address(body)
	_bad = _os.label("", 15, _os.BAD)
	_bad.name = "Bad"
	_bad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bad.custom_minimum_size = Vector2(200, _os.fs(15) * 2.6)
	body.add_child(_bad)
	_box = _os.dialog(page, {"title": "%s, Settings" % str(row.get("name", "")), "body": body, "wide": 430 if row.get("set_ports") is Array else 380, "right": true, "stay": true,
		"buttons": [["OK", _send], ["Cancel", shut]]})


func shut() -> void:
	_os.shut_box(_box)


func _words(body: Control, text: String) -> void:
	var said: Label = _os.label(text, 15, _os.TEXT)
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.custom_minimum_size.x = 300
	body.add_child(said)


## In the desktop's own letters a 5 looks like an S, so numbers that matter are in HOODCMD's.
func _figures(f: Control) -> void:
	f.add_theme_font_override(&"font", _os.font("terminal"))
	f.add_theme_font_size_override(&"font_size", _os.fs(20))


# ------------------------------------------------------------------ an address

func _make_address(body: Control) -> void:
	var net: Dictionary = _row["net"]
	_fixed = not net.is_empty()
	body.add_child(_os.radios([["auto", "Obtain an IP address automatically"], ["fixed", "Use the following address"]], "fixed" if _fixed else "auto", func(id: String) -> void:
		_fixed = id == "fixed"
		_grey()))
	var vlan := int(_row.get("vlan", 10))
	var now := str(_row.get("ip", ""))
	var first := {"ip": now if now.begins_with("192.168.") else "192.168.%d.50" % vlan, "mask": "255.255.255.0", "gate": "192.168.%d.1" % vlan, "dns": "192.168.%d.1" % vlan}
	for pair: Array in FIELDS:
		var line := HBoxContainer.new()
		var name_of: Label = _os.label(pair[1] + ":", 16, _os.TEXT)
		name_of.custom_minimum_size.x = 140.0 * (1.2 if _os.large else 1.0)
		line.add_child(name_of)
		var f: LineEdit = _os.field(str(net.get(pair[0], first[pair[0]])), func(_text: String) -> void: _send(), 170)
		f.name = "Net_" + pair[0]
		_figures(f)
		f.max_length = 15
		line.add_child(f)
		body.add_child(line)
		_fields[pair[0]] = f
	_grey()


func _grey() -> void:
	for id: String in _fields:
		(_fields[id] as LineEdit).editable = _fixed


## An address is four numbers to 255 with dots.
static func address_ok(text: String) -> bool:
	var parts := text.split(".")
	return parts.size() == 4 and Array(parts).all(func(part: String) -> bool: return part.length() in [1, 2, 3] and part.is_valid_int() and int(part) >= 0 and int(part) <= 255 and not part.begins_with("+") and not part.begins_with("-"))


# ------------------------------------------------------------------ DHCP

func _make_dhcp(body: Control) -> void:
	_dhcp = _os.check("Hand out addresses (DHCP)", func() -> void: _os.tick(_dhcp, not bool(_dhcp.get(&"on"))), Vector2(300, 26))
	_dhcp.name = "Dhcp"
	_os.tick(_dhcp, bool(_row["dhcp"]))
	body.add_child(_dhcp)
	_words(body, "While this is off, every computer and printer needs a fixed address of its own.")
	_lans = null
	if not _row.get("lans") is Array:
		return
	var line := HBoxContainer.new()
	var name_of: Label = _os.label("VLANs it serves:", 16, _os.TEXT)
	name_of.custom_minimum_size.x = 140.0 * (1.2 if _os.large else 1.0)
	line.add_child(name_of)
	_lans = _os.field(", ".join(PackedStringArray((_row["lans"] as Array).map(func(v: Variant) -> String: return str(int(v))))), func(_text: String) -> void: _send(), 170)
	_lans.name = "Lans"
	_lans.max_length = 40
	_lans.placeholder_text = "all"
	_figures(_lans)
	line.add_child(_lans)
	body.add_child(line)
	_words(body, "A VLAN that is not listed gets no address and no internet from it. Empty serves all, like a plain one.")


# ------------------------------------------------------------------ the ports of a Managed Switch

func _make_ports(body: Control, plugged: Dictionary) -> void:
	var held: Array = _row["set_ports"]
	_ports = []
	for port: int in held.size():
		var how: Array = held[port]
		var line := HBoxContainer.new()
		line.name = "Port_%d" % port
		line.add_theme_constant_override(&"separation", 6)
		var what: Label = _os.label("%d  %s" % [port + 1, str(plugged.get(port, "free"))], 15, _os.TEXT)
		what.custom_minimum_size.x = 150.0
		what.clip_text = true
		what.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(what)
		var text := ""
		if str(how[0]) == "access":
			text = str(int(how[1]))
		elif str(how[0]) == "trunk":
			text = ", ".join(PackedStringArray((how[1] as Array).map(func(v: Variant) -> String: return str(int(v)))))
		var f: LineEdit = _os.field(text, func(_text: String) -> void: _send(), 110)
		f.name = "Vlan"
		_figures(f)
		f.max_length = 40
		var row := [str(how[0]), f]
		_ports.append(row)
		var show_field := func() -> void:
			f.editable = row[0] != "auto"
			f.placeholder_text = {"access": "VLAN", "trunk": "all"}.get(row[0], "")
			if row[0] == "auto":
				f.text = ""
		var pick: Button = _os.drop(MODES, row[0], func(id: String) -> void:
			row[0] = id
			show_field.call(), 132)
		pick.name = "Mode"
		line.add_child(pick)
		line.add_child(f)
		show_field.call()
		body.add_child(line)


## The numbers in a field with gaps or commas between them, or null when one is no VLAN.
static func vlans_in(text: String) -> Variant:
	var out: Array = []
	for part: String in text.replace(" ", ",").split(",", false):
		if not part.is_valid_int() or int(part) < 2 or int(part) > 254:
			return null
		out.append(int(part))
	return out


## What the fields of the ports say: [[mode, vlan or list]], or a text when one can't be read.
func ports_now() -> Variant:
	var out: Array = []
	for port: int in _ports.size():
		var mode := str(_ports[port][0])
		var read: Variant = vlans_in((_ports[port][1] as LineEdit).text)
		if read == null:
			return "Port %d: a VLAN is a number from 2 to 254." % (port + 1)
		var list: Array = read
		if mode == "access" and list.size() != 1:
			return "Port %d: an access port has one VLAN." % (port + 1)
		out.append(["auto", 0] if mode == "auto" else ["access", list[0]] if mode == "access" else ["trunk", list])
	return out


# ------------------------------------------------------------------ OK

func _send() -> void:
	var ask := {"nid": str(_row["nid"])}
	if _row.get("set_ports") is Array:
		var ports: Variant = ports_now()
		if ports is String:
			_bad.text = ports
			return
		ask["ports"] = ports
	elif _row.get("dhcp") is bool:
		ask["dhcp"] = bool(_dhcp.get(&"on"))
		if _lans != null:
			var lans: Variant = vlans_in(_lans.text)
			if lans == null:
				_bad.text = "A VLAN is a number from 2 to 254."
				return
			ask["lans"] = lans
	else:
		ask["fixed"] = _fixed
		for pair: Array in FIELDS:
			var text := (_fields[pair[0]] as LineEdit).text.strip_edges()
			if _fixed and not address_ok(text):
				_bad.text = "The %s is four numbers with dots." % String(pair[1]).replace("Subnet", "subnet").replace("Default", "default")
				return
			if _fixed:
				ask[pair[0]] = text
	_bad.text = ""
	_page.send_settings(ask)
