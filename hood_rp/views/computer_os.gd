extends Node
## J56: the desktop of our in-world computers. One 800 x 634 shell for every device, with the feel of an office computer
## of the year 2000: icons in a column, windows that are dragged, stacked, minimised and maximised, a taskbar with a tray,
## a start menu with search, drop downs and message boxes. A device only brings a look and a list of programs (DEVICES,
## LOOKS, PROGRAMS). MIT License, Copyright (c) 2026 Rekington. See docs/computers.md.
##
## It draws into a SubViewport (`view`) and knows nothing of the world: parts/computer_screen.gd puts that picture on
## the monitor and computer/computer_window.gd brings the mouse and the keys. Nothing is drawn while nobody here uses a
## computer (the view's updates are off), and nothing runs until a server of ours opens one.
##
## A new device: a row in DEVICES here and in computer/computer_item.gd (both copies). A new program: a row in PROGRAMS
## and its script: a Control with setup(os, page), fill_toolbar(box), refresh(state) and status_text().
## Pieces for programs, so that all look the same: button, label, check, drop, tabs, group, progress, tip, message, icon,
## and computer/table.gd for lists. The pictures are drawn in computer/classic/glyphs.gd, a window is computer/classic/os_window.gd, and
## the wallpapers, the cards on the desktop and the screensaver are in computer/decor.gd.
## Menus, tool tips and boxes are our own controls: the engine's would open as windows of the game, not on the monitor.
##
## Fonts (SIL OFL 1.1, assets/fonts with their licences): Pixelify Sans for everything, IBM Plex Mono for tables and
## numbers, VT323 for terminal lines. A font that does not load is replaced by the game's own.

signal leave_asked                             # the Leave buttons
signal asked(op: String, data: Dictionary)     # a program wants something from the server
signal paying(channel: String, data: Dictionary)   # a message of the phone's own went out (see pay)

const META := &"hood_rp_computer_os"
## The shape of the picture on the glass (computer/computer_item.gd SCREEN_SIZE). Everything is laid out from it.
const SCREEN := Vector2i(800, 634)
const IDLE_SIZE := Vector2i(400, 317)
const BAR := 36            # taskbar height
const MARGIN := 8
const LAUNCHER := Vector2(448, 300)
const BANNER := 30         # the strip with the system's name beside the start menu
const ICON := Vector2(92, 86)
const BOX := Vector2(384, 176)
const TASKS := Vector2(138, 540)   # the window buttons: from here to here on the taskbar
const TIP_AFTER := 0.45
const BOOT_SECONDS := 1.1
const SOUND := -20.0       # dB, the game's own sounds
const CLICK := -22.0
const MOVE := 0.14         # seconds every movement takes; none at all with the game's "UI juice" off
const COUNT := 0.35        # a number that counts up
const SAVER_AFTER := 60.0  # seconds without a key or a move of the mouse
const FONTS := {"main": "PixelifySans.ttf", "table": "IBMPlexMono-Regular.ttf", "terminal": "VT323-Regular.ttf"}

const PANEL := Color("d4d0c8")
const LIGHT := Color("ffffff")
const SHADE := Color("85817a")
const DARK := Color("403e3a")
const CONTENT := Color("f7f5ef")
const CONTENT_ALT := Color("eae7de")
const TEXT := Color("151515")
const TEXT_OFF := Color("66625b")
const GOOD := Color("1d5c2a")
const BAD := Color("8c1c13")

## desktop: behind everything. bar, bar_end / bar_text: title bars from left to right, boot and idle pictures. accent /
## accent_text: the picked row and icon, the start button. focus: the outline of what the keys are on.
const LOOKS := {
	"amber": {"desktop": Color("33291a"), "bar": Color("2a1e0c"), "bar_end": Color("a8651c"),
		"bar_text": Color("ffd796"), "accent": Color("e8a33d"), "accent_text": Color("151515"), "focus": Color("7a4a00")},
	"teal": {"desktop": Color("0f2423"), "bar": Color("0a2e2d"), "bar_end": Color("1f8a80"),
		"bar_text": Color("a5f0e6"), "accent": Color("3fb3a8"), "accent_text": Color("151515"), "focus": Color("0b5750")},
	"purple": {"desktop": Color("251a38"), "bar": Color("2b1747"), "bar_end": Color("7d5bc0"),
		"bar_text": Color("e2d3ff"), "accent": Color("ab8ee0"), "accent_text": Color("151515"), "focus": Color("4c2a86")},
	"blue": {"desktop": Color("1b2635"), "bar": Color("12284a"), "bar_end": Color("3f78bd"),
		"bar_text": Color("cfe3ff"), "accent": Color("7aa7dd"), "accent_text": Color("151515"), "focus": Color("1b4480")},
}
## "short": the start button's text when the system's name is too long for it. The tray's icons open "bills_in", "machines_in"
## and "deals_in".
const DEVICES := {
	"pressroom": {"os": "PressRoom", "about": "Printer control", "look": "amber",
		"machines_in": "queue", "programs": ["queue", "rigs", "log"]},
	"nodeos": {"os": "KASTEL NodeOS", "short": "NodeOS", "about": "Crypto terminal", "look": "teal",
		"machines_in": "rigwatch", "programs": ["overclock", "writer", "rigwatch"]},   # J43, J48; the server's `programs` says which are on
	"hearth": {"os": "Hearth 98", "about": "Home computer", "look": "purple",
		"machines_in": "production", "bills_in": "bills", "programs": ["lease", "storage", "production", "bills"]},
	"ledgerline": {"os": "Ledgerline 2000", "short": "Ledgerline", "about": "Business computer", "look": "blue",
		"deals_in": "contracts", "programs": ["stock", "prices", "takings", "staff", "contracts"]},   # the server's `programs`: what you may open
}
## size: of its window when it opens.
const PROGRAMS := {
	"queue": {"title": "Print Queue", "size": Vector2(724, 440),
		"words": "printers miners tray output", "script": "press_room.gd"},
	"rigs": {"title": "Rig Setup", "size": Vector2(760, 540),
		"words": "miners coin push down crypto", "script": "press_room.gd"},
	"log": {"title": "Output Log", "size": Vector2(640, 440),
		"words": "history collected cash coins", "script": "press_room.gd"},
	"overclock": {"title": "Overclock", "size": Vector2(680, 500),
		"words": "boost miners puzzle codes", "script": "node_os.gd"},
	"writer": {"title": "Wallet Writer", "size": Vector2(700, 440),
		"words": "usb wallet load unload coins", "script": "node_os.gd"},
	"rigwatch": {"title": "Rig Watch", "size": Vector2(724, 440),
		"words": "miners boost tray output", "script": "node_os.gd"},
	"lease": {"title": "Lease", "size": Vector2(600, 400),
		"words": "rent renew doors keys access home", "script": "hearth_os.gd"},
	"storage": {"title": "Storage", "size": Vector2(680, 440),
		"words": "boxes fridge drawers items inside", "script": "hearth_os.gd"},
	"production": {"title": "Production", "size": Vector2(680, 400),
		"words": "printers miners output trays", "script": "hearth_os.gd"},
	"stock": {"title": "Stock and Orders", "size": Vector2(776, 566),
		"words": "goods boxes van delivery open close", "script": "ledgerline_os.gd"},
	"prices": {"title": "Prices", "size": Vector2(776, 566),
		"words": "goods sell cost open close", "script": "ledgerline_os.gd"},
	"takings": {"title": "Takings", "size": Vector2(788, 590),
		"words": "till money sales graph cash", "script": "ledgerline_os.gd"},
	"staff": {"title": "Staff and Wages", "size": Vector2(776, 572),
		"words": "hire fire rights pay job", "script": "ledgerline_os.gd"},
	"contracts": {"title": "Contracts", "size": Vector2(776, 566),
		"words": "deals city goods work offer ask", "script": "ledgerline_os.gd"},
	"bills": {"title": "Bills", "size": Vector2(720, 480),
		"words": "invoices pay fines tickets", "script": "hearth_os.gd"},
}
## What every computer has besides: not in the device's list and never switched off.
const SYSTEM := {
	"this": {"title": "This Computer", "size": Vector2(520, 360), "script": "system.gd"},
	"help": {"title": "Help", "size": Vector2(560, 420), "script": "system.gd"},
}

## Hears every click and key before the controls do: a click brings a window to the front and shuts an open menu.
class Ears extends Node:
	var os

	func _input(event: InputEvent) -> void:
		os.heard(event)


## A frame with its title in the line.
class Group extends MarginContainer:
	var text := ""
	var type: Font
	var face := Color.WHITE
	var ink := Color.BLACK

	func _draw() -> void:
		for row: Array in [[Vector2(1.5, 9.5), Color.WHITE], [Vector2(0.5, 8.5), Color("85817a")]]:
			draw_rect(Rect2(row[0] as Vector2, size - Vector2(2, 10)), row[1] as Color, false, 1.0)
		if text != "" and type != null:
			var wide := type.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			draw_rect(Rect2(8, 4, wide + 8, 10), face)
			draw_string(type, Vector2(12, 14), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)


