extends VBoxContainer
## HOOD 2000: WordInTheHOOD, the notepad. Plain notes of 8,000 letters in os_files.gd. What was typed and not saved waits
## until the game is closed, also when somebody makes you leave the chair. MIT License, Copyright (c) 2026 Rekington.
## Design 3.3.

const SIZES := [15, 18, 22]

static var _drafts := {}       # "<account>|<file id>" -> the text that was not saved

var file := ""                 # the note's id, "" while it has none
var _os
var _text: TextEdit
var _changed := false
var _want := ""                # the last words searched for


func setup(os, _id: String, args: Dictionary) -> void:
	_os = os
	_text = os.memo()
	_text.name = "Text"
	_text.add_theme_font_override(&"font", os.font("table"))
	_text.add_theme_color_override(&"font_color", os.TEXT)
	var paper: StyleBox = os.field_box(os.CONTENT).duplicate()
	for side: int in 4:
		paper.set_content_margin(side, 8)
	_text.add_theme_stylebox_override(&"normal", paper)
	_text.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	add_child(_text)
	_look()
	_load(String(args.get("file", "")))
	_text.text_changed.connect(_typed)
	_text.caret_changed.connect(os.write_status)


func fill_toolbar(box: HBoxContainer) -> void:
	for row: Array in [["New", _new], ["Open", _open], ["Save", _save], ["Find", _find]]:
		var b: Button = _os.tool_button("", row[0], row[1])
		b.name = row[0]
		box.add_child(b)


func refresh(_state: Dictionary) -> void:
	_name_it()


func open_args(args: Dictionary) -> void:
	if not args.has("file") or String(args["file"]) == file:
		return
	if can_close():
		_load(String(args["file"]))


func status_text() -> String:
	if _text == null:
		return ""
	return "Ln %d, Col %d    %d of %d letters    %s" % [_text.get_caret_line() + 1, _text.get_caret_column() + 1, _text.text.length(),
		_os.files.TEXT_MAX, "Not saved" if _changed else ("Saved" if file != "" else "New")]


func _key() -> String:
	var who: Variant = Engine.get_meta(_os.store.WHO_META) if Engine.has_meta(_os.store.WHO_META) else ""
	return "%s|%s" % [str(who), file]


func _load(id: String) -> void:
	file = id if _os.files.nodes.has(id) and _os.files.nodes[id]["kind"] == "note" else ""
	_text.text = String(_os.files.nodes[file]["text"]) if file != "" else ""
	_changed = false
	if _drafts.has(_key()) and not _others_have():
		_text.text = _drafts[_key()]
		_changed = true
	_text.clear_undo_history()
	_name_it()


## Another window already shows this note, or the new one that was not saved.
func _others_have() -> bool:
	return _os.model.of("word").any(func(id: String) -> bool:
		var page: Variant = _os.model.win(id).page
		return page != self and page.file == file)


func _name_it() -> void:
	_os.set_title(self, String(_os.files.nodes[file]["name"]) if _os.files.nodes.has(file) else "Untitled")
	_os.write_status()


func _typed() -> void:
	if _text.text.length() > _os.files.TEXT_MAX:
		var line := _text.get_caret_line()
		var column := _text.get_caret_column()
		_text.text = _text.text.left(_os.files.TEXT_MAX)
		_text.set_caret_line(mini(line, _text.get_line_count() - 1))
		_text.set_caret_column(column)
	_changed = true
	_drafts[_key()] = _text.text
	_os.write_status()


func _look() -> void:
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY if bool(_os.store.settings["note_wrap"]) else TextEdit.LINE_WRAPPING_NONE
	_text.add_theme_font_size_override(&"font_size", _os.fs(clampi(_os.store.settings["note_size"], 15, 22)))


func _set_look(key: String, value: Variant) -> void:
	_os.store.set_setting(key, value)
	_look()


# ------------------------------------------------------------------ files

func _new() -> void:
	if can_close():
		_load("")


func _open() -> void:
	_os.open_program("filefinder", {"folder": "d"})


## True when it is kept; a new note asks for its name first.
func _save(after := Callable()) -> void:
	if file == "" or not _os.files.nodes.has(file):
		_save_as(after)
		return
	_kept(_os.files.write(file, _text.text), after)


