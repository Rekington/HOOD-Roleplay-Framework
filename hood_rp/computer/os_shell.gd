extends "os_front.gd"
## HOOD 2000: the shell. It holds one sitting at a computer: the picture, the open windows, the menus and the boxes, and
## what the programs ask the server. A program gets it as `os`. It is behind the switch `pc_shell`; with that off
## views/computer_os.gd runs as before. MIT License, Copyright (c) 2026 Rekington. How to write for it:
## docs/computer_kit.md. The law: docs/hood_2000_style.md.
##
##   registry.gd      programs, folders, schemes, words         os_bar.gd, os_tray.gd    the taskbar
##   os_kit.gd        looks, sizes and pieces, and
##   os_front.gd      boxes, menus, tips: this extends both     os_start.gd              what is in the STARTUP menu
##   os_windows.gd    the windows as data, and the sums         os_desktop.gd            the icons
##   os_window.gd     a window as it is seen                    os_notes.gd              the cards at the right
##   os_hands.gd      keys, mouse, controller, clipboard        os_balloons.gd           balloons over the tray
##   os_menu.gd       every menu                                os_boot.gd               start, log on, shut down
##   os_box.gd        every box                                 os_asks.gd               what waits for the server
##   os_focus.gd, os_pointer.gd, os_switcher.gd                 glyphs.gd                the icons
##
## Six layers, from the back: Wall, Notes, Icons, Windows, Taskbar, Over (menus, boxes, balloons, tips).

var _paid_at := -100000        # when a message of the phone's own last went out, in msec
var net_view := {}             # the last answer about the home's network

signal paying(channel: String, data: Dictionary)   # a message of the phone's own went out (see pay)

const PHONE_ANSWERS := ["market_result", "auctions_result", "vehicles_result", "lease_result", "lease_setup_result", "cases_result",
	"credit_result", "car_finance_result", "car_sale_result", "insurance_result"]
const SAVER_AFTER := 60.0
const RECENT_MOST := 12
const WARM_DAYS := 3.0 / 1440.0   # city minutes after which the machine starts cold again


func setup(api, net_in: Node) -> void:
	kit_setup(api, net_in)
	registry = _part("registry.gd")
	DEVICES = registry.DEVICES
	PROGRAMS = registry.all()
	Windows = load(_dir.path_join("os_windows.gd"))
	fields = load(_dir.path_join("os_field.gd"))
	_decor = _part("decor.gd")
	model = Windows.new()
	model.changed.connect(_on_window)
	model.order_changed.connect(_on_order)
	hands = _part("os_hands.gd")
	menu = _part("os_menu.gd")
	asks = _part("os_asks.gd")
	store = _part("os_store.gd")
	files = _part("os_files.gd")
	files.setup(self)
	for part: Variant in [hands, menu, asks]:
		part.setup(self)
	look = registry.SCHEMES["blue"]
	set_process(false)
	net.on("net_view", func(d: Variant) -> void:   # the answer to ask("net_view"): the home's network, for the Network map
		if live and d is Dictionary and String((d as Dictionary).get("here", "")) != "":
			net_view = d
			for id: String in model.opened:
				if model.win(id).page.has_method(&"net_seen"):
					model.win(id).page.call(&"net_seen", net_view))
	net.on("pc_data", func(d: Variant) -> void:   # papers, dates and contacts for the programs: modules/computer_files.gd
		if not live or not d is Dictionary:
			return
		if String(d.get("kind", "")) == "logon" and booting():
			boot.heard(d)
		if String(d.get("kind", "")) == "line_idle":   # modules/webnet.gd: the modem line hangs up in half a minute
			message("ask", "HOOD.Net Online", "Are you still there?", [["Yes", func() -> void: ask("still_here")], ["Sign Off", func() -> void: ask("signoff")]])
		if String(d.get("kind", "")) == "papers" and d.get("rows") is Array:
			files.set_papers(d["rows"])
		files.network.heard(d)
		for id: String in model.opened:
			if model.win(id).page.has_method(&"data_seen"):
				model.win(id).page.call(&"data_seen", d))
	net.on("lease_result", func(d: Variant) -> void:   # renewed in Lease: the answer in its status bar too
		if live and DEVICES[device]["kind"] == "home" and d is Dictionary:
			note(bool((d as Dictionary).get("ok", false)), String((d as Dictionary).get("reason", "")), true))
	for channel: String in PHONE_ANSWERS:   # a button on a page of HOOD Browser sent the phone's own message
		net.on(channel, func(d: Variant) -> void:
			if not live or not d is Dictionary or Time.get_ticks_msec() - _paid_at > 6000 or model.of("browser").is_empty():
				return
			var said := str(d.get("text", d.get("reason", "")))
			if channel != "lease_result" or DEVICES[device]["kind"] != "home":
				note(bool(d.get("ok", false)), said if said != "" else "Done", true)
			for id: String in model.of("browser"):
				model.win(id).page.call(&"paid"))
	net.on("business_result", func(d: Variant) -> void:   # what the shop programs asked for, as the phone does
		if live and (DEVICES[device]["kind"] == "shop" or state.has("ledger")) and d is Dictionary:
			answered(bool((d as Dictionary).get("ok", false)), String((d as Dictionary).get("op", "")),
				String((d as Dictionary).get("text", ""))))


