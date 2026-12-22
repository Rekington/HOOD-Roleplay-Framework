extends Control
## HOOD 2000: the icons on the desktop. A grid of 80 by 76 filled from the top down and then to the right: picking by the
## mouse, the rubber band and the keys, dragging to another cell, renaming, taking a shortcut away and back, arranging, and
## the menus of the right button. Places and names are kept on the player's own PC (os_store.gd). MIT License, Copyright
## (c) 2026 Rekington. Style sheet 5.6 and 12.
##
## The player's own files and folders come with FileFinder (wave 3): items() says what there is, _drop_on() what happens
## when something is let go over an icon.

const ORIGIN := Vector2(8, 8)
const PICTURE := 32
const MOST_OPEN := 4           # how many Enter opens at once
const PULL := 4.0              # pixels before a press is a drag
const NAME_MAX := 24
const MOST_AT_START := 3

var picked: Array = []         # ids
var focused := ""              # the one the keys are on
var _anchor := ""
var _os
var _items: Array = []         # [{id, title, icon, opens, args, kind, cell: Vector2i}], in the grid's order
var _icons := {}               # id -> Icon
var _drag := {}                # {id, at, on, late}: the left button is down on an icon
var _ghost: Control
var _band: Band
var _band_from := Vector2.INF
var _before: Array = []        # what was picked before the band
var _field: LineEdit           # the name that is being typed
var _naming := ""


## The dotted band.
class Band extends Control:
	func _draw() -> void:
		for x: int in range(0, int(size.x), 2):
			draw_rect(Rect2(x, 0, 1, 1), Color.WHITE)
			draw_rect(Rect2(x, size.y - 1.0, 1, 1), Color.WHITE)
		for y: int in range(0, int(size.y), 2):
			draw_rect(Rect2(0, y, 1, 1), Color.WHITE)
			draw_rect(Rect2(size.x - 1.0, y, 1, 1), Color.WHITE)


## One icon: its picture and its words.
class Icon extends Button:
	var os
	var item := {}
	var lit := false

	func _draw() -> void:
		var id := String(item["icon"])
		var at := Vector2(os.m("cell_icon"), 4)
		draw_texture(os.icon_picked(id, PICTURE) if lit else os.icon(id, PICTURE), at)
		var words := TextParagraph.new()
		words.width = os.m("label_w")
		words.alignment = HORIZONTAL_ALIGNMENT_CENTER
		words.break_flags = TextServer.BREAK_WORD_BOUND | TextServer.BREAK_MANDATORY
		words.max_lines_visible = 4 if lit else 2
		words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		words.add_string(String(item["title"]), os.font("main"), os.fs(15))
		var high: float = os.m("label_line")
		var count := mini(words.get_line_count(), words.max_lines_visible)
		var widest := 0.0
		for i: int in count:
			widest = maxf(widest, minf(words.get_line_width(i), words.width))
		var left := floorf((size.x - words.width) * 0.5)
		if lit:
			var box := Rect2(floorf((size.x - widest) * 0.5) - 3.0, 39, ceilf(widest) + 6.0, high * count + 2.0)
			draw_rect(box, os.look["select"])
			if has_focus() and os.hands.keys_used:
				_dots(box, os.LIGHT if os.look["select"] != Color("ffff00") else os.TEXT)
		for i: int in count:
			var x := left + floorf((words.width - minf(words.get_line_width(i), words.width)) * 0.5)
			var y := 40.0 + high * i + floorf((high - words.get_line_size(i).y) * 0.5)
			if not lit:
				words.draw_line(get_canvas_item(), Vector2(x + 1.0, y + 1.0), i, os.LABEL_SHADOW)
			words.draw_line(get_canvas_item(), Vector2(x, y), i, os.look["select_text"] if lit else os.LIGHT)

	func _dots(box: Rect2, ink: Color) -> void:
		for x: int in range(0, int(box.size.x), 2):
			draw_rect(Rect2(box.position + Vector2(x, 0), Vector2.ONE), ink)
			draw_rect(Rect2(box.position + Vector2(x, box.size.y - 1.0), Vector2.ONE), ink)
		for y: int in range(0, int(box.size.y), 2):
			draw_rect(Rect2(box.position + Vector2(0, y), Vector2.ONE), ink)
			draw_rect(Rect2(box.position + Vector2(box.size.x - 1.0, y), Vector2.ONE), ink)


