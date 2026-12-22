extends Node
## HOOD 2000: the kit. The colours, sizes, fonts, edges and pieces every program of our computers is made of, so that all of
## them look and work the same. os_shell.gd is this with the desktop on top: a program calls it `os`. A program never draws
## its own buttons, fields or lists; a piece that is missing is added here. MIT License, Copyright (c) 2026 Rekington.
## The law for every number: docs/hood_2000_style.md 2 to 6. How to use it: docs/computer_kit.md.
##
## Fonts (SIL OFL 1.1, assets/fonts with their licences): Pixelify Sans for everything, IBM Plex Mono for numbers, VT323 for
## terminal lines. A font that does not load is replaced by the game's own.

const SCREEN := Vector2i(800, 634)     # the picture on the glass (computer_item.gd SCREEN_SIZE)
const MARGIN := 8
const MOVE := 0.14                     # seconds every movement takes; none with the game's "UI juice" off
const SOUND := -20.0
const CLICK := -22.0
const FONTS := {"main": "PixelifySans.ttf", "table": "IBMPlexMono-Regular.ttf", "terminal": "VT323-Regular.ttf"}
const TIP_META := &"hood_rp_tip"
const FOCUS_META := &"hood_rp_focus"   # how the dotted focus goes round a control: "text", "row", "none"

const PANEL := Color("d4d0c8")
const FACE_LIGHT := Color("e1ded8")
const LIGHT := Color("ffffff")
const SHADE := Color("85817a")
const DARK := Color("403e3a")
const CONTENT := Color("f7f5ef")
const CONTENT_ALT := Color("eae7de")
const PAGE := Color("f4f1e8")
const TEXT := Color("151515")
const TEXT_OFF := Color("5c5851")      # 4.6 to 1 on PANEL (style sheet 23.10)
const DISABLED := Color("85817a")
const DISABLED_SHADOW := Color("ffffff")
const GOOD := Color("1d5c2a")
const BAD := Color("8c1c13")
const LINK := Color("1a4aa8")
const LINK_SEEN := Color("5a2f8a")
const TIP := Color("fdf8d8")
const TITLE_OFF_FROM := Color("6f6b64")
const TITLE_OFF_TO := Color("a9a59c")
const TITLE_OFF_TEXT := Color("e4e1da")
const LABEL_SHADOW := Color("000000")
const BIOS_BACK := Color("000000")
const BIOS_TEXT := Color("58d8a0")
const CMD_BACK := Color("0c0c0c")

## Every size that Large Text changes: os.m("row"). The second column is Large Text (style sheet 5.10).
const METRICS := {
	"bar": [36, 42], "title": [25, 31], "title_icon_y": [7, 10], "title_right": [84, 102], "title_w": [24, 30],
	"title_h": [21, 27], "menu_bar": [24, 30], "tools": [46, 52], "tools_slim": [30, 36], "button_slim": [24, 30],
	"status": [24, 30], "min_w": [320, 384], "min_h": [220, 264], "cascade": [24, 30],
	"menu_row": [24, 30], "menu_wide": [160, 192], "menu_arrow": [14, 18],
	"start_w": [94, 112], "start_h": [28, 34], "grip_x": [100, 118], "quick_x": [108, 126], "quick_w": [24, 28],
	"quick_h": [24, 30], "split_x": [208, 242], "tasks_x": [214, 250], "tasks_end": [636, 628], "task_max": [150, 180],
	"task_min": [48, 56], "tray_x": [640, 632], "tray_w": [156, 164], "clock_w": [52, 64],
	"start_wide": [240, 288], "start_banner": [28, 34], "start_row": [36, 42], "start_row_small": [24, 30],
	"button_h": [38, 44], "button_w": [120, 144], "dialog_w": [100, 120], "dialog_h": [32, 38],
	"check_row": [24, 30], "field": [30, 36], "drop_w": [20, 24], "drop_h": [26, 32], "caret": [1, 2],
	"tab_h": [28, 34], "tab_pad": [10, 12], "head": [26, 32], "row": [24, 30], "tree_row": [20, 26], "tree_in": [16, 20],
	"group_top": [22, 26], "group_line": [8, 9], "progress": [20, 24], "scroll": [16, 20],
	"box_w": [384, 460], "balloon_w": [260, 312], "switch": [56, 64],
	"cell_w": [80, 96], "cell_h": [76, 84], "cell_icon": [24, 32], "label_w": [76, 92], "label_line": [16, 19],
	"cols": [7, 6], "rows": [7, 6],
}
const TEXT_PLUS := 3                   # Large Text: every size but the splash name