# ------------------------------------------------------------------ on and off

## Sits down at a machine. `first` is the state the server sent with it.
func start(device_id: String, first: Dictionary) -> void:
	if not DEVICES.has(device_id):
		return
	device = device_id
	state = first
	PROGRAMS = registry.all()
	scheme = String(DEVICES[device]["scheme"])
	look = registry.SCHEMES[scheme]
	store.open(_place(), not instant and not dark())
	files.open(store.dir)
	_photos_in(first)
	if registry.SCHEMES.has(store.machine["scheme"]):
		scheme = store.machine["scheme"]
		look = registry.SCHEMES[scheme]
	large = store.settings["large"] if store.dir != "" else large
	mute = store.settings["mute"]
	volume = store.settings["volume"]
	recent = store.machine["recent"].filter(func(id: Variant) -> bool: return id is String and registry.has(id) and not bool(registry.row(id)["private"])).slice(0, RECENT_MOST)
	net_view = {}
	drafts = {}
	hands.clip = {}
	_note = ""
	_quiet = 0.0
	_told = _told_at.get(_place(), {})
	if view == null:
		view = SubViewport.new()
		view.name = "ComputerView"
		view.size = SCREEN
		view.disable_3d = true
		view.transparent_bg = false
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(view)
		view.gui_focus_changed.connect(_on_focus)
	live = true
	_build()
	set_awake(true)
	boot.begin(_left_at.has(_place()) and absf(GameState.clock() - float(_left_at[_place()])) < WARM_DAYS)
	set_process(true)


func stop() -> void:
	if live:
		_last_used[_place()] = _cdate().now("Day %d, %s" % [GameState.day, GameState.clock_string()])
		_left_at[_place()] = GameState.clock()
		_told_at[_place()] = _told
		store.save()
	live = false
	set_process(false)
	set_awake(false)
	_forget()
	if root != null and is_instance_valid(root):
		root.queue_free()
	root = null
	state = {}
	hands.clip = {}


## "off", "boot" or "on" from the server (modules/pc_power.gd), "" while computers have no power button.
func power() -> String:
	return str(state.get("power", ""))


## Is it off, or still starting? Then the server sent nothing else.
func dark() -> bool:
	return power() in ["off", "boot"]


func _place() -> String:
	var who := "" if access_text("kind") in ["", "owner"] else "|%s:%s" % [access_text("kind"), access_text("user")]
	return "%s|%s%s" % [device, String(state.get("home", "")), who]


## What the server says of whoever sits here (modules/machines.gd): kind "owner", "crew", "visitor", "user" or "guest", name
## (of the computer), user. "" while computers have no users.
func access_text(key: String) -> String:
	var access: Variant = state.get("access")
	return str(access.get(key, "")) if access is Dictionary else ""


## May whoever sits here open this program of the system? `who` in its row: "owner", or "all" for a Guest too.
func _system_lets(row: Dictionary) -> bool:
	if String(row["when"]) != "" and not Array(String(row["when"]).split("|")).any(func(part: String) -> bool: return state.has(part)):
		return false
	if bool(row["hands"]) and state.get("hw") is Dictionary and bool(state["hw"].get("by_hand", false)):
		return false   # parts are fitted in the world now
	if access_text("kind") in ["", "owner"] or String(row["who"]) == "all":
		return true
	var rights: Variant = (state["access"] as Dictionary).get("rights")
	return String(row["who"]) != "owner" and rights is Dictionary and bool(rights.get("tools", false))


## When this player was last at this computer, "" when not since the game was started.
func last_used() -> String:
	return String(_last_used.get(_place(), ""))


## Draws while somebody looks at it, and rests while they look away.
func set_awake(on: bool) -> void:
	if view != null:
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on and live else SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	if not live:
		return
	boot.tick(delta)
	menu.tick(delta)
	asks.tick()
	balloons.tick(delta)
	store.tick(delta)
	_tip_tick(delta)
	_focus.call(&"tick")
	_tick -= delta
	if _tick <= 0.0:
		_tick = 1.0
		bar.tray.tell_time()
		notes.write_about()
	if Input.is_anything_pressed():   # the controller too
		wake()
	_quiet += delta
	if _quiet >= SAVER_AFTER * clampi(store.settings["saver_wait"], 1, 10) and store.settings["saver"] and not _saver.visible and not system_box() and not booting():
		hide_tip()
		menu.shut()
		_saver.visible = true


