extends Node
## A gang's own places on the game's map (F8.2, "Buildings a gang extorts"; docs/territory.md "Place by place"). MIT License,
## Copyright (c) 2026 Rekington.
##
## While the map shows TERRITORY, every place that pays the player's gang has a mark of its own at its real door: shops, bars,
## blocks of homes and the homes in them. Also a door that was won in a block that is not theirs yet, and a shop whose
## keeper told this gang that he pays the Harbour Boys. Its name and what waits there stand beside it, or show under the
## pointer; a tap marks the way. Marks too close to each other gather in one with a number, a tap opens it.
##
## Everything comes from `marks` in the server's answer to this gang (views/territory.gd `_state`, server data/turf_map.gd):
## nothing else is asked for, nothing is kept, and without `homes` in it (switch `turf_homes_map`) nothing is drawn.
##
## parts/territory_map.gd calls draw() at the end of its own. patches/territory_map_click.gd (MapWindow.click_map) asks tap()
## first. The way is a marker on this client alone, as parts/police_markers.gd makes them: the player's own marker
## (MapWindow.set_marker) is shown to EVERYBODY in the city, and would tell them where the gang's places are.
## A mark hangs LIFT px over its spot, so the game's own shop pin stays free under it.

const META := &"hood_rp_turf_marks"
const TURF_MAP := &"hood_rp_turf_map"
const OFF := Vector2(-1, -1)      # WorldMapRig.world_to_screen: not on the screen
const LIFT := 32.0
const RADIUS := 11.0
const TOUCH := 15.0               # px round a mark that count as on it
const GATHER := 27.0              # marks closer than this become one
const SPREAD := 160.0             # a block this wide on the screen shows its doors, a smaller one is one mark
const RING := 46.0                # the first ring of an opened mark, the next ones RING_STEP further out
const RING_STEP := 32.0
const RING_GAP := 34.0            # px between two marks on a ring
const NAMES := 6                  # names under the pointer at a gathered mark
const TEXT_PX := 13
const WHITE := Color(0.93, 0.92, 0.86)
const BACK := Color(0.02, 0.02, 0.02, 0.88)
const WAY_KEY := 1900000052       # a player id nobody has; its colour (PingMarker.color_for) is green, police use ...05
const WAY_NAMES := &"hood_rp_marker_names"   # parts/police_markers.gd: what such a marker is called
const ARRIVE_M := 4.0             # metres, up and down as well: a door upstairs is not reached from the street

var hood
var net: Node
var _open := {}          # the opened mark: {keys: Array, at: Vector3, height}
var _way := Vector3.ZERO   # the place that is marked now, ZERO for none
var _spots: Array = []   # what the last draw put on the screen, for tap(): [{at, foot, marks}]


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	net.active_changed.connect(func(_on: bool) -> void:
		_clear()
		_end_way())


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)
	_end_way()


# ------------------------------------------------------------------ the way there

## Marks the way to a place, for this player only; the same place again takes it off.
func way(at: Vector3, title: String) -> void:
	if at == _way:
		_end_way()
		hood.ui.toast(hood.t("Mark taken off."), 0)
		return
	_way = at
	var names: Variant = Engine.get_meta(WAY_NAMES) if Engine.has_meta(WAY_NAMES) else null
	if names is Dictionary:
		(names as Dictionary)[WAY_KEY] = title
	MapWindow.set_peer_marker(WAY_KEY, at)
	hood.ui.toast(hood.t("Marked on your map."), 1)


func _end_way() -> void:
	if _way == Vector3.ZERO:
		return
	_way = Vector3.ZERO
	MapWindow.set_peer_marker(WAY_KEY, Vector3.ZERO)
	var names: Variant = Engine.get_meta(WAY_NAMES) if Engine.has_meta(WAY_NAMES) else null
	if names is Dictionary:
		(names as Dictionary).erase(WAY_KEY)


