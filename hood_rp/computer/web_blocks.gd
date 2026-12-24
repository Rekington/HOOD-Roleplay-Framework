extends RefCounted
## HOOD 2000: draws a page of HOOD.Net from what the server sent: a list of blocks, plain data and never code. What a block
## is: hood_rp_server/data/web_pages.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/hoodnet_web.md.
##
## `view` is who shows it (browser.gd, online.gd): go(addr), press(button, values, from), seen(addr) -> bool.

var os
var view
var zoom := 1.0
var plain := false             # Text Only
var _ink: Color
var _dim: Color
var _link: Color
var _seen_ink: Color
var site := {}                 # F2.8 wave 2: the look the page is drawn in (site_looks.gd inks()); {} draws as before
var _parts                     # site_looks.gd, made the first time a page has a look
var _odd := false              # every second row of a list is striped
## The ready made looks of own pages (hood_rp_server/modules/own_pages.gd LOOKS): paper, words, links and the band on top. Every
## pair reads at 4.5 to 1 or better.
const LOOKS := {
	"plain": {"paper": Color("f7f5ef"), "band": Color("dedad0"), "title": Color("151515"), "ink": Color("151515"), "dim": Color("5c5851"), "link": Color("1a4aa8"), "seen": Color("5a2f8a")},
	"newsprint": {"paper": Color("ece4d0"), "band": Color("1d1a16"), "title": Color("f2ead6"), "ink": Color("1d1a16"), "dim": Color("574f40"), "link": Color("7a1f14"), "seen": Color("4e3a30")},
	"diner": {"paper": Color("fbf3e6"), "band": Color("a02c22"), "title": Color("fff3dc"), "ink": Color("2c1a14"), "dim": Color("6b4a3c"), "link": Color("8c1c13"), "seen": Color("5e3a4e")},
	"harbour": {"paper": Color("e6eef2"), "band": Color("1d3f55"), "title": Color("e6f3fa"), "ink": Color("14242e"), "dim": Color("42586a"), "link": Color("0d4f7c"), "seen": Color("4a3a7a")},
	"night": {"paper": Color("14141c"), "band": Color("2b2140"), "title": Color("f0c85a"), "ink": Color("e4e2ea"), "dim": Color("a5a2b4"), "link": Color("f0c85a"), "seen": Color("c9a6d8")},
	"workshop": {"paper": Color("e3e0da"), "band": Color("3c3a36"), "title": Color("ffb648"), "ink": Color("1f1d1a"), "dim": Color("55514a"), "link": Color("7a3d00"), "seen": Color("4d4358")},
}


func _init(shell, shown_in) -> void:
	os = shell
	view = shown_in
	_inks()


## The colours of what is drawn now: the page's own, or those of a ready made look.
func _inks(look := {}) -> void:
	if look.is_empty():
		look = site   # back to the site's own colours, or the page's as before when it has none
	_ink = look.get("ink", os.TEXT)
	_dim = look.get("dim", os.TEXT_OFF)
	_link = look.get("link", os.LINK)
	_seen_ink = look.get("seen", os.LINK_SEEN)


## F2.8 wave 2 (switch `site_looks` on the server, docs/site_looks.md): a page in the ready made look `id` of
## site_looks.gd, with its masthead, menu, breadcrumb and footer. An id it does not know draws the page as before.
## `banner`: the line under the name and the foot, when the server says them ({line, foot}: the Herald).
func build_site(id: String, addr: String, title: String, blocks: Array, banner := {}) -> Control:
	if _parts == null:
		_parts = (load((get_script() as Script).resource_path.get_base_dir().path_join("site_looks.gd")) as GDScript).new()
	if not _parts.LOOKS.has(id):
		return build(blocks)
	site = _parts.inks(id)
	for part: String in ["line", "foot"]:
		if banner.get(part) is String and String(banner[part]) != "":
			site[part] = String(banner[part]).left(90)
	_inks()
	var made: Control = _parts.frame(self, addr, title, blocks)
	site = {}
	_inks()
	return made


