extends Node
## The Herald's set pages drawn (switch `herald_blocks`): the masthead and the grand heading of every page, then every
## block at its place and size, composed by the same function that measured it on the server (compose in
## views/newspaper_templates.gd), the drawn pictures (the city's map, a skyline) and the photo slots.
## MIT License, Copyright (c) 2026 Rekington. Docs: docs/herald_blocks.md.
##
## Pure and static. Used by views/newspaper.gd (pages_for). An edition without pages of this version (an old copy, or one
## the server had no time for) gets them here by the same build. Any failure (no fonts, a block off the page) gives
## {problem}, and the view draws the plain layout instead. Loaded as a piece by main.gd; setup does nothing.
##
## Items are those of views/newspaper.gd's _Print: {text, at, width, size, font, align, color} (one line each, drawn
## without wrapping), {rule: Rect2, color}, {picture: Texture2D, rect: Rect2} (a city photo put in by herald_photos), and for
## the exchanges' graphs {line: PackedVector2Array, width, color, box} and {area: PackedVector2Array, color, box}.

const PAPER_COLOR := Color(0.87, 0.85, 0.78)
const INK := Color(0.1, 0.1, 0.1)
const INK_SOFT := Color(0.3, 0.3, 0.3)
const TINT := Color(0.81, 0.79, 0.72)
const PAPER := "The Brookhatten Herald"
const MOTTO := "The city's own paper, printed in the city"


func setup(_hood, _net) -> void:
	pass


static var _made := {}   # the last old edition laid out here: {of: its hash, edition}, so a photo coming in does not do it again


## The edition with pages of this version: itself, or a copy laid out here (never the copy in a player's pocket).
static func laid_out(T: GDScript, edition: Dictionary) -> Dictionary:
	if T.can_draw(edition.get("layout")):
		return edition
	var key := edition.hash()
	if int(_made.get("of", 0)) != key:
		var copy := edition.duplicate(true)
		T.build(copy, {}, {"budget_ms": 100000})
		_made = {"of": key, "edition": copy}
	return _made["edition"]


## The edition as pages. info: {bought ("" or the long date of purchase), date (the long date), price ("$2" or ""),
## photos: {photo id or slot key: Texture2D}}. Returns {pages: [[item]], blocks: [{page, kind, rect, ref}], slots:
## [{key, id, page, rect}], empty: [[the biggest empty rectangle, all empty] a page], problem: ""}.
static func pages(T: GDScript, given: Dictionary, info: Dictionary) -> Dictionary:
	var out := {"pages": [], "blocks": [], "slots": [], "empty": [], "problem": ""}
	if T.font_of(true) == null or T.font_of(false) == null:
		out["problem"] = "no fonts"
		return out
	var edition := laid_out(T, given)
	var list: Array = (edition["layout"] as Dictionary).get("pages", [])
	if list.size() < T.PAGES.size() or list.size() > T.PAGES.size() + T.EXCHANGES_MOST:
		out["problem"] = "%d pages" % list.size()
		return out
	for p in list.size():
		var page: Dictionary = list[p]
		var items: Array = []
		if p == 0:
			_masthead(T, items, edition, info)
		else:
			_heading(T, items, page, p + 1, edition, info)
		var blocks: Array = page.get("blocks", [])
		for bi in blocks.size():
			var b: Dictionary = blocks[bi]
			var at := Rect2(float(b["r"][0]), float(b["r"][1]), float(b["r"][2]), float(b["r"][3]))
			_block(T, items, edition, b, at, "%d.%d.0" % [p, bi], info, out["slots"])
			(out["blocks"] as Array).append({"page": p + 1, "kind": b["kind"], "rect": at, "ref": String(b.get("ref", ""))})
		if page.get("rules") is Array:   # where this page's layout has its rules
			for r: Array in page["rules"]:
				_rule(items, float(r[0]), float(r[1]), float(r[2]), float(r[3]), INK_SOFT)
		_between(T, items, blocks, p == 0 or String(page.get("kind", "")) == "exchange", page.has("rules"))
		_footer(T, items, p + 1, list, info)
		var paper := Rect2(Vector2.ZERO, T.PAGE)
		var boxes: Array = []
		for item: Dictionary in items:
			var box: Rect2 = item.get("box", item.get("rule", item.get("rect", Rect2())))
			if not paper.encloses(box):
				out["problem"] = "page %d: '%s' is off the page" % [p + 1, item.get("text", "a rule")]
				return out
			boxes.append(box)
		(out["empty"] as Array).append(T.empty_of(boxes))
		(out["pages"] as Array).append(items)
	return out