## Gone when the player is there.
func _process(_delta: float) -> void:
	if _way == Vector3.ZERO:
		return
	var player := UIManager.local_player as Player if UIManager != null else null
	if player != null and is_instance_valid(player) and player.is_inside_tree() \
			and player.global_position.distance_to(_way) <= ARRIVE_M:
		_end_way()


func _clear() -> void:
	_open = {}
	_spots = []


# ------------------------------------------------------------------ what there is

## One row for each place, from the server's answer: {key, what, kind, name, line, at, doors: [the same for each home]}.
func places(state: Dictionary) -> Array:
	var out: Array = []
	if not bool(state.get("ok", false)) or not bool(state.get("homes", false)) or not state.get("marks") is Array:
		return out
	for row: Variant in state["marks"]:
		if not row is Dictionary or not _is_spot((row as Dictionary).get("at")):
			continue
		var mark: Dictionary = row
		var what := String(mark.get("what", ""))
		var key := "%s|%s" % [what, String(mark.get("id", ""))]
		var doors: Array = []
		for home: Variant in mark.get("doors", []):
			if not home is Dictionary or not _is_spot((home as Dictionary).get("at")):
				continue
			var door := String((home as Dictionary).get("name", "")).replace("Door ", "%s " % hood.t("Door"))
			var level := int((home as Dictionary).get("floor", 0))
			doors.append({"key": key + "|" + String((home as Dictionary).get("door", "")), "what": what, "kind": "home", "doors": [],
				"name": "%s, %s, %s" % [String(mark.get("name", "")), hood.t("ground floor") if level <= 0 else String(hood.t("floor %d")) % level, door],
				"line": _door_line(mark, home), "at": _point((home as Dictionary)["at"])})
		out.append({"key": key, "what": what, "kind": String(mark.get("kind", "")), "name": String(mark.get("name", "")),
			"line": _line(mark), "at": _point(mark["at"]), "doors": doors})
	return out


static func _is_spot(at: Variant) -> bool:
	return at is Array and (at as Array).size() >= 3


static func _point(at: Array) -> Vector3:
	return Vector3(float(at[0]), float(at[1]), float(at[2]))


## What waits there.
func _line(mark: Dictionary) -> String:
	match String(mark.get("what", "")):
		"pays":
			if bool(mark.get("ask", false)):
				return hood.t("Ask them first")
			return String(hood.t("$%d waiting")) % int(mark.get("pot", 0))
		"asleep":
			return hood.t("Asleep, collect to wake it")
		"doors":
			return String(hood.t("%d of %d doors pay you")) % [int(mark.get("won", 0)), int(mark.get("need", 0))]
		"harbour":
			var hours := int(mark.get("hours", 0))
			if hours < 1:
				return hood.t("Harbour Boys, asked just now")
			return String(hood.t("Harbour Boys, asked %d h ago")) % hours if hours < 48 \
				else String(hood.t("Harbour Boys, asked %d d ago")) % floori(hours / 24.0)
	return ""


func _door_line(mark: Dictionary, home: Dictionary) -> String:
	if String(mark.get("what", "")) == "doors":
		var minutes := ceili(int(home.get("left", 0)) / 60.0)
		return String(hood.t("Pays you, counts for %d h more")) % ceili(minutes / 60.0) if minutes >= 60 \
			else String(hood.t("Pays you, counts for %d min more")) % maxi(minutes, 1)
	if String(mark.get("what", "")) == "asleep":
		return hood.t("Asleep, collect to wake it")
	return String(hood.t("$%d waiting in the block")) % int(mark.get("pot", 0))


# ------------------------------------------------------------------ gathering

