extends "os_kit.gd"
## HOOD 2000: what stands in front of the windows: boxes, menus, tool tips, the movements, and the pictures of a resting
## monitor. One half of the shell: os_shell.gd extends it and has the windows, the state and the keys. MIT License,
## Copyright (c) 2026 Rekington.

signal leave_asked                             # shut down, or Leave in the box without an answer
signal asked(op: String, data: Dictionary)     # a program wants something from the server

const IDLE_SIZE := Vector2i(400, 317)
const TIP_AFTER := 0.45
const TIP_STAYS := 6.0

var _told_of := {}             # computers whose failed logons were told already
var registry                   # registry.gd
var DEVICES := {}              # registry.gd, as views/computer_os.gd has them
var PROGRAMS := {}
var Windows: GDScript          # os_windows.gd, for its sums
var fields: GDScript           # os_field.gd

var view: SubViewport
var root: Control
var over: Control              # where menus, boxes and tool tips lie
var device := ""
var state := {}
var live := false
var instant := false           # no start screen and no movement: the tester
var held := false              # the tester: payments are only signalled, not sent
var made := {}                 # the tester: "script" of a manifest -> a class, for a program without a file
var drafts := {}               # what the programs keep until this player gets up, per program
var store                      # os_store.gd: what is remembered on this PC
var files                      # os_files.gd: the player's own files and folders
var recent: Array = []         # programs, the last opened first
var hands                      # os_hands.gd
var menu                       # os_menu.gd
var bar                        # os_bar.gd
var desktop                    # os_desktop.gd
var notes                      # os_notes.gd
var balloons                   # os_balloons.gd
var boot                       # os_boot.gd
var asks                       # os_asks.gd
var switcher                   # os_switcher.gd
var model                      # os_windows.gd

var program: String:           # the program in front, "" when none shows
	get:
		return model.front().program if model != null and model.front() != null else ""
var open: Dictionary:          # window id -> its window (os_window.gd)
	get:
		var out := {}
		for id: String in model.opened:
			out[id] = model.win(id).node
		return out

var _windows: Control
var _boxes := {}               # window id -> os_box.gd, "" the one in front of everything
var _lost: Control
var _saver: Control
var _focus: Control
var _pointer: Control
var _tip: Label
var _tip_for: Control
var _tip_time := 0.0
var _decor
var _idle := {}                # "<device>|<busy>" -> SubViewport
var restarting := false        # Restart was pressed: os_boot.gd shows the start screens before the Log On box
var _quiet := 0.0
var _tick := 0.0
var _last_ping := -100000
var _note := ""
var _note_bad := false
var _last_used := {}           # place -> "Day 3, 14:02"
var _told := {}                # tray icon -> what its last balloon said
var _told_at := {}             # place -> the same, for when somebody sits there again
var _left_at := {}             # place -> GameState.clock()
var _sizes := {}               # "<device>|<program>" -> [size, big], until the game closes
var _seen := {}                # window id -> what of the state it was last shown
var _hidden: Array = []        # what Show Desktop put away
var _menu_bar := ""            # the window whose menu bar is open
var _menu_word := -1


## The screen without the taskbar: where windows live.
func work_area() -> Rect2:
	return Rect2(0, 0, SCREEN.x, SCREEN.y - m("bar"))


# ------------------------------------------------------------------ boxes

## A message or a question in front of the window in front; in front of everything when there is none. kind: "info",
## "ask", "warn" or "error". buttons: [[text, what it does]], the first is the one Enter presses.
func message(kind: String, heading: String, text: String, buttons: Array = [["OK", Callable()]]) -> Control:
	if not live:
		return null
	sound(&"ui_error" if kind == "error" else &"ui_open", SOUND)
	return _open_box(model.front().id if model.front() != null and not booting() else "",
		{"title": heading, "kind": kind, "text": text, "buttons": buttons})


## A dialog of its own making in front of the window `from` lies in (null: of everything). See os_box.gd for the spec.
func dialog(from: Control, spec: Dictionary) -> Control:
	var w = window_of(from) if from != null else null
	return _open_box(w.id if w != null else "", spec) if live else null