func setup(os) -> void:
	_os = os
	size = os.work_area().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_meta(PadNav.SKIP_META, true)
	gui_input.connect(_on_bare)
	os.context(self, func(_at: Vector2) -> Array:
		pick("")
		return menu_empty())
	set_meta(os.FOLDER_META, "desktop")
	os.files.changed.connect(func() -> void:
		if is_inside_tree():
			fill())
	fill()


## What lies on the desktop: the system's own icons whose program is there, then a shortcut to every program of this
## machine. The player's own things come after them.
func items() -> Array:
	var out: Array = []
	for row: Dictionary in _os.registry.DESKTOP:
		if _os.can_open(String(row["opens"])):
			out.append({"id": row["id"], "title": row["title"], "icon": _os.files.get_node("bin")["icon"] if row["id"] == "recycle" else row["id"], "opens": row["opens"],
				"args": row.get("args", {}), "kind": "system"})
	var gone: Array = _os.store.machine["gone"]
	var names: Dictionary = _os.store.machine["names"]
	for id: String in _os.programs_on():
		var row: Dictionary = _os.registry.row(id)
		if gone.has(id) or bool(row["no_shortcut"]):
			continue
		out.append({"id": id, "title": String(names.get(id, row["title"])).left(NAME_MAX), "icon": String(row["icon"]) + "+arrow", "opens": id, "args": {}, "kind": "shortcut"})
	for id: String in _os.files.list("desktop"):
		var node: Dictionary = _os.files.get_node(id)
		out.append({"id": id, "title": node["name"], "icon": node["icon"], "opens": "", "args": {}, "kind": "file"})
	return out


func _grid() -> Vector2i:
	return Vector2i(int(_os.m("cols")), int(_os.m("rows")))


## Where everything goes: in the cell it was left in, else in the first free one. `close_up`: the gaps close too. Pure.
static func cells_for(ids: Array, kept: Dictionary, grid: Vector2i, close_up: bool) -> Dictionary:
	var out := {}
	var taken := {}
	for id: String in ids:
		var at: Variant = kept.get(id)
		if not at is Array or (at as Array).size() != 2 or not (at[0] is float or at[0] is int) or not (at[1] is float or at[1] is int):
			continue
		var cell := Vector2i(int(at[0]), int(at[1]))
		if Rect2i(Vector2i.ZERO, grid).has_point(cell) and not taken.has(cell):
			taken[cell] = true
			out[id] = cell
	for id: String in ids:
		if not out.has(id):
			var free := nearest_free(Vector2i.ZERO, taken, grid, true)
			if free.x < 0:
				break   # the desktop is full
			taken[free] = true
			out[id] = free
	if close_up:
		var order := out.keys()
		order.sort_custom(func(a: String, b: String) -> bool: return out[a].x * 100 + out[a].y < out[b].x * 100 + out[b].y)
		for i: int in order.size():
			out[order[i]] = Vector2i(i / grid.y, i % grid.y)
	return out


## The free cell closest to `to`, or with `in_order` the first one as the grid is filled. (-1, -1) for none. Pure.
static func nearest_free(to: Vector2i, taken: Dictionary, grid: Vector2i, in_order := false) -> Vector2i:
	var best := Vector2i(-1, -1)
	var least := 1000000
	for x: int in grid.x:
		for y: int in grid.y:
			var cell := Vector2i(x, y)
			if taken.has(cell):
				continue
			if in_order:
				return cell
			var far := (cell - to).length_squared()
			if far < least:
				least = far
				best = cell
	return best