func resting() -> bool:
	return live and _saver != null and is_instance_valid(_saver) and _saver.visible


## Somebody is there: the screensaver goes. True when it was on.
func wake() -> bool:
	_quiet = 0.0
	if not resting():
		return false
	_saver.visible = false
	return true


## Another colour scheme, or Large Text. Everything is made anew: the open programs open again where they were.
func set_look(scheme_id: String, large_text: bool) -> void:
	if not registry.SCHEMES.has(scheme_id) or (scheme_id == scheme and large_text == large):
		return
	scheme = scheme_id
	look = registry.SCHEMES[scheme]
	large = large_text
	_sizes = {}
	if not live:
		return
	var were: Array = model.opened.map(func(id: String) -> Array:
		var w = model.win(id)
		return [w.program, w.args, w.restore if w.big else w.rect, w.big, w.minimised])
	_build()
	boot.skip()
	balloons.begin()
	for row: Array in were:
		var id := open_program(String(row[0]), row[1])
		if id == "":
			continue
		_place_window(id, row[2])
		if bool(row[3]):
			toggle_big(id)
		if bool(row[4]):
			minimise(id)


# ------------------------------------------------------------------ what the server says

## Fresh numbers from the server.
func set_state(fresh: Dictionary) -> void:
	if live and boot.stage == "safe":   # it goes off, and the player gets up in a moment
		state["power"] = str(fresh.get("power", ""))
		return
	if live and str(fresh.get("power", "")) != power() and (dark() or str(fresh.get("power", "")) in ["off", "boot"]):
		_switched(fresh)
		return
	var before := programs_on()
	var was := "%s|%s|%s" % [access_text("kind"), access_text("user"), access_text("set")] if live else ""
	if live and was != "||" and was != "%s|%s|%s" % [str(fresh.get("access", {}).get("kind", "")), str(fresh.get("access", {}).get("user", "")), str(fresh.get("access", {}).get("set", ""))]:
		_somebody_else(fresh)
		return
	state = fresh
	set_lost(false)
	if not live:
		return
	_photos_in(fresh)
	if boot.locked() and not booting():
		boot.begin(true)
	if programs_on() != before:   # a switch changed: no dead buttons
		for id: String in model.opened.duplicate():
			if not _known(model.win(id).program):
				close_window(id, true)
		desktop.fill()
		menu.shut()
		clean_recent()
	for id: String in model.opened:
		_refresh(id)
	_write_status()
	bar.tray.fill()
	notes.fill()


## The photos of who sits here become files (os_files.gd set_photos).
func _photos_in(from: Dictionary) -> void:
	var cam: Variant = from.get("cam")
	if cam is Dictionary and cam.get("files") is Array:
		files.set_photos(cam["files"])


## The computer went on or off, started or is through with it: everything begins anew.
func _switched(fresh: Dictionary) -> void:
	store.save()
	start(device, fresh)
	set_lost(false)
	boot.begin(false)


## Another one sits here now: somebody logged on or off, or the computer got its name. Everything closes.
func _somebody_else(fresh: Dictionary) -> void:
	store.save()
	start(device, fresh)
	_left_at[_place()] = GameState.clock()
	boot.begin(true)


## Fresh numbers into a window, when there are other ones. One that is put away catches up when it comes back.
func _refresh(id: String, force := false) -> void:
	var w = model.win(id)
	if w == null or (w.minimised and not force):
		return
	var needs: Array = registry.row(w.program).get("needs", [])
	if not needs.is_empty():
		var mark := needs.map(func(key: Variant) -> Variant: return state.get(String(key))).hash()
		if not force and int(_seen.get(id, 0)) == mark:
			return
		_seen[id] = mark
	w.page.refresh(state)


## What the server said to the last ask: in the status bar of the window in front until the next one, and `box`: a
## refusal in a message box too.
func note(ok: bool, text: String, box := false) -> void:
	_note = text
	_note_bad = not ok
	if not live:
		return
	_write_status()
	if box and not ok and text != "":
		message("error", String(model.front().title) if model.front() != null else String(DEVICES[device]["os"]), text)


## An answer to one of the phone's own messages: as note(), and to the programs, one of which sent it.
func answered(ok: bool, op: String, text: String, rq := 0) -> void:
	note(ok, text, true)
	for id: String in model.opened:
		tell(model.win(id).page, ok, op, rq)


func tell(page: Control, ok: bool, op: String, rq: int) -> void:
	if not page.has_method(&"answered"):
		return
	if page.get_method_argument_count(&"answered") >= 3:
		page.call(&"answered", ok, op, rq)
	else:
		page.call(&"answered", ok, op)