## The strip beside the start menu, with the system's name from the bottom up.
class Banner extends Control:
	var text := ""
	var type: Font
	var from := Color.BLACK
	var to := Color.GRAY
	var ink := Color.WHITE

	func _draw() -> void:
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
			PackedColorArray([to, to, from, from]))
		draw_set_transform(Vector2(size.x - 8.0, size.y - 10.0), -PI * 0.5)
		draw_string(type, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, size.y - 20.0, 20, ink)


## The arrow on the desktop, for when the game's own pointer is hidden.
class Pointer extends Control:
	const SHAPE := [Vector2(0, 0), Vector2(0, 17), Vector2(4, 13), Vector2(7, 19), Vector2(10, 18), Vector2(7, 12),
		Vector2(12, 12)]

	func _init() -> void:
		name = "Pointer"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func _draw() -> void:
		var edge := PackedVector2Array(SHAPE)
		draw_colored_polygon(edge, Color.WHITE)
		edge.append(Vector2.ZERO)
		draw_polyline(edge, Color.BLACK, 1.0)


var hood
var net: Node
var view: SubViewport
var root: Control
var device := ""
var state := {}
var look: Dictionary = LOOKS["amber"]
var program: String:         # the program in front, "" when none shows
	get:
		var top := front()
		return String(top.get(&"id")) if top != null else ""
var open := {}               # program id -> its window (computer/classic/os_window.gd)
var live := false
var held := false            # the tester: payments are only signalled, not sent
var drafts := {}             # what the programs keep until this player gets up, per program (a van order being made up)
var _fonts := {}
var _idle := {}              # "<device>|<busy>" -> SubViewport
var _theme: Theme
var _styles := {}            # made once: "<what>|<colour>" -> StyleBox
var _glyphs                  # computer/classic/glyphs.gd
var _order: Array = []       # the open programs as the taskbar lists them
var _windows: Control        # holds the windows, the last one in front
var _launcher: Control
var _search: LineEdit
var _found: VBoxContainer
var _desktop: VBoxContainer
var _picked_icon := ""
var _icon_mouse := false     # the press that is coming was made with the mouse
var _tasks: HBoxContainer
var _start: Button
var _tray: HBoxContainer
var _tray_shows := ""
var _clock: Label
var _boot: Control
var _boot_left := 0.0
var _boot_bar: ProgressBar
var _log_on: Control
var _lost: Control
var _box: Control            # the open message box
var _menu: Control           # the open drop down
var _tip: Label
var _tip_for: Control
var _tip_left := 0.0
var _over: Control           # where menus, boxes and tool tips lie
var _recent: Array = []
var _last_ping := -100000
var _note := ""
var _note_bad := false
var _tick := 0.0
var _pointer: Pointer
var _decor                   # computer/decor.gd
var _cards: Control
var _cards_show := ""
var _counted := {}           # card -> the number it last showed
var _about: Label
var _saver: Control
var _quiet := 0.0            # seconds since the last input
var _last_used := {}         # "<device>|<home>" -> when this player last got up from it, until the game is closed
var _tip_of_the_day := ""


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	set_process(false)
	_glyphs = (load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("computer/classic/glyphs.gd"))
		as Script).new()
	_decor = (load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("computer/decor.gd"))
		as Script).new()
	net.on("lease_result", func(d: Variant) -> void:   # renewed at Hearth 98: the answer in its status bar too
		if live and device == "hearth" and d is Dictionary:
			note(bool((d as Dictionary).get("ok", false)), String((d as Dictionary).get("reason", "")), true))
	net.on("business_result", func(d: Variant) -> void:   # what Ledgerline asked for, as the phone does
		if live and device == "ledgerline" and d is Dictionary:
			answered(bool((d as Dictionary).get("ok", false)), String((d as Dictionary).get("op", "")),
				String((d as Dictionary).get("text", ""))))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ on and off

## Starts a device: its boot lines, then the desktop. `first` is the state the server sent with it.
func start(device_id: String, first: Dictionary) -> void:
	if not DEVICES.has(device_id):
		return
	device = device_id
	state = first
	look = LOOKS[String(DEVICES[device]["look"])]
	_recent.clear()
	drafts = {}
	_styles.clear()
	_note = ""
	_counted = {}
	_quiet = 0.0
	_tip_of_the_day = String((_decor.TIPS as Array)[GameState.day % (_decor.TIPS as Array).size()])
	if view == null:
		view = SubViewport.new()
		view.name = "ComputerView"
		view.size = SCREEN
		view.disable_3d = true
		view.transparent_bg = false
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(view)
	_build()
	live = true
	set_awake(true)
	_show_boot()
	_power_on()
	set_process(true)


func stop() -> void:
	if live:
		_last_used[_place()] = _cdate().now("Day %d, %s" % [GameState.day, GameState.clock_string()])
	live = false
	set_process(false)
	set_awake(false)
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = null
	_pointer = null
	_forget()
	state = {}


func _place() -> String:
	return "%s|%s" % [device, String(state.get("home", ""))]


## When this player was last at this computer, "" when not since the game was started.
func last_used() -> String:
	return String(_last_used.get(_place(), ""))


## Draws while somebody looks at it, and rests while they look away.
func set_awake(on: bool) -> void:
	if view == null:
		return
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on and live else SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	if not live:
		return
	if booting() and not _log_on.visible:
		_boot_left -= delta
		_boot_bar.value = BOOT_SECONDS - _boot_left
		if _boot_left <= 0.0:
			_ask_log_on()
	if _tip_left > 0.0:
		_tip_left -= delta
		if _tip_left <= 0.0:
			_show_tip()
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		_clock.text = GameState.clock_string()
		_write_about()
	if Input.is_anything_pressed():   # the controller too
		wake()
	_quiet += delta
	if _quiet >= SAVER_AFTER and not _saver.visible and not _lost.visible:
		hide_tip()
		_saver.visible = true


func resting() -> bool:
	return live and _saver != null and _saver.visible


## Somebody is there: the screensaver goes. True when it was on.
func wake() -> bool:
	_quiet = 0.0
	if not resting():
		return false
	_saver.visible = false
	return true


## Fresh numbers from the server.
func set_state(fresh: Dictionary) -> void:
	var before := programs_on()
	state = fresh
	set_lost(false)
	if not live:
		return
	var now := programs_on()
	if now != before:   # a switch changed: no dead buttons
		for id: String in open.keys():
			if not SYSTEM.has(id) and not now.has(id):
				close_window(id)
		_fill_desktop()
		if _launcher.visible:
			_fill_launcher(_search.text)
	for id: String in open:
		if (open[id] as Control).visible:   # one that is put away catches up when it comes back
			open[id].page.refresh(state)
	_write_status()
	_fill_tray()
	_fill_cards()


## What the server said to the last ask: in the status bar of the window in front until the next one, and `box`: a
## refusal in a message box too.
func note(ok: bool, text: String, box := false) -> void:
	_note = text
	_note_bad = not ok
	if not live:
		return
	_write_status()
	if box and not ok and text != "":
		message("error", String(DEVICES[device]["os"]), text)


## An answer to one of the phone's own messages: as note(), and to the programs, one of which sent it.
func answered(ok: bool, op: String, text: String) -> void:
	note(ok, text, true)
	for id: String in open:
		if open[id].page.has_method(&"answered"):
			open[id].page.answered(ok, op)


## Where the mouse is on the desktop. Our own arrow only shows while the game hides its pointer.
func point(at: Vector2, on: bool) -> void:
	if _pointer == null or not is_instance_valid(_pointer):
		return
	_pointer.position = at
	_pointer.visible = on and not Pad.nav_active() and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE \
		and Input.mouse_mode != Input.MOUSE_MODE_CONFINED


## No answer from the server for a while.
func set_lost(on: bool) -> void:
	if live and _lost != null and _lost.visible != on:
		_lost.visible = on
		_fill_tray()
		if on:
			Sfx.play_ui(&"ui_error", SOUND)
			_first_button(_lost).grab_focus()
		elif front() != null:
			_focus_window(front())


## This device's programs that are switched on. A state without `programs` has them all.
func programs_on() -> Array:
	var all: Array = DEVICES[device]["programs"] if DEVICES.has(device) else []
	var on: Variant = state.get("programs")
	return all.filter(func(id: String) -> bool: return (on as Array).has(id)) if on is Array else all


func ask(op: String, data: Dictionary = {}) -> void:
	if op == "ping":   # two windows that want fresh numbers at once are one ask
		if Time.get_ticks_msec() - _last_ping < 250:
			return
		_last_ping = Time.get_ticks_msec()
	asked.emit(op, data)


