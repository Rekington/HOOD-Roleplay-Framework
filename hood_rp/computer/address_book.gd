extends HBoxContainer
## HOOD 2000: the Address Book: people and their numbers, kept on this player's own PC (os_store.gd, "addressbook").
## Import reads the phone in their hand once, Send to Phone writes one name back (modules/computer_files.gd). MIT License,
## Copyright (c) 2026 Rekington. Design 3.10.

const FIELDS := [["name", "Name", 24], ["number", "Phone", 16], ["mail", "Mail", 24], ["note", "Note", 40]]

var _os
var _rows: Array = []          # {name, number, mail, note}
var _table
var _card := {}                # field -> Label
var _tools := {}


func setup(os, _id: String) -> void:
	_os = os
	add_theme_constant_override(&"separation", 8)
	_rows = os.store.read_list("addressbook")
	_table = os.table([{"title": "Name", "wide": 1.3}, {"title": "Phone", "wide": 1.0}], true, "Nobody yet. Import takes the names from your phone.")
	_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_table.size_flags_stretch_ratio = 1.2
	_table.picked.connect(func(_i: int) -> void: _show())
	add_child(_table)
	var g: Control = os.group("Card")
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(g)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 6)
	g.add_child(lines)
	for row: Array in FIELDS:
		lines.add_child(os.label(row[1], 15, os.TEXT_OFF))
		var l: Label = os.label("", 17, os.TEXT)
		l.name = "Card_" + row[0]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_card[row[0]] = l
		lines.add_child(l)


func fill_toolbar(box: HBoxContainer) -> void:
	for row: Array in [["New", _edit.bind(-1)], ["Edit", func() -> void: _edit(_table.selected)], ["Delete", _delete],
			["Import from Phone", func() -> void: _os.ask("contacts_pull")], ["Send to Phone", _send], ["Write", _mail]]:
		var b: Button = _os.tool_button("", row[0], row[1])
		b.name = String(row[0]).replace(" ", "")
		_tools[b.name] = b
		box.add_child(b)
	_fill()


func refresh(_state: Dictionary) -> void:
	pass


func status_text() -> String:
	return "1 entry" if _rows.size() == 1 else "%d entries" % _rows.size()


func _text(row: Dictionary, key: String) -> String:
	return str(row.get(key, ""))


func _fill(pick := -1) -> void:
	_table.set_rows(_rows.map(func(row: Dictionary) -> Array: return [_text(row, "name"), _text(row, "number")]))
	if pick >= 0:
		_table.select(pick)
	_show()


func _show() -> void:
	var on: int = _table.selected
	for key: String in _card:
		_card[key].text = _text(_rows[on], key) if on >= 0 else ""
	for what: String in ["Edit", "Delete", "SendtoPhone"]:
		_tools[what].disabled = on < 0
	_tools["Write"].disabled = on < 0 or _text(_rows[on], "mail") == "" or not _os.can_open("mail")
	if on >= 0 and _text(_rows[on], "number") == "":
		_tools["SendtoPhone"].disabled = true
	_os.write_status()


func _keep(pick := -1) -> void:
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _text(a, "name").naturalnocasecmp_to(_text(b, "name")) < 0)
	_os.store.keep_list("addressbook", _rows)
	_fill(pick)


func _edit(on: int) -> void:
	if on < 0 and _rows.size() >= 200:
		_os.message("error", "Address Book", "The book is full.")
		return
	var body := VBoxContainer.new()
	body.name = "Body"
	var fields := {}
	for row: Array in FIELDS:
		body.add_child(_os.label(row[1], 15, _os.TEXT))
		var f: LineEdit = _os.field(_text(_rows[on], row[0]) if on >= 0 else "", Callable(), 260)
		f.name = "Field_" + row[0]
		f.max_length = row[2]
		fields[row[0]] = f
		body.add_child(f)
	_os.dialog(self, {"title": "New Entry" if on < 0 else "Edit Entry", "body": body, "wide": 320, "right": true, "buttons": [["OK", func() -> void:
		var got := {}
		for key: String in fields:
			got[key] = String(fields[key].text).strip_edges()
		if got["name"] == "":
			return
		if on >= 0:
			_rows[on] = got
		else:
			_rows.append(got)
		_keep()
		_table.select(_rows.find(got))
		_show()], ["Cancel", Callable()]]})


func _delete() -> void:
	var on: int = _table.selected
	if on >= 0:
		_os.message("ask", "Address Book", "Delete %s?" % _text(_rows[on], "name"), [["Yes", func() -> void:
			_rows.remove_at(on)
			_keep()], ["No", Callable()]])


func _mail() -> void:
	if _table.selected >= 0:
		_os.open_program("mail", {"to": _text(_rows[_table.selected], "mail")})


func _send() -> void:
	var on: int = _table.selected
	if on >= 0:
		_os.ask_for(_tools["SendtoPhone"], "contact_send", {"name": _text(_rows[on], "name"), "number": _text(_rows[on], "number")}, true)


## The names on the phone: new numbers only, what was written here stays as it is.
func data_seen(data: Dictionary) -> void:
	if String(data.get("kind", "")) != "contacts" or not data.get("rows") is Array:
		return
	var known: Array = _rows.map(func(row: Dictionary) -> String: return _text(row, "number"))
	var fresh := 0
	for row: Variant in data["rows"]:
		if row is Array and row.size() == 2 and not known.has(str(row[0])) and _rows.size() < 200:
			_rows.append({"name": str(row[1]).left(24), "number": str(row[0]).left(16), "mail": "", "note": ""})
			known.append(str(row[0]))
			fresh += 1
	_keep()
	_os.note(true, "%d new from your phone" % fresh if fresh > 0 else "Nobody new on your phone")


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
		return [_os.word("new", _edit.bind(-1)), {"sep": true}, _os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]}]
