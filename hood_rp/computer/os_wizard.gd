extends HBoxContainer
## HOOD 2000: a wizard: a strip with a picture at the left, one page after the other at the right, and Back, Next and
## Cancel under them. The first time at a computer (os_gate.gd) and the Network Setup Wizard (net_wizard.gd) are made with
## it. MIT License, Copyright (c) 2026 Rekington. Design 17.1.

var os
var _page: VBoxContainer
var _bad: Label
var _foot: HBoxContainer
var _cancel := Callable()


func begin(shell, picture: String, cancel: Callable) -> void:
	os = shell
	_cancel = cancel
	add_theme_constant_override(&"separation", 12)
	var strip := PanelContainer.new()
	strip.name = "Strip"
	var face := StyleBoxFlat.new()
	face.bg_color = os.look["bar"]
	strip.add_theme_stylebox_override(&"panel", face)
	strip.custom_minimum_size.x = 120.0 * (1.2 if os.large else 1.0)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic: TextureRect = os.picture(picture, 64)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	strip.add_child(pic)
	add_child(strip)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", 6)
	add_child(right)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	right.add_child(scroll)
	_page = VBoxContainer.new()
	_page.name = "Page"
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override(&"separation", 6)
	scroll.add_child(_page)
	_bad = os.label("", 15, os.BAD)
	_bad.name = "Bad"
	_bad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bad.custom_minimum_size.y = os.fs(15) * 1.4
	right.add_child(_bad)
	right.add_child(os.etched())
	_foot = HBoxContainer.new()
	_foot.alignment = BoxContainer.ALIGNMENT_END
	_foot.add_theme_constant_override(&"separation", 6)
	right.add_child(_foot)


## Another page. `back` and `next`: what their buttons do, an empty one greys it. `word`: the text of Next.
func show_page(heading: String, parts: Array, back: Callable, next: Callable, word := "Next") -> void:
	for box: Node in [_page, _foot]:
		for one: Node in box.get_children():
			box.remove_child(one)
			one.queue_free()
	_bad.text = ""
	var head: Label = os.bold(heading, 18, os.TEXT)
	head.name = "Heading"
	_page.add_child(head)
	for part: Control in parts:
		_page.add_child(part)
	var rows: Array = [["Back", "Back", back], ["Next", word, next]]
	if _cancel.is_valid():
		rows.append(["Cancel", "Cancel", _cancel])
	for row: Array in rows:
		var b: Button = os.dialog_button(row[1], row[2], row[0] == "Next")
		b.name = row[0]
		b.disabled = not (row[2] as Callable).is_valid()
		_foot.add_child(b)
	var to: Control = _foot.get_node(^"Next")
	for one: Node in _page.find_children("*", "LineEdit", true, false):
		to = one as Control
		break
	if is_inside_tree():
		os.focus.call_deferred(to)


func say(why: String) -> void:
	_bad.text = why
	if why != "":
		os.sound(&"ui_error", os.SOUND)


func next_button() -> Button:
	return _foot.get_node(^"Next") as Button


func words(text: String, color: Variant = null) -> Label:
	var l: Label = os.label(text, 15, color if color is Color else os.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 200
	return l


## One line with Yes or No before it, as the check list of the Network Map has.
func mark_row(called: String, ok: bool, text: String) -> HBoxContainer:
	return head_row(called, "Yes" if ok else "No", text, 30.0, os.GOOD if ok else os.BAD)


## A word in bold and what belongs to it.
func head_row(called: String, head: String, text: String, wide: float, ink: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = called
	row.add_theme_constant_override(&"separation", 4)
	var mark: Label = os.bold(head, 15, ink)
	mark.custom_minimum_size.x = wide * (1.2 if os.large else 1.0)
	mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(mark)
	var said := words(text)
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(said)
	return row


## The yellow note no one should miss.
func warning(text: String) -> Control:
	var box := PanelContainer.new()
	box.name = "Warning"
	var face: StyleBoxFlat = os.lined(os.TIP).duplicate()
	face.set_content_margin_all(6)
	box.add_theme_stylebox_override(&"panel", face)
	box.add_child(words(text))
	return box


## A name before a field; the field itself is called "Field_<id>".
func line(id: String, text: String, now: String, most: int, secret := false) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l: Label = os.label(text, 15, os.TEXT)
	l.custom_minimum_size.x = 112.0 * (1.2 if os.large else 1.0)
	row.add_child(l)
	var f: LineEdit = os.field(now, func(_t: String) -> void:
		if not next_button().disabled:
			next_button().pressed.emit(), 170)
	f.name = "Field_" + id
	f.max_length = most
	f.secret = secret
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(f)
	return row


func text_of(id: String) -> String:
	var f := _page.find_child("Field_" + id, true, false) as LineEdit
	return f.text if f != null else ""


## A box to tick that ticks itself; `keep` gets what it is now.
func tick(id: String, text: String, on: bool, keep: Callable) -> Button:
	var b: Button = os.check(text, Callable(), Vector2(200, 24))
	b.name = "Tick_" + id
	os.tick(b, on)
	b.pressed.connect(func() -> void:
		os.tick(b, not bool(b.get(&"on")))
		keep.call(bool(b.get(&"on"))))
	return b
