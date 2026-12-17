extends VBoxContainer
## J56: the table of our computer programs (views/computer_os.gd): a header and scrolling rows of 32, five columns at
## most, numbers to the right. New rows change the labels in place, so the scroll and the picked row stay while the
## server's numbers come in. Copyright (c) 2026 Rekington.

signal picked(index: int)

const ROW := 32
const HEAD := 30
const BAR_ROOM := 14   # beside the header, for the scroll bar under it

var selected := -1
var _os
var _cols: Array = []      # [{title, wide, right}]
var _can_pick := false
var _list: VBoxContainer
var _empty: Label
var _rows: Array = []      # [{button, labels}]


func setup(os, cols: Array, can_pick: bool, empty_text: String) -> void:
	_os = os
	_cols = cols
	_can_pick = can_pick
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", 0)
	var head := PanelContainer.new()
	head.name = "Head"
	head.custom_minimum_size = Vector2(0, HEAD)
	head.add_theme_stylebox_override(&"panel", _os.flat(_os.PANEL.darkened(0.12)))
	add_child(head)
	var line := _line(head)
	for col: Dictionary in _cols:
		line.add_child(_cell(String(col["title"]), col, "main"))
	_empty = _os.label(empty_text, 17, _os.TEXT_OFF)
	_empty.name = "Empty"
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.custom_minimum_size = Vector2(0, 80)
	_empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_empty)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.follow_focus = true
	add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "Rows"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 0)
	scroll.add_child(_list)


func row_count() -> int:
	return _rows.size()


func row_button(index: int) -> Button:
	return (_rows[index] as Dictionary)["button"] if index >= 0 and index < _rows.size() else null


## rows: one Array of cell texts per row.
func set_rows(rows: Array) -> void:
	while _rows.size() > rows.size():
		var gone: Dictionary = _rows.pop_back()
		(gone["button"] as Button).queue_free()
	while _rows.size() < rows.size():
		_add_row(_rows.size())
	for i: int in rows.size():
		var labels: Array = (_rows[i] as Dictionary)["labels"]
		for c: int in labels.size():
			(labels[c] as Label).text = String((rows[i] as Array)[c])
	if selected >= rows.size():
		selected = -1
	_empty.visible = rows.is_empty()
	_paint()


func select(index: int) -> void:
	selected = index if index >= 0 and index < _rows.size() else -1
	_paint()


func _add_row(index: int) -> void:
	var b := Button.new()
	b.name = "Row%d" % index
	b.custom_minimum_size = Vector2(0, ROW)
	b.disabled = not _can_pick
	b.focus_mode = Control.FOCUS_ALL if _can_pick else Control.FOCUS_NONE
	if _can_pick:
		b.pressed.connect(func() -> void:
			select(index)
			picked.emit(index))
	else:
		b.mouse_filter = Control.MOUSE_FILTER_PASS   # the wheel still scrolls the list
	_list.add_child(b)
	var line := _line(b)
	var labels: Array = []
	for col: Dictionary in _cols:
		var cell := _cell("", col, "table")
		line.add_child(cell)
		labels.append(cell)
	_rows.append({"button": b, "labels": labels})


func _line(parent: Control) -> HBoxContainer:
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override(&"margin_left", 8)
	pad.add_theme_constant_override(&"margin_right", 8 + (BAR_ROOM if parent is PanelContainer else 0))
	parent.add_child(pad)
	pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override(&"separation", 8)
	pad.add_child(line)
	return line


func _cell(text: String, col: Dictionary, which_font: String) -> Label:
	var cell: Label = _os.label(text, 15, _os.TEXT)
	cell.add_theme_font_override(&"font", _os.font(which_font))
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cell.size_flags_stretch_ratio = float(col["wide"])
	cell.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.clip_text = true
	cell.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if bool(col.get("right", false)):
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return cell


func _paint() -> void:
	for i: int in _rows.size():
		var b: Button = (_rows[i] as Dictionary)["button"]
		var face: Color = _os.look["accent"] if i == selected else (_os.CONTENT if i % 2 == 0 else _os.CONTENT_ALT)
		var box: StyleBoxFlat = _os.flat(face)
		var lit: StyleBoxFlat = _os.flat(face.lightened(0.25))
		b.add_theme_stylebox_override(&"normal", box)
		b.add_theme_stylebox_override(&"disabled", box)
		b.add_theme_stylebox_override(&"hover", lit)
		b.add_theme_stylebox_override(&"pressed", lit)
