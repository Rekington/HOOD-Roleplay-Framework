extends RefCounted
## HOOD 2000, F2.8 wave 2: each site of HOOD Browser in a ready made look of its own, built from one set of parts (masthead
## with a drawn logo, menu, breadcrumb, headings, rows, notices, forms, footer). The server names the look of a page in its
## answer (`site`, modules/webnet.gd site_of, only while the switch `site_looks` is on); a page without one is drawn as before
## by web_blocks.gd. Every picture is drawn here by code, never a photo. MIT License, Copyright (c) 2026 Rekington.
## Docs: docs/site_looks.md (the colours, their measured contrast, each site's age).

## The words on a light site, and on the dark one. Each reads at 4.5 to 1 or better on its page and its stripes.
const INK := {"ink": Color("151515"), "dim": Color("66625b"), "link": Color("1a4aa8"), "seen": Color("542b70"), "good": Color("1d5c2a"),
	"bad": Color("8c1c13"), "line": Color("5a5a5a"), "head": Color("ffffff")}
const DARK_INK := {"ink": Color("f2f2e8"), "dim": Color("c9d8e8"), "link": Color("a9c9ff"), "seen": Color("d8c4e8"), "good": Color("a7d5ad"),
	"bad": Color("ffb6ac"), "line": Color("8c969e"), "head": Color("f2f2e8")}
## name ("" for no masthead), its short line, page, masthead and second colour, the menu ("tabs", "left" or "none"), the headings
## ("strip", "rule" or "etched"), striped rows, the footer's line. The older a site, the plainer its parts.
const LOOKS := {
	"start": {"name": "HOOD.Net Start", "line": "Brookhatten's own network", "page": Color("f4f1e8"), "mast": Color("173d63"), "second": Color("dce5ed"),
		"menu": "tabs", "heads": "rule", "stripes": true, "foot": "Best seen at 800 x 600."},
	"bank": {"name": "First Midtown Bank", "line": "Serving Brookhatten since 1921", "page": Color("f1f3f2"), "mast": Color("174b43"), "second": Color("dce8e3"),
		"menu": "tabs", "heads": "strip", "stripes": false, "foot": "Money moves at an ATM or the bank counter."},
	"exchange": {"name": "Brookhatten Stock Exchange", "line": "Prices of the market day", "page": Color("eef2f5"), "mast": Color("203e59"), "second": Color("d7e1e9"),
		"menu": "tabs", "heads": "strip", "stripes": true, "foot": "Figures for information only.", "updown": true},
	"market": {"name": "The Market", "line": "Buy and sell across the city", "page": Color("fff5df"), "mast": Color("70420b"), "second": Color("f0dfb7"),
		"menu": "tabs", "heads": "rule", "stripes": true, "foot": "Trade face to face. Stay safe."},
	"homes": {"name": "Brookhatten Property", "line": "Homes and garages to let", "page": Color("f1f0e8"), "mast": Color("3d5940"), "second": Color("dfe6d8"),
		"menu": "tabs", "heads": "strip", "stripes": true, "foot": "Rent is paid in cash."},
	"motors": {"name": "Brookhatten Motors", "line": "Your cars, your tickets", "page": Color("f2f0ea"), "mast": Color("633c27"), "second": Color("e6dcd1"),
		"menu": "tabs", "heads": "strip", "stripes": false, "foot": "A stored car comes out at the parking attendant."},
	"work": {"name": "Work Brookhatten", "line": "Jobs for the whole city", "page": Color("f1f3f7"), "mast": Color("304b70"), "second": Color("dce4ef"),
		"menu": "tabs", "heads": "strip", "stripes": true, "foot": "Take a job on your phone."},
	"city": {"name": "City Hall", "line": "City of Brookhatten, public records", "page": Color("f0f1ee"), "mast": Color("39464d"), "second": Color("dee2df"),
		"menu": "left", "heads": "etched", "stripes": false, "foot": "Office of the City Clerk."},
	"account": {"name": "HOOD.Net Account", "line": "Your screen name and your packs", "page": Color("f1f0f5"), "mast": Color("4c3e67"), "second": Color("e3deec"),
		"menu": "tabs", "heads": "strip", "stripes": true, "foot": "Your name is yours on every computer."},
	"help": {"name": "HOOD.Net", "line": "", "page": Color("f2f3f3"), "mast": Color("3e4b52"), "second": Color("dfe5e6"),
		"menu": "tabs", "heads": "rule", "stripes": true, "foot": "HOOD.Net, the city's network."},
	"dark": {"name": "", "line": "", "page": Color("151a1d"), "mast": Color("111111"), "second": Color("252c30"),
		"menu": "none", "heads": "rule", "stripes": true, "foot": ""},
	# herald_online (row 16, newsroom 4.19): the Herald's own site, a 2000 newspaper site: newsprint, the black nameplate, sections
	# at the left, the boxes in a rail at the right (a `rail` block). Sent only while the server's switch herald_online is on.
	"herald": {"name": "The Brookhatten Herald online", "line": "Brookhatten's own paper", "page": Color("f4efe2"), "mast": Color("1d1a16"),
		"second": Color("e2dac6"), "menu": "left", "heads": "rule", "stripes": false, "rail": true,
		"foot": "Same edition as the paper. Best seen in HOOD Browser."},   # the server says how often it comes out (`banner`)
}
const RAIL_W := 170            # herald_online: the right rail of boxes
const LEFT_W := 146
const FOOT_LINKS := [["Start page", "start.bkh"], ["Find", "find.bkh"], ["Help", "help.bkh"]]
const MAST_H := 64


