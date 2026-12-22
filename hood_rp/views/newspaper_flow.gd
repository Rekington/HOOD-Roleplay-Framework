extends Node
## The Herald's pages drawn from reserved blocks (switch `herald_blocks`): every block of the server's tiling drawn at
## its place, its text broken with the same width table the writer used (views/newspaper_templates.gd), each piece
## inside its block, the lead's jump line and its continuation, the masthead with its ears, dateline and index strip,
## the folio line, the drawn art (district map, bars, big numbers, weather squares, panels) and the photo slots.
## MIT License, Copyright (c) 2026 Rekington. Design: docs/research/herald_newsroom.md section 6. Docs: docs/herald_blocks.md.
##
## Pure and static. Used by views/newspaper.gd (pages_for): any failure (another catalogue version, a tiling that is
## not exact, text off its block, no lead, no fonts) gives {problem}, and the view draws today's plain layout instead
## (6.14). Loaded as a piece by main.gd; setup does nothing.
##
## Items are those of views/newspaper.gd's _Print: {text, at, width, size, font, align, color} (one line each, drawn
## without wrapping), {rule: Rect2, color} and {picture: Texture2D, rect: Rect2} (a city photo put in by herald_photos).

const PAPER_COLOR := Color(0.87, 0.85, 0.78)
const INK := Color(0.1, 0.1, 0.1)
const INK_SOFT := Color(0.3, 0.3, 0.3)
const TINT := Color(0.81, 0.79, 0.72)
const PAPER := "The Brookhatten Herald"
const HOUSE := "Write to the Herald at any Herald counter."


func setup(_hood, _net) -> void:
	pass


## The edition as pages. info: {bought, date (the long date), price ("$2" or ""), photos: {photo id or slot key:
## Texture2D}}. Returns {pages: [[item]], blocks: [{page, kind, rect, empty, over, ref}], slots: [{key, id, page,
## rect}], problem: ""}; `problem` names the first thing that went wrong, and then the caller draws the plain layout.
static func pages(T: GDScript, edition: Dictionary, info: Dictionary) -> Dictionary:
	var out := {"pages": [], "blocks": [], "slots": [], "problem": ""}
	var layout: Variant = edition.get("layout")
	if not layout is Dictionary:
		out["problem"] = "no layout"
		return out
	if String((layout as Dictionary).get("blocks", "")) != String(T.VERSION):
		out["problem"] = "catalogue %s, edition %s" % [T.VERSION, (layout as Dictionary).get("blocks", "")]
		return out
	if T.font_of(true) == null or T.font_of(false) == null:
		out["problem"] = "no fonts"
		return out
	var list: Array = (layout as Dictionary).get("pages", [])
	if list.is_empty() or list.size() > T.PAGES_MAX:
		out["problem"] = "%d pages" % list.size()
		return out
	var lead_seen := false
	for p in list.size():
		if not list[p] is Dictionary:
			out["problem"] = "page %d is not a page" % (p + 1)
			return out
		var page: Dictionary = list[p]
		var kind := String(page.get("kind", "inside"))
		if not T.ROWS.has(kind):
			out["problem"] = "page %d of kind %s" % [p + 1, kind]
			return out
		var blocks: Array = page.get("blocks", [])
		var bad: PackedStringArray = T.cover_problems(blocks, 6, int(T.ROWS[kind]))
		if not bad.is_empty():
			out["problem"] = "page %d: %s" % [p + 1, bad[0]]
			return out
		var items: Array = []
		if p == 0:
			_masthead(T, items, edition, String((layout as Dictionary).get("front", "")), (layout as Dictionary).get("bits", {}), info)
		else:
			_folio(T, items, p + 1, info)
		for b: Variant in blocks:
			var block: Dictionary = b
			var rect: Rect2 = T.rect_of(kind, int(block["col"]), int(block["row"]), int(block["w"]), int(block["h"]))
			var stats := {"page": p + 1, "kind": block["kind"], "rect": rect, "empty": 0, "over": false,
				"ref": String(block.get("ref", "")), "swap": String(block.get("swap", ""))}
			var from := items.size()
			_block(T, items, edition, block, rect, p, info, stats, out["slots"])
			for i in range(from, items.size()):
				var item: Dictionary = items[i]
				var box: Rect2 = item.get("box", item.get("rule", item.get("rect", Rect2())))
				if not rect.grow(3.0).encloses(box):
					out["problem"] = "page %d: %s drawn outside its block" % [p + 1, String(block["kind"])]
					return out
			if p == 0 and String(block.get("ref", "")).begins_with("a:") and String(T.KINDS.get(block["kind"], {}).get("group", "")) in ["lead", "head"]:
				lead_seen = true
			(out["blocks"] as Array).append(stats)
		_rules(T, items, kind, blocks, (layout as Dictionary).get("bits", {}))
		_footer(items, p + 1, list.size(), String(info.get("bought", "")))
		var paper := Rect2(Vector2.ZERO, T.PAGE)
		for item: Dictionary in items:
			var box: Rect2 = item.get("box", item.get("rule", item.get("rect", Rect2())))
			if not paper.encloses(box):
				out["problem"] = "page %d: something is off the page" % (p + 1)
				return out
		(out["pages"] as Array).append(items)
	if not lead_seen:
		out["problem"] = "no lead on the front"
	return out


