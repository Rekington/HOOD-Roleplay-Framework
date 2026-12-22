extends Control
## HOOD 2000: the sunk field at the right of the taskbar: what is worth a look, the speaker, the line to the server, and the
## clock. MIT License, Copyright (c) 2026 Rekington. Style sheet 5.2, 19.3, 19.4.
##
## signs() says what is worth a look out of the numbers the server already sent. Four icons show at most; the others wait
## behind the arrow. Something new among them gets a balloon. Printer, mail and link icons come with their programs.

const MOST := 4                # icons that show; speaker and line are always two of them
const CELL := 20.0
const ARROW := 10.0
const WIDER := 24.0            # what "12:59 PM" needs more than "12:59"
const VOLUMES := [[100, "Loud"], [75, "Normal"], [40, "Quiet"], [20, "Very quiet"]]

var _os
var _clock: Label
var _shows := ""
var _hidden: Array = []


## The button of the hidden icons: a small triangle to the left.
class Arrow extends Button:
	var ink := Color.BLACK

	func _draw() -> void:
		var mid := floorf(size.y * 0.5)
		for i: int in 4:
			draw_rect(Rect2(3 + i, mid - i, 1, i * 2 + 1), ink)


func setup(os) -> void:
	_os = os
	mouse_filter = Control.MOUSE_FILTER_PASS
	_clock = os.label("", 17, os.TEXT)
	_clock.name = "Clock"
	_clock.add_theme_font_override(&"font", os.font("table"))
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_clock.mouse_filter = Control.MOUSE_FILTER_PASS
	_clock.clip_text = true   # else it keeps the width of "12:59 PM"
	os.context(_clock, _clock_menu)
	add_child(_clock)
	arrange()


func _draw() -> void:
	draw_style_box(_os.thin(_os.PANEL, true), Rect2(Vector2.ZERO, size))


## Its place and its size: the clock may be hidden, and "PM" needs room.
func arrange() -> void:
	var set_up: Dictionary = _os.store.settings
	var plain: float = _os.m("clock_w")
	var wide := (plain if bool(set_up["hour24"]) else plain + WIDER * (1.2 if _os.large else 1.0)) if bool(set_up["clock"]) else 0.0
	size = Vector2(_os.m("tray_w") - plain + wide, _os.m("start_h"))
	position = Vector2(_os.m("tray_x") + _os.m("tray_w") - size.x, 4)
	_clock.visible = wide > 0.0
	_clock.position = Vector2(size.x - wide - 5.0, 0)
	_clock.size = Vector2(wide, size.y)
	_clock.text = ""
	tell_time()
	fill()
	queue_redraw()
	if _os.bar != null and _os.bar.tray == self and _os.bar.is_node_ready():
		_os.bar.make_room()


## "14:02" as it is, or "2:02 PM". Pure.
static func hour(text: String, hour24: bool) -> String:
	if hour24 or text.length() < 4 or not text.contains(":"):
		return text
	var h := int(text.get_slice(":", 0))
	return "%d:%s %s" % [posmod(h + 11, 12) + 1, text.get_slice(":", 1), "PM" if h >= 12 else "AM"]


## Written only when the minute is another one.
func tell_time() -> void:
	var now := hour(GameState.clock_string(), bool(_os.store.settings["hour24"]))
	if _clock.text != now:
		_clock.text = now
		_os.tip(_clock, "Brookhatten, " + _cdate().today("day %d" % GameState.day))


func _clock_menu(_at: Vector2) -> Array:
	var flip := func(key: String) -> void:
		_os.store.set_setting(key, not bool(_os.store.settings[key]))
		arrange()
	return [{"id": "hour24", "text": "24 Hour Clock", "check": bool(_os.store.settings["hour24"]), "do": flip.bind("hour24")},
		{"id": "clock", "text": "Show Clock", "check": true, "do": flip.bind("clock")}, {"sep": true},
		_os.word("properties", _os.bar.properties)]