var hood
var net: Node
var look := {}                         # the scheme's row (registry.gd SCHEMES)
var scheme := ""
var mute := false
var volume := 75                       # of 100; 75 is as loud as the sounds were made
var large := false                     # the Large Text tick, with every scheme
var _dir := ""                         # hood_rp/computer
var _fonts := {}
var _glyphs                            # glyphs.gd
var _styles := {}                      # made once: "<what>|<colour>" -> StyleBox


func kit_setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_dir = (get_script() as Script).resource_path.get_base_dir()
	_glyphs = (load(_dir.path_join("glyphs.gd")) as Script).new()


# ------------------------------------------------------------------ sizes and type

## A size out of METRICS, for the text size that is set.
func m(what: String) -> float:
	return float((METRICS[what] as Array)[1 if large else 0])


## On a control: files let go over it go into this folder.
const FOLDER_META := &"folder"


## A sound of the computer, as loud as its speaker is set.
func sound(id: StringName, db: float) -> void:
	if not mute:
		Sfx.play_ui(id, db + linear_to_db(clampf(volume, 5.0, 100.0) / 75.0))


## A text size: what it is normally, 3 more with Large Text.
func fs(size: int) -> int:
	return size + (TEXT_PLUS if large else 0)


func font(which: String) -> Font:
	if _fonts.has(which):
		return _fonts[which]
	if which == "bold":
		var bold := FontVariation.new()
		bold.base_font = font("main")
		bold.variation_opentype = {"wght": 700}
		_fonts[which] = bold
		return bold
	var path := _dir.get_base_dir().path_join("assets/fonts").path_join(String(FONTS[which]))
	var out: Font = UITheme.font_body()
	var ok := false
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() > 0:
		var file := FontFile.new()
		file.data = bytes
		file.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		file.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		ok = file.get_font_name() != ""
		if ok:
			out = file
	if not ok:
		hood.log_info("computers: font %s did not load, using the game's" % String(FONTS[which]), "hood_rp")
	_fonts[which] = out
	return out


## The game's own setting for lively menus: off means nothing here moves either.
func lively() -> bool:
	return Juicy.enabled()


# ------------------------------------------------------------------ edges

## Raised, or pressed with `sunk`: buttons, scroll buttons, task buttons. Any other sunk face is a field.
func bevel(face: Color, sunk: bool) -> StyleBoxTexture:
	return _edged(face, ("pressed" if face == PANEL else "field") if sunk else "raised")


## A held or lit button in any colour.
func pressed_box(face: Color) -> StyleBoxTexture:
	return _edged(face, "pressed")


## A window, a menu, a dialog: flatter than a button.
func frame() -> StyleBoxTexture:
	return _edged(PANEL, "window")


## A white (or other) field, sunk by two lines.
func field_box(face := LIGHT) -> StyleBoxTexture:
	return _edged(face, "field")


## One line: sunk for status panes and quiet frames, raised for a tool button under the mouse.
func thin(face: Color, sunk: bool) -> StyleBoxTexture:
	return _edged(face, "status" if sunk else "thin")


