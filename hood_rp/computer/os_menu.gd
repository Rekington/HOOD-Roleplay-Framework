extends RefCounted
## HOOD 2000: the one menu. The STARTUP menu, the menus of a window, the menus of the right button and the lists under a
## drop down are all this, so they all look and work the same. One chain of menus is open at a time. MIT License,
## Copyright (c) 2026 Rekington. Style sheet 5.4, 6.5, 14.3.
##
## An item is a Dictionary, everything but `text` may be left out:
##   {text, id, icon, keys, do: Callable, sub: Array or a Callable that gives one, check: bool, radio: bool,
##    enabled: bool, bold: bool, tip}       and {sep = true} is a line between groups.
##
## how (the second argument of open): at: a Vector2 or the Rect2 it hangs from, "below", "above" or "beside" in `side`,
## wide, wide_exact, list (a drop down's plain list), start (the STARTUP menu's look: large rows and a banner), most (rows
## before it scrolls), now (the id that has the keys at first), name, back: Control that gets the keys after it,
## on_side: Callable(step) for the arrows past the first menu, on_shut.

const HOVER_OPENS := 0.25       # seconds the pointer rests on a row before its menu opens or the next one shuts
const OVERLAP := 4.0
const SCROLL_STEP := 3          # rows

var os
var levels: Array = []          # Level, the first one first
var how := {}
var _wait := 0.0
var _hover: Row
var _scroll_by := 0
var _scroll_wait := 0.0


## One line of a menu. Lit while it has the keys or its own menu is open.
class Row extends Button:
	var os
	var item := {}
	var level := 0
	var tall := false           # the first rows of the STARTUP menu
	var list := false
	var open := false
	var type: Font

	func _lit() -> bool:
		return open or has_focus()

	func _draw() -> void:
		var lit := _lit()
		var ink: Color = os.look["select_text"] if lit else os.TEXT
		if lit:
			draw_rect(Rect2(Vector2.ZERO, size), os.look["select"])
		var mid := floorf(size.y * 0.5)
		var off := disabled
		var picture := String(item.get("icon", ""))
		var side := 32.0 if tall else 16.0
		if picture != "":
			var at := Vector2(4.0, mid - side * 0.5)
			draw_texture(os.icon_off(picture, int(side)) if off else os.icon(picture, int(side)), at)
		if bool(item.get("check", false)):
			for i: int in 3:
				draw_rect(Rect2(9 + i, mid - 1 + i, 1, 3), ink)
			for i: int in 4:
				draw_rect(Rect2(12 + i, mid - i, 1, 3), ink)
		if bool(item.get("radio", false)):
			draw_rect(Rect2(10, mid - 3, 4, 6), ink)
			draw_rect(Rect2(9, mid - 2, 6, 4), ink)
		var size_of: int = os.fs(17 if tall else 16)
		var line := floorf(mid + type.get_ascent(size_of) * 0.5 - type.get_descent(size_of) * 0.5)
		var x := 6.0 if list else (42.0 if tall else 28.0)
		var keys := String(item.get("keys", ""))
		var keys_wide := type.get_string_size(keys, HORIZONTAL_ALIGNMENT_LEFT, -1, size_of).x if keys != "" else 0.0
		var room := size.x - x - (6.0 if list else 24.0) - (keys_wide + 12.0 if keys != "" else 0.0)
		for row: Array in ([[Vector2.ONE, os.DISABLED_SHADOW], [Vector2.ZERO, os.DISABLED]] if off and not lit
				else [[Vector2.ZERO, os.DISABLED if off else ink]]):
			_write(Vector2(x, line) + row[0], String(item.get("text", "")), room, size_of, row[1])
			if keys != "":
				draw_string(type, Vector2(size.x - 24.0 - keys_wide, line) + row[0], keys, HORIZONTAL_ALIGNMENT_LEFT, -1, size_of, row[1])
		if item.has("sub"):
			for i: int in 4:
				draw_rect(Rect2(size.x - 12.0 + i, mid - 3.0 + i, 1, 7 - i * 2), ink)

	func _write(at: Vector2, text: String, room: float, size_of: int, hue: Color) -> void:
		var line := TextLine.new()
		line.add_string(text, type, size_of)
		line.width = room
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.draw(get_canvas_item(), at - Vector2(0, line.get_line_ascent()), hue)