func fill() -> void:
	end_drag()
	_end_band(false)
	_stop_naming()
	var all := items()
	var cells := cells_for(all.map(func(i: Dictionary) -> String: return String(i["id"])), _os.store.machine["cells"], _grid(),
		bool(_os.store.machine["auto"]))
	_items = all.filter(func(i: Dictionary) -> bool: return cells.has(i["id"]))
	for item: Dictionary in _items:
		item["cell"] = cells[item["id"]]
	_items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["cell"].x * 100 + a["cell"].y < b["cell"].x * 100 + b["cell"].y)
	var had := has_keys()
	for id: String in _icons:
		remove_child(_icons[id])
		(_icons[id] as Node).queue_free()
	_icons = {}
	var cell := Vector2(_os.m("cell_w"), _os.m("cell_h"))
	for i: int in _items.size():
		var item: Dictionary = _items[i]
		var b := Icon.new()
		b.os = _os
		b.item = item
		b.name = "Shortcut_" + String(item["id"])
		b.size = cell
		b.position = ORIGIN + cell * Vector2(item["cell"])
		b.focus_mode = Control.FOCUS_ALL
		b.button_mask = 0   # the mouse picks and double clicks (below); Enter and the controller press it
		b.set_meta(_os.FOCUS_META, "none")
		for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
			b.add_theme_stylebox_override(part, StyleBoxEmpty.new())
		_os.tip(b, String(item["title"]))
		var id := String(item["id"])
		b.gui_input.connect(_on_icon.bind(id))
		b.pressed.connect(open.bind(id))
		b.focus_entered.connect(_on_keys.bind(id))
		b.focus_exited.connect(b.queue_redraw)
		_os.context(b, func(_at: Vector2) -> Array:
			if not picked.has(id):
				pick(id)
			return menu_icon(id))
		add_child(b)
		_icons[id] = b
	picked = picked.filter(func(id: String) -> bool: return _icons.has(id))
	if not _icons.has(focused):
		focused = ""
	_paint()
	if had:
		take_keys()


func _on_icon(event: InputEvent, id: String) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		_pull(motion)
		return
	var button := event as InputEventMouseButton
	if button == null or button.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if not button.pressed:
		_let_go(button.global_position)
		return
	_stop_naming(true)
	if Pad.nav_active():   # the controller opens at once
		pick(id)
		open(id)
		return
	if button.ctrl_pressed:
		toggle(id)
	elif button.shift_pressed:
		pick_to(id)
	else:
		if _os.twice("icon_" + id, button.global_position):
			pick(id)
			open(id)
			return
		if picked.has(id):   # one of several: they may all be dragged, so the others are let go only on release
			_drag["late"] = true
			focused = id
		else:
			pick(id)
	if picked.has(id):
		_drag.merge({"id": id, "at": button.global_position, "on": false, "late": false})
	_os.focus(_icons[id])


# ------------------------------------------------------------------ dragging

func _pull(motion: InputEventMouseMotion) -> void:
	if _drag.is_empty():
		return
	if motion.button_mask & MOUSE_BUTTON_MASK_LEFT == 0:   # let go where we could not hear it
		end_drag()
		return
	if not bool(_drag["on"]):
		if motion.global_position.distance_to(_drag["at"]) < PULL:
			return
		_drag["on"] = true
		_os.hide_tip()
		_make_ghost()
	_ghost.position = (motion.global_position - (_drag["at"] as Vector2)).floor()


## A half see through copy of every picked icon.
func _make_ghost() -> void:
	_ghost = Control.new()
	_ghost.name = "Ghost"
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.modulate.a = 0.5
	for id: String in picked:
		var b: Icon = _icons[id]
		_ghost.add_child(_os.picture(String(b.item["icon"]), PICTURE, b.position + Vector2(_os.m("cell_icon"), 4)))
	add_child(_ghost)


