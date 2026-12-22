extends VBoxContainer
## HOOD 2000: the Document Viewer: reads the papers the city sent (receipts, statements, contracts, letters: the server
## keeps them, modules/computer_files.gd). To look at only. MIT License, Copyright (c) 2026 Rekington. Design 3.12.

const SLIP := 34               # letters on a line of a receipt, as modules/computer_files.gd writes it

var file := ""
var _os
var _words: Label
var _sheet: PanelContainer
var _got := {}                 # {text, by} of the paper shown


func setup(os, _id: String, args: Dictionary) -> void:
	_os = os
	var desk := PanelContainer.new()
	desk.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desk.add_theme_stylebox_override(&"panel", os.field_box(os.SHADE))
	add_child(desk)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	desk.add_child(scroll)
	_sheet = PanelContainer.new()
	_sheet.name = "Sheet"
	_sheet.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("f8f3e4")
	paper.set_content_margin_all(16)
	paper.shadow_color = Color(0, 0, 0, 0.35)
	paper.shadow_size = 1
	paper.shadow_offset = Vector2(3, 3)
	_sheet.add_theme_stylebox_override(&"panel", paper)
	scroll.add_child(_sheet)
	_words = os.label("", 15, os.TEXT)
	_words.name = "Words"
	_words.add_theme_font_override(&"font", os.font("table"))
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sheet.add_child(_words)
	file = String(args.get("file", ""))
	_ask()


func fill_toolbar(box: HBoxContainer) -> void:
	var b: Button = _os.tool_button("", "Copy to My Documents", _copy)
	b.name = "Copy"
	box.add_child(b)


func refresh(_state: Dictionary) -> void:
	_os.set_title(self, String(_os.files.get_node(file).get("name", "")))


func open_args(args: Dictionary) -> void:
	file = String(args.get("file", file))
	refresh({})
	_ask()


func _ask() -> void:
	_got = {}
	_write()
	if _os.files.papers.has(file):
		_os.ask.call_deferred("paper", {"id": file.trim_prefix("r:")})


func data_seen(data: Dictionary) -> void:
	if String(data.get("kind", "")) == "paper" and "r:" + str(data.get("id", "")) == file:
		_got = {"text": str(data.get("text", "")), "by": str(data.get("by", ""))}
		_write()


func _write() -> void:
	var kind := String(_os.files.get_node(file).get("kind", ""))
	var wide: float = _os.font("table").get_string_size("-".repeat(SLIP), HORIZONTAL_ALIGNMENT_LEFT, -1, _os.fs(15)).x + 36.0
	_sheet.custom_minimum_size.x = wide if kind == "receipt" else wide + 40.0
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if not _os.files.papers.has(file):
		_words.text = "Open a paper in My Documents, Received."
	else:
		_words.text = String(_got.get("text", "Opening..."))
	_os.write_status()


func status_text() -> String:
	var row: Dictionary = _os.files.get_node(file)
	if row.is_empty():
		return ""
	var by := String(_got.get("by", ""))
	return "%s, %s%s" % [_os.files.KINDS[row["kind"]], _cdate().stamp(int(row["day"]), String(row["time"]), "day %d, %s" % [row["day"], row["time"]]), "    Made by " + by if by != "" else ""]


## As a note of one's own: that one can be changed, so it proves nothing.
func _copy() -> void:
	if _got.is_empty():
		return
	var made: Array = _os.files.make("note", _os.files.free_name(_os.desktop.plain_name(String(_os.files.get_node(file)["name"])), "d"), "d", {"text": _got["text"]})
	if made[1] != "":
		_os.message("error", "Document Viewer", made[1])
	else:
		_os.note(true, "A copy lies in My Documents")


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
		return [{"id": "received", "text": "Received", "icon": "folder", "do": func() -> void: _os.open_program("filefinder", {"folder": "received"})},
			{"id": "copy", "text": "Copy to My Documents", "do": _copy, "enabled": not _got.is_empty()},
			_os.word("print", func() -> void: _os.print_text(self, String(_os.files.get_node(file).get("name", "")), str(_got.get("text", ""))), {"enabled": _os.can_print() and not _got.is_empty()}), {"sep": true},
			_os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]}]


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
