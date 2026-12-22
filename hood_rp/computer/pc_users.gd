extends VBoxContainer
## HOOD 2000: Users: who may log on to this computer and what each may see, the Guest, its Event Log and its name. Only the
## owner changes them; an added user changes their own password here. The server keeps it all and never sends a password or
## what was made of it (modules/machines.gd). MIT License, Copyright (c) 2026 Rekington. Design 4.4.

const RIGHTS := [["lease_view", "Sees the lease (how long, not whose)"], ["storage_view", "Sees the storage"], ["prod_view", "Sees the machines"],
	["prod_set", "Changes what miners mine"], ["shared", "Reads and writes the Shared folder"], ["tools", "All the accessories"]]
const KINDS := {"bad": "Wrong password", "lock": "Too many tries", "logon": "Logged on", "guest": "Guest logged on", "crew": "A member sat down", "link": "Gang link",
	"recover": "Password recovery", "reset": "New password", "line": "Street line box"}
const MADE_UP := "Use a made up password. Never a real one."
const FIRST := {"lease_view": true, "storage_view": true, "prod_view": true, "prod_set": false, "shared": true, "tools": true}   # what a new user may do

var _os
var _got := {}
var _table
var _log
var _tools := {}
var _visitors: Button
var _guest: Button
var _below: VBoxContainer
var _server: HBoxContainer     # which Log On Server this computer joined
var _server_why: Label
var _tab := "users"


func setup(os, _id: String) -> void:
	_os = os
	add_theme_constant_override(&"separation", 6)
	add_child(os.tabs([["users", "Users"], ["log", "Event Log"]], "users", func(id: String) -> void:
		_tab = id
		_paint()))
	_table = os.table([{"title": "User", "wide": 1.0}, {"title": "Role", "wide": 0.7}, {"title": "Password", "wide": 0.7}, {"title": "Last here", "wide": 1.2}], true, "Asking")
	_table.picked.connect(func(_i: int) -> void: _paint())
	add_child(_table)
	_log = os.table([{"title": "When", "wide": 1.0}, {"title": "What", "wide": 1.1}, {"title": "Name", "wide": 1.1}], false, "Nothing happened yet")
	_log.name = "Log"
	add_child(_log)
	_below = VBoxContainer.new()
	_below.add_theme_constant_override(&"separation", 0)
	add_child(_below)
	_visitors = os.check("Visitors may log on here", func() -> void: _os.ask_for(_visitors, "visitors_set", {"on": not bool(_got.get("visitors", true))}, true), Vector2(220, 24))
	_visitors.name = "Visitors"
	_below.add_child(_visitors)
	_guest = os.check("A Guest without a password", _set_guest, Vector2(220, 24))
	_guest.name = "Guest"
	_below.add_child(_guest)
	_server = HBoxContainer.new()
	_server.name = "Server"
	_server.visible = false
	_server.add_child(os.label("Log on server: ", 15, os.TEXT))
	_below.add_child(_server)
	_server_why = os.label("", 15, os.BAD)
	_server_why.name = "ServerWhy"
	_server_why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_server_why.custom_minimum_size.x = 200
	_server_why.visible = false
	_below.add_child(_server_why)
	os.ask.call_deferred("pc_users")


func fill_toolbar(box: HBoxContainer) -> void:
	for row: Array in [["Add", _add], ["Password", _password], ["Rights", _rights], ["Remove", _remove], ["Guest Rights", _guest_rights], ["Rename", _rename], ["Copy", _copy]]:
		var b: Button = _os.tool_button("", row[0], row[1])
		b.name = String(row[0]).replace(" ", "")
		_tools[b.name] = b
		box.add_child(b)
	_paint()


func refresh(_state: Dictionary) -> void:
	pass


func status_text() -> String:
	if _got.is_empty():
		return "Asking"
	if not bool(_got.get("own", false)):
		return "You are %s" % str(_got.get("me", ""))
	return "%s: %d user%s" % [str(_got.get("name", "")), _rows().size(), "" if _rows().size() == 1 else "s"]