func _open_box(owner_id: String, spec: Dictionary) -> Control:
	if owner_id == "" and _lost != null:
		return null   # nothing goes over the box that says the line is dead
	menu.shut()
	hide_tip()
	var before := view.gui_get_focus_owner()
	if _boxes.has(owner_id):   # one at a time before each window
		var was: Control = _boxes[owner_id]
		before = was.get(&"before") if is_instance_valid(was.get(&"before")) else null
		was.name = "Shut"
		was.queue_free()
	var box: Control = _part("os_box.gd")
	(over if owner_id == "" else _windows).add_child(box)
	box.call(&"setup", self, owner_id, spec)
	box.set(&"before", before)
	_boxes[owner_id] = box
	switcher.cancel()
	_on_order()
	_fade_in(box)
	if owner_id == "" or (model.front() != null and model.front().id == owner_id):
		focus(box.call(&"first"))
	return box


## Where every box goes: over the middle of its window, or of the desktop.
func _lay_boxes() -> void:
	for id: String in _boxes:
		var box: Control = _boxes[id]
		var panel: Control = box.get(&"panel")
		var around := work_area()
		if id == "":
			box.position = Vector2.ZERO
			box.size = Vector2(SCREEN)
		else:
			var w = model.win(id)
			box.visible = not w.minimised
			box.position = w.rect.position
			box.size = w.rect.size
			around = w.rect
			if w == model.front():   # the controller walks only the box in front
				panel.set_meta(PadNav.MODAL_META, true)
			elif panel.has_meta(PadNav.MODAL_META):
				panel.remove_meta(PadNav.MODAL_META)
		var most := (work_area().size - panel.size).max(Vector2.ZERO)
		panel.position = (around.get_center() - panel.size * 0.5).clamp(Vector2.ZERO, most).floor() - box.position


func shut_box(box: Control) -> void:
	if box == null or not is_instance_valid(box):
		return
	for id: String in _boxes.keys():
		if _boxes[id] == box:
			_boxes.erase(id)
	var back_to: Control = box.get(&"before") if is_instance_valid(box.get(&"before")) else null
	box.visible = false
	box.name = "Shut"
	box.queue_free()
	if back_to != null and back_to.is_visible_in_tree() and may_have(back_to):
		focus(back_to)
	else:
		focus_again()


## The box that has the keys now: the one in front of everything, else the front window's own.
func box_up() -> Control:
	if _boxes.has(""):
		return _boxes[""]
	return _boxes.get(model.front().id) if model.front() != null else null


## Is there a box in front of everything?
func system_box() -> bool:
	return _boxes.has("")


# ------------------------------------------------------------------ files

## Opens a note, a folder, or what a shortcut stands for. A note that is open already comes to the front.
func open_file(id: String) -> void:
	var row: Dictionary = files.get_node(id)
	if row.is_empty():
		message("error", "File", "The file is gone.")
	elif row["kind"] == "folder":
		open_program("filefinder", {"folder": id})
	elif row["kind"] == "picture" or row["kind"] == "photo":
		open_program("image_viewer", {"file": id})
	elif id.begins_with("w:"):
		files.network.open(id)
	elif files.papers.has(id):
		open_program("document_viewer", {"file": id})
	elif row["kind"] == "note":
		remember_file(id)
		for one: String in model.of("word"):
			if model.win(one).page.file == id:
				show_window(one)
				return
		open_program("word", {"file": id})
	elif can_open(String(row["opens"])):
		open_program(String(row["opens"]))
	else:
		message("error", String(row["name"]), "This computer does not have that program.")


## The last notes, for STARTUP > Documents.
func remember_file(id: String) -> void:
	var last: Array = (store.machine["files"] as Array).filter(func(one: String) -> bool: return one != id)
	store.put("files", ([id] + last).slice(0, 12))


## What was deleted leaves the recent programs and the Recent Items for good, also out of what was saved before: another
## file may get its number, and a program that comes back was not used yet.
func clean_recent() -> void:
	if not live or boot == null or not is_instance_valid(boot) or boot.locked():
		return
	recent = recent.filter(func(id: String) -> bool: return can_open(id))
	if recent != store.machine["recent"]:
		store.put("recent", recent.duplicate())
	var there: Array = (store.machine["files"] as Array).filter(func(id: String) -> bool: return files.nodes.has(id) and not files.inside(id, "bin"))
	if there != store.machine["files"]:
		store.put("files", there)