## What is worth a look, from the numbers the server sent: [{icon, tip, opens, first}]. first: as a balloon's, 1 is most.
func signs() -> Array:
	var out: Array = []
	var row: Dictionary = _os.DEVICES[_os.device]
	var state: Dictionary = _os.state
	if row.has("deals_in"):
		var deals: Variant = (state.get("ledger", {}) as Dictionary).get("deals")
		var waiting := 0
		for c: Variant in (deals as Dictionary).get("rows", []) if deals is Dictionary else []:
			if String(c.get("state", "")) == "open" and bool(c.get("may", false)) and not bool(c.get("mine", false)):
				waiting += 1
		if waiting > 0:
			out.append({"icon": "contracts", "tip": "Contracts to answer: %d" % waiting, "opens": row["deals_in"], "first": 5})
	if row.has("machines_in"):
		var stopped := 0
		var full := 0
		for one: Variant in state.get("rows", []):
			match String((one as Dictionary).get("status", "")):
				"full":
					full += 1
				"power", "off":
					stopped += 1
		if full > 0:
			out.append({"icon": "full", "tip": "Trays full: %d" % full, "opens": row["machines_in"], "first": 6})
		if stopped > 0:
			out.append({"icon": "stop", "tip": "Machines stopped: %d" % stopped, "opens": row["machines_in"], "first": 6})
	if row.has("bills_in"):
		var bills: Variant = (state.get("hearth", {}) as Dictionary).get("bills")
		if bills is Dictionary and int((bills as Dictionary).get("total", 0)) > 0:
			out.append({"icon": "bills", "tip": "Bills: %s to pay" % GameState.format_money(int(bills["total"])),
				"opens": row["bills_in"], "first": 4})
	var mail: Variant = state.get("mail")
	if mail is Dictionary and int(mail.get("new", 0)) > 0:
		out.append({"icon": "mail_new", "tip": "New letters: %d" % int(mail["new"]), "opens": "mail", "first": 3})
	var link: Variant = state.get("kst")
	if link is Dictionary and bool(link.get("on", false)):
		out.append({"icon": "link", "tip": "The Link is up", "opens": "network_wizard" if _os.can_open("network_wizard") else "browser", "first": 8})
	return out


## The line: no answer at all, not on the home's network, or well.
func _line() -> Dictionary:
	var home: Variant = _os.state.get("net")
	var off: bool = home is Dictionary and not bool((home as Dictionary).get("online", true))
	var tip := "Connected"
	if _os.lost():
		tip = "No answer"
	elif off:
		tip = String(home.get("text", "Not connected"))
	var web: Variant = _os.state.get("line")
	if not _os.lost() and web is Dictionary and bool((web as Dictionary).get("on", false)):
		return {"icon": "net", "tip": "Signed on to HOOD.Net", "opens": "online"}
	return {"icon": "netlost" if _os.lost() or off else "net", "tip": tip, "opens": "netmap" if _os.can_open("netmap") else "this"}


func fill() -> void:
	var all := signs()
	_news(all)
	var show := all.duplicate()
	show.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["first"]) < int(b["first"]))
	show = show.slice(0, MOST - 2)
	_hidden = all.filter(func(row: Dictionary) -> bool: return not show.has(row))
	var line := _line()
	all = all.filter(func(row: Dictionary) -> bool: return show.has(row))
	all.append({"icon": "speaker_mute" if _os.mute else "speaker", "tip": "Sound off" if _os.mute else "Volume", "opens": ""})
	all.append(line)
	var now := str(all) + str(_hidden) + str(size)
	if now == _shows:
		return
	_shows = now
	for child: Node in get_children():
		if child != _clock:
			remove_child(child)
			child.queue_free()
	var x := 3.0
	if not _hidden.is_empty():
		var more: Button = Arrow.new()
		more.name = "Hidden"
		more.set(&"ink", _os.TEXT)
		more.focus_mode = Control.FOCUS_ALL
		_os.flat_button(more, 0)
		more.position = Vector2(1, floorf((size.y - CELL) * 0.5))
		more.size = Vector2(ARROW, CELL)
		more.pressed.connect(_open_hidden.bind(more))
		_os.tip(more, "Show the hidden icons")
		add_child(more)
		x = ARROW + 2.0
	var step := CELL if not _hidden.is_empty() else CELL + 2.0
	for i: int in all.size():
		var row: Dictionary = all[i]
		var b: Button = _os.button("", Callable(), Vector2(CELL, CELL))
		b.name = "Sign_" + String(row["icon"])
		b.icon = _os.icon(String(row["icon"]), 16)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_os.flat_button(b, 2)
		b.custom_minimum_size = Vector2.ZERO
		b.position = Vector2(x + i * step, floorf((size.y - CELL) * 0.5))
		b.size = Vector2(CELL, CELL)
		_os.tip(b, String(row["tip"]))
		var opens := String(row["opens"])
		if opens == "":
			b.pressed.connect(_open_volume.bind(b))
			_os.context(b, func(_at: Vector2) -> Array: return _volume_menu())
		else:
			b.pressed.connect(func() -> void: _os.open_program(opens))
			_os.context(b, func(_at: Vector2) -> Array:
				return [_os.word("context_open", func() -> void: _os.open_program(opens), {"bold": true})])
		add_child(b)