func _let_go(at: Vector2) -> void:
	var was := _drag
	end_drag()
	if was.is_empty():
		return
	if not bool(was["on"]):
		if bool(was["late"]):
			pick(String(was["id"]))
		return
	var on: Control = _os.hands.control_at(_os.root, at)
	var into: Control = on
	while into != null and not into.has_meta(_os.FOLDER_META):
		into = into.get_parent() as Control
	var files := _picked_files()
	if into != null and not files.is_empty() and not ["desktop", "bin"].has(String(into.get_meta(_os.FOLDER_META))) and not picked.has(String(into.get_meta(_os.FOLDER_META))):
		_os.drop_files(files, at)
		return
	if on != null and (on == self or is_ancestor_of(on)):
		_drop(String(was["id"]), at, at - (was["at"] as Vector2))


func end_drag() -> void:
	_drag = {}
	if _ghost != null:
		_ghost.visible = false
		_ghost.queue_free()
		_ghost = null


func _picked_files() -> Array:
	return picked.filter(func(id: String) -> bool: return String(_item(id).get("kind", "")) == "file")


## Lets the picked icons go: over the Recycle Bin they are taken away, else each goes to the free cell nearest to where it is.
func _drop(_id: String, at: Vector2, by: Vector2) -> void:
	for other: String in _icons:
		if other == "recycle" and not picked.has(other) and (_icons[other] as Control).get_global_rect().has_point(at):
			delete_picked()
			return
	var size_of := Vector2(_os.m("cell_w"), _os.m("cell_h"))
	var grid := _grid()
	var cells := {}
	var taken := {}
	for item: Dictionary in _items:
		if not picked.has(item["id"]):
			cells[item["id"]] = item["cell"]
			taken[item["cell"]] = true
	if bool(_os.store.machine["auto"]):   # they take that place in the row, the rest close up
		var to := _cell_at(at, size_of, grid)
		var order: Array = _items.filter(func(i: Dictionary) -> bool: return not picked.has(i["id"])).map(
			func(i: Dictionary) -> String: return String(i["id"]))
		var moved: Array = _items.filter(func(i: Dictionary) -> bool: return picked.has(i["id"])).map(
			func(i: Dictionary) -> String: return String(i["id"]))
		order = order.slice(0, to.x * grid.y + to.y) + moved + order.slice(to.x * grid.y + to.y)
		_keep_order(order)
		return
	for item: Dictionary in _items:
		if picked.has(item["id"]):
			var middle: Vector2 = ORIGIN + size_of * (Vector2(item["cell"]) + Vector2(0.5, 0.5)) + by
			var cell := nearest_free(_cell_at(middle, size_of, grid), taken, grid)
			cells[item["id"]] = cell
			taken[cell] = true
	_keep(cells)


func _cell_at(at: Vector2, size_of: Vector2, grid: Vector2i) -> Vector2i:
	return Vector2i(((at - ORIGIN) / size_of).floor()).clamp(Vector2i.ZERO, grid - Vector2i.ONE)


func _keep_order(order: Array) -> void:
	var cells := {}
	for i: int in order.size():
		cells[order[i]] = Vector2i(i / _grid().y, i % _grid().y)
	_keep(cells)


## Remembers the places. Those of icons that are not here now stay remembered.
func _keep(cells: Dictionary) -> void:
	var kept: Dictionary = (_os.store.machine["cells"] as Dictionary).duplicate()
	for id: String in cells:
		kept[id] = [cells[id].x, cells[id].y]
	_os.store.put("cells", kept)
	fill()


# ------------------------------------------------------------------ the bare desktop and its rubber band

func _on_bare(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		if _band_from != Vector2.INF:
			_stretch(motion)
		return
	var button := event as InputEventMouseButton
	if button == null or button.button_index != MOUSE_BUTTON_LEFT:
		return
	if not button.pressed:
		_end_band(false)
		return
	_stop_naming(true)
	_before = picked.duplicate() if button.ctrl_pressed else []
	if not button.ctrl_pressed:
		pick("")
	_band_from = button.position
	if not has_keys() and _os.front() == null:
		take_keys()


func _stretch(motion: InputEventMouseMotion) -> void:
	if motion.button_mask & MOUSE_BUTTON_MASK_LEFT == 0:
		_end_band(false)
		return
	var to := motion.position.clamp(Vector2.ZERO, size)
	if _band == null:
		if to.distance_to(_band_from) < PULL:
			return
		_band = Band.new()
		_band.name = "Band"
		_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_band)
	var box := Rect2(_band_from, to - _band_from).abs()
	_band.position = box.position.floor()
	_band.size = box.size.floor().max(Vector2.ONE)
	_band.queue_redraw()
	picked = _before.duplicate()
	for item: Dictionary in _items:
		var b: Control = _icons[item["id"]]
		if not picked.has(item["id"]) and box.intersects(Rect2(b.position + Vector2(4, 4), b.size - Vector2(8, 16))):
			picked.append(item["id"])
	_paint()
	move_child(_band, -1)


