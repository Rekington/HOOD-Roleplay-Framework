extends VBoxContainer
## HOOD 2000: Add or Remove Programs: what is installed, Downloads, where a home computer gets more, and From Disk, for the
## install disks they carry. The server owns the licences, the lists and the clocks (modules/hoodnet.gd); this only shows
## them and asks. A slow download goes on while they do other things and waits while there is no line. MIT License,
## Copyright (c) 2026 Rekington. Design 5.3.

const STATES := {"buy": "Not owned", "get": "Yours to install", "space": "Needs more room", "here": "Installed here"}

var _os
var _tab := "installed"
var _ids: Array = []           # what the rows of the table are
var _table
var _about: Label
var _work: Button
var _bar: ProgressBar
var _end := 0                  # when the running download or disk is done, in ticks, 0 while it waits
var _left := 0.0               # what a waiting one still needs, in seconds
var _why := ""                 # why it waits
var _job := {}                 # what this tab shows the bar of: {id, left, long}, a slow download also `why`
var _long := 1.0


func setup(os, _id: String, args: Dictionary) -> void:
	_os = os
	_tab = String(args.get("tab", _tab)) if _store().has("rows") else "installed"
	add_theme_constant_override(&"separation", 6)
	_table = os.table([{"title": "Program", "wide": 2.0}, {"title": "Size", "wide": 0.7, "right": true}, {"title": "Price", "wide": 0.8, "right": true},
		{"title": "State", "wide": 1.7}], true, "Nothing to download")
	_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table.picked.connect(func(_i: int) -> void: _write())
	add_child(_table)
	_about = os.label("", 15, os.TEXT)
	_about.name = "About"
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.custom_minimum_size = Vector2(300, os.fs(15) * 2.6)   # without a width it is one word wide at first, and the window stays that tall
	add_child(_about)
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 8)
	add_child(line)
	_work = os.button("Buy", _press, Vector2(170, 34))
	_work.name = "Work"
	line.add_child(_work)
	_bar = os.progress(Vector2(240, 20))
	_bar.max_value = 100.0
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(_bar)


func _store() -> Dictionary:
	return _os.state["store"] if _os.state.get("store") is Dictionary else {}


func fill_toolbar(box: HBoxContainer) -> void:
	var tabs: Array = [["installed", "Installed"]]
	if _store().has("rows"):
		tabs.append(["net", "Downloads"])
	if _store().get("disks") is Dictionary:
		tabs.append(["disk", "From Disk"])
	box.add_child(_os.tabs(tabs, _tab, func(id: String) -> void:
		_tab = id
		_table.select(-1)
		_table.set_empty("No install disk on you" if id == "disk" else "Nothing to download")
		_fill()))
	_fill()


func open_args(args: Dictionary) -> void:
	if args.has("tab") and String(args["tab"]) != _tab:
		_os.close_window(_os.window_of(self).id, true)
		_os.open_program("add_remove", args)


func refresh(_state: Dictionary) -> void:
	_fill()


func _wares() -> Array:
	return (_store().get("rows", []) as Array).filter(func(row: Variant) -> bool: return row is Dictionary)


func _fill() -> void:
	var rows: Array = []
	if _tab == "net":
		_ids = _wares().map(func(row: Dictionary) -> String: return String(row["id"]))
		rows = _wares().map(func(row: Dictionary) -> Array:
			return [row["title"], "%d MB" % row["size"], GameState.format_money(int(row["price"])) if row["state"] == "buy" else "", STATES[row["state"]]])
	elif _tab == "disk":
		var mine: Dictionary = _store()["disks"] if _store().get("disks") is Dictionary else {}
		_ids = []
		for row: Dictionary in _wares():
			if int(mine.get(row["id"], 0)) > 0:
				_ids.append(String(row["id"]))
				rows.append([row["title"], "%d MB" % row["size"], "%d on you" % int(mine[row["id"]]), {"here": "Installed here", "space": "Needs more room"}.get(row["state"], "Ready to install")])
	else:
		_ids = []
		for row: Dictionary in _wares():
			if row["state"] == "here":
				_ids.append(String(row["id"]))
				rows.append([row["title"], "%d MB" % row["size"], "", "Downloaded"])
		for id: String in _os.all_programs():
			var row: Dictionary = _os.registry.row(id)
			if (_os.state.get("extra", []) as Array).has(id):
				continue   # part of something downloaded
			_ids.append("")
			rows.append([row["title"], "%d MB" % row["disk_mb"] if int(row["disk_mb"]) > 0 else "", "", "Included"])
	_table.set_rows(rows)
	var job: Variant = _store().get("disk" if _tab == "disk" else "down")
	_job = job if job is Dictionary else {}
	_why = str(_job.get("why", ""))
	_left = float(_job.get("left", 0.0))
	_end = Time.get_ticks_msec() + int(_left * 1000.0) if not _job.is_empty() and _why == "" else 0
	_long = maxf(float(_job.get("long", 1.0)), 0.1)
	_write()