func _open_hidden(from: Control) -> void:
	_os.open_menu(_hidden.map(func(row: Dictionary) -> Dictionary:
		return {"id": String(row["icon"]), "text": String(row["tip"]), "icon": String(row["icon"]),
			"do": func() -> void: _os.open_program(String(row["opens"]))}),
		{"at": from.get_global_rect(), "side": "above", "name": "HiddenIcons", "back": from})


func _open_volume(from: Control) -> void:
	_os.open_menu(_volume_menu(), {"at": from.get_global_rect(), "side": "above", "name": "Volume", "back": from})


func _volume_menu() -> Array:
	var out: Array = VOLUMES.map(func(row: Array) -> Dictionary:
		return {"id": "volume_%d" % row[0], "text": String(row[1]), "radio": int(row[0]) == _os.volume and not _os.mute,
			"do": _set_sound.bind(int(row[0]), false)})
	return out + [{"sep": true}, {"id": "mute", "text": "Mute", "check": _os.mute, "do": func() -> void: _set_sound(_os.volume, not _os.mute)}]


func _set_sound(volume: int, mute: bool) -> void:
	_os.volume = volume
	_os.mute = mute
	_os.store.set_setting("volume", volume)
	_os.store.set_setting("mute", mute)
	fill()


# ------------------------------------------------------------------ news

## A balloon for a sign that says something it did not say when somebody last looked.
func _news(all: Array) -> void:
	if _os.instant or _os.balloons == null:
		return
	var heads := {"contracts": "Contracts", "full": "Full tray", "stop": "Stopped", "bills": "Bills", "link": "Link", "mail_new": "Post's in!"}
	var now := {}
	for row: Dictionary in all:
		var icon := String(row["icon"])
		now[icon] = String(row["tip"])
		if _os._told.get(icon, "") != now[icon]:
			_os.balloons.say({"title": heads[icon], "text": now[icon] + ".", "icon": icon, "opens": row["opens"], "kind": icon,
				"first": row["first"]})
	var line := _line()
	if not _os.lost() and _os.state.has("net"):
		now["net"] = String(line["tip"])
		if now["net"] != _os._told.get("net", "Connected"):
			_os.balloons.say({"title": "Network", "text": now["net"] + ".", "icon": line["icon"], "opens": line["opens"], "kind": "net", "first": 2})
	else:
		now["net"] = _os._told.get("net", "Connected")
	_os._told = now


## Where a balloon's tail points: the icon, else the arrow when it is hidden, else the clock.
func spot(id: String) -> Vector2:
	var on := get_node_or_null(NodePath("Sign_" + id)) as Control
	if on == null and _hidden.any(func(row: Dictionary) -> bool: return row["icon"] == id):
		on = get_node_or_null(^"Hidden") as Control
	if on == null:
		on = _clock if _clock.visible else self
	return on.global_position + Vector2(floorf(on.size.x * 0.5), 0)


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
