extends Control
## HOOD 2000: one program window as it is seen: the frame, the title bar with its picture and three buttons, the menu bar,
## the tools row, the program's page and the status bar. It draws the record it is given (os_windows.gd Win) and says what
## the hand does to it; what happens then is os_shell.gd's. MIT License, Copyright (c) 2026 Rekington. Style sheet 5.3, 13.3.

signal pressed_close
signal pressed_minimise
signal pressed_big
signal wants_rect(to: Rect2)        # dragged or sized
signal wants_system(at: Vector2)    # the title's menu, at a place on the screen

const EDGE := 3
const MARGIN := 8

var id := ""
var win                             # os_windows.gd Win
var page: Control
var tools: HBoxContainer
var menu_bar: HBoxContainer
var body: MarginContainer
var status: Label
var title: Label
var menus: Array = []               # what the program's menus() gave: [{title, items}]
var _os
var _bar: Bar
var _frame: Panel
var _tray: Panel
var _picture: TextureRect
var _buttons: Array = []
var _toolbar := "full"
var _has_status := true
var _drag := ""                     # "", "move", "size"
var _edges := Vector2i.ZERO
var _from := Vector2.ZERO           # where the press was, on the screen
var _was := Rect2()
var _next := Rect2()
var _outline: Control


## The coloured strip behind a title, dull while another window is in front.
class Bar extends Control:
	var from := Color.BLACK
	var to := Color.GRAY
	var off_from := Color.BLACK
	var off_to := Color.GRAY
	var lit := true

	func _draw() -> void:
		var a := from if lit else off_from
		var b := to if lit else off_to
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
			PackedColorArray([a, b, b, a]))


## The size grip in the corner of the status bar: three slanted ridges.
class Ridges extends Control:
	func _draw() -> void:
		for i: int in 3:
			for k: int in 4 * (i + 1) - 2:
				var at := Vector2(11 - (4 * (i + 1) - 3) + k, 11 - k)
				draw_rect(Rect2(at, Vector2.ONE), Color("ffffff"))
				draw_rect(Rect2(at + Vector2(1, 0), Vector2.ONE), Color("85817a"))


## Where an edge is being dragged to: two pixels of a checker, the window follows when it is let go.
class Outline extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for line: int in 2:
			for x: int in int(size.x):
				for y: float in [float(line), size.y - 1.0 - line]:
					draw_rect(Rect2(x, y, 1, 1), Color("151515") if (x + int(y)) % 2 == 0 else Color("ffffff"))
			for y: int in int(size.y):
				for x: float in [float(line), size.x - 1.0 - line]:
					draw_rect(Rect2(x, y, 1, 1), Color("151515") if (y + int(x)) % 2 == 0 else Color("ffffff"))


func setup(os, record, manifest: Dictionary) -> void:
	_os = os
	win = record
	id = record.id
	_toolbar = String(manifest["toolbar"])
	_has_status = bool(manifest["status"])
	name = "Window_" + id.replace("#", "_")
	mouse_filter = Control.MOUSE_FILTER_STOP   # a click on the frame is not a click on the desktop
	set_meta(PadNav.SKIP_META, true)
	_frame = Panel.new()
	_frame.name = "Frame"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_theme_stylebox_override(&"panel", _os.frame())
	add_child(_frame)
	_bar = Bar.new()
	_bar.name = "TitleBar"
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.from = _os.look["bar"]
	_bar.to = _os.look["bar_end"]
	_bar.off_from = _os.TITLE_OFF_FROM
	_bar.off_to = _os.TITLE_OFF_TO
	add_child(_bar)
	_picture = _os.picture(String(record.icon), 16)
	add_child(_picture)
	title = _os.bold(String(record.title), 16, _os.look["bar_text"])
	title.name = "Title"
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(title)
	for row: Array in [["Minimise", "min", pressed_minimise.emit], ["Maximise", "max", pressed_big.emit],
			["Close", "close", pressed_close.emit]]:
		var b: Button = _os.mark_button(String(row[1]), row[2], Vector2(24, 21))
		b.custom_minimum_size = Vector2.ZERO
		b.name = String(row[0])
		b.focus_mode = Control.FOCUS_NONE   # Esc and Ctrl+W close; the Tab key walks the program itself
		b.set_meta(PadNav.LAST_META, true)
		_os.tip(b, String(row[0]))
		add_child(b)
		_buttons.append(b)
	if record.fixed:
		(_buttons[1] as Button).disabled = true
	menu_bar = HBoxContainer.new()
	menu_bar.name = "MenuBar"
	menu_bar.add_theme_constant_override(&"separation", 0)
	add_child(menu_bar)
	tools = HBoxContainer.new()
	tools.name = "Toolbar"
	tools.add_theme_constant_override(&"separation", 8 if _toolbar == "full" else 2)
	add_child(tools)
	body = MarginContainer.new()
	body.name = "Body"
	body.clip_contents = true
	add_child(body)
	_tray = Panel.new()
	_tray.name = "StatusPane"
	_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tray.add_theme_stylebox_override(&"panel", _os.thin(_os.PANEL, true))
	_tray.visible = _has_status
	add_child(_tray)
	status = _os.label("", 15, _os.TEXT)
	status.name = "Status"
	status.visible = _has_status
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.clip_text = true
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(status)
	var ridges := Ridges.new()
	ridges.name = "SizeGrip"
	ridges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ridges.size = Vector2(12, 12)
	ridges.visible = _has_status and not record.fixed
	add_child(ridges)
	mouse_exited.connect(func() -> void: mouse_default_cursor_shape = Control.CURSOR_ARROW)
	resized.connect(_lay)
	_os.context(self, func(at: Vector2) -> Array: return _os.system_menu(id) if _on_title(at - global_position) else [])


