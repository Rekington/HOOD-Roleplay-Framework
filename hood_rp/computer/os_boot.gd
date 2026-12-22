extends Control
## HOOD 2000: everything that covers the desktop at the start and the end: the lines of the BIOS, the splash, the word of
## welcome, the Log On box after logging off, and "It is now safe". MIT License, Copyright (c) 2026 Rekington. Style sheet
## 17.1. `stage` is "" while the desktop shows. With os.instant, and for somebody who was here minutes ago, it is short.
##
## Everybody gives a name and a password after the start, the owner too, and the owner of a new computer sets it up first:
## os_gate.gd.
##
## With a power button (os.power(), the server's modules/pc_power.gd) the machine itself is off, starting or on: "off" is a
## dark screen over the front of the monitor with its button, and the start runs as long as the server says, whoever looks.
## Nothing hurries it. The plain box with one button is for the gang's crew, a shop's computer and computers without users.

const BIOS := 0.9
const BIOS_STILL := 0.4        # with the game's "UI juice" off
const SPLASH := 1.1
const WELCOME := 0.6
const SAFE := 0.8
const SPLASH_RUN := 2.0        # with a power button: the end of the start. All before it is the BIOS
const FRONT := 56.0            # the front of the monitor under a dark screen
const NO_ANSWER := 3.0         # seconds until the power button comes back
const DOTS := Color("3a3733")  # its light while it is off
const BOX := Rect2(210, 120, 380, 262)
const BOX_LARGE := Rect2(172, 120, 456, 314)

var stage := ""
var _os
var _left := 0.0
var _page: Control
var _bar: ProgressBar
var Gate: GDScript             # os_gate.gd
var _gate: Control             # its box, while that is up
var _gone := 0.0               # seconds since the button was pressed
var _found: Array = []         # the lines of the BIOS: [text, from, until]
var _screen: Label
var _button: Button            # the power button, while it is off
var _pressed := 0.0


func setup(os) -> void:
	_os = os
	Gate = load(os._dir.path_join("os_gate.gd"))
	size = Vector2(os.SCREEN)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_meta(PadNav.SKIP_META, true)
	gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and stage in ["bios", "splash", "welcome"]:
			_hurry())


## Switched on. `warm`: the same player was here a moment ago.
func begin(warm: bool) -> void:
	if _os.power() == "off":
		_go("off")
	elif _os.power() == "boot":
		_gone = maxf(_long() - float(_os.state.get("left", 0.0)), 0.0)
		_go("bios" if _gone < _long() - SPLASH_RUN else "splash")
	elif warm and locked():
		_go("bios" if _os.restarting and not _os.instant else "logon")
	elif _os.instant:
		visible = true
		_go("welcome")
		skip()
	elif _os.power() == "on":
		_go("welcome" if warm else "logon")
	else:
		_go("welcome" if warm else "bios")


## Nobody is let through yet: it does not run, whoever sits here has to log on, or the owner to set the computer up.
func locked() -> bool:
	return _os.dark() or Gate.needs(_os.state) != ""


## How long the whole start takes, from the server.
func _long() -> float:
	return maxf(float(_os.state.get("long", 8.0)), SPLASH_RUN + 1.0)


## What the server said to a log on, or to the first time.
func heard(d: Dictionary) -> void:
	if _gate != null:
		_gate.heard(d)


func refused(text: String) -> void:
	_pressed = 0.0
	if _gate != null:
		_gate.refused(text)


func tick(delta: float) -> void:
	if _gate != null:
		_gate.tick(delta)
	if stage == "" or stage == "logon":
		return
	if stage == "off":
		_pressed = maxf(_pressed - delta, 0.0)
		_button.disabled = _pressed > 0.0
		return
	_left -= delta
	_gone += delta
	if stage == "bios" and _screen != null:
		_screen.text = _lines_at(_gone)
	if _bar != null:
		_bar.value = _bar.max_value - _left
	if _left > 0.0:
		return
	match stage:
		"bios":
			_go("splash")
		"splash":
			if not _os.dark():   # else the server says when it runs
				_go("logon")
		"welcome":
			skip()
		"safe":
			stage = ""   # the seat ends now; the black screen stays until it does
			_os.leave_asked.emit()


## Straight to the desktop. `whatever`: also when nobody is let through, to show that the line is dead.
func skip(whatever := false) -> void:
	if stage == "" or stage == "safe" or (_os.dark() and not whatever):
		return
	if locked() and not whatever:
		if stage != "logon":
			_go("logon")
		return
	stage = ""
	_clear()
	visible = false
	if not locked():
		_os.desktop_ready()


## Enter or a press while it starts: on to the Log On box, or to the desktop for somebody who was here a moment ago.
func _hurry() -> void:
	if _os.dark():
		return   # it takes the time it takes
	if stage == "welcome":
		skip()
	else:
		_go("logon")


func log_on() -> void:
	_go("logon")


## Shut Down: off for everybody, and the player gets up.
func safe_to_turn_off() -> void:
	if _os.power() == "on":
		_os.ask("power_off")
	_go("safe")


## Esc: the player gets up, as before. Not while it is turning off.
func back() -> bool:
	return stage == "safe"


