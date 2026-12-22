extends PanelContainer
## HOOD 2000: HOODCMD, the black window one types in: ipconfig, ping, tracert, nslookup, arp and net view for the network of this place.
## The server works out every address and whether a device answers (modules/netmap.gd). MIT License, Copyright (c) 2026
## Rekington. Docs: docs/home_network.md.

const INK := Color("e6e2d8")
const BACK := Color("0a0a0a")
const KEPT := 300              # lines
const PINGS := 4
const GAP := 0.8               # seconds between two answers
const GIVES_UP := 6.0
const HELP := ["IPCONFIG         The address of this computer.", "IPCONFIG /ALL    Everything the network card knows.", "PING name        Does it answer? A device, an address, or a site such as herald.bkh.",
	"TRACERT name     Every box on the way there.", "NSLOOKUP name    The address behind a name.", "ARP -A           The devices this computer hears.", "NET VIEW         The computers and printers it reaches.",
	"CLS              An empty screen.", "VER              The version.", "HOSTNAME         The name of this computer.", "EXIT             Closes this window."]

var _os
var _out: Label
var _scroll: ScrollContainer
var _field: LineEdit
var _lines := PackedStringArray()
var _before: Array = []        # what was typed, the latest last
var _at := 0
var _wait := ""                # the answer that is waited for: "net_ip" or "net_ping"
var _waited := 0.0
var _all := false
var _how := ""                # the word that asked: ipconfig, hostname, arp, net, ping, tracert or nslookup
var _later: Array = []         # [seconds, line] still to be written


func setup(os, _id: String) -> void:
	_os = os
	var paper := StyleBoxFlat.new()
	paper.bg_color = BACK
	paper.set_content_margin_all(6)
	add_theme_stylebox_override(&"panel", paper)
	var all := VBoxContainer.new()
	all.add_theme_constant_override(&"separation", 0)
	add_child(all)
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	all.add_child(_scroll)
	_out = os.label("", 18, INK)
	_out.name = "Out"
	_out.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_out.add_theme_font_override(&"font", os.font("terminal"))
	_scroll.add_child(_out)
	_scroll.get_v_scroll_bar().changed.connect(func() -> void: _scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value))
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 0)
	all.add_child(row)
	var sign: Label = os.label("C:" + char(92) + "> ", 18, INK)
	sign.add_theme_font_override(&"font", os.font("terminal"))
	row.add_child(sign)
	_field = os.field("", _enter)
	_field.name = "Type"
	_field.max_length = 80
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.add_theme_font_override(&"font", os.font("terminal"))
	_field.add_theme_font_size_override(&"font_size", os.fs(18))
	_field.add_theme_color_override(&"font_color", INK)
	_field.add_theme_color_override(&"caret_color", INK)
	for part: StringName in [&"normal", &"focus", &"read_only"]:
		_field.add_theme_stylebox_override(part, StyleBoxEmpty.new())
	_field.gui_input.connect(_on_key)
	row.add_child(_field)
	_say(["HOOD 2000 [Version 5.00]", "Type HELP for the words it knows.", ""])
	_field.grab_focus.call_deferred()


func refresh(_state: Dictionary) -> void:
	pass


func status_text() -> String:
	return ""


func _say(lines: Array) -> void:
	for line: String in lines:
		_lines.append(line)
	if _lines.size() > KEPT:
		_lines = _lines.slice(_lines.size() - KEPT)
	_out.text = "\n".join(_lines)


func busy() -> bool:
	return _wait != "" or not _later.is_empty()