## Files let go over the screen: into the folder, the bin or the desktop that is there.
func drop_files(ids: Array, at: Vector2) -> void:
	var on: Control = hands.control_at(root, at)
	while on != null and not on.has_meta(FOLDER_META):
		on = on.get_parent() as Control
	if on == null:
		return
	var to := String(on.get_meta(FOLDER_META))
	for id: String in ids.duplicate():
		var why: String = files.copy(id, to) if id.begins_with("p:") and to != "bin" else files.move(id, to)
		if why != "":
			message("error", "Move", why)
			return


## A box that asks for a name. `work` gets the text (and the folder, with `where`) and gives "" or why not.
func ask_name(from: Control, heading: String, now: String, work: Callable, where := false, is_name := true) -> void:
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 6)
	var box := [null]
	var folder := ["d"]
	var bad: Label = label("", 15, BAD)
	bad.name = "Bad"
	bad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bad.custom_minimum_size.y = fs(15) * 2.6
	var f: LineEdit = field(now, Callable(), 200)
	var go := func(_text := "") -> void:
		var text := f.text.strip_edges()
		var why: String = work.call(text, folder[0]) if where else work.call(text)
		if why == "":
			shut_box(box[0])
		else:
			bad.text = why
			focus(f)
	f.text_submitted.connect(go)
	f.name = "NameField"
	f.max_length = 24 if is_name else 60
	body.add_child(f)
	if where:
		var all: Array = ["d", "desktop"] + files.nodes.keys().filter(func(id: String) -> bool:
			return files.is_folder(id) and not files.inside(id, "bin"))
		var pick: Button = drop(all.map(func(id: String) -> Array: return [id, files.path(id)]), "d", func(id: String) -> void: folder[0] = id, 200)
		pick.name = "Folder"
		body.add_child(pick)
	body.add_child(bad)
	box[0] = dialog(from, {"title": heading, "body": body, "wide": 340, "right": true, "stay": true, "buttons": [
		["Save" if where else "OK", go], ["Cancel", func() -> void: shut_box(box[0])]]})
	f.select_all()


## Is there a Desk Printer on this computer's network?
func can_print() -> bool:
	var mine: Variant = state.get("print")
	return mine is Dictionary and mine.get("printers") is Array and not (mine["printers"] as Array).is_empty()


## The Print box of every program: which printer, how many, draft or normal (modules/print_jobs.gd).
func print_text(from: Control, heading: String, text: String) -> void:
	if not can_print():
		return
	var rows: Array = state["print"]["printers"]
	var want := {"to": str(rows[0]["nid"]), "title": heading.left(40), "text": text.left(6000), "copies": 1, "draft": false}
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 6)
	body.add_child(label("Printer", 15, TEXT))
	var pick: Button = drop(rows.map(func(r: Dictionary) -> Array: return [str(r["nid"]), "%s (%s)" % [r["name"], str(r["state"]).to_lower()]]), want["to"],
		func(id: String) -> void: want["to"] = id, 260)
	pick.name = "Printer"
	body.add_child(pick)
	body.add_child(label("Copies", 15, TEXT))
	body.add_child(radios([["1", "1"], ["2", "2"], ["3", "3"]], "1", func(id: String) -> void: want["copies"] = int(id)))
	body.add_child(label("Quality", 15, TEXT))
	body.add_child(radios([["normal", "Normal"], ["draft", "Draft, half the ink"]], "normal", func(id: String) -> void: want["draft"] = id == "draft"))
	dialog(from, {"title": "Print", "body": body, "wide": 340, "right": true, "buttons": [
		["Print", func() -> void: call(&"ask_for", from, "print", want, true)], ["Cancel", Callable()]]})


## Print Screen: a picture of the screen, and a balloon that says so.
func snap() -> void:
	var why: String = capture()
	if why != "":
		message("error", "Picture", why)
	else:
		balloons.say({"title": "Picture taken", "text": "It lies in My Documents.", "icon": "image_viewer", "kind": "picture", "opens": "image_viewer", "first": 5})