## The strip beside the STARTUP menu: the edition's name, from the bottom up.
class Banner extends Control:
	var text := ""
	var type: Font
	var type_size := 20
	var from := Color.BLACK
	var to := Color.GRAY
	var ink := Color.WHITE

	func _draw() -> void:
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
			PackedColorArray([to, to, from, from]))
		draw_set_transform(Vector2(size.x * 0.5 + type_size * 0.35, size.y - 8.0).floor(), -PI * 0.5)
		draw_string(type, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, size.y - 16.0, type_size, ink)


## The line that moves a menu that is too long, while the pointer rests on it.
class More extends Control:
	var down := false
	var off := false

	func _draw() -> void:
		var mid := (size * 0.5).floor()
		for i: int in 4:
			var y := mid.y - 2.0 + (i if down else 3 - i)
			draw_rect(Rect2(mid.x - 3.0 + i, y, 7 - i * 2, 1), Color("85817a") if off else Color("151515"))


## One open menu.
class Level extends Panel:
	var rows: Array = []        # Row and the lines between them, in order
	var clip: Control
	var box: Control
	var most_y := 0.0           # how far it can scroll
	var scroll := 0.0
	var ups: More
	var downs: More
	var from: Row               # the row it hangs from

	func move_to(y: float) -> void:
		scroll = clampf(floorf(y), 0.0, most_y)
		box.position.y = -scroll
		if ups != null:
			ups.off = scroll <= 0.0
			downs.off = scroll >= most_y
			ups.queue_redraw()
			downs.queue_redraw()


func setup(shell) -> void:
	os = shell


## The desktop is made anew: what was open went with it.
func forget() -> void:
	levels = []
	how = {}
	_hover = null
	_wait = 0.0
	_scroll_by = 0


func is_open() -> bool:
	return not levels.is_empty()


func named() -> String:
	return String(how.get("name", "")) if is_open() else ""


func has_point(at: Vector2) -> bool:
	return levels.any(func(l: Level) -> bool: return l.get_global_rect().has_point(at))


## Opens a menu, and shuts the one that was open.
func open(items: Array, how_in: Dictionary) -> void:
	shut()
	if items.is_empty():
		return
	how = how_in
	var at: Variant = how.get("at", Vector2.ZERO)
	var from: Rect2 = at if at is Rect2 else Rect2(at, Vector2.ZERO)
	var level := _make(items, 0)
	level.name = String(how.get("name", "Menu"))
	level.position = place(level.size, from, String(how.get("side", "below")), Rect2(Vector2.ZERO, Vector2(os.SCREEN)))
	os.slide(level, -8.0 if String(how.get("side", "below")) == "below" else 12.0)
	var first: Row = null
	for row: Control in level.rows:
		if row is Row and not (row as Row).disabled and (first == null or String((row as Row).item.get("id", "?")) == String(how.get("now", ""))):
			first = row
	if first != null:
		first.grab_focus()


## Where a menu goes: under, over or beside what it hangs from, turned round when it would leave the screen. Pure.
static func place(size: Vector2, from: Rect2, side: String, area: Rect2) -> Vector2:
	var at := Vector2(from.position.x, from.end.y)
	if side == "above" or (side == "below" and at.y + size.y > area.end.y and from.position.y - size.y >= area.position.y):
		at.y = from.position.y - size.y
	elif side == "beside":
		at = Vector2(from.end.x - OVERLAP, from.position.y - 4.0)
		if at.x + size.x > area.end.x:
			at.x = from.position.x - size.x + OVERLAP
	return at.clamp(area.position, (area.end - size).max(area.position)).floor()