func _end_band(undo: bool) -> void:
	_band_from = Vector2.INF
	if _band != null:
		_band.visible = false
		_band.queue_free()
		_band = null
		if undo:
			picked = _before.duplicate()
			_paint()


# ------------------------------------------------------------------ names, taking away, putting back

func _item(id: String) -> Dictionary:
	for item: Dictionary in _items:
		if String(item["id"]) == id:
			return item
	return {}


## The name turns into a field: Enter or a press elsewhere keeps it, Esc does not.
func rename(id: String) -> void:
	var item := _item(id)
	if not ["shortcut", "file"].has(String(item.get("kind", ""))):
		return
	_stop_naming()
	_naming = id
	_field = _os.field(String(item["title"]), func(_text: String) -> void: _stop_naming(true), 76)
	_field.name = "NameField"
	_field.max_length = NAME_MAX
	_field.size = Vector2(_os.m("label_w"), _os.m("field"))
	_field.custom_minimum_size.x = _os.m("label_w")
	_field.position = (_icons[id] as Control).position + Vector2(2, 38)
	add_child(_field)
	_os.focus(_field)
	_field.select_all()
	_field.focus_exited.connect(func() -> void: _stop_naming(true))


func _stop_naming(keep := false) -> void:
	if _field == null:
		return
	var id := _naming
	var text := _field.text.strip_edges()
	var old := _field
	_field = null
	_naming = ""
	old.name = "Named"
	old.visible = false
	old.queue_free()
	if keep and text != String(_item(id).get("title", "")):
		var why := name_why(text, _items.filter(func(i: Dictionary) -> bool: return i["id"] != id).map(
			func(i: Dictionary) -> String: return String(i["title"])))
		if why != "":
			_os.message.call_deferred("error", "Rename", why)
		elif _os.files.nodes.has(id):
			_os.files.rename.call_deferred(id, text)
		else:
			var names: Dictionary = (_os.store.machine["names"] as Dictionary).duplicate()
			names[id] = text
			_os.store.put("names", names)
			fill.call_deferred()
	if _icons.has(id) and _os.front() == null:
		_os.focus.call_deferred(_icons[id])


## Why this can't be a name, "" when it can. Pure.
## A title as a name that may be used: without what it cannot have. Pure.
static func plain_name(text: String) -> String:
	var out := RegEx.create_from_string("[^A-Za-z0-9 _-]").sub(text, "", true).strip_edges().left(24)
	return out if out != "" else "Copy"


static func name_why(text: String, others: Array) -> String:
	var allowed := RegEx.create_from_string("^[A-Za-z0-9 _-]{1,24}$")
	if allowed.search(text) == null:
		return "A name can only use letters, digits, spaces, _ and -."
	for other: String in others:
		if other.nocasecmp_to(text) == 0:
			return "There is already an item named '%s' here." % text
	return ""