## One line of text, never wrapped; returns the y under it.
static func _line(T: GDScript, items: Array, text: String, x: float, y: float, width: float, text_size: int, title: bool,
		color := INK, align := 0) -> float:
	var font: Font = T.font_of(title)
	var w: float = T.width_of(text, text_size, title)
	var at := x
	if align == 1:
		at = x + maxf(0.0, (width - w) / 2.0)
	elif align == 2:
		at = x + maxf(0.0, width - w)
	var tall: float = T.pitch(text_size, title)
	if text != "":
		items.append({"text": text, "at": Vector2(at, y), "width": -1.0, "size": text_size, "font": font, "color": color,
			"align": HORIZONTAL_ALIGNMENT_LEFT, "box": Rect2(at, y, minf(w, width), tall)})
	return y + tall


static func _rule(items: Array, x: float, y: float, w: float, h: float, color := INK) -> void:
	items.append({"rule": Rect2(x, y, w, h), "color": color})


static func _block(T: GDScript, items: Array, edition: Dictionary, b: Dictionary, at: Rect2, key: String, info: Dictionary,
		slots: Array) -> void:
	var marks: Array = b["m"] if b.get("m") is Array else []
	if not b.get("m") is Array:   # else the outside of somebody else's copy comes as print (server modules/newspaper.gd outside_of)
		T.compose(edition, b, at.size.x, int(b["s"]), float(b.get("l", 0.0)), marks)
	var colors := [INK, INK_SOFT, PAPER_COLOR, TINT]
	for m: Dictionary in marks:
		if m.has("t"):
			_line(T, items, String(m["t"]), at.position.x + float(m["x"]), at.position.y + float(m["y"]), float(m["w"]), int(m["s"]),
				bool(m["b"]), colors[int(m["c"])], int(m["a"]))
		elif m.has("r"):
			var r: Rect2 = m["r"]
			_rule(items, at.position.x + r.position.x, at.position.y + r.position.y, r.size.x, r.size.y, colors[int(m["c"])])
		elif m.has("l") or m.has("f"):
			var points := PackedVector2Array()
			for point: Vector2 in (m["l"] if m.has("l") else m["f"]):
				points.append(at.position + point)
			if m.has("l"):
				items.append({"line": points, "width": float(m.get("w", 2.0)), "color": colors[int(m["c"])], "box": T.box_of(points)})
			else:
				items.append({"area": points, "color": colors[int(m["c"])], "box": T.box_of(points)})
		elif m.has("p"):
			var r: Rect2 = m["p"]
			_picture(T, items, b, Rect2(at.position + r.position, r.size), key, info, slots)
		elif m.has("g"):
			var r: Rect2 = m["g"]
			var bars: Array = (edition.get("art", {}) as Dictionary).get("bars", [])
			if int(m["i"]) < bars.size():
				_bars(T, items, bars[int(m["i"])], Rect2(at.position + r.position, r.size), int(m["s"]))


# ------------------------------------------------------------------ pictures and drawn art

static func _picture(T: GDScript, items: Array, b: Dictionary, r: Rect2, key: String, info: Dictionary, slots: Array) -> void:
	var ids: Array = b.get("photos", [])
	var id := String(ids[0]) if not ids.is_empty() else ""
	slots.append({"key": key, "id": id, "page": int(key.get_slice(".", 0)) + 1, "rect": r})
	var picture: Variant = (info.get("photos", {}) as Dictionary).get(id if id != "" else key)
	if picture is Texture2D:
		items.append({"picture": picture, "rect": r})
	else:
		var art := String(b.get("art", "day:0"))
		var plan: Dictionary = T.map_plan(art.substr(4), r.size.x, r.size.y) if art.begins_with("map:") else {}
		if not plan.is_empty():
			_map(T, items, plan, r)
		elif art.begins_with("map:"):   # a paper from before, or a world without this city's borders
			_skyline(items, "day", art.hash() % 1000, r)
		else:
			_skyline(items, art.get_slice(":", 0), int(art.get_slice(":", 1)), r)
	_frame(items, r, 2.0)