## The program's page, its tools and its menus go in. Called once, before the window is shown.
func fill(page_in: Control, menus_in: Array) -> void:
	page = page_in
	menus = menus_in
	body.add_child(page)
	if _toolbar != "none":
		page.call(&"fill_toolbar", tools)
	if tools.get_child_count() == 0:
		_toolbar = "none"
	tools.visible = _toolbar != "none"
	menu_bar.visible = not menus.is_empty()
	for i: int in menus.size():
		var b: Button = _os.button(String(menus[i]["title"]), Callable(), Vector2(10, 24))
		b.clip_text = false
		b.name = "MenuWord%d" % i
		b.custom_minimum_size = Vector2(0, _os.m("menu_bar"))
		b.focus_mode = Control.FOCUS_NONE
		_os.flat_button(b, 7)
		b.button_down.connect(func() -> void: _os.open_menu_bar(id, i))
		b.mouse_entered.connect(func() -> void: _os.hover_menu_bar(id, i))
		menu_bar.add_child(b)
	_lay()


## The height of everything but the page, and the width of the frame.
func frame_size() -> Vector2:
	return Vector2(EDGE * 2 + MARGIN * 2, _top() + (_os.m("status") + 6.0 if _has_status else 8.0) + EDGE)


func _tools_high() -> float:
	return {"full": _os.m("tools"), "slim": _os.m("tools_slim")}.get(_toolbar, 4.0)


func _top() -> float:
	return EDGE + _os.m("title") + (_os.m("menu_bar") if not menus.is_empty() else 0.0) + _tools_high()


## Every part at its place for the size it has now.
func _lay() -> void:
	var wide := size.x - EDGE * 2
	var high: float = _os.m("title")
	_frame.size = size
	_bar.position = Vector2(EDGE, EDGE)
	_bar.size = Vector2(wide, high)
	_picture.position = Vector2(7, _os.m("title_icon_y"))
	title.position = Vector2(29, EDGE)
	title.size = Vector2(size.x - 29 - _os.m("title_right"), high)
	var w: float = _os.m("title_w")
	for i: int in 3:
		var b := _buttons[i] as Control
		b.size = Vector2(w, _os.m("title_h"))
		b.position = Vector2(size.x - 5.0 - w - 2.0 - (w + 1.0) * (2 - i) + (2.0 if i == 2 else 0.0), 5)
	menu_bar.position = Vector2(EDGE + 2, EDGE + high)
	menu_bar.size = Vector2(wide - 4, _os.m("menu_bar"))
	var top := _top()
	if tools.visible:
		var pad := 4.0 if _toolbar == "full" else 3.0
		tools.position = Vector2(EDGE + (MARGIN if _toolbar == "full" else 4), top - _tools_high() + pad)
		tools.size = Vector2(wide - (MARGIN * 2 if _toolbar == "full" else 8), _tools_high() - pad * 2.0)
	body.position = Vector2(EDGE + MARGIN, top)
	body.size = Vector2(wide - MARGIN * 2, size.y - frame_size().y)
	var low: float = _os.m("status")
	_tray.position = Vector2(EDGE + 1, size.y - EDGE - low)
	_tray.size = Vector2(wide - 2, low)
	status.position = _tray.position + Vector2(8, 0)
	status.size = _tray.size - Vector2(26, 0)
	get_node(^"SizeGrip").set(&"position", size - Vector2(EDGE + 14, EDGE + 14))