## The kinds of style sheet 3, outer line first: [top left], [bottom right].
func _edged(face: Color, kind: String) -> StyleBoxTexture:
	var key := "%s|%s" % [face.to_html(), kind]
	if _styles.has(key):
		return _styles[key]
	var inner := FACE_LIGHT if face == PANEL else face.lightened(0.3)
	var lines: Array = {
		"raised": [[LIGHT, inner], [DARK, SHADE]],
		"pressed": [[DARK, SHADE], [LIGHT, FACE_LIGHT]],
		"window": [[FACE_LIGHT, LIGHT], [DARK, SHADE]],
		"field": [[SHADE, DARK], [LIGHT, PANEL]],
		"status": [[SHADE], [LIGHT]],
		"thin": [[LIGHT], [SHADE]],
	}[kind]
	var lit: Array = lines[0]
	var dim: Array = lines[1]
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(face)
	for line: int in lit.size():
		for i: int in range(line, 12 - line):
			img.set_pixel(i, 11 - line, dim[line])
			img.set_pixel(11 - line, i, dim[line])
		for i: int in range(line, 11 - line):
			img.set_pixel(i, line, lit[line])
			img.set_pixel(line, i, lit[line])
	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(img)
	box.set_texture_margin_all(3)
	var push := 1.0 if kind == "pressed" or kind == "status" else 0.0   # what is pressed moves a pixel
	box.content_margin_left = 8 + push
	box.content_margin_right = 8 - push
	box.content_margin_top = 3 + push
	box.content_margin_bottom = 3 - push
	_styles[key] = box
	return box


## A plain coloured box. Shared: don't change the one you get.
func flat(color: Color) -> StyleBoxFlat:
	var key := "flat|" + color.to_html()
	if not _styles.has(key):
		var box := StyleBoxFlat.new()
		box.bg_color = color
		_styles[key] = box
	return _styles[key]


## A flat face with one dark line round it: drop lists and tool tips.
func lined(face: Color, line := DARK) -> StyleBoxFlat:
	var key := "lined|%s|%s" % [face.to_html(), line.to_html()]
	if not _styles.has(key):
		var box := StyleBoxFlat.new()
		box.bg_color = face
		box.border_color = line
		box.set_border_width_all(1)
		_styles[key] = box
	return _styles[key]


## The blocks of a progress bar: 8 wide, 2 apart, in whole blocks (Blocks draws them).
class Blocks extends ProgressBar:
	var ink := Color.BLACK

	func _draw() -> void:
		var share := (value - min_value) / maxf(max_value - min_value, 0.0001)
		var room := floori((size.x - 6.0 + 2.0) / 10.0)
		for i: int in floori(room * clampf(share, 0.0, 1.0) + 0.001):
			draw_rect(Rect2(3 + i * 10, 3, 8, size.y - 6.0), ink)


