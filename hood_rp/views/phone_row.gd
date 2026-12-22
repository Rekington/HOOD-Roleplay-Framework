extends RefCounted
## The phone's own list row (phone_window.gd `_make_taxi_row`), shared by our phone apps: a glyph on the left, a title
## over a dim line, and a coloured chip on the right. Load it with `load(<this folder>/phone_row.gd)` and call
## `make(...)`; it keeps no state. Below the list row is the phone kit (J55) every converted app is built from: header,
## grid, row, head, para, action, periods, and the measuring they share. Docs: docs/phone_kit.md.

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
	hint.add_to_group(HINT_GROUP)   # hidden while the bottom bar shows its own Back (views/phone_frame.gd)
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


## A label in the phone's title font, as phone_window.gd _mono_label makes them, without needing the phone.
static func number_label(text: String, font_size: int, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", UIThemeLegacy.font_title())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", colour)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The header of a number (J89): a dim line saying what it is, and the number big under it. Its two labels are named
## Caption and Value. Pass translated text.
static func number_head(caption: String, value: String, colour: Color) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part: Array in [["Caption", caption, 14, PhoneWindow.DIM], ["Value", value, 32, colour]]:
		var l := number_label(part[1], part[2], part[3])
		l.name = part[0]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		box.add_child(l)
	return box


## A small number: what it is on the left, the number on the right. Pass translated text.
static func number_row(title_text: String, value: String, colour := Color(0.92, 0.92, 0.86)) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(number_label(title_text, 14, PhoneWindow.DIM))
	var v := number_label(value, 16, colour)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.clip_text = true
	v.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(v)
	return line


## The line graph of a number (views/phone_chart.gd, its header says what `key` and `opts` are). Before that view is
## loaded: the number alone.
static func chart(key: String, opts: Dictionary) -> Control:
	var charts: Variant = Engine.get_meta(&"hood_rp_charts") if Engine.has_meta(&"hood_rp_charts") else null
	if is_instance_valid(charts) and charts is Object:
		return (charts as Object).call(&"chart", key, opts)
	return number_head(String(opts.get("title", "")), str(opts.get("value", "...")), PhoneWindow.FG)


## One row in the phone's own list style: glyph, title over a dim line, a coloured chip. on_press may be empty. Without
## a dim line the row is shorter. Apps not converted to the kit yet are built from these.
static func make(ui, glyph_id: StringName, title_text: String, sub_text: String, chip_text: String, chip_color: Color,
		on_press: Callable) -> Control:
	var phone = ui.phone
	var btn: Button = phone._make_text_button("")
	btn.custom_minimum_size = Vector2(0, 58 if sub_text != "" else 42)
	_boxes(btn, false)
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
	sub.visible = sub_text != ""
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
			_boxes(btn, false)   # the game's hover gives the button its 4 px border back
			glyph.ink = Color.BLACK
			glyph.queue_redraw()
			title.add_theme_color_override("font_color", Color.BLACK)
			sub.add_theme_color_override("font_color", Color(0.25, 0.25, 0.22)))
		btn.mouse_exited.connect(func() -> void:
			_boxes(btn, false)
			glyph.ink = PhoneWindow.FG
			glyph.queue_redraw()
			title.add_theme_color_override("font_color", PhoneWindow.FG)
			sub.add_theme_color_override("font_color", PhoneWindow.DIM))
	return btn


# ------------------------------------------------------------------ the phone kit (J55)
# The pieces every converted app is built from: docs/phone_kit.md says how to use them. Every size here is measured
# with the phone's real font, so a text that doesn't fit makes its button (and every button of its set) taller or
# gives the set fewer columns; nothing is cut and nothing is a size of its own. Pass translated text (hood.t).

const SCREEN_W := 320.0
const MARGIN := 12            # left and right of a screen
const GAP := 8                # between the buttons of a grid
const ROW_GAP := 4            # between the rows of a list
const BORDER := 2
const BORDER_KEY := 3         # a selected button
const PAD_X := 8              # inside a button
const PAD_Y := 6
const CONTENT_W := 288.0      # a column's safe width: the screen less its margins and a scroll bar
const TEXT := 16              # the smallest routine text
const META := 14              # times, versions, things nobody needs to read
const BUTTON := 18
const TITLE := 24
const ROW_H := 36
const BUTTON_H := 44
const ICON := 26              # the glyph of a row, and beside a screen's name
const ICON_BIG := 36          # the glyphs of a board
const CELL_GAP := 4           # between the things of a board
const BAR_H := 4              # the thin progress bar under a row's lines
const BAR_TRACK := Color(0.34, 0.34, 0.31)
const INK_META := &"hood_rp_inks"
const HINT_GROUP := &"hood_rp_back_hint"