## Everything one look draws with: its row of LOOKS, its words and the colour of a stripe.
static func inks(id: String) -> Dictionary:
	var row: Dictionary = LOOKS.get(id, LOOKS["help"])
	var out: Dictionary = row.merged(DARK_INK if id == "dark" else INK)
	out["id"] = id if LOOKS.has(id) else "help"
	out["stripe"] = (row["page"] as Color).lerp(row["second"], 0.5)
	out["rule"] = (row["second"] as Color).darkened(0.12) if id != "dark" else DARK_INK["line"]
	return out


## A figure, drawn in IBM Plex Mono: a number, money or a change. Pure.
static func figure(text: String) -> bool:
	return text != "" and "0123456789$+-".contains(text.left(1))


# ------------------------------------------------------------------ the whole page

## The page in its look. `drawer` is web_blocks.gd, already set to this look; the first `tiles` block becomes the menu.
func frame(drawer: Object, addr: String, title: String, blocks: Array) -> Control:
	var look: Dictionary = drawer.site
	var os: Object = drawer.os
	var paper := PanelContainer.new()
	paper.name = "Site"
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paper.add_theme_stylebox_override(&"panel", _box(look["page"], 0, 0))
	var all := VBoxContainer.new()
	all.add_theme_constant_override(&"separation", 8)
	paper.add_child(all)
	if String(look["name"]) != "":
		all.add_child(_mast(drawer, look, title))
	var rest: Array = blocks.duplicate()
	var menu: Array = []
	var here := ""   # what the page calls itself in the line that says where you are (the menu block's `here`)
	if String(look["menu"]) != "none" and not rest.is_empty() and rest[0] is Dictionary and str(rest[0].get("b", "")) == "tiles":
		here = str(rest[0].get("here", "")).left(40)
		menu = drawer._rows(rest.pop_front())
	var room := MarginContainer.new()
	for edge: Array in [[&"margin_left", 10], [&"margin_right", 10], [&"margin_top", 0], [&"margin_bottom", 10]]:
		room.add_theme_constant_override(edge[0], edge[1])
	all.add_child(room)
	var page := VBoxContainer.new()
	page.name = "Body"
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override(&"separation", 8)
	if not menu.is_empty() and String(look["menu"]) == "left":
		var side := HBoxContainer.new()
		side.add_theme_constant_override(&"separation", 12)
		side.add_child(_left(drawer, look, menu, addr))
		side.add_child(page)
		room.add_child(side)
	else:
		room.add_child(page)
		if not menu.is_empty():
			page.add_child(_tabs(drawer, look, menu, addr))
	var trail := _crumbs(drawer, look, addr, title, here)
	if trail != null:
		page.add_child(trail)
	page.add_child(_with_rail(drawer, look, rest))   # herald_online: a look with a rail puts its `rail` blocks at the right
	if String(look["foot"]) != "":
		page.add_child(_foot(drawer, look, os))
	return paper


