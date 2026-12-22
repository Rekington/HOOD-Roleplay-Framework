extends Control
## J56: one program window on the desktop of our computers (views/computer_os.gd): the frame, a title bar with its picture
## and the three buttons, a tool row, the program's page and a status bar. It can be dragged by its title, minimised,
## maximised (also with a double click on the title) and closed, and never leaves the desktop. MIT License, Copyright (c)
## 2026 Rekington.
##
## The desktop owns it: it makes the page, puts it in `body`, and listens to the three signals.

signal minimised
signal closed

const EDGE := 3
const TITLE := 25
const TOOLS := 46          # 38 high buttons with their margin
const STATUS := 24
const MARGIN := 8
const FRAME := Vector2(EDGE * 2 + MARGIN * 2, EDGE * 2 + TITLE + TOOLS + STATUS + 6)

var id := ""
var page: Control
var tools: HBoxContainer
var body: MarginContainer
var status: Label
var title: Label
var area := Vector2(800, 598)     # the room it may use
var big := false                  # fills that room
var _os
var _bar: Bar
var _frame: Panel
var _tray: Panel
var _picture: TextureRect
var _buttons: Array = []
var _small := Rect2()             # where it was before it was made big
var _grab := Vector2.INF          # where the title is held, INF when it isn't


## The coloured strip behind a title, dull while another window is in front.
class Bar extends Control:
	var from := Color.BLACK
	var to := Color.GRAY
	var lit := true

	func _draw() -> void:
		var a := from if lit else Color("6f6b64")
		var b := to if lit else Color("a9a59c")
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
			PackedColorArray([a, b, b, a]))


func setup(os, program_id: String, shown: String, want: Vector2, room: Vector2) -> void:
	_os = os
	id = program_id
	area = room
	name = "Window_" + program_id
	mouse_filter = Control.MOUSE_FILTER_STOP   # a click on the frame is not a click on the desktop
	set_meta(PadNav.SKIP_META, true)
	_frame = Panel.new()
	_frame.name = "Frame"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.add_theme_stylebox_override(&"panel", _os.bevel(_os.PANEL, false))
	add_child(_frame)
	_bar = Bar.new()
	_bar.name = "TitleBar"
	_bar.from = _os.look["bar"]
	_bar.to = _os.look["bar_end"]
	_bar.set_meta(PadNav.SKIP_META, true)
	_bar.gui_input.connect(_on_title)
	add_child(_bar)
	_picture = TextureRect.new()
	_picture.texture = _os.icon(program_id, 16)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	title = _os.label(shown, 16, _os.look["bar_text"])
	title.name = "Title"
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(title)
	for row: Array in [["Minimise", "min", minimised.emit], ["Maximise", "max", toggle_big], ["Close", "close", closed.emit]]:
		var b: Button = _os.mark_button(String(row[1]), row[2], Vector2(24, TITLE - 4))
		b.name = String(row[0])
		b.focus_mode = Control.FOCUS_NONE   # Esc closes, Ctrl+Tab changes; the tab key walks the program itself
		b.set_meta(PadNav.LAST_META, true)
		_os.tip(b, String(row[0]))
		add_child(b)
		_buttons.append(b)
	tools = HBoxContainer.new()
	tools.name = "Toolbar"
	tools.add_theme_constant_override(&"separation", 8)
	add_child(tools)
	body = MarginContainer.new()
	body.name = "Body"
	body.clip_contents = true
	add_child(body)
	_tray = Panel.new()
	_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tray.add_theme_stylebox_override(&"panel", _os.thin(_os.PANEL, true))
	add_child(_tray)
	status = _os.label("", 15, _os.TEXT)
	status.name = "Status"
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.clip_text = true
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(status)
	resized.connect(_lay)
	size = want.min(area)
	_lay()


## Every part at its place for the size it has now.
func _lay() -> void:
	var wide := size.x - EDGE * 2
	_frame.size = size
	_bar.position = Vector2(EDGE, EDGE)
	_bar.size = Vector2(wide, TITLE)
	_picture.position = Vector2(EDGE + 4, EDGE + 4)
	title.position = Vector2(EDGE + 26, EDGE)
	title.size = Vector2(wide - 26 - 84, TITLE)
	for i: int in _buttons.size():
		(_buttons[i] as Control).position = Vector2(size.x - EDGE - 78 + i * 25 + (2 if i == 2 else 0), EDGE + 2)
	var top := EDGE + TITLE + 4
	tools.position = Vector2(EDGE + MARGIN, top)
	tools.size = Vector2(wide - MARGIN * 2, TOOLS - 8)
	top = EDGE + TITLE + TOOLS
	body.position = Vector2(EDGE + MARGIN, top)
	body.size = Vector2(wide - MARGIN * 2, size.y - top - STATUS - EDGE - 6)
	_tray.position = Vector2(EDGE + 1, size.y - EDGE - STATUS)
	_tray.size = Vector2(wide - 2, STATUS)
	status.position = _tray.position + Vector2(8, 0)
	status.size = _tray.size - Vector2(16, 0)


## Is it the window in front?
func light(on: bool) -> void:
	if on and not _bar.lit and _os.lively():   # it comes to the front with a short glint
		_bar.modulate = Color(1.5, 1.5, 1.5)
		_bar.create_tween().tween_property(_bar, ^"modulate", Color.WHITE, _os.MOVE)
	_bar.lit = on
	_bar.queue_redraw()
	title.add_theme_color_override(&"font_color", _os.look["bar_text"] if on else Color("e4e1da"))


func place(at: Vector2) -> void:
	position = at.clamp(Vector2.ZERO, (area - size).max(Vector2.ZERO)).floor()


func toggle_big() -> void:
	big = not big
	if big:
		_small = Rect2(position, size)
		position = Vector2.ZERO
		size = area
	else:
		size = _small.size
		place(_small.position)
	(_buttons[1] as Object).set(&"mark", "small" if big else "max")
	(_buttons[1] as Control).queue_redraw()


func _on_title(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed and button.double_click:
			_grab = Vector2.INF
			toggle_big()
		else:
			_grab = button.position if button.pressed else Vector2.INF
		return
	var motion := event as InputEventMouseMotion
	if motion != null and _grab != Vector2.INF and not big:
		if (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			_grab = Vector2.INF   # let go beside the monitor
		else:
			place(position + motion.position - _grab)