func _make(items: Array, depth: int) -> Level:
	var start: bool = bool(how.get("start", false)) and depth == 0
	var list: bool = bool(how.get("list", false))
	var type: Font = os.font("main")
	var pad := 1.0 if list else 4.0
	var left: float = os.m("start_banner") if start else 0.0
	var wide: float = float(how.get("wide_exact", 0.0)) if depth == 0 else 0.0
	if wide == 0.0:
		wide = maxf(os.m("menu_wide"), float(how.get("wide", 0.0)) if depth == 0 else 0.0)
		for item: Dictionary in items:
			var text := type.get_string_size(String(item.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, os.fs(17 if start else 16)).x
			var keys := type.get_string_size(String(item.get("keys", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, os.fs(16)).x
			wide = maxf(wide, left + text + (42.0 if start else 28.0) + 26.0 + (keys + 16.0 if keys > 0.0 else 0.0) + pad * 2.0)
		wide = minf(ceilf(wide), 400.0)
	var level := Level.new()
	level.add_theme_stylebox_override(&"panel", os.lined(os.LIGHT) if list else os.frame())
	level.set_meta(PadNav.MODAL_META, true)
	level.clip = Control.new()
	level.clip.name = "Clip"
	level.clip.clip_contents = true
	level.clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level.add_child(level.clip)
	level.box = Control.new()
	level.box.name = "Rows"
	level.box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level.clip.add_child(level.box)
	var y := 0.0
	var inner := wide - pad * 2.0 - left
	for item: Dictionary in items:
		if bool(item.get("sep", false)):
			var line: Control = os.etched()
			line.position = Vector2(2, y + 2.0)
			line.size = Vector2(inner - 4.0, 2)
			level.box.add_child(line)
			y += 6.0
			continue
		var row := Row.new()
		row.os = os
		row.item = item
		row.level = depth
		row.tall = start and not bool(item.get("small", false))
		row.list = list
		row.type = os.font("bold") if bool(item.get("bold", false)) else type
		row.name = "Pick_" + String(item.get("id", String(item.get("text", "")).validate_node_name()))
		row.disabled = not bool(item.get("enabled", true))
		row.focus_mode = Control.FOCUS_ALL
		row.set_meta(os.FOCUS_META, "none")
		row.tooltip_text = ""
		for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
			row.add_theme_stylebox_override(part, StyleBoxEmpty.new())
		row.position = Vector2(0, y)
		row.size = Vector2(inner, os.m("start_row") if row.tall else os.m("menu_row"))
		row.mouse_entered.connect(_rest_on.bind(row))
		row.focus_entered.connect(_look_at.bind(row))
		row.pressed.connect(press.bind(row))
		if item.has("tip"):
			os.tip(row, String(item["tip"]))
		level.box.add_child(row)
		level.rows.append(row)
		y += row.size.y
	var high := y
	var room: float = os.work_area().size.y - pad * 2.0
	if how.has("most") and depth == 0:
		room = minf(room, float(how["most"]) * os.m("menu_row"))
	var arrow: float = 0.0
	if high > room:
		arrow = os.m("menu_arrow")
		var step: float = os.m("menu_row")
		var shown := floorf((room - arrow * 2.0) / step) * step
		level.most_y = high - shown
		high = shown
	level.size = Vector2(wide, high + arrow * 2.0 + pad * 2.0)
	level.clip.position = Vector2(pad + left, pad + arrow)
	level.clip.size = Vector2(inner, high)
	level.box.size = Vector2(inner, y)
	if arrow > 0.0:
		for down: bool in [false, true]:
			var more := More.new()
			more.name = "More" + ("Down" if down else "Up")
			more.down = down
			more.position = Vector2(pad + left, level.size.y - pad - arrow if down else pad)
			more.size = Vector2(inner, arrow)
			more.mouse_entered.connect(func() -> void: _scroll_by = 1 if down else -1)
			more.mouse_exited.connect(func() -> void: _scroll_by = 0)
			level.add_child(more)
			if down:
				level.downs = more
			else:
				level.ups = more
		level.move_to(0.0)
	if start:
		var strip := Banner.new()
		strip.name = "Banner"
		strip.text = String(how.get("banner", ""))
		strip.type = os.font("bold")
		strip.type_size = os.fs(20)
		strip.from = os.look["bar"]
		strip.to = os.look["bar_end"]
		strip.ink = os.look["bar_text"]
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.position = Vector2(3, 3)
		strip.size = Vector2(left, level.size.y - 6.0)
		level.add_child(strip)
	level.gui_input.connect(func(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.pressed and level.most_y > 0.0:
			if button.button_index == MOUSE_BUTTON_WHEEL_UP or button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				level.move_to(level.scroll + (-1 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1) * SCROLL_STEP * os.m("menu_row")))
	for row: Control in level.rows:
		row.mouse_filter = Control.MOUSE_FILTER_PASS
	os.over.add_child(level)
	levels.append(level)
	return level


# ------------------------------------------------------------------ what the hand does

func _rest_on(row: Row) -> void:
	_hover = row
	_wait = HOVER_OPENS
	if not row.disabled:
		row.grab_focus()


## The row has the keys: it is in sight, and drawn lit.
func _look_at(row: Row) -> void:
	if row.level >= levels.size():
		return
	var level: Level = levels[row.level]
	if row.position.y < level.scroll:
		level.move_to(row.position.y)
	elif row.position.y + row.size.y > level.scroll + level.clip.size.y:
		level.move_to(row.position.y + row.size.y - level.clip.size.y)
	for other: Row in level.rows:
		other.queue_redraw()


func tick(delta: float) -> void:
	if not is_open():
		return
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0 and _hover != null and is_instance_valid(_hover):
			if _hover.item.has("sub") and not _hover.disabled:
				if not _hover.open:
					_open_sub(_hover, false)
			else:
				_shut_past(_hover.level)
	if _scroll_by != 0:
		_scroll_wait -= delta
		if _scroll_wait <= 0.0:
			_scroll_wait = 0.12
			for level: Level in levels:
				if level.most_y > 0.0:
					level.move_to(level.scroll + _scroll_by * os.m("menu_row"))


func press(row: Row) -> void:
	if row.disabled:
		return
	if row.item.has("sub"):
		_open_sub(row, true)
		return
	var work: Variant = row.item.get("do")
	var id := String(row.item.get("id", ""))
	var picked: Variant = how.get("on_pick")
	shut()
	if work is Callable and (work as Callable).is_valid():
		(work as Callable).call()
	elif picked is Callable:
		(picked as Callable).call(id)


func _open_sub(row: Row, with_keys: bool) -> void:
	_shut_past(row.level)
	var items: Variant = row.item["sub"]
	if items is Callable:
		items = (items as Callable).call()
	if not items is Array or (items as Array).is_empty():
		items = [{"text": "(Empty)", "enabled": false}]
	row.open = true
	row.queue_redraw()
	var level := _make(items, row.level + 1)
	level.name = "Menu%d" % (row.level + 1)
	level.from = row
	var from := row.get_global_rect()
	level.position = place(level.size, from, "beside", os.work_area())
	if with_keys:
		_first(level, 1)


## Shuts every menu past this depth.
func _shut_past(depth: int) -> void:
	while levels.size() > depth + 1:
		var level: Level = levels.pop_back()
		if level.from != null and is_instance_valid(level.from):
			level.from.open = false
			level.from.queue_redraw()
		_free(level)


func _free(level: Level) -> void:
	level.visible = false
	level.name = "Shut"
	level.queue_free()


## One step back: the last menu. With only one open, all of it.
func back() -> void:
	if levels.size() > 1:
		var from: Row = (levels.back() as Level).from
		_shut_past(levels.size() - 2)
		from.grab_focus()
	else:
		shut()


func shut() -> void:
	if not is_open():
		return
	_hover = null
	_scroll_by = 0
	var was := how
	how = {}
	for level: Level in levels:
		_free(level)
	levels = []
	os.hide_tip()
	if was.get("on_shut") is Callable:
		(was["on_shut"] as Callable).call()
	var back_to: Variant = was.get("back")
	if back_to != null and is_instance_valid(back_to) and (back_to as Control).is_visible_in_tree():
		os.focus(back_to)
	else:
		os.focus_again()


# ------------------------------------------------------------------ the keys

func _focused() -> Row:
	var has: Control = os.view.gui_get_focus_owner()
	return has as Row if has is Row else null


func _first(level: Level, way: int) -> void:
	var rows := level.rows.filter(func(r: Row) -> bool: return not r.disabled)
	if not rows.is_empty():
		(rows[0] if way > 0 else rows[-1] as Row).grab_focus()


func _step(level: Level, now: Row, by: int) -> void:
	var rows := level.rows.filter(func(r: Row) -> bool: return not r.disabled)
	if rows.is_empty():
		return
	var at := rows.find(now)
	(rows[posmod(at + by, rows.size())] if at >= 0 else rows[0] as Row).grab_focus()


## An open menu takes every key. True always, so that nothing behind it gets one.
func key(event: InputEventKey) -> bool:
	if not event.pressed:
		return true
	var level: Level = levels.back()
	var row := _focused()
	if row != null and row.level != levels.size() - 1:
		if event.keycode in [KEY_RIGHT, KEY_ENTER, KEY_KP_ENTER] and (levels.back() as Level).from == row:
			_first(level, 1)   # its menu is open already, by the mouse
			return true
		_shut_past(row.level)
		level = levels.back()
	match event.keycode:
		KEY_DOWN:
			_step(level, row, 1)
		KEY_UP:
			_step(level, row, -1)
		KEY_HOME:
			_first(level, 1)
		KEY_END:
			_first(level, -1)
		KEY_PAGEDOWN, KEY_PAGEUP:
			for i: int in 5:
				_step(level, _focused(), 1 if event.keycode == KEY_PAGEDOWN else -1)
		KEY_RIGHT:
			if row != null and row.item.has("sub"):
				_open_sub(row, true)
			elif how.get("on_side") is Callable:
				(how["on_side"] as Callable).call(1)
		KEY_LEFT:
			if levels.size() > 1:
				back()
			elif how.get("on_side") is Callable:
				(how["on_side"] as Callable).call(-1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if row != null and not event.echo:
				press(row)
		_:
			if event.unicode > 32 and not event.ctrl_pressed:
				_jump(level, row, String.chr(event.unicode).to_lower())
	return true


## A letter goes to the next row that starts with it.
func _jump(level: Level, now: Row, letter: String) -> void:
	var rows := level.rows.filter(func(r: Row) -> bool: return not r.disabled)
	var from := rows.find(now)
	for i: int in rows.size():
		var row: Row = rows[posmod(from + 1 + i, rows.size())]
		if String(row.item.get("text", "")).to_lower().begins_with(letter):
			row.grab_focus()
			return


## The rows of the last open menu, for the tester.
func texts() -> Array:
	return (levels.back() as Level).rows.map(func(r: Row) -> String: return String(r.item.get("text", ""))) if is_open() else []


## Presses the row with this id in the last open menu. False when it is not there or greyed.
func pick(id: String) -> bool:
	if not is_open():
		return false
	for row: Row in (levels.back() as Level).rows:
		if String(row.item.get("id", row.item.get("text", ""))) == id and not row.disabled:
			press(row)
			return true
	return false
