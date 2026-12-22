extends Control
## HOOD 2000: the taskbar: STARTUP, the quick launch buttons, one button for every window, and the tray (os_tray.gd). MIT
## License, Copyright (c) 2026 Rekington. Style sheet 5.2 and 13.5.

const MOST := 8                # more windows than this and the oldest share one button
const GAP := 3.0
const FLASHES := 6             # on and off, three times
const FLASH := 0.25

var start: Button
var tray                       # os_tray.gd
var _os
var _tasks: Control
var _buttons := {}             # window id -> Button
var _group: Button             # the oldest windows together
var _shown := {}               # window id -> what its button last showed
var _flashing := {}            # window id -> flashes left
var _wait := 0.0
var _tree                      # os_start.gd: kept, the open menu calls it for its folders


func setup(os) -> void:
	_os = os
	var high: float = os.m("bar")
	position = Vector2(0, os.work_area().size.y)
	size = Vector2(os.SCREEN.x, high)
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_meta(PadNav.SKIP_META, true)
	_make_start()
	_make_quick()
	_tasks = Control.new()
	_tasks.name = "Tasks"
	_tasks.position = Vector2(os.m("tasks_x"), 4)
	_tasks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tasks)
	tray = (load((get_script() as Script).resource_path.get_base_dir().path_join("os_tray.gd")) as GDScript).new()
	tray.name = "Field"
	add_child(tray)
	tray.setup(os)
	make_room()
	os.context(self, func(_at: Vector2) -> Array: return menu())
	if not os.files.changed.is_connected(os.clean_recent):   # the shell and its files outlive this bar
		os.files.changed.connect(os.clean_recent)


## The windows' buttons get what the tray leaves them.
func make_room() -> void:
	_tasks.size = Vector2(tray.position.x - 4.0 - _tasks.position.x, _os.m("start_h"))
	fill()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), _os.PANEL)
	draw_rect(Rect2(0, 1, size.x, 1), _os.LIGHT)
	var high: float = _os.m("start_h")
	for x: int in 2:   # the grip
		for y: int in range(0, int(high) - 2, 3):
			var at := Vector2(_os.m("grip_x") + x * 3.0, 4.0 + y)
			draw_rect(Rect2(at, Vector2(2, 2)), _os.SHADE)
			draw_rect(Rect2(at, Vector2.ONE), _os.LIGHT)
	var line := float(_os.m("split_x")) + 2.0
	draw_rect(Rect2(line, 4, 1, high), _os.SHADE)
	draw_rect(Rect2(line + 1.0, 4, 1, high), _os.LIGHT)


func _make_start() -> void:
	start = _os.button("STARTUP", func() -> void: _os.toggle_launcher(), Vector2(20, 20))
	start.name = "Startup"
	start.position = Vector2(3, 4)
	start.custom_minimum_size = Vector2.ZERO
	start.clip_text = false
	start.icon = _os.icon("startup", 16)
	start.alignment = HORIZONTAL_ALIGNMENT_LEFT
	start.add_theme_constant_override(&"h_separation", 4)
	var type: Font = _os.font("bold")
	var size_of: int = _os.fs(16)
	if type.get_string_size("STARTUP", HORIZONTAL_ALIGNMENT_LEFT, -1, size_of).x > _os.m("start_w") - 28.0:
		size_of -= 1
	start.add_theme_font_override(&"font", type)
	start.add_theme_font_size_override(&"font_size", size_of)
	for row: Array in [[&"normal", false], [&"hover", false], [&"pressed", true], [&"hover_pressed", true]]:
		var box: StyleBoxTexture = _os.bevel(_os.look["accent"], false).duplicate()
		if row[1]:
			box = _os.pressed_box(_os.look["accent"]).duplicate()
		box.content_margin_left = 5.0 if row[1] else 4.0
		box.content_margin_right = 2
		start.add_theme_stylebox_override(row[0], box)
	for key: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color", &"font_hover_pressed_color"]:
		start.add_theme_color_override(key, _os.look["accent_text"])
	start.size = Vector2(_os.m("start_w"), _os.m("start_h"))
	_os.tip(start, "Programs, Ctrl+Space")
	_os.context(start, func(_at: Vector2) -> Array:
		return [_os.word("context_open", func() -> void: _os.show_launcher(true), {"bold": true})])
	add_child(start)