## A shortcut goes, its program stays: New > Shortcut brings it back.
func delete_picked() -> void:
	var files := _picked_files()
	if not files.is_empty():
		_os.message("ask", "Delete", "Send %s to the Recycle Bin?" % ("'%s'" % _item(files[0])["title"] if files.size() == 1 else "these %d items" % files.size()),
			[["Yes", func() -> void:
				for id: String in files:
					_os.files.remove(id)], ["No", Callable()]])
		return
	var ids := picked.filter(func(id: String) -> bool: return String(_item(id).get("kind", "")) == "shortcut")
	if ids.is_empty():
		if not picked.is_empty():
			_os.message("error", "Delete", "This item cannot be deleted.")
		return
	var what := "the shortcut '%s'? The program stays." % _item(ids[0])["title"] if ids.size() == 1 \
		else "these %d shortcuts? The programs stay." % ids.size()
	_os.message("ask", "Delete", "Remove " + what, [["Yes", func() -> void:
		_os.store.put("gone", (_os.store.machine["gone"] as Array) + ids)
		pick("")
		fill()], ["No", Callable()]])


func put_back(id: String) -> void:
	_os.store.put("gone", (_os.store.machine["gone"] as Array).filter(func(one: Variant) -> bool: return String(one) != id))
	fill()
	if _icons.has(id):
		pick(id)
		_os.focus(_icons[id])
	else:
		_os.message("warn", "Desktop", "The desktop is full. Take something away first.")


## by: "name" or "type". The desktop's own icons stay first.
func arrange(by: String) -> void:
	var rows := _items.duplicate()
	var mark := func(i: Dictionary) -> String:
		if i["kind"] == "system":
			return "0%02d" % _os.registry.DESKTOP.find_custom(func(r: Dictionary) -> bool: return r["id"] == i["id"])
		return "1" + (("z" if i["kind"] == "file" else String(_os.registry.row(i["opens"])["path"])) if by == "type" else "") + " " + String(i["title"])
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return mark.call(a).naturalnocasecmp_to(mark.call(b)) < 0)
	_keep_order(rows.map(func(i: Dictionary) -> String: return String(i["id"])))


func line_up() -> void:
	_keep_order(_items.map(func(i: Dictionary) -> String: return String(i["id"])))


func _about(id: String) -> void:
	var item := _item(id)
	if item["kind"] == "file":
		_os.about_file(id)
		return
	var row: Dictionary = _os.registry.row(String(item["opens"]))
	var kind := "Part of the desktop" if item["kind"] == "system" else "Shortcut"
	_os.message("info", String(item["title"]), "%s.\nOpens: %s" % [kind, row["title"]])


## The programs that open by themselves at the log on.
func _at_start(id: String) -> void:
	var list: Array = (_os.store.machine["start"] as Array).duplicate()
	if list.has(id):
		list.erase(id)
	elif list.size() >= MOST_AT_START:
		_os.message("warn", "Startup", "At most %d programs can open at the log on." % MOST_AT_START)
		return
	else:
		list.append(id)
	_os.store.put("start", list)


# ------------------------------------------------------------------ picking

func _paint() -> void:
	for id: String in _icons:
		var b: Icon = _icons[id]
		if _os.files.is_folder(id):
			b.set_meta(_os.FOLDER_META, id)
		elif id == "recycle":
			b.set_meta(_os.FOLDER_META, "bin")
		var on := picked.has(id)
		b.lit = on
		if on:
			move_child(b, -1)   # its longer name lies over the icon below
		b.queue_redraw()


## This one only; "" for none.
func pick(id: String) -> void:
	picked = [id] if id != "" else []
	_anchor = id if id != "" else _anchor
	focused = id if id != "" else focused
	_paint()


func toggle(id: String) -> void:
	if picked.has(id):
		picked.erase(id)
	else:
		picked.append(id)
	_anchor = id
	focused = id
	_paint()


## All from the last one picked to this one, as the grid is filled.
func pick_to(id: String) -> void:
	var ids := _items.map(func(i: Dictionary) -> String: return String(i["id"]))
	var a := maxi(ids.find(_anchor), 0)
	var b := ids.find(id)
	picked = ids.slice(mini(a, b), maxi(a, b) + 1)
	focused = id
	_paint()


func toggle_focused() -> void:
	if focused != "":
		toggle(focused)


## The controller's X on an icon. False when it is on something else.
func toggle_at(on: Control) -> bool:
	for id: String in _icons:
		if _icons[id] == on:
			toggle(id)
			return true
	return false