## The answer to an ask of ours (computer_result, or a computer_state with no text). rq 0: from a server that does not
## count them.
func result(rq: int, ok: bool, text: String) -> void:
	if booting() and not ok:
		boot.refused(text)
	if rq > 0 and asks.waits_for(rq):
		asks.answer(rq, ok, text)
	elif text != "" and not asks.dropped(rq):
		note(ok, text)


## No answer from the server for a while.
func set_lost(on: bool) -> void:
	if not live or (_lost != null) == on:
		return
	if on:
		menu.shut()
		boot.skip(true)
		asks.forget()
		_lost = _open_box("", {"title": "No answer", "kind": "netlost", "text": "The line is dead quiet. Nothing is lost.",
			"buttons": [["Try again", func() -> void: asked.emit("ping", {})], ["Leave", func() -> void: leave_asked.emit()]],
			"no_close": true, "stay": true})
		sound(&"ui_error", SOUND)
	else:
		var was := _lost
		_lost = null
		shut_box(was)
	bar.tray.fill()


func lost() -> bool:
	return _lost != null


## This machine's programs that are switched on, system ones left out. A state without `programs` has them all. A program
## a part brought itself (registry.add) says its machines in `devices`.
func programs_on() -> Array:
	var all: Array = (DEVICES[device]["programs"] as Array).duplicate() if DEVICES.has(device) else []
	for id: String in registry.ids():
		var row: Dictionary = registry.row(id)
		if not all.has(id) and not bool(row["system"]) and (row.get("devices", []) as Array).has(device):
			all.append(id)
	for id: Variant in state.get("extra", []) if state.get("extra") is Array else []:   # downloaded onto this one (add_remove.gd)
		if id is String and registry.has(id) and not all.has(id):
			all.append(id)
	var on: Variant = state.get("programs")
	return all.filter(func(id: String) -> bool:
		var when := String(registry.row(id)["when"])   # shown only while the server sends that part of the state
		return state.has(when) if when != "" else (not on is Array or (on as Array).has(id)))


## Every program somebody here may open, the system's own too.
func all_programs() -> Array:
	return programs_on() + registry.ids().filter(func(id: String) -> bool:
		var row: Dictionary = registry.row(id)
		return bool(row["system"]) and _system_lets(row))


func _known(id: String) -> bool:
	return registry.has(id) and (_system_lets(registry.row(id)) if bool(registry.row(id)["system"]) else programs_on().has(id))


func can_open(id: String) -> bool:
	return live and _known(id)


func ask(op: String, data: Dictionary = {}) -> void:
	if op == "ping":   # two windows that want fresh numbers at once are one ask
		if Time.get_ticks_msec() - _last_ping < 250:
			return
		_last_ping = Time.get_ticks_msec()
	asked.emit(op, data)


## An ask that waits for its answer (style sheet 16): `from`, the control that was pressed, is greyed until it comes; a
## refusal shows in the status bar and, with `box`, in a message box. False when the same one is still waiting.
func ask_for(from: Control, op: String, data: Dictionary = {}, box := false) -> bool:
	return asks.begin(from, op, data, box)


## Pays, orders or changes something with the same message the phone sends; the module it belongs to checks and answers.
func pay(channel: String, data: Dictionary) -> void:
	_paid_at = Time.get_ticks_msec()
	paying.emit(channel, data)
	if not held:
		net.request(channel, data)


func signs() -> Array:
	return bar.tray.signs()


# ------------------------------------------------------------------ building it

func _forget() -> void:
	menu.forget()
	hands.forget()
	model.clear()
	asks.forget()
	_boxes = {}
	_lost = null
	_tip_for = null
	_seen = {}
	_hidden = []
	_menu_bar = ""
	_menu_word = -1


