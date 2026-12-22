extends HBoxContainer
## HOOD 2000: a folder that others read and write too: the Shared folder of this computer (and of the owner's others that
## are joined to it), and the Crew Shelf of a gang. Short texts that the server keeps (modules/machines.gd, modules/
## gang_terminal.gd). A Guest only sees a Drop Box: one note in, nothing out. MIT License, Copyright (c) 2026 Rekington.
## Design 4.8 and 14.

var _os
var _ask := "shared_"          # what its asks begin with
var _rows: Array = []          # those of the picked place
var _all: Array = []
var _places: Array = []        # [{at, name, put}] when there is more than one
var _place := ""               # the picked one, "" for everywhere
var _left: VBoxContainer
var _down: Label               # the File Servers that do not answer
var _rights_button: Button     # the owner's: what others may do in this computer's folder
var _list := {}                # the server's last list
var _table
var _text: TextEdit
var _tools := {}
var _at := ""                  # the open file: the computer it lies on, and its name
var _name := ""
var _changed := false
var _first := {}               # the file to open when the list is here


func setup(os, id: String, args: Dictionary) -> void:
	_os = os
	_ask = "crew_" if id == "crew_shelf" else "shared_"
	add_theme_constant_override(&"separation", 8)
	_table = os.table([{"title": "Name", "wide": 1.2}, {"title": "By", "wide": 1.0}], true, "Nothing here yet")
	_left = VBoxContainer.new()
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left.size_flags_stretch_ratio = 0.8
	_left.add_theme_constant_override(&"separation", 6)
	_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_table.picked.connect(func(i: int) -> void:
		if _changed:
			_sure(_open.bind(i))
		else:
			_open(i))
	_left.add_child(_table)
	_down = os.label("", 15, os.TEXT)
	_down.name = "Down"
	_down.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_down.custom_minimum_size.x = 120
	_down.visible = false
	_left.add_child(_down)
	_rights_button = os.button("Rights", _set_rights, Vector2(90, 30))
	_rights_button.name = "Rights"
	_rights_button.visible = false
	_rights_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_left.add_child(_rights_button)
	add_child(_left)
	_text = os.memo()
	_text.name = "Text"
	_text.add_theme_font_override(&"font", os.font("table"))
	_text.text_changed.connect(func() -> void:   # comes a frame after a text that was set here
		if not _changed and _text.editable and _text.has_focus():
			_changed = true
			_paint())
	add_child(_text)
	_first = args
	os.ask.call_deferred(_ask + "list")


## A file that FileFinder opened here.
func open_args(args: Dictionary) -> void:
	_first = args
	_show_first()


func _show_first() -> void:
	if not _first.is_empty() and _place != "" and str(_first.get("at", "")) != _place:
		_pick_place("")
	for i: int in (_rows.size() if not _first.is_empty() else 0):
		if str(_rows[i].get("name", "")) == str(_first["name"]) and (str(_first.get("at", "")) == "" or str(_rows[i].get("at", "")) == str(_first["at"])):
			_first = {}
			_table.select(i)
			if _changed:
				_sure(_open.bind(i))
			else:
				_open(i)
			return


func fill_toolbar(box: HBoxContainer) -> void:
	for row: Array in [["New", _new], ["Save", _save], ["Delete", _delete], ["Copy to My Documents", _copy], ["Empty", _wipe]]:
		var b: Button = _os.tool_button("", row[0], row[1])
		b.name = String(row[0]).replace(" ", "")
		_tools[b.name] = b
		box.add_child(b)
	_paint()


func refresh(_state: Dictionary) -> void:
	pass


func status_text() -> String:
	if _list.is_empty():
		return "Asking"
	if bool(_list.get("drop", false)):
		return "Drop Box: only the owner reads what you leave"
	var open := "    " + _name if _name != "" else ""
	if _changed:
		open = "    %s, not saved" % (_name if _name != "" else "New")
	if _places.size() > 1:
		return "%d file%s" % [_rows.size(), "" if _rows.size() == 1 else "s"] + open
	return "%d of %d files" % [_rows.size(), int(_list.get("most", 12))] + open