## The keys or the controller came to an icon: it is picked, as the arrows do.
func _on_keys(id: String) -> void:
	if focused != id:
		pick(id)
	elif _icons.has(id):
		(_icons[id] as Icon).queue_redraw()


func open(id: String) -> void:
	for item: Dictionary in _items:
		if String(item["id"]) == id:
			if item["kind"] == "file":
				_os.open_file(id)
			else:
				_os.open_program(String(item["opens"]), item["args"])
			return


func open_picked() -> void:
	for id: String in picked.duplicate().slice(0, MOST_OPEN):
		open(id)


# ------------------------------------------------------------------ the keys

func has_keys() -> bool:
	var has: Control = _os.has_keys() if _os.live else null
	return has != null and is_ancestor_of(has)


## Where the Tab key stops on the desktop: one icon.
func stop() -> Control:
	if _icons.has(focused):
		return _icons[focused]
	return _icons[String(_items[0]["id"])] if not _items.is_empty() else null


func take_keys() -> void:
	var to := stop()
	if to != null:
		_os.focus(to)
	elif _os.has_keys() != null:
		_os.view.gui_release_focus()


func menu_at() -> Vector2:
	var on := _icons.get(focused) as Control
	if on == null or not picked.has(focused):
		return ORIGIN + Vector2(80, 8)
	return on.global_position + Vector2(_os.m("cell_icon") - 8.0, _os.m("cell_h") - 4.0)


func key(event: InputEventKey) -> bool:
	var way: Vector2i = {KEY_LEFT: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT, KEY_UP: Vector2i.UP, KEY_DOWN: Vector2i.DOWN}.get(
		event.keycode, Vector2i.ZERO)
	if event.keycode == KEY_F2 and focused != "":
		rename(focused)
		return true
	if event.ctrl_pressed and not event.echo and event.keycode in [KEY_X, KEY_C, KEY_V]:
		if event.keycode == KEY_V:
			_paste()
		else:
			_clip(event.keycode == KEY_X)
		return true
	if event.keycode == KEY_DELETE and not event.echo:
		delete_picked()
		return true
	if way != Vector2i.ZERO:
		var to := beside(_items, focused, way)
		if to != "":
			_go(to, event)
		return true
	match event.keycode:
		KEY_HOME, KEY_END:
			if not _items.is_empty():
				_go(String(_items[0 if event.keycode == KEY_HOME else -1]["id"]), event)
			return true
		KEY_ENTER, KEY_KP_ENTER:
			if not event.echo:
				open_picked()
			return true
		KEY_SPACE:
			if event.ctrl_pressed:
				return false
			toggle_focused()
			return true
		KEY_F5:
			fill()
			return true
		KEY_A:
			if event.ctrl_pressed:
				picked = _icons.keys()
				_paint()
				return true
	if event.unicode > 32 and not event.ctrl_pressed and not event.alt_pressed:
		return _jump(String.chr(event.unicode).to_lower(), event)
	return false


func _go(id: String, event: InputEventKey) -> void:
	focused = id
	if event.shift_pressed:
		pick_to(id)
	elif not event.ctrl_pressed:
		pick(id)
	_os.focus(_icons[id])
	_paint()


func _jump(letter: String, event: InputEventKey) -> bool:
	var ids := _items.map(func(i: Dictionary) -> String: return String(i["id"]))
	for i: int in _items.size():
		var item: Dictionary = _items[posmod(ids.find(focused) + 1 + i, _items.size())]
		if String(item["title"]).to_lower().begins_with(letter):
			_go(String(item["id"]), event)
			return true
	return false


## The next icon that way: in the same row or column when there is one, else the nearest. "" at the edge. Pure.
static func beside(items_in: Array, from: String, way: Vector2i) -> String:
	var here := Vector2i(-1, -1)
	for item: Dictionary in items_in:
		if String(item["id"]) == from:
			here = item["cell"]
	if here.x < 0:
		return String(items_in[0]["id"]) if not items_in.is_empty() else ""
	var best := ""
	var least := 1000000
	for item: Dictionary in items_in:
		var by: Vector2i = Vector2i(item["cell"]) - here
		var along := by.x * way.x + by.y * way.y
		var off := absi(by.x * way.y) + absi(by.y * way.x)
		if along > 0 and off * 100 + along < least:
			least = off * 100 + along
			best = String(item["id"])
	return best