func _build() -> void:
	if root != null and is_instance_valid(root):
		view.remove_child(root)
		root.queue_free()
	_forget()
	_styles.clear()
	root = Control.new()
	root.name = "Desk"
	root.theme = make_theme()
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	root.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	root.size = Vector2(SCREEN)
	var ears := Ears.new()
	ears.name = "Ears"
	ears.hands = hands
	root.add_child(ears)
	root.add_child(rect("Back", Rect2(Vector2.ZERO, Vector2(SCREEN)), look["desktop"]))
	var wall: Control = _decor.Wall.new()
	wall.name = "Wall"
	wall.set(&"device", String(store.machine["wall"]) if String(store.machine["wall"]) != "" else device)
	var own: Image = files.picture(String(store.machine["wall"]))
	if own != null:
		wall.set(&"own", ImageTexture.create_from_image(own))
	wall.set(&"look", look)
	wall.set(&"type", font("main"))
	wall.size = work_area().size
	root.add_child(wall)
	desktop = _add("os_desktop.gd", "Desktop", root)   # under the cards: it hears the clicks on the bare desktop
	notes = _add("os_notes.gd", "Notes", root)
	_windows = _layer("Windows", work_area().size)
	bar = _add("os_bar.gd", "Taskbar", root)
	over = _layer("Over", Vector2(SCREEN))
	balloons = _add("os_balloons.gd", "Balloons", over)
	switcher = _add("os_switcher.gd", "Switcher", over)
	_focus = _add("os_focus.gd", "Focus", root)
	_tip = label("", 15, TEXT)
	_tip.name = "Tip"
	var box := lined(TIP).duplicate() as StyleBoxFlat
	box.content_margin_left = 5
	box.content_margin_right = 5
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	_tip.add_theme_stylebox_override(&"normal", box)
	_tip.visible = false
	root.add_child(_tip)
	boot = _add("os_boot.gd", "Boot", root)
	_saver = _new_saver(device, "", Vector2(SCREEN))
	_saver.visible = false
	root.add_child(_saver)
	var glass: Control = _decor.Glass.new()
	glass.size = Vector2(SCREEN)
	root.add_child(glass)
	_pointer = _add("os_pointer.gd", "Pointer", root)
	view.add_child(root)
	for part: Node in [notes, desktop, bar, balloons, switcher, _focus, boot]:
		part.call(&"setup", self)


func _add(file: String, node_name: String, into: Control) -> Control:
	var part: Control = _part(file)
	part.name = node_name
	into.add_child(part)
	return part


func _layer(node_name: String, size_of: Vector2) -> Control:
	var layer := Control.new()
	layer.name = node_name
	layer.size = size_of
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(layer)
	return layer


## The same size, for programs written before.
func room() -> Vector2:
	return work_area().size


## Hears every click before the controls do.
class Ears extends Node:
	var hands

	func _input(event: InputEvent) -> void:
		if hands.os.live:
			hands.heard(event)


# ------------------------------------------------------------------ windows

## Opens a program, or brings its window back. `args` go to its setup. Returns the window's id, "" when it did not open.
func open_program(id: String, args: Dictionary = {}) -> String:
	if not can_open(id) or system_box() or boot.locked():
		return ""
	boot.skip()
	menu.shut()
	var manifest: Dictionary = registry.row(id)
	var ours: Array = model.of(id)
	if ours.size() >= maxi(int(manifest["instances"]), 1):
		var there := String(ours[0])
		_bring_back(there)
		if not args.is_empty() and model.win(there).page.has_method(&"open_args"):
			model.win(there).page.call(&"open_args", args)
		return there
	if model.opened.size() >= model.MOST:
		message("warn", String(manifest["title"]), "Not enough memory. Close a program.")
		return ""
	var has := hardware()
	if int(has["ram_used"]) + int(manifest["ram_mb"]) > int(has["ram"]):
		message("warn", String(manifest["title"]), "Not enough memory. Close a program.")
		return ""
	var page := _page(String(manifest["script"]))
	if page == null:
		message("error", String(manifest["title"]), "This program cannot start. Close it and try again.")
		return ""
	var w = Windows.Win.new()
	w.id = model.free_id(id)
	w.program = id
	w.title = String(manifest["title"])
	w.icon = String(manifest["icon"])
	w.args = args
	w.fixed = bool(manifest["fixed"])
	w.private = bool(manifest["private"])
	w.page = page
	page.name = "Page"
	w.node = _new_window(w, manifest)
	if page.get_method_argument_count(&"setup") >= 3:
		page.call(&"setup", self, id, args)
	else:
		page.call(&"setup", self, id)
	w.node.call(&"fill", page, page.call(&"menus") if page.has_method(&"menus") else [])
	var at: Vector2 = model.next_place(m("cascade"))
	var size := _scaled(manifest["size"])
	var kept: Array = _sizes.get("%s|%s" % [device, id], [])
	if not kept.is_empty() and not w.fixed:
		size = kept[0]
	var least := size if w.fixed else _scaled(manifest["min"])
	w.small = least.max(page.get_combined_minimum_size() + w.node.call(&"frame_size")).min(work_area().size)
	w.rect = Windows.fit(Rect2(at, size), w.small, work_area())
	_note = ""
	if not bool(manifest["system"]) and not w.private:
		recent.erase(id)
		recent.push_front(id)
		recent = recent.slice(0, RECENT_MOST)
		store.put("recent", recent.duplicate())
	model.add(w)
	_refresh(w.id, true)
	_write_status()
	if not kept.is_empty() and bool(kept[1]):
		toggle_big(w.id)
	_fade_in(w.node)
	fly(bar.task_rect(w.id), w.rect)
	sound(&"ui_open", SOUND)
	_hidden = []
	focus(w.id)
	return w.id