func _make_quick() -> void:
	var wide: float = _os.m("quick_w")
	var i := 0
	for row: Array in _os.registry.QUICK:
		var opens := String(row[2])
		if opens != "" and not _os.can_open(opens):
			continue
		var work: Callable = _os.show_desktop if opens == "" else func() -> void: _os.open_program(opens)
		var b: Button = _os.tool_button(String(row[0]), "", work, String(row[1]))
		b.name = "Quick_" + String(row[0])
		b.custom_minimum_size = Vector2.ZERO
		b.position = Vector2(_os.m("quick_x") + i * wide, 6)
		b.size = Vector2(wide, _os.m("quick_h"))
		add_child(b)
		i += 1


# ------------------------------------------------------------------ the windows' buttons

## Windows came, went or changed places. The buttons that stay are kept, so a press is never cut short.
func fill() -> void:
	var ids: Array = _os.model.opened
	for id: String in _buttons.keys():
		if not ids.has(id):
			var gone: Button = _buttons[id]
			_tasks.remove_child(gone)
			gone.queue_free()
			_buttons.erase(id)
			_shown.erase(id)
			_flashing.erase(id)
	for id: String in ids:
		if not _buttons.has(id):
			_buttons[id] = _task(id)
	var together: Array = ids.slice(0, ids.size() - MOST + 1) if ids.size() > MOST else []
	if _group != null:
		_group.visible = not together.is_empty()
	elif not together.is_empty():
		_group = _os.button("", _open_group, Vector2(20, 20))
		_group.name = "TaskGroup"
		_group.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_tasks.add_child(_group)
	var x := 0.0
	if not together.is_empty():
		_group.text = "%d windows" % together.size()
		var words: float = _os.font("main").get_string_size(_group.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _os.fs(16)).x
		_place(_group, x, ceilf(words) + 18.0)
		x += _group.size.x + GAP
	var count := maxf(ids.size() - together.size(), 1.0)
	var wide := clampf(floorf((_tasks.size.x - x + GAP) / count) - GAP, _os.m("task_min") - 8.0, _os.m("task_max"))
	for id: String in ids:
		var b: Button = _buttons[id]
		b.visible = not together.has(id)
		if b.visible:
			_place(b, x, wide)
			x += wide + GAP
	paint()


func _place(b: Button, x: float, wide: float) -> void:
	b.custom_minimum_size = Vector2.ZERO
	b.position = Vector2(x, 0)
	b.size = Vector2(wide, _os.m("start_h"))


func _task(id: String) -> Button:
	var b: Button = _os.button("", func() -> void: _os.press_task(id), Vector2(20, 20))
	b.name = "Task_" + id.replace("#", "_")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.icon = _os.icon(String(_os.model.win(id).icon), 16)
	b.add_theme_constant_override(&"h_separation", 4)
	b.add_theme_font_size_override(&"font_size", _os.fs(15))
	_os.context(b, func(_at: Vector2) -> Array: return _os.system_menu(id))
	_tasks.add_child(b)
	return b


## Titles, which one is pressed, and which has news.
func paint() -> void:
	var top = _os.model.front()
	for id: String in _buttons:
		var w = _os.model.win(id)
		if w == null:
			continue
		if w.news and not _flashing.has(id):
			_flashing[id] = FLASHES if _os.lively() else 1
		elif not w.news:
			_flashing.erase(id)
		var lit: bool = w.news and int(_flashing.get(id, 0)) % 2 == 1
		var show := "%s|%s|%s" % [w.title, w == top, lit]
		if _shown.get(id, "") == show:
			continue
		_shown[id] = show
		var b: Button = _buttons[id]
		b.text = String(w.title)
		_os.tip(b, b.text)
		for row: Array in [[&"normal", w == top], [&"hover", w == top], [&"pressed", true], [&"hover_pressed", true]]:
			var face: Color = _os.look["accent"] if lit else _os.PANEL
			var box: StyleBoxTexture = (_os.pressed_box(face) if row[1] else _os.bevel(face, false)).duplicate()
			box.content_margin_left = 5.0 if row[1] else 4.0
			box.content_margin_right = 3
			b.add_theme_stylebox_override(row[0], box)


func _process(delta: float) -> void:
	if _flashing.is_empty():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = FLASH
	for id: String in _flashing:
		if int(_flashing[id]) > 1:   # the last one stays lit until it is pressed
			_flashing[id] = int(_flashing[id]) - 1
	paint()


