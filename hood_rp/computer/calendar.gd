extends HBoxContainer
## HOOD 2000: the Calendar. The city counts days, not months, so it shows them 28 at a time. What the player wrote is kept
## on their own PC (os_store.gd, "calendar"); when rent, bills and deals fall due comes from the server, for this player
## only (modules/computer_files.gd). MIT License, Copyright (c) 2026 Rekington. Design 3.11.

const ACROSS := 7
const DAYS := 28
const INKS := {"own": Color("4a7fbd"), "bill": Color("c26d1f"), "lease": Color("8c2a1f"), "deal": Color("2f7a3a")}

var _os
var _first := 1                # the first day shown
var _day := 1                  # the picked one
var _own: Array = []           # {day, hour, title, repeat: days, 0 never}
var _city: Array = []          # {day, kind, title}
var _grid: GridContainer
var _list: VBoxContainer
var _head: Label
var _delete_tool: Button


class Cell extends Button:
	var page
	var day := 1

	func _draw() -> void:
		var os = page._os
		var on: bool = page._day == day
		draw_rect(Rect2(Vector2.ZERO, size), os.look["select"] if on else (os.CONTENT if day >= GameState.day else os.PANEL))
		draw_rect(Rect2(Vector2.ZERO, size), os.SHADE, false, 1.0)
		if day == GameState.day:
			draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Color("c2402f"), false, 2.0)
		var type: Font = os.font("table")
		draw_string(type, Vector2(6, 4 + type.get_ascent(os.fs(15))), page._cell_words(day), HORIZONTAL_ALIGNMENT_LEFT, -1, os.fs(15), os.look["select_text"] if on else os.TEXT)
		var x := 6.0
		for row: Dictionary in page.on_day(day).slice(0, 5):
			draw_rect(Rect2(x, size.y - 12.0, 7, 7), INKS[row["kind"]])
			draw_rect(Rect2(x, size.y - 12.0, 7, 7), os.DARK, false, 1.0)
			x += 10.0


func setup(os, _id: String) -> void:
	_os = os
	add_theme_constant_override(&"separation", 8)
	_own = os.store.read_list("calendar")
	_day = GameState.day
	_first = first_of(_day)
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.columns = ACROSS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.size_flags_stretch_ratio = 1.9
	_grid.add_theme_constant_override(&"h_separation", 0)
	_grid.add_theme_constant_override(&"v_separation", 0)
	add_child(_grid)
	for i: int in DAYS:
		var c := Cell.new()
		c.page = self
		c.name = "Cell%d" % i
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
		c.custom_minimum_size = Vector2(44, 44)
		for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			c.add_theme_stylebox_override(part, StyleBoxEmpty.new())
		c.pressed.connect(func() -> void: _pick(c.day))
		_grid.add_child(c)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(side)
	_head = os.bold("", 17, os.TEXT)
	_head.name = "Head"
	side.add_child(_head)
	var paper := PanelContainer.new()
	paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper.add_theme_stylebox_override(&"panel", os.bevel(os.CONTENT, true))
	side.add_child(paper)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	paper.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override(&"separation", 6)
	scroll.add_child(_list)
	os.ask.call_deferred("dates")


func fill_toolbar(box: HBoxContainer) -> void:
	for row: Array in [["Today", func() -> void: _turn_to(GameState.day)], ["Back", func() -> void: _turn_to(maxi(_first - DAYS, 1))],
			["Forward", func() -> void: _turn_to(_first + DAYS)], ["New", _new], ["Delete", _delete]]:
		var b: Button = _os.tool_button("", row[0], row[1])
		b.name = row[0]
		box.add_child(b)
		if row[0] == "Delete":
			_delete_tool = b
	_fill()


func refresh(_state: Dictionary) -> void:
	pass


func status_text() -> String:
	return _cdate().today("Today is day %d" % GameState.day)


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))


## A cell's own words: its day number, or while the city's date is on how far from today ("Today", "+3", "-2").
func _cell_words(day: int) -> String:
	if not bool(_cdate().on()):
		return str(day)
	return "Today" if day == GameState.day else "%+d" % (day - GameState.day)