func key(event: InputEventKey) -> bool:
	if not event.pressed:
		return false
	if stage == "logon":
		if _gate != null:
			return _gate.key(event)
		if event.keycode in [KEY_TAB, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
			var one := _page.get_node(^"Panel/LogOn") as Button
			_os.focus(_page.get_node(^"Panel/NotNow") if _os.has_keys() == one else one)
			return true
		return false
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and not event.echo:
		if stage == "off":
			_press_power()
		else:
			_hurry()
	return true


# ------------------------------------------------------------------ the screens

func _clear() -> void:
	_bar = null
	_gate = null
	_screen = null
	_button = null
	_found = []
	if _page != null:
		remove_child(_page)
		_page.queue_free()
		_page = null


func _go(to: String) -> void:
	_clear()
	if to != "bios":
		_os.restarting = false
	stage = to
	visible = true
	_page = _os.rect("Page", Rect2(Vector2.ZERO, size), _os.BIOS_BACK if to in ["off", "bios", "safe"] else _os.look["bar"])
	add_child(_page)
	match to:
		"off":
			_front()
		"bios":
			if _os.dark():
				_left = _long() - SPLASH_RUN - _gone
				_search()
				_terminal(_lines_at(_gone), Vector2(24, 24), HORIZONTAL_ALIGNMENT_LEFT)
				_screen = _page.get_node(^"Lines") as Label
			else:
				_left = BIOS if _os.lively() else BIOS_STILL
				_terminal(bios_lines(), Vector2(24, 24), HORIZONTAL_ALIGNMENT_LEFT)
		"splash":
			_left = SPLASH if not _os.dark() else maxf(_long() - _gone, 0.0)
			_splash()
		"welcome":
			_left = WELCOME
			_welcome()
		"logon":
			var needs: String = Gate.needs(_os.state)
			if needs == "":
				_log_on()
			else:
				_gate = Gate.new()
				_gate.name = "Gate"
				_page.add_child(_gate)
				_gate.log_on(_os) if needs == "logon" else _gate.first_time(_os)
		"safe":
			_left = SAFE
			_terminal("It is now safe to turn off your computer", Vector2(0, size.y * 0.5 - 16.0), HORIZONTAL_ALIGNMENT_CENTER)


func _terminal(text: String, at: Vector2, how: HorizontalAlignment) -> void:
	var l: Label = _os.label(text, 22, _os.BIOS_TEXT)
	l.name = "Lines"
	l.add_theme_font_override(&"font", _os.font("terminal"))
	l.position = at
	l.size = Vector2(size.x - at.x * 2.0, 32)
	l.horizontal_alignment = how
	_page.add_child(l)


# ------------------------------------------------------------------ off, and the start of a machine with a power button

## A dark screen, and under it the front of the monitor with its button and its light.
func _front() -> void:
	_pressed = 0.0
	var front := Panel.new()
	front.name = "Front"
	front.position = Vector2(0, size.y - FRONT)
	front.size = Vector2(size.x, FRONT)
	front.add_theme_stylebox_override(&"panel", _os.bevel(_os.PANEL, false))
	front.set_meta(PadNav.MODAL_META, true)
	_page.add_child(front)
	var says: Label = _os.label("The computer is off", 16, _os.TEXT_OFF)
	says.name = "Says"
	says.position = Vector2(16, 0)
	says.size = Vector2(400, FRONT)
	says.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	front.add_child(says)
	front.add_child(_os.rect("Light", Rect2(size.x - 196.0, FRONT * 0.5 - 4.0, 14, 8), DOTS))
	_button = _os.button("Power", _press_power, Vector2(120, 38))
	_button.name = "Power"
	var big: Vector2 = _button.custom_minimum_size.max(Vector2(120, 38))   # more with large text
	_button.position = Vector2(size.x - big.x - 20.0, (FRONT - big.y) * 0.5)
	_button.size = big
	front.add_child(_button)
	_os.focus.call_deferred(_button)


func _press_power() -> void:
	if _button == null or _pressed > 0.0:
		return
	_pressed = NO_ANSWER
	_button.disabled = true
	(_page.get_node(^"Front/Light") as ColorRect).color = _os.BIOS_TEXT
	_os.ask("power_on")


## Everything the BIOS finds, spread over its time.
func _search() -> void:
	var bios: Dictionary = _os.state["bios"] if _os.state.get("bios") is Dictionary else {}
	var rows: Array = (_os._part("pc_devices.gd") as Object).call(&"start_lines", _os.state, load(_os._dir.path_join("hardware.gd")),
		_os.registry.DISK_MB, int(bios.get("ram", _os.registry.RAM_MB)), String(_os.DEVICES[_os.device]["os"]))
	var all := 0.0
	for row: Array in rows:
		all += float(row[1])
	var one := (_long() - SPLASH_RUN) / all
	var at := 0.0
	for row: Array in rows:
		_found.append([row[0], at, at + float(row[1]) * one])
		at += float(row[1]) * one


## What stands on the screen so many seconds after the button. The memory counts up.
func _lines_at(seconds: float) -> String:
	var lines := PackedStringArray()
	for row: Array in _found:
		if float(row[1]) > seconds:
			break
		var text := String(row[0])
		if text.contains("%d"):
			var bios: Dictionary = _os.state["bios"] if _os.state.get("bios") is Dictionary else {}
			var part := clampf((seconds - float(row[1])) / maxf(float(row[2]) - float(row[1]), 0.01), 0.0, 1.0)
			text = text % (int(int(bios.get("ram", _os.registry.RAM_MB)) * part) * 1024) + (" OK" if part >= 1.0 else "")
		lines.append(text)
	return "\n".join(lines)


## What the machine really has, out of what the server sent.
func bios_lines() -> String:
	var state: Dictionary = _os.state
	var shop: bool = _os.DEVICES[_os.device]["kind"] == "shop"
	var lines := PackedStringArray(["HOOD BIOS 2.00", "", "Memory test: 65536 KB OK", "Primary master: HOOD-DISK 320 MB", "Keyboard ..... found"])
	lines.append("%s ..... %s" % ["Shop" if shop else "Home", String(state.get("home", "")).left(44)])
	if not shop and not locked():
		lines.append("Racks ..... %d" % int(state.get("racks", 0)))
		lines.append("Machines ..... %d" % (state.get("rows", []) as Array).size())
	lines.append_array(["", "Press Enter to skip"])
	return "\n".join(lines)


func _middle(text: String, size_of: int, y: float, high: float) -> Label:
	var l: Label = _os.label(text, size_of, _os.look["bar_text"])
	l.position = Vector2(40, y)
	l.size = Vector2(size.x - 80.0, high)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page.add_child(l)
	return l


func _splash() -> void:
	var row: Dictionary = _os.DEVICES[_os.device]
	_page.add_child(_os.picture(String(row["emblem"]), 96, Vector2((size.x - 96.0) * 0.5, 152)))
	var name_of := _middle(String(row["os"]), 48, 264, 60)
	name_of.name = "Name"
	name_of.add_theme_font_size_override(&"font_size", 48)
	_middle(String(row["about"]), 22, 328, 32)
	_bar = _os.progress(Vector2(280, 20))
	_bar.name = "BootBar"
	_bar.position = Vector2((size.x - 280.0) * 0.5, 400)
	_bar.max_value = SPLASH if not _os.dark() else SPLASH_RUN
	_page.add_child(_bar)


func _welcome() -> void:
	var l := _middle("Welcome", 22, 272, 32)
	l.add_theme_font_override(&"font", _os.font("bold"))
	_middle(String(_os.state.get("home", "")), 16, 312, 28)


func _log_on() -> void:
	var row: Dictionary = _os.DEVICES[_os.device]
	var box := BOX_LARGE if _os.large else BOX
	var top: float = 3.0 + _os.m("title")
	var panel := Panel.new()
	panel.name = "Panel"
	panel.position = box.position
	panel.size = box.size
	panel.add_theme_stylebox_override(&"panel", _os.frame())
	panel.set_meta(PadNav.MODAL_META, true)
	_page.add_child(panel)
	panel.add_child(_os.rect("Strip", Rect2(3, 3, box.size.x - 6.0, _os.m("title")), _os.look["bar"]))
	var head: Label = _os.bold("Log On", 16, _os.look["bar_text"])
	head.position = Vector2(9, 3)
	head.size = Vector2(box.size.x - 18.0, _os.m("title"))
	head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(head)
	panel.add_child(_os.picture(String(row["emblem"]), 64, Vector2(16, top + 16.0)))
	var y := top + 16.0
	var last: String = _os.last_used()
	var who: String = _os.access_text("user")
	for line: Array in [["Name", String(row["os"]), 20, _os.TEXT], ["Where", String(_os.state.get("home", "")) if who == "" else "%s, as %s" % [_os.access_text("name"), who], 16, _os.TEXT],
			["Last", "Last used: " + last if last != "" else "", 15, _os.TEXT_OFF]]:
		var l: Label = _os.label(String(line[1]), int(line[2]), line[3])
		l.name = String(line[0])
		l.position = Vector2(96, y)
		l.size = Vector2(box.size.x - 112.0, 28)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		panel.add_child(l)
		y += 32.0
	var low: float = box.size.y - 15.0 - _os.m("dialog_h")
	var wide: float = _os.m("dialog_w")
	for one: Array in [["LogOn", "Log On", _go.bind("welcome"), 2], ["NotNow", "Leave", func() -> void: _os.leave_asked.emit(), 1]]:
		var b: Button = _os.dialog_button(String(one[1]), one[2], int(one[3]) == 2)
		b.name = String(one[0])
		b.position = Vector2(box.size.x - 15.0 - wide * int(one[3]) - 6.0 * (int(one[3]) - 1), low)
		b.size = Vector2(wide, _os.m("dialog_h"))
		panel.add_child(b)
	var etched: Control = _os.etched()
	etched.position = Vector2(12, low - 14.0)
	etched.size = Vector2(box.size.x - 24.0, 2)
	panel.add_child(etched)
	_os.focus(panel.get_node(^"LogOn"))
