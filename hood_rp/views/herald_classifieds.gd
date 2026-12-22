extends Node
## The Herald's classifieds grid on the sheet (switch `herald_classifieds`, row 14 of the final build; newsroom phase 14,
## docs/research/herald_newsroom.md 4.12, 4.13.13 and grid I6). MIT License, Copyright (c) 2026 Rekington.
## Docs: docs/herald_classifieds.md.
##
## Pure and static. views/newspaper_flow.gd hands every ADS cell part here (cell_label, cell_lines) with the box the
## server laid out (data/herald_layout.gd, herald_classifieds part): {cells: [{label, lines, head?, of}]}, column by
## column, the top cell of each column its head ("HELP WANTED", "FOR SALE", "CLASSIFIEDS", "SMALL ADS"). Legal and
## coded cells look the same (4.13.13); they only never share a column. Without the switch the server sends no such
## box and nothing here runs. Loaded as a piece by main.gd; setup does nothing.
##
## Items are those of views/newspaper.gd's _Print: {text, at, width, size, font, align, color, box} and {rule, color}.

const INK := Color(0.1, 0.1, 0.1)
const INK_SOFT := Color(0.3, 0.3, 0.3)
const HEAD_SIZE := 30


func setup(_hood, _net) -> void:
	pass


## The items of one cell part `part` ({p: "cell_label" | "cell_lines", cell, size, lines}) placed at `r` on the page.
static func cell_items(T: GDScript, c: Dictionary, part: Dictionary, r: Rect2) -> Array:
	var out: Array = []
	var cells: Variant = c.get("cells")
	var i := int(part.get("cell", -1))
	if not cells is Array or i < 0 or i >= (cells as Array).size() or not (cells as Array)[i] is Dictionary:
		return out
	var cell: Dictionary = (cells as Array)[i]
	var label := String(cell.get("label", ""))
	var text_size := int(part.get("size", 20))
	var label_part := String(part.get("p", "")) == "cell_label"
	if bool(cell.get("head", false)):   # the column's head: a heavy rule, then the head in the title font
		if label_part:
			out.append({"rule": Rect2(r.position.x, r.position.y, r.size.x, 3.0), "color": INK})
		else:
			var fit: Dictionary = T.fit_head(label.to_upper(), r.size.x, HEAD_SIZE, 1)
			var heads: PackedStringArray = fit["lines"]
			if not heads.is_empty():
				_line(T, out, heads[0], Vector2(r.position.x, r.position.y), r.size.x, int(fit["size"]), true, INK)
		return out
	if label == "" and (cell.get("lines", []) as Array).is_empty():
		return out   # a blank cell under a short column
	if label_part:
		if i > 0:   # a thin rule in the gutter above every cell but a column's first
			out.append({"rule": Rect2(r.position.x, r.position.y - 12.0, r.size.x, 1.0), "color": INK_SOFT})
		_line(T, out, label.to_upper(), r.position, r.size.x, text_size, false, INK)
		return out
	var words := PackedStringArray()
	for line: Variant in cell.get("lines", []):
		words.append(str(line))
	var lines: PackedStringArray = T.wrap_text(" ".join(words), r.size.x, text_size, false)
	var most := maxi(1, int(part.get("lines", 3)))
	var y: float = r.position.y
	for k in mini(lines.size(), most):
		var text := lines[k]
		if k == most - 1 and lines.size() > most:
			text = _ellipsis(T, text, r.size.x, text_size)
		_line(T, out, text, Vector2(r.position.x, y), r.size.x, text_size, false, INK)
		y += T.pitch(text_size, false)
	return out


## One line of text, never wrapped (views/newspaper_flow.gd _line, left aligned).
static func _line(T: GDScript, out: Array, text: String, at: Vector2, width: float, text_size: int, title: bool, color: Color) -> void:
	var font: Font = T.font_of(title)
	if font == null or text == "":
		return
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
	var tall: float = T.pitch(text_size, title)
	out.append({"text": text, "at": at, "width": -1.0, "size": text_size, "font": font, "color": color,
		"align": HORIZONTAL_ALIGNMENT_LEFT, "box": Rect2(at.x, at.y, minf(w, width), minf(tall, font.get_height(text_size)))})


static func _ellipsis(T: GDScript, text: String, width: float, text_size: int) -> String:
	var t := text
	while t != "" and float(T.width_of(t + "...", text_size, false)) > width * 0.98:
		t = t.left(t.length() - 1)
	return t.strip_edges() + "..."