## What stands on the screen: [{at, foot, marks: [one or more], fan}], the opened one last. `project`: a place in the world
## to where it is on the screen, OFF when it is not.
func arrange(all: Array, project: Callable) -> Array:
	var by_key := {}
	for place: Dictionary in all:
		by_key[place["key"]] = place
		for home: Dictionary in place["doors"]:
			by_key[home["key"]] = home
	var opened: Array = []
	for key: String in _open.get("keys", []):
		if by_key.has(key):
			opened.append(by_key[key])
	var hidden := {}
	for mark: Dictionary in opened:
		hidden[mark["key"]] = true
	if opened.is_empty():
		_open = {}
	elif _open.has("block"):
		hidden[_open["block"]] = true
	var loose: Array = []
	for place: Dictionary in all:
		if hidden.has(place["key"]):
			continue
		var homes: Array = place["doors"]
		var shown: Array = []
		var box := Rect2()
		for home: Dictionary in homes:
			var p: Vector2 = project.call(home["at"])
			if p == OFF:
				continue
			box = Rect2(p, Vector2.ZERO) if shown.is_empty() else box.expand(p)
			shown.append([p, home])
		if maxf(box.size.x, box.size.y) >= SPREAD:
			for row: Array in shown:
				if not hidden.has((row[1] as Dictionary)["key"]):
					loose.append(row)
			continue
		var spot: Vector2 = project.call(place["at"])
		if spot != OFF:
			loose.append([box.get_center() if not shown.is_empty() else spot, place])
	var out := gather(loose, GATHER)
	for spot: Dictionary in out:
		spot["at"] = (spot["foot"] as Vector2) - Vector2(0.0, LIFT)
		spot["fan"] = false
	if not opened.is_empty():
		var middle: Vector2 = project.call(_open["at"])
		if middle != OFF:
			var ring := ring_spots(opened.size())
			for i in opened.size():
				var foot: Vector2 = project.call(opened[i]["at"])
				out.append({"at": middle + ring[i], "foot": foot if foot != OFF else middle, "marks": [opened[i]], "fan": true})
	return out


## [[point, mark], ...] -> [{foot, marks}]: a mark joins the first group that began within `px` of it; the group stands in
## the middle of its marks.
static func gather(loose: Array, px: float) -> Array:
	var groups: Array = []
	for row: Array in loose:
		var point: Vector2 = row[0]
		var home := {}
		for group: Dictionary in groups:
			if point.distance_to(group["first"]) <= px:
				home = group
				break
		if home.is_empty():
			groups.append({"first": point, "sum": point, "marks": [row[1]]})
		else:
			home["sum"] = (home["sum"] as Vector2) + point
			(home["marks"] as Array).append(row[1])
	var out: Array = []
	for group: Dictionary in groups:
		out.append({"foot": (group["sum"] as Vector2) / float((group["marks"] as Array).size()), "marks": group["marks"]})
	return out