func ask_empty_bin() -> void:
	var many: int = files.list("bin").size()
	if many == 0:
		return
	message("ask", "Recycle Bin", "Delete %s for good? They cannot come back." % ("these %d items" % many if many > 1 else "what is in it"),
		[["No", Callable()], ["Yes", func() -> void: files.empty_bin()]])


func about_file(id: String) -> void:
	var row: Dictionary = files.get_node(id)
	var lines := PackedStringArray([files.KINDS[row["kind"]]])
	if row["kind"] == "folder" or row["kind"] == "note":
		lines[0] += ", %d MB" % files.megabytes(id)
	lines.append("In: " + files.path(String(row["from"]) if files.nodes.has(id) and row["in"] == "bin" else String(row["in"])))
	if str(row.get("by", "")) != "":
		lines.append("By: " + str(row["by"]))
	if int(row["day"]) > 0:
		lines.append("Written: " + _cdate().stamp(int(row["day"]), String(row["time"]), "day %d, %s" % [row["day"], row["time"]]))
	message("info", String(row["name"]), "\n".join(lines))


# ------------------------------------------------------------------ menus

## Opens a menu. items and how: os_menu.gd.
func open_menu(items: Array, how: Dictionary) -> void:
	if live and not items.is_empty():
		hide_tip()
		menu.open(items, how)


## The right button, the menu key and the pad's Y on this control: `items` gets the place and gives the menu, [] for none.
func context(on: Control, items: Callable) -> void:
	on.set_meta(hands.CONTEXT_META, items)


## An item with a word of the vocabulary (registry.gd WORDS): os.word("save", _save), os.word("toolbar", x, {"check": true}).
func word(id: String, work: Callable, more: Dictionary = {}) -> Dictionary:
	var row: Array = registry.WORDS[id]
	var item := {"id": id, "text": row[0], "keys": row[1], "do": work}
	item.merge(more, true)
	return item


func open_list(under: Control, options: Array, now: String, on_pick: Callable) -> void:
	open_menu(options.map(func(o: Array) -> Dictionary: return {"id": String(o[0]), "text": String(o[1])}),
		{"at": under.get_global_rect(), "list": true, "wide_exact": under.size.x, "most": 10, "now": now, "back": under,
		"on_pick": on_pick})


func system_menu(id: String) -> Array:
	var w = model.win(id)
	if w == null:
		return []
	var shows: bool = not w.minimised and not w.big
	return [word("restore", func() -> void:
			if w.minimised:
				_bring_back(id)
			else:
				toggle_big(id), {"enabled": not shows}),
		word("move", hands.take.bind(id, false), {"enabled": shows}),
		word("size", hands.take.bind(id, true), {"enabled": shows and not w.fixed}),
		word("minimise", minimise.bind(id), {"enabled": not w.minimised}),
		word("maximise", toggle_big.bind(id), {"enabled": shows and not w.fixed}),
		{"sep": true}, word("close", close_window.bind(id), {"bold": true})]


func open_menu_bar(id: String, i: int) -> void:
	if _menu_bar == id and _menu_word == i and menu.named() == "MenuBarMenu":
		menu.shut()
		return
	var w = model.win(id)
	if w == null or _boxes.has(id):
		return
	var all: Array = w.node.get(&"menus")
	var button_of := (w.node.get(&"menu_bar") as Control).get_child(i) as Control
	var items: Array = (all[i]["items"] as Callable).call() if all[i]["items"] is Callable else all[i]["items"]
	open_menu(items, {"at": button_of.get_global_rect(), "name": "MenuBarMenu",
		"on_side": func(step: int) -> void: open_menu_bar(id, posmod(i + step, all.size())),
		"on_shut": func() -> void: _menu_bar = ""})
	_menu_bar = id
	_menu_word = i


## The pointer goes along the bar while one of its menus is open: the next one opens.
func hover_menu_bar(id: String, i: int) -> void:
	if _menu_bar == id and menu.named() == "MenuBarMenu" and _menu_word != i:
		open_menu_bar(id, i)


