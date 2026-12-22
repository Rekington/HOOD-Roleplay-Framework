extends Node
## Our gang territory on the game's own map (J30, docs/territory.md "The game's map"). MIT License, Copyright (c) 2026 Rekington.
##
## The map window's TERRITORY button shows the game's story: the family against the Harbour Boys, in percent. While the switch
## `territory` is on it shows what the Territory page shows instead, from the very same answer of the server (`_state` in
## views/territory.gd): nothing more is asked for or kept here. Who may know nothing (citizens, police, somebody else's
## phone) sees names and borders and a line why. Officers on duty also see the districts of the Harbour Boys calls they have
## on their map anyway (`police_markers`, ids "harbour:<shop>").
##
## patches/territory_map_draw.gd hands MapWindow._draw_territory (ui/map_window.gd) to draw(). The geometry stays the
## game's (HELPERS); what a district is, its colour, border, crest and words are ours. With the switch off or on another
## server draw() says false and the game draws its own. The gang's own places over it are parts/turf_marks.gd.
## patches/territory_map_tag.gd, _cinematic.gd and _planner.gd ask on() and hide the game's old turf words elsewhere.

const META := &"hood_rp_turf_map"
const TURF := &"hood_rp_territory"
const MARKS := &"hood_rp_turf_marks"   # parts/turf_marks.gd: this gang's own places, drawn over the districts
const FEATURE := "territory"
const POLL := 3.0                  # seconds between asks while the map shows it: pacts and sleeping claims push nothing
const HARBOUR_CALL := "harbour:"   # modules/territory.gd _harbour_take
const HELPERS := [&"_grid_point", &"_cell_poly", &"_region_loops", &"_crest_size", &"_caption"]
const CORNERS := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
const WHITE := Color(0.93, 0.92, 0.86)
const GREY := Color(0.62, 0.62, 0.58)
const BLUE := Color(0.36, 0.64, 0.98)
const BACK := Color(0.02, 0.02, 0.02, 0.82)
const INSET := 2.5                 # px a border stands inside its region, so two neighbours' borders lie side by side
const LOW := 46.0                  # px: a district this flat on the screen has room for its name only
## kind: [colour, fill, dash, gap, speed (px a second), width]. Dash 0: one whole line. The colours of "gang" are GANGS, its
## borders BORDERS.
const KINDS := {
	"mine": [TurfCatalog.COLOR_KASTEL, 0.28, 14.0, 9.0, 26.0, 3.0],
	"asleep": [TurfCatalog.COLOR_KASTEL, 0.07, 3.0, 9.0, 0.0, 2.0],
	"ally": [BLUE, 0.22, 0.0, 0.0, 0.0, 3.0],
	"war": [TurfCatalog.COLOR_CONTESTED, 0.28, 8.0, 5.0, 60.0, 5.0],
	"gang": [WHITE, 0.24, 0.0, 0.0, 0.0, 3.0],
	"harbour": [TurfCatalog.COLOR_HARBOUR, 0.2, 14.0, 9.0, 26.0, 3.0],
	"open": [WHITE, 0.09, 8.0, 8.0, 0.0, 2.0],
	"free": [GREY, 0.03, 0.0, 0.0, 0.0, 1.0],
	"neutral": [GREY, 0.0, 0.0, 0.0, 0.0, 1.0],
	"hidden": [GREY, 0.0, 0.0, 0.0, 0.0, 1.0],
}
## Colours no kind above has. A gang's look is the server's number: colour first, then the border.
const GANGS := [Color(0.67, 0.52, 0.98), Color(0.98, 0.55, 0.82), Color(0.80, 0.60, 0.42), Color(0.80, 0.28, 0.70),
	Color(0.98, 0.76, 0.66), Color(0.80, 0.78, 0.98)]