func _kept(why: String, after: Callable) -> void:
	if why != "":
		_os.message("error", "WordInTheHOOD", why)
		return
	_drafts.erase(_key())
	_changed = false
	_os.remember_file(file)
	_name_it()
	if after.is_valid():
		after.call()


func _save_as(after := Callable()) -> void:
	_os.ask_name(self, "Save As", String(_os.files.nodes[file]["name"]) if _os.files.nodes.has(file) else _os.files.free_name("Untitled", "d"),
		func(text: String, folder: String) -> String:
			var made: Array = _os.files.make("note", text, folder, {"text": _text.text})
			if made[1] == "":
				_drafts.erase(_key())
				file = made[0]
				_kept.call_deferred("", after)
			return made[1], true)


func can_close() -> bool:
	if not _changed:
		return true
	var id: String = _os.window_of(self).id
	var shut := func() -> void: _os.close_window(id, true)
	_os.dialog(self, {"title": "WordInTheHOOD", "kind": "ask", "text": "Keep the note?", "buttons": [
		["Yes", _save.bind(shut)], ["No", func() -> void:
			_drafts.erase(_key())
			shut.call()], ["Cancel", Callable()]]})
	return false


# ------------------------------------------------------------------ finding

func _find() -> void:
	_os.ask_name(self, "Find", _want, func(text: String) -> String:
		_want = text
		return "" if _next() else "Cannot find '%s'." % text.left(30), false, false)


func _next() -> bool:
	if _want == "":
		return false
	var from := Vector2i(_text.get_caret_column(), _text.get_caret_line())
	var at := _text.search(_want, 0, from.y, from.x)
	if at.x < 0:
		at = _text.search(_want, 0, 0, 0)
	if at.x < 0:
		return false
	_text.select(at.y, at.x, at.y, at.x + _want.length())
	_text.center_viewport_to_caret()
	return true


func menus() -> Array:
	var edit := func(code: Key) -> void:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = true
		event.ctrl_pressed = true
		_os.focus(_text)
		_os.fields.edit_key(_text, _os, event)
	return [{"title": "File", "items": func() -> Array:
			return [_os.word("new", _new), _os.word("open", _open), _os.word("save", _save), _os.word("save_as", _save_as), {"sep": true},
				_os.word("print", func() -> void: _os.print_text(self, String(_os.files.nodes[file]["name"]) if _os.files.nodes.has(file) else "Untitled", _text.text), {"enabled": _os.can_print() and _text.text.strip_edges() != ""}),
				{"id": "mail", "text": "Send by Mail...", "enabled": _os.can_open("mail") and _text.text.strip_edges() != "", "do": func() -> void:
					_os.open_program("mail", {"text": _text.text, "subj": String(_os.files.nodes[file]["name"]) if _os.files.nodes.has(file) else ""})},
				_os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]},
		{"title": "Edit", "items": func() -> Array:
			return [_os.word("undo", edit.bind(KEY_Z)), {"sep": true}, _os.word("cut", edit.bind(KEY_X), {"enabled": _text.has_selection()}),
				_os.word("copy", edit.bind(KEY_C), {"enabled": _text.has_selection()}), _os.word("paste", edit.bind(KEY_V)), {"sep": true},
				_os.word("select_all", edit.bind(KEY_A)), _os.word("find", _find), {"id": "next", "text": "Find Next", "do": _next, "enabled": _want != ""},
				_os.word("time_date", func() -> void: _text.insert_text_at_caret(_cdate().now("Day %d, %s" % [GameState.day, GameState.clock_string()])))]},
		{"title": "Format", "items": func() -> Array:
			return [_os.word("word_wrap", func() -> void: _set_look("note_wrap", not _os.store.settings["note_wrap"]), {"check": _os.store.settings["note_wrap"]}),
				_os.word("font_size", Callable(), {"sub": SIZES.map(func(n: int) -> Dictionary:
					return {"id": "size_%d" % n, "text": str(n), "radio": _os.store.settings["note_size"] == n, "do": _set_look.bind("note_size", n)})})]}]


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
