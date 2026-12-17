extends Node
## J56: the desktop of our in-world computers. One 800 x 600 shell for every device: a desktop with shortcuts, one
## program at a time (always maximised), a taskbar, and a launcher with search. A device only brings a look and a list
## of programs (DEVICES, LOOKS, PROGRAMS). Copyright (c) 2026 Rekington. See docs/computers.md.
##
## It draws into a SubViewport (`view`) and knows nothing of the world: parts/computer_screen.gd puts that picture on
## the monitor and computer/computer_window.gd brings the mouse and the keys. Nothing is drawn while nobody here uses a
## computer (the view's updates are off), and nothing runs until a server of ours opens one.
##
## A new device: a row in DEVICES here and in computer/computer_item.gd (both copies). A new program: a row in PROGRAMS
## and its script: a Control with setup(os, page), fill_toolbar(box), refresh(state) and status_text().
##
## Fonts (SIL OFL 1.1, assets/fonts with their licences): Pixelify Sans for everything, IBM Plex Mono for tables and
## numbers, VT323 for terminal lines. A font that does not load is replaced by the game's own.

signal leave_asked                             # the Leave buttons
signal asked(op: String, data: Dictionary)     # a program wants something from the server
signal paying(channel: String, data: Dictionary)   # a message of the phone's own went out (see pay)

const META := &"hood_rp_computer_os"
const SCREEN := Vector2i(800, 600)
const IDLE_SIZE := Vector2i(400, 300)
const BAR := 40            # taskbar height
const TITLE := 30
const TOOLBAR := 46        # 38 high buttons with their margin
const STATUS := 24
const MARGIN := 12
const LAUNCHER := Vector2(280, 340)
const SHORTCUTS := 6
const BOOT_SECONDS := 1.1
const FONTS := {"main": "PixelifySans.ttf", "table": "IBMPlexMono-Regular.ttf", "terminal": "VT323-Regular.ttf"}

const PANEL := Color("c0c0c0")
const LIGHT := Color("ffffff")
const DARK := Color("555555")
const CONTENT := Color("e6e6e6")
const CONTENT_ALT := Color("d8d8d8")
const TEXT := Color("151515")
const TEXT_OFF := Color("666666")
const GOOD := Color("1d5c2a")
const BAD := Color("8c1c13")

## desktop: behind everything. bar / bar_text: title bars, boot and idle pictures. accent / accent_text: the picked row,
## the focus outline, the launcher button.
const LOOKS := {
	"amber": {"desktop": Color("33291a"), "bar": Color("2a1e0c"), "bar_text": Color("ffc46b"),
		"accent": Color("e8a33d"), "accent_text": Color("151515"), "focus": Color("7a4a00")},
	"teal": {"desktop": Color("0f2423"), "bar": Color("0a2e2d"), "bar_text": Color("7fe0d4"),
		"accent": Color("3fb3a8"), "accent_text": Color("151515"), "focus": Color("0b5750")},
	"purple": {"desktop": Color("251a38"), "bar": Color("2b1747"), "bar_text": Color("cfb6ff"),
		"accent": Color("ab8ee0"), "accent_text": Color("151515"), "focus": Color("4c2a86")},
	"blue": {"desktop": Color("1b2635"), "bar": Color("12284a"), "bar_text": Color("a9cdfa"),
		"accent": Color("7aa7dd"), "accent_text": Color("151515"), "focus": Color("1b4480")},
}
## "short": the launcher button's text when the system's name is too long for it.
const DEVICES := {
	"pressroom": {"os": "PressRoom", "about": "Printer control", "look": "amber",
		"programs": ["queue", "rigs", "log"]},
	"nodeos": {"os": "KASTEL NodeOS", "short": "NodeOS", "about": "Crypto terminal", "look": "teal",
		"programs": ["overclock", "writer", "rigwatch"]},   # J43, J48; the server's `programs` says which are on
	"hearth": {"os": "Hearth 98", "about": "Home computer", "look": "purple",
		"programs": ["lease", "storage", "production", "bills"]},
	"ledgerline": {"os": "Ledgerline 2000", "short": "Ledgerline", "about": "Business computer", "look": "blue",
		"programs": ["stock", "prices", "takings", "staff", "contracts"]},   # the server's `programs`: what you may open
}
const PROGRAMS := {
	"queue": {"title": "Print Queue", "words": "printers miners tray output", "script": "press_room.gd"},
	"rigs": {"title": "Rig Setup", "words": "miners coin push down crypto", "script": "press_room.gd"},
	"log": {"title": "Output Log", "words": "history collected cash coins", "script": "press_room.gd"},
	"overclock": {"title": "Overclock", "words": "boost miners puzzle codes", "script": "node_os.gd"},
	"writer": {"title": "Wallet Writer", "words": "usb wallet load unload coins", "script": "node_os.gd"},
	"rigwatch": {"title": "Rig Watch", "words": "miners boost tray output", "script": "node_os.gd"},
	"lease": {"title": "Lease", "words": "rent renew doors keys access home", "script": "hearth_os.gd"},
	"storage": {"title": "Storage", "words": "boxes fridge drawers items inside", "script": "hearth_os.gd"},
	"production": {"title": "Production", "words": "printers miners output trays", "script": "hearth_os.gd"},
	"stock": {"title": "Stock and Orders", "words": "goods boxes van delivery open close", "script": "ledgerline_os.gd"},
	"prices": {"title": "Prices", "words": "goods sell cost open close", "script": "ledgerline_os.gd"},
	"takings": {"title": "Takings", "words": "till money sales graph cash", "script": "ledgerline_os.gd"},
	"staff": {"title": "Staff and Wages", "words": "hire fire rights pay job", "script": "ledgerline_os.gd"},
	"contracts": {"title": "Contracts", "words": "deals city goods work offer ask", "script": "ledgerline_os.gd"},
	"bills": {"title": "Bills", "words": "invoices pay fines tickets", "script": "hearth_os.gd"},
}