## The colour behind a page in a look, for the browser's sheet.
func page_colour(id: String) -> Color:
	if _parts == null:
		_parts = (load((get_script() as Script).resource_path.get_base_dir().path_join("site_looks.gd")) as GDScript).new()
	return _parts.LOOKS[id]["page"] if _parts.LOOKS.has(id) else os.PAGE


func build(blocks: Array) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Blocks"
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override(&"separation", 6)
	for one: Variant in blocks:
		if one is Dictionary:
			var made := _block(one)
			if made != null:
				box.add_child(made)
	return box


func _block(b: Dictionary) -> Control:
	match str(b.get("b", "")):
		"head":
			if not site.is_empty():
				_odd = false
				return _parts.head(self, str(b.get("text", "")))
			return _words(str(b.get("text", "")), 19, _ink, true)
		"text":
			return _words(str(b.get("text", "")), 16, _dim if bool(b.get("dim", false)) else _ink)
		"note":
			if not site.is_empty():
				return _parts.note(self, str(b.get("text", "")))
			var paper := PanelContainer.new()
			var face: StyleBoxFlat = os.lined(os.TIP, os.SHADE).duplicate()
			face.set_content_margin_all(8)
			paper.add_theme_stylebox_override(&"panel", face)
			paper.add_child(_words(str(b.get("text", "")), 15, os.TEXT))
			return paper
		"mast":
			var band := PanelContainer.new()
			var black: StyleBoxFlat = os.flat(Color("120c0c")).duplicate()
			black.set_content_margin_all(10)
			band.add_theme_stylebox_override(&"panel", black)
			band.add_child(_words(str(b.get("text", "")).to_upper(), 24, Color("d8382c") if bool(b.get("red", false)) else Color("c9c5bd"), true))
			return band
		"look":
			return _page(b)
		"tiles":
			return _tiles(_rows(b)) if site.is_empty() else _parts.directory(self, _rows(b))
		"row":
			return _row(b)
		"form":
			return _form(b)
		"chart":
			return _chart(b) if not plain else null
		"article":
			return _article(b)
		"soon":
			return _soon()
		"photo":
			return _photo(b)
		"rail":   # herald_online: boxes a look with a rail draws at the right (site_looks.gd); anywhere else in the page
			return build(_rows(b))
	return null


## A photo of a photo camera (parts/photo_camera.gd fetches it from our server, never from an address), the words under it and a
## line to report it. Text Only shows the words.
func _photo(b: Dictionary) -> Control:
	var cam: Object = Engine.get_meta(&"hood_rp_photo_camera") if Engine.has_meta(&"hood_rp_photo_camera") else null
	var id := str(b.get("id", ""))
	var under := str(b.get("text", ""))
	var box := VBoxContainer.new()
	box.name = "Photo"
	box.add_theme_constant_override(&"separation", 3)
	if plain or cam == null or id == "":
		box.add_child(_words("[Photo] " + under, 16, _dim))
		return box
	var face := PhotoFace.new()
	face.name = "Face"
	face.cam = cam
	face.id = id
	face.dim = _dim
	face.words = os.font("main")
	face.custom_minimum_size = Vector2(400, 300) * zoom
	face.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(face)
	if under != "":
		box.add_child(_words(under, 14, _ink))
	var tell: Button = link("Report photo", "", 13)
	for one: Dictionary in tell.pressed.get_connections():
		if (one["callable"] as Callable).get_object() == self:
			tell.pressed.disconnect(one["callable"])
	tell.name = "ReportPhoto"
	tell.pressed.connect(func() -> void:
		os.message("ask", "Report", "Tell the staff about this photo?", [["Yes", func() -> void: cam.call(&"report", id)], ["No", Callable()]]))
	box.add_child(tell)
	return box