# ------------------------------------------------------------------ text

static func _font(T: GDScript, title: bool) -> Font:
	return T.font_of(title)


## One line of text, never wrapped; returns the y under it.
static func _line(T: GDScript, items: Array, text: String, x: float, y: float, width: float, text_size: int, title: bool,
		color := INK, align := 0) -> float:
	var font := _font(T, title)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
	var at := x
	if align == 1:
		at = x + maxf(0.0, (width - w) / 2.0)
	elif align == 2:
		at = x + maxf(0.0, width - w)
	var tall: float = T.pitch(text_size, title)
	if text != "":
		items.append({"text": text, "at": Vector2(at, y), "width": -1.0, "size": text_size, "font": font, "color": color,
			"align": HORIZONTAL_ALIGNMENT_LEFT, "box": Rect2(at, y, minf(w, width), minf(tall, font.get_height(text_size)))})
	return y + tall


## Lines into a part's rectangle, top down, at most its line count; the last kept line ends in "..." when some are
## left (6.14 overset). Returns how many lines were drawn.
static func _lines(T: GDScript, items: Array, lines: PackedStringArray, r: Rect2, text_size: int, title: bool, most: int,
		color := INK, align := 0) -> int:
	var y: float = r.position.y
	var n := mini(lines.size(), most)
	for i in n:
		var text := lines[i]
		if i == n - 1 and lines.size() > most:
			text = _ellipsis(T, text, r.size.x, text_size, title)
		y = _line(T, items, text, r.position.x, y, r.size.x, text_size, title, color, align)
	return n


static func _ellipsis(T: GDScript, text: String, width: float, text_size: int, title: bool) -> String:
	var t := text
	while t != "" and T.width_of(t + "...", text_size, title) > width * 0.98:
		t = t.left(t.length() - 1)
	return t.strip_edges() + "..."


## Body lines flowed down the sub columns of a part; the first `heads` lines are a run-in head in the title font.
## Returns the lines left empty.
static func _flow(T: GDScript, items: Array, lines: PackedStringArray, part: Dictionary, at: Vector2, stats: Dictionary,
		heads := 0) -> int:
	var cols := maxi(1, int(part.get("cols", 1)))
	var per := maxi(1, int(part["lines"]))
	var cw: float = T.col_width(part)
	var r: Rect2 = part["r"]
	var room := per * cols
	if lines.size() > room:
		stats["over"] = true
		lines = lines.slice(0, room)
		lines[room - 1] = _ellipsis(T, lines[room - 1], cw, int(part["size"]), room - 1 < heads)
	for i in lines.size():
		var c := int(i / float(per))
		var x: float = at.x + r.position.x + c * (cw + T.GUT)
		var y: float = at.y + r.position.y + (i % per) * T.pitch(int(part["size"]), false)
		_line(T, items, lines[i], x, y, cw, int(part["size"]), i < heads)
	return room - lines.size()


static func _place(r: Rect2, at: Vector2) -> Rect2:
	return Rect2(at + r.position, r.size)


# ------------------------------------------------------------------ one block

static func _content(edition: Dictionary, ref: String) -> Dictionary:
	if ref.begins_with("a:"):
		var bits := ref.split(":")
		var sections: Array = edition.get("sections", [])
		var s := int(bits[1]) if bits.size() == 3 else -1
		if s < 0 or s >= sections.size():
			return {}
		var arts: Array = (sections[s] as Dictionary).get("articles", [])
		var i := int(bits[2])
		return arts[i] if i >= 0 and i < arts.size() and arts[i] is Dictionary else {}
	var key := "boxes" if ref.begins_with("box:") else "fillers"
	var id := ref.get_slice(":", 1)
	for row: Variant in edition.get(key, []):
		if row is Dictionary and String((row as Dictionary).get("id", "")) == id:
			return row
	return {}


