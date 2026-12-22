extends VBoxContainer
## HOOD 2000: the gang's programs on a computer that its owner joined to it: the Crew Board (notes for everybody), the Crew
## Roster (the phone's list, and the linked computers) and Crew Output (what their machines make, where the owner lets the
## gang see it). The Crew Shelf is shared_files.gd. Server: modules/gang_terminal.gd, which sends nothing of it to anybody
## outside the gang. MIT License, Copyright (c) 2026 Rekington. Design 14.

var _os
var _id := ""                  # the program, and the ask that fills it
var _got := {}
var _table
var _more
var _note: Label
var _tools := {}
var _tab := "people"


func setup(os, id: String) -> void:
	_os = os
	_id = id
	add_theme_constant_override(&"separation", 8)
	match id:
		"crew_board":
			_table = os.table([{"title": "When", "wide": 0.9}, {"title": "By", "wide": 0.8}, {"title": "Note", "wide": 2.0}], true, "An empty board")
			_table.picked.connect(func(_i: int) -> void: _paint())
			add_child(_table)
			_note = os.label("", 16, os.TEXT)
			_note.name = "Note"
			_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_note.custom_minimum_size = Vector2(200, os.fs(16) * 4.0)
			var g: Control = os.group("The picked note")
			g.add_child(_note)
			add_child(g)
		"crew_roster":
			add_child(os.tabs([["people", "Members"], ["pcs", "Terminals"]], "people", func(tab: String) -> void:
				_tab = tab
				_paint()))
			_table = os.table([{"title": "Name", "wide": 1.2}, {"title": "Rank", "wide": 1.0}, {"title": "", "wide": 0.6}], false, "Asking")
			add_child(_table)
			_more = os.table([{"title": "Computer", "wide": 1.2}, {"title": "Belongs to", "wide": 1.2}], true, "No linked computers")
			_more.name = "Terminals"
			_more.picked.connect(func(_i: int) -> void: _paint())
			add_child(_more)
		_:
			_table = os.table([{"title": "Computer", "wide": 1.3}, {"title": "Machines", "wide": 0.9}, {"title": "In the trays", "wide": 0.9, "right": true},
				{"title": "An hour", "wide": 0.9, "right": true}], false, "Nobody shares their machines yet")
			add_child(_table)
	os.ask.call_deferred(id)


func fill_toolbar(box: HBoxContainer) -> void:
	var rows: Array = {"crew_board": [["Write", _write], ["Take Down", _take_down]], "crew_roster": [["End Link", _end_link]]}.get(_id, [])
	for row: Array in rows + [["Refresh", func() -> void: _os.ask(_id)]]:
		var b: Button = _os.tool_button("", row[0], row[1])
		b.name = String(row[0]).replace(" ", "")
		_tools[b.name] = b
		box.add_child(b)
	_paint()


func refresh(_state: Dictionary) -> void:
	pass


func _rows(key := "rows") -> Array:
	return _got.get(key, []) if _got.get(key) is Array else []


func status_text() -> String:
	if _got.is_empty():
		return "Asking"
	match _id:
		"crew_board":
			return "%d of 20 notes" % _rows().size()
		"crew_roster":
			var on := _rows("members").filter(func(m: Dictionary) -> bool: return bool(m.get("on", false))).size()
			return "%s: %d members, %d in the city, %d terminals" % [str(_got.get("name", "")), _rows("members").size(), on, _rows("terminals").size()]
	var sum := 0.0
	for row: Dictionary in _rows():
		sum += float(row.get("per_hour", 0.0))
	return "All together %s an hour" % GameState.format_money(floori(sum))


func data_seen(d: Dictionary) -> void:
	if str(d.get("kind", "")) != _id:
		return
	_got = d
	match _id:
		"crew_board":
			_table.set_rows(_rows().map(func(row: Dictionary) -> Array: return [str(row.get("t", "")), str(row.get("by", "")), str(row.get("text", ""))]))
		"crew_roster":
			_table.set_rows(_rows("members").map(func(m: Dictionary) -> Array: return [str(m.get("name", "")), str(m.get("rank", "")), "Here" if bool(m.get("on", false)) else ""]))
			_more.set_rows(_rows("terminals").map(func(t: Dictionary) -> Array: return [str(t.get("name", "")), str(t.get("by", ""))]))
		_:
			_table.set_rows(_rows().map(func(row: Dictionary) -> Array:
				return [str(row.get("name", "")), "%d of %d run" % [int(row.get("running", 0)), int(row.get("machines", 0))],
					GameState.format_money(floori(float(row.get("tray", 0.0)))), GameState.format_money(floori(float(row.get("per_hour", 0.0))))]))
	_paint()


func _at(table: Variant, key: String) -> Dictionary:
	var rows := _rows(key)
	return rows[table.selected] if table.selected >= 0 and table.selected < rows.size() else {}


func _paint() -> void:
	match _id:
		"crew_board":
			var row := _at(_table, "rows")
			_note.text = str(row.get("text", "Pick a note to read all of it."))
			if not _tools.is_empty():
				_tools["Write"].disabled = not bool(_got.get("may", false))
				_tools["TakeDown"].disabled = not bool(row.get("del", false))
		"crew_roster":
			_table.visible = _tab == "people"
			_more.visible = _tab == "pcs"
			if not _tools.is_empty():
				var t := _at(_more, "terminals")
				_tools["EndLink"].disabled = _tab != "pcs" or t.is_empty() or not (bool(_got.get("may", false)) or bool(t.get("mine", false)))
	_os.write_status()


func _write() -> void:
	_os.ask_name(self, "New Note", "", func(text: String) -> String:
		if text == "":
			return "Write something first"
		_os.ask_for(_tools["Write"], "crew_post", {"text": text}, true)
		return "", false, false)
	if _os.box_up() != null:
		(_os.box_up().find_child("NameField", true, false) as LineEdit).max_length = int(_got.get("most", 160))


func _take_down() -> void:
	_os.ask_for(_tools["TakeDown"], "crew_unpost", {"id": int(_at(_table, "rows").get("id", 0))}, true)


func _end_link() -> void:
	var t := _at(_more, "terminals")
	_os.dialog(self, {"title": "End Link", "kind": "ask", "text": "'%s' leaves the gang's terminals. End it?" % str(t.get("name", "")), "buttons": [["Yes", func() -> void:
		_os.ask_for(_tools["EndLink"], "crew_unlink", {"at": str(t.get("at", ""))}, true)], ["No", Callable()]]})


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
		return [_os.word("refresh", func() -> void: _os.ask(_id)), _os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]}]