func data_seen(d: Dictionary) -> void:
	if str(d.get("kind", "")) != "users":
		return
	var now := String(_picked().get("name", ""))
	_got = d
	if bool(d.get("own", false)):
		_table.set_rows(_rows().map(func(row: Dictionary) -> Array:
			return [str(row.get("name", "")), "Owner" if bool(row.get("owner", false)) else "User", "Set", str(row.get("last", "")) if str(row.get("last", "")) != "" else "Never"]))
		_log.set_rows((d["log"] as Array if d.get("log") is Array else []).map(func(row: Dictionary) -> Array:
			return [str(row.get("t", "")), str(KINDS.get(str(row.get("k", "")), "")), str(row.get("who", ""))]))
		for i: int in _rows().size():
			if str(_rows()[i].get("name", "")) == now:
				_table.select(i)
		_show_server()
	else:
		_table.set_rows([[str(d.get("me", "")), "Guest" if str(d.get("me", "")) == "guest" else "User", "", "Now"]])
	_paint()


## The Log On Server this computer joined, and those it could join (modules/pc_servers.gd). Nothing where there is none.
func _show_server() -> void:
	var old := _server.get_node_or_null(^"Join") as Control
	var had: bool = old != null and old.has_focus()
	if old != null:
		_server.remove_child(old)
		old.queue_free()
	var joined: Dictionary = _got["joined"] if _got.get("joined") is Dictionary else {}
	var options: Array = [["", "None, only its own users"]]
	for one: Variant in _got["servers"] if _got.get("servers") is Array else []:
		if one is Dictionary:
			options.append([str(one.get("at", "")), str(one.get("name", ""))])
	var at := str(joined.get("at", ""))
	if at != "" and not options.any(func(row: Array) -> bool: return row[0] == at):
		options.append([at, str(joined.get("name", ""))])
	_server.visible = options.size() > 1
	var pick: Button = _os.drop(options, at, func(id: String) -> void:
		if id != at:
			_os.ask_for(_server.get_node(^"Join"), "logon_join", {"at": id}, true), 230)
	pick.name = "Join"
	_server.add_child(pick)
	if had:
		_os.focus(pick)
	_server_why.text = "It does not answer. %s" % str(joined.get("why", "")) if str(joined.get("why", "")) != "" else ""
	_server_why.visible = _server_why.text != ""


func _rows() -> Array:
	return _got.get("rows", []) if _got.get("rows") is Array else []


func _picked() -> Dictionary:
	return _rows()[_table.selected] if _table.selected >= 0 and _table.selected < _rows().size() else {}


func _guest_row() -> Dictionary:
	return _got.get("guest", {}) if _got.get("guest") is Dictionary else {}


func _paint() -> void:
	var own := bool(_got.get("own", false))
	_table.visible = _tab == "users"
	_log.visible = _tab == "log"
	_below.visible = own and _tab == "users"
	_os.tick(_visitors, bool(_got.get("visitors", false)))
	_os.tick(_guest, bool(_guest_row().get("on", false)))
	if _tools.is_empty():
		return
	var row := _picked()
	for id: String in _tools:
		_tools[id].visible = own or id == "Password"
	_tools["Add"].disabled = _rows().size() > 6
	_tools["Password"].disabled = row.is_empty() if own else not bool(_got.get("can_pass", false))
	_tools["Rights"].disabled = row.is_empty() or bool(row.get("owner", false))
	_tools["Remove"].disabled = _tools["Rights"].disabled
	_tools["Copy"].visible = own and int(_got.get("others", 0)) > 0
	_os.write_status()


## A box that stays until everything in it is right. fields: [[id, text, longest, secret]], rights: what is ticked, {} for
## none.
func _form(heading: String, words: String, fields: Array, rights: Dictionary, send: Callable) -> void:
	form(_os, self, heading, words, fields, rights, send)


