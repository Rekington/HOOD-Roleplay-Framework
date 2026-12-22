extends HBoxContainer
## HOOD 2000: the Control Panel: a picture for each thing that can be set, each with its own box. Nothing changes before OK.
## All of it is how this player likes the computer, on their own PC (os_store.gd). MIT License, Copyright (c) 2026
## Rekington. Design 3.18.

const APPLETS := [["display", "Display", "cp_display", "The wallpaper, the colours, large text and the screen saver."],
	["datetime", "Date and Time", "cp_datetime", "The city's clock, with 12 or 24 hours."],
	["keyboard", "Keyboard", "cp_keyboard", "How fast the mark blinks where you type."],
	["mouse", "Mouse", "cp_mouse", "How fast a double click has to be."],
	["sound", "Sound", "cp_sound", "How loud this computer is."],
	["network", "Network", "cp_network", "Whether this computer is on the network."],
	["programs", "Add or Remove Programs", "cp_programs", "What is installed here, and how much room it takes."],
	["hardware", "Device Manager", "cp_hardware", "Every part of this computer, and whether it works."],
	["users", "Users", "pc_users", "Who may log on here, their passwords, and who tried."],
	["system", "System", "my_computer", "What this computer is, and what is in it."],
	["taskbar", "Taskbar and Start Menu", "programs", "The clock, and the recent programs."]]
const WALLS := {"": "As it came", "hearth": "Dusk over Brookhatten", "pressroom": "Workshop", "ledgerline": "Ledger Paper", "nodeos": "Tower",
	"grid": "Grid", "plain": "Plain"}
const SPEEDS := [["700", "Slow"], ["450", "Normal"], ["280", "Fast"]]
const BLINKS := [["100", "Slow"], ["50", "Normal"], ["30", "Fast"]]
const LOUD := [["0", "0 %"], ["25", "25 %"], ["50", "50 %"], ["75", "75 %"], ["100", "100 %"]]

var picked := ""
var _os
var _tells: Label
var _name: Label
var _box: HFlowContainer


func setup(os, _id: String, _args: Dictionary) -> void:
	_os = os
	add_theme_constant_override(&"separation", 4)
	var strip := PanelContainer.new()
	strip.custom_minimum_size.x = 150.0 * (1.2 if os.large else 1.0)
	strip.add_theme_stylebox_override(&"panel", os.bevel(os.CONTENT, true))
	add_child(strip)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override(&"separation", 8)
	strip.add_child(lines)
	_name = os.bold("Control Panel", 17, os.TEXT)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(_name)
	_tells = os.label("", 15, os.TEXT)
	_tells.name = "Tells"
	_tells.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for l: Label in [_name, _tells]:   # else its height is counted for no width at all
		l.custom_minimum_size.x = strip.custom_minimum_size.x - 20.0
	lines.add_child(_tells)
	var paper := PanelContainer.new()
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paper.add_theme_stylebox_override(&"panel", os.bevel(os.CONTENT, true))
	add_child(paper)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	paper.add_child(scroll)
	_box = HFlowContainer.new()
	_box.name = "Applets"
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_box)
	var Item: GDScript = load((get_script() as Script).resource_path.get_base_dir().path_join("filefinder.gd")).Item
	for row: Array in APPLETS.filter(shows):
		var b: Button = Item.new()
		b.page = self
		b.os = os
		b.id = row[0]
		b.row = {"name": row[1], "icon": row[2]}
		b.name = "Applet_" + row[0]
		b.custom_minimum_size = Vector2(112.0 * (1.2 if os.large else 1.0), os.m("cell_h") + 8.0)
		for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			b.add_theme_stylebox_override(part, StyleBoxEmpty.new())
		b.gui_input.connect(_on_item.bind(row[0]))
		_box.add_child(b)
	_pick("")


## Three pictures open a program: they are there when that is.
func shows(row: Array) -> bool:
	return _os.can_open(String({"users": "pc_users", "programs": "add_remove", "hardware": "hardware"}.get(row[0], "control_panel")))


## For the picture's own drawing: these are never lines of a list.
func details() -> bool:
	return false


func fill_toolbar(_bar: HBoxContainer) -> void:
	pass


func refresh(_state: Dictionary) -> void:
	pass


func open_args(args: Dictionary) -> void:
	if args.has("open"):
		open(String(args["open"]))


func status_text() -> String:
	return "%d objects" % _box.get_child_count()