## The city as the Herald's own artist cuts it in wood: a sun behind clouds, two rows of houses with lit windows, the
## water in front. `how`: day, night, fog, rain or water. The same seed always gives the same picture.
static func _skyline(items: Array, how: String, city_seed: int, r: Rect2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("skyline %d" % city_seed).hash()
	var night := how == "night"
	var far := Color(0.42, 0.42, 0.4) if night else INK_SOFT
	_rule(items, r.position.x, r.position.y, r.size.x, r.size.y, INK_SOFT if night else TINT)
	var u := r.size.y / 60.0
	var ground := r.position.y + r.size.y * (0.62 if how == "water" else 0.84)
	var sx := r.position.x + r.size.x * rng.randf_range(0.2, 0.8)   # the sun, in slices
	for i in 9:
		var dy := (i - 4) * 1.6
		var half := sqrt(maxf(0.0, 56.0 - dy * dy)) * u
		_rule(items, sx - half, r.position.y + (14.0 + dy) * u, half * 2.0, u * 0.9, PAPER_COLOR)
	for i in (40 if night else 0):   # stars
		_rule(items, r.position.x + r.size.x * rng.randf_range(0.01, 0.98), r.position.y + rng.randf_range(2.0, 30.0) * u, u * 0.5, u * 0.5, PAPER_COLOR)
	for i in (0 if night else 7):   # clouds
		var w := r.size.x * rng.randf_range(0.08, 0.3)
		_rule(items, r.position.x + (r.size.x - w) * rng.randf(), r.position.y + rng.randf_range(4.0, 22.0) * u, w, u * 0.5, INK_SOFT)
	for row in 2:   # the far row soft, the near one in ink
		var x := r.position.x
		while x < r.end.x - 1.0:
			var w := minf(rng.randf_range(5.0, 11.0) * u, r.end.x - x)
			var h := (rng.randf_range(20.0, 38.0) if row == 0 else rng.randf_range(9.0, 27.0)) * u * (0.7 if how == "water" else 1.0)
			_rule(items, x, ground - h, w, h, far if row == 0 else INK)
			if row == 0 and w > 7.0 * u:
				_rule(items, x + w * 0.45, ground - h - 4.0 * u, u * 0.6, 4.0 * u, far)
			if row == 1:
				var wx := x + u * 1.2
				while wx < x + w - u * 1.8:
					var wy := ground - h + u * 1.5
					while wy < ground - u * 2.0:
						if rng.randf() < 0.45:
							_rule(items, wx, wy, u * 0.9, u * 1.2, PAPER_COLOR)
						wy += u * 2.6
					wx += u * 2.0
			x += w + (u * 0.4 if row == 1 else 0.0)
	_rule(items, r.position.x, ground, r.size.x, r.end.y - ground, INK_SOFT)
	for i in (12 if how == "water" else 5):
		var w := r.size.x * rng.randf_range(0.2, 0.7)
		_rule(items, r.position.x + (r.size.x - w) * rng.randf(), ground + (1.4 + i * 1.7) * u, w, u * 0.45, TINT)
	for i in (12 if how == "fog" else 0):
		var w := r.size.x * rng.randf_range(0.3, 0.9)
		_rule(items, r.position.x + (r.size.x - w) * rng.randf(), r.position.y + (18.0 + i * 3.0) * u, w, u * 1.1, TINT)
	for i in (110 if how == "rain" else 0):
		var h := rng.randf_range(2.0, 5.0) * u
		_rule(items, r.position.x + r.size.x * rng.randf_range(0.005, 0.99), r.position.y + (r.size.y - h) * rng.randf(), u * 0.3, h, PAPER_COLOR if i % 2 == 0 else INK_SOFT)


## Bars from a baseline, the highest in ink, its price over each and the paper's number under it.
static func _bars(T: GDScript, items: Array, chart: Dictionary, r: Rect2, text_size: int) -> void:
	var values: Array = chart.get("values", [])
	var labels: Array = chart.get("labels", [])
	var top := 0.0
	for v: Variant in values:
		top = maxf(top, float(v))
	var tall: float = T.pitch(text_size, false)
	var base := r.end.y - tall - 4.0
	var step := r.size.x / maxi(1, values.size())
	for i in values.size():
		var v := float(values[i])
		var h := 0.0 if top <= 0.0 else (base - r.position.y - tall) * v / top
		_rule(items, r.position.x + (i + 0.12) * step, base - h, step * 0.76, h, INK if v >= top else INK_SOFT)
		_line(T, items, "%d" % int(round(v)), r.position.x + i * step, base - h - tall, step, text_size, false, INK, 1)
		if i < labels.size():
			_line(T, items, String(labels[i]).trim_prefix("No. "), r.position.x + i * step, base + 2.0, step, text_size, false, INK_SOFT, 1)
	_rule(items, r.position.x, base, r.size.x, 2.0)


## The city as newspaper_templates.gd map_plan lays it out: every district on its own borders, the streets between them, a
## heavy line where the city ends, `here` in black, north and a bar with metres at the left. Never by gang, turf or share.
static func _map(T: GDScript, items: Array, plan: Dictionary, r: Rect2) -> void:
	_rule(items, r.position.x, r.position.y, r.size.x, r.size.y, TINT)
	var s := int(plan["s"])
	for cell: Dictionary in plan["cells"]:
		var box := Rect2(r.position + (cell["r"] as Rect2).position, (cell["r"] as Rect2).size)
		var block := box.grow(-2.5)   # what is left between two of them is the street
		_rule(items, block.position.x, block.position.y, block.size.x, block.size.y, INK if bool(cell["here"]) else PAPER_COLOR)
		if not bool(cell["here"]):
			_frame(items, block, 1.0)
		var out: Array = cell["out"]
		if bool(out[0]):
			_rule(items, box.position.x - 2.0, box.position.y - 2.0, box.size.x + 4.0, 4.0)
		if bool(out[1]):
			_rule(items, box.end.x - 2.0, box.position.y - 2.0, 4.0, box.size.y + 4.0)
		if bool(out[2]):
			_rule(items, box.position.x - 2.0, box.end.y - 2.0, box.size.x + 4.0, 4.0)
		if bool(out[3]):
			_rule(items, box.position.x - 2.0, box.position.y - 2.0, 4.0, box.size.y + 4.0)
		var lines: PackedStringArray = cell["lines"]
		var tall: float = T.pitch(s, false)
		if float(cell["beside"]) > 0.0:   # its name beside it, on a short line
			var x := r.position.x + float(cell["beside"])
			var mid := box.position.y + box.size.y / 2.0
			_rule(items, box.end.x - 8.0, mid, x - box.end.x + 4.0, 1.5)
			_line(T, items, lines[0], x, mid - tall / 2.0, T.width_of(lines[0], s, false) + 4.0, s, false, INK, 0)
			continue
		var y := box.position.y + (box.size.y - lines.size() * tall) / 2.0
		for line: String in lines:
			y = _line(T, items, line, box.position.x + 3.0, y, box.size.x - 6.0, s, false, PAPER_COLOR if bool(cell["here"]) else INK, 1)
	var mid_x: float = r.position.x + T.MAP_SIDE / 2.0 - 2.0
	var top := r.position.y + 16.0
	_line(T, items, "N", mid_x - 20.0, top, 40.0, 22, true, INK, 1)
	top += T.pitch(22, true) + 2.0
	var arrow := PackedVector2Array([Vector2(mid_x, top), Vector2(mid_x + 9.0, top + 22.0), Vector2(mid_x - 9.0, top + 22.0)])
	items.append({"area": arrow, "color": INK, "box": T.box_of(arrow)})
	_rule(items, mid_x - 1.5, top + 20.0, 3.0, 22.0)
	var long := float(plan["bar"]) * float(plan["scale"])
	var low := r.end.y - 20.0
	_line(T, items, "%d m" % int(plan["bar"]), mid_x - 44.0, low - 8.0 - T.pitch(20, false), 88.0, 20, false, INK, 1)
	_rule(items, mid_x - long / 2.0, low, long, 3.0)
	_rule(items, mid_x - long / 2.0, low - 6.0, 2.0, 9.0)
	_rule(items, mid_x + long / 2.0 - 2.0, low - 6.0, 2.0, 9.0)


static func _frame(items: Array, r: Rect2, thick: float) -> void:
	_rule(items, r.position.x, r.position.y, r.size.x, thick)
	_rule(items, r.position.x, r.end.y - thick, r.size.x, thick)
	_rule(items, r.position.x, r.position.y, thick, r.size.y)
	_rule(items, r.end.x - thick, r.position.y, thick, r.size.y)


# ------------------------------------------------------------------ the page around the blocks

## A thin rule in every gap between two stories, and on a page that names no `rules` (one printed before the bank of
## layouts) the rule between its two columns. `none`: the front and an exchange's page, whose blocks have rules of their own.
static func _between(T: GDScript, items: Array, blocks: Array, none: bool, ruled: bool) -> void:
	if none:
		return
	if not ruled:
		_rule(items, T.MARGIN + T.COL_W + T.GUT / 2.0 - 0.5, T.TOP, 1.0, T.BOTTOM - T.TOP, INK_SOFT)
	for i in range(1, blocks.size()):
		var a: Array = blocks[i - 1]["r"]
		var b: Array = blocks[i]["r"]
		if String(blocks[i]["kind"]) == "STORY" and absf(float(a[0]) - float(b[0])) < 1.0 and absf(float(a[2]) - float(b[2])) < 1.0:   # every other kind opens with rules of its own
			var y := (float(a[1]) + float(a[3]) + float(b[1])) / 2.0
			_rule(items, float(b[0]), y, float(b[2]), 1.0, INK_SOFT)


## The front's masthead: the name of the paper over the whole width, its motto (or what makes this edition special),
## and one line with the number, the day and the price.
static func _masthead(T: GDScript, items: Array, edition: Dictionary, info: Dictionary) -> void:
	var m: float = T.MARGIN
	var wide: float = T.LIVE_W
	_rule(items, m, 52.0, wide, 6.0)
	_rule(items, m, 61.0, wide, 2.0)
	var s := _fit(T, PAPER, wide, 150)
	var y := _line(T, items, PAPER, m, 72.0, wide, s, true, INK, 1)
	var special := String(edition.get("special", ""))
	var strip := ""
	if special != "":
		strip = "EXTRA" if special == "extra" else "SPECIAL EDITION"
	elif bool(edition.get("monthly", false)):
		strip = "THE MONTH IN REVIEW"
	elif bool(edition.get("weekly", false)):
		strip = "THE WEEK IN REVIEW"
	if strip != "":
		_rule(items, m, y + 2.0, wide, 34.0)
		_line(T, items, strip, m, y + 5.0, wide, 26, true, PAPER_COLOR, 1)
	else:
		_line(T, items, MOTTO, m, y + 3.0, wide, 24, false, INK_SOFT, 1)
	y += 42.0
	_rule(items, m, y, wide, 2.0)
	_line(T, items, "No. %d" % int(edition.get("n", 0)), m, y + 5.0, wide, 26, false)
	_line(T, items, String(info.get("date", "")), m, y + 5.0, wide, 26, false, INK, 1)
	if String(info.get("price", "")) != "":
		_line(T, items, "Price " + String(info["price"]), m, y + 5.0, wide, 26, false, INK, 2)
	_rule(items, m, y + 41.0, wide, 6.0)


## The grand heading of an inside page: the paper, its number and day, the page's own name as big as the width lets it,
## and what the page is for.
static func _heading(T: GDScript, items: Array, page: Dictionary, number: int, edition: Dictionary, info: Dictionary) -> void:
	var m: float = T.MARGIN
	var wide: float = T.LIVE_W
	_line(T, items, "%s, No. %d" % [PAPER, int(edition.get("n", 0))], m, 48.0, wide, 24, false)
	_line(T, items, String(info.get("date", "")), m, 48.0, wide - 110.0, 24, false, INK, 2)
	_line(T, items, "Page %d" % number, m, 46.0, wide, 26, true, INK, 2)
	_rule(items, m, 80.0, wide, 6.0)
	_rule(items, m, 89.0, wide, 2.0)
	var name := String(page.get("name", ""))
	var s := _fit(T, name, wide, 96)
	_line(T, items, name, m, 97.0 + (102.0 - T.pitch(s, true)) / 2.0, wide, s, true, INK, 1)
	_line(T, items, String(page.get("motto", "")), m, 196.0, wide, 24, false, INK_SOFT, 1)
	_rule(items, m, 229.0, wide, 2.0)
	_rule(items, m, 234.0, wide, 5.0)


## The foot: where the reader is, and when this copy was bought if that was not on the day itself.
static func _footer(T: GDScript, items: Array, page: int, list: Array, info: Dictionary) -> void:
	var y: float = T.BOTTOM + 12.0
	_rule(items, T.MARGIN, y - 4.0, T.LIVE_W, 2.0)
	var next := "The end. Good day."
	if page < list.size():
		var to := String((list[page - 1] as Dictionary).get("next", (list[page] as Dictionary).get("name", "")))   # next: on somebody else's copy
		next = "Turn to page %d%s" % [page + 1, " for " + to if to != "" else ""]
	_line(T, items, next, T.MARGIN, y, T.LIVE_W, 22, false, INK_SOFT)
	var bought := String(info.get("bought", ""))
	if bought != "" and bought != String(info.get("date", "")):
		_line(T, items, "Bought %s" % bought, T.MARGIN, y, T.LIVE_W, 22, false, INK_SOFT, 2)


## The biggest even size up to `most` at which the text is one line in `width`.
static func _fit(T: GDScript, text: String, width: float, most: int) -> int:
	var s := most
	while s > 20 and T.width_of(text, s, true) > width * 0.995:
		s -= 2
	return s
