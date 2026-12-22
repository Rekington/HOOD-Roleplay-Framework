extends RefCounted
## HOOD 2000: what is in the STARTUP menu, and its boxes Search and Run. os_menu.gd draws the menu. MIT License, Copyright
## (c) 2026 Rekington. The whole tree it grows into is docs/research/hood_2000.md 1.3; a row is there only when its program
## is, so nothing here is dead.
##
## A program gets into Programs by its `path` in registry.gd alone.

const RUN_KEPT := 12
const FOUND := 8               # programs the search shows


func items(os) -> Array:
	os.clean_recent()
	var out: Array = []
	for row: Array in [["word", "WordInTheHOOD"], ["filefinder", "FileFinder"]]:
		if os.can_open(String(row[0])):
			out.append(_program(os, String(row[0]), String(row[1])))
	var last: Array = os.recent.filter(func(id: String) -> bool: return os.can_open(id)).slice(0, clampi(os.store.settings["recents"], 0, 4))
	if not last.is_empty() and not out.is_empty():
		out.append({"sep": true})
	for id: String in last:
		out.append(_program(os, id))
	if not out.is_empty():
		out.append({"sep": true})
	out.append({"id": "programs", "text": "Programs", "icon": "folder", "sub": folder.bind(os, "")})
	out.append({"id": "documents", "text": "Documents", "icon": "documents", "sub": _documents.bind(os)})
	out.append({"id": "settings", "text": "Settings", "icon": "settings", "sub": _settings.bind(os)})
	out.append({"id": "search", "text": "Search...", "icon": "search", "do": search.bind(os)})
	out.append(_program(os, "help"))
	out.append({"id": "run", "text": "Run...", "icon": "run", "do": run.bind(os)})
	out.append({"sep": true})
	out.append({"id": "log_off", "text": "Log Off...", "icon": "logoff", "do": os.log_off})
	out.append({"id": "shut_down", "text": "Shut Down...", "icon": "shutdown", "do": os.shut_down})
	if bool(os.store.settings["small_start"]):
		for item: Dictionary in out:
			item["small"] = true
	return out


func _program(os, id: String, text := "") -> Dictionary:
	var row: Dictionary = os.registry.row(id)
	return {"id": id, "text": text if text != "" else String(row["title"]), "icon": String(row["icon"]),
		"do": func() -> void: os.open_program(id)}


func _documents(os) -> Array:
	var out: Array = [{"id": "doc_home", "text": "My Documents", "icon": "my_documents", "do": func() -> void: os.open_program("filefinder", {"folder": "d"})}]
	os.clean_recent()
	var last: Array = os.store.machine["files"]
	if last.is_empty():
		return out
	out.append({"sep": true})
	for id: String in last:
		out.append({"id": "doc_" + id, "text": String(os.files.get_node(id)["name"]), "icon": "note", "do": func() -> void: os.open_file(id)})
	return out + [{"sep": true}, {"id": "doc_clear", "text": "Clear Recent Items", "do": func() -> void: os.store.put("files", [])}]


func _settings(os) -> Array:
	var out: Array = []
	if os.can_open("control_panel"):
		out.append(_program(os, "control_panel"))
	out.append_array(folder(os, "settings"))   # System Tools, Device Manager, the network's map and wizards
	if os.can_open("printers"):
		out.append(_program(os, "printers", "Printers"))
	if not out.is_empty():
		out.append({"sep": true})
	out.append({"id": "taskbar", "text": "Taskbar and Start Menu...", "icon": "settings", "do": os.bar.properties})
	return out


## What a folder of the Programs menu holds here: its folders that have something in them, then its programs, by name.
func folder(os, id: String) -> Array:
	var folders: Array = []
	var programs: Array = []
	for other: String in os.registry.FOLDERS:
		var row: Dictionary = os.registry.FOLDERS[other]
		if String(row["in"]) == id and not folder(os, other).is_empty():
			folders.append({"id": other, "text": String(row["title"]), "icon": "folder", "sub": folder.bind(os, other)})
	for program: String in os.all_programs():
		var row: Dictionary = os.registry.row(program)
		if String(row["path"]) == id and (id != "" or not bool(row["system"])):
			programs.append(_program(os, program))
	var by_name := func(a: Dictionary, b: Dictionary) -> bool: return String(a["text"]).naturalnocasecmp_to(String(b["text"])) < 0
	folders.sort_custom(by_name)
	programs.sort_custom(by_name)
	return folders + programs


