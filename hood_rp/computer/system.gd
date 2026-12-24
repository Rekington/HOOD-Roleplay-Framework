extends VBoxContainer
## J56: what every one of our computers has (views/computer_os.gd SYSTEM): This Computer (whose it is and how it is doing,
## out of the numbers it already has) and Help (how to use it, and what each program does). MIT License, Copyright (c)
## 2026 Rekington.

const COLUMNS := [{"title": "This computer", "wide": 1.0, "fixed": true}, {"title": "", "wide": 2.2, "fixed": true}]
const WINDOWS := """Double click a picture, or click it twice, to open it. More than one can be open.
Drag a window by its title. Double click the title to fill the screen.
The small buttons put it away, fill the screen and close it. Its name below brings it back.
Click the head of a list to sort it: up, down, and as it was."""
const WINDOWS_2000 := """Double click an icon to open it. More than one program can be open.
Drag a window by its title, and make it larger or smaller by its edges. Double click the title to fill the screen.
The buttons at its right put it away, fill the screen and close it. Its button on the taskbar brings it back.
A short click of the right button opens a menu on almost everything.
Click the head of a list to sort it: up, down, and as it was."""
const KEYS_2000 := """Enter: press and open
Tab and the arrows: from one thing to the next
Ctrl+Space: the STARTUP menu
Ctrl+Tab: the next window
Ctrl+W: close the window
Ctrl+Shift+D: show the desktop
Shift+F10: the menu of the right button
F1: this page
Esc: one step back, and up from the chair
Hold the right mouse button: look around"""
const KEYS := """Enter: press, open, log on
Tab and the arrows: from button to button
Ctrl+Space: programs, and find one
Ctrl+Tab: the next window
Esc: one step back, and up from the chair
Hold the right mouse button: look around"""
const DOES := {
	"queue": "Every printer and miner here, its tray and what it makes in an hour.",
	"rigs": "Which coin a miner mines, and which one it pushes down.",
	"log": "What came out of the trays, and when.",
	"overclock": "Find the codes, and the miners run faster for a while.",
	"writer": "Your coins on a USB wallet, and back.",
	"rigwatch": "The miners and their boost.",
	"filefinder": "Your notes and folders, and the Recycle Bin. Only you can read them.",
	"word": "Write a note and keep it.",
	"calculator": "Sums.",
	"document_viewer": "Reads the papers the city sent you, and your notes.",
	"image_viewer": "Pictures of this desktop. Print Screen takes one.",
	"camera": "The photos on your camera, and into your files.",
	"address_book": "People and their numbers.",
	"calendar": "What falls on which day.",
	"control_panel": "How this computer looks and sounds.",
	"shared": "Texts that everybody who may use this computer can read.",
	"hardware": "Every part of this computer, and whether it works.",
	"servers": "Files, printing and backups for the other computers.",
	"pc_users": "Who may log on here, and who tried.",
	"network_wizard": "What the network here needs, and joining your gang or another computer.",
	"network_upgrade": "What this place needs for a managed network, step by step.",
	"crew_board": "Notes for the whole gang.",
	"crew_shelf": "Texts for the whole gang.",
	"crew_roster": "Who is in the gang, and its computers.",
	"crew_output": "What the gang's machines make.",
	"lease": "How long the home is yours, who may come in, one more day.",
	"storage": "What lies in which box.",
	"production": "What the machines make. To look at only.",
	"bills": "What you owe, and paying it.",
	"stock": "What is left, and the van with more.",
	"prices": "What things cost here.",
	"takings": "Sales by day, and the till.",
	"staff": "Who works here, what they may do, their wages.",
	"contracts": "Deals with other shops and with the city.",
}

var page := ""
var _os
var _state := {}
var _table
var _words: Label
var _topic := "windows"


func setup(os, page_id: String) -> void:
	_os = os
	page = page_id
	if page == "this":
		var dir := (get_script() as Script).resource_path.get_base_dir()
		_table = (load(dir.path_join("table.gd")) as Script).new()
		_table.name = "Table"
		_table.setup(os, COLUMNS, false, "")
		add_child(_table)
		return
	var paper := PanelContainer.new()
	paper.name = "Paper"
	paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	paper.add_theme_stylebox_override(&"panel", _os.bevel(_os.CONTENT, true))
	add_child(paper)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	paper.add_child(scroll)
	_words = _os.label("", 17, _os.TEXT)
	_words.name = "Words"
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_words)


func fill_toolbar(box: HBoxContainer) -> void:
	if page == "this":
		var again: Button = _os.button("Ask again", func() -> void: _os.ask("ping"), Vector2(130, 38))
		again.name = "Again"
		box.add_child(again)
		return
	box.add_child(_os.tabs([["windows", "Windows"], ["keys", "Keys"], ["programs", "Programs"]], _topic,
		func(id: String) -> void:
			_topic = id
			_write()))


func refresh(state: Dictionary) -> void:
	_state = state
	if page == "help":
		_write()
		return
	var row: Dictionary = _os.DEVICES[_os.device]
	var shop: bool = _os.device == "ledgerline"
	var rows: Array = [["System", String(row["os"])], ["Made for", String(row["about"])],
		["Shop" if shop else "Home", String(state.get("home", ""))]]
	if not shop:
		var running := 0
		var all: Array = state.get("rows", [])
		for one: Dictionary in all:
			if String(one["status"]) == "run":
				running += 1
		rows.append(["Racks", str(int(state.get("racks", 0)))])
		rows.append(["Machines", "%d, running: %d" % [all.size(), running]])
	var programs: int = _os.programs_on().size()
	if _os.has_method(&"hardware"):
		var has: Dictionary = _os.hardware()
		rows.append(["Memory", "%d MB, %d MB free" % [has["ram"], has["ram"] - has["ram_used"]]])
		rows.append(["Total storage", "%d MB, %d MB free" % [has["disk"], has["disk"] - has["disk_used"]]])
	rows.append(["Programs", str(programs)])
	if _os.last_used() != "":
		rows.append(["Last used", _os.last_used()])
	var signs: Array = _os.signs()
	for i: int in signs.size():
		rows.append(["To look at" if i == 0 else "", String(signs[i]["tip"])])
	if signs.is_empty():
		rows.append(["To look at", "Nothing. Enjoy it"])
	_table.set_rows(rows)


func status_text() -> String:
	return _cdate().now("Day %d, %s" % [GameState.day, GameState.clock_string()]) if page == "this" else "Help"


func _write() -> void:
	match _topic:
		"keys":
			_words.text = KEYS_2000 if _os.has_method(&"shortcut") else KEYS
		"programs":
			var lines := PackedStringArray()
			for id: String in _os.programs_on():
				lines.append("%s\n    %s" % [String(_os.PROGRAMS[id]["title"]), String(DOES.get(id, ""))])
			_words.text = "\n".join(lines)
		_:
			_words.text = WINDOWS_2000 if _os.has_method(&"shortcut") else WINDOWS


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