func on_menu_word(at: Vector2) -> bool:
	var w = model.win(_menu_bar)
	return w != null and (w.node.get(&"menu_bar") as Control).get_global_rect().has_point(at)


## The STARTUP menu.
func show_launcher(on: bool) -> void:
	if not live:
		return
	if not on:
		if menu.named() == "Startup":
			menu.shut()
	elif not system_box():
		boot.skip()
		bar.open_start()


func toggle_launcher() -> void:
	show_launcher(menu.named() != "Startup")


# ------------------------------------------------------------------ tool tips

func _tip_tick(delta: float) -> void:
	var on: Control = hands.pointed()
	while on != null and not on.has_meta(TIP_META):
		on = on.get_parent() as Control
	if on != _tip_for:
		_tip_for = on
		_tip_time = 0.0
		_tip.visible = false
	if on == null:
		return
	var was := _tip_time
	_tip_time += delta
	if was < TIP_AFTER and _tip_time >= TIP_AFTER:
		_show_tip()
	elif _tip_time > TIP_AFTER + TIP_STAYS:
		_tip.visible = false


## No tip until the pointer leaves this control and comes back.
func hide_tip() -> void:
	_tip_time = TIP_AFTER + TIP_STAYS
	if _tip != null and is_instance_valid(_tip):
		_tip.visible = false


func _show_tip() -> void:
	_tip.text = String(_tip_for.get_meta(TIP_META, ""))
	_tip.reset_size()
	var from := _tip_for.get_global_rect()
	var at := Vector2(from.position.x, from.end.y + 4.0)
	if at.y + _tip.size.y > SCREEN.y:
		at.y = from.position.y - _tip.size.y - 4.0
	_tip.position = at.clamp(Vector2.ZERO, Vector2(SCREEN) - _tip.size).floor()
	_tip.visible = _tip.text != ""


# ------------------------------------------------------------------ start, log off, shut down

func booting() -> bool:
	return live and boot != null and is_instance_valid(boot) and boot.visible


func at_log_on() -> bool:
	return booting() and boot.stage == "logon"


## Straight to the desktop, from the start screen as from the log on box.
func skip_boot() -> void:
	if booting():
		boot.skip()


## The start is through: os_boot.gd calls it once.
func desktop_ready() -> void:
	clean_recent()
	focus_again()
	balloons.begin()
	var missed := int(access_text("missed"))
	if missed > 0 and not _told_of.has(access_text("name")):
		_told_of[access_text("name")] = true
		balloons.say({"title": "While you were away", "text": "%d failed logon%s on this computer. See Users, Event Log." % [missed, "" if missed == 1 else "s"],
			"kind": "logons", "opens": "pc_users", "first": 1})
	for id: Variant in (store.machine["start"] as Array).slice(0, desktop.MOST_AT_START):
		open_program(String(id))
	if store.damaged:
		store.damaged = false
		message("info", String(DEVICES[device]["os"]), "Your desktop settings were damaged. We started fresh.")


func log_off() -> void:
	_open_box("", {"title": "Log Off", "kind": "ask", "text": "Are you sure you want to log off?",
		"buttons": [["Yes", func() -> void:
			if _close_all():
				_leave_user()], ["No", Callable()]]})


func shut_down() -> void:
	var picked := ["down"]
	var body := VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 8)
	body.add_child(label("What do you want the computer to do?", 16, TEXT))
	var list := drop([["off", "Log off"], ["down", "Shut down"], ["again", "Restart"]], "down",
		func(id: String) -> void: picked[0] = id, 240)
	list.name = "What"
	body.add_child(list)
	_open_box("", {"title": "Shut Down", "body": body, "right": true, "buttons": [["OK", func() -> void:
		if _close_all():
			_power(String(picked[0]))], ["Cancel", Callable()]]})


func _power(what: String) -> void:
	match what:
		"off":
			_leave_user()
		"down":
			boot.safe_to_turn_off()
		"again":
			if call(&"power") == "on":
				ask("power_restart")   # the server logs them off, and everybody sees it start again
				return
			if _logged_on():
				restarting = true   # the start screens come when the server has logged them off
				ask("logoff")
				return
			_left_at.erase(_place())
			_build()
			boot.begin(false)