## {ram, ram_used, disk, disk_used} in MB. One record, for every program that shows it.
func hardware() -> Dictionary:
	var ram: int = registry.SYSTEM_RAM
	for id: String in model.opened:
		ram += int(registry.row(model.win(id).program)["ram_mb"])
	var disk: int = registry.SYSTEM_DISK
	for id: String in all_programs():
		disk += int(registry.row(id)["disk_mb"])
	var parts: Dictionary = state["hw"] if state.get("hw") is Dictionary else {}   # what is in the case (hardware.gd)
	return {"ram": int(parts.get("ram", registry.RAM_MB)), "ram_used": ram, "disk": int(parts.get("disk", registry.DISK_MB)), "disk_used": disk}


## Another wallpaper: one of WALLS, a picture of the player's own, "" for the one the machine came with.
func set_wall(id: String) -> void:
	store.put("wall", id)
	var wall: Control = root.get_node("Wall")
	var own: Image = files.picture(id)
	wall.set(&"device", id if id != "" else device)
	wall.set(&"own", ImageTexture.create_from_image(own) if own != null else null)
	wall.queue_redraw()


## Takes a picture of the screen into My Documents. "" or why not.
func capture() -> String:
	for id: String in model.opened:
		if model.win(id).private and not model.win(id).minimised:
			return "Cannot capture this window."
	var shot: Image = view.get_texture().get_image()
	if shot == null or shot.is_empty():
		return "The screen gave no picture."
	shot.convert(Image.FORMAT_RGB8)
	shot.resize(files.PICTURE_SIZE.x, files.PICTURE_SIZE.y, Image.INTERPOLATE_BILINEAR)
	return files.make_picture(files.free_name("Screen " + _cdate().day(GameState.day, "day %d" % GameState.day), "d"), "d", shot)[1]


## A program's page from its script. One without a path lies beside this file; a part that brings its own says where.
func _page(file: String) -> Control:
	if made.has(file):
		return made[file].new()
	var script := load(file if file.contains("/") else _dir.path_join(file)) as GDScript
	return script.new() as Control if script != null and script.can_instantiate() else null


func _new_window(w, manifest: Dictionary) -> Control:
	var node: Control = _part("os_window.gd")
	node.call(&"setup", self, w, manifest)
	node.visible = false
	_windows.add_child(node)
	var id: String = w.id
	node.connect(&"pressed_close", close_window.bind(id))
	node.connect(&"pressed_minimise", minimise.bind(id))
	node.connect(&"pressed_big", toggle_big.bind(id))
	node.connect(&"wants_rect", func(to: Rect2) -> void: _place_window(id, to))
	node.connect(&"wants_system", func(at: Vector2) -> void: open_menu(system_menu(id), {"at": at, "name": "System"}))
	return node


func _scaled(size: Vector2) -> Vector2:
	if not large:
		return size
	return ((size * 1.2 / 4.0).floor() * 4.0).min(work_area().size)


## The window a program's control lies in, as its record (os_windows.gd Win); null on the desktop.
func window_of(control: Node) -> RefCounted:
	for id: String in model.opened:
		var w = model.win(id)
		if w.node == control or (w.node as Node).is_ancestor_of(control) or (_boxes.has(id) and (_boxes[id] as Node).is_ancestor_of(control)):
			return w
	return null


## "Program: thing" in the title of the window this control lies in; "" is the program alone.
func set_title(control: Control, thing: String) -> void:
	var w = window_of(control)
	if w != null:
		var plain := String(registry.row(w.program)["title"])
		w.title = "%s: %s" % [plain, thing] if thing != "" else plain
		model.changed.emit(w)


## Something happened in a window that is not in front: its button on the taskbar says so.
func news(control: Control) -> void:
	var w = window_of(control)
	if w != null and w != model.front() and not w.news:
		w.news = true
		model.changed.emit(w)


func _place_window(id: String, to: Rect2) -> void:
	var w = model.win(id)
	if w != null and not w.big:
		model.set_rect(id, Windows.fit(to, w.small, work_area()))


func toggle_big(id: String) -> void:
	var w = model.win(id)
	if w != null:
		hide_tip()
		model.set_big(id, not w.big, work_area())


## The window in front, null on the bare desktop.
func front() -> Control:
	return model.front().node if model.front() != null else null


## The window in front, or the whole desktop when none is open.
func on_top() -> Control:
	return front() if front() != null else root


## Closes the window in front.
func close_program() -> void:
	if model.front() != null:
		close_window(model.front().id)