var hood
var net: Node
var view: SubViewport
var root: Control
var device := ""
var state := {}
var look: Dictionary = LOOKS["amber"]
var program := ""            # the open program's id, "" on the desktop
var live := false
var held := false            # the tester: payments are only signalled, not sent
var drafts := {}             # what the programs keep until this player gets up (a van order being made up)
var _fonts := {}
var _idle := {}              # "<device>|<busy>" -> SubViewport
var _theme: Theme
var _page: Control           # the open program
var _window: Control
var _title: Label
var _tools: HBoxContainer
var _body: MarginContainer
var _status: Label
var _launcher: Control
var _search: LineEdit
var _found: VBoxContainer
var _desktop: GridContainer
var _task: Button
var _start: Button
var _clock: Label
var _boot: Control
var _boot_left := 0.0
var _lost: Control
var _recent: Array = []
var _note := ""
var _note_bad := false
var _tick := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	set_process(false)
	net.on("lease_result", func(d: Variant) -> void:   # renewed at Hearth 98: the answer in its status bar too
		if live and device == "hearth" and d is Dictionary:
			note(bool((d as Dictionary).get("ok", false)), String((d as Dictionary).get("reason", ""))))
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
	_note = ""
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
	set_process(true)


func stop() -> void:
	live = false
	set_process(false)
	set_awake(false)
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = null
	_page = null
	program = ""
	state = {}


## Draws while somebody looks at it, and rests while they look away.
func set_awake(on: bool) -> void:
	if view == null:
		return
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on and live else SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	if not live:
		return
	if booting():
		_boot_left -= delta
		if _boot_left <= 0.0:
			skip_boot()
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		_clock.text = GameState.clock_string()


## Fresh numbers from the server.
func set_state(fresh: Dictionary) -> void:
	var before := programs_on()
	state = fresh
	set_lost(false)
	if live and programs_on() != before:   # a switch changed: no dead buttons
		if program != "" and not programs_on().has(program):
			close_program()
		_fill_desktop()
		if _launcher.visible:
			_fill_launcher(_search.text)
	if live and _page != null:
		_page.call(&"refresh", state)
		_write_status()


## What the server said to the last ask, shown in the status bar until the next one.
func note(ok: bool, text: String) -> void:
	_note = text
	_note_bad = not ok
	if live:
		_write_status()


## An answer to one of the phone's own messages: in the status bar, and to the program that sent it.
func answered(ok: bool, op: String, text: String) -> void:
	note(ok, text)
	if _page != null and _page.has_method(&"answered"):
		_page.call(&"answered", ok, op)