static func _block(T: GDScript, items: Array, edition: Dictionary, b: Dictionary, rect: Rect2, p: int, info: Dictionary,
		stats: Dictionary, slots: Array) -> void:
	var kind := String(b["kind"])
	var c := _content(edition, String(b.get("ref", "")))
	var at := rect.position
	if not T.KINDS.has(kind) or c.is_empty() and String(b.get("ref", "")) != "":
		_panel(T, items, rect, c)   # 6.14: a block the sheet cannot draw is a tinted panel with its text
		return
	var group := String(T.KINDS[kind]["group"])
	var bits: Dictionary = ((edition.get("layout", {}) as Dictionary).get("bits", {}))
	if kind in ["SBX"] and bool(c.get("tint", false)) and bool(bits.get("tint", true)):
		items.append({"rule": rect, "color": TINT})
	elif kind in ["ADV", "HAD", "STM", "SBX"]:
		if kind == "STM":
			items.append({"rule": rect, "color": TINT})
		else:
			_frame(items, rect, 2.0)
	var opts := {"cls": String(b.get("cls", "C")), "deck": c.has("stand"), "var": String(b.get("var", "")),
		"even": bool(b.get("even", false)), "first": String(b.get("var", "")) == "first"}
	var list: Array = T.parts(kind, int(b["w"]), int(b["h"]), opts)
	var photo := 0
	var captions := 0
	for part: Dictionary in list:
		var r: Rect2 = _place(part["r"], at)
		var size := int(part["size"])
		var title := bool(part["t"])
		var color := INK_SOFT if bool(part.get("soft", false)) else INK
		var align := int(part.get("align", 0))
		var most := int(part.get("lines", 1))
		match String(part["p"]):
			"kicker":
				_lines(T, items, PackedStringArray([String(b.get("k", c.get("kicker", ""))).to_upper()]), r, size, title, 1, color)
			"head":
				var head := String(c.get("head", ""))
				if kind == "SPLASH":
					head = String(c.get("short", head)).to_upper()
				elif kind == "JMP":
					head = String(b.get("k", head))   # the lead's head again; the "from" line under it says where it came from
				var fit: Dictionary = T.fit_head(head, r.size.x, size, most)
				_lines(T, items, fit["lines"], r, int(fit["size"]), true, most, color, align)
			"deck":
				var deck := String(c.get("stand", ""))
				if kind == "SPLASH":
					deck = String(c.get("head", ""))
				elif kind == "CVR" and deck == "":
					var first: PackedStringArray = T.sentences(c.get("body", []))
					deck = first[0] if not first.is_empty() else ""
				_lines(T, items, T.wrap_text(deck, r.size.x, size, title), r, size, title, most, color)
			"by":
				var by := String(c.get("by", "")) if group == "reader" else String(c.get("desk", "By the Herald"))
				_lines(T, items, PackedStringArray([by.to_upper() if bool(part.get("caps", false)) else by]), r, size, title, 1, color)
			"body":
				var lines := PackedStringArray()
				if group == "reader":
					lines = T.wrap_text(" ".join(PackedStringArray(c.get("body", []))), r.size.x, size, false)
				elif group == "tease":
					lines = T.wrap_text(String(c.get("line", "")), r.size.x, size, false)
				var heads := 0
				if group != "reader" and group != "tease":
					var from := int(b.get("from", 0))
					var to := int(b.get("to", T.sentences(c.get("body", [])).size()))
					lines = T.body_lines(c, part, from, to)
					if bool(part.get("runin", false)):   # BRF: the head runs in first, in the title font
						var run: PackedStringArray = T.wrap_text(String(c.get("head", "")), T.col_width(part), size, true)
						heads = run.size()
				var jump := int(b.get("jump", 0))
				var empty := _flow(T, items, lines, part, at, stats, heads)
				stats["empty"] = maxi(0, empty - 1) if jump > 0 else empty
				if jump > 0:   # the jump line, right aligned on the line the writer kept free at the foot of the last column (6.7)
					var cw: float = T.col_width(part)
					var last_x: float = r.position.x + (maxi(1, int(part.get("cols", 1))) - 1) * (cw + T.GUT)
					var foot: float = r.position.y + (maxi(1, most) - 1) * T.pitch(size, false)
					_line(T, items, "Continued on page %d" % jump, last_x, foot, cw, mini(size, 18), false, INK_SOFT, 2)
			"photo":
				var ids: Array = b.get("photos", [])
				var id := String(ids[photo]) if photo < ids.size() else ""
				var key := "%d.%d.%d" % [p, (((edition["layout"] as Dictionary)["pages"] as Array)[p]["blocks"] as Array).find(b), photo]
				slots.append({"key": key, "id": id, "page": p + 1, "rect": r})
				var picture: Variant = (info.get("photos", {}) as Dictionary).get(id if id != "" else key)
				if picture is Texture2D:
					items.append({"picture": picture, "rect": r})
					_frame(items, r, 1.0)
				else:
					_art(T, items, edition, String(b.get("art", "panel")), r, c)
				photo += 1
			"caption":
				var cap := String(c.get("caption", ""))
				if group in ["lead", "story", "picture"]:
					cap = _photo_caption(edition, b, photo - 1, String(b.get("cap", c.get("caption", ""))))
				if kind == "CVR":
					var fig: Array = edition.get("figures", [])
					cap = str(fig[0][0]) if not fig.is_empty() else ""
				if kind == "FEA" and captions > 0:
					cap = String((b.get("fig", {}) as Dictionary).get("caption", ""))   # the pull figure's own line
				captions += 1
				_lines(T, items, T.wrap_text(cap, r.size.x, size, title), r, size, title, most, color, align)
			"title":
				var t := String(c.get("title", "")).to_upper()
				if kind == "BRF":
					t = "IN BRIEF"
				elif kind == "IDX":
					t = "INSIDE TODAY"
				if t != "":
					items.append({"rule": Rect2(r.position.x, r.position.y, r.size.x, 3.0), "color": INK})
					_line(T, items, t, r.position.x, r.position.y + 5.0, r.size.x, size, title, color)
					items.append({"rule": Rect2(r.position.x, r.end.y - 2.0, r.size.x, 1.0), "color": INK})
			"rows":
				_rows(T, items, c.get("rows", []), r, size, most)
			"table":
				var rows: Array = []
				if c.get("head") is Array:
					rows.append(c["head"])
				rows.append_array(c.get("rows", []))
				if rows.is_empty():
					_lines(T, items, PackedStringArray(c.get("lines", [])), r, size, title, most)
				else:
					_rows(T, items, rows, r, size, most)
			"lines", "key":
				var lines := PackedStringArray()
				for line: Variant in c.get("lines", []):
					lines.append_array(T.wrap_text(str(line), r.size.x, size, title))
				var n := _lines(T, items, lines, r, size, title, most, color, align)
				if group == "box" and kind in ["LIST", "SBX", "ALM"] and c.has("lines"):
					stats["empty"] = 0   # a box prints only true rows; its size never changes (6.6)
				if n == 0 and kind == "HAD":
					stats["empty"] = 0
			"chart":
				var i := int(c.get("bars", -1))
				var bars: Array = (edition.get("art", {}) as Dictionary).get("bars", [])
				if i >= 0 and i < bars.size():
					_bars(T, items, bars[i], r)
			"squares":
				_squares(T, items, c.get("squares", []), r)
			"map":
				_map(T, items, c.get("shade", (edition.get("art", {}) as Dictionary).get("map", {}).get("shade", [])), r)
			"figure":
				var value := String(c.get("figure", ""))
				if kind == "FEA":
					value = str((b.get("fig", {}) as Dictionary).get("value", ""))
				elif kind == "CVR":
					var fig: Array = edition.get("figures", [])
					value = str(fig[0][1]) if not fig.is_empty() else ""
				_lines(T, items, PackedStringArray([value]), r, size, true, 1, INK, align)
			"cell_figure", "cell_caption":
				var cells: Array = c.get("cells", [])
				var i := int(part.get("cell", 0))
				if i < cells.size():
					var cell: Dictionary = cells[i]
					if String(part["p"]) == "cell_figure":
						_lines(T, items, PackedStringArray([str(cell.get("value", ""))]), r, size, true, 1)
					else:
						_lines(T, items, T.wrap_text(str(cell.get("label", "")), r.size.x, size, false), r, size, false, most, INK_SOFT)
			"label":
				_lines(T, items, PackedStringArray([String(c.get("label", ""))]), r, size, title, 1, color)
			"house":
				_lines(T, items, PackedStringArray([HOUSE]), r, size, title, 1, color)
			"page":
				_lines(T, items, PackedStringArray(["Page %d" % int(c.get("page", 0))]), r, size, title, 1, color)
			"from":
				_lines(T, items, PackedStringArray(["Continued from page %d" % int(b.get("jumped", 1))]), r, size, title, 1, color)
			"strap":
				if int(b.get("jump", 0)) > 0:
					_lines(T, items, PackedStringArray(["CONTINUED ON PAGE %d" % int(b["jump"])]), r, size, title, 1, color)
			"also":
				var idx: Array = edition.get("index", [])
				var bits_of := PackedStringArray()
				for row: Variant in idx:
					if row is Array and (row as Array).size() == 2:
						bits_of.append("%s %d" % [str(row[0]), int(row[1])])
				_lines(T, items, PackedStringArray(["ALSO INSIDE: " + ", ".join(bits_of)]), r, size, title, 1, color)
			"line":
				var first: PackedStringArray = T.sentences(c.get("body", []))
				_lines(T, items, T.wrap_text(first[0] if not first.is_empty() else "", r.size.x, size, title), r, size, title, 1, color, align)
			"cell_label", "cell_lines":   # herald_classifieds (row 14): the grid's cells (views/herald_classifieds.gd)
				items.append_array(_grid_cell(T, c, part, r))
	if kind in ["CVR", "FIG"]:
		stats["empty"] = 0