func data_seen(data: Dictionary) -> void:
	if String(data.get("kind", "")) != "dates" or not data.get("rows") is Array:
		return
	_city = (data["rows"] as Array).filter(func(row: Variant) -> bool: return row is Dictionary and INKS.has(str(row.get("kind"))))
	_fill()


## The first day of the sheet a day is on. Pure.
static func first_of(day: int) -> int:
	return day - posmod(day - 1, DAYS)


## Does something of the player's own fall on this day? Pure.
static func falls(row: Dictionary, day: int) -> bool:
	var first := int(row.get("day", 0))
	var every := int(row.get("repeat", 0))
	return day == first or (every > 0 and day > first and (day - first) % every == 0)


## [{kind, title}] of a day, the city's first.
func on_day(day: int) -> Array:
	var out: Array = _city.filter(func(row: Dictionary) -> bool: return int(row.get("day", 0)) == day).map(
		func(row: Dictionary) -> Dictionary: return {"kind": str(row["kind"]), "title": str(row.get("title", ""))})
	for row: Dictionary in _own:
		if falls(row, day):
			var hour := int(row.get("hour", -1))
			out.append({"kind": "own", "title": ("%02d:00  " % hour if hour >= 0 else "") + str(row.get("title", "")), "row": row})
	return out


func _turn_to(day: int) -> void:
	_first = first_of(day)
	_pick(day)


func _pick(day: int) -> void:
	_day = day
	_fill()


func _fill() -> void:
	if _delete_tool == null:
		return
	for i: int in DAYS:
		var c := _grid.get_child(i) as Cell
		c.day = _first + i
		c.queue_redraw()
	_head.text = _cdate().due(_day, "Day %d" % _day) + (", today" if _day == GameState.day else "")
	for old: Node in _list.get_children():
		_list.remove_child(old)
		old.queue_free()
	var rows := on_day(_day)
	for row: Dictionary in rows:
		var l: Label = _os.label(String(row["title"]), 15, (INKS[row["kind"]] as Color).darkened(0.25))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_list.add_child(l)
	if rows.is_empty():
		_list.add_child(_os.label("Nothing on this day", 15, _os.TEXT_OFF))
	_delete_tool.disabled = not rows.any(func(row: Dictionary) -> bool: return row["kind"] == "own")


func _new() -> void:
	if _own.size() >= 200:
		_os.message("error", "Calendar", "The calendar is full. Delete something.")
		return
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 6)
	body.add_child(_os.label("What is on %s?" % _cdate().due(_day, "day %d" % _day), 15, _os.TEXT))
	var f: LineEdit = _os.field("", Callable(), 260)
	f.name = "Title"
	f.max_length = 30
	body.add_child(f)
	var picks := ["-1", "0"]
	var hours: Array = [["-1", "All day"]] + range(24).map(func(h: int) -> Array: return [str(h), "%02d:00" % h])
	body.add_child(_os.drop(hours, "-1", func(id: String) -> void: picks[0] = id, 150))
	body.add_child(_os.drop([["0", "Once"], ["1", "Every day"], ["7", "Every 7 days"], ["28", "Every 28 days"]], "0", func(id: String) -> void: picks[1] = id, 150))
	_os.dialog(self, {"title": "New Entry", "body": body, "wide": 320, "right": true, "buttons": [["OK", func() -> void:
		if f.text.strip_edges() != "":
			_own.append({"day": _day, "hour": int(picks[0]), "title": f.text.strip_edges(), "repeat": int(picks[1])})
			_keep()], ["Cancel", Callable()]]})


func _delete() -> void:
	var mine: Array = on_day(_day).filter(func(row: Dictionary) -> bool: return row["kind"] == "own")
	if mine.is_empty():
		return
	_os.dialog(self, {"title": "Delete", "kind": "ask", "text": "Which one?" if mine.size() > 1 else "Delete '%s'?" % str(mine[0]["row"]["title"]),
		"buttons": mine.slice(0, 3).map(func(row: Dictionary) -> Array:
			return [str(row["row"]["title"]).left(14) if mine.size() > 1 else "Yes", func() -> void:
				_own.erase(row["row"])
				_keep()]) + [["Cancel", Callable()]]})


func _keep() -> void:
	_os.store.keep_list("calendar", _own)
	_fill()


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
		return [_os.word("new", _new), {"sep": true}, _os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]}]