func data_seen(d: Dictionary) -> void:
	var kind := str(d.get("kind", ""))
	if kind == _ask + "list":
		_list = d.duplicate()
		_all = (d["rows"] as Array).filter(func(row: Variant) -> bool: return row is Dictionary) if d.get("rows") is Array else []
		_places = (d["places"] as Array).filter(func(row: Variant) -> bool: return row is Dictionary and row.has("at")) if d.get("places") is Array else []
		_fill()
		_table.visible = not bool(d.get("drop", false))
		var silent: Array = (d["down"] as Array).filter(func(row: Variant) -> bool: return row is Dictionary).slice(0, 2) if d.get("down") is Array else []
		_down.text = "\n".join(PackedStringArray(silent.map(func(row: Dictionary) -> String: return "%s does not answer. %s" % [str(row.get("name", "")), str(row.get("why", ""))])))
		_down.visible = _down.text != ""
		_rights_button.visible = d.get("rights") is Dictionary
		_paint()
		_show_first()
	elif kind == _ask + "get" and str(d.get("at", "")) == _at and str(d.get("name", "")) == _name and not _changed:
		_text.text = str(d.get("text", ""))
		_text.clear_undo_history()
		_paint()


## The list of places over the files, only when there is more than one.
func _fill() -> void:
	var old := _left.get_node_or_null(^"Place")
	if old != null:
		_left.remove_child(old)
		old.queue_free()
	if not _places.any(func(row: Dictionary) -> bool: return str(row["at"]) == _place):
		_place = ""
	if _places.size() > 1 and not bool(_list.get("drop", false)):
		var pick: Button = _os.drop([["", "Everywhere"]] + _places.map(func(row: Dictionary) -> Array: return [str(row["at"]), str(row.get("name", ""))]), _place, func(at: String) -> void:
			if _changed:
				_sure(_pick_place.bind(at))
			else:
				_pick_place(at), 150)
		pick.name = "Place"
		_left.add_child(pick)
		_left.move_child(pick, 0)
	_rows = _all.filter(func(row: Dictionary) -> bool: return _place == "" or str(row.get("at", "")) == _place)
	_table.set_rows(_rows.map(func(row: Dictionary) -> Array:
		return [str(row.get("name", "")) + (" (%s)" % str(row["on"]) if _place == "" and str(row.get("on", "")) != "" else ""), str(row.get("by", ""))]))
	_table.select(_where())


func _pick_place(at: String) -> void:
	_place = at
	_fill()
	if _where() < 0:
		_blank()


## May they write at this place? A folder of a File Server says it for itself.
func _may_put(at: String) -> bool:
	for row: Dictionary in _places:
		if str(row["at"]) == at and row.has("put"):
			return bool(row["put"])
	return bool(_list.get("put", false))


func _where() -> int:
	for i: int in _rows.size():
		if str(_rows[i].get("name", "")) == _name and str(_rows[i].get("at", "")) == _at and _name != "":
			return i
	return -1


func _paint() -> void:
	if _tools.is_empty():
		return
	var put := _may_put(_at if _at != "" else _place)
	var on := _where()
	_text.editable = put
	_tools["New"].disabled = not _may_put(_place)
	_tools["Save"].disabled = not put or not _changed
	_tools["Delete"].disabled = on < 0 or not bool(_rows[on].get("del", false))
	_tools["CopytoMyDocuments"].disabled = on < 0 or _text.text == ""
	_tools["Empty"].visible = bool(_list.get("wipe", false))
	_tools["Empty"].disabled = _rows.is_empty()
	_os.write_status()


func _open(i: int) -> void:
	_changed = false
	_at = str(_rows[i].get("at", ""))
	_name = str(_rows[i].get("name", ""))
	_text.text = ""
	_os.ask(_ask + "get", {"at": _at, "name": _name})
	_paint()


func _new() -> void:
	if _changed:
		_sure(_blank)
	else:
		_blank()


func _blank() -> void:
	_changed = false
	_at = _place   # a new one goes where they look
	_name = ""
	_text.text = ""
	_table.select(-1)
	_paint()
	_os.focus(_text)