static func _photo_caption(edition: Dictionary, b: Dictionary, i: int, fallback: String) -> String:
	var ids: Array = b.get("photos", [])
	var id := String(ids[i]) if i >= 0 and i < ids.size() else ""
	if id != "":
		for row: Variant in edition.get("photos", []):
			if row is Dictionary and String((row as Dictionary).get("id", "")) == id:
				return String((row as Dictionary).get("caption", fallback))
	return fallback


## A table of rows: the first cell left, the others right aligned, one line each, a thin rule under each row.
static func _rows(T: GDScript, items: Array, rows: Array, r: Rect2, text_size: int, most: int) -> void:
	var y: float = r.position.y
	var tall: float = T.pitch(text_size, false)
	for i in mini(rows.size(), most):
		var row: Variant = rows[i]
		if not row is Array or (row as Array).is_empty():
			continue
		var cells: Array = row
		var right := PackedStringArray()
		for k in range(1, cells.size()):
			right.append(str(cells[k]))
		var right_text := "  ".join(right)
		var right_w: float = T.width_of(right_text, text_size, false)
		var left := str(cells[0])
		while left != "" and T.width_of(left, text_size, false) > r.size.x - right_w - 10.0:
			left = left.left(left.length() - 1)
		_line(T, items, left, r.position.x, y, r.size.x - right_w - 10.0, text_size, false)
		_line(T, items, right_text, r.position.x, y, r.size.x, text_size, false, INK, 2)
		items.append({"rule": Rect2(r.position.x, y + tall - 1.0, r.size.x, 1.0), "color": INK_SOFT})
		y += tall