## Pays, orders or changes something with the same message the phone sends; the module it belongs to checks and answers.
func pay(channel: String, data: Dictionary) -> void:
	paying.emit(channel, data)
	if not held:
		net.request(channel, data)


# ------------------------------------------------------------------ moving around

## One step back: a box, a menu, the window in front. False when there is nothing left to close: the player leaves.
func back() -> bool:
	if wake():
		return true
	if not live or booting():
		return false
	if _box != null:
		_shut_box()
		return true
	if _menu != null:
		_shut_menu()
		return true
	if _launcher.visible:
		show_launcher(false)
		return true
	if front() != null:
		close_program()
		return true
	return false


## True from the start screen to the press on Log on.
func booting() -> bool:
	return live and _boot != null and _boot.visible


## The log on box is up, and takes the keys.
func at_log_on() -> bool:
	return booting() and _log_on.visible


## Straight to the desktop, from the start screen as from the log on box.
func skip_boot() -> void:
	if not booting():
		return
	_boot.visible = false
	_focus_desktop()


## The window in front, null on the bare desktop.
func front() -> Control:
	if _windows == null or not is_instance_valid(_windows):
		return null
	for i: int in range(_windows.get_child_count() - 1, -1, -1):
		var w := _windows.get_child(i) as Control
		if w.visible and open.get(w.get(&"id")) == w:
			return w
	return null


## The window in front, or the whole desktop when none is open.
func on_top() -> Control:
	return front() if front() != null else root


func _known(id: String) -> bool:
	return SYSTEM.has(id) or (PROGRAMS.has(id) and programs_on().has(id))


func _row_of(id: String) -> Dictionary:
	return SYSTEM[id] if SYSTEM.has(id) else PROGRAMS[id]


## Opens a program, or brings it back when it is already open.
func open_program(id: String) -> void:
	if not live or not _known(id):
		return
	skip_boot()
	show_launcher(false)
	_shut_menu()
	if open.has(id):
		_bring_back(id)
		return
	var dir := (get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("computer")
	var row := _row_of(id)
	var w: Control = (load(dir.path_join("classic/os_window.gd")) as Script).new()
	w.call(&"setup", self, id, String(row["title"]), row["size"], room())
	w.connect(&"closed", close_window.bind(id))
	w.connect(&"minimised", minimise.bind(id))
	var page: Control = (load(dir.path_join(String(row["script"]))) as Script).new()
	page.name = "Page"
	page.call(&"setup", self, id)
	w.set(&"page", page)
	(w.get(&"body") as Control).add_child(page)
	page.call(&"fill_toolbar", w.get(&"tools"))
	open[id] = w
	_order.append(id)
	_windows.add_child(w)
	w.call(&"place", Vector2(ICON.x + 12, 10) + Vector2(26, 24) * float((_order.size() - 1) % 5))
	_note = ""
	if not SYSTEM.has(id):
		_recent.erase(id)
		_recent.push_front(id)
	page.call(&"refresh", state)
	_raised()
	_fill_tasks()
	_fade_in(w)
	_fly(_task_rect(id), w.get_rect())
	Sfx.play_ui(&"ui_open", SOUND)
	_focus_window(w)


## Closes the window in front.
func close_program() -> void:
	var top := front()
	if top != null:
		close_window(String(top.get(&"id")))


func close_window(id: String) -> void:
	if not open.has(id):
		return
	var w: Control = open[id]
	if w.visible:
		_fly(w.get_rect(), Rect2(w.position + w.size * 0.5 - Vector2(60, 12), Vector2(120, 24)))
	open.erase(id)
	_order.erase(id)
	w.name = "Closed"
	w.visible = false
	w.queue_free()
	_note = ""
	hide_tip()
	_raised()
	_fill_tasks()
	Sfx.play_ui(&"ui_close", SOUND)
	if front() != null:
		_focus_window(front())
	else:
		_focus_desktop()


func minimise(id: String) -> void:
	if not open.has(id):
		return
	var w: Control = open[id]
	w.visible = false
	_fly(w.get_rect(), _task_rect(id))
	hide_tip()
	_raised()
	if front() != null:
		_focus_window(front())
	else:
		_focus_desktop()


func _bring_back(id: String) -> void:
	var w: Control = open[id]
	if not w.visible:
		w.visible = true
		w.page.refresh(state)
		_fade_in(w)
		_fly(_task_rect(id), w.get_rect())
	_windows.move_child(w, -1)
	_raised()
	_focus_window(w)


## A press on a window's button on the taskbar: puts it away when it is in front, else brings it there.
func _press_task(id: String) -> void:
	show_launcher(false)
	if program == id:
		minimise(id)
	else:
		_bring_back(id)


## Ctrl+Tab: the next open window.
func next_window() -> void:
	if not _order.is_empty() and not booting() and _box == null:
		_bring_back(String(_order[(_order.find(program) + 1) % _order.size()]))


## Another window is in front now: the titles, the taskbar and the status bars say so.
func _raised() -> void:
	var top := front()
	for id: String in open:
		open[id].light(open[id] == top)
	_paint_tasks()
	_write_status()


func _focus_window(w: Control) -> void:
	var first := _first_button(w.get(&"tools"))
	if first == null:
		first = _first_button(w.get(&"page"))
	if first != null:
		first.grab_focus()
	elif view.gui_get_focus_owner() != null:
		view.gui_release_focus()


## Every click and key on this screen comes by here first (Ears).
func heard(event: InputEvent) -> void:
	if not live:
		return
	var motion := event as InputEventMouseMotion
	if (motion == null or motion.relative != Vector2.ZERO) and wake():
		view.set_input_as_handled()   # what ends the screensaver does nothing else
		return
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or booting():
		return
	hide_tip()
	var at := button.position
	if _menu != null:
		if not _menu.get_global_rect().has_point(at):
			_shut_menu()
			view.set_input_as_handled()
		return
	if _box != null or _lost.visible:
		return
	if _launcher.visible:
		if _launcher.get_global_rect().has_point(at) or _start.get_global_rect().has_point(at):
			return
		show_launcher(false)
	if button.button_index != MOUSE_BUTTON_LEFT or at.y >= room().y:
		return
	for i: int in range(_windows.get_child_count() - 1, -1, -1):
		var w := _windows.get_child(i) as Control
		if w.visible and w.get_global_rect().has_point(at):
			if w != front():
				_windows.move_child(w, -1)
				_raised()
			return


func show_launcher(on: bool) -> void:
	if not live:
		return
	var was := _launcher.visible
	_launcher.visible = on
	if on:
		skip_boot()
		_shut_menu()
		_search.text = ""
		_fill_launcher("")
		_slide(_launcher, 20.0)
		_search.grab_focus()
		if _search.has_method(&"edit"):
			_search.call(&"edit")   # a LineEdit waits for Enter before it takes keys otherwise
	elif was:
		_start.grab_focus()


func toggle_launcher() -> void:
	show_launcher(not _launcher.visible)


## True while a text field takes the keys.
func typing() -> bool:
	if not live or view == null:
		return false
	var owner_now := view.gui_get_focus_owner()
	return owner_now is LineEdit or owner_now is TextEdit


## What the controller walks: the window in front and the taskbar. A menu or box that is open shuts the rest out by itself
## (PadNav.MODAL_META).
func pad_roots() -> Array:
	if root == null or not is_instance_valid(root):
		return []
	if resting():
		return []
	if booting() or front() == null or _box != null or _menu != null or _launcher.visible or _lost.visible:
		return [root]
	return [front(), root.get_node(^"Taskbar")]


func _focus_desktop() -> void:
	var first := _first_button(_desktop)
	if first != null:
		first.grab_focus()


## The first button the keys can press; the heads of a list come after its rows.
func _first_button(from: Node) -> Button:
	var late: Button = null
	for node: Node in from.find_children("*", "Button", true, false):
		var b := node as Button
		if b.is_visible_in_tree() and not b.disabled and b.focus_mode == Control.FOCUS_ALL:
			if not b.has_meta(PadNav.LAST_META):
				return b
			if late == null:
				late = b
	return late


func _write_status() -> void:
	var top := front()
	for id: String in open:
		var line: Label = open[id].status
		var said: bool = open[id] == top and _note != ""
		line.text = _note if said else String(open[id].page.status_text())
		line.add_theme_color_override(&"font_color", BAD if said and _note_bad else TEXT)


# ------------------------------------------------------------------ building it

## The desktop without the taskbar.
static func room() -> Vector2:
	return Vector2(SCREEN.x, SCREEN.y - BAR)


func _forget() -> void:
	open = {}
	_order = []
	_windows = null
	_box = null
	_menu = null
	_tip_for = null
	_tip_left = 0.0
	_tray_shows = ""
	_cards_show = ""
	_picked_icon = ""


func _build() -> void:
	if root != null and is_instance_valid(root):
		view.remove_child(root)
		root.queue_free()
	_forget()
	_theme = _make_theme()
	root = Control.new()
	root.name = "Desk"
	root.theme = _theme
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	root.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	root.position = Vector2.ZERO
	root.size = Vector2(SCREEN)
	var ears := Ears.new()
	ears.name = "Ears"
	ears.os = self
	root.add_child(ears)
	_build_desktop()
	_windows = _layer("Windows", room())
	_build_bar()
	_over = _layer("Over", Vector2(SCREEN))
	_build_launcher()
	_lost = _make_box("netlost", "No answer", "The line is dead quiet. Nothing is lost.", [["Try again", ask.bind("ping")],
		["Leave", leave_asked.emit]])
	_lost.name = "Lost"
	_lost.visible = false
	_build_tip()
	_build_boot()
	_saver = _new_saver(device, "", Vector2(SCREEN))
	_saver.visible = false
	root.add_child(_saver)
	var glass: Control = _decor.Glass.new()
	glass.size = Vector2(SCREEN)
	root.add_child(glass)
	_pointer = Pointer.new()
	root.add_child(_pointer)
	view.add_child(root)
	_fill_tray()
	_fill_cards()


func _layer(node_name: String, size_of: Vector2) -> Control:
	var layer := Control.new()
	layer.name = node_name
	layer.size = size_of
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(layer)
	return layer


func _build_desktop() -> void:
	var back := _rect("Back", Rect2(Vector2.ZERO, Vector2(SCREEN)), look["desktop"])
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	back.set_meta(PadNav.SKIP_META, true)
	back.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			_pick_icon(""))
	root.add_child(back)
	var wall: Control = _decor.Wall.new()
	wall.name = "Wall"
	wall.set(&"device", device)
	wall.set(&"look", look)
	wall.set(&"type", font("main"))
	wall.size = room()
	root.add_child(wall)
	_desktop = VBoxContainer.new()
	_desktop.name = "Desktop"
	_desktop.position = Vector2(6, 8)
	_desktop.add_theme_constant_override(&"separation", 4)
	root.add_child(_desktop)
	_fill_desktop()
	_cards = Control.new()
	_cards.name = "Cards"
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_cards)
	_about = label("", 16, look["bar_text"])
	_about.name = "About"
	_about.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_about.clip_text = true
	_about.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_about.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.8))
	_about.position = Vector2(SCREEN.x - 576, room().y - 70)
	_about.size = Vector2(560, 62)
	root.add_child(_about)
	_write_about()