## Is something going on here that Esc ends before anything else?
func busy() -> bool:
	return bool(_drag.get("on", false)) or _band != null or _field != null


## Esc on the desktop: ends a name, a drag or the band. False when there is nothing to end.
func back() -> bool:
	if not busy():
		return false
	if _field != null:
		_stop_naming()
	elif _band != null:
		_end_band(true)
	else:
		end_drag()
	return true


# ------------------------------------------------------------------ the menus of the right button

func _clip(cut: bool) -> void:
	if not _picked_files().is_empty():
		_os.files.clip = {"ids": _picked_files(), "cut": cut}


func _paste() -> void:
	_made(["", _os.files.paste("desktop")])


func _new_file(kind: String) -> void:
	_made(_os.files.make(kind, _os.files.free_name("New Folder" if kind == "folder" else "New Note", "desktop"), "desktop"))


## Something new lies here: its name can be typed at once.
func _made(got: Array) -> void:
	if got[1] != "":
		_os.message("error", "Desktop", got[1])
	elif _icons.has(got[0]):
		pick(got[0])
		rename(got[0])


func menu_empty() -> Array:
	var gone: Array = _os.programs_on().filter(func(id: String) -> bool:
		return (_os.store.machine["gone"] as Array).has(id)).map(func(id: String) -> Dictionary:
			var row: Dictionary = _os.registry.row(id)
			return {"id": "back_" + id, "text": row["title"], "icon": row["icon"], "do": put_back.bind(id)})
	var auto := bool(_os.store.machine["auto"])
	var shortcut: Dictionary = {"id": "new_shortcut", "text": "Shortcut", "sub": gone} if not gone.is_empty() \
		else {"id": "new_shortcut", "text": "Shortcut", "enabled": false}
	return [{"id": "arrange", "text": "Arrange Icons", "sub": [_os.word("by_name", arrange.bind("name")),
			_os.word("by_type", arrange.bind("type")), {"sep": true}, _os.word("auto_arrange", func() -> void:
				_os.store.put("auto", not auto)
				line_up(), {"check": auto})]},
		_os.word("line_up", line_up), _os.word("refresh", fill), {"sep": true},
		_os.word("paste", _paste, {"enabled": not _os.files.clip.is_empty()}), {"sep": true},
		{"id": "new", "text": "New", "sub": [{"id": "new_folder", "text": "Folder", "icon": "folder", "do": _new_file.bind("folder")},
			{"id": "new_note", "text": "Note", "icon": "note", "do": _new_file.bind("note")}, shortcut]}, {"sep": true},
		_os.word("properties", _os.bar.properties)]


func menu_icon(id: String) -> Array:
	if id == "recycle":
		return [_os.word("context_open", open.bind(id), {"bold": true}), {"sep": true},
			_os.word("empty_bin", _os.ask_empty_bin, {"enabled": not _os.files.list("bin").is_empty()})]
	var file: bool = String(_item(id).get("kind", "")) == "file"
	var own: bool = file or String(_item(id).get("kind", "")) == "shortcut"
	var out: Array = [_os.word("context_open", open_picked if picked.size() > 1 else open.bind(id), {"bold": true}), {"sep": true}] + ([_os.word("cut", _clip.bind(true)), _os.word("copy", _clip.bind(false)), {"sep": true}] if file else []) + [
		_os.word("delete", delete_picked, {"enabled": own}), _os.word("rename", rename.bind(id), {"enabled": own, "keys": "F2"})]
	if own and not file:
		out.append_array([{"sep": true}, _os.word("at_start", _at_start.bind(id), {"check": (_os.store.machine["start"] as Array).has(id)})])
	return out + [{"sep": true}, _os.word("properties", _about.bind(id))]