## The record changed: show it.
func show_record() -> void:
	visible = not win.minimised
	position = win.rect.position
	size = win.rect.size
	title.text = String(win.title) + (" (Not Responding)" if win.hung else "")
	_os.tip(title, title.text)
	var mark := "small" if win.big else "max"
	if String((_buttons[1] as Object).get(&"mark")) != mark:
		(_buttons[1] as Object).set(&"mark", mark)
		(_buttons[1] as Control).queue_redraw()
		_os.tip(_buttons[1], "Restore" if win.big else "Maximise")
	(get_node(^"SizeGrip") as Control).visible = _has_status and not win.fixed and not win.big


## Is it the window in front?
func light(on: bool) -> void:
	if on and not _bar.lit and _os.lively():   # it comes to the front with a short glint
		_bar.modulate = Color(1.5, 1.5, 1.5)
		_bar.create_tween().tween_property(_bar, ^"modulate", Color.WHITE, _os.MOVE)
	_bar.lit = on
	_bar.queue_redraw()
	title.add_theme_color_override(&"font_color", _os.look["bar_text"] if on else _os.TITLE_OFF_TEXT)


func lit() -> bool:
	return _bar.lit


# ------------------------------------------------------------------ the hand on it

func _gui_input(event: InputEvent) -> void:
	var at := (event as InputEventMouse).position if event is InputEventMouse else Vector2.ZERO
	var button := event as InputEventMouseButton
	if button != null:
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed:
				_press(at)
			else:
				_let_go()
		return
	var motion := event as InputEventMouseMotion
	if motion == null:
		return
	if _drag != "" and (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
		_let_go()   # let go beside the monitor
	if _drag == "":
		mouse_default_cursor_shape = _cursor(_grip(at))
		return
	var by := global_position + at - _from
	if _drag == "move":
		wants_rect.emit(Rect2(_was.position + by, _was.size))
	else:
		_next = _os.Windows.resized(_was, _edges, by, win.small, _os.work_area())
		_show_outline(_next)


func _on_title(at: Vector2) -> bool:
	return at.y >= EDGE and at.y < EDGE + _os.m("title")


func _grip(at: Vector2) -> Vector2i:
	return Vector2i.ZERO if win.big or win.fixed else _os.Windows.grip(at, size)


func _press(at: Vector2) -> void:
	_from = global_position + at
	_was = win.rect
	_edges = _grip(at)
	if _edges != Vector2i.ZERO:
		_drag = "size"
		_next = _was
	elif _on_title(at):
		if at.x < 29.0:
			if _os.twice("title_icon_" + id, _from):
				pressed_close.emit()
			else:
				wants_system.emit(global_position + Vector2(EDGE, EDGE + _os.m("title")))
		elif _os.twice("title_" + id, _from):
			if not win.fixed:
				pressed_big.emit()
		elif not win.big:
			_drag = "move"


func _let_go() -> void:
	var was := _drag
	_drag = ""
	_show_outline(Rect2())
	if was == "size" and _next != _was:
		wants_rect.emit(_next)


func _show_outline(at: Rect2) -> void:
	if at.size == Vector2.ZERO:
		if _outline != null:
			_outline.queue_free()
			_outline = null
		return
	if _outline == null:
		_outline = Outline.new()
		_os.over.add_child(_outline)
	_outline.position = at.position
	_outline.size = at.size
	_outline.queue_redraw()


## The outline of the system menu's Size, which the arrows move.
func outline(at: Rect2) -> void:
	_show_outline(at)


func _exit_tree() -> void:
	if _outline != null and is_instance_valid(_outline):
		_outline.queue_free()
		_outline = null


static func _cursor(edges: Vector2i) -> Control.CursorShape:
	if edges == Vector2i.ZERO:
		return Control.CURSOR_ARROW
	if edges.x == 0:
		return Control.CURSOR_VSIZE
	if edges.y == 0:
		return Control.CURSOR_HSIZE
	return Control.CURSOR_FDIAGSIZE if edges.x == edges.y else Control.CURSOR_BDIAGSIZE


## Programs written for the window before this one (and its tests) call these.
func place(at: Vector2) -> void:
	wants_rect.emit(Rect2(at, size))


func toggle_big() -> void:
	pressed_big.emit()