func _picked() -> Dictionary:
	var on: int = _table.selected
	if on < 0 or on >= _ids.size():
		return {}
	for row: Dictionary in _wares():
		if String(row["id"]) == _ids[on]:
			return row
	return {}


func _write() -> void:
	var row := _picked()
	var stops := _stops()
	var how := String(row.get("state", ""))
	_bar.visible = not _job.is_empty()
	_work.visible = stops or not row.is_empty()
	_about.text = String(row.get("about", {"net": "Pick a program.", "disk": "The hardware store sells install disks." if _ids.is_empty() else "Pick a disk."}.get(_tab, "")))
	_work.disabled = not stops and (how == "space" or (how == "here" and _tab == "disk") or (how == "get" and _tab == "net" and not _job.is_empty()))
	if stops:
		_work.text = "Stop"
	elif _tab == "disk" and not row.is_empty():
		_work.text = "Put the disk in"
	elif not row.is_empty():
		_work.text = {"buy": "Buy for %s" % GameState.format_money(int(row["price"])), "get": "Download", "space": "Download", "here": "Remove"}[row["state"]]
	_os.write_status()


## Does the button stop what runs? A slow download only where it is picked, or nothing is: the others can be bought or removed meanwhile.
func _stops() -> bool:
	return not _job.is_empty() and (not _job.has("why") or _picked().is_empty() or String(_picked()["id"]) == String(_job.get("id", "")))


static func time_text(seconds: float) -> String:
	var left := ceili(maxf(seconds, 0.0))
	return "%d seconds" % left if left < 100 else "%d minutes" % ceili(left / 60.0)


func status_text() -> String:
	if _why != "":
		return "%s. The download goes on later, %s left" % [_why, time_text(_left)]
	if _end > 0:
		return "%s, %s left" % ["Reading the disk" if _tab == "disk" else "Receiving", time_text((_end - Time.get_ticks_msec()) * 0.001)]
	return "%d MB free" % int(_store()["free"]) if _store().has("free") else "%d programs" % _ids.size()


func _process(_delta: float) -> void:
	if not _job.is_empty() and is_visible_in_tree():
		var left := (_end - Time.get_ticks_msec()) * 0.001 if _end > 0 else _left
		_bar.value = clampf(1.0 - left / _long, 0.0, 1.0) * 100.0
		_os.write_status()


func _press() -> void:
	if _stops():
		_os.ask_for(_work, "disk_stop" if _tab == "disk" else "hoodnet_stop")
		return
	var row := _picked()
	if row.is_empty():
		return
	var id := String(row["id"])
	if _tab == "disk":
		_os.message("ask", "From Disk", "Install %s? The disk is used up, the licence is yours. Stay in your chair until it is done." % row["title"],
			[["Yes", func() -> void: _os.ask_for(_work, "disk_put", {"id": id}, true)], ["No", Callable()]])
		return
	match String(row["state"]):
		"buy":
			_os.message("ask", "HOOD.Net", "Buy %s for %s? The licence stays yours on every home computer." % [row["title"], GameState.format_money(int(row["price"]))],
				[["Yes", func() -> void: _os.ask_for(_work, "hoodnet_buy", {"id": id}, true)], ["No", Callable()]])
		"get":
			_os.ask_for(_work, "hoodnet_get", {"id": id}, true)
		"here":
			_os.message("ask", "Remove", "Remove %s from this computer? You can download it again." % row["title"],
				[["Yes", func() -> void: _os.ask_for(_work, "hoodnet_remove", {"id": id}, true)], ["No", Callable()]])