func _open_group() -> void:
	var ids: Array = _os.model.opened.slice(0, _os.model.opened.size() - MOST + 1)
	_os.open_menu(ids.map(func(id: String) -> Dictionary:
		return {"id": id, "text": String(_os.model.win(id).title), "icon": String(_os.model.win(id).icon), "do": func() -> void: _os.show_window(id)}),
		{"at": _group.get_global_rect(), "side": "above", "name": "Group", "back": _group})


## Where a window flies to and from.
func task_rect(id: String) -> Rect2:
	var b := _buttons.get(id) as Button
	if b == null or not b.visible:
		b = _group if _group != null and _group.visible else null
	return b.get_global_rect() if b != null else Rect2(_os.m("tasks_x"), position.y, _os.m("task_max"), _os.m("start_h"))


# ------------------------------------------------------------------ menus

func open_start() -> void:
	if _tree == null:
		_tree = (load((get_script() as Script).resource_path.get_base_dir().path_join("os_start.gd")) as GDScript).new()
	var from := Rect2(2, position.y, start.size.x, size.y)
	_os.open_menu(_tree.items(_os), {"at": from, "side": "above", "start": true, "wide_exact": _os.m("start_wide"),
		"banner": String(_os.DEVICES[_os.device]["os"]), "name": "Startup", "back": start})


## STARTUP > Run, for who asks for it from elsewhere.
func run_box() -> void:
	if _tree == null:
		_tree = (load((get_script() as Script).resource_path.get_base_dir().path_join("os_start.gd")) as GDScript).new()
	_tree.run(_os)


## The right button on the bare taskbar.
func menu() -> Array:
	var some: bool = not _os.model.opened.is_empty()
	var out: Array = [_os.word("cascade", _os.arrange.bind("cascade"), {"enabled": some}),
		_os.word("tile_h", _os.arrange.bind("tile_h"), {"enabled": some}), _os.word("tile_v", _os.arrange.bind("tile_v"), {"enabled": some}),
		_os.word("minimise_all", _os.show_desktop, {"enabled": _os.front() != null})]
	if _os.can_open("taskman"):
		out.append_array([{"sep": true}, {"id": "taskman", "text": "Task Manager", "do": func() -> void: _os.open_program("taskman")}])
	return out + [{"sep": true}, _os.word("properties", properties)]


## Taskbar and Start Menu Properties. Nothing changes before OK.
func properties() -> void:
	var now: Dictionary = _os.store.settings
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 8)
	var ticks := {}
	for part: Array in [["Taskbar", [["clock", "Show the clock"], ["hour24", "24 hour clock"]]],
			["Start menu", [["small_start", "Small icons in the Start menu"]]]]:
		var g: Control = _os.group(String(part[0]))
		var rows := VBoxContainer.new()
		g.add_child(rows)
		body.add_child(g)
		for row: Array in part[1]:
			var c: Button = _os.check(String(row[1]), Callable(), Vector2(300, 24))
			c.name = "Tick_" + String(row[0])
			c.pressed.connect(func() -> void: _os.tick(c, not bool(c.get(&"on"))))
			_os.tick(c, bool(now[row[0]]))
			ticks[row[0]] = c
			rows.add_child(c)
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 8)
	line.add_child(_os.label("Recent programs shown:", 16, _os.TEXT))
	var many := [int(now["recents"])]
	var pick: Button = _os.drop(["0", "1", "2", "3", "4"].map(func(n: String) -> Array: return [n, n]), str(many[0]),
		func(n: String) -> void: many[0] = int(n), 60)
	pick.name = "Recents"
	line.add_child(pick)
	var clear: Button = _os.button("Clear", func() -> void:
		_os.recent = []
		_os.store.put("recent", [])
		_os.store.set_setting("run", []), Vector2(70, 30))
	clear.name = "Clear"
	_os.tip(clear, "Forget the recent programs")
	line.add_child(clear)
	body.add_child(line)
	_os.dialog(null, {"title": "Taskbar and Start Menu", "body": body, "wide": 380, "right": true, "buttons": [["OK", func() -> void:
		for key: String in ticks:
			_os.store.set_setting(key, bool(ticks[key].get(&"on")))
		_os.store.set_setting("recents", many[0])
		tray.arrange()], ["Cancel", Callable()]]})