## Closes a window. The program may ask first: its can_close() gives false, and it calls os.close_window(id, true) when it
## has its answer. False when the window is still there.
func close_window(id: String, force := false) -> bool:
	var w = model.win(id)
	if w == null:
		return true
	if not force:
		if w.hung:
			_open_box("", {"title": String(w.title), "kind": "ask", "text": "End this program now?",
				"buttons": [["Yes", func() -> void: close_window(id, true)], ["No", Callable()]]})
			return false
		if _boxes.has(id):
			(_boxes[id] as Control).call(&"flash")
			return false
		if w.page.has_method(&"can_close") and not bool(w.page.call(&"can_close")):
			return false
	menu.shut()
	asks.drop(id)
	if not w.fixed:
		_sizes["%s|%s" % [device, w.program]] = [w.restore.size if w.big else w.rect.size, w.big]
	if not w.minimised:
		fly(w.rect, Rect2(w.rect.get_center() - Vector2(60, 12), Vector2(120, 24)))
	if _boxes.has(id):
		(_boxes[id] as Control).queue_free()
		_boxes.erase(id)
	var node: Control = w.node
	node.name = "Closed"
	node.visible = false
	node.queue_free()
	_seen.erase(id)
	_note = ""
	hide_tip()
	sound(&"ui_close", SOUND)
	model.remove(id)
	focus_again()
	return true


func minimise(id: String) -> void:
	var w = model.win(id)
	if w == null or w.minimised:
		return
	fly(w.rect, bar.task_rect(id))
	hide_tip()
	model.minimise(id)
	focus_again()


func _bring_back(id: String) -> void:
	var w = model.win(id)
	if w == null:
		return
	var away: bool = w.minimised
	if away or w != model.front():
		model.raise(id)
	if away:
		_refresh(id, true)
		_fade_in(w.node)
		fly(bar.task_rect(id), w.rect)
	focus(id)


## Brings a window to the front, back from the taskbar too: the switcher and the taskbar's menus.
func show_window(id: String) -> void:
	_bring_back(id)


## A press on a window's button on the taskbar: puts it away when it is in front, else brings it there.
func press_task(id: String) -> void:
	menu.shut()
	if model.front() != null and model.front().id == id:
		minimise(id)
	else:
		_bring_back(id)


## The window used before this one: the pad's shoulder buttons.
func next_window(step := 1) -> void:
	if not model.used.is_empty() and not booting() and not system_box():
		_bring_back(String(model.used[1 % model.used.size()] if step > 0 else model.used[-1]))


## Puts every window away, or the same ones back.
func show_desktop() -> void:
	menu.shut()
	var shown: Array = model.stack.filter(func(id: String) -> bool: return not model.win(id).minimised)
	if shown.is_empty():
		for id: String in _hidden:
			if model.win(id) != null:
				model.raise(id)
				_refresh(id, true)
	else:
		for id: String in shown:
			model.minimise(id)
	_hidden = shown
	focus_again()


## "cascade", "tile_h" or "tile_v", for every window that shows.
func arrange(how: String) -> void:
	var shown: Array = model.stack.filter(func(id: String) -> bool: return not model.win(id).minimised)
	var left: Array = shown.duplicate()
	if how != "cascade" and not shown.is_empty():
		var parts: Array = Windows.shares(shown.size(), work_area(), how == "tile_v")
		for i: int in shown.size():
			var w = model.win(shown[i])
			if w.fixed or w.small.x > parts[i].size.x or w.small.y > parts[i].size.y:
				continue
			left.erase(shown[i])
			_unbig(shown[i])
			model.set_rect(shown[i], parts[i])
	for i: int in left.size():
		_unbig(left[i])
		_place_window(left[i], Rect2(Windows.cascade(i, m("cascade")), model.win(left[i]).rect.size))


func _unbig(id: String) -> void:
	if model.win(id).big:
		toggle_big(id)


## A record changed: its window and its button show it.
func _on_window(w) -> void:
	if w.node == null:
		return
	w.node.call(&"show_record")
	bar.paint()
	_lay_boxes()


## Windows came, went or changed places.
func _on_order() -> void:
	if not live or bar == null:
		return
	var top = model.front()
	for id: String in model.stack:
		var w = model.win(id)
		_windows.move_child(w.node, -1)
		if _boxes.has(id):
			_windows.move_child(_boxes[id], -1)
		w.node.call(&"light", w == top)
	_lay_boxes()
	bar.fill()
	_write_status()


func _write_status() -> void:
	var top = model.front()
	for id: String in model.opened:
		var w = model.win(id)
		var line: Label = w.node.get(&"status")
		var waits: bool = asks.slow(id)
		var said: bool = w == top and _note != "" and not waits
		line.text = "Please wait..." if waits else (_note if said else String(w.page.call(&"status_text")))
		line.add_theme_color_override(&"font_color", (BAD if _note_bad else GOOD) if said else TEXT)


## The status bars again, for a program whose own line changed.
func write_status() -> void:
	if live:
		_write_status()