## A group box: an etched line with its title in it.
class Group extends MarginContainer:
	var text := ""
	var type: Font
	var type_size := 15
	var line := 8.0
	var face := Color.WHITE
	var ink := Color.BLACK

	func _draw() -> void:
		draw_rect(Rect2(1.5, line + 1.5, size.x - 2.0, size.y - line - 2.0), LIGHT, false, 1.0)
		draw_rect(Rect2(0.5, line + 0.5, size.x - 2.0, size.y - line - 2.0), SHADE, false, 1.0)
		if text != "" and type != null:
			var wide := type.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, type_size).x
			draw_rect(Rect2(6, line - 2.0, wide + 8, 5), face)
			draw_string(type, Vector2(10, line + 5.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, type_size, ink)


## An etched line: between groups, above the buttons of a dialog. Upright when it is higher than wide.
class Etched extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(2, 2)

	func _draw() -> void:
		if size.y > size.x:
			draw_rect(Rect2(0, 0, 1, size.y), SHADE)
			draw_rect(Rect2(1, 0, 1, size.y), LIGHT)
		else:
			draw_rect(Rect2(0, 0, size.x, 1), SHADE)
			draw_rect(Rect2(0, 1, size.x, 1), LIGHT)


## A folder tab. The open one is 2 taller, joined to what is under it, and drawn over its neighbours.
class Tab extends Button:
	var lit := false

	func _draw() -> void:
		var top := 0.0 if lit else 2.0
		var low := size.y
		draw_rect(Rect2(0, top + 2.0, 1, low - top - 2.0), LIGHT)
		draw_rect(Rect2(1, top + 1.0, 1, 1), LIGHT)
		draw_rect(Rect2(2, top, size.x - 4.0, 1), LIGHT)
		draw_rect(Rect2(1, top + 2.0, 1, low - top - 2.0), FACE_LIGHT)
		draw_rect(Rect2(2, top + 1.0, size.x - 4.0, 1), FACE_LIGHT)
		draw_rect(Rect2(size.x - 1.0, top + 2.0, 1, low - top - 2.0), DARK)
		draw_rect(Rect2(size.x - 2.0, top + 1.0, 1, low - top - 1.0), SHADE)
		if not lit:   # the page's own top edge runs under the others
			draw_rect(Rect2(0, low - 2.0, size.x, 1), LIGHT)
			draw_rect(Rect2(0, low - 1.0, size.x, 1), FACE_LIGHT)


# ------------------------------------------------------------------ pieces for programs

func button(text: String, on_press: Callable, size_min := Vector2(120, 38)) -> Button:
	return _dress(Button.new(), text, on_press, size_min)


func _dress(b: Button, text: String, on_press: Callable, size_min: Vector2) -> Button:
	if large and size_min.x >= 60.0:   # programs write their normal sizes; Large Text makes them larger here
		size_min = (size_min * 1.2).floor()
	elif large and size_min.y >= 30.0:
		size_min.y += 6.0
	b.text = text
	b.custom_minimum_size = size_min
	b.size = size_min
	b.focus_mode = Control.FOCUS_ALL
	b.clip_text = true
	b.button_down.connect(func() -> void: sound(&"ui_phone_click", CLICK))
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


## The button of a message box or a dialog. `first`: the one Enter presses, with its dark line.
func dialog_button(text: String, on_press: Callable, first := false) -> Button:
	var b := button(text, on_press, Vector2(100, 32))
	b.custom_minimum_size = Vector2(m("dialog_w"), m("dialog_h"))
	if first:
		b.draw.connect(func() -> void:
			b.draw_rect(Rect2(Vector2(-0.5, -0.5), b.size + Vector2.ONE), TEXT, false, 1.0))
	return b


## A flat button of a tools row: its edge shows only under the mouse.
func tool_button(picture: String, text: String, on_press: Callable, hint := "") -> Button:
	var high := m("button_slim")
	var b := button(text, on_press, Vector2(high, high))
	b.clip_text = false
	b.custom_minimum_size = Vector2(high, high)
	if picture != "":
		b.icon = icon(picture, 16)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if text == "" else HORIZONTAL_ALIGNMENT_LEFT
	flat_button(b, 4)
	if hint != "":
		tip(b, hint)
	return b


func flat_button(b: Button, pad: int) -> void:
	for row: Array in [[&"normal", null], [&"hover", false], [&"pressed", true], [&"hover_pressed", true], [&"disabled", null]]:
		var box: StyleBox = StyleBoxEmpty.new() if row[1] == null else thin(PANEL, row[1]).duplicate()
		var push := 1.0 if row[1] == true else 0.0
		box.content_margin_left = pad + push
		box.content_margin_right = pad - push
		box.content_margin_top = push
		box.content_margin_bottom = 0
		b.add_theme_stylebox_override(row[0], box)


## A button with a drawn mark (glyphs.gd Mark).
func mark_button(mark: String, on_press: Callable, size_min: Vector2, text := "") -> Button:
	var b: Button = _glyphs.Mark.new()
	b.set(&"mark", mark)
	return _dress(b, text, on_press, size_min)


## A check box with its words. tick() sets it; a press only calls `on_press`: the server's answer ticks it.
func check(text: String, on_press: Callable, size_min := Vector2(120, 24)) -> Button:
	return _choice("check", text, on_press, size_min)


## One of a few, in a group box. radios() makes a whole set.
func radio(text: String, on_press: Callable, size_min := Vector2(120, 24)) -> Button:
	return _choice("radio", text, on_press, size_min)


func _choice(mark: String, text: String, on_press: Callable, size_min: Vector2) -> Button:
	var b := mark_button(mark, on_press, size_min, text)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.set_meta(FOCUS_META, "text")
	for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var box := StyleBoxEmpty.new()
		box.content_margin_left = 22
		b.add_theme_stylebox_override(part, box)
	return b


func tick(box: Button, on: bool) -> void:
	if bool(box.get(&"on")) != on:
		box.set(&"on", on)
		box.queue_redraw()


## A column of radios "Pick_<id>" of which one is chosen. options: [[id, text]] or [[id, text, why it is greyed]].
func radios(options: Array, now: String, on_pick: Callable) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Radios"
	box.add_theme_constant_override(&"separation", 0)
	for option: Array in options:
		var id := String(option[0])
		var b := radio(String(option[1]), Callable())
		b.name = "Pick_" + id
		tick(b, id == now)
		box.add_child(b)
		b.pressed.connect(func() -> void:
			for other: Node in box.get_children():
				if other is Button:
					tick(other as Button, other == b)
			on_pick.call(id))
		if option.size() > 2 and String(option[2]) != "":
			b.disabled = true
			var why := label(String(option[2]), 15, DISABLED)
			why.name = "Why_" + id
			box.add_child(why)
	return box


## A field that opens a list to pick from. options: [[id, text]]; `on_pick` gets the id.
func drop(options: Array, now: String, on_pick: Callable, wide := 150) -> Button:
	var b := mark_button("drop", Callable(), Vector2(wide, 30))
	b.custom_minimum_size.y = m("field")
	b.set(&"arrow", Vector2(m("drop_w"), m("drop_h")))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box := field_box().duplicate() as StyleBoxTexture
	box.content_margin_left = 6
	box.content_margin_right = m("drop_w") + 4
	for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		b.add_theme_stylebox_override(part, box)
	var off := field_box(PANEL).duplicate() as StyleBoxTexture
	off.content_margin_left = 6
	b.add_theme_stylebox_override(&"disabled", off)
	b.set_meta(&"now", now)
	for option: Array in options:
		if String(option[0]) == now:
			b.text = String(option[1])
	b.pressed.connect(func() -> void:
		open_list(b, options, String(b.get_meta(&"now")), func(id: String) -> void:
			b.set_meta(&"now", id)
			for option: Array in options:
				if String(option[0]) == id:
					b.text = String(option[1])
			on_pick.call(id)))
	return b


## The list under a drop down; os_shell.gd opens it.
func open_list(_under: Control, _options: Array, _now: String, _on_pick: Callable) -> void:
	pass


## One button of a row of tabs; lit: the open one.
func light_tab(b: Button, lit: bool) -> void:
	b.set(&"lit", lit)
	b.queue_redraw()


## Tabs: a row of folder tabs "Tab_<id>" of which one is lit. options: [[id, text]]; `on_pick` gets the id.
func tabs(options: Array, now: String, on_pick: Callable) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.name = "Tabs"
	line.set_meta(PadNav.TABS_META, true)
	line.size_flags_vertical = Control.SIZE_SHRINK_END
	line.add_theme_constant_override(&"separation", 0)
	for option: Array in options:
		var id := String(option[0])
		var b: Button = _dress(Tab.new(), String(option[1]), Callable(), Vector2(20, 30))
		b.clip_text = false
		b.custom_minimum_size = Vector2(0, m("tab_h") + 2.0)
		b.name = "Tab_" + id
		for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			var box := StyleBoxEmpty.new()
			box.content_margin_left = m("tab_pad")
			box.content_margin_right = m("tab_pad")
			b.add_theme_stylebox_override(part, box)
		b.pressed.connect(func() -> void:
			for other: Node in line.get_children():
				light_tab(other as Button, other == b)
			on_pick.call(id))
		light_tab(b, id == now)
		line.add_child(b)
	return line


## A frame with a title round whatever is put in it.
func group(text: String) -> MarginContainer:
	var g := Group.new()
	g.text = text
	g.type = font("main")
	g.type_size = fs(15)
	g.line = m("group_line")
	g.face = PANEL
	g.ink = TEXT
	g.add_theme_constant_override(&"margin_left", 10)
	g.add_theme_constant_override(&"margin_right", 10)
	g.add_theme_constant_override(&"margin_top", int(m("group_top")))
	g.add_theme_constant_override(&"margin_bottom", 8)
	return g


func etched() -> Control:
	return Etched.new()


## The phone's graph of a number (views/phone_chart.gd) in a black sunk field. Only for numbers this player may know: the
## server checks that again and otherwise there is "No history yet".
func graph(key: String, opts: Dictionary) -> Control:
	var field := PanelContainer.new()
	field.name = "Graph"
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.add_theme_stylebox_override(&"panel", field_box(Color.BLACK))
	var rows: GDScript = load(_dir.get_base_dir().path_join("views/phone_row.gd"))
	field.add_child(rows.chart(key, opts))
	return field


func progress(size_min := Vector2(200, 20)) -> ProgressBar:
	var bar := Blocks.new()
	bar.name = "Bar"
	bar.ink = look["select"]
	bar.show_percentage = false
	bar.step = 0.01
	bar.custom_minimum_size = Vector2(size_min.x, m("progress"))
	bar.size = bar.custom_minimum_size
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override(&"background", field_box())
	bar.add_theme_stylebox_override(&"fill", StyleBoxEmpty.new())
	return bar


## A line to type in, with the computer's own clipboard (os_field.gd). on_enter gets the text.
func field(text := "", on_enter := Callable(), wide := 200) -> LineEdit:
	var f: LineEdit = (load(_dir.path_join("os_field.gd")) as GDScript).Line.new()
	f.set(&"os", self)
	f.text = text
	f.custom_minimum_size = Vector2(wide, m("field"))
	if on_enter.is_valid():
		f.text_submitted.connect(on_enter)
	return f


## The same over many lines.
func memo(text := "") -> TextEdit:
	var f: TextEdit = (load(_dir.path_join("os_field.gd")) as GDScript).Memo.new()
	f.set(&"os", self)
	f.text = text
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return f


## The list of rows every program uses (table.gd). cols: [{title, wide, right, fixed}].
func table(cols: Array, can_pick: bool, empty_text: String) -> VBoxContainer:
	var t: VBoxContainer = (load(_dir.path_join("table.gd")) as Script).new()
	t.name = "Table"
	t.call(&"setup", self, cols, can_pick, empty_text)
	return t


## A tree of rows (os_tree.gd). rows: [{id, text, icon, rows, open}].
func tree(rows: Array, on_pick: Callable) -> Control:
	var t: Control = (load(_dir.path_join("os_tree.gd")) as Script).new()
	t.name = "Tree"
	t.call(&"setup", self, on_pick)
	t.call(&"set_rows", rows)
	return t


## A picture by its id (glyphs.gd). 16, 32, 48, 64 or 96.
func icon(id: String, px := 32) -> Texture2D:
	return _glyphs.icon(id, px, look.get("accent", LIGHT))


func icon_picked(id: String, px := 32) -> Texture2D:
	return _glyphs.picked(id, px, look["accent"], look["select"])


func icon_off(id: String, px := 16) -> Texture2D:
	return _glyphs.icon(id, px, look["accent"], "off")


func label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override(&"font_size", fs(font_size))
	l.add_theme_color_override(&"font_color", color)
	return l


func bold(text: String, font_size: int, color: Color) -> Label:
	var l := label(text, font_size, color)
	l.add_theme_font_override(&"font", font("bold"))
	return l


## Words that show when the mouse rests on a control, 2 to 4 of them.
func tip(on: Control, text: String) -> void:
	on.set_meta(TIP_META, text)


## A picture that takes no clicks.
func picture(id: String, px: int, at := Vector2.ZERO) -> TextureRect:
	var t := TextureRect.new()
	t.texture = icon(id, px)
	t.position = at
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func rect(node_name: String, at: Rect2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.name = node_name
	r.position = at.position
	r.size = at.size
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# ------------------------------------------------------------------ the theme

func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font("main")
	t.default_font_size = fs(16)
	var up := bevel(PANEL, false)
	for part: StringName in [&"normal", &"hover", &"disabled"]:   # the mouse over it changes nothing: it is 2000
		t.set_stylebox(part, &"Button", up)
	for part: StringName in [&"pressed", &"hover_pressed"]:
		t.set_stylebox(part, &"Button", bevel(PANEL, true))
	t.set_stylebox(&"focus", &"Button", StyleBoxEmpty.new())     # the shell draws the focus (os_focus.gd)
	for key: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color",
			&"font_hover_pressed_color"]:
		t.set_color(key, &"Button", TEXT)
	t.set_color(&"font_disabled_color", &"Button", DISABLED)
	for type: StringName in [&"LineEdit", &"TextEdit"]:
		var box := field_box().duplicate() as StyleBoxTexture
		box.content_margin_left = 6
		box.content_margin_right = 6
		var off := field_box(PANEL).duplicate() as StyleBoxTexture
		off.content_margin_left = 6
		t.set_stylebox(&"normal", type, box)
		t.set_stylebox(&"read_only", type, off)
		t.set_stylebox(&"focus", type, StyleBoxEmpty.new())
		t.set_color(&"font_color", type, TEXT)
		t.set_color(&"font_uneditable_color", type, TEXT)
		t.set_color(&"font_readonly_color", type, TEXT)
		t.set_color(&"font_placeholder_color", type, TEXT_OFF)
		t.set_color(&"caret_color", type, TEXT)
		t.set_color(&"selection_color", type, look["select"])
		t.set_color(&"font_selected_color", type, look["select_text"])
		t.set_constant(&"caret_width", type, int(m("caret")))
	t.set_color(&"font_color", &"Label", TEXT)
	t.set_stylebox(&"panel", &"ScrollContainer", StyleBoxEmpty.new())
	for type: StringName in [&"VScrollBar", &"HScrollBar"]:
		_scroll_theme(t, type)
	return t


## Both bars: 16 wide, raised buttons and thumb on a checkered track.
func _scroll_theme(t: Theme, type: StringName) -> void:
	var wide := int(m("scroll"))
	var upright := type == &"VScrollBar"
	var check_img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	for x: int in 2:
		for y: int in 2:
			check_img.set_pixel(x, y, LIGHT if (x + y) % 2 == 0 else PANEL)
	var track := StyleBoxTexture.new()
	track.texture = ImageTexture.create_from_image(check_img)
	track.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	track.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	track.set_content_margin_all(0)
	if upright:
		track.content_margin_left = wide * 0.5
		track.content_margin_right = wide * 0.5
	else:
		track.content_margin_top = wide * 0.5
		track.content_margin_bottom = wide * 0.5
	for part: StringName in [&"scroll", &"scroll_focus"]:
		t.set_stylebox(part, type, track)
	var thumb := bevel(PANEL, false).duplicate() as StyleBoxTexture
	thumb.set_content_margin_all(4)
	for part: StringName in [&"grabber", &"grabber_highlight", &"grabber_pressed"]:
		t.set_stylebox(part, type, thumb)
	for row: Array in [[&"increment", true], [&"decrement", false]]:
		for state_name: String in ["", "_highlight", "_pressed"]:
			t.set_icon(StringName(String(row[0]) + state_name), type, arrow(wide, upright, bool(row[1]), state_name == "_pressed"))


## A raised button with a 7 by 4 triangle: the ends of a scroll bar.
func arrow(wide: int, upright: bool, onward: bool, sunk: bool) -> ImageTexture:
	var img := Image.create(wide, wide, false, Image.FORMAT_RGBA8)
	img.fill(PANEL)
	var lines := [[DARK, SHADE], [LIGHT, FACE_LIGHT]] if sunk else [[LIGHT, FACE_LIGHT], [DARK, SHADE]]
	for line: int in 2:
		for i: int in range(line, wide - line):
			img.set_pixel(i, wide - 1 - line, lines[1][line])
			img.set_pixel(wide - 1 - line, i, lines[1][line])
		for i: int in range(line, wide - 1 - line):
			img.set_pixel(i, line, lines[0][line])
			img.set_pixel(line, i, lines[0][line])
	var at := wide / 2 - 4 + (1 if sunk else 0)
	for i: int in 4:
		for k: int in 7 - i * 2:
			var along := i if onward else 3 - i
			var spot := Vector2i(at + i + k, at + 2 + along) if upright else Vector2i(at + 2 + along, at + i + k)
			img.set_pixelv(spot, TEXT)
	return ImageTexture.create_from_image(img)