## The same box for the users of a Log On Server (servers.gd).
static func form(os, from: Control, heading: String, words: String, fields: Array, rights: Dictionary, send: Callable) -> void:
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 5)
	if words != "":
		var l: Label = os.label(words, 15, os.TEXT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 290
		body.add_child(l)
	var typed := {}
	for row: Array in fields:
		var line := HBoxContainer.new()
		var l: Label = os.label(row[1], 15, os.TEXT)
		l.custom_minimum_size.x = 90.0 * (1.2 if os.large else 1.0)
		line.add_child(l)
		var f: LineEdit = os.field("", Callable(), 190)
		f.name = "Field_" + row[0]
		f.max_length = row[2]
		f.secret = row[3]
		f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(f)
		typed[row[0]] = f
		body.add_child(line)
	var ticked := rights.duplicate()
	for row: Array in RIGHTS if not rights.is_empty() else []:
		var b: Button = os.check(row[1], Callable(), Vector2(290, 24))
		b.name = "Right_" + row[0]
		os.tick(b, bool(ticked.get(row[0], false)))
		b.pressed.connect(func() -> void:
			ticked[row[0]] = not bool(ticked.get(row[0], false))
			os.tick(b, ticked[row[0]]))
		body.add_child(b)
	var bad: Label = os.label("", 15, os.BAD)
	bad.name = "Bad"
	bad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bad.custom_minimum_size = Vector2(290, os.fs(15) * 1.4)
	body.add_child(bad)
	var box := [null]
	box[0] = os.dialog(from, {"title": heading, "body": body, "wide": 360, "right": true, "stay": true, "buttons": [["OK", func() -> void:
		var got := {}
		for id: String in typed:
			got[id] = typed[id].text
		var why := ""
		if got.has("pass"):
			why = os.boot.Gate.user_why(String(got.get("user", "somebody")), got["pass"])
			if why == "" and got["pass"] != got["again"]:
				why = "The two passwords are not the same"
		if why != "":
			bad.text = why
			return
		os.shut_box(box[0])
		send.call(got, ticked)], ["Cancel", func() -> void: os.shut_box(box[0])]]})


func _add() -> void:
	_form("New User", MADE_UP, [["user", "User name", 12, false], ["pass", "Password", 16, true], ["again", "Once more", 16, true], ["hint", "Hint", 60, false]],
		FIRST,
		func(got: Dictionary, rights: Dictionary) -> void: _os.ask_for(_tools["Add"], "user_add", {"user": got["user"], "pass": got["pass"], "hint": got["hint"], "rights": rights}, true))


func _password() -> void:
	var own := bool(_got.get("own", false))
	var who := String(_picked().get("name", "")) if own else str(_got.get("me", ""))
	var fields: Array = [["pass", "New", 16, true], ["again", "Once more", 16, true], ["hint", "Hint", 60, false]]
	if not own:
		fields.push_front(["old", "Old", 16, true])
	_form("Password of %s" % who, MADE_UP, fields, {}, func(got: Dictionary, _r: Dictionary) -> void:
		_os.ask_for(_tools["Password"], "user_pass", {"user": who, "old": got.get("old", ""), "pass": got["pass"], "hint": got["hint"]}, true))


func _rights() -> void:
	var who := String(_picked()["name"])
	_form("Rights of %s" % who, "", [], _picked()["rights"], func(_g: Dictionary, rights: Dictionary) -> void:
		_os.ask_for(_tools["Rights"], "user_rights", {"user": who, "rights": rights}, true))


func _set_guest() -> void:
	_os.ask_for(_guest, "guest_set", {"on": not bool(_guest_row().get("on", false)), "rights": _guest_row().get("rights", {})}, true)


func _guest_rights() -> void:
	_form("Rights of a Guest", "Without the Shared folder a Guest may still leave you one note.", [], _guest_row().get("rights", {}), func(_g: Dictionary, rights: Dictionary) -> void:
		_os.ask_for(_tools["GuestRights"], "guest_set", {"on": bool(_guest_row().get("on", false)), "rights": rights}, true))


func _remove() -> void:
	var who := String(_picked()["name"])
	_os.dialog(self, {"title": "Remove User", "kind": "ask", "text": "%s cannot log on here any more then. Remove?" % who, "buttons": [["Yes", func() -> void:
		_os.ask_for(_tools["Remove"], "user_del", {"user": who}, true)], ["No", Callable()]]})


func _rename() -> void:
	_os.ask_name(self, "Name of this Computer", str(_got.get("name", "")), func(text: String) -> String:
		if text.length() < 3 or text.length() > 20:
			return "A name has 3 to 20 letters or digits"
		_os.ask_for(_tools["Rename"], "pc_name", {"name": text}, true)
		return "", false, false)


func _copy() -> void:
	var many := int(_got.get("others", 0))
	_os.dialog(self, {"title": "Copy Users", "kind": "ask", "text": "The users, the Guest and the visitors of this computer go to your %d other%s here, over what they have now." % [many, "" if many == 1 else "s"],
		"buttons": [["Copy", func() -> void: _os.ask_for(_tools["Copy"], "users_copy", {}, true)], ["Cancel", Callable()]]})


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
		return [_os.word("refresh", func() -> void: _os.ask("pc_users")), _os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]}]
