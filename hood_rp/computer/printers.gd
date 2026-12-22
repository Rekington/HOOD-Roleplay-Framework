extends VBoxContainer
## HOOD 2000: the Printer Manager: the Desk Printers this computer reaches and what waits for them. Sheets are fetched at
## the printer. The server sends it all (modules/print_jobs.gd). MIT License, Copyright (c) 2026 Rekington. Design 3.14.

var _os
var _tab := "jobs"
var _table
var _cancel: Button
var _test: Button


func setup(os, _id: String) -> void:
	_os = os
	_show(_tab)


func fill_toolbar(box: HBoxContainer) -> void:
	box.add_child(_os.tabs([["jobs", "Print Jobs"], ["printers", "Printers"]], _tab, _show))
	_cancel = _os.tool_button("", "Cancel Job", _stop)
	_cancel.name = "CancelJob"
	box.add_child(_cancel)
	_test = _os.tool_button("", "Test Page", func() -> void:
		_os.ask_for(_test, "print", {"to": _row().get("nid", ""), "title": "Test page", "text": "HOOD 2000\n\nThis is a test page. If you can read it, the printer works.",
			"copies": 1, "draft": true}, true))
	_test.name = "TestPage"
	box.add_child(_test)
	_paint()


func _rows() -> Array:
	var mine: Variant = _os.state.get("print")
	return mine[_tab] if mine is Dictionary and mine.get(_tab) is Array else []


func _row() -> Dictionary:
	var i: int = _table.selected
	return _rows()[i] if i >= 0 and i < _rows().size() else {}


func _show(tab: String) -> void:
	_tab = tab
	for old: Node in get_children():
		remove_child(old)
		old.queue_free()
	var heads: Array = [{"title": "Document", "wide": 1.6}, {"title": "Printer", "wide": 1.0}, {"title": "Sheets", "wide": 0.6}, {"title": "State", "wide": 0.8}]
	if tab == "printers":
		heads = [{"title": "Printer", "wide": 1.4}, {"title": "State", "wide": 1.0}, {"title": "Paper", "wide": 0.6, "right": true}, {"title": "Ink", "wide": 0.6, "right": true}, {"title": "Tray", "wide": 0.6, "right": true}]
	_table = _os.table(heads, true,
		"Nothing is printing" if tab == "jobs" else "No Desk Printer on this network. Join one to it with a Network Cable, or let a Print Server share one")
	_table.picked.connect(func(_i: int) -> void: _paint())
	add_child(_table)
	refresh({})


func refresh(_state: Dictionary) -> void:
	_table.set_rows(_rows().map(func(r: Dictionary) -> Array:
		if _tab == "jobs":
			return [str(r["title"]) + (" (%s)" % str(r["who"]) if str(r.get("who", "")) != "" else ""), str(r["to"]), "%d of %d" % [int(r["done"]), int(r["of"])], str(r["state"])]
		return [str(r["name"]) + (", by " + str(r["via"]) if str(r.get("via", "")) != "" else ""), str(r["state"]), str(int(r["paper"])), str(int(r["ink"])), str(int(r["tray"]))]))
	_paint()


func _paint() -> void:
	if _cancel == null:
		return
	_cancel.disabled = _tab != "jobs" or not bool(_row().get("mine", false))
	_test.disabled = _tab != "printers" or _row().is_empty()
	_os.write_status()


func status_text() -> String:
	var mine: Variant = _os.state.get("print")
	var waiting := 0
	for r: Dictionary in mine["printers"] if mine is Dictionary else []:
		waiting += int(r["tray"])
	return "" if waiting == 0 else "%d sheet%s in the tray" % [waiting, " waits" if waiting == 1 else "s wait"]


func _stop() -> void:
	_os.ask_for(_cancel, "print_cancel", {"id": int(_row().get("id", -1))}, true)


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
			return [_os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]},
		{"title": "View", "items": func() -> Array:
			return [_os.word("refresh", func() -> void: _os.ask("ping"))]}]
