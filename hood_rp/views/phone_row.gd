extends RefCounted
## The phone's own list row (phone_window.gd `_make_taxi_row`), shared by our phone apps: a glyph on the left, a title
## over a dim line, and a coloured chip on the right. Load it with `load(<this folder>/phone_row.gd)` and call
## `make(...)`; it keeps no state.

## The loader's scrolling list (api/phone.gd `list`), stretched to the full phone width like the game's own lists:
## a ScrollContainer gives a child without the EXPAND flag only its minimum width, which left our rows narrow.
static func list(ui, page: Control) -> VBoxContainer:
	var col: VBoxContainer = ui.list(page)
	var holder := col.get_parent() as Control   # the margin the kit puts around the column
	if holder != null:
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return col


## The loader's back hint (api/phone.gd `back_hint`) held at the bottom: the kit makes it expand, so it split the
## page's spare height with the list and the list ended halfway down. The list takes it all now, as in the game's apps.
static func back_hint(ui) -> Control:
	var hint: Control = ui.back_hint()
	hint.size_flags_vertical = Control.SIZE_SHRINK_END
	return hint


## A section heading for our phone apps (presentation pass, 2026-12-11): the title in the phone's dim colour, and one
## short line of context under it saying what this part of the app is for. Plain labels, no press: it is never a row
## (Button), so nothing that counts an app's rows sees it. `context` may be "". Pass translated text (hood.t).
## centred: the Jobs app's own headings are centred; every other app's sit on the left.
static func section(ui, title_text: String, context_text: String = "", centred := false) -> Control:
	var phone = ui.phone
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title: Label = phone._mono_label(title_text, 13, PhoneWindow.DIM)
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	if centred:
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	if context_text != "":
		var line: Label = phone._mono_label(context_text, 11, PhoneWindow.DIM)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size = Vector2(120, 0)
		line.modulate = Color(1, 1, 1, 0.8)
		line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		if centred:
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(line)
	return phone._padded(box, 4, 10, 4, 2)


## One row in the phone's own list style: glyph, title over a dim line, a coloured chip. on_press may be empty.
static func make(ui, glyph_id: StringName, title_text: String, sub_text: String, chip_text: String, chip_color: Color,
		on_press: Callable) -> Control:
	var phone = ui.phone
	var btn: Button = phone._make_text_button("")
	btn.custom_minimum_size = Vector2(0, 58)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if on_press.is_valid():
		btn.pressed.connect(on_press)
	else:
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := HBoxContainer.new()   # top-left anchors: its size is set from the button below
	line.add_theme_constant_override("separation", 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(line)
	# Size the row's line from the button itself: in this list the anchors alone left it at its minimum width, which
	# squeezed the title and the dim line to nothing.
	var fit := func() -> void:
		line.position = Vector2(10, 0)
		line.size = Vector2(maxf(btn.size.x - 20.0, 0.0), btn.size.y)
	btn.resized.connect(fit)
	btn.ready.connect(fit)
	var glyph = PhoneWindow.GlyphIcon.new()   # an inner class of phone_window.gd
	glyph.glyph = glyph_id
	glyph.custom_minimum_size = Vector2(34, 34)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(glyph)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.custom_minimum_size = Vector2(120, 0)
	words.add_theme_constant_override("separation", 0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(words)
	var title: Label = phone._mono_label(title_text, 15, PhoneWindow.FG)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	words.add_child(title)
	var sub: Label = phone._mono_label(sub_text, 11, PhoneWindow.DIM)
	sub.clip_text = true
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(sub)
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = chip_color
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	chip.add_theme_stylebox_override("panel", sb)
	var chip_label: Label = phone._mono_label(chip_text, 15, Color.BLACK)
	chip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(chip_label)
	line.add_child(chip)
	if on_press.is_valid():
		btn.mouse_entered.connect(func() -> void:
			glyph.ink = Color.BLACK
			glyph.queue_redraw()
			title.add_theme_color_override("font_color", Color.BLACK)
			sub.add_theme_color_override("font_color", Color(0.25, 0.25, 0.22)))
		btn.mouse_exited.connect(func() -> void:
			glyph.ink = PhoneWindow.FG
			glyph.queue_redraw()
			title.add_theme_color_override("font_color", PhoneWindow.FG)
			sub.add_theme_color_override("font_color", PhoneWindow.DIM))
	return btn