## The corner of the desktop: the system, the day with its weather, and the Herald's front page or a word from KASTEL.
func _write_about() -> void:
	if _about == null or not is_instance_valid(_about):
		return
	var day: String = "Brookhatten, " + _cdate().today("day %d" % GameState.day)
	var sky := get_node_or_null(^"/root/Weather")
	if sky != null and bool(sky.get(&"enabled")) and sky.has_method(&"state_name"):
		day += ", %s" % String(sky.call(&"state_name"))
	var news := String(state.get("news", ""))
	var words := "The Herald: %s" % news if news != "" else ("KASTEL says: %s" % _tip_of_the_day if device == "nodeos" else "")
	_about.text = "%s\n%s\n%s" % [DEVICES[device]["os"], day, words]


## The cards at the right of the desktop. Made anew only when there are others; new numbers are written on those there.
func _fill_cards() -> void:
	var all: Array = _decor.cards(device, state, programs_on())
	if _cards == null or str(all) == _cards_show:
		return
	_cards_show = str(all)
	var shape := str(all.map(func(row: Dictionary) -> String: return "%s %d" % [row["opens"], (row["lines"] as Array).size()]))
	if String(_cards.get_meta(&"shape", "")) == shape:
		for i: int in all.size():
			_write_card(_cards.get_child(i) as Button, all[i])
		return
	_cards.set_meta(&"shape", shape)
	for child: Node in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	var top := 16.0
	var faces := {"note": [Color("f4e27a"), Color("3a2a10")], "job": [Color("c9b48a"), Color("2a1c08")],
		"console": [Color("051413"), Color("58d8a0")], "receipt": [Color("f3efe2"), Color("1c2c40")]}
	for i: int in all.size():
		var row: Dictionary = all[i]
		var kind := String(row["kind"])
		var card: Button = _decor.Card.new()
		card.name = "Card%d" % i
		card.set(&"kind", kind)
		card.set(&"face", faces[kind][0])
		card.set(&"ink", faces[kind][1])
		card.set(&"type", font("terminal" if kind == "console" else "main"))
		for part: StringName in [&"normal", &"hover", &"pressed", &"disabled"]:
			card.add_theme_stylebox_override(part, StyleBoxEmpty.new())
		card.position = Vector2(SCREEN.x - _decor.CARD_WIDE - 16.0, top)
		card.size = Vector2(_decor.CARD_WIDE, 36.0 + (row["lines"] as Array).size() * 19.0 + (46.0 if row.has("bars") else 0.0))
		top += card.size.y + 18.0
		var opens := String(row["opens"])
		card.pressed.connect(open_program.bind(opens))
		_cards.add_child(card)
		_write_card(card, row)


func _write_card(card: Button, row: Dictionary) -> void:
	card.set(&"head", String(row["head"]))
	card.set(&"lines", (row["lines"] as Array).duplicate(true))
	card.set(&"bars", row.get("bars", []))
	card.queue_redraw()
	if row.has("count"):
		_count_up(card, int(row["count"][0]), int(row["count"][1]))


## A sum on a card counts from what it was to what it is.
func _count_up(card: Button, line: int, to: int) -> void:
	var from := int(_counted.get(line, 0))
	_counted[line] = to
	if from == to or not lively():
		return
	var show_sum := func(v: float) -> void:
		var lines: Array = card.get(&"lines")
		lines[line][1] = GameState.format_money(roundi(v))
		card.queue_redraw()
	show_sum.call(float(from))
	card.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_method(show_sum, float(from), float(to), COUNT)


# ------------------------------------------------------------------ movements

## The game's own setting for lively menus: off means nothing here moves either.
func lively() -> bool:
	return Juicy.enabled()


func _task_rect(id: String) -> Rect2:
	var b := _tasks.get_node_or_null(NodePath("Task_" + id)) as Control
	var wide := 120.0 if b == null else b.size.x
	var at := TASKS.x + maxi(_order.find(id), 0) * (wide + 3.0)
	return Rect2(Vector2(minf(at, TASKS.y - wide), room().y), Vector2(wide, 28))


func _fade_in(c: Control) -> void:
	if lively():
		c.modulate.a = 0.0
		c.create_tween().tween_property(c, ^"modulate:a", 1.0, MOVE)


## A title bar that flies from one place to the other. The window itself is already there: nothing waits for it.
func _fly(from: Rect2, to: Rect2) -> void:
	if not lively():
		return
	var bar := _rect("Fly", Rect2(from.position, Vector2(from.size.x, 25)), look["bar_end"])
	bar.modulate.a = 0.75
	_over.add_child(bar)
	var t := bar.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(bar, ^"position", to.position, MOVE)
	t.tween_property(bar, ^"size", Vector2(to.size.x, 25), MOVE)
	t.tween_property(bar, ^"modulate:a", 0.0, MOVE).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(bar.queue_free)


## A menu comes `by` units from below (above when less than 0) to where it belongs.
func _slide(c: Control, by: float) -> void:
	if not lively():
		return
	var home_y := c.position.y
	if c.has_meta(&"home_y"):
		home_y = float(c.get_meta(&"home_y"))
	c.set_meta(&"home_y", home_y)
	c.position.y = home_y + by
	_fade_in(c)
	c.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_property(c, ^"position:y", home_y, MOVE)


## The old tube wakes: a bright line that opens.
func _power_on() -> void:
	if not lively():
		return
	var line := _rect("Power", Rect2(0, SCREEN.y * 0.5 - 2.0, SCREEN.x, 4), Color(0.9, 0.95, 1.0))
	root.add_child(line)
	var t := line.create_tween().set_parallel()
	t.tween_property(line, ^"position:y", 0.0, 0.18)
	t.tween_property(line, ^"size:y", float(SCREEN.y), 0.18)
	t.tween_property(line, ^"modulate:a", 0.0, 0.18)
	t.chain().tween_callback(line.queue_free)


func _new_saver(device_id: String, word: String, size_of: Vector2) -> Control:
	var saver: Control = _decor.Saver.new()
	saver.name = "Saver"
	saver.set(&"device", device_id)
	saver.set(&"look", (LOOKS[String(DEVICES[device_id]["look"])] as Dictionary).merged({"os": DEVICES[device_id]["os"]}))
	saver.set(&"type", font("main"))
	saver.set(&"terminal", font("terminal"))
	saver.set(&"word", word)
	saver.set(&"still", not lively())
	saver.size = size_of
	return saver