class PhotoFace extends Control:
	var cam: Object
	var id := ""
	var dim := Color.GRAY
	var words: Font

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		cam.connect(&"photo_came", _seen)
		cam.connect(&"photo_went", _seen.bind(false))

	func _seen(which: String, _ok: bool) -> void:
		if which == id:
			queue_redraw()

	func _draw() -> void:
		var shown: Texture2D = cam.call(&"texture", id)
		if shown != null:
			draw_texture_rect(shown, Rect2(Vector2.ZERO, size), false)
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(dim, 0.12))
		draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), Color(dim, 0.5), false, 1.0)
		draw_string(words, Vector2(12, 26), "This photo is gone" if bool(cam.call(&"missing", id)) else "The photo is coming", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, dim)


## Somebody's own page: its band with the title, then its blocks on its own paper.
func _page(b: Dictionary) -> Control:
	var look: Dictionary = LOOKS.get(str(b.get("look", "")), LOOKS["plain"])
	var paper := PanelContainer.new()
	paper.name = "Page"
	var face: StyleBoxFlat = os.lined(look["paper"], os.SHADE).duplicate()
	face.set_content_margin_all(1)
	paper.add_theme_stylebox_override(&"panel", face)
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 0)
	paper.add_child(box)
	var band := PanelContainer.new()
	band.name = "Band"
	var top: StyleBoxFlat = os.flat(look["band"]).duplicate()
	top.set_content_margin_all(10)
	band.add_theme_stylebox_override(&"panel", top)
	band.add_child(_words(str(b.get("title", "")), 24, look["title"], true))
	box.add_child(band)
	var room := MarginContainer.new()
	for edge: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		room.add_theme_constant_override(edge, 10)
	_inks(look)
	var inside := build(_rows(b).filter(func(one: Dictionary) -> bool: return str(one.get("b", "")) != "look"))
	inside.name = "Inside"
	if str(b.get("by", "")) != "":
		inside.add_child(_words(str(b["by"]), 13, _dim))
	_inks()
	room.add_child(inside)
	box.add_child(room)
	return paper


static func _rows(b: Dictionary) -> Array:
	var rows: Variant = b.get("rows")
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _words(text: String, font_size: int, color: Color, heavy := false) -> Label:
	var l: Label = os.bold(text, int(font_size * zoom), color) if heavy else os.label(text, int(font_size * zoom), color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 100
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _chart(b: Dictionary) -> Control:
	var opts := {"title": str(b.get("title", "")), "unit": str(b.get("unit", "money"))}
	if b.has("value"):
		opts["value"] = b["value"]
	var graph: Control = os.graph(str(b.get("key", "")), opts)
	graph.custom_minimum_size.y = 150
	return graph


## An underlined line that opens an address; another colour once it was open.
func link(text: String, addr: String, font_size := 16) -> Button:
	var b: Button = os.button(text, func() -> void: view.go(addr), Vector2(40, 22))
	b.name = "Link"
	b.custom_minimum_size = Vector2(60, ceilf(os.fs(int(font_size * zoom)) * 1.45))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override(&"font_size", os.fs(int(font_size * zoom)))
	var ink: Color = _seen_ink if view.seen(addr) else _link
	for part: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
		b.add_theme_color_override(part, ink)
	for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		b.add_theme_stylebox_override(part, StyleBoxEmpty.new())
	b.draw.connect(func() -> void:
		var long := b.get_theme_font(&"font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size(&"font_size")).x
		b.draw_rect(Rect2(0, b.size.y - 3.0, minf(long, b.size.x), 1), ink))
	return b


func _act(act: Dictionary, values: Callable) -> Button:
	var b: Button = os.button(str(act.get("text", "")).left(24), Callable(), Vector2(60, 28))
	b.name = "Act"
	b.clip_text = false
	b.custom_minimum_size = Vector2(76, os.m("field"))
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void: view.press(act, values.call() if values.is_valid() else {}, b))
	return b


func _row(b: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 3)
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 8)
	box.add_child(line)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override(&"separation", 0)
	line.add_child(left)
	var go := str(b.get("go", ""))
	left.add_child(link(str(b.get("text", "")), go) if go != "" else _words(str(b.get("text", "")), 16, _ink))
	if str(b.get("sub", "")) != "":
		left.add_child(_words(str(b["sub"]), 14 if site.is_empty() else 15, _dim))   # with a look the second line is 15, as everywhere
	if str(b.get("right", "")) != "":
		var good := int(b.get("good", 0))
		var right: Label = os.label(str(b["right"]).left(40), int(16 * zoom), os.GOOD if good > 0 else (os.BAD if good < 0 else _ink))
		right.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		if not site.is_empty():
			_figure(right, good, bool(b.get("big", false)))
		line.add_child(right)
	for act: Variant in b.get("do", []) if b.get("do") is Array else []:
		if act is Dictionary:
			line.add_child(_act(act, Callable()))
	box.add_child(_rule())
	if site.is_empty():
		return box
	var face := PanelContainer.new()
	face.name = "Row"
	face.add_theme_stylebox_override(&"panel", _parts.row_face(self, _odd))
	_odd = not _odd
	face.add_child(box)
	return face