static func font() -> Font:
	return UIThemeLegacy.font_title()


## The width of one line of text.
static func text_width(text: String, font_size: int) -> float:
	return ceilf(font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)


## How many lines the text takes in this width, wrapped as a Label with AUTOWRAP_WORD_SMART wraps it.
static func text_lines(text: String, font_size: int, width: float) -> int:
	if text == "":
		return 0
	var p := TextParagraph.new()
	p.width = maxf(width, 1.0)
	p.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	p.add_string(text, font(), font_size)
	return maxi(p.get_line_count(), 1)


static func text_height(text: String, font_size: int, width: float) -> float:
	return ceilf(font().get_height(font_size)) * float(text_lines(text, font_size, width))


## Does every word of the text fit in this width without being broken?
static func words_fit(text: String, font_size: int, width: float) -> bool:
	for word: String in text.split(" ", false):
		if text_width(word, font_size) > width:
			return false
	return true


## A label of the kit: it wraps, it is never cut.
static func label(text: String, font_size: int, colour: Color, centred := false) -> Label:
	var l := number_label(text, font_size, colour)
	l.add_theme_constant_override("line_spacing", 0)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if centred:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## A list column (list(), or the game's own) on the kit's margins and row gap.
static func column(col: VBoxContainer) -> VBoxContainer:
	col.add_theme_constant_override("separation", ROW_GAP)
	var holder := col.get_parent() as MarginContainer
	if holder != null:
		holder.add_theme_constant_override("margin_left", MARGIN)
		holder.add_theme_constant_override("margin_right", MARGIN - 4)
		holder.add_theme_constant_override("margin_top", GAP)
		holder.add_theme_constant_override("margin_bottom", GAP)
	return col


## The one header of a screen: its name, over a thin line. It sits above the scrolling list, not in it. Change the name
## with set_header.
static func header(title_text: String) -> Control:
	var box := VBoxContainer.new()
	box.name = "KitHeader"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	var pad := MarginContainer.new()
	pad.name = "Pad"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["margin_left", "margin_right"]:
		pad.add_theme_constant_override(side, MARGIN)
	pad.add_theme_constant_override("margin_top", 4)
	box.add_child(pad)
	var l := label("", TITLE, PhoneWindow.FG, true)
	l.name = "Title"
	pad.add_child(l)
	var rule := ColorRect.new()
	rule.color = PhoneWindow.OUTLINE
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rule)
	set_header(box, title_text)
	return box


## A long name steps down to 20 and then wraps. With `glyph_id` the thing's glyph stands right before its name.
static func set_header(box: Control, title_text: String, glyph_id := &"", ink := Color(0.92, 0.92, 0.86)) -> void:
	var l := box.get_node_or_null(^"Pad/Title") as Label
	var mark := "%s|%s" % [glyph_id, ink.to_html()] if glyph_id != &"" else ""
	if l == null or (l.text == title_text and String(l.get_meta(&"mark", "")) == mark):
		return
	l.text = title_text
	l.set_meta(&"mark", mark)
	var side := MARGIN + (ICON + GAP if mark != "" else 0)   # on both sides, so the name stays in the middle
	var pad := l.get_parent() as MarginContainer
	for margin: String in ["margin_left", "margin_right"]:
		pad.add_theme_constant_override(margin, side)
	var room := SCREEN_W - side * 2.0
	var size := TITLE if text_width(title_text, TITLE) <= room else 20
	l.add_theme_font_size_override("font_size", size)
	var old := l.get_node_or_null(^"Glyph")
	if old != null:
		l.remove_child(old)
		old.queue_free()
	if mark == "":
		return
	var g := icon(glyph_id, ICON, ink)
	l.add_child(g)
	var half := minf(text_width(title_text, size), room) * 0.5
	g.set_anchors_preset(Control.PRESET_CENTER)
	g.offset_left = -half - GAP - ICON
	g.offset_right = -half - GAP
	g.offset_top = -ICON * 0.5
	g.offset_bottom = ICON * 0.5


