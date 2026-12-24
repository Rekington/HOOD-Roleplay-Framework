extends HBoxContainer
## HOOD 2000: Inside the Case, opened from Device Manager (device_manager.gd): the open case. Pick a socket, pick a part you have on you, fit it; or take out what is
## in there. The server has the parts and the clock (modules/pc_parts.gd). The second slot is the Network Setup Wizard's; the
## one after it, for a Server Card, is there while the server has `net_cards` on.
## MIT License, Copyright (c) 2026 Rekington. Design 6.4.

const GROUPS := [["ram", "Memory", 2], ["bay", "Drives", 2], ["slot", "Cards", 2]]
const SOCKETS := {"ram": "Memory socket %d", "bay": "Drive bay %d", "slot": "Slot %d"}
## id -> [name, icon, what it does]
const PARTS := {
	"hood_rp_ram32": ["RAM Stick 32 MB", "hw_ram", "32 MB of memory."], "hood_rp_ram128": ["RAM Stick 128 MB", "hw_ram", "128 MB of memory."],
	"hood_rp_drive512": ["Hard Drive 512 MB", "hw_drive", "512 MB for programs, 64 MB for your documents."],
	"hood_rp_drive2g": ["Hard Drive 2 GB", "hw_drive", "2048 MB for programs, 256 MB for your documents."],
	"hood_rp_watchdog": ["Watchdog Card", "hw_card", "Tells you, wherever you are, when somebody guesses a password here."],
	"hood_rp_wifi": ["Wireless Card", "hw_card", "Wi-Fi takes over when the cable fails."],
	"hood_rp_server_card": ["Server Card", "hw_card", "Server Manager needs it."],
}
const KIND_OF := {"hood_rp_ram32": "ram", "hood_rp_ram128": "ram", "hood_rp_drive512": "bay", "hood_rp_drive2g": "bay", "hood_rp_watchdog": "slot", "hood_rp_wifi": "slot", "hood_rp_server_card": "slot"}
const DOCS := {"hood_rp_drive512": 64, "hood_rp_drive2g": 256}

var kind := "ram"
var at := 0
var _os
var _case: VBoxContainer
var _side: VBoxContainer
var _bar: ProgressBar
var _work: Button
var _part := ""                # picked from the pockets
var _end := 0                  # when the hands are done, in ticks
var _long := 4.0


func setup(os, _id: String) -> void:
	_os = os
	add_theme_constant_override(&"separation", 10)
	var paper := PanelContainer.new()
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paper.add_theme_stylebox_override(&"panel", os.bevel(os.SHADE, true))
	add_child(paper)
	_case = VBoxContainer.new()
	_case.name = "Case"
	_case.add_theme_constant_override(&"separation", 6)
	paper.add_child(_case)
	_side = VBoxContainer.new()
	_side.name = "Side"
	_side.custom_minimum_size.x = 230.0 * (1.2 if os.large else 1.0)
	_side.add_theme_constant_override(&"separation", 8)
	add_child(_side)
	_fill()


func _hw() -> Dictionary:
	return _os.state["hw"] if _os.state.get("hw") is Dictionary else {}


func _sockets(which: String) -> Array:
	var parts: Variant = _hw().get("parts")
	return parts[which] if parts is Dictionary and parts.get(which) is Array else []


func _have() -> Array:
	var have: Variant = _hw().get("have")
	return PARTS.keys().filter(func(id: String) -> bool: return KIND_OF[id] == kind and have is Dictionary and int(have.get(id, 0)) > 0)


func refresh(_state: Dictionary) -> void:
	var job: Variant = _hw().get("job")
	_long = maxf(float(job["long"]), 0.1) if job is Dictionary else _long
	_end = Time.get_ticks_msec() + int(float(job["left"]) * 1000.0) if job is Dictionary else 0
	_fill()


func fill_toolbar(_box: HBoxContainer) -> void:
	pass


func status_text() -> String:
	if _end > 0:
		return "Working in the case. Stay in your chair"
	return "%d MB memory    C: %d MB    D: %d MB" % [int(_hw().get("ram", 0)), int(_hw().get("disk", 0)), int(_hw().get("docs", 0))]


static func _clear(box: Container) -> void:
	for old: Node in box.get_children():
		box.remove_child(old)
		old.queue_free()


func _fill() -> void:
	if _case == null:
		return
	var had: String = String(_os.has_keys().name) if _os.has_keys() != null and is_ancestor_of(_os.has_keys()) else ""
	_clear(_case)
	for group: Array in GROUPS:
		_case.add_child(_os.label(group[1], 15, _os.TEXT))
		var grid := GridContainer.new()
		grid.columns = group[2]
		grid.add_theme_constant_override(&"h_separation", 6)
		grid.add_theme_constant_override(&"v_separation", 6)
		_case.add_child(grid)
		var list := _sockets(group[0])
		for i: int in list.size():
			grid.add_child(_socket(group[0], i, str(list[i])))
			if group[0] == "slot" and i == 0:
				grid.add_child(_second())
	_fill_side()
	if had != "":
		var again := find_child(had, true, false) as Control
		if again != null:
			_os.focus(again)