# ------------------------------------------------------------------ drawn art (6.6)

## A photo slot without its photo: the map, the bars, the big number, else a tinted panel with a thin frame (6.6).
static func _art(T: GDScript, items: Array, edition: Dictionary, art: String, r: Rect2, _c: Dictionary) -> void:
	var drawn: Dictionary = edition.get("art", {})
	if art == "map" and drawn.get("map") is Dictionary:
		_map(T, items, (drawn["map"] as Dictionary).get("shade", []), r)
		return
	if art.begins_with("bars:"):
		var bars: Array = drawn.get("bars", [])
		var i := int(art.get_slice(":", 1))
		if i >= 0 and i < bars.size():
			_frame(items, r, 1.0)
			_bars(T, items, bars[i], r.grow(-8.0))
			return
	if art == "figure" and drawn.get("figure") is Dictionary:
		items.append({"rule": r, "color": TINT})
		_frame(items, r, 1.0)
		var fig: Dictionary = drawn["figure"]
		var text_size := clampi(int(r.size.y * 0.6), 24, 140)
		_line(T, items, str(fig.get("value", "")), r.position.x, r.position.y + (r.size.y - T.pitch(text_size, true)) / 2.0,
			r.size.x, text_size, true, INK, 1)
		return
	items.append({"rule": r, "color": TINT})
	_frame(items, r, 1.0)