## Room for `count` marks round a middle, ring after ring.
static func ring_spots(count: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var radius := RING
	while out.size() < count:
		var fits := maxi(floori(TAU * radius / RING_GAP), 1)
		var here := mini(fits, count - out.size())
		for i in here:
			out.append(Vector2.UP.rotated(TAU * i / here) * radius)
		radius += RING_STEP
	return out


# ------------------------------------------------------------------ drawing

## At the end of parts/territory_map.gd draw(), on the same canvas.
func draw(canvas: Control, rig: Object, font: Font, state: Dictionary) -> void:
	var all := places(state)
	if all.is_empty():
		_clear()
		return
	var height := float(rig.call(&"height"))
	if not _open.is_empty() and absf(height - float(_open["height"])) > 1.0:
		_open = {}   # zoomed: they stand elsewhere now
	var whole := Rect2(Vector2.ZERO, canvas.size)
	_spots = arrange(all, func(at: Vector3) -> Vector2: return rig.call(&"world_to_screen", at, canvas.size)).filter(
		func(s: Dictionary) -> bool: return whole.grow(RADIUS).has_point(s["at"]))
	var mouse := canvas.get_local_mouse_position()
	var under := _at(mouse)
	for spot: Dictionary in _spots:
		_draw_mark(canvas, font, spot, is_same(spot, under))
	_draw_names(canvas, font, whole)
	if not under.is_empty():
		_draw_tip(canvas, font, whole, under, mouse)


func _at(point: Vector2) -> Dictionary:
	for i in range(_spots.size() - 1, -1, -1):   # the ones drawn last lie on top
		if point.distance_to((_spots[i] as Dictionary)["at"]) <= TOUCH:
			return _spots[i]
	return {}


func _color(what: String) -> Color:
	match what:
		"harbour":
			return TurfCatalog.COLOR_HARBOUR
		"asleep":
			return Color(TurfCatalog.COLOR_KASTEL, 0.5)
	return TurfCatalog.COLOR_KASTEL


func _draw_mark(canvas: Control, font: Font, spot: Dictionary, hot: bool) -> void:
	var at: Vector2 = spot["at"]
	var marks: Array = spot["marks"]
	var first: Dictionary = marks[0]
	var color := _color(String(first["what"]))
	for mark: Dictionary in marks:
		if String(mark["what"]) != String(first["what"]):
			color = WHITE
	canvas.draw_line(at, spot["foot"], Color(color, 0.7), 1.5, true)
	canvas.draw_circle(spot["foot"], 2.5, color)
	canvas.draw_circle(at, RADIUS + (3.5 if hot else 1.5), color)
	canvas.draw_circle(at, RADIUS, BACK)
	if marks.size() > 1:
		_middle(canvas, font, at, str(marks.size()), color)
		return
	match String(first["kind"]):
		"home":
			_draw_house(canvas, at, color, String(first["what"]) == "doors")
		"bar":
			canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-6, -6), at + Vector2(6, -6), at + Vector2(0, 1)]), color)
			canvas.draw_line(at, at + Vector2(0, 6), color, 1.5)
			canvas.draw_line(at + Vector2(-3.5, 6), at + Vector2(3.5, 6), color, 1.5)
		_:
			canvas.draw_rect(Rect2(at + Vector2(-6, -6), Vector2(12, 4)), color)   # an awning over a window
			canvas.draw_rect(Rect2(at + Vector2(-5, -1), Vector2(10, 7)), color, false, 1.5)
	if not (first["doors"] as Array).is_empty():
		var badge := at + Vector2(RADIUS, -RADIUS)
		canvas.draw_circle(badge, 7.5, color)
		_middle(canvas, font, badge, str((first["doors"] as Array).size()), BACK, 10)


func _draw_house(canvas: Control, at: Vector2, color: Color, hollow: bool) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-7, -0.5), at + Vector2(0, -7), at + Vector2(7, -0.5)]), color)
	canvas.draw_rect(Rect2(at + Vector2(-5, 0), Vector2(10, 6)), color, not hollow, 1.5 if hollow else -1.0)
	if not hollow:
		canvas.draw_rect(Rect2(at + Vector2(-1.5, 2), Vector2(3, 4)), BACK)


func _middle(canvas: Control, font: Font, at: Vector2, text: String, color: Color, px := TEXT_PX) -> void:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	canvas.draw_string(font, at + Vector2(-wide * 0.5, px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


## Name and what waits, right of a mark, where there is room for it: never over another mark or another name.
func _draw_names(canvas: Control, font: Font, whole: Rect2) -> void:
	var taken: Array[Rect2] = []
	for spot: Dictionary in _spots:
		taken.append(Rect2(spot["at"], Vector2.ZERO).grow(RADIUS))
	for spot: Dictionary in _spots:
		if (spot["marks"] as Array).size() != 1:
			continue
		var mark: Dictionary = spot["marks"][0]
		var lines: Array = [String(mark["name"]), String(mark["line"])]
		var at: Vector2 = (spot["at"] as Vector2) + Vector2(RADIUS + 9.0, 0.0)
		var box := Rect2(at - Vector2(0.0, TEXT_PX + 1.0), Vector2(_wide(font, lines), TEXT_PX * 2.0 + 6.0))
		if not whole.encloses(box) or taken.any(func(r: Rect2) -> bool: return r.intersects(box)):
			continue
		taken.append(box)
		_outlined(canvas, font, at - Vector2(0.0, 2.0), lines[0], WHITE)
		_outlined(canvas, font, at + Vector2(0.0, TEXT_PX), lines[1], _color(String(mark["what"])))


func _wide(font: Font, lines: Array) -> float:
	var out := 0.0
	for line: String in lines:
		out = maxf(out, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_PX).x)
	return out


func _outlined(canvas: Control, font: Font, at: Vector2, text: String, color: Color) -> void:
	canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_PX, 5, Color(0, 0, 0, 0.9))
	canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_PX, color)