## herald_online (row 16): the blocks, and the `rail` blocks of a look that has a rail in a column at the right. Without
## either it is drawn as before.
func _with_rail(drawer: Object, look: Dictionary, blocks: Array) -> Control:
	var rail: Array = blocks.filter(func(b: Variant) -> bool: return b is Dictionary and str(b.get("b", "")) == "rail")
	if rail.is_empty() or not bool(look.get("rail", false)):
		return drawer.build(blocks)
	var both := HBoxContainer.new()
	both.name = "WithRail"
	both.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	both.add_theme_constant_override(&"separation", 12)
	var centre: Control = drawer.build(blocks.filter(func(b: Variant) -> bool: return not rail.has(b)))
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	both.add_child(centre)
	var col := PanelContainer.new()
	col.name = "Rail"
	col.custom_minimum_size.x = RAIL_W
	col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	col.add_theme_stylebox_override(&"panel", _box(look["second"], 6, 6))
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override(&"separation", 4)
	for b: Dictionary in rail:
		inside.add_child(drawer.build(drawer._rows(b)))
	col.add_child(inside)
	both.add_child(col)
	return both


## A flat box of one colour with room inside. Made new each time, so nobody's shared box changes.
static func _box(face: Color, side: int, top: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = face
	box.content_margin_left = side
	box.content_margin_right = side
	box.content_margin_top = top
	box.content_margin_bottom = top
	return box


func _mast(drawer: Object, look: Dictionary, title: String) -> Control:
	var band := PanelContainer.new()
	band.name = "Mast"
	band.custom_minimum_size.y = MAST_H
	band.add_theme_stylebox_override(&"panel", _box(look["mast"], 10, 8))
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 10)
	band.add_child(line)
	var logo := Control.new()
	logo.name = "Logo"
	logo.custom_minimum_size = Vector2(44, 44)
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font: Font = drawer.os.font("bold")
	var id := String(look["id"])
	logo.draw.connect(func() -> void: draw_logo(logo, id, look, font))
	line.add_child(logo)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override(&"separation", 0)
	words.add_child(drawer._words(String(look["name"]), 28, look["head"], true))
	var under: String = String(look["line"]) if String(look["line"]) != "" else title   # HOOD.Net's own pages say which page they are
	if under != "":
		words.add_child(drawer._words(under, 15, look["head"]))
	line.add_child(words)
	return band


## The menu as tabs: the open one in the page's colour, bold and underlined, the others raised in the second colour.
func _tabs(drawer: Object, look: Dictionary, rows: Array, addr: String) -> Control:
	var os: Object = drawer.os
	var flow := HFlowContainer.new()
	flow.name = "Tabs"
	flow.add_theme_constant_override(&"h_separation", 2)
	flow.add_theme_constant_override(&"v_separation", 2)
	var open := open_one(rows, addr)
	for i: int in rows.size():
		var to := str(rows[i].get("go", ""))
		var b: Button = os.button(str(rows[i].get("text", "")).left(20), func() -> void: drawer.view.go(to), Vector2(60, 28))
		b.name = "Tab"
		b.clip_text = false
		b.custom_minimum_size = Vector2(72, os.m("tab_h"))
		b.add_theme_font_size_override(&"font_size", os.fs(int(15 * drawer.zoom)))
		var lit := i == open
		b.set_meta(&"open", lit)
		var face: Color = look["page"] if lit else look["second"]
		for part: StringName in [&"normal", &"hover", &"disabled"]:
			b.add_theme_stylebox_override(part, os.bevel(face, false))
		for part: StringName in [&"pressed", &"hover_pressed"]:
			b.add_theme_stylebox_override(part, os.bevel(face, true))
		for part: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
			b.add_theme_color_override(part, look["ink"])
		if lit:
			b.add_theme_font_override(&"font", os.font("bold"))
			var mark: Color = look["mast"]
			b.draw.connect(func() -> void: b.draw_rect(Rect2(3, b.size.y - 5.0, b.size.x - 6.0, 3), mark))
		flow.add_child(b)
	return flow