const BORDERS := [[0.0, 0.0], [26.0, 7.0], [7.0, 7.0], [2.0, 5.0]]   # dash, gap
const CREST_SIDES := [4, 6, 3, 8]   # the crest's corners, with the border
const LEGEND := [["mine", "Your gang"], ["asleep", "Yours, asleep"], ["ally", "Pact with you"], ["war", "At war with you"],
	["gang", "Other gangs, a colour each"], ["harbour", "The Harbour Boys"], ["open", "Free, you can claim"],
	["free", "Free, too far"], ["neutral", "Nobody's, ever"]]
## With the server's switch `turf_homes_map` on (`homes` in its answer) nobody is told that a district is free: the Harbour
## Boys may be there, and that has to be found out.
const LEGEND_FOUND := {"open": "Nobody known, you can claim", "free": "Nobody known, too far", "harbour": "Harbour Boys, found by you"}
const TAP_MARKS := "Click a mark for the way."
const ONLY_GANGS := "Only gangs know who holds what."
const ASKING := "Asking the server..."

var hood
var net: Node
var _calls := {}        # district id -> true: where this officer's Harbour Boys calls are
var _poll := 0.0
var _legend: PanelContainer
var _legend_for := ""   # what stands in it
var _said := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	net.on("police_markers", _on_markers)
	net.active_changed.connect(func(_on: bool) -> void: _calls = {})


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)
	if is_instance_valid(_legend):
		_legend.queue_free()


## Is our territory what the map shows (for the patches)?
func on() -> bool:
	return net != null and bool(net.feature_on(FEATURE)) and bool(net.feature_on("gangs"))