func _on_key(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not key.keycode in [KEY_UP, KEY_DOWN] or _before.is_empty():
		return
	_at = clampi(_at + (-1 if key.keycode == KEY_UP else 1), 0, _before.size())
	_field.text = _before[_at] if _at < _before.size() else ""
	_field.caret_column = _field.text.length()
	_field.accept_event()


func _enter(text: String) -> void:
	if busy():
		return
	_field.text = ""
	_say(["C:" + char(92) + "> " + text])
	text = text.strip_edges()
	if text == "":
		return
	_before.append(text)
	_at = _before.size()
	var parts := text.to_lower().split(" ", false)
	match parts[0]:
		"help", "?":
			_say(HELP + [""])
		"cls", "clear":
			_lines.clear()
			_say([])
		"ver":
			_say(["HOOD 2000 [Version 5.00]", ""])
		"exit":
			var id: String = _os.window_of(self).id
			(func() -> void: _os.close_window(id)).call_deferred()
		"ipconfig", "hostname":
			_how = parts[0]
			_all = parts.size() > 1 and parts[1] in ["/all", "-all"]
			if parts.size() > 1 and not _all:
				_say(["IPCONFIG does not know %s. It takes /ALL." % parts[1], ""])
			else:
				_ask("net_ip", {})
		"ping", "tracert", "nslookup":
			_how = parts[0]
			if parts.size() < 2:
				_say(["%s needs a name: %s HOME-HUB, %s 192.168.10.1 or %s HERALD.BKH." % [_how.to_upper(), _how.to_upper(), _how.to_upper(), _how.to_upper()], ""])
			else:
				_ask("net_ping", {"to": parts[1].left(60)})
		"arp", "net":
			_how = parts[0]
			if parts.size() > 1 and parts[1] == ("view" if _how == "net" else "-a"):
				_ask("net_ip", {})
			else:
				_say(["NET knows one word here: NET VIEW." if _how == "net" else "ARP knows one word here: ARP -A.", ""])
		_:
			_say(["'%s' is not a word this computer knows. Type HELP." % parts[0], ""])


func _ask(op: String, data: Dictionary) -> void:
	if not _os.state.has("net"):
		_say(["There is no network here.", ""])
	elif _os.ask_for(self, op, data):
		_wait = op
		_waited = 0.0
	else:
		_say(["Try again.", ""])


## A row of ipconfig with the dots of old.
static func dots(what: String, value: String) -> String:
	var out := "   " + what + " "
	while out.length() < 38:
		out += ". " if out.length() % 2 == 1 else " "
	return out + ": " + value


func data_seen(d: Dictionary) -> void:
	if _wait == "" or str(d.get("kind", "")) != _wait:
		return
	_wait = ""
	if str(d["kind"]) == "net_ip":
		if _how in ["arp", "net"]:
			_tell_near(d)
		else:
			_tell_ip(d)
	elif _how == "tracert":
		_tell_way(d)
	elif _how == "nslookup":
		_tell_name(d)
	else:
		_tell_ping(d)


## ARP -A and NET VIEW: who is out there.
func _tell_near(d: Dictionary) -> void:
	var rows: Array = d["near"] if d.get("near") is Array else []
	rows = rows.filter(func(row: Variant) -> bool: return row is Array and (row as Array).size() == 4)
	var out: Array = [""]
	if _how == "arp":
		out.append_array(["Interface: %s" % str(d.get("ip", "")), "  Internet Address      Physical Address      Type"])
		for row: Array in rows:
			out.append("  %s%s%s" % [str(row[1]).rpad(22), str(row[2]).to_lower().rpad(22), "dynamic"])
		if rows.is_empty():
			out = ["", "No ARP Entries Found"]
	else:
		rows = rows.filter(func(row: Array) -> bool: return str(row[3]) in ["pc", "printer", "till"])
		out.append_array(["Server Name            Remark", "-".repeat(44)])
		for row: Array in rows:
			out.append("%s%s" % [(char(92) + char(92) + str(row[0]).to_upper()).rpad(23), {"pc": "Computer", "printer": "Desk Printer", "till": "Shop computer"}[str(row[3])]])
		if rows.is_empty():
			out = ["", "There are no entries in the list."]
	_say(out + [""])


func _tell_way(d: Dictionary) -> void:
	var to := str(d.get("to", ""))
	if not bool(d.get("found", false)):
		_say(["Unable to resolve target system name %s." % to, ""])
		return
	var ip := str(d.get("ip", ""))
	var hops: Array = d["hops"] if d.get("hops") is Array else []
	_say(["", "Tracing route to %s" % (ip if ip == to else "%s [%s]" % [to, ip]), "over a maximum of 30 hops:", ""])
	var n := 0
	for hop: Variant in hops:
		if not hop is Array or (hop as Array).size() != 3:
			continue
		n += 1
		var ms := "<1 ms" if int(hop[2]) < 2 else "%d ms" % int(hop[2])
		_later.append([GAP, "%3d  %s%s%s  %s" % [n, ms.lpad(7), ms.lpad(8), ms.lpad(8), str(hop[1]) if str(hop[0]) == "" or str(hop[0]) == str(hop[1]) else "%s [%s]" % [hop[0], hop[1]]]])
	if not bool(d.get("ok", false)):
		for i: int in 2:
			_later.append([GAP, "%3d  %s%s%s  Request timed out." % [n + i + 1, "*".lpad(7), "*".lpad(8), "*".lpad(8)]])
	_later.append_array([[0.1, ""], [0.0, "Trace complete." if bool(d.get("ok", false)) else "It ends there."], [0.0, ""]])


func _tell_name(d: Dictionary) -> void:
	var to := str(d.get("to", ""))
	var dns := str(d.get("dns", ""))
	if dns == "" or not bool(d.get("named", false)):
		_say(["DNS request timed out.", "*** No DNS server answers" + ("." if dns == "" else " at %s." % dns), ""])
		return
	_say(["Server:  UnKnown", "Address:  %s" % dns, ""])
	if bool(d.get("found", false)):
		_say(["Name:    %s" % to, "Address:  %s" % str(d.get("ip", "")), ""])
	else:
		_say(["*** UnKnown can't find %s: Non-existent domain" % to, ""])


func _tell_ip(d: Dictionary) -> void:
	if _how == "hostname":
		_say([str(d.get("host", "")), ""])
		return
	var cable := bool(d.get("cable", false))
	var out: Array = ["", "HOOD 2000 IP Configuration", ""]
	if _all:
		out.append_array([dots("Host Name", str(d.get("host", ""))), dots("Primary Dns Suffix", "bkh"), dots("Node Type", "Broadcast"), dots("IP Routing Enabled", "No"), ""])
	out.append_array(["Ethernet adapter Local Area Connection:", ""])
	if not cable:
		out.append(dots("Media State", "Cable unplugged"))
		if _all:
			out.append(dots("Physical Address", str(d.get("card", ""))))
		_say(out + [""])
		return
	if _all:
		out.append_array([dots("Description", "HOOD Fast Ethernet 10/100"), dots("Physical Address", str(d.get("card", ""))), dots("DHCP Enabled", "No" if bool(d.get("fixed", false)) else "Yes")])
	var leased := bool(d.get("lease", false)) or bool(d.get("fixed", false))
	out.append_array([dots("IP Address" if leased else "Autoconfiguration Address", str(d.get("ip", ""))), dots("Subnet Mask", str(d.get("mask", ""))), dots("Default Gateway", str(d.get("gate", "")))])
	if _all:
		out.append_array([dots("DHCP Server", "" if bool(d.get("fixed", false)) else str(d.get("gate", ""))), dots("DNS Servers", str(d.get("dns", ""))),
			dots("Broadband Address", str(d.get("outside", "")) if str(d.get("outside", "")) != "" else "Not active"), dots("HOOD.Net", "Reached" if bool(d.get("online", false)) else "Not reached")])
	for one: Variant in (d["also"] if d.get("also") is Array else []):   # on a trunk port: an address in each further VLAN
		if one is Array and (one as Array).size() == 2:
			out.append_array(["", "Ethernet adapter Local Area Connection, VLAN %d:" % int(one[0]), "", dots("IP Address", str(one[1])), dots("Subnet Mask", "255.255.255.0")])
	if not leased:
		out.append_array(["", "No %s answered. Open Network Map to see what is missing." % ("DHCP server" if str(d.get("wrong", "")) != "" else str(d.get("box", "Home Hub")))])
	_say(out + [""])


func _tell_ping(d: Dictionary) -> void:
	var to := str(d.get("to", ""))
	if not bool(d.get("found", false)):
		_say(["Ping request could not find host %s. Check the name and try again." % to, ""])
		return
	var ip := str(d.get("ip", ""))
	var fine := bool(d.get("ok", false))
	_say(["", "Pinging %s with 32 bytes of data:" % (ip if ip == to else "%s [%s]" % [to, ip]), ""])
	var times: Array = []
	for i: int in PINGS:
		var ms := maxi(int(d.get("ms", 1)) + (randi() % 5 - 2 if int(d.get("ms", 1)) > 5 else 0), 0)
		times.append(ms)
		_later.append([GAP, "Reply from %s: bytes=32 time%s TTL=%d" % [ip, "<1ms" if ms < 1 else "=%dms" % ms, 128 if ms < 5 else 54] if fine else str(d.get("why", ""))])
	_later[0][0] = 0.1
	var got := PINGS if fine else 0
	_later.append_array([[0.1, ""], [0.0, "Ping statistics for %s:" % ip], [0.0, "    Packets: Sent = %d, Received = %d, Lost = %d (%d%% loss)" % [PINGS, got, PINGS - got, 0 if fine else 100]]])
	if fine:
		var sum := 0
		for ms: int in times:
			sum += ms
		_later.append([0.0, "    Minimum = %dms, Maximum = %dms, Average = %dms" % [times.min(), times.max(), sum / PINGS]])
	_later.append([0.0, ""])


func _process(delta: float) -> void:
	if _wait != "":
		_waited += delta
		if _waited > GIVES_UP:
			_wait = ""
			_say(["The network does not answer.", ""])
	while not _later.is_empty():
		_later[0][0] -= delta
		delta = 0.0
		if float(_later[0][0]) > 0.0:
			return
		_say([_later.pop_front()[1]])


func answered(ok: bool, _op: String) -> void:
	if not ok and _wait != "":
		_wait = ""
		_say(["The network refused.", ""])