## The menu at the left: a column of links, the open page bold with a square before it.
func _left(drawer: Object, look: Dictionary, rows: Array, addr: String) -> Control:
	var os: Object = drawer.os
	var col := VBoxContainer.new()
	col.name = "LeftMenu"
	col.custom_minimum_size.x = LEFT_W
	col.add_theme_constant_override(&"separation", 4)
	var open := open_one(rows, addr)
	for i: int in rows.size():
		var one := HBoxContainer.new()
		one.add_theme_constant_override(&"separation", 6)
		var dot: ColorRect = os.rect("Mark", Rect2(0, 0, 6, 6), look["mast"] if i == open else Color(0, 0, 0, 0))
		dot.custom_minimum_size = Vector2(6, 6)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		one.add_child(dot)
		if i == open:
			var here: Label = drawer._words(str(rows[i].get("text", "")), 15, look["ink"], true)
			here.name = "Open"
			one.add_child(here)
		else:
			one.add_child(drawer.link(str(rows[i].get("text", "")), str(rows[i].get("go", "")), 15))
		col.add_child(one)
	col.add_child(_etched(os))
	return col


## Which row of a menu is the page that shows: the longest address that is it or above it, -1 for none. Pure.
static func open_one(rows: Array, addr: String) -> int:
	var best := -1
	var long := -1
	for i: int in rows.size():
		var go := str((rows[i] as Dictionary).get("go", "")) if rows[i] is Dictionary else ""
		if go != "" and (addr == go or addr.begins_with(go + "/")) and go.length() > long:
			best = i
			long = go.length()
	return best


## "Site / Page / more" under the menu, the earlier parts are links; nothing on a site's front page or a hidden one. A page
## with a name of its own (`here`) is "Site / name": its address has a number in it that says nothing.
func _crumbs(drawer: Object, look: Dictionary, addr: String, title: String, here := "") -> Control:
	var parts := addr.split("/", false)
	if here != "" and parts.size() > 1:
		parts = PackedStringArray([parts[0], here])
	if parts.size() < 2 or String(look["id"]) == "dark":
		return null
	var line := HFlowContainer.new()
	line.name = "Crumbs"
	line.add_theme_constant_override(&"h_separation", 4)
	for i: int in mini(parts.size(), 3):
		var words: String = (title if i == 0 and title != "" else parts[i].uri_decode().replace("_", " ").capitalize()).left(24)
		if i > 0 and here != "":
			words = here
		if i > 0:
			line.add_child(drawer.os.label("/", int(15 * drawer.zoom), look["dim"]))
		if i < mini(parts.size(), 3) - 1:
			line.add_child(fit(drawer, drawer.link(words, "/".join(parts.slice(0, i + 1)), 15)))
		else:
			line.add_child(drawer.os.label(words, int(15 * drawer.zoom), look["dim"]))
	return line


## A link only as wide as its words, for a line of several.
static func fit(drawer: Object, b: Button) -> Button:
	var size: int = b.get_theme_font_size(&"font_size")
	b.custom_minimum_size.x = ceilf(drawer.os.font("main").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) + 4.0
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return b


func _foot(drawer: Object, look: Dictionary, os: Object) -> Control:
	var box := VBoxContainer.new()
	box.name = "Foot"
	box.add_theme_constant_override(&"separation", 2)
	box.add_child(_etched(os))
	var links := HFlowContainer.new()
	links.add_theme_constant_override(&"h_separation", 6)
	for i: int in FOOT_LINKS.size():
		if i > 0:
			links.add_child(os.label("|", int(15 * drawer.zoom), look["dim"]))
		links.add_child(fit(drawer, drawer.link(FOOT_LINKS[i][0], FOOT_LINKS[i][1], 15)))
	box.add_child(links)
	box.add_child(drawer._words(String(look["foot"]), 15, look["dim"]))
	var year := city_year(drawer)
	if year > 0:
		box.add_child(drawer._words("Copyright %d %s." % [year, look["name"]], 15, look["dim"]))
	return box