## Bars from a baseline rule, the highest in ink, the others soft, a label under each (6.6).
static func _bars(T: GDScript, items: Array, chart: Variant, r: Rect2) -> void:
	if not chart is Dictionary:
		return
	var values: Array = (chart as Dictionary).get("values", [])
	var labels: Array = (chart as Dictionary).get("labels", [])
	if values.size() < 3:
		return
	var top := 0.0
	for v: Variant in values:
		top = maxf(top, float(v))
	var base := r.end.y - 22.0
	items.append({"rule": Rect2(r.position.x, base, r.size.x, 1.0), "color": INK})
	var step := r.size.x / values.size()
	for i in values.size():
		var v := float(values[i])
		var tall := 0.0 if top <= 0.0 else (base - r.position.y - 4.0) * v / top
		var x: float = r.position.x + i * step + step * 0.15
		if tall > 0.0:
			items.append({"rule": Rect2(x, base - tall, step * 0.7, tall), "color": INK if v >= top else INK_SOFT})
		if i < labels.size():
			_line(T, items, str(labels[i]).left(6), r.position.x + i * step, base + 2.0, step, 18, false,
				INK_SOFT, 1)


## Seven squares of 36 px, each filled up to its wet share (6.6).
static func _squares(T: GDScript, items: Array, shares: Array, r: Rect2) -> void:
	var step := minf(40.0, r.size.x / 7.0)
	for i in mini(7, shares.size()):
		var x: float = r.position.x + i * step
		var sq := Rect2(x, r.position.y, 36.0, 36.0)
		_frame(items, sq, 1.0)
		var wet := clampf(float(shares[i]) / 100.0, 0.0, 1.0)
		if wet > 0.0:
			items.append({"rule": Rect2(x, sq.end.y - 36.0 * wet, 36.0, 36.0 * wet), "color": INK_SOFT})
	if shares.is_empty():
		_line(T, items, "No days kept yet.", r.position.x, r.position.y, r.size.x, 18, false, INK_SOFT)


## The live district grid as equal cells, the shaded districts in ink; never by gang, turf or share (6.6).
static func _map(T: GDScript, items: Array, shade: Variant, r: Rect2) -> void:
	_frame(items, r, 2.0)
	var cells: Array = TurfCatalog.districts()
	var cols := 1
	var rows := 1
	for row: Dictionary in cells:
		cols = maxi(cols, int(row.get("col", 0)) + 1)
		rows = maxi(rows, int(row.get("row", 0)) + 1)
	var inner := r.grow(-8.0)
	var cw := inner.size.x / cols
	var ch := inner.size.y / rows
	var shaded: Array = shade if shade is Array else []
	for row: Dictionary in cells:
		var cell := Rect2(inner.position.x + int(row.get("col", 0)) * cw + 2.0, inner.position.y + int(row.get("row", 0)) * ch + 2.0,
			cw - 4.0, ch - 4.0)
		if shaded.has(String(row.get("name", ""))):
			items.append({"rule": cell, "color": INK})
		else:
			_frame(items, cell, 1.0)
	if cells.is_empty():
		_line(T, items, "Brookhatten", r.position.x, r.position.y + r.size.y / 2.0 - 12.0, r.size.x, 20, true, INK_SOFT, 1)


static func _frame(items: Array, r: Rect2, thick: float) -> void:
	items.append({"rule": Rect2(r.position.x, r.position.y, r.size.x, thick), "color": INK})
	items.append({"rule": Rect2(r.position.x, r.end.y - thick, r.size.x, thick), "color": INK})
	items.append({"rule": Rect2(r.position.x, r.position.y, thick, r.size.y), "color": INK})
	items.append({"rule": Rect2(r.end.x - thick, r.position.y, thick, r.size.y), "color": INK})


## 6.14: a block the sheet cannot draw: a tinted panel of its size with its text in plain lines.
static func _panel(T: GDScript, items: Array, r: Rect2, c: Dictionary) -> void:
	items.append({"rule": r, "color": TINT})
	var lines := PackedStringArray()
	for key: String in ["title", "head"]:
		if String(c.get(key, "")) != "":
			lines.append_array(T.wrap_text(String(c[key]), r.size.x - 12.0, 21, false))
	for line: Variant in c.get("lines", c.get("body", [])):
		lines.append_array(T.wrap_text(str(line), r.size.x - 12.0, 21, false))
	_lines(T, items, lines, r.grow(-6.0), 21, false, int((r.size.y - 12.0) / T.pitch(21, false)))


