extends ScrollContainer
## HOOD 2000: a tree: rows with a plus or a minus, lines between them, and a picture. Made with os.tree(). MIT License,
## Copyright (c) 2026 Rekington. Style sheet 6.8.
##
## rows: [{id, text, icon, rows: [the same], open: bool}]. A press picks a row and calls on_pick(id); a press on the small
## box, a double click, Left and Right open and shut it. What is open stays open when the rows are given anew.

var picked := ""
var _os
var _on_pick: Callable
var _rows: Array = []
var _open := {}                # id -> bool
var _box: VBoxContainer


## One line of the tree.
class Row extends Button:
	var tree
	var os
	var item := {}
	var depth := 0
	var last := false          # the last one of its parent
	var through: Array = []    # for every level above: does its line go on?

	func left() -> float:
		return 4.0 + depth * float(os.m("tree_in"))

	func _draw() -> void:
		var mid := floorf(size.y * 0.5)
		var step: float = os.m("tree_in")
		for level: int in depth:
			var x := 8.0 + level * step
			if level == depth - 1:
				_dots(Vector2(x, 0), Vector2(x, mid if last else size.y))
				_dots(Vector2(x, mid), Vector2(x + step, mid))
			elif through[level + 1]:
				_dots(Vector2(x, 0), Vector2(x, size.y))
		var x := left()
		if not (item.get("rows", []) as Array).is_empty():
			var box := Rect2(x, mid - 4.0, 9, 9)
			draw_rect(box, os.SHADE)
			draw_rect(box.grow(-1.0), os.LIGHT)
			draw_rect(Rect2(x + 2.0, mid, 5, 1), os.TEXT)
			if not tree.is_open(String(item["id"])):
				draw_rect(Rect2(x + 4.0, mid - 2.0, 1, 5), os.TEXT)
		x += 14.0
		if String(item.get("icon", "")) != "":
			draw_texture(os.icon(String(item["icon"]), 16), Vector2(x, mid - 8.0))
			x += 20.0
		var type: Font = os.font("main")
		var size_of: int = os.fs(15)
		var text := String(item["text"])
		var ink: Color = os.TEXT
		if tree.picked == String(item["id"]):
			var keys: bool = os.has_keys() is Row and tree.is_ancestor_of(os.has_keys())
			draw_rect(Rect2(x - 2.0, 1, type.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_of).x + 4.0, size.y - 2.0),
				os.look["select"] if keys else os.PANEL)
			ink = os.look["select_text"] if keys else os.TEXT
		draw_string(type, Vector2(x, floorf(mid + type.get_ascent(size_of) * 0.5 - type.get_descent(size_of) * 0.5)), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size_of, ink)

	func _dots(from: Vector2, to: Vector2) -> void:
		for i: int in range(0, int(maxf(to.x - from.x, to.y - from.y)), 2):
			draw_rect(Rect2(from + (Vector2(i, 0) if to.x > from.x else Vector2(0, i)), Vector2.ONE), os.SHADE)


func setup(os, on_pick: Callable) -> void:
	_os = os
	_on_pick = on_pick
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	follow_focus = true
	add_theme_stylebox_override(&"panel", os.field_box(os.CONTENT))
	_box = VBoxContainer.new()
	_box.name = "Rows"
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override(&"separation", 0)
	add_child(_box)


func set_rows(rows: Array) -> void:
	_rows = rows
	_fill()


func is_open(id: String) -> bool:
	return bool(_open.get(id, false))


func set_open(id: String, on: bool) -> void:
	_open[id] = on
	_fill()


func pick(id: String) -> void:
	picked = id
	for node: Node in _box.get_children():
		(node as Control).queue_redraw()


func _fill() -> void:
	var had: Control = _os.has_keys()
	var keys_on := String((had as Row).item["id"]) if had is Row and is_ancestor_of(had) else ""
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_lay(_rows, 0, [])
	if keys_on != "":
		for node: Node in _box.get_children():
			if String((node as Row).item["id"]) == keys_on:
				_os.focus(node)


func _lay(rows: Array, depth: int, through: Array) -> void:
	for i: int in rows.size():
		var item: Dictionary = rows[i]
		var id := String(item["id"])
		if not _open.has(id) and item.has("open"):
			_open[id] = bool(item["open"])
		var row := Row.new()
		row.name = "Row_" + id
		row.tree = self
		row.os = _os
		row.item = item
		row.depth = depth
		row.last = i == rows.size() - 1
		row.through = through + [not row.last]
		row.focus_mode = Control.FOCUS_ALL
		row.set_meta(_os.FOCUS_META, "none")
		row.custom_minimum_size = Vector2(0, _os.m("tree_row"))
		for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
			row.add_theme_stylebox_override(part, StyleBoxEmpty.new())
		row.gui_input.connect(_on_row.bind(row))
		row.pressed.connect(_take.bind(id))
		row.focus_entered.connect(row.queue_redraw)
		row.focus_exited.connect(row.queue_redraw)
		_box.add_child(row)
		if is_open(id):
			_lay(item.get("rows", []), depth + 1, row.through)


func _take(id: String) -> void:
	pick(id)
	if _on_pick.is_valid():
		_on_pick.call(id)


func _on_row(event: InputEvent, row: Row) -> void:
	var id := String(row.item["id"])
	var more: bool = not (row.item.get("rows", []) as Array).is_empty()
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT and more:
		if (button.position.x >= row.left() - 2.0 and button.position.x < row.left() + 12.0) or _os.twice("tree_" + id, button.global_position):
			accept_event()
			set_open.call_deferred(id, not is_open(id))


## Left and Right, from os_hands.gd. True when it opened or shut a row.
func key(event: InputEventKey) -> bool:
	var row := _os.has_keys() as Row
	if row == null or not is_ancestor_of(row) or not event.keycode in [KEY_LEFT, KEY_RIGHT]:
		return false
	var id := String(row.item["id"])
	if (row.item.get("rows", []) as Array).is_empty() or is_open(id) == (event.keycode == KEY_RIGHT):
		return false
	set_open(id, event.keycode == KEY_RIGHT)
	return true