## No answer from the server for a while.
func set_lost(on: bool) -> void:
	if live and _lost != null:
		_lost.visible = on


## This device's programs that are switched on. A state without `programs` has them all.
func programs_on() -> Array:
	var all: Array = DEVICES[device]["programs"] if DEVICES.has(device) else []
	var on: Variant = state.get("programs")
	return all.filter(func(id: String) -> bool: return (on as Array).has(id)) if on is Array else all


func ask(op: String, data: Dictionary = {}) -> void:
	asked.emit(op, data)


## Pays, orders or changes something with the same message the phone sends; the module it belongs to checks and answers.
func pay(channel: String, data: Dictionary) -> void:
	paying.emit(channel, data)
	if not held:
		net.request(channel, data)


# ------------------------------------------------------------------ moving around

## One step back. False when there is nothing left to close: the player leaves.
func back() -> bool:
	if not live:
		return false
	if booting():
		return false
	if _launcher.visible:
		show_launcher(false)
		return true
	if program != "":
		close_program()
		return true
	return false


func booting() -> bool:
	return live and _boot != null and _boot.visible


func skip_boot() -> void:
	if not booting():
		return
	_boot.visible = false
	_focus_desktop()


func open_program(id: String) -> void:
	if not live or not programs_on().has(id) or not PROGRAMS.has(id):
		return
	skip_boot()
	close_program(false)
	var dir := (get_script() as Script).resource_path.get_base_dir().get_base_dir()
	var script: Script = load(dir.path_join("computer").path_join(String(PROGRAMS[id]["script"])))
	_page = script.new()
	_page.name = "Page"
	_page.call(&"setup", self, id)
	_body.add_child(_page)
	_page.call(&"fill_toolbar", _tools)
	program = id
	_note = ""
	_recent.erase(id)
	_recent.push_front(id)
	_title.text = String(PROGRAMS[id]["title"])
	_task.text = _title.text
	_task.visible = true
	_window.visible = true
	_desktop.visible = false
	show_launcher(false)
	_page.call(&"refresh", state)
	_write_status()
	var first := _first_button(_tools)
	if first == null:
		first = _first_button(_page)
	if first != null:
		first.grab_focus()


func close_program(to_desktop := true) -> void:
	for child: Node in _tools.get_children():
		_tools.remove_child(child)
		child.queue_free()
	if _page != null:
		_body.remove_child(_page)
		_page.queue_free()
	_page = null
	program = ""
	_window.visible = false
	_task.visible = false
	_desktop.visible = true
	if to_desktop:
		_focus_desktop()


func show_launcher(on: bool) -> void:
	if not live:
		return
	var was := _launcher.visible
	_launcher.visible = on
	if on:
		skip_boot()
		_search.text = ""
		_fill_launcher("")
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


func _focus_desktop() -> void:
	var first := _first_button(_desktop)
	if first != null:
		first.grab_focus()


func _first_button(from: Node) -> Button:
	for node: Node in from.find_children("*", "Button", true, false):
		var b := node as Button
		if b.visible and not b.disabled and b.focus_mode == Control.FOCUS_ALL:
			return b
	return null


func _write_status() -> void:
	if _page == null:
		return
	_status.text = _note if _note != "" else String(_page.call(&"status_text"))
	_status.add_theme_color_override(&"font_color", BAD if _note != "" and _note_bad else TEXT)


# ------------------------------------------------------------------ building it

func _build() -> void:
	if root != null and is_instance_valid(root):
		view.remove_child(root)
		root.queue_free()
	_theme = _make_theme()
	_page = null
	program = ""
	root = Control.new()
	root.name = "Desk"
	root.theme = _theme
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	root.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	root.position = Vector2.ZERO
	root.size = Vector2(SCREEN)
	root.add_child(_rect("Back", Rect2(Vector2.ZERO, Vector2(SCREEN)), look["desktop"]))
	_build_desktop()
	_build_window()
	_build_bar()
	_build_launcher()
	_build_lost()
	_build_boot()
	view.add_child(root)