func _fill_desktop() -> void:
	for child: Node in _desktop.get_children():
		_desktop.remove_child(child)
		child.queue_free()
	for id: String in programs_on() + ["this"]:
		_desktop.add_child(_shortcut(id))
	_pick_icon("")


## An icon on the desktop. The mouse selects with one click and opens with the next; Enter and the controller open at once.
func _shortcut(id: String) -> Button:
	var b := Button.new()
	b.name = "Shortcut_" + id
	b.custom_minimum_size = ICON
	b.focus_mode = Control.FOCUS_ALL
	for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		b.add_theme_stylebox_override(part, StyleBoxEmpty.new())
	b.gui_input.connect(func(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.pressed:
			_icon_mouse = not Pad.nav_active())
	b.pressed.connect(func() -> void:
		var by_mouse := _icon_mouse
		_icon_mouse = false
		if by_mouse and _picked_icon != id:
			_pick_icon(id)
		else:
			_pick_icon(id)
			open_program(id))
	var picture := TextureRect.new()
	picture.texture = icon(id, 32)
	picture.position = Vector2((ICON.x - 32.0) * 0.5, 6)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(picture)
	var words := label(String(_row_of(id)["title"]), 15, LIGHT)
	words.name = "Words"
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_theme_constant_override(&"line_spacing", -3)
	words.max_lines_visible = 2
	words.position = Vector2(2, 42)
	words.custom_minimum_size = Vector2(ICON.x - 4, 20)
	b.add_child(words)
	return b


func _pick_icon(id: String) -> void:
	_picked_icon = id
	for node: Node in _desktop.get_children():
		var on := String(node.name) == "Shortcut_" + id
		var words := node.get_node(^"Words") as Label
		words.add_theme_color_override(&"font_color", look["accent_text"] if on else LIGHT)
		words.add_theme_stylebox_override(&"normal", flat(look["accent"]) if on else StyleBoxEmpty.new())
		(node.get_child(0) as CanvasItem).modulate = (look["accent"] as Color).lightened(0.3) if on else Color.WHITE


# ------------------------------------------------------------------ the taskbar

func _build_bar() -> void:
	var bar := Panel.new()
	bar.name = "Taskbar"
	bar.position = Vector2(0, room().y)
	bar.size = Vector2(SCREEN.x, BAR)
	bar.add_theme_stylebox_override(&"panel", bevel(PANEL, false))
	root.add_child(bar)
	_start = button(String(DEVICES[device].get("short", DEVICES[device]["os"])), toggle_launcher, Vector2(130, 28))
	_start.name = "Launcher"
	_start.position = Vector2(4, 4)
	_start.icon = icon(device, 16)
	_start.add_theme_stylebox_override(&"normal", bevel(look["accent"], false))
	_start.add_theme_stylebox_override(&"hover", bevel((look["accent"] as Color).lightened(0.2), false))
	_start.add_theme_stylebox_override(&"pressed", bevel(look["accent"], true))
	for key: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		_start.add_theme_color_override(key, look["accent_text"])
	tip(_start, "Programs, Ctrl+Space")
	bar.add_child(_start)
	_tasks = HBoxContainer.new()
	_tasks.name = "Tasks"
	_tasks.position = Vector2(TASKS.x, 4)
	_tasks.size = Vector2(TASKS.y - TASKS.x, 28)
	_tasks.add_theme_constant_override(&"separation", 3)
	bar.add_child(_tasks)
	var out := button("Leave", leave_asked.emit, Vector2(72, 28))
	out.name = "Leave"
	out.position = Vector2(SCREEN.x - 76, 4)
	out.set_meta(PadNav.LAST_META, true)
	tip(out, "Get up")
	bar.add_child(out)
	var field := PanelContainer.new()
	field.name = "Field"
	field.add_theme_stylebox_override(&"panel", thin(PANEL, true))
	field.position = Vector2(TASKS.y + 4, 4)
	field.size = Vector2(SCREEN.x - 80 - TASKS.y - 4, 28)
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(field)
	_tray = HBoxContainer.new()
	_tray.name = "Tray"
	_tray.alignment = BoxContainer.ALIGNMENT_END
	_tray.add_theme_constant_override(&"separation", 2)
	field.add_child(_tray)
	_clock = label(GameState.clock_string(), 17, TEXT)
	_clock.name = "Clock"
	_clock.custom_minimum_size = Vector2(56, 0)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_clock.add_theme_font_override(&"font", font("table"))
	_tray.add_child(_clock)


## One button for every open window, as wide as there is room for.
func _fill_tasks() -> void:
	for child: Node in _tasks.get_children():
		_tasks.remove_child(child)
		child.queue_free()
	var wide := minf(150.0, floorf((TASKS.y - TASKS.x) / maxf(_order.size(), 1.0)) - 3.0)
	for id: String in _order:
		var b := button(String(_row_of(id)["title"]), _press_task.bind(id), Vector2(wide, 28))
		b.name = "Task_" + id
		b.icon = icon(id, 16)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tip(b, b.text)
		_tasks.add_child(b)
	_paint_tasks()


func _paint_tasks() -> void:
	var top := program
	for b: Node in _tasks.get_children():
		if String(b.name) == "Task_" + top:
			(b as Button).add_theme_stylebox_override(&"normal", bevel(CONTENT, true))
		else:
			(b as Button).remove_theme_stylebox_override(&"normal")


## What is worth a look, from the numbers the server sent: [{icon, tip, opens}].
func signs() -> Array:
	var out: Array = []
	var row: Dictionary = DEVICES[device]
	if row.has("machines_in"):
		var stopped := 0
		var full := 0
		for one: Variant in state.get("rows", []):
			match String((one as Dictionary).get("status", "")):
				"full":
					full += 1
				"power", "off":
					stopped += 1
		if stopped > 0:
			out.append({"icon": "stop", "tip": "Machines stopped: %d" % stopped, "opens": row["machines_in"]})
		if full > 0:
			out.append({"icon": "full", "tip": "Trays full: %d" % full, "opens": row["machines_in"]})
	if row.has("bills_in"):
		var bills: Variant = (state.get("hearth", {}) as Dictionary).get("bills")
		if bills is Dictionary and int((bills as Dictionary).get("total", 0)) > 0:
			out.append({"icon": "bills", "tip": "Bills: %s to pay" % GameState.format_money(int(bills["total"])),
				"opens": row["bills_in"]})
	if row.has("deals_in"):
		var deals: Variant = (state.get("ledger", {}) as Dictionary).get("deals")
		var waiting := 0
		for c: Variant in (deals as Dictionary).get("rows", []) if deals is Dictionary else []:
			if String(c.get("state", "")) == "open" and bool(c.get("may", false)) and not bool(c.get("mine", false)):
				waiting += 1
		if waiting > 0:
			out.append({"icon": "contracts", "tip": "Contracts to answer: %d" % waiting, "opens": row["deals_in"]})
	return out


func _fill_tray() -> void:
	var all := signs()
	var lost: bool = _lost != null and _lost.visible
	all.append({"icon": "netlost" if lost else "net", "tip": "No answer" if lost else "Connected", "opens": "this"})
	if str(all) == _tray_shows:
		return
	_tray_shows = str(all)
	for child: Node in _tray.get_children():
		if child != _clock:
			_tray.remove_child(child)
			child.queue_free()
	for i: int in all.size():
		var sign_row: Dictionary = all[i]
		var b := button("", open_program.bind(String(sign_row["opens"])), Vector2(22, 22))
		b.name = "Sign_" + String(sign_row["icon"])
		b.icon = icon(String(sign_row["icon"]), 16)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.focus_mode = Control.FOCUS_NONE
		for part: StringName in [&"normal", &"hover", &"pressed"]:
			var box := StyleBoxFlat.new()
			box.bg_color = CONTENT if part != &"normal" else Color.TRANSPARENT
			box.set_content_margin_all(2)
			b.add_theme_stylebox_override(part, box)
		tip(b, String(sign_row["tip"]))
		_tray.add_child(b)
		_tray.move_child(b, i)


# ------------------------------------------------------------------ the start menu

func _build_launcher() -> void:
	_launcher = Panel.new()
	_launcher.name = "LauncherPanel"
	_launcher.position = Vector2(2, room().y - LAUNCHER.y)
	_launcher.size = LAUNCHER
	_launcher.add_theme_stylebox_override(&"panel", bevel(PANEL, false))
	_launcher.visible = false
	_launcher.set_meta(PadNav.MODAL_META, true)
	_over.add_child(_launcher)
	var banner := Banner.new()
	banner.text = String(DEVICES[device]["os"])
	banner.type = font("main")
	banner.from = look["bar"]
	banner.to = look["bar_end"]
	banner.ink = look["bar_text"]
	banner.position = Vector2(3, 3)
	banner.size = Vector2(BANNER - 4, LAUNCHER.y - 6)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_launcher.add_child(banner)
	var left := BANNER + 4
	_search = LineEdit.new()
	_search.name = "Search"
	_search.placeholder_text = "Find a program"
	_search.position = Vector2(left, 8)
	_search.size = Vector2(220, 34)
	_search.max_length = 32
	_search.context_menu_enabled = false
	_search.text_changed.connect(_fill_launcher)
	_search.text_submitted.connect(func(_text: String) -> void:
		var first := _first_button(_found)
		if first != null:
			first.pressed.emit())
	_launcher.add_child(_search)
	var scroll := ScrollContainer.new()
	scroll.name = "Found"
	scroll.position = Vector2(left, 48)
	scroll.size = Vector2(220, LAUNCHER.y - 56)   # six rows of 40
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_launcher.add_child(scroll)
	_found = VBoxContainer.new()
	_found.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_found.add_theme_constant_override(&"separation", 0)
	scroll.add_child(_found)
	var side := Panel.new()
	side.name = "Right"
	side.add_theme_stylebox_override(&"panel", thin(look["accent"], true))
	side.position = Vector2(left + 226, 8)
	side.size = Vector2(LAUNCHER.x - left - 234, LAUNCHER.y - 16)
	_launcher.add_child(side)
	var where := label("", 16, look["accent_text"])
	where.name = "Where"
	where.position = Vector2(10, 8)
	where.size = Vector2(side.size.x - 20, 64)
	where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	where.max_lines_visible = 3
	where.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	side.add_child(where)
	var at := 84.0
	for row: Array in [["Row_this", "This Computer", "this", open_program.bind("this")],
			["Row_help", "Help", "help", open_program.bind("help")], ["LeaveRow", "Log off", "leave", leave_asked.emit]]:
		if String(row[0]) == "LeaveRow":
			at = side.size.y - 42.0
		var b := _menu_row(String(row[1]), String(row[2]), row[3], 36)
		b.name = String(row[0])
		b.position = Vector2(4, at)
		b.size = Vector2(side.size.x - 8, 36)
		if String(row[0]) == "LeaveRow":
			b.set_meta(PadNav.LAST_META, true)
		side.add_child(b)
		at += 38.0


## A line of a menu: flat, coloured under the mouse.
func _menu_row(text: String, picture: String, on_press: Callable, high: int) -> Button:
	var b := button(text, on_press, Vector2(0, high))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if picture != "":
		b.icon = icon(picture, 32 if high >= 40 else 16)
	for part: StringName in [&"normal", &"hover", &"pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color.TRANSPARENT if part == &"normal" else look["bar"]
		box.content_margin_left = 8
		box.content_margin_right = 6
		b.add_theme_stylebox_override(part, box)
	b.add_theme_constant_override(&"h_separation", 8)
	b.add_theme_color_override(&"font_hover_color", look["bar_text"])
	b.add_theme_color_override(&"font_pressed_color", look["bar_text"])
	return b


## The programs that match, the last used first.
func _fill_launcher(text: String) -> void:
	for child: Node in _found.get_children():
		_found.remove_child(child)
		child.queue_free()
	(_launcher.get_node(^"Right/Where") as Label).text = String(state.get("home", ""))
	var ids := matches(device, text, _recent).filter(func(id: String) -> bool: return programs_on().has(id))
	for id: String in ids:
		var b := _menu_row(String(PROGRAMS[id]["title"]), id, open_program.bind(id), 40)
		b.name = "Row_" + id
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_found.add_child(b)
	if ids.is_empty():
		_found.add_child(label("Not on this one", 16, TEXT_OFF))


static func matches(device_id: String, text: String, recent: Array) -> Array:
	var want := text.strip_edges().to_lower()
	var ids: Array = []
	for id: Variant in recent + (DEVICES[device_id]["programs"] as Array):
		var row: Dictionary = PROGRAMS[String(id)]
		var hay := (String(row["title"]) + " " + String(row["words"])).to_lower()
		if not ids.has(String(id)) and (want == "" or hay.contains(want)):
			ids.append(String(id))
	return ids


# ------------------------------------------------------------------ boxes, menus and tool tips

## A message box in front of everything until it is answered. kind: "info", "ask", "warn" or "error".
## buttons: [[text, what it does]], the first has the focus.
func message(kind: String, heading: String, text: String, buttons: Array = [["OK", Callable()]]) -> void:
	if not live:
		return
	_shut_box()
	_shut_menu()
	hide_tip()
	_box = _make_box(kind, heading, text, buttons)
	_box.name = "Box"
	_fade_in(_box)
	Sfx.play_ui(&"ui_error" if kind == "error" else &"ui_open", SOUND)
	var first := _first_button(_box)
	if first != null:
		first.grab_focus()


func _shut_box() -> void:
	if _box == null:
		return
	_box.visible = false
	_box.queue_free()
	_box.name = "Shut"
	_box = null
	if front() != null:
		_focus_window(front())
	else:
		_focus_desktop()


func _make_box(kind: String, heading: String, text: String, buttons: Array) -> Control:
	var cover := Control.new()   # nothing behind it can be clicked
	cover.size = Vector2(SCREEN)
	cover.set_meta(PadNav.SKIP_META, true)
	_over.add_child(cover)
	var panel := Panel.new()
	panel.name = "Panel"
	panel.size = BOX
	panel.position = ((room() - BOX) * 0.5).floor()
	panel.add_theme_stylebox_override(&"panel", bevel(PANEL, false))
	panel.set_meta(PadNav.MODAL_META, true)
	cover.add_child(panel)
	panel.add_child(_rect("Strip", Rect2(3, 3, BOX.x - 6, 25), look["bar"]))
	var top := label(heading, 16, look["bar_text"])
	top.position = Vector2(12, 3)
	top.size = Vector2(BOX.x - 24, 25)
	top.clip_text = true
	top.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(top)
	var picture := TextureRect.new()
	picture.texture = icon(kind, 32)
	picture.position = Vector2(18, 48)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(picture)
	var words := label(text, 16, TEXT)
	words.name = "Words"
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.max_lines_visible = 4
	words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.position = Vector2(66, 40)
	words.size = Vector2(BOX.x - 82, 82)
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(words)
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override(&"separation", 10)
	line.position = Vector2(10, BOX.y - 48)
	line.size = Vector2(BOX.x - 20, 36)
	panel.add_child(line)
	for i: int in buttons.size():
		var work: Callable = buttons[i][1]
		var b := button(String(buttons[i][0]), Callable(), Vector2(110, 36))
		b.pressed.connect(func() -> void:
			if cover == _box:
				_shut_box()
			if work.is_valid():
				work.call())
		b.name = "Answer%d" % i
		line.add_child(b)
	return cover


## The list under a drop down. options: [[id, text]].
func _open_menu(under: Control, options: Array, now: String, on_pick: Callable) -> void:
	_shut_menu()
	hide_tip()
	var row_high := 30.0
	_menu = Panel.new()
	_menu.name = "Menu"
	_menu.size = Vector2(under.size.x, options.size() * row_high + 6.0)
	_menu.add_theme_stylebox_override(&"panel", thin(CONTENT, false))
	_menu.set_meta(PadNav.MODAL_META, true)
	var from := under.get_global_rect()
	_menu.position = Vector2(from.position.x, from.end.y)
	if _menu.position.y + _menu.size.y > SCREEN.y:
		_menu.position.y = maxf(from.position.y - _menu.size.y, 0.0)
	_over.add_child(_menu)
	for i: int in options.size():
		var id := String(options[i][0])
		var b := _menu_row(String(options[i][1]), "", Callable(), int(row_high))
		b.pressed.connect(func() -> void:
			_shut_menu()
			under.grab_focus()
			on_pick.call(id))
		b.name = "Pick_" + id
		b.position = Vector2(3, 3 + i * row_high)
		b.size = Vector2(_menu.size.x - 6, row_high)
		_menu.add_child(b)
		if id == now or i == 0:
			b.grab_focus()
	_slide(_menu, -8.0)


func _shut_menu() -> void:
	if _menu == null:
		return
	_menu.visible = false
	_menu.name = "Shut"
	_menu.queue_free()
	_menu = null


func _build_tip() -> void:
	_tip = label("", 15, TEXT)
	_tip.name = "Tip"
	var box := StyleBoxFlat.new()
	box.bg_color = Color("fdf8d8")
	box.border_color = DARK
	box.set_border_width_all(1)
	box.content_margin_left = 5
	box.content_margin_right = 5
	_tip.add_theme_stylebox_override(&"normal", box)
	_tip.visible = false
	_over.add_child(_tip)


## Words that show when the mouse rests on a control.
func tip(on: Control, text: String) -> void:
	on.set_meta(&"hood_rp_tip", text)
	on.mouse_entered.connect(func() -> void:
		_tip_for = on
		_tip_left = TIP_AFTER)
	on.mouse_exited.connect(func() -> void:
		if _tip_for == on:
			hide_tip())


func hide_tip() -> void:
	_tip_for = null
	_tip_left = 0.0
	if _tip != null and is_instance_valid(_tip):
		_tip.visible = false


func _show_tip() -> void:
	if _tip_for == null or not is_instance_valid(_tip_for) or not _tip_for.is_visible_in_tree():
		return
	_tip.text = String(_tip_for.get_meta(&"hood_rp_tip", ""))
	_tip.reset_size()
	var from := _tip_for.get_global_rect()
	var at := Vector2(from.position.x, from.end.y + 4.0)
	if at.y + _tip.size.y > SCREEN.y:
		at.y = from.position.y - _tip.size.y - 4.0
	_tip.position = at.clamp(Vector2.ZERO, Vector2(SCREEN) - _tip.size).floor()
	_tip.visible = _tip.text != ""


# ------------------------------------------------------------------ the start screen and logging on

func _build_boot() -> void:
	_boot = ColorRect.new()
	_boot.name = "Boot"
	(_boot as ColorRect).color = look["bar"]
	_boot.size = Vector2(SCREEN)
	_boot.mouse_filter = Control.MOUSE_FILTER_STOP
	_boot.set_meta(PadNav.SKIP_META, true)
	_boot.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			skip_boot())
	_boot.visible = false
	root.add_child(_boot)
	var splash := Control.new()
	splash.name = "Splash"
	splash.size = Vector2(SCREEN)
	splash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boot.add_child(splash)
	var emblem := TextureRect.new()
	emblem.texture = icon(device, 96)
	emblem.position = Vector2((SCREEN.x - 96) * 0.5, 130)
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	splash.add_child(emblem)
	for row: Array in [["Name", String(DEVICES[device]["os"]), 48, 240.0, "main"], ["What", String(DEVICES[device]["about"]), 22, 300.0, "main"],
			["Lines", "", 22, 440.0, "terminal"]]:
		var l := label(String(row[1]), int(row[2]), look["bar_text"])
		l.name = String(row[0])
		l.add_theme_font_override(&"font", font(String(row[4])))
		l.position = Vector2(40, float(row[3]))
		l.size = Vector2(SCREEN.x - 80, 30)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		splash.add_child(l)
	_boot_bar = progress(Vector2(280, 20))
	_boot_bar.name = "BootBar"
	_boot_bar.position = Vector2((SCREEN.x - 280) * 0.5, 370)
	_boot_bar.max_value = BOOT_SECONDS
	splash.add_child(_boot_bar)
	_build_log_on()


func _build_log_on() -> void:
	_log_on = Panel.new()
	_log_on.name = "LogOnBox"
	_log_on.size = Vector2(400, 214)
	_log_on.position = ((Vector2(SCREEN) - _log_on.size) * 0.5).floor()
	_log_on.add_theme_stylebox_override(&"panel", bevel(PANEL, false))
	_log_on.visible = false
	_boot.add_child(_log_on)
	_log_on.add_child(_rect("Strip", Rect2(3, 3, 394, 25), look["bar_end"]))
	var heading := label("Log on to %s" % String(DEVICES[device]["os"]), 16, LIGHT)
	heading.position = Vector2(12, 3)
	heading.size = Vector2(376, 25)
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_log_on.add_child(heading)
	var picture := TextureRect.new()
	picture.texture = icon(device, 64)
	picture.position = Vector2(22, 52)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log_on.add_child(picture)
	var where := label("", 20, TEXT)
	where.name = "Where"
	where.position = Vector2(104, 48)
	where.size = Vector2(280, 52)
	where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	where.max_lines_visible = 2
	where.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_log_on.add_child(where)
	var how := label("Press Enter to log on", 16, TEXT_OFF)
	how.position = Vector2(104, 112)
	how.size = Vector2(280, 24)
	_log_on.add_child(how)
	var last := label("", 15, TEXT_OFF)
	last.name = "Last"
	last.position = Vector2(104, 132)
	last.size = Vector2(280, 22)
	_log_on.add_child(last)
	for row: Array in [["LogOn", "Log on", skip_boot, 130.0], ["NotNow", "Leave", leave_asked.emit, 264.0]]:
		var b := button(String(row[1]), row[2], Vector2(120, 38))
		b.name = String(row[0])
		b.position = Vector2(float(row[3]), 160)
		_log_on.add_child(b)


## The lines say what the server really sent: the home, its racks and machines, or the shop.
func _show_boot() -> void:
	var lines := _boot.get_node(^"Splash/Lines") as Label
	var what := "Shop" if device == "ledgerline" else "Home"
	lines.text = "%s: %s" % [what, String(state.get("home", "")).left(48)]
	if device == "ledgerline":
		lines.text += "\nPrograms: %d" % programs_on().size()
	else:
		lines.text += "\nRacks: %d    Machines: %d" % [int(state.get("racks", 0)), (state.get("rows", []) as Array).size()]
	lines.text += "\n\nClick to skip"
	(_log_on.get_node(^"Where") as Label).text = String(state.get("home", ""))
	(_log_on.get_node(^"Last") as Label).text = "Last used: %s" % last_used() if last_used() != "" else ""
	_boot_left = BOOT_SECONDS
	_boot_bar.value = 0.0
	_boot.visible = true


## The start screen is through: who sits here logs on.
func _ask_log_on() -> void:
	(_boot.get_node(^"Splash") as Control).visible = false
	_log_on.visible = true
	(_log_on.get_node(^"LogOn") as Button).grab_focus()


# ------------------------------------------------------------------ pieces for programs

func button(text: String, on_press: Callable, size_min := Vector2(120, 38)) -> Button:
	return _dress(Button.new(), text, on_press, size_min)


func _dress(b: Button, text: String, on_press: Callable, size_min: Vector2) -> Button:
	b.text = text
	b.custom_minimum_size = size_min
	b.size = size_min
	b.focus_mode = Control.FOCUS_ALL
	b.clip_text = true
	b.button_down.connect(func() -> void: Sfx.play_ui(&"ui_phone_click", CLICK))
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


## A button with a drawn mark (computer/classic/glyphs.gd Mark).
func mark_button(mark: String, on_press: Callable, size_min: Vector2, text := "") -> Button:
	var b: Button = _glyphs.Mark.new()
	b.set(&"mark", mark)
	return _dress(b, text, on_press, size_min)


## A check box with its words. tick() sets it; a press only calls `on_press`.
func check(text: String, on_press: Callable, size_min := Vector2(120, 32)) -> Button:
	var b := mark_button("check", on_press, size_min, text)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for part: StringName in [&"normal", &"hover", &"pressed", &"disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = PANEL.lightened(0.5) if part == &"hover" else Color.TRANSPARENT
		box.content_margin_left = 28
		b.add_theme_stylebox_override(part, box)
	return b


func tick(box: Button, on: bool) -> void:
	if bool(box.get(&"on")) != on:
		box.set(&"on", on)
		box.queue_redraw()


## A field that opens a list to pick from. options: [[id, text]]; `on_pick` gets the id.
func drop(options: Array, now: String, on_pick: Callable, wide := 150) -> Button:
	var b := mark_button("drop", Callable(), Vector2(wide, 34))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_stylebox_override(&"normal", bevel(LIGHT, true))
	b.add_theme_stylebox_override(&"hover", bevel(CONTENT_ALT, true))
	b.set_meta(&"now", now)
	for option: Array in options:
		if String(option[0]) == now:
			b.text = String(option[1])
	b.pressed.connect(func() -> void:
		_open_menu(b, options, String(b.get_meta(&"now")), func(id: String) -> void:
			b.set_meta(&"now", id)
			for option: Array in options:
				if String(option[0]) == id:
					b.text = String(option[1])
			on_pick.call(id)))
	return b


## One button of a row of tabs; lit: the open one.
func light_tab(b: Button, lit: bool) -> void:
	if lit:
		b.add_theme_stylebox_override(&"normal", bevel(look["accent"], true))
		b.add_theme_stylebox_override(&"hover", bevel(look["accent"], true))
	else:
		b.remove_theme_stylebox_override(&"normal")
		b.remove_theme_stylebox_override(&"hover")


## Tabs: a row of buttons "Tab_<id>" of which one is lit. options: [[id, text]]; `on_pick` gets the id.
func tabs(options: Array, now: String, on_pick: Callable) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.name = "Tabs"
	line.add_theme_constant_override(&"separation", 2)
	for option: Array in options:
		var id := String(option[0])
		var b := button(String(option[1]), Callable(), Vector2(112, 34))
		b.name = "Tab_" + id
		b.pressed.connect(func() -> void:
			for other: Node in line.get_children():
				light_tab(other as Button, other == b)
			on_pick.call(id))
		light_tab(b, id == now)
		line.add_child(b)
	return line


## A frame with a title round whatever is put in it.
func group(text: String) -> MarginContainer:
	var g := Group.new()
	g.text = text
	g.type = font("main")
	g.face = PANEL
	g.ink = TEXT
	g.add_theme_constant_override(&"margin_left", 10)
	g.add_theme_constant_override(&"margin_right", 10)
	g.add_theme_constant_override(&"margin_top", 22)
	g.add_theme_constant_override(&"margin_bottom", 8)
	return g


## The phone's graph of a number (views/phone_chart.gd) in a black sunk field. Only for numbers this player may know: the
## server checks that again and otherwise there is "No history yet".
func graph(key: String, opts: Dictionary) -> Control:
	var field := PanelContainer.new()
	field.name = "Graph"
	field.size_flags_vertical = Control.SIZE_EXPAND_FILL
	field.add_theme_stylebox_override(&"panel", bevel(Color.BLACK, true))
	var rows: GDScript = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	field.add_child(rows.chart(key, opts))
	return field


func progress(size_min := Vector2(200, 24)) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.name = "Bar"
	bar.show_percentage = false
	bar.step = 0.01
	bar.custom_minimum_size = size_min
	bar.size = size_min
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override(&"background", bevel(CONTENT, true))
	bar.add_theme_stylebox_override(&"fill", _blocks())
	return bar


func icon(id: String, px := 32) -> Texture2D:
	return _glyphs.icon(id, px)


func label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override(&"font_size", font_size)
	l.add_theme_color_override(&"font_color", color)
	return l


func font(which: String) -> Font:
	if _fonts.has(which):
		return _fonts[which]
	var path := (get_script() as Script).resource_path.get_base_dir().get_base_dir() \
		.path_join("assets/fonts").path_join(String(FONTS[which]))
	var out: Font = UITheme.font_body()
	var ok := false
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() > 0:
		var file := FontFile.new()
		file.data = bytes
		ok = file.get_font_name() != ""
		if ok:
			out = file
	if not ok:
		hood.log_info("computers: font %s did not load, using the game's" % String(FONTS[which]), "hood_rp")
	_fonts[which] = out
	return out


## The old desktop look: an edge of two single pixels, light from the top left; sunk the other way round.
func bevel(face: Color, sunk: bool) -> StyleBoxTexture:
	return _edged(face, sunk, 2)


## The same with one pixel, for quiet fields.
func thin(face: Color, sunk: bool) -> StyleBoxTexture:
	return _edged(face, sunk, 1)


func _edged(face: Color, sunk: bool, deep: int) -> StyleBoxTexture:
	var key := "%s|%s|%d" % [face.to_html(), sunk, deep]
	if _styles.has(key):
		return _styles[key]
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(face)
	var lit := [LIGHT, face.lightened(0.3)]
	var dim := [DARK, SHADE] if deep == 2 else [SHADE]
	if sunk:
		lit = [SHADE, DARK]
		dim = [LIGHT, face]
	for edge: int in deep:
		for i: int in range(edge, 12 - edge):
			img.set_pixel(i, 11 - edge, dim[edge])
			img.set_pixel(11 - edge, i, dim[edge])
		for i: int in range(edge, 11 - edge):
			img.set_pixel(i, edge, lit[edge])
			img.set_pixel(edge, i, lit[edge])
	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(img)
	box.set_texture_margin_all(3)
	var push := 1.0 if sunk else 0.0   # what is pressed moves a pixel
	box.content_margin_left = 8 + push
	box.content_margin_right = 8 - push
	box.content_margin_top = 3 + push
	box.content_margin_bottom = 3 - push
	_styles[key] = box
	return box


## A plain coloured box. Shared: don't change the one you get.
func flat(color: Color) -> StyleBoxFlat:
	var key := "flat|" + color.to_html()
	if not _styles.has(key):
		var box := StyleBoxFlat.new()
		box.bg_color = color
		_styles[key] = box
	return _styles[key]


## The blocks of a progress bar.
func _blocks() -> StyleBoxTexture:
	var img := Image.create(12, 14, false, Image.FORMAT_RGBA8)   # with the bar's edge left free above and below
	img.fill(Color.TRANSPARENT)
	img.fill_rect(Rect2i(3, 3, 9, 8), look["accent"])
	img.fill_rect(Rect2i(3, 3, 9, 1), (look["accent"] as Color).lightened(0.35))
	img.fill_rect(Rect2i(3, 10, 9, 1), (look["accent"] as Color).darkened(0.25))
	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(img)
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.texture_margin_top = 4
	box.texture_margin_bottom = 4
	return box


func _outline() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color.TRANSPARENT
	box.draw_center = false
	box.set_border_width_all(2)
	box.border_color = look["focus"]
	return box


func _rect(node_name: String, at: Rect2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.name = node_name
	r.position = at.position
	r.size = at.size
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font("main")
	t.default_font_size = 16
	t.set_stylebox(&"normal", &"Button", bevel(PANEL, false))
	t.set_stylebox(&"hover", &"Button", bevel(PANEL.lightened(0.45), false))
	t.set_stylebox(&"pressed", &"Button", bevel(PANEL.darkened(0.1), true))
	t.set_stylebox(&"hover_pressed", &"Button", bevel(PANEL.lightened(0.2), true))
	t.set_stylebox(&"disabled", &"Button", bevel(PANEL, false))
	t.set_stylebox(&"focus", &"Button", _outline())
	for key: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color",
			&"font_hover_pressed_color"]:
		t.set_color(key, &"Button", TEXT)
	t.set_color(&"font_disabled_color", &"Button", TEXT_OFF)
	t.set_stylebox(&"normal", &"LineEdit", bevel(LIGHT, true))
	t.set_stylebox(&"focus", &"LineEdit", _outline())
	t.set_color(&"font_color", &"LineEdit", TEXT)
	t.set_color(&"font_placeholder_color", &"LineEdit", TEXT_OFF)
	t.set_color(&"caret_color", &"LineEdit", TEXT)
	t.set_color(&"font_color", &"Label", TEXT)
	t.set_stylebox(&"panel", &"ScrollContainer", StyleBoxEmpty.new())
	t.set_stylebox(&"scroll", &"VScrollBar", flat(PANEL.lightened(0.5)))
	for row: Array in [[&"increment", true], [&"decrement", false]]:
		for state_name: String in ["", "_highlight", "_pressed"]:
			t.set_icon(StringName(String(row[0]) + state_name), &"VScrollBar", _arrow(bool(row[1]), state_name == "_pressed"))
	for key: StringName in [&"grabber", &"grabber_highlight", &"grabber_pressed"]:
		t.set_stylebox(key, &"VScrollBar", bevel(PANEL, false))
	return t


## The button at either end of a scroll bar.
func _arrow(down: bool, sunk: bool) -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(PANEL)
	for i: int in 16:
		img.set_pixel(i, 0, SHADE if sunk else LIGHT)
		img.set_pixel(0, i, SHADE if sunk else LIGHT)
		img.set_pixel(i, 15, LIGHT if sunk else DARK)
		img.set_pixel(15, i, LIGHT if sunk else DARK)
	for i: int in 4:
		img.fill_rect(Rect2i(4 + i, (6 + i) if down else (9 - i), 8 - i * 2, 1), TEXT)
	return ImageTexture.create_from_image(img)


# ------------------------------------------------------------------ the pictures of a resting monitor

## What the monitor shows when nobody here sits at it (busy: somebody does), and while this player looks away: one picture
## of the screensaver, shared by all monitors of a kind. step_idle() moves it on.
func idle_texture(device_id: String, busy: bool) -> Texture2D:
	if not DEVICES.has(device_id):
		return null
	var key := "%s|%s" % [device_id, busy]
	if not _idle.has(key):
		var small := SubViewport.new()
		small.name = "Idle"
		small.size = IDLE_SIZE
		small.disable_3d = true
		small.render_target_update_mode = SubViewport.UPDATE_DISABLED
		small.add_child(_new_saver(device_id, "IN USE" if busy else "READY", Vector2(IDLE_SIZE)))
		add_child(small)
		_idle[key] = small
		small.render_target_update_mode = SubViewport.UPDATE_ONCE
	return (_idle[key] as SubViewport).get_texture()


## A monitor of this kind is close to this player: its picture moves on by `seconds` and is painted once.
func step_idle(device_id: String, busy: bool, seconds: float) -> void:
	var small: SubViewport = _idle.get("%s|%s" % [device_id, busy])
	if small != null and lively():
		small.get_node(^"Saver").call(&"step", seconds)
		small.render_target_update_mode = SubViewport.UPDATE_ONCE


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