## F2.8 wave 2: the figure at the right of a row in a look: IBM Plex Mono, the site's good and bad, large where `big`, and on
## the Exchange the words UP and DOWN so a change is never told by colour alone.
func _figure(right: Label, good: int, big: bool) -> void:
	right.add_theme_color_override(&"font_color", site["good"] if good > 0 else (site["bad"] if good < 0 else _ink))
	if bool(site.get("updown", false)) and good != 0:
		right.text += "  UP" if good > 0 else "  DOWN"
	if _parts.figure(right.text):
		right.add_theme_font_override(&"font", os.font("table"))
	if big:
		right.add_theme_font_size_override(&"font_size", os.fs(int(22 * zoom)))
		right.add_theme_font_override(&"font", os.font("bold"))


func _rule() -> Control:
	var r: ColorRect = os.rect("Rule", Rect2(0, 0, 4, 1), os.CONTENT_ALT.darkened(0.12) if site.is_empty() else site["rule"])
	r.custom_minimum_size = Vector2(4, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _tiles(rows: Array) -> Control:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override(&"h_separation", 6)
	flow.add_theme_constant_override(&"v_separation", 6)
	for row: Dictionary in rows:
		var addr := str(row.get("go", ""))
		var b: Button = os.button(str(row.get("text", "")).left(32), func() -> void: view.go(addr), Vector2(60, 28))
		b.name = "Tile"
		b.clip_text = false
		b.custom_minimum_size = Vector2(96, os.m("field"))
		flow.add_child(b)
	return flow


func _form(b: Dictionary) -> Control:
	var line := HFlowContainer.new()
	line.name = "Form"
	line.add_theme_constant_override(&"h_separation", 8)
	line.add_theme_constant_override(&"v_separation", 6)
	var got := {}   # field id -> a Callable that reads it
	var act: Dictionary = b["do"] if b.get("do") is Dictionary else {}
	var send := _act(act, func() -> Dictionary:
		var out := {}
		for id: String in got:
			out[id] = str((got[id] as Callable).call())
		return out)
	for f: Variant in b.get("fields", []) if b.get("fields") is Array else []:
		if not f is Dictionary:
			continue
		var id := str(f.get("id", ""))
		var into: Container = line
		if not site.is_empty():   # with a look the label stands above its field
			into = VBoxContainer.new()
			into.add_theme_constant_override(&"separation", 2)
			line.add_child(into)
		if str(f.get("label", "")) != "":
			var l: Label = os.label(str(f["label"]), int(15 * zoom), _ink)
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			into.add_child(l)
		if f.get("pick") is Array and not (f["pick"] as Array).is_empty():
			if bool(f.get("files", false)):   # photos: under the names they have in My Documents
				for one: Variant in f["pick"]:
					if one is Array and one.size() > 1 and os.files.photo_name(str(one[0])) != "":
						one[1] = os.files.photo_name(str(one[0]))
			var pick: Button = os.drop(f["pick"], str(f.get("value", f["pick"][0][0])), func(_id: String) -> void: pass, 110)
			pick.name = "P_" + id
			into.add_child(pick)
			got[id] = func() -> String: return String(pick.get_meta(&"now"))
		elif bool(f.get("long", false)):
			var much: TextEdit = os.memo(str(f.get("value", "")))
			much.name = "F_" + id
			much.custom_minimum_size = Vector2(240, os.m("field") * 3.0)
			into.add_child(much)
			got[id] = func() -> String: return much.text.strip_edges()
			if int(f.get("most", 0)) > 0:
				var most := int(f["most"])
				var count: Label = os.label("%d of %d" % [much.text.length(), most], int(13 * zoom), _dim)
				count.name = "Count_" + id
				into.add_child(count)
				much.text_changed.connect(func() -> void:
					count.text = "%d of %d%s" % [much.text.length(), most, ", too long" if much.text.length() > most else ""])
		else:
			var field: LineEdit = os.field(str(f.get("value", "")), func(_text: String) -> void: send.pressed.emit(), 190)
			field.name = "F_" + id
			field.max_length = maxi(int(f.get("most", 40)), 1)
			if not site.is_empty() and id == "find":
				field.custom_minimum_size.x = 280   # a search is wide
			into.add_child(field)
			got[id] = func() -> String: return field.text.strip_edges()
	if not site.is_empty():
		_parts.primary(self, send)
		send.size_flags_vertical = Control.SIZE_SHRINK_END
	line.add_child(send)
	return line


func _article(b: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override(&"separation", 4)
	if str(b.get("label", "")) != "":
		box.add_child(_words(str(b["label"]), 13, os.BAD))
	if str(b.get("kicker", "")) != "":   # herald_online: the kicker, the head in its banner size, the deck
		box.add_child(_words(str(b["kicker"]), 13, _dim, true))
	var size: int = clampi(int(b["size"]), 12, 40) if b.get("size") is int or b.get("size") is float else 0
	var head := _words(str(b.get("head", "")), size if size > 0 else (23 if bool(b.get("big", false)) else 17), _ink, true)
	head.name = "ArticleHead"
	box.add_child(head)
	if str(b.get("deck", "")) != "":
		var deck := _words(str(b["deck"]), 16, _dim)
		deck.name = "Deck"
		box.add_child(deck)
	if str(b.get("by", "")) != "":
		box.add_child(_words(str(b["by"]), 13, _dim))
	for line: Variant in b.get("body", []) if b.get("body") is Array else []:
		box.add_child(_words(str(line), 16, _ink))
	box.add_child(_rule())
	return box


## The phone's own Coming soon (views/roadmap.gd), as a police phone has it for a police character.
func _soon() -> Control:
	var map: GDScript = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("views/roadmap.gd"))
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	var police: bool = is_instance_valid(layout) and layout.has_method(&"police_phone") and bool(layout.call(&"police_phone"))
	var all: Array = map.for_police(map.SOON) if police else map.SOON
	var names := {"later": "Later", "in_development": "In development", "testing": "Being checked", "playable": "Playable", "complete": "Complete"}
	var blocks: Array = []
	for part: Array in map.GROUPS:
		var rows := all.filter(func(e: Dictionary) -> bool: return e["group"] == part[0])
		if rows.is_empty():
			continue
		blocks.append({"b": "head", "text": part[1]})
		for e: Dictionary in rows:
			blocks.append({"b": "row", "text": e["title"], "sub": e["line"], "right": names.get(e["state"], "")})
	return build(blocks)