func _pick(id: String) -> void:
	picked = id
	_name.text = "Control Panel"
	_tells.text = "Double click a picture to open it."
	for row: Array in APPLETS.filter(shows):
		var b: Button = _box.get_node("Applet_" + row[0])
		b.lit = row[0] == id
		b.queue_redraw()
		if row[0] == id:
			_name.text = row[1]
			_tells.text = row[3]


func _on_item(event: InputEvent, id: String) -> void:
	var press := event as InputEventMouseButton
	if press == null or not press.pressed or press.button_index != MOUSE_BUTTON_LEFT:
		return
	_pick(id)
	if _os.twice("applet_" + id, press.global_position):
		open.call_deferred(id)


func on_key(event: InputEventKey) -> bool:
	var on: Control = _os.has_keys()
	if on == null or on.get_parent() != _box:
		return false
	var id := String(on.get(&"id"))
	if event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		_pick(id)
		open(id)
		return true
	if event.keycode == KEY_SPACE:
		_pick(id)
		return true
	return false


# ------------------------------------------------------------------ the boxes

func open(id: String) -> void:
	match id:
		"display":
			_display()
		"datetime":
			var hour: Button = _tick("24 hour clock", _os.store.settings["hour24"])
			_ask("Date and Time", [_words(_cdate().now("Day %d, %s" % [GameState.day, GameState.clock_string()]) + " in Brookhatten."), hour,
				_words("The city sets the time. Time zone: Brookhatten (city time).")], func() -> void:
				_os.store.set_setting("hour24", hour.get(&"on"))
				_os.bar.tray.arrange())
		"keyboard":
			var blink := [str(_nearest(BLINKS, _os.store.settings["blink"]))]
			_ask("Keyboard", [_words("The mark blinks:"), _os.drop(BLINKS, blink[0], func(v: String) -> void: blink[0] = v, 150),
				_words("The keys are those of your own keyboard.")], func() -> void: _os.store.set_setting("blink", int(blink[0])))
		"mouse":
			_mouse()
		"sound":
			var loud := [str(_nearest(LOUD, _os.store.settings["volume"]))]
			var quiet: Button = _tick("No sound at all", _os.store.settings["mute"])
			_ask("Sound", [_words("Volume:"), _os.drop(LOUD, loud[0], func(v: String) -> void: loud[0] = v, 150), quiet], func() -> void:
				_os.volume = int(loud[0])
				_os.mute = bool(quiet.get(&"on"))
				_os.store.set_setting("volume", _os.volume)
				_os.store.set_setting("mute", _os.mute)
				_os.bar.tray.fill())
		"network":
			_network()
		"programs":
			_os.open_program("add_remove")
		"hardware":
			_os.open_program("hardware")
		"users":
			_os.open_program("pc_users")
		"system":
			var has: Dictionary = _os.hardware()
			var made: Dictionary = _os.DEVICES[_os.device]
			_os.message("info", "System", "%s, %s\nVersion 2.0 (build 2000)\n\nHOOD-586 at 233 MHz\n%d MB of memory, %d MB in use\n%d MB disk, %d MB in use\nVirtual memory: Disabled" % [
				made["os"], made["about"], has["ram"], has["ram_used"], has["disk"], has["disk_used"]])
		"taskbar":
			_os.bar.properties()


func _words(text: String) -> Label:
	var l: Label = _os.label(text, 15, _os.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 260
	return l


func _tick(text: String, on: bool) -> Button:
	var b: Button = _os.check(text, Callable(), Vector2(260, 24))
	_os.tick(b, on)
	b.pressed.connect(func() -> void: _os.tick(b, not bool(b.get(&"on"))))
	return b


static func _nearest(options: Array, now: int) -> int:
	var out := int(options[0][0])
	for row: Array in options:
		if absi(int(row[0]) - now) < absi(out - now):
			out = int(row[0])
	return out


func _ask(heading: String, parts: Array, work: Callable, wide := 340) -> Control:
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 8)
	for part: Control in parts:
		body.add_child(part)
	return _os.dialog(self, {"title": heading, "body": body, "wide": wide, "right": true, "buttons": [["OK", work], ["Cancel", Callable()]]})