## A press on a window behind brings it to the front; the press still does its work.
func raise_at(at: Vector2) -> void:
	if not work_area().has_point(at):
		return
	for i: int in range(model.stack.size() - 1, -1, -1):
		var w = model.win(model.stack[i])
		if not w.minimised and (w.rect.has_point(at) or (_boxes.has(w.id)
				and (_boxes[w.id].get(&"panel") as Control).get_global_rect().has_point(at))):
			if w != model.front():
				model.raise(w.id)
				focus(w.id)
			return


# ------------------------------------------------------------------ who has the keys

## The one way the keys go to something: a window's id, or a control.
func focus(what: Variant) -> void:
	if not live:
		return
	if what is String:
		_focus_window(what)
		return
	if not is_instance_valid(what):   # it went away while this waited
		return
	var c := what as Control
	if c == null or not c.is_visible_in_tree() or c.focus_mode == Control.FOCUS_NONE:
		return
	c.grab_focus()
	if c is LineEdit:
		(c as LineEdit).edit()   # it waits for Enter before it takes keys otherwise


func _focus_window(id: String) -> void:
	var w = model.win(id)
	if w == null:
		return
	if _boxes.has(id):
		focus(_boxes[id].call(&"first"))
		return
	var to: Control = w.keys if w.keys != null and is_instance_valid(w.keys) and w.keys.is_visible_in_tree() else null
	if to == null:
		to = first_button(w.node.get(&"tools"))
	if to == null:
		to = _first_stop(w.page)
	if to != null:
		focus(to)
	elif view.gui_get_focus_owner() != null:
		view.gui_release_focus()


## The keys go back to what is in front: a box, the window, or the desktop.
func focus_again() -> void:
	if not live or booting():
		return
	if system_box():
		focus(_boxes[""].call(&"first"))
	elif model.front() != null:
		focus(String(model.front().id))
	else:
		desktop.take_keys()


## The control that has the keys, null for none.
func has_keys() -> Control:
	return view.gui_get_focus_owner() if view != null else null


func _on_focus(to: Control) -> void:
	var w = window_of(to) if live else null
	if w != null and (w.node as Node).is_ancestor_of(to):
		w.keys = to


## What the keys walk through: the box that is up, the window in front, else everything.
func scope() -> Control:
	if box_up() != null:
		return box_up().get(&"panel")
	return front() if front() != null else root


## May the keys go to this control now?
func may_have(to: Control) -> bool:
	return scope() == to or scope().is_ancestor_of(to)


## The first thing in a page the keys can stand on: a field or a button, whichever comes first.
func _first_stop(page: Control) -> Control:
	var b := first_button(page)
	for node: Node in page.find_children("*", "Control", true, false):
		if node == b:
			break
		if (node is LineEdit or node is TextEdit) and (node as Control).is_visible_in_tree() and bool(node.get(&"editable")):
			return node as Control
	return b


## The first button the keys can press; the heads of a list come after its rows.
func first_button(from: Node) -> Button:
	var late: Button = null
	for node: Node in from.find_children("*", "Button", true, false):
		var b := node as Button
		if b.is_visible_in_tree() and not b.disabled and b.focus_mode == Control.FOCUS_ALL:
			if not b.has_meta(PadNav.LAST_META):
				return b
			if late == null:
				late = b
	return late


## True while a text field takes the keys.
func typing() -> bool:
	return live and (has_keys() is LineEdit or has_keys() is TextEdit)


## What the controller walks. A menu or box that is open shuts the rest out by itself (PadNav.MODAL_META).
func pad_roots() -> Array:
	if root == null or not is_instance_valid(root) or resting():
		return []
	if booting() or front() == null or box_up() != null or menu.is_open():
		return [root]
	return [front(), bar]


## See os_hands.gd. The seat (computer_window.gd) calls these.
func shortcut(event: InputEventKey) -> bool:
	return live and hands.key(event)


func right_click(at: Vector2) -> void:
	if live:
		hands.right_click(at)


func pad(event: InputEvent) -> bool:
	return live and hands.pad(event)


## One step back: a move by the keys, the switcher, a menu, a box, the window in front. False when there is nothing left
## to close: the player gets up.
func back() -> bool:
	if not live:
		return false
	if wake():
		return true
	if booting():
		return boot.back()
	if hands.carrying():
		hands.carry_end(false)
	elif desktop.busy():
		desktop.back()
	elif switcher.visible:
		switcher.cancel()
	elif menu.is_open():
		menu.back()
	elif lost():
		return false
	elif box_up() != null:
		box_up().call(&"close")
	elif front() != null:
		close_program()
	else:
		return desktop.back()
	return true


## Where the mouse is on the desktop. Our own arrow only shows while the game hides its pointer.
func point(at: Vector2, on: bool) -> void:
	if _pointer != null and is_instance_valid(_pointer):
		_pointer.call(&"show_at", at, on and not Pad.nav_active() and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE \
			and Input.mouse_mode != Input.MOUSE_MODE_CONFINED, view.gui_get_hovered_control())