func _build_desktop() -> void:
	_desktop = GridContainer.new()
	_desktop.name = "Desktop"
	_desktop.columns = 3
	_desktop.position = Vector2(24, 24)
	_desktop.add_theme_constant_override(&"h_separation", 16)
	_desktop.add_theme_constant_override(&"v_separation", 16)
	root.add_child(_desktop)
	_fill_desktop()
	var about := label("%s\n%s" % [DEVICES[device]["os"], DEVICES[device]["about"]], 20, look["bar_text"])
	about.name = "About"
	about.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	about.position = Vector2(400, SCREEN.y - BAR - 76)
	about.size = Vector2(376, 60)
	root.add_child(about)


func _fill_desktop() -> void:
	for child: Node in _desktop.get_children():
		_desktop.remove_child(child)
		child.queue_free()
	var ids := programs_on()
	for i: int in mini(ids.size(), SHORTCUTS):
		var id := String(ids[i])
		var b := button(String(PROGRAMS[id]["title"]), open_program.bind(id), Vector2(190, 88))
		b.name = "Shortcut_" + id
		b.add_theme_font_size_override(&"font_size", 20 if b.text.length() <= 13 else 17)
		_desktop.add_child(b)


func _build_window() -> void:
	_window = Control.new()
	_window.name = "Program"
	_window.position = Vector2.ZERO
	_window.size = Vector2(SCREEN.x, SCREEN.y - BAR)
	_window.visible = false
	root.add_child(_window)
	var frame := Panel.new()
	frame.name = "Frame"
	frame.size = _window.size
	frame.add_theme_stylebox_override(&"panel", bevel(PANEL, false))
	_window.add_child(frame)
	_window.add_child(_rect("TitleBar", Rect2(4, 4, SCREEN.x - 8, TITLE), look["bar"]))
	_title = label("", 17, look["bar_text"])
	_title.name = "Title"
	_title.position = Vector2(MARGIN, 4)
	_title.size = Vector2(600, TITLE)
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_window.add_child(_title)
	var shut := button("X", close_program, Vector2(36, TITLE - 4))
	shut.name = "Close"
	shut.position = Vector2(SCREEN.x - 42, 6)
	shut.set_meta(PadNav.LAST_META, true)
	_window.add_child(shut)
	_tools = HBoxContainer.new()
	_tools.name = "Toolbar"
	_tools.position = Vector2(MARGIN, 4 + TITLE + 4)
	_tools.size = Vector2(SCREEN.x - MARGIN * 2, TOOLBAR - 8)
	_tools.add_theme_constant_override(&"separation", 8)
	_window.add_child(_tools)
	var top := 4 + TITLE + TOOLBAR
	_body = MarginContainer.new()
	_body.name = "Body"
	_body.position = Vector2(MARGIN, top)
	_body.size = Vector2(SCREEN.x - MARGIN * 2, _window.size.y - top - STATUS - 8)
	_body.clip_contents = true
	_window.add_child(_body)
	_status = label("", 15, TEXT)
	_status.name = "Status"
	_status.position = Vector2(MARGIN, _window.size.y - STATUS - 4)
	_status.size = Vector2(SCREEN.x - MARGIN * 2, STATUS)
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.clip_text = true
	_window.add_child(_status)


func _build_bar() -> void:
	var bar := Panel.new()
	bar.name = "Taskbar"
	bar.position = Vector2(0, SCREEN.y - BAR)
	bar.size = Vector2(SCREEN.x, BAR)
	bar.add_theme_stylebox_override(&"panel", bevel(PANEL, false))
	root.add_child(bar)
	_start = button(String(DEVICES[device].get("short", DEVICES[device]["os"])), toggle_launcher, Vector2(140, 32))
	_start.name = "Launcher"
	_start.position = Vector2(4, 4)
	_start.add_theme_stylebox_override(&"normal", bevel(look["accent"], false))
	_start.add_theme_stylebox_override(&"hover", bevel((look["accent"] as Color).lightened(0.2), false))
	_start.add_theme_stylebox_override(&"pressed", bevel(look["accent"], true))
	for key: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_focus_color"]:
		_start.add_theme_color_override(key, look["accent_text"])
	bar.add_child(_start)
	_task = button("", func() -> void: show_launcher(false), Vector2(200, 32))
	_task.name = "Running"
	_task.position = Vector2(152, 4)
	_task.visible = false
	_task.add_theme_stylebox_override(&"normal", bevel(CONTENT, true))
	bar.add_child(_task)
	_clock = label(GameState.clock_string(), 17, TEXT)
	_clock.name = "Clock"
	_clock.position = Vector2(SCREEN.x - 190, 4)
	_clock.size = Vector2(74, 32)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_clock.add_theme_font_override(&"font", font("table"))
	bar.add_child(_clock)
	var out := button("Leave", leave_asked.emit, Vector2(96, 32))
	out.name = "Leave"
	out.position = Vector2(SCREEN.x - 100, 4)
	out.set_meta(PadNav.LAST_META, true)
	bar.add_child(out)