## The lines of a mark under the pointer.
func tip_lines(marks: Array) -> Array:
	if marks.size() == 1:
		return [String(marks[0]["name"]), String(marks[0]["line"]),
			hood.t("Click for every door") if not (marks[0]["doors"] as Array).is_empty() else hood.t("Click to mark the way")]
	var out: Array = []
	for mark: Dictionary in marks.slice(0, NAMES):
		out.append("%s: %s" % [mark["name"], mark["line"]])
	if marks.size() > NAMES:
		out.append(String(hood.t("and %d more")) % (marks.size() - NAMES))
	out.append(hood.t("Click to open"))
	return out


func _draw_tip(canvas: Control, font: Font, whole: Rect2, spot: Dictionary, mouse: Vector2) -> void:
	var lines := tip_lines(spot["marks"])
	var step := TEXT_PX + 5.0
	var box := Rect2(mouse + Vector2(16, 18), Vector2(_wide(font, lines) + 20.0, step * lines.size() + 12.0))
	box.position.x = clampf(box.position.x, 4.0, maxf(whole.end.x - box.size.x - 4.0, 4.0))
	if box.end.y > whole.end.y - 4.0:
		box.position.y = mouse.y - box.size.y - 10.0
	canvas.draw_rect(box, BACK)
	canvas.draw_rect(box, Color(_color(String(spot["marks"][0]["what"])), 0.8), false, 1.0)
	for i in lines.size():
		canvas.draw_string(font, box.position + Vector2(10.0, step * (i + 1) + 1.0), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1,
			TEXT_PX, WHITE if i < lines.size() - 1 else Color(WHITE, 0.6))


# ------------------------------------------------------------------ a click

## MapWindow.click_map (patches/territory_map_click.gd), before the game puts its marker there. True: it was ours.
func tap(win: Control, screen: Vector2) -> bool:
	var canvas := win.get(&"_territory") as Control
	var map: Variant = Engine.get_meta(TURF_MAP) if Engine.has_meta(TURF_MAP) else null
	if canvas == null or not canvas.is_visible_in_tree() or not is_instance_valid(map) or not bool(map.on()):
		return false
	var spot := _at(screen)
	if spot.is_empty():
		if _open.is_empty():
			return false
		_open = {}   # beside an opened one: it closes
		return true
	var marks: Array = spot["marks"]
	var one: Dictionary = marks[0]
	if marks.size() > 1 or not (one["doors"] as Array).is_empty():
		var rig := WorldMapRig.current
		open_up(marks, rig.height() if rig != null else 0.0)
		Sfx.play_ui(&"ui_menu_click", -14.0)
		return true
	Sfx.play_ui(&"ui_menu_click", -10.0)
	way(one["at"], String(one["name"]))
	return true


## A gathered mark shows what is in it, a block its homes.
func open_up(marks: Array, height: float) -> void:
	var inside := marks
	_open = {}
	if marks.size() == 1:
		inside = marks[0]["doors"]
		_open["block"] = marks[0]["key"]
	var middle := Vector3.ZERO
	var keys: Array = []
	for mark: Dictionary in inside:
		middle += mark["at"]
		keys.append(mark["key"])
	_open["keys"] = keys
	_open["at"] = middle / float(inside.size())
	_open["height"] = height