# ------------------------------------------------------------------ the page around the blocks

## Column rules between side by side stories, thin rules between stacked blocks, and the rule under the lead's head:
## heavy or double by the look's bit (6.3, 6.8).
static func _rules(T: GDScript, items: Array, kind: String, blocks: Array, bits: Variant) -> void:
	var style := String((bits as Dictionary).get("rule", "heavy")) if bits is Dictionary else "heavy"
	for a: Variant in blocks:
		var ra: Rect2 = T.rect_of(kind, int(a["col"]), int(a["row"]), int(a["w"]), int(a["h"]))
		var ga := String(T.KINDS.get(a["kind"], {}).get("group", ""))
		for b: Variant in blocks:
			if a == b:
				continue
			var rb: Rect2 = T.rect_of(kind, int(b["col"]), int(b["row"]), int(b["w"]), int(b["h"]))
			var gb := String(T.KINDS.get(b["kind"], {}).get("group", ""))
			# b right of a: a column rule in the gutter where both are stories
			if absf(rb.position.x - ra.end.x - T.GUT) < 1.0 and ga in ["story", "lead", "jump", "tease"] and gb in ["story", "lead", "jump", "tease"]:
				var top := maxf(ra.position.y, rb.position.y)
				var bottom := minf(ra.end.y, rb.end.y)
				if bottom > top:
					items.append({"rule": Rect2(ra.end.x + T.GUT / 2.0 - 0.5, top, 1.0, bottom - top), "color": INK_SOFT})
			# b under a: a thin rule in the row gutter; under the lead's head the look's rule
			if absf(rb.position.y - ra.end.y - T.GUT) < 1.0:
				var left := maxf(ra.position.x, rb.position.x)
				var right := minf(ra.end.x, rb.end.x)
				if right <= left:
					continue
				var y: float = ra.end.y + T.GUT / 2.0
				if ga == "head" and style == "double":
					items.append({"rule": Rect2(left, y - 2.0, right - left, 1.0), "color": INK})
					items.append({"rule": Rect2(left, y + 2.0, right - left, 1.0), "color": INK})
				elif ga == "head":
					items.append({"rule": Rect2(left, y - 2.0, right - left, 4.0), "color": INK})
				else:
					items.append({"rule": Rect2(left, y, right - left, 1.0), "color": INK_SOFT})


## The masthead zone of the front (6.3, 6.11): ears, nameplate, dateline, index strip; a strip above it on F6 and F7; the
## dark bar on F8.
static func _masthead(T: GDScript, items: Array, edition: Dictionary, front: String, bits: Variant, info: Dictionary) -> void:
	var m: float = T.MARGIN
	var wide: float = T.LIVE_W
	var title := _font(T, true)
	var number := "%s No. %d" % [("Monthly" if bool(edition.get("monthly", false)) else "Weekly") if bool(edition.get("weekly", false)) else "Daily", int(edition.get("n", 0))]   # herald_specials: a monthly review
	var price := String(info.get("price", ""))
	var date := String(info.get("date", edition.get("date", "")))
	if front == "F8":
		items.append({"rule": Rect2(m, 52, wide, 52), "color": INK})
		_line(T, items, PAPER, m, 58, wide, _fit(title, PAPER, wide - 300.0, 40), true, PAPER_COLOR, 1)
		_line(T, items, "No. %d" % int(edition.get("n", 0)), m + 10.0, 68, 200, 18, false, PAPER_COLOR)
		if price != "":
			_line(T, items, "Price " + price, m, 68, wide - 10.0, 18, false, PAPER_COLOR, 2)
		return
	var strip := ""
	if front == "F7":
		strip = "THE MONTH" if bool(edition.get("monthly", false)) else "THE WEEK"   # herald_specials (row 15): the monthly review
	elif front == "F6":
		strip = "SPECIAL EDITION" if String(edition.get("special", "")) != "" else "LATE NEWS"
	var y := 52.0
	var ear_lines := 3
	var name_size := 80
	if strip != "":
		items.append({"rule": Rect2(m, 52, wide, 40), "color": INK})
		_line(T, items, strip, m, 58, wide, 24, true, PAPER_COLOR, 1)
		y = 100.0
		ear_lines = 2
		name_size = 50
	var ear_h := 148.0 - 52.0 if strip == "" else 56.0
	var ears: Array = edition.get("ear", [])
	var framed: bool = bits is Dictionary and String((bits as Dictionary).get("ears", "open")) == "framed"
	for side in 2:
		var x: float = m if side == 0 else m + 5 * T.STEP_X
		var r := Rect2(x, y, T.STEP_X - T.GUT, ear_h)
		if framed:
			_frame(items, r, 1.0)
		var lines := PackedStringArray()
		if side < ears.size() and ears[side] is Array:
			for line: Variant in ears[side]:
				lines.append(str(line))
		_lines(T, items, lines, r.grow(-3.0), 20 if strip == "" else 18, false, ear_lines, INK, 1)
	var name_w: float = 4 * T.STEP_X - T.GUT
	var size := _fit(title, PAPER, name_w, name_size)
	_line(T, items, PAPER, m + T.STEP_X, y + maxf(0.0, (ear_h - T.pitch(size, true)) / 2.0), name_w, size, true, INK, 1)
	var rule_y := 156.0 if strip == "" else 162.0
	items.append({"rule": Rect2(m, rule_y, wide, 4.0), "color": INK})
	var line_y := rule_y + 8.0
	_line(T, items, number + (", special edition" if String(edition.get("special", "")) != "" else ""), m, line_y, wide, 20, false)
	_line(T, items, date, m, line_y, wide, 20, false, INK, 1)
	if price != "":
		_line(T, items, "Price " + price, m, line_y, wide, 20, false, INK, 2)
	items.append({"rule": Rect2(m, rule_y + 38.0, wide, 1.0), "color": INK})
	if strip == "":
		var parts := PackedStringArray()
		for row: Variant in edition.get("index", []):
			if row is Array and (row as Array).size() == 2:
				parts.append("%s %d" % [str(row[0]), int(row[1])])
		if not parts.is_empty():
			_line(T, items, "Inside: " + ", ".join(parts), m, 202.0, wide, 18, false, INK_SOFT)