## Somebody who said a name and a password, or a Guest. Not the gang's crew, nor anybody at a computer without users.
func _logged_on() -> bool:
	return access_text("kind") in ["owner", "user", "guest"]


## They are gone for the server too, the owner as well: its next state has the Log On box. The others only see a box again.
func _leave_user() -> void:
	if _logged_on():
		ask("logoff")
	else:
		boot.log_on()


## Every window closes; one that wants to ask first stops it. True when all are gone.
func _close_all() -> bool:
	for id: String in model.opened.duplicate():
		if not close_window(id):
			_bring_back(id)
			return false
	hands.clip = {}
	return true


# ------------------------------------------------------------------ movements

func _moves() -> bool:
	return lively() and not instant


func _fade_in(c: Control) -> void:
	if _moves():
		c.modulate.a = 0.0
		c.create_tween().tween_property(c, ^"modulate:a", 1.0, MOVE)


## A title bar that flies from one place to the other. The window itself is already there: nothing waits for it.
func fly(from: Rect2, to: Rect2) -> void:
	if not _moves() or booting():
		return
	var strip := rect("Fly", Rect2(from.position, Vector2(from.size.x, 25)), look["bar_end"])
	strip.modulate.a = 0.75
	over.add_child(strip)
	var t := strip.create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(strip, ^"position", to.position, MOVE)
	t.tween_property(strip, ^"size", Vector2(to.size.x, 25), MOVE)
	t.tween_property(strip, ^"modulate:a", 0.0, MOVE).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(strip.queue_free)


## A menu comes `by` pixels from below (above when less than 0) to where it belongs.
func slide(c: Control, by: float) -> void:
	if not _moves():
		return
	var home_y := c.position.y
	c.position.y = home_y + by
	_fade_in(c)
	c.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).tween_property(c, ^"position:y", home_y, MOVE)


# ------------------------------------------------------------------ the pictures of a resting monitor

func _new_saver(device_id: String, word_on: String, size_of: Vector2) -> Control:
	var saver: Control = _decor.Saver.new()
	saver.name = "Saver"
	var own: String = scheme if device_id == device and live else String(DEVICES[device_id]["scheme"])
	saver.set(&"device", device_id)
	saver.set(&"look", (registry.SCHEMES[own] as Dictionary).merged({"os": DEVICES[device_id]["os"]}))
	saver.set(&"type", font("main"))
	saver.set(&"terminal", font("terminal"))
	saver.set(&"word", word_on)
	saver.set(&"still", not lively())
	saver.size = size_of
	return saver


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


# ------------------------------------------------------------------ out of os_hands.gd, for the programs

func twice(thing: String, at: Vector2) -> bool:
	return hands.twice(thing, at)


func clip_put(text: String, from: Control) -> void:
	hands.clip_put(text, from)


func clip_text(into: Control) -> String:
	return hands.clip_text(into)


# ------------------------------------------------------------------ os_shell.gd has these

func show_window(_id: String) -> void:
	pass


func capture() -> String:
	return ""


func can_open(_id: String) -> bool:
	return false


func focus(_what: Variant) -> void:
	pass


func focus_again() -> void:
	pass


func may_have(_to: Control) -> bool:
	return false


func window_of(_control: Node) -> RefCounted:
	return null


func close_window(_id: String, _force := false) -> bool:
	return false


func minimise(_id: String) -> void:
	pass


func toggle_big(_id: String) -> void:
	pass


func _bring_back(_id: String) -> void:
	pass


func _on_order() -> void:
	pass


func _build() -> void:
	pass


func _place() -> String:
	return ""


func open_program(_id: String, _args: Dictionary = {}) -> String:
	return ""


func _part(file: String) -> Variant:
	return (load(_dir.path_join(file)) as GDScript).new()


## os_shell.gd: asks the server.
func ask(_op: String, _data: Dictionary = {}) -> void:
	pass


## os_shell.gd: what the server says of whoever sits here.
func access_text(_key: String) -> String:
	return ""


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