func _socket(which: String, i: int, id: String) -> Button:
	var b := _box(String(PARTS[id][0]) if PARTS.has(id) else "Empty", String(PARTS[id][1]) if PARTS.has(id) else "", func() -> void:
		kind = which
		at = i
		_part = ""
		_fill())
	b.name = "Socket_%s%d" % [which, i]
	b.toggle_mode = true
	b.set_pressed_no_signal(which == kind and i == at)
	return b


## What is written at a socket: the second slot is not in the list (_second), so the next one is the third.
static func slot_number(which: String, i: int) -> int:
	return i + 2 if which == "slot" and i > 0 else i + 1


func _box(text: String, icon: String, work: Callable) -> Button:
	var b: Button = _os.button(text, work, Vector2(120, 40))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if icon != "":
		b.icon = _os.icon(icon, 16)
	return b


## The other slot: what is in there is read, not touched, here.
func _second() -> Button:
	var card: Variant = _os.state.get("kst")
	var text := "Empty"
	if card is Dictionary and bool(card.get("card", false)):
		text = "Tunnel Card"
	elif _os.state.has("slot2"):
		text = "Unknown device"
	var b := _box(text, "hw_card" if text != "Empty" else "", func() -> void:
		kind = "second"
		at = 1
		_part = ""
		_fill())
	b.name = "Socket_second"
	b.toggle_mode = true
	b.set_pressed_no_signal(kind == "second")
	return b


func _words(text: String, color: Variant = null) -> Label:
	var l: Label = _os.label(text, 15, _os.TEXT if color == null else color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = _side.custom_minimum_size.x
	return l


func _fill_side() -> void:
	_clear(_side)
	_work = null
	_bar = null
	if kind == "second":
		_side.add_child(_words("Slot 2"))
		_side.add_child(_words("This slot is for network cards. The Network Setup Wizard works on it.", _os.TEXT_OFF))
		return
	var list := _sockets(kind)
	var id := str(list[at]) if at < list.size() else ""
	_side.add_child(_words(String(SOCKETS[kind]) % slot_number(kind, at)))
	if _end > 0:
		_side.add_child(_words("Working in the case."))
		_bar = _os.progress(Vector2(200, 20))
		_bar.max_value = 100.0
		_side.add_child(_bar)
		_work = _os.button("Stop", func() -> void: _os.ask_for(_work, "hw_stop", {}, true), Vector2(120, 34))
	elif PARTS.has(id):
		_side.add_child(_words(String(PARTS[id][0])))
		_side.add_child(_words(String(PARTS[id][2]), _os.TEXT_OFF))
		_work = _os.button("Take it out", _out.bind(id), Vector2(120, 34))
	else:
		var mine := _have()
		if mine.is_empty():
			_side.add_child(_words("Empty. You have no part for it on you."))
			_side.add_child(_words("The hardware store sells parts, a bench makes the better ones.", _os.TEXT_OFF))
			return
		if not mine.has(_part):
			_part = mine[0]
		_side.add_child(_words("Empty. You have on you:"))
		_side.add_child(_os.radios(mine.map(func(one: String) -> Array: return [one, "%s, %d" % [PARTS[one][0], int(_hw()["have"][one])]]), _part, func(one: String) -> void:
			_part = one
			_fill_side.call_deferred()))
		_side.add_child(_words(String(PARTS[_part][2]), _os.TEXT_OFF))
		_work = _os.button("Fit it", func() -> void: _os.ask_for(_work, "hw_fit", {"kind": kind, "at": at, "part": _part}, true), Vector2(120, 34))
	_work.name = "Work"
	_work.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_side.add_child(_work)
	_os.write_status()


## The memory in use and the documents are only known here: the server looks at the programs.
func _out(id: String) -> void:
	var has: Dictionary = _os.hardware()
	var ram := 32 if id == "hood_rp_ram32" else (128 if id == "hood_rp_ram128" else 0)
	if int(has["ram_used"]) > int(has["ram"]) - ram and int(has["ram"]) - ram >= 32:
		_os.message("error", "Hardware", "That memory is in use. Close some programs first.")
	elif DOCS.has(id) and _os.files.used() > _os.files.disk_mb() - int(DOCS[id]):
		_os.message("error", "Hardware", "Make room on D: first. Your documents would not fit.")
	else:
		_os.ask_for(_work, "hw_out", {"kind": kind, "at": at}, true)


func _process(_delta: float) -> void:
	if _end > 0 and _bar != null:
		_bar.value = clampf(1.0 - (_end - Time.get_ticks_msec()) / (_long * 1000.0), 0.0, 1.0) * 100.0