## The folio line of an inside page (6.5): page, the paper's name, the date, a heavy rule under it.
static func _folio(T: GDScript, items: Array, page: int, info: Dictionary) -> void:
	var m: float = T.MARGIN
	var wide: float = T.LIVE_W
	_line(T, items, "Page %d" % page, m, 52, wide, 20, false, INK_SOFT)
	_line(T, items, PAPER, m, 52, wide, 20, false, INK_SOFT, 1)
	_line(T, items, String(info.get("date", "")), m, 52, wide, 20, false, INK_SOFT, 2)
	items.append({"rule": Rect2(m, 80, wide, 4.0), "color": INK})


## As today's plain layout: a rule, the paper and page number left, the stamp of purchase right.
static func _footer(items: Array, page: int, pages_n: int, bought: String) -> void:
	var font: Font = UITheme.font_body()
	var y := 1440.0 - 52.0 - 24.0
	items.append({"rule": Rect2(52, y - 10.0, 976, 1.0), "color": INK})
	var text := "%s, page %d of %d" % [PAPER, page, pages_n]
	items.append({"text": text, "at": Vector2(52, y), "width": -1.0, "size": 20, "font": font, "color": INK_SOFT,
		"align": HORIZONTAL_ALIGNMENT_LEFT, "box": Rect2(52, y, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x, 24)})
	if bought != "":
		var stamp := "Bought %s" % bought
		var w := font.get_string_size(stamp, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		items.append({"text": stamp, "at": Vector2(1028.0 - w, y), "width": -1.0, "size": 20, "font": font, "color": INK_SOFT,
			"align": HORIZONTAL_ALIGNMENT_LEFT, "box": Rect2(1028.0 - w, y, w, 24)})


## The biggest size up to `most` at which the text is one line in `width`.
static func _fit(font: Font, text: String, width: float, most: int) -> int:
	var now := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, most).x
	return most if now <= width else maxi(12, int(floor(most * width / now)) - 1)


# ------------------------------------------------------------------ herald_classifieds (row 14)

## One cell of the classifieds grid as items, drawn by views/herald_classifieds.gd; nothing when that file is missing
## or the box holds no cells (the cells stay blank, as before).
static func _grid_cell(T: GDScript, c: Dictionary, part: Dictionary, r: Rect2) -> Array:
	if not c.get("cells") is Array:
		return []
	var view: Variant = load(T.resource_path.get_base_dir().path_join("herald_classifieds.gd"))
	if not view is GDScript:
		return []
	var out: Variant = (view as GDScript).call(&"cell_items", T, c, part, r)
	return out if out is Array else []