## The kit's button look: black with a 2 px border, white under the pointer. `selected` has a 3 px border.
static func frame_box(fill: Color, border: Color, width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = PAD_X
	sb.content_margin_right = PAD_X
	sb.content_margin_top = PAD_Y
	sb.content_margin_bottom = PAD_Y
	return sb


static func _boxes(btn: Button, selected: bool) -> void:
	var rest := frame_box(PhoneWindow.BG, PhoneWindow.FG if selected else PhoneWindow.OUTLINE, BORDER_KEY if selected else BORDER)
	var hot := frame_box(Color.WHITE, Color.WHITE, BORDER)
	btn.add_theme_stylebox_override("normal", rest)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_stylebox_override("disabled", rest)
	for state: String in ["hover", "pressed", "hover_pressed"]:
		btn.add_theme_stylebox_override(state, hot)


## Show a button as the picked one of its list, or not.
static func select(btn: Button, on: bool) -> void:
	_boxes(btn, on)


## An empty button of the kit. What is put in it (hold) turns black while the button is white.
static func bare(on_press: Callable, selected := false) -> Button:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_boxes(btn, selected)
	btn.mouse_entered.connect(func() -> void:
		_ink(btn, true)
		if not btn.disabled:
			Sfx.play_ui(&"ui_phone_hover", -16.0))
	btn.mouse_exited.connect(func() -> void: _ink(btn, false))
	btn.pressed.connect(func() -> void: Sfx.play_ui(&"ui_phone_click", -12.0))
	if on_press.is_valid():
		btn.pressed.connect(on_press)
	return btn


static func _ink(btn: Button, hot: bool) -> void:
	for l: Node in btn.find_children("*", "Label", true, false):
		if not l.has_meta(INK_META):
			l.set_meta(INK_META, (l as Label).get_theme_color(&"font_color"))
		(l as Label).add_theme_color_override("font_color", Color.BLACK if hot else l.get_meta(INK_META))
	for g: Node in btn.find_children("Glyph", "Control", true, false):   # icon()
		if g.has_meta(INK_META):
			g.set(&"ink", Color.BLACK if hot else g.get_meta(INK_META))
			(g as Control).queue_redraw()
	for fill: Node in btn.find_children("BarFill", "ColorRect", true, false):   # bar()
		(fill as ColorRect).color = Color.BLACK if hot else fill.get_meta(INK_META)


## One of the game's own glyphs (ui/hub_tile.gd GLYPHS), in a colour. Its node is named Glyph. In a button it turns
## black with the text.
static func icon(glyph_id: StringName, side: int, ink: Color) -> Control:
	var g = PhoneWindow.GlyphIcon.new()   # an inner class of phone_window.gd
	g.name = "Glyph"
	g.glyph = glyph_id
	g.ink = ink
	g.set_meta(INK_META, ink)
	g.custom_minimum_size = Vector2(side, side)
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


## A thin progress bar: how much of the way is done, 0 to 1.
static func bar(share: float, colour: Color) -> Control:
	var track := ColorRect.new()
	track.name = "Bar"
	track.color = BAR_TRACK
	track.custom_minimum_size = Vector2(0, BAR_H)
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := ColorRect.new()
	fill.name = "BarFill"
	fill.color = colour
	fill.set_meta(INK_META, colour)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(fill)
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fill.anchor_right = clampf(share, 0.0, 1.0)
	fill.offset_right = 0.0
	return track


## Put `inner` into the button and give it the button's room. It hangs on the button's four sides, so it also shrinks
## back: a wrapping text is measured at no width first, which makes it many lines tall for a moment, and a size set by
## hand stayed that tall and pushed the text out of the button.
static func hold(btn: Button, inner: Control) -> void:
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(inner)
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = PAD_X
	inner.offset_top = PAD_Y
	inner.offset_right = -PAD_X
	inner.offset_bottom = -PAD_Y


## How many lines the coloured parts under a title take in this width (they flow left to right).
static func _part_lines(parts: Array, width: float) -> int:
	if parts.is_empty():
		return 0
	var lines := 1
	var x := 0.0
	for part: Array in parts:
		var w := text_width(String(part[0]), TEXT)
		if x > 0.0 and x + float(GAP) + w > width:
			lines += 1
			x = 0.0
		x += w + (float(GAP) if x > 0.0 else 0.0)
	return lines


static func _entry_height(e: Dictionary, width: float) -> float:
	return text_height(String(e.get("title", "")), BUTTON, width) \
		+ float(_part_lines(e.get("parts", []), width)) * ceilf(font().get_height(TEXT))


## Do all entries fit in this many columns: no word broken, no title over two lines, no part wider than the button?
static func _columns_fit(entries: Array, width: float) -> bool:
	for e: Dictionary in entries:
		var title := String(e.get("title", ""))
		if not words_fit(title, BUTTON, width) or text_lines(title, BUTTON, width) > 2:
			return false
		for part: Array in e.get("parts", []):
			if text_width(String(part[0]), TEXT) > width:
				return false
	return true


## What a set of buttons needs: {columns, height, width (inside a button)}. The set is as wide as it can be (3, 2, then
## 1 column) and every button in it is as tall as the tallest one needs.
static func plan(entries: Array, most := 3, width := CONTENT_W) -> Dictionary:
	var columns := clampi(entries.size(), 1, clampi(most, 1, 3))
	var inner := width - PAD_X * 2.0
	while true:
		inner = floorf((width - float(GAP * (columns - 1))) / float(columns)) - PAD_X * 2.0
		if columns == 1 or _columns_fit(entries, inner):
			break
		columns -= 1
	var height := float(BUTTON_H)
	for e: Dictionary in entries:
		height = maxf(height, _entry_height(e, inner) + PAD_Y * 2.0)
	return {"columns": columns, "height": height, "width": inner}


## A grid of buttons of one size. entries: [{id, title, parts: [[text, colour], ...], press: Callable, selected,
## disabled}]; parts is short coloured text under the title. opts: columns (the most, 3), width. The grid's buttons are named
## after their id.
static func grid(entries: Array, opts := {}) -> GridContainer:
	var p := plan(entries, int(opts.get("columns", 3)), float(opts.get("width", CONTENT_W)))
	var g := GridContainer.new()
	g.name = "KitGrid"
	g.columns = int(p["columns"])
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.add_theme_constant_override("h_separation", GAP)
	g.add_theme_constant_override("v_separation", GAP)
	for e: Dictionary in entries:
		var btn := bare(e.get("press", Callable()), bool(e.get("selected", false)))
		if e.has("id"):
			btn.name = String(e["id"]).validate_node_name()
		btn.custom_minimum_size = Vector2(0, float(p["height"]))
		btn.disabled = bool(e.get("disabled", false))
		var words := VBoxContainer.new()
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.add_theme_constant_override("separation", 0)
		var title := label(String(e.get("title", "")), BUTTON, e.get("colour", PhoneWindow.FG), true)
		title.name = "Title"
		words.add_child(title)
		var parts: Array = e.get("parts", [])
		if not parts.is_empty():
			var flow := HFlowContainer.new()
			flow.name = "Parts"
			flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
			flow.alignment = FlowContainer.ALIGNMENT_CENTER
			flow.add_theme_constant_override("h_separation", GAP)
			flow.add_theme_constant_override("v_separation", 0)
			for part: Array in parts:
				var l := number_label(String(part[0]), TEXT, part[1])
				l.add_theme_constant_override("line_spacing", 0)
				flow.add_child(l)
			words.add_child(flow)
		hold(btn, words)
		g.add_child(btn)
	return g


## How a board's things stand: {columns, cell (the width of one)}. All side by side, or three, two or one a line when a
## text is too long.
static func board_plan(cells: Array, width: float) -> Dictionary:
	var columns := maxi(cells.size(), 1)
	var cell := width
	while true:
		cell = floorf((width - float(CELL_GAP * (columns - 1))) / float(columns))
		var fits := true
		for c: Dictionary in cells:
			fits = fits and text_width(String(c.get("text", "")), TEXT) <= cell
		if columns == 1 or fits:
			break
		columns = 3 if columns > 3 else columns - 1
	return {"columns": columns, "cell": cell}


## One full width button over a set of things: its name, and under it every thing as a big glyph over its short text, in
## even columns. cells: [{id, glyph, text, colour}]. Two boards under each other with as many things line up. The things
## are named after their id, under the node Cells.
static func board(title_text: String, cells: Array, on_press: Callable) -> Button:
	var inner := CONTENT_W - PAD_X * 2.0
	var p := board_plan(cells, inner)
	var btn := bare(on_press)
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", CELL_GAP)
	var title := label(title_text, BUTTON, PhoneWindow.FG, true)
	title.name = "Title"
	words.add_child(title)
	var g := GridContainer.new()
	g.name = "Cells"
	g.columns = int(p["columns"])
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.add_theme_constant_override("h_separation", CELL_GAP)
	g.add_theme_constant_override("v_separation", GAP)
	words.add_child(g)
	for c: Dictionary in cells:
		var box := VBoxContainer.new()
		box.name = String(c.get("id", "Cell")).validate_node_name()
		box.custom_minimum_size = Vector2(float(p["cell"]), 0)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 2)
		box.add_child(icon(StringName(String(c.get("glyph", ""))), ICON_BIG, c.get("colour", PhoneWindow.FG)))
		var l := number_label(String(c.get("text", "")), TEXT, c.get("colour", PhoneWindow.FG))
		l.add_theme_constant_override("line_spacing", 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
		g.add_child(box)
	var lines := ceili(float(cells.size()) / float(p["columns"]))
	btn.custom_minimum_size = Vector2(0, text_height(title_text, BUTTON, inner) + CELL_GAP + PAD_Y * 2.0
		+ lines * (ICON_BIG + 2.0 + ceilf(font().get_height(TEXT))) + maxi(lines - 1, 0) * GAP)
	hold(btn, words)
	return btn


## One full width button. It gets taller when its text needs two lines.
static func action(text: String, on_press: Callable, colour := Color(0.92, 0.92, 0.86), selected := false) -> Button:
	var btn := bare(on_press, selected)
	var l := label(text, BUTTON, colour, true)
	l.name = "Title"
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	btn.custom_minimum_size = Vector2(0, maxf(BUTTON_H, text_height(text, BUTTON, CONTENT_W - PAD_X * 2.0) + PAD_Y * 2.0))
	hold(btn, l)
	return btn


## One tight row: what it is on the left, its number or state on the right. With on_press it is a button with a border;
## without it is plain text. A long title wraps and the row grows; a long value goes under the title. `detail` is an
## optional line under both: only for something the player needs (a time, a place), never filler. extra: glyph (one of the
## game's, on the left, with its colour `ink`) and bar (0 to 1: a thin progress bar under the lines).
static func row(title_text: String, value := "", colour := Color(0.92, 0.92, 0.86), on_press := Callable(),
		detail := "", extra := {}) -> Control:
	var pressable := on_press.is_valid()
	var glyph_id := StringName(String(extra.get("glyph", "")))
	var ink: Color = extra.get("ink", PhoneWindow.FG)
	var inner := CONTENT_W - (PAD_X * 2.0 if pressable else 0.0) - (float(ICON + GAP) if glyph_id != &"" else 0.0)
	var high := ceilf(font().get_height(TEXT))
	var title := label(title_text, TEXT, PhoneWindow.FG)
	title.name = "Title"
	var words := VBoxContainer.new()
	words.name = "Words"
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var height := 0.0
	var value_w := text_width(value, TEXT) + 1.0
	var beside := inner - value_w - float(GAP)
	if value == "":
		height = text_height(title_text, TEXT, inner)
		words.add_child(title)
	elif value_w <= inner * 0.6 and words_fit(title_text, TEXT, beside) and text_lines(title_text, TEXT, beside) <= 2:
		height = text_height(title_text, TEXT, beside)
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_constant_override("separation", GAP)
		line.add_child(title)
		var v := number_label(value, TEXT, colour)
		v.name = "Value"
		v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(v)
		words.add_child(line)
	else:
		height = text_height(title_text, TEXT, inner) + text_height(value, TEXT, inner)
		words.add_child(title)
		var under := label(value, TEXT, colour)
		under.name = "Value"
		words.add_child(under)
	if detail != "":
		height += text_height(detail, TEXT, inner)
		var d := label(detail, TEXT, PhoneWindow.DIM)
		d.name = "Detail"
		words.add_child(d)
	if extra.has("bar"):
		var pad := MarginContainer.new()
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pad.add_theme_constant_override("margin_top", BAR_H)
		pad.add_child(bar(float(extra["bar"]), ink))
		words.add_child(pad)
		height += BAR_H * 2.0
	var body: Control = words
	if glyph_id != &"":
		body = HBoxContainer.new()
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_theme_constant_override("separation", GAP)
		body.add_child(icon(glyph_id, ICON, ink))
		body.add_child(words)
		height = maxf(height, ICON)
	if not pressable:
		body.custom_minimum_size = Vector2(0, maxf(height, high))
		return body
	var btn := bare(on_press)
	btn.custom_minimum_size = Vector2(0, maxf(ROW_H, height + PAD_Y * 2.0))
	hold(btn, body)
	return btn


## The name of a part of a screen.
static func head(text: String) -> Control:
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_top", GAP)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l := label(text, TEXT, PhoneWindow.DIM)
	l.name = "Title"
	pad.add_child(l)
	return pad


## A line or two of plain text: an explanation, or what to do when a screen is empty.
static func para(text: String, colour := Color(0.92, 0.92, 0.86), centred := false) -> Label:
	return label(text, TEXT, colour, centred)


## A question with a screen of its own: big ARE YOU SURE?, a few plain lines, then YES and NO side by side (nodes Yes and
## No). The app puts what it is about in its header and lets Back do what on_no does. Nothing happens before YES is tapped.
## words: {ask, yes, no}, already translated. offer: {text, press}: another way to get there, one row under the buttons.
static func question(list: VBoxContainer, words: Dictionary, lines: Array, on_yes: Callable, on_no: Callable,
		offer := {}) -> void:
	var big := label(String(words["ask"]), TITLE, PhoneWindow.FG, true)
	big.name = "Question"
	list.add_child(big)
	for line: String in lines:
		list.add_child(para(line, PhoneWindow.FG, true))
	list.add_child(grid([{"id": "Yes", "title": String(words["yes"]), "press": on_yes, "colour": Color(0.36, 0.86, 0.46)},
		{"id": "No", "title": String(words["no"]), "press": on_no, "colour": Color(0.86, 0.33, 0.30)}], {"columns": 2}))
	if not offer.is_empty():
		list.add_child(row(String(offer["text"]), "", PhoneWindow.FG, offer["press"]))


## The period selector of a graph. on_pick(period). show_period(selector, period) says which one is on.
static func periods(all: Array, on_pick: Callable) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.name = "Periods"
	line.add_theme_constant_override("separation", GAP)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for p: String in all:
		var b := Button.new()
		b.text = p
		b.set_meta(&"period", p)
		b.focus_mode = Control.FOCUS_NONE
		b.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
		b.custom_minimum_size = Vector2(0, ROW_H)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.add_theme_font_override("font", font())
		b.add_theme_font_size_override("font_size", TEXT)
		b.pressed.connect(func() -> void:
			Sfx.play_ui(&"ui_phone_click", -12.0)
			on_pick.call(p))
		line.add_child(b)
	return line


## The period in use is white with black text, as the phone's own buttons under the pointer.
static func show_period(line: HBoxContainer, period: String) -> void:
	for b: Node in line.get_children():
		if not b is Button:
			continue
		var on := String(b.get_meta(&"period", "")) == period
		if b.has_meta(&"on") and bool(b.get_meta(&"on")) == on:
			continue
		b.set_meta(&"on", on)
		var ink: Color = Color.BLACK if on else PhoneWindow.FG
		for what: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color",
				"font_focus_color"]:
			(b as Button).add_theme_color_override(what, ink)
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var fill: Color = PhoneWindow.FG if on else (PhoneWindow.BG if state == "normal" else Color(0.22, 0.22, 0.2))
			var sb := frame_box(fill, PhoneWindow.FG if on else PhoneWindow.DIM, BORDER)
			sb.content_margin_left = 0
			sb.content_margin_right = 0
			sb.content_margin_top = 0
			sb.content_margin_bottom = 0
			(b as Button).add_theme_stylebox_override(state, sb)