func _build_launcher() -> void:
	_launcher = Panel.new()
	_launcher.name = "LauncherPanel"
	_launcher.position = Vector2(4, SCREEN.y - BAR - LAUNCHER.y - 2)
	_launcher.size = LAUNCHER
	_launcher.add_theme_stylebox_override(&"panel", bevel(PANEL, false))
	_launcher.visible = false
	_launcher.set_meta(PadNav.MODAL_META, true)
	root.add_child(_launcher)
	_search = LineEdit.new()
	_search.name = "Search"
	_search.placeholder_text = "Find a program"
	_search.position = Vector2(8, 8)
	_search.size = Vector2(LAUNCHER.x - 16, 36)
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
	scroll.position = Vector2(8, 50)
	scroll.size = Vector2(LAUNCHER.x - 16, 240)   # six rows of 40
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_launcher.add_child(scroll)
	_found = VBoxContainer.new()
	_found.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_found.add_theme_constant_override(&"separation", 0)
	scroll.add_child(_found)
	var out := button("Leave computer", leave_asked.emit, Vector2(LAUNCHER.x - 16, 36))
	out.name = "LeaveRow"
	out.position = Vector2(8, LAUNCHER.y - 44)
	out.set_meta(PadNav.LAST_META, true)
	_launcher.add_child(out)


## The programs that match, the last used first.
func _fill_launcher(text: String) -> void:
	for child: Node in _found.get_children():
		_found.remove_child(child)
		child.queue_free()
	var ids := matches(device, text, _recent).filter(func(id: String) -> bool: return programs_on().has(id))
	for id: String in ids:
		var b := button(String(PROGRAMS[id]["title"]), open_program.bind(id), Vector2(0, 40))
		b.name = "Row_" + id
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_found.add_child(b)
	if ids.is_empty():
		_found.add_child(label("Nothing found", 16, TEXT_OFF))


static func matches(device_id: String, text: String, recent: Array) -> Array:
	var want := text.strip_edges().to_lower()
	var ids: Array = []
	for id: Variant in recent + (DEVICES[device_id]["programs"] as Array):
		var row: Dictionary = PROGRAMS[String(id)]
		var hay := (String(row["title"]) + " " + String(row["words"])).to_lower()
		if not ids.has(String(id)) and (want == "" or hay.contains(want)):
			ids.append(String(id))
	return ids


func _build_lost() -> void:
	_lost = Panel.new()
	_lost.name = "Lost"
	_lost.position = Vector2(210, 190)
	_lost.size = Vector2(380, 180)
	_lost.add_theme_stylebox_override(&"panel", bevel(PANEL, false))
	_lost.visible = false
	_lost.set_meta(PadNav.MODAL_META, true)
	root.add_child(_lost)
	var text := label("No answer", 20, TEXT)
	text.position = Vector2(20, 24)
	text.size = Vector2(340, 60)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lost.add_child(text)
	var again := button("Try again", func() -> void: ask("ping"), Vector2(120, 40))
	again.position = Vector2(60, 116)
	_lost.add_child(again)
	var out := button("Leave", leave_asked.emit, Vector2(120, 40))
	out.position = Vector2(200, 116)
	_lost.add_child(out)


## The boot lines say what the server really sent: the home, its racks and machines, or the shop.
func _build_boot() -> void:
	_boot = ColorRect.new()
	_boot.name = "Boot"
	(_boot as ColorRect).color = look["bar"]
	_boot.size = Vector2(SCREEN)
	_boot.mouse_filter = Control.MOUSE_FILTER_STOP
	_boot.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			skip_boot())
	_boot.visible = false
	root.add_child(_boot)
	var lines := label("", 26, look["bar_text"])
	lines.name = "Lines"
	lines.add_theme_font_override(&"font", font("terminal"))
	lines.position = Vector2(48, 48)
	lines.size = Vector2(700, 500)
	_boot.add_child(lines)