## The city's year while `city_date` is on (hood_rp/city_date.gd), else 0: a site never prints the year it was made.
static func city_year(drawer: Object) -> int:
	var path := (drawer.get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd")
	if not ResourceLoader.exists(path):
		return 0
	var cd: GDScript = load(path)
	return int(cd.today_dict({"year": 0}).get("year", 0)) if bool(cd.on()) else 0


## The desktop's two line rule.
static func _etched(os: Object) -> Control:
	var box := VBoxContainer.new()
	box.name = "Etched"
	box.add_theme_constant_override(&"separation", 0)
	for ink: Color in [os.SHADE, os.LIGHT]:
		var r: ColorRect = os.rect("Line", Rect2(0, 0, 4, 1), ink)
		r.custom_minimum_size = Vector2(4, 1)
		box.add_child(r)
	return box


# ------------------------------------------------------------------ the blocks in a look (web_blocks.gd asks for these)

func head(drawer: Object, text: String) -> Control:
	var look: Dictionary = drawer.site
	var words: Label = drawer._words(text, 19, look["ink"], true)
	match String(look["heads"]):
		"strip":
			var band := PanelContainer.new()
			band.name = "Head"
			band.add_theme_stylebox_override(&"panel", _box(look["second"], 8, 3))
			band.add_child(words)
			return band
		"etched":
			var box := VBoxContainer.new()
			box.name = "Head"
			box.add_theme_constant_override(&"separation", 2)
			box.add_child(words)
			box.add_child(_etched(drawer.os))
			return box
	var ruled := VBoxContainer.new()
	ruled.name = "Head"
	ruled.add_theme_constant_override(&"separation", 2)
	ruled.add_child(words)
	var line: ColorRect = drawer.os.rect("Rule", Rect2(0, 0, 4, 2), look["mast"] if String(look["id"]) != "dark" else look["second"])
	line.custom_minimum_size = Vector2(4, 2)
	ruled.add_child(line)
	return ruled


## A notice: yellow paper and a dark line on a light site, the second colour and a grey line on the dark one.
func note(drawer: Object, text: String) -> Control:
	var look: Dictionary = drawer.site
	var dark := String(look["id"]) == "dark"
	var paper := PanelContainer.new()
	paper.name = "Note"
	var face := StyleBoxFlat.new()
	face.bg_color = look["second"] if dark else drawer.os.TIP
	face.border_color = (look["second"] as Color).lightened(0.15) if dark else drawer.os.DARK
	face.set_border_width_all(1)
	face.set_content_margin_all(8)
	paper.add_theme_stylebox_override(&"panel", face)
	paper.add_child(drawer._words(text, 15, look["ink"]))
	return paper


## Tiles after the menu: a directory of links with a small square before each.
func directory(drawer: Object, rows: Array) -> Control:
	var look: Dictionary = drawer.site
	var flow := HFlowContainer.new()
	flow.name = "Directory"
	flow.add_theme_constant_override(&"h_separation", 12)
	flow.add_theme_constant_override(&"v_separation", 4)
	for row: Dictionary in rows:
		var one := HBoxContainer.new()
		one.custom_minimum_size.x = 190
		one.add_theme_constant_override(&"separation", 6)
		var dot: ColorRect = drawer.os.rect("Mark", Rect2(0, 0, 6, 6), look["mast"] if String(look["id"]) != "dark" else look["second"])
		dot.custom_minimum_size = Vector2(6, 6)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		one.add_child(dot)
		var b: Button = drawer.link(str(row.get("text", "")).left(32), str(row.get("go", "")))
		b.name = "LinkTile"
		one.add_child(b)
		flow.add_child(one)
	return flow


## The button that sends a form, in the site's own colour; on the dark site only a line round it.
func primary(drawer: Object, b: Button) -> void:
	var look: Dictionary = drawer.site
	var os: Object = drawer.os
	var dark := String(look["id"]) == "dark"
	var face: Color = look["second"] if dark else look["mast"]
	var up: StyleBox = os.lined(face, (look["second"] as Color).lightened(0.15)) if dark else os.bevel(face, false)
	var down: StyleBox = os.lined(face, look["ink"]) if dark else os.bevel(face, true)
	for part: StringName in [&"normal", &"hover", &"disabled"]:
		b.add_theme_stylebox_override(part, up)
	for part: StringName in [&"pressed", &"hover_pressed"]:
		b.add_theme_stylebox_override(part, down)
	for part: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
		b.add_theme_color_override(part, look["ink"] if dark else Color.WHITE)


## A row's own face: a stripe on every second row of a site with stripes, else nothing, with the same room either way.
func row_face(drawer: Object, odd: bool) -> StyleBox:
	var look: Dictionary = drawer.site
	return _box(look["stripe"] if odd and bool(look["stripes"]) else look["page"], 4, 2)


# ------------------------------------------------------------------ the logos, drawn in a 44 x 44 box

## White on the masthead, with the second colour for what is filled.
static func draw_logo(c: Control, id: String, look: Dictionary, font: Font) -> void:
	var w := Color.WHITE
	var s: Color = look["second"]
	var m: Color = look["mast"]
	match id:
		"start":   # a globe with a B
			var o := Vector2(22, 22)
			c.draw_circle(o, 18, s)
			c.draw_arc(o, 18, 0, TAU, 40, w, 2.0)
			c.draw_polyline(_ellipse(o, 8, 18), w, 1.5)
			c.draw_line(Vector2(4, 22), Vector2(40, 22), w, 1.5)
			c.draw_line(Vector2(8, 13), Vector2(36, 13), w, 1.0)
			c.draw_line(Vector2(8, 31), Vector2(36, 31), w, 1.0)
			c.draw_circle(o, 9, w)
			c.draw_string(font, Vector2(14, 28), "B", HORIZONTAL_ALIGNMENT_CENTER, 16, 16, m)
		"bank":   # a building with columns, and FMB
			c.draw_colored_polygon(PackedVector2Array([Vector2(4, 13), Vector2(22, 3), Vector2(40, 13)]), w)
			c.draw_rect(Rect2(6, 14, 32, 2), w)
			for x: int in [8, 16, 24, 32]:
				c.draw_rect(Rect2(x, 18, 4, 10), w)
			c.draw_rect(Rect2(4, 29, 36, 3), w)
			c.draw_string(font, Vector2(0, 43), "FMB", HORIZONTAL_ALIGNMENT_CENTER, 44, 10, w)
		"exchange":   # three bars and an arrow up
			c.draw_rect(Rect2(6, 28, 7, 10), w)
			c.draw_rect(Rect2(17, 20, 7, 18), w)
			c.draw_rect(Rect2(28, 12, 7, 26), w)
			c.draw_rect(Rect2(3, 38, 38, 2), w)
			c.draw_polyline(PackedVector2Array([Vector2(4, 22), Vector2(13, 14), Vector2(21, 17), Vector2(36, 5)]), s, 2.0)
			c.draw_colored_polygon(PackedVector2Array([Vector2(40, 2), Vector2(31, 4), Vector2(38, 11)]), s)
		"market":   # a stall with a striped roof and a sign
			for i: int in 5:
				c.draw_rect(Rect2(4 + i * 7.2, 5, 7.2, 8), w if i % 2 == 0 else s)
			c.draw_rect(Rect2(6, 13, 2, 26), w)
			c.draw_rect(Rect2(36, 13, 2, 26), w)
			c.draw_rect(Rect2(4, 30, 36, 4), w)
			c.draw_line(Vector2(16, 13), Vector2(16, 18), w, 1.0)
			c.draw_line(Vector2(28, 13), Vector2(28, 18), w, 1.0)
			c.draw_rect(Rect2(13, 18, 18, 8), s)
			c.draw_rect(Rect2(13, 18, 18, 8), w, false, 1.0)
		"homes":   # a house and a key
			c.draw_polyline(PackedVector2Array([Vector2(3, 20), Vector2(17, 7), Vector2(31, 20)]), w, 2.0)
			c.draw_rect(Rect2(6, 19, 22, 18), w, false, 2.0)
			c.draw_rect(Rect2(14, 27, 6, 10), s)
			c.draw_arc(Vector2(37, 12), 4, 0, TAU, 16, w, 2.0)
			c.draw_line(Vector2(37, 16), Vector2(37, 38), w, 2.0)
			c.draw_line(Vector2(37, 31), Vector2(41, 31), w, 2.0)
			c.draw_line(Vector2(37, 36), Vector2(41, 36), w, 2.0)
		"motors":   # a road and a wheel
			c.draw_colored_polygon(PackedVector2Array([Vector2(2, 40), Vector2(10, 5), Vector2(16, 5), Vector2(24, 40)]), s)
			for r: Rect2 in [Rect2(12, 8, 2, 5), Rect2(12, 18, 2, 6), Rect2(12, 30, 2, 8)]:
				c.draw_rect(r, m)
			var hub := Vector2(32, 26)
			c.draw_arc(hub, 10, 0, TAU, 28, w, 3.0)
			c.draw_circle(hub, 3, w)
			for a: float in [0.0, PI / 2.0, PI, PI * 1.5]:
				c.draw_line(hub, hub + Vector2.from_angle(a + PI / 4.0) * 9.0, w, 1.5)
		"work":   # a briefcase before a city
			for r: Rect2 in [Rect2(4, 10, 6, 22), Rect2(12, 4, 7, 28), Rect2(21, 12, 5, 20), Rect2(28, 7, 8, 25), Rect2(37, 14, 4, 18)]:
				c.draw_rect(r, s)
			c.draw_rect(Rect2(17, 17, 10, 6), w, false, 2.0)
			c.draw_rect(Rect2(8, 22, 28, 16), w)
			c.draw_rect(Rect2(8, 28, 28, 2), m)
			c.draw_rect(Rect2(20, 27, 4, 4), m)
		"city":   # a hall with a dome and columns
			var top := PackedVector2Array()
			for i: int in 13:
				top.append(Vector2(22, 14) + Vector2.from_angle(PI + PI * i / 12.0) * 9.0)
			c.draw_colored_polygon(top, w)
			c.draw_line(Vector2(22, 1), Vector2(22, 5), w, 2.0)
			c.draw_rect(Rect2(10, 14, 24, 3), w)
			for x: int in [11, 17, 23, 29]:
				c.draw_rect(Rect2(x, 18, 4, 13), w)
			c.draw_rect(Rect2(6, 31, 32, 3), w)
			c.draw_rect(Rect2(3, 35, 38, 3), w)
		"account":   # an ID card
			c.draw_rect(Rect2(3, 8, 38, 28), s)
			c.draw_rect(Rect2(3, 8, 38, 28), w, false, 2.0)
			c.draw_circle(Vector2(13, 18), 4, m)
			c.draw_rect(Rect2(7, 24, 12, 7), m)
			for r: Rect2 in [Rect2(22, 14, 15, 2), Rect2(22, 20, 15, 2), Rect2(22, 26, 10, 2)]:
				c.draw_rect(r, m)
		"herald":   # herald_online: a folded newspaper with an H and its columns
			c.draw_rect(Rect2(5, 6, 34, 32), w)
			c.draw_rect(Rect2(9, 10, 26, 3), m)
			c.draw_string(font, Vector2(9, 30), "H", HORIZONTAL_ALIGNMENT_CENTER, 12, 16, m)
			for y: int in [17, 21, 25, 29, 33]:
				c.draw_rect(Rect2(23, y, 12, 1), m)
			c.draw_rect(Rect2(9, 33, 12, 1), m)
			c.draw_line(Vector2(39, 6), Vector2(42, 9), s, 2.0)
			c.draw_line(Vector2(42, 9), Vector2(42, 41), s, 2.0)
			c.draw_line(Vector2(42, 41), Vector2(8, 41), s, 2.0)
		"help":   # a question mark in a ring
			c.draw_arc(Vector2(22, 22), 17, 0, TAU, 40, w, 3.0)
			c.draw_string(font, Vector2(10, 32), "?", HORIZONTAL_ALIGNMENT_CENTER, 24, 26, w)


static func _ellipse(o: Vector2, rx: float, ry: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i: int in 25:
		var a := TAU * i / 24.0
		out.append(o + Vector2(cos(a) * rx, sin(a) * ry))
	return out