## The whole list each time, empty when the officer goes off duty (parts/police_markers.gd).
func _on_markers(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("markers") is Array:
		return
	_calls = {}
	for row: Variant in (data as Dictionary)["markers"]:
		if not row is Dictionary or not String((row as Dictionary).get("id", "")).begins_with(HARBOUR_CALL):
			continue
		var at: Variant = (row as Dictionary).get("at")
		if at is Array and (at as Array).size() >= 3:
			var district := TurfCatalog.district_at(Vector3(float(at[0]), float(at[1]), float(at[2])))
			_calls[String(district.get("id", ""))] = true


func _process(delta: float) -> void:
	var win: Control = UIManager.find_window(&"map") as Control if UIManager != null else null
	if win == null or not bool(win.get(&"is_open")) or not bool(win.get(&"_show_territory")) or not on():
		_poll = 0.0
		if is_instance_valid(_legend):
			_legend.visible = false
		return
	_poll -= delta
	if _poll <= 0.0:
		_poll = POLL
		var turf := _turf()
		if turf != null:
			turf.call(&"ask_state")
	_update_legend(win)


# ------------------------------------------------------------------ what each district is

func _turf() -> Object:
	var found: Variant = Engine.get_meta(TURF) if Engine.has_meta(TURF) else null
	return found as Object if found is Object and is_instance_valid(found) else null


## The last answer about territory, {} while there is none.
func _state() -> Dictionary:
	var turf := _turf()
	var state: Variant = turf.get(&"_state") if turf != null else null
	return state if state is Dictionary else {}


func _by_place() -> bool:
	return knows() and bool(_state().get("homes", false))


func knows() -> bool:
	return bool(_state().get("ok", false))


## Every district of the game's map as it looks to this player: id -> {kind, owner, tint, color, words, key, base}.
## Neighbours with the same key are one region.
func districts() -> Dictionary:
	var state := _state()
	var known := knows()
	var areas := {}
	var sleeping := {}
	var base := ""
	if known:
		for row: Variant in state.get("areas", []):
			if row is Dictionary:
				areas[String((row as Dictionary).get("id", ""))] = row
		for row: Variant in state.get("mine", []):
			if row is Dictionary and bool((row as Dictionary).get("asleep", false)):
				sleeping[String((row as Dictionary).get("area", ""))] = true
		base = String((state.get("base", {}) as Dictionary).get("area", ""))
	var out := {}
	for row: Dictionary in TurfCatalog.districts():
		var id := String(row["id"])
		var look := {}
		if areas.has(id):
			look = _look_of(areas[id], sleeping.has(id))
		elif not known and _calls.has(id):
			look = _look("harbour")
		else:
			look = _look("hidden")
		look["base"] = base != "" and base == id
		out[id] = look
	return out


func _look_of(area: Dictionary, asleep: bool) -> Dictionary:
	var owner_name := String(area.get("owner", ""))
	match String(area.get("who", "")):
		"mine":
			return _look("mine", owner_name)
		"harbour":
			return _look("harbour", "", 0, _ago(area))
		"neutral":
			return _look("neutral")
		"gang":
			var tint := int(area.get("tint", 0))
			match String(area.get("rel", "")):
				"allied":
					return _look("ally", owner_name, tint, "Allied")
				"truce":
					return _look("ally", owner_name, tint, "Truce")
				"war":
					return _look("war", owner_name, tint, "At war")
			return _look("gang", owner_name, tint)
	if asleep:
		return _look("asleep")
	return _look("open" if bool(area.get("open", false)) else "free")


## How long ago this gang found the Harbour Boys there, "" when the server does not say.
func _ago(area: Dictionary) -> String:
	if not area.has("hours"):
		return ""
	var hours := int(area["hours"])
	if hours < 1:
		return hood.t("just now")
	return String(hood.t("%d h ago")) % hours if hours < 48 else String(hood.t("%d d ago")) % floori(hours / 24.0)


func _look(kind: String, owner_name := "", tint := 0, tag := "") -> Dictionary:
	var words := owner_name
	match kind:
		"harbour":
			words = hood.t("The Harbour Boys")
		"asleep":
			words = hood.t("Yours, asleep")
		"open", "free":
			words = hood.t("Nobody known") if _by_place() else hood.t("Free")
		"neutral":
			words = hood.t("Nobody's")
	if tag != "":
		words = "%s, %s" % [words, hood.t(tag)]
	var color: Color = KINDS[kind][0]
	if kind == "gang":
		color = GANGS[posmod(tint, GANGS.size())]
	return {"kind": kind, "owner": owner_name, "tint": tint, "color": color, "words": words.to_upper(),
		"key": kind + "|" + owner_name}


func _border_of(look: Dictionary) -> Array:
	var kind: Array = KINDS[look["kind"]]
	if String(look["kind"]) != "gang":
		return kind
	var border: Array = BORDERS[_style(look)]
	return [kind[0], kind[1], border[0], border[1], kind[4], kind[5]]


func _style(look: Dictionary) -> int:
	return posmod(floori(int(look["tint"]) / float(GANGS.size())), BORDERS.size())


## Neighbouring districts of the same holder as one: [{key, look, cells: [Vector2i]}].
func regions() -> Array[Dictionary]:
	var looks := districts()
	var at := {}
	for row: Dictionary in TurfCatalog.districts():
		at[Vector2i(int(row["col"]), int(row["row"]))] = looks[String(row["id"])]
	var seen := {}
	var out: Array[Dictionary] = []
	for start: Vector2i in at:
		if seen.has(start):
			continue
		var key := String(at[start]["key"])
		var cells: Array[Vector2i] = []
		var open: Array[Vector2i] = [start]
		seen[start] = true
		while not open.is_empty():
			var cell: Vector2i = open.pop_back()
			cells.append(cell)
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var next := cell + step
				if at.has(next) and not seen.has(next) and String(at[next]["key"]) == key:
					seen[next] = true
					open.append(next)
		out.append({"key": key, "look": at[start], "cells": cells})
	return out


# ------------------------------------------------------------------ drawing

## In place of MapWindow._draw_territory, inside its canvas' own draw. False: not ours, the game draws its map. True also
## when there is nothing to draw: the story's numbers never show while our territory is on.
func draw(win: Control) -> bool:
	if not on():
		return false
	var canvas := win.get(&"_territory") as Control
	var rig := WorldMapRig.current
	if canvas == null or rig == null or not rig.is_active():
		return true
	for helper: StringName in HELPERS:
		if not win.has_method(helper):
			if not _said:
				_said = true
				hood.log_error("territory map: the game's map has no %s any more, nothing is drawn" % helper, "hood_rp")
			return true
	var font := UITheme.font_title()
	var looks := districts()
	var rows := {}
	var points := {}
	for row: Dictionary in TurfCatalog.districts():
		var cell := Vector2i(int(row["col"]), int(row["row"]))
		rows[cell] = row
		for corner: Vector2i in CORNERS:
			if not points.has(cell + corner):
				points[cell + corner] = rig.world_to_screen(win.call(&"_grid_point", cell + corner), canvas.size)
	var crests := {}   # cell -> crest size
	for region: Dictionary in regions():
		var look: Dictionary = region["look"]
		var cells: Array = region["cells"]
		var fill: Color = look["color"]
		fill.a = float(KINDS[look["kind"]][1])
		var whole := true
		for cell: Vector2i in cells:
			var poly: PackedVector2Array = win.call(&"_cell_poly", cell, points)
			if poly.is_empty():
				whole = false
			elif fill.a > 0.0:
				canvas.draw_colored_polygon(poly, fill)
		if not whole:
			continue
		for loop: PackedVector2Array in win.call(&"_region_loops", cells, points):
			_draw_border(canvas, inset(loop, INSET), look, float(win.get(&"_trim_t")))
		if String(look["kind"]) in ["mine", "ally", "war", "gang", "harbour"]:
			var best := _middle_cell(cells)
			var size := float(win.call(&"_crest_size", win.call(&"_cell_poly", best, points)))
			crests[best] = size
			_draw_crest(canvas, _centre(win, best, points) - Vector2(0.0, size * 0.45), size, look, font)
	for cell: Vector2i in rows:
		var poly: PackedVector2Array = win.call(&"_cell_poly", cell, points)
		if not poly.is_empty():
			_draw_words(win, canvas, font, poly, rows[cell], looks[String(rows[cell]["id"])], float(crests.get(cell, 0.0)))
	var marks: Variant = Engine.get_meta(MARKS) if Engine.has_meta(MARKS) else null
	if marks is Object and is_instance_valid(marks):
		(marks as Object).call(&"draw", canvas, rig, font, _state())
	return true


func _centre(win: Control, cell: Vector2i, points: Dictionary) -> Vector2:
	var poly: PackedVector2Array = win.call(&"_cell_poly", cell, points)
	return (poly[0] + poly[1] + poly[2] + poly[3]) * 0.25


## The district closest to the region's middle, as the game picks it.
func _middle_cell(cells: Array) -> Vector2i:
	var middle := Vector2.ZERO
	for cell: Vector2i in cells:
		middle += Vector2(cell)
	middle /= float(cells.size())
	var best: Vector2i = cells[0]
	for cell: Vector2i in cells:
		if Vector2(cell).distance_squared_to(middle) < Vector2(best).distance_squared_to(middle):
			best = cell
	return best


## The district's name, who holds it, and the headquarters' mark.
func _draw_words(win: Control, canvas: Control, font: Font, poly: PackedVector2Array, row: Dictionary, look: Dictionary,
		crest: float) -> void:
	var color: Color = look["color"]
	var at := (poly[0] + poly[1] + poly[2] + poly[3]) * 0.25
	if crest > 0.0:
		at.y += crest * 0.12 + 14.0
	win.call(&"_caption", font, at, hood.t(String(row["name"])).to_upper(), 13, WHITE if String(look["kind"]) != "hidden" else color)
	if poly[0].distance_to(poly[3]) < LOW and crest <= 0.0:
		return
	if String(look["words"]) != "":
		at.y += 16.0
		win.call(&"_caption", font, at, fit(font, String(look["words"]), 13, maxf(poly[0].distance_to(poly[1]) - 12.0, 80.0)), 13, color)
	if bool(look["base"]):
		at.y += 17.0
		var words: String = String(hood.t("Headquarters")).to_upper()
		var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		win.call(&"_caption", font, at + Vector2(8.0, 0.0), words, 13, WHITE)
		_draw_house(canvas, at + Vector2(-wide * 0.5 - 4.0, -5.0), WHITE)


## `text` no wider than `width`, its end cut off with dots.
static func fit(font: Font, text: String, size: int, width: float) -> String:
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
		return text
	var cut := text
	while cut.length() > 1 and font.get_string_size(cut + "...", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		cut = cut.left(-1)
	return cut.strip_edges() + "..."


## A closed loop of the game's (clockwise, its last point is its first) moved `by` px to its inside.
static func inset(loop: PackedVector2Array, by: float) -> PackedVector2Array:
	var n := loop.size() - 1
	if n < 3:
		return loop
	var out := PackedVector2Array()
	for i in n:
		var before := (loop[i] - loop[(i + n - 1) % n]).normalized()
		var after := (loop[i + 1] - loop[i]).normalized()
		var a := Vector2(-before.y, before.x)
		var b := Vector2(-after.y, after.x)
		out.append(loop[i] + (a + b) / maxf(1.0 + a.dot(b), 0.5) * by)
	out.append(out[0])
	return out


func _draw_border(canvas: Control, loop: PackedVector2Array, look: Dictionary, seconds: float) -> void:
	if loop.size() < 2:
		return
	var border := _border_of(look)
	var color: Color = look["color"]
	var dash := float(border[2])
	var width := float(border[5])
	if dash <= 0.0:
		canvas.draw_polyline(loop, Color(color, 0.95 if width > 1.0 else 0.5), width, true)
		return
	canvas.draw_polyline(loop, Color(color, 0.35), 2.0, true)
	var dashes := PackedVector2Array()
	var period := dash + float(border[3])
	var phase := seconds * float(border[4])
	var walked := 0.0
	for i in loop.size() - 1:
		var length := loop[i].distance_to(loop[i + 1])
		if length < 0.5:
			continue
		var dir := (loop[i + 1] - loop[i]) / length
		var d := fposmod(phase - walked, period) - period
		while d < length:
			if d + dash > 0.0:
				dashes.append(loop[i] + dir * maxf(d, 0.0))
				dashes.append(loop[i] + dir * minf(d + dash, length))
			d += period
		walked += length
	if dashes.size() >= 2:
		canvas.draw_multiline(dashes, Color(color, 0.95), width)


## The Harbour Boys' anchor is the game's. A gang has a plate with its first letters: your own is round, the others have as many
## corners as their border says.
func _draw_crest(canvas: Control, at: Vector2, size: float, look: Dictionary, font: Font) -> void:
	var color: Color = look["color"]
	if String(look["kind"]) == "harbour":
		GangEmblem.paint(canvas, TurfCatalog.HARBOUR, at, size, color)
		return
	var sides := 32 if String(look["kind"]) == "mine" else int(CREST_SIDES[_style(look)])
	var plate := PackedVector2Array()
	for i in sides:
		plate.append(at + Vector2.UP.rotated(TAU * i / sides) * size * 0.5)
	canvas.draw_colored_polygon(plate, BACK)
	plate.append(plate[0])
	canvas.draw_polyline(plate, color, maxf(1.5, size * 0.06), true)
	var letters := initials(String(look["owner"]))
	var px := maxi(roundi(size * 0.3), 9)
	var wide := font.get_string_size(letters, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	canvas.draw_string(font, at + Vector2(-wide * 0.5, px * 0.36), letters, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


## "The Zebra Crew" -> "TZ", "Yak" -> "YA".
static func initials(gang: String) -> String:
	var words := gang.strip_edges().split(" ", false)
	if words.size() >= 2:
		return (words[0].left(1) + words[1].left(1)).to_upper()
	return gang.strip_edges().left(2).to_upper()


func _draw_house(canvas: Control, at: Vector2, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-7, 0), at + Vector2(0, -7), at + Vector2(7, 0)]), color)
	canvas.draw_rect(Rect2(at + Vector2(-5, 0), Vector2(10, 6)), color)
	canvas.draw_rect(Rect2(at + Vector2(-1.5, 2), Vector2(3, 4)), BACK)


# ------------------------------------------------------------------ the key

## [[kind, words]] of what is on the map now, then the plain lines under them.
func legend_rows() -> Array:
	var kinds := {}
	for look: Dictionary in districts().values():
		kinds[look["kind"]] = true
	var rows: Array = []
	for row: Array in LEGEND:
		if kinds.has(row[0]):
			rows.append([row[0], LEGEND_FOUND[row[0]]] if _by_place() and LEGEND_FOUND.has(row[0]) else row)
	return rows


func legend_lines() -> Array[String]:
	var out: Array[String] = []
	if knows():
		if _by_place() and not (_state().get("marks", []) as Array).is_empty():
			out.append(TAP_MARKS)
		return out
	if _state().is_empty():
		out.append(ASKING)
		return out
	out.append(ONLY_GANGS)
	var reason := String(_state().get("reason", ""))
	if reason != "":
		out.append(reason)
	return out


func _update_legend(win: Control) -> void:
	if not is_instance_valid(_legend) or _legend.get_parent() != win:
		if is_instance_valid(_legend):
			_legend.queue_free()
		_legend = PanelContainer.new()
		_legend.name = "HoodRpTurfKey"
		_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_legend.z_index = 3   # over the pins
		_legend.add_theme_stylebox_override("panel", UITheme.flat(Color(UITheme.PANEL, 0.86), UITheme.BORDER, 1, 8, UITheme.RADIUS_WINDOW))
		win.add_child(_legend)
		_legend_for = ""
	var rows := legend_rows()
	var lines := legend_lines()
	var now := JSON.stringify([rows, lines])
	if now != _legend_for:
		_legend_for = now
		_fill_legend(rows, lines)
	_legend.visible = true
	_legend.size = _legend.get_combined_minimum_size()
	_legend.position = _legend_place(win)


func _fill_legend(rows: Array, lines: Array[String]) -> void:
	for child: Node in _legend.get_children():
		_legend.remove_child(child)
		child.queue_free()
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	_legend.add_child(box)
	for row: Array in rows:
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_constant_override("separation", 8)
		var sample := Control.new()
		sample.custom_minimum_size = Vector2(30, 16)
		sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sample.draw.connect(_draw_sample.bind(sample, String(row[0])))
		line.add_child(sample)
		line.add_child(_words(hood.t(String(row[1])), UITheme.TEXT))
		box.add_child(line)
	for text: String in lines:
		box.add_child(_words(hood.t(text), UITheme.TEXT_DIM))


func _words(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UITheme.font_body())
	label.add_theme_font_size_override("font_size", UITheme.FONT_SM)
	label.add_theme_color_override("font_color", color)
	return label


## A little district: its fill and border, "Other gangs" in three of their colours.
func _draw_sample(sample: Control, kind: String) -> void:
	var rect := Rect2(Vector2.ONE, sample.size - Vector2(2, 2))
	if kind == "gang":
		for i in 3:
			var part := Rect2(rect.position + Vector2(rect.size.x * i / 3.0, 0.0), Vector2(rect.size.x / 3.0, rect.size.y))
			sample.draw_rect(part, GANGS[i])
		return
	var look := _look(kind)
	var fill: Color = look["color"]
	fill.a = float(KINDS[kind][1])
	sample.draw_rect(rect, fill)
	_draw_border(sample, PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y), rect.position]), look, 0.0)


## On the left, next to the map's own bar (title, TERRITORY, CLOSE), never on it.
func _legend_place(win: Control) -> Vector2:
	var high := win.size.y
	var y := 16.0
	var bar := win.get(&"_panel") as Control
	if bar != null and bar.size.y < high * 0.5:
		var top := bar.global_position.y - win.global_position.y
		y = top + bar.size.y + 12.0 if top + bar.size.y * 0.5 < high * 0.5 else top - _legend.size.y - 12.0
	return Vector2(16.0, clampf(y, 16.0, maxf(high - _legend.size.y - 16.0, 16.0)))