func _sure(then: Callable) -> void:
	_os.dialog(self, {"title": "Not saved", "kind": "ask", "text": "What you typed is not saved. Leave it?", "buttons": [["Yes", then], ["No", func() -> void:
		_table.select(_where())]]})


func _save() -> void:
	var most := int(_list.get("long", 4096))
	if _text.text.length() > most:
		_os.message("error", "Save", "It is too long. %d letters fit." % most)
	elif _name != "" or bool(_list.get("drop", false)):
		_send(_name)
	else:
		_os.ask_name(self, "Save As", "", func(text: String) -> String:
			if text.length() < 3 or text.length() > 20:
				return "A file's name has 3 to 20 letters or digits"
			_send(text)
			return "")


func _send(name_of: String) -> void:
	_name = name_of
	_os.ask_for(_tools["Save"], _ask + "put", {"at": _at, "name": name_of, "text": _text.text}, true)


func answered(ok: bool, op: String) -> void:
	if op == _ask + "put":
		_changed = not ok
		if ok and bool(_list.get("drop", false)):
			_blank()
		elif ok and _at == "":   # a new one: it lies on this computer
			for row: Dictionary in _rows:
				if str(row.get("name", "")) == _name and str(row.get("on", "")) == "":
					_at = str(row.get("at", ""))
		elif not ok and _where() < 0:
			_name = ""
	elif op == _ask + "del" and ok:
		_blank()
	_table.select(_where())
	_paint()


func _delete() -> void:
	_os.dialog(self, {"title": "Delete", "kind": "ask", "text": "Delete '%s' for everybody?" % _name, "buttons": [["Yes", func() -> void:
		_os.ask_for(_tools["Delete"], _ask + "del", {"at": _at, "name": _name}, true)], ["No", Callable()]]})


func _wipe() -> void:
	_os.dialog(self, {"title": "Empty the folder", "kind": "ask", "text": "Delete every file in this computer's Shared folder?", "buttons": [["Yes", func() -> void:
		_os.ask_for(_tools["Empty"], _ask + "wipe", {}, true)], ["No", Callable()]]})


## What users, the gang and one user may do in the Shared Folder of this computer. The boxes are Server Manager's (servers.gd).
func _set_rights() -> void:
	var now: Dictionary = _list["rights"]
	var page = load((get_script() as Script).resource_path.get_base_dir().path_join("servers.gd"))
	var held: Dictionary = (now["users"] as Dictionary).duplicate() if now.get("users") is Dictionary else {}
	var may := {"user": str(int(now.get("user", 2))), "crew": str(int(now.get("crew", 2)))}
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 6)
	for pair: Array in [["user", "Users may:"], ["crew", "The gang may:"]]:
		var key := String(pair[0])
		var pick: Button = _os.drop(page.MAY, may[key], func(id: String) -> void: may[key] = id, 190)
		pick.name = "May_" + key
		page.line_in(_os, body, pair[1], pick)
	page.one_user(_os, body, _list["names"] if _list.get("names") is Array else [], held)
	_os.dialog(self, {"title": "Shared Folder of this computer", "body": body, "wide": 360, "right": true, "buttons": [["OK", func() -> void:
		_os.ask_for(_rights_button, "shared_rights", {"user": int(may["user"]), "crew": int(may["crew"]), "users": held}, true)], ["Cancel", Callable()]]})


func _copy() -> void:
	var made: Array = _os.files.make("note", _os.files.free_name(_name, "d"), "d", {"text": _text.text})
	_os.note(made[1] == "", "A copy lies in My Documents" if made[1] == "" else made[1])


func can_close() -> bool:
	if not _changed or _text.text == "":
		return true
	var id: String = _os.window_of(self).id
	_os.dialog(self, {"title": "Not saved", "kind": "ask", "text": "What you typed is not saved. Close it?",
		"buttons": [["Yes", func() -> void: _os.close_window(id, true)], ["No", Callable()]]})
	return false


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
		return [_os.word("new", _new, {"enabled": _may_put(_place)}), _os.word("save", _save, {"enabled": _changed}),
			{"id": "copy", "text": "Copy to My Documents", "do": _copy, "enabled": _where() >= 0}, {"sep": true},
			_os.word("refresh", func() -> void: _os.ask(_ask + "list")), _os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]}]