func _display() -> void:
	var now := {"wall": String(_os.store.machine["wall"]), "scheme": _os.scheme, "wait": str(clampi(_os.store.settings["saver_wait"], 1, 10))}
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override(&"panel", _os.bevel(_os.PANEL, true))
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var glass := Control.new()
	glass.custom_minimum_size = Vector2(160, 118)
	glass.clip_contents = true
	frame.add_child(glass)
	var back := ColorRect.new()
	back.size = glass.custom_minimum_size
	glass.add_child(back)
	var wall: Control = _os._decor.Wall.new()
	wall.name = "Preview"
	wall.size = _os.work_area().size
	wall.scale = Vector2.ONE * 0.2
	wall.set(&"type", _os.font("main"))
	glass.add_child(wall)
	var show := func() -> void:
		var image: Image = _os.files.picture(now["wall"])
		back.color = _os.registry.SCHEMES[now["scheme"]]["desktop"]
		wall.set(&"look", _os.registry.SCHEMES[now["scheme"]])
		wall.set(&"device", now["wall"] if now["wall"] != "" else _os.device)
		wall.set(&"own", ImageTexture.create_from_image(image) if image != null else null)
		wall.queue_redraw()
	show.call()
	var walls: Array = WALLS.keys().filter(func(id: String) -> bool: return id != "nodeos" or _os.device == "nodeos").map(func(id: String) -> Array: return [id, WALLS[id]])
	for id: String in _os.files.nodes:
		if _os.files.nodes[id]["kind"] == "picture" and not _os.files.inside(id, "bin"):
			walls.append([id, _os.files.nodes[id]["name"]])
	var pick := func(key: String, value: String) -> void:
		now[key] = value
		show.call()
	var grid := GridContainer.new()
	grid.columns = 2
	for row: Array in [["Wallpaper:", "wall", walls], ["Colours:", "scheme", _os.registry.SCHEMES.keys().map(func(id: String) -> Array: return [id, _os.registry.SCHEMES[id]["title"]])],
			["Saver after:", "wait", [["1", "1 minute"], ["2", "2 minutes"], ["5", "5 minutes"], ["10", "10 minutes"]]]]:
		grid.add_child(_os.label(row[1 - 1], 15, _os.TEXT))
		var d: Button = _os.drop(row[2], now[row[1]], func(v: String) -> void: pick.call(row[1], v), 210)
		d.name = "Pick_" + row[1]
		grid.add_child(d)
	var saver := _tick("Screen saver", _os.store.settings["saver"])
	var big := _tick("Large Text", _os.large)
	_ask("Display", [frame, grid, saver, big], func() -> void:
		_os.store.set_setting("saver", bool(saver.get(&"on")))
		_os.store.set_setting("saver_wait", int(now["wait"]))
		_os.set_wall(now["wall"])
		_os.store.put("scheme", now["scheme"])
		_os.store.set_setting("large", bool(big.get(&"on")))
		_os.set_look.call_deferred(now["scheme"], bool(big.get(&"on"))))


## With a folder to try it on.
func _mouse() -> void:
	var speed := [str(_nearest(SPEEDS, _os.store.settings["double"]))]
	var last := [-10000]
	var icon := ["folder"]
	var try_it: Button = _os.button("", Callable(), Vector2(64, 48))
	try_it.name = "Try"
	var pic: TextureRect = _os.picture("folder", 32, Vector2(16, 8))
	try_it.add_child(pic)
	try_it.pressed.connect(func() -> void:
		var now := Time.get_ticks_msec()
		if now - last[0] <= int(speed[0]):
			icon[0] = "startup" if icon[0] == "folder" else "folder"
			pic.texture = _os.icon(icon[0], 32)
			last[0] = -10000
		else:
			last[0] = now)
	_ask("Mouse", [_words("A double click is:"), _os.drop(SPEEDS, speed[0], func(v: String) -> void: speed[0] = v, 150),
		_words("Try it on this folder:"), try_it], func() -> void: _os.store.set_setting("double", int(speed[0])))


func _network() -> void:
	var net: Variant = _os.state.get("net")
	var text := "No network card in this computer."
	if net is Dictionary:
		text = "Online." if bool(net.get("online", false)) else "Offline."
		if str(net.get("text", "")) != "":
			text += "\n" + str(net["text"])
	var buttons: Array = [["OK", Callable()]]
	if _os.can_open("netmap"):
		buttons.append(["Network Map", func() -> void: _os.open_program.call_deferred("netmap")])
	if _os.can_open("network_wizard"):
		buttons.append(["Wizard", func() -> void: _os.open_program.call_deferred("network_wizard")])
	_os.message("info", "Network", text, buttons)



## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