func _show_boot() -> void:
	var lines := _boot.get_node(^"Lines") as Label
	lines.text = "%s\n%s\n\nHome: %s\nRacks: %d\nMachines: %d\n\nClick to skip" % [
		String(DEVICES[device]["os"]).to_upper(), DEVICES[device]["about"], String(state.get("home", "")),
		int(state.get("racks", 0)), (state.get("rows", []) as Array).size()]
	if device == "ledgerline":
		lines.text = "%s\n%s\n\nShop: %s\nPrograms: %d\n\nClick to skip" % [String(DEVICES[device]["os"]).to_upper(),
			DEVICES[device]["about"], String(state.get("home", "")), programs_on().size()]
	_boot_left = BOOT_SECONDS
	_boot.visible = true


# ------------------------------------------------------------------ pieces for programs

func button(text: String, on_press: Callable, size_min := Vector2(120, 38)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size_min
	b.size = size_min
	b.focus_mode = Control.FOCUS_ALL
	b.clip_text = true
	b.pressed.connect(on_press)
	return b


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


## The old desktop look: a two pixel edge, light from the top left; sunk the other way round.
func bevel(face: Color, sunk: bool) -> StyleBoxTexture:
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(face)
	var a := DARK if sunk else LIGHT
	var b := LIGHT if sunk else DARK
	for i: int in 12:
		for edge: int in 2:
			img.set_pixel(i, 11 - edge, b)
			img.set_pixel(11 - edge, i, b)
	for i: int in 12:
		for edge: int in 2:
			if i < 12 - edge:
				img.set_pixel(i, edge, a)
				img.set_pixel(edge, i, a)
	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(img)
	box.set_texture_margin_all(3)
	box.content_margin_left = 8
	box.content_margin_right = 8
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	return box


func flat(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	return box


func _outline() -> StyleBoxFlat:
	var box := flat(Color.TRANSPARENT)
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
	t.set_stylebox(&"hover", &"Button", bevel(PANEL.lightened(0.35), false))
	t.set_stylebox(&"pressed", &"Button", bevel(PANEL.darkened(0.1), true))
	t.set_stylebox(&"hover_pressed", &"Button", bevel(PANEL, true))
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
	t.set_stylebox(&"scroll", &"VScrollBar", flat(CONTENT_ALT))
	for key: StringName in [&"grabber", &"grabber_highlight", &"grabber_pressed"]:
		t.set_stylebox(key, &"VScrollBar", bevel(PANEL, false))
	return t


# ------------------------------------------------------------------ the pictures of a resting monitor

## What the monitor shows when nobody here sits at it (busy: somebody does), and while this player looks away.
func idle_texture(device_id: String, busy: bool) -> Texture2D:
	if not DEVICES.has(device_id):
		return null
	var key := "%s|%s" % [device_id, busy]
	if not _idle.has(key):
		var colors: Dictionary = LOOKS[String(DEVICES[device_id]["look"])]
		var small := SubViewport.new()
		small.name = "Idle"
		small.size = IDLE_SIZE
		small.disable_3d = true
		small.render_target_update_mode = SubViewport.UPDATE_DISABLED
		small.add_child(_rect("Back", Rect2(Vector2.ZERO, Vector2(IDLE_SIZE)), colors["bar"]))
		for row: Array in [[String(DEVICES[device_id]["os"]), 44, "main", 90.0],
				["IN USE" if busy else "READY", 30, "terminal", 170.0]]:
			var l := label(String(row[0]), int(row[1]), colors["bar_text"])
			l.add_theme_font_override(&"font", font(String(row[2])))
			l.position = Vector2(0, float(row[3]))
			l.size = Vector2(IDLE_SIZE.x, 56)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			small.add_child(l)
		add_child(small)
		_idle[key] = small
		small.render_target_update_mode = SubViewport.UPDATE_ONCE
	return (_idle[key] as SubViewport).get_texture()
