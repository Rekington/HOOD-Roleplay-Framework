extends VBoxContainer
## J56: the table of our computer programs (views/computer_os.gd): a header and scrolling rows of 32 (24 in HOOD 2000,
## whose kit gives the sizes), five columns at
## most, numbers to the right. A press on a head sorts by it: up, down, and as the server gave it. New rows change the
## labels in place, so the scroll, the order and the picked row stay while the server's numbers come in. Indexes
## (selected, picked, row_button) always count the rows as they were given, whatever the order on the screen.
## MIT License, Copyright (c) 2026 Rekington.

signal picked(index: int)

const ROW := 32
const HEAD := 30
const BAR_ROOM := 16   # beside the header, for the scroll bar under it

## A column's head, with the small arrow of the order it gives.
class Head extends Button:
	var way := 0

	func _draw() -> void:
		if way == 0:
			return
		var at := Vector2(size.x - 9.0, floorf(size.y * 0.5) - 2.0)
		for i: int in 4:
			var y := float(i) if way > 0 else 3.0 - float(i)
			draw_rect(Rect2(at.x - i, at.y + y, 1.0 + i * 2.0, 1.0), Color("151515"))


var selected := -1
var _os
var _cols: Array = []      # [{title, wide, right, fixed: never sorts}]
var _can_pick := false
var _list: VBoxContainer
var _empty: Label
var _rows: Array = []      # [{button, labels}]
var _heads: Array = []     # Head or null, per column
var _by := -1              # the column it is sorted by, -1 as given
var _way := 1
var _new := false          # in HOOD 2000: its sizes, its picked row, nothing under the mouse


## Other words for a table without rows.
func set_empty(text: String) -> void:
	_empty.text = text


func setup(os, cols: Array, can_pick: bool, empty_text: String) -> void:
	_os = os
	_cols = cols
	_can_pick = can_pick
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", 0)
	var head := PanelContainer.new()
	head.name = "Head"
	_new = _os.has_method(&"m")
	head.custom_minimum_size = Vector2(0, _os.m("head") if _new else float(HEAD))
	head.add_theme_stylebox_override(&"panel", _os.flat(_os.PANEL if _new else _os.PANEL.darkened(0.12)))
	add_child(head)
	var line := _line(head)
	for i: int in _cols.size():
		var col: Dictionary = _cols[i]
		var plain: bool = bool(col.get("fixed", false)) or String(col["title"]) == ""
		_heads.append(null if plain else _head(i, col))
		line.add_child(_cell(String(col["title"]), col, "main") if plain else _heads[i])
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
		_list.remove_child(gone["button"])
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
	_sort()


func select(index: int) -> void:
	selected = index if index >= 0 and index < _rows.size() else -1
	_paint()


func _head(index: int, col: Dictionary) -> Button:
	var b := Head.new()
	b.name = "Sort%d" % index
	b.text = String(col["title"])
	b.clip_text = true
	b.alignment = HORIZONTAL_ALIGNMENT_RIGHT if bool(col.get("right", false)) else HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_stretch_ratio = float(col["wide"])
	b.add_theme_font_size_override(&"font_size", _os.fs(15) if _new else 15)
	b.set_meta(PadNav.LAST_META, true)
	for row: Array in [[&"normal", _os.PANEL, false], [&"hover", _os.PANEL if _new else _os.PANEL.lightened(0.45), false], [&"pressed", _os.PANEL, true]]:
		var box: StyleBoxTexture = _os.thin(row[1], row[2]).duplicate()
		box.content_margin_left = 0   # its words stand over those of the rows
		box.content_margin_right = 0
		box.expand_margin_left = 4
		box.expand_margin_right = 4
		b.add_theme_stylebox_override(row[0], box)
	b.pressed.connect(sort_by.bind(index))
	return b


## A press on a head: up, then down, then as it was given.
func sort_by(col: int) -> void:
	if _by != col:
		_by = col
		_way = 1
	elif _way > 0:
		_way = -1
	else:
		_by = -1
	_sort()


## The rows as they stand on the screen: their given indexes from the top.
func order() -> Array:
	var out: Array = []
	for node: Node in _list.get_children():
		for i: int in _rows.size():
			if (_rows[i] as Dictionary)["button"] == node:
				out.append(i)
	return out


func _sort() -> void:
	for i: int in _heads.size():
		if _heads[i] != null:
			(_heads[i] as Head).way = _way if i == _by else 0
			(_heads[i] as Head).queue_redraw()
	var at: Array = range(_rows.size())
	if _by >= 0:
		var keys: Array = []
		for row: Dictionary in _rows:
			keys.append(((row["labels"] as Array)[_by] as Label).text)
		at.sort_custom(func(a: int, b: int) -> bool:
			var side := compare(String(keys[a]), String(keys[b])) * _way
			return a < b if side == 0 else side < 0)
	for i: int in at.size():
		_list.move_child((_rows[int(at[i])] as Dictionary)["button"], i)
	_paint()


## Two cells: numbers by what they are worth ("$1,200" over "$90", "1.5 of 40" over "1.2 of 90"), words by the alphabet.
static func compare(a: String, b: String) -> int:
	var x := _number(a)
	var y := _number(b)
	if not is_nan(x) and not is_nan(y) and x != y:
		return -1 if x < y else 1
	return a.naturalnocasecmp_to(b)


static func _number(text: String) -> float:
	var plain := text.replace("$", "").replace(",", "").replace("+", "").strip_edges().get_slice(" ", 0)
	return plain.to_float() if plain.is_valid_float() else NAN


func _add_row(index: int) -> void:
	var b := Button.new()
	b.name = "Row%d" % index
	b.custom_minimum_size = Vector2(0, _os.m("row") if _new else float(ROW))
	if _new:
		b.set_meta(_os.FOCUS_META, "row")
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
		if _new:
			_paint_new(i, b)
			continue
		var face: Color = _os.look["accent"] if i == selected else (_os.CONTENT if b.get_index() % 2 == 0 else _os.CONTENT_ALT)
		var box: StyleBoxFlat = _os.flat(face)
		var lit: StyleBoxFlat = _os.flat(face.lightened(0.25))
		b.add_theme_stylebox_override(&"normal", box)
		b.add_theme_stylebox_override(&"disabled", box)
		b.add_theme_stylebox_override(&"hover", lit)
		b.add_theme_stylebox_override(&"pressed", lit)


## HOOD 2000: a picked row in the scheme's select colour, with its words in the colour that goes on it.
func _paint_new(i: int, b: Button) -> void:
	var on := i == selected
	var box: StyleBoxFlat = _os.flat(_os.look["select"] if on else (_os.CONTENT if b.get_index() % 2 == 0 else _os.CONTENT_ALT))
	for part: StringName in [&"normal", &"disabled", &"hover", &"pressed", &"hover_pressed"]:
		b.add_theme_stylebox_override(part, box)
	for cell: Label in (_rows[i] as Dictionary)["labels"]:
		cell.add_theme_color_override(&"font_color", _os.look["select_text"] if on else _os.TEXT)
