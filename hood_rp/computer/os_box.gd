extends Control
## HOOD 2000: a box in front of a window, or of everything: messages, questions, and the dialogs of a program. MIT License,
## Copyright (c) 2026 Rekington. Style sheet 6.13, 13.8. Programs use os.message() and os.dialog(), never this.
##
## spec: title, wide (normal size), kind ("info", "ask", "warn", "error" or "") and text, or body: a Control; buttons:
## [[text, Callable]] with the one Enter presses first; right: buttons at the right, as a dialog has them; no_close: no
## Close button and no Esc; on_close: what Close and Esc do; stay: a button only calls its work and the box stays.

var owner_id := ""              # the window it belongs to, "" for a box in front of everything
var panel: Panel
var spec := {}
var before: Control             # what had the keys when it came
var _os
var _bar: Control
var _title: Label
var _flashes := 0
var _wait := 0.0


func setup(os, owner_in: String, spec_in: Dictionary) -> void:
	_os = os
	owner_id = owner_in
	spec = spec_in
	name = "Box" if owner_in == "" else "Box_" + owner_in.replace("#", "_")
	set_meta(PadNav.SKIP_META, true)
	# One in front of everything covers the screen; one of a window covers only that window (os_shell.gd _lay_boxes).
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			flash())
	var wide: float = float(spec.get("wide", 0.0)) * (1.2 if _os.large else 1.0)
	if wide == 0.0:
		wide = _os.m("box_w")
	var top: float = 3.0 + _os.m("title")
	panel = Panel.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override(&"panel", _os.frame())
	panel.set_meta(PadNav.MODAL_META, true)
	add_child(panel)
	var WindowScript: GDScript = load((get_script() as Script).resource_path.get_base_dir().path_join("os_window.gd"))
	_bar = WindowScript.Bar.new()
	_bar.set(&"from", _os.look["bar"])
	_bar.set(&"to", _os.look["bar_end"])
	_bar.set(&"off_from", _os.TITLE_OFF_FROM)
	_bar.set(&"off_to", _os.TITLE_OFF_TO)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.position = Vector2(3, 3)
	_bar.size = Vector2(wide - 6.0, _os.m("title"))
	panel.add_child(_bar)
	_title = _os.bold(String(spec.get("title", "")), 16, _os.look["bar_text"])
	_title.name = "Title"
	_title.position = Vector2(9, 3)
	_title.size = Vector2(wide - 48.0, _os.m("title"))
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(_title)
	if not bool(spec.get("no_close", false)):
		var x: Button = _os.mark_button("close", close, Vector2(24, 21))
		x.name = "Close"
		x.custom_minimum_size = Vector2.ZERO
		x.size = Vector2(_os.m("title_w"), _os.m("title_h"))
		x.position = Vector2(wide - 5.0 - x.size.x, 5)
		x.focus_mode = Control.FOCUS_NONE
		x.set_meta(PadNav.LAST_META, true)
		panel.add_child(x)
	var low := top
	if spec.has("body"):
		var body: Control = spec["body"]
		body.position = Vector2(12, top + 12.0)
		body.size = Vector2(wide - 24.0, 0)
		panel.add_child(body)
		var high := maxf(body.get_combined_minimum_size().y, float(spec.get("high", 0.0)) * (1.2 if _os.large else 1.0))
		body.size = Vector2(wide - 24.0, high)
		low = body.position.y + high + 12.0
	else:
		var picture := String(spec.get("kind", ""))
		if picture != "":
			panel.add_child(_os.picture(picture, 32, Vector2(16, top + 16.0)))
		var words: Label = _os.label(String(spec.get("text", "")), 16, _os.TEXT)
		words.name = "Words"
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.max_lines_visible = 4
		words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var type: Font = _os.font("main")
		var lines: Vector2 = type.get_multiline_string_size(words.text, HORIZONTAL_ALIGNMENT_LEFT, wide - 80.0, _os.fs(16), 4)
		var high := maxf(ceilf(lines.y) + 4.0, 32.0)
		words.position = Vector2(64, top + 16.0)
		words.size = Vector2(wide - 80.0, high)
		words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		panel.add_child(words)
		low = words.position.y + high + 16.0
	var line := HBoxContainer.new()
	line.name = "Buttons"
	line.alignment = BoxContainer.ALIGNMENT_END if bool(spec.get("right", false)) else BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override(&"separation", 6)
	panel.add_child(line)
	var buttons: Array = spec.get("buttons", [])
	for i: int in buttons.size():
		var b: Button = _os.dialog_button(String(buttons[i][0]), _answer.bind(i), i == 0)
		b.name = "Answer%d" % i
		line.add_child(b)
	line.position = Vector2(12, low)
	line.size = Vector2(wide - 24.0, _os.m("dialog_h"))
	panel.size = Vector2(wide, low + (_os.m("dialog_h") + 12.0 if not buttons.is_empty() else 0.0) + 3.0).floor()


func title() -> String:
	return _title.text


## The first field in it, else the button Enter presses.
func first() -> Control:
	for node: Node in panel.find_children("*", "Control", true, false):
		var c := node as Control
		if (c is LineEdit or c is TextEdit) and c.is_visible_in_tree():
			return c
	return panel.get_node_or_null(^"Buttons/Answer0") as Control


func default_button() -> Button:
	return panel.get_node_or_null(^"Buttons/Answer0") as Button


func _answer(i: int) -> void:
	var work: Callable = spec["buttons"][i][1]
	if not bool(spec.get("stay", false)):
		_os.shut_box(self)
	if work.is_valid():
		work.call()


## The Close button and Esc.
func close() -> void:
	if bool(spec.get("no_close", false)):
		return
	_os.shut_box(self)
	var work: Variant = spec.get("on_close")
	if work is Callable and (work as Callable).is_valid():
		(work as Callable).call()


## Somebody pressed what it blocks: its title goes dull and bright, twice.
func flash() -> void:
	_flashes = 4 if _os.lively() else 2
	_wait = 0.0


func _process(delta: float) -> void:
	if _flashes <= 0:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.08
	_flashes -= 1
	light(_flashes % 2 == 0)


func light(on: bool) -> void:
	_bar.set(&"lit", on)
	_bar.queue_redraw()
	_title.add_theme_color_override(&"font_color", _os.look["bar_text"] if on else _os.TITLE_OFF_TEXT)