# ------------------------------------------------------------------ Search

## A program by a word of its name or of what it does. Enter opens the first one.
func search(os) -> void:
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 6)
	var words: Label = os.label("Type a name, or what you want to do.", 16, os.TEXT)
	body.add_child(words)
	var found: Array = []
	var box := [null]
	var open := func(id: String) -> void:
		os.shut_box(box[0])
		os.open_program(id)
	var first := func(_text := "") -> void:
		if not found.is_empty():
			open.call(String(found[0]))
	var field: LineEdit = os.field("", first, 300)
	field.name = "SearchField"
	field.max_length = 40
	body.add_child(field)
	var tree: Control = os.tree([], func(id: String) -> void:
		if id != "":
			open.call(id))
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.custom_minimum_size.y = os.m("tree_row") * FOUND + 4.0
	body.add_child(tree)
	var none: Label = os.label("", 15, os.TEXT_OFF)
	none.name = "None"
	body.add_child(none)
	var look := func(text: String) -> void:
		found.assign(os.registry.matches(os.all_programs(), text, os.recent).slice(0, FOUND))
		tree.call(&"set_rows", found.map(func(id: String) -> Dictionary:
			var row: Dictionary = os.registry.row(id)
			return {"id": id, "text": String(row["title"]), "icon": String(row["icon"])}))
		none.text = "Nothing has '%s' in its name." % text.strip_edges().left(20) if found.is_empty() else ""
	field.text_changed.connect(look)
	look.call("")
	box[0] = os.dialog(null, {"title": "Search", "body": body, "wide": 380, "right": true, "stay": true, "buttons": [
		["Open", first], ["Cancel", func() -> void: os.shut_box(box[0])]]})


# ------------------------------------------------------------------ Run

func run(os) -> void:
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 6)
	body.add_child(os.label("Type the name of a program, and it opens.", 16, os.TEXT))
	var before: Array = os.store.settings["run"].filter(func(one: Variant) -> bool: return one is String and meant(os, one) != "")   # another computer may still have it
	var line := HBoxContainer.new()
	var box := [null]
	var go := func(_text := "") -> void: _run(os, box[0])
	var field: LineEdit = os.field(String(before[0]) if not before.is_empty() else "", go, 200)
	field.name = "RunField"
	field.max_length = 40
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(field)
	if not before.is_empty():
		var last: Button = os.drop(before.map(func(one: String) -> Array: return [one, one]), "", func(one: String) -> void:
			field.text = one
			os.focus(field), 100)
		last.name = "Before"
		last.text = "Before"
		line.add_child(last)
	body.add_child(line)
	var bad: Label = os.label("", 15, os.BAD)
	bad.name = "Bad"
	bad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bad.custom_minimum_size.y = os.fs(15) * 2.6
	body.add_child(bad)
	box[0] = os.dialog(null, {"title": "Run", "body": body, "wide": 380, "right": true, "stay": true, "buttons": [
		["OK", go], ["Cancel", func() -> void: os.shut_box(box[0])]]})
	field.select_all()


## The program of these words: its short name, its id or its title. "" when this machine has none. Pure but for what is on.
static func meant(os, text: String) -> String:
	var want := text.strip_edges().to_lower()
	var id := String(os.registry.RUN.get(want, want))
	for one: String in os.all_programs():
		if one == id or String(os.registry.row(one)["title"]).to_lower() == want:
			return one
	return ""


func _run(os, box: Control) -> void:
	var field := box.find_child("RunField", true, false) as LineEdit
	var text := field.text.strip_edges()
	if text == "":
		return
	var id := meant(os, text)
	if id == "":
		(box.find_child("Bad", true, false) as Label).text = "Cannot find '%s'. Check the name and try again." % text
		os.sound(&"ui_error", os.SOUND)
		os.focus(field)
		return
	if not bool(os.registry.row(id)["private"]):
		var kept: Array = os.store.settings["run"].filter(func(one: Variant) -> bool: return str(one) != text)
		os.store.set_setting("run", ([text] + kept).slice(0, RUN_KEPT))
	os.shut_box(box)
	os.open_program(id)
