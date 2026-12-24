extends Control
## HOOD 2000: who sits here: the Log On box, where everybody says a name and a password, the owner too; the recovery of a
## forgotten one; and the first time at a computer of one's own. os_boot.gd shows it; the server (modules/machines.gd)
## decides everything. MIT License, Copyright (c) 2026 Rekington. Design 4.

const BOX := Rect2(210, 120, 380, 262)
const BOX_LARGE := Rect2(172, 120, 456, 326)
const SETUP := Rect2(140, 80, 520, 440)
const SETUP_LARGE := Rect2(92, 30, 616, 560)
const NOTE := "Use a made up password. Never a real one."
## User names the server keeps for itself (modules/machines.gd RESERVED). "user" was once written in for owners who never chose it.
const RESERVED := ["admin", "administrator", "root", "system", "police", "guest", "user"]

var _os
var _panel: Panel
var _bar: ProgressBar
var _text: Label
var _user: LineEdit
var _pass: LineEdit
var _buttons := {}
var _busy := false
var _late := 0.0
var _wait := 0.0
var _hint := false
var _wizard
var _work: ProgressBar         # runs while a password is recovered
var _gone := 0.0
var _owner_name := ""
var _given := {"name": "Home", "user": "", "pass": "", "hint": "", "visitors": true, "guest": false}
var _again := false            # the owner's own computer had a user name they never chose: they choose it now (access.rename)


## "" when whoever sits here may go on to the desktop, "setup" when their own computer has no password yet, or its owner a
## user name they never chose (rename), "logon" for everybody who has not said a name and a password. Pure.
static func needs(state: Dictionary) -> String:
	var access: Variant = state.get("access")
	if not access is Dictionary:
		return ""
	if str(access.get("kind", "")) == "visitor":
		return "setup" if access.get("rename") == true else "logon"
	return "setup" if str(access.get("kind", "")) == "owner" and not bool(access.get("set", true)) else ""


func _frame(box: Rect2, heading: String) -> float:
	_panel = Panel.new()
	_panel.name = "Panel"
	_panel.position = box.position
	_panel.size = box.size
	_panel.add_theme_stylebox_override(&"panel", _os.frame())
	_panel.set_meta(PadNav.MODAL_META, true)
	add_child(_panel)
	_panel.add_child(_os.rect("Strip", Rect2(3, 3, box.size.x - 6.0, _os.m("title")), _os.look["bar"]))
	var head: Label = _os.bold(heading, 16, _os.look["bar_text"])
	_put(head, Rect2(9, 3, box.size.x - 18.0, _os.m("title")))
	head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return 3.0 + _os.m("title")


## Another box in the place of this one.
func _reset() -> void:
	if _panel != null:
		remove_child(_panel)
		_panel.queue_free()
	_panel = null
	_bar = null
	_text = null
	_wizard = null
	_work = null
	_buttons = {}
	_busy = false
	_hint = false


## An empty wizard in a box of its own.
func _open_wizard(heading: String) -> void:
	var box := SETUP_LARGE if _os.large else SETUP
	var top := _frame(box, heading)
	_wizard = _os._part("os_wizard.gd")
	_wizard.name = "Wizard"
	_wizard.begin(_os, String(_os.DEVICES[_os.device]["emblem"]), Callable())
	_put(_wizard, Rect2(12, top + 10.0, box.size.x - 24.0, box.size.y - top - 22.0))


func _put(c: Control, at: Rect2) -> void:
	_panel.add_child(c)
	c.position = at.position
	c.size = at.size


# ------------------------------------------------------------------ the Log On box

func log_on(os) -> void:
	_os = os
	size = Vector2(os.SCREEN)
	var access: Dictionary = os.state["access"]
	var box := BOX_LARGE if os.large else BOX
	var more: float = os.m("dialog_h") + 6.0 if bool(access.get("recover", false)) else 0.0   # a row for Forgot Password
	box.size.y += more
	var top := _frame(box, "Log On")
	var high: float = os.m("field")
	_panel.add_child(os.picture(String(os.DEVICES[os.device]["emblem"]), 64, Vector2(14, top + 14.0)))
	var welcome: Label = os.bold("Welcome to %s" % str(access.get("name", "")), 16, os.TEXT)
	welcome.name = "Welcome"
	welcome.clip_text = true
	var x := 92.0
	var wide: float = box.size.x - x - 15.0
	_put(welcome, Rect2(x, top + 8.0, wide, 24))
	var say: float = 78.0 * (1.2 if os.large else 1.0)
	var y := top + 36.0
	for row: Array in [["User", "User name"], ["Pass", "Password"]]:
		var l: Label = os.label(row[1], 15, os.TEXT)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_put(l, Rect2(x, y, say, high))
		var f: LineEdit = os.field("", _enter, 100)
		f.name = row[0]
		f.max_length = 16
		_put(f, Rect2(x + say, y, wide - say, high))
		y += high + 4.0
	_user = _panel.get_node(^"User")
	_pass = _panel.get_node(^"Pass")
	_pass.secret = true
	_user.text_changed.connect(func(_t: String) -> void:
		_hint = false
		_paint())
	var note: Label = os.label(NOTE, 15, os.TEXT_OFF)
	note.name = "Note"
	_put(note, Rect2(14, y, box.size.x - 28.0, 22))
	var low: float = box.size.y - 13.0 - os.m("dialog_h") - more
	_text = os.label("", 15, os.BAD)
	_text.name = "Text"
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.clip_text = true
	_put(_text, Rect2(14, y + 24.0, box.size.x - 28.0, low - 12.0 - y - 24.0))
	_bar = os.progress(Vector2(box.size.x - 28.0, 18))
	_bar.name = "Checking"
	_bar.max_value = 1.5
	_bar.visible = false
	_put(_bar, Rect2(14, y + 28.0, box.size.x - 28.0, 18))
	_put(os.etched(), Rect2(12, low - 8.0, box.size.x - 24.0, 2))
	var at := 15.0
	for row: Array in [["OK", "OK", _ok, 0.22], ["Hint", "Hint", func() -> void: _os.ask("logon_hint", {"user": _user.text}), 0.22],
			["Guest", "Guest", func() -> void: _begin("logon_guest", {}), 0.24], ["Down", "Shut Down", func() -> void: _os.boot.safe_to_turn_off(), 0.32]]:
		if row[0] == "Guest" and not bool(access.get("guest", false)):
			continue
		var b: Button = os.dialog_button(row[1], row[2], row[0] == "OK")
		b.name = row[0]
		b.custom_minimum_size.x = 0
		var each: float = floorf((box.size.x - 30.0 - 18.0) * float(row[3]))
		_put(b, Rect2(at, low, each, os.m("dialog_h")))
		_buttons[row[0]] = b
		at += each + 6.0
	if more > 0.0:
		var b: Button = os.dialog_button("Forgot Password", forgot)
		b.name = "Forgot"
		b.custom_minimum_size.x = 0
		_put(b, Rect2(15, low + more, floorf((box.size.x - 30.0) * 0.5), os.m("dialog_h")))
		_buttons["Forgot"] = b
	_paint()
	os.focus.call_deferred(_user)


func _enter(_t: String) -> void:
	if _user == _os.has_keys() and _pass.text == "":
		_os.focus(_pass)
	else:
		_ok()


func _ok() -> void:
	if not _buttons["OK"].disabled and _user.text.strip_edges() != "":
		_begin("logon", {"user": _user.text, "pass": _pass.text})


## The bar runs as long for a right password as for a wrong one: the server answers after it.
func _begin(op: String, data: Dictionary) -> void:
	if _busy:
		return
	_busy = true
	_late = 0.0
	_bar.value = 0.0
	_text.text = ""
	_os.ask(op, data)
	_paint()


func _paint() -> void:
	if _bar == null:
		return
	_bar.visible = _busy
	for id: String in _buttons:
		_buttons[id].disabled = _busy
	if not _busy:
		_buttons["OK"].disabled = _wait > 0.0
		_buttons["Hint"].disabled = not _hint
	_user.editable = not _busy
	_pass.editable = not _busy


func tick(delta: float) -> void:
	if _work != null:
		_gone += delta
		_work.value = _gone
	if _bar == null:
		return
	if _busy:
		_bar.value += delta
		_late += delta
		if _late > 8.0:   # no answer: the buttons come back
			_busy = false
			_paint()
		return
	if _wait > 0.0:
		_wait = maxf(_wait - delta, 0.0)
		if _text.text.begins_with("Too many"):
			var left := ceili(_wait)
			_text.text = "Too many tries. Try again in %d:%02d." % [floori(left / 60.0), left % 60] if left > 0 else ""
		if _wait <= 0.0:
			_paint()


## What the server said to a name and a password.
func heard(d: Dictionary) -> void:
	if d.has("recover"):
		_recovery(d)
		return
	if _bar == null or bool(d.get("ok", false)):
		return   # a right one: the fresh state opens the desktop
	var was := _busy
	_busy = false
	_text.text = str(d.get("text", "")).left(120)
	_hint = _hint or bool(d.get("hint", false))
	if d.has("wait"):
		_wait = float(d["wait"])
	_text.add_theme_color_override(&"font_color", _os.BAD if was else _os.TEXT)
	_paint()
	if was:
		_os.sound(&"ui_error", _os.SOUND)
		_pass.text = ""
		_os.focus(_pass)


# ------------------------------------------------------------------ a forgotten password

## For whoever the computer belongs to. The server runs it (modules/machines.gd): it takes a while and the room hears it.
func forgot() -> void:
	_reset()
	_open_wizard("Password Recovery")
	var w = _wizard
	w.show_page("Forgot your password?", [w.words("This computer is yours, so you can choose another password."),
		w.words("It takes two minutes. You have to stay here, and the computer beeps: whoever is close by hears it."),
		w.words("It is written in the Event Log. Your files and the other users stay as they are.")], _back_to_log_on, func() -> void:
			w.next_button().disabled = true
			_os.ask("recover"), "Start")


func _back_to_log_on() -> void:
	_reset()
	log_on(_os)


func _stop_recovery() -> void:
	_os.ask("recover_stop")
	_back_to_log_on()


func _recovery(d: Dictionary) -> void:
	var step := str(d["recover"])
	if step == "set":
		_back_to_log_on()
		_text.text = str(d.get("text", "")).left(120)
		_text.add_theme_color_override(&"font_color", _os.TEXT)
		_user.text = str(d.get("user", "")).left(16)   # the name they keep or chose: only the password is left to type
		if _user.text != "":
			_os.focus.call_deferred(_pass)
		return
	_reset()
	_open_wizard("Password Recovery")
	var w = _wizard
	if step == "run":
		_work = _os.progress(Vector2(200, 20))
		_work.name = "Recovery"
		_gone = 0.0
		_work.max_value = maxf(float(d.get("long", 120.0)), 1.0)
		w.show_page("Looking through the user file", [w.words("Stay at the computer. Getting up stops it."), _work], _stop_recovery, Callable())
		_os.focus.call_deferred(w._foot.get_node(^"Back"))
		return
	_owner_name = str(d.get("user", "")).left(12)
	_os.sound(&"ui_open", _os.SOUND)
	w.show_page("Your user name and a new password", [
		w.warning("Pick a made up password for this computer only. Never type a real password from any site, Steam or Discord."),
		w.words("Keep your user name or type another. You type both every time you log on." if _owner_name != "" else "Choose your user name. You type it every time you log on."),
		w.line("user", "User name", _owner_name, 12), w.line("pass", "Password", "", 16, true), w.line("again", "Once more", "", 16, true),
		w.line("hint", "Hint", "", 60), w.words("Others can read the hint.", _os.TEXT_OFF)], _stop_recovery, func() -> void:
			var why := user_why(w.text_of("user").strip_edges(), w.text_of("pass"))
			if why == "" and w.text_of("pass") != w.text_of("again"):
				why = "The two passwords are not the same"
			if why != "":
				w.say(why)
				return
			w.next_button().disabled = true
			_os.ask("recover_set", {"user": w.text_of("user").strip_edges(), "pass": w.text_of("pass"), "hint": w.text_of("hint")}), "Finish")


# ------------------------------------------------------------------ the first time

func first_time(os) -> void:
	_os = os
	size = Vector2(os.SCREEN)
	var access: Dictionary = os.state.get("access", {}) if os.state.get("access") is Dictionary else {}
	_again = access.get("rename") == true
	if _again:
		_given["name"] = str(access.get("name", "Home")).left(20)
	_open_wizard("Welcome to %s" % String(os.DEVICES[os.device]["os"]))
	_page(0)


func _keep() -> void:
	for id: String in ["name", "user", "pass", "hint"]:
		if _wizard._page.find_child("Field_" + id, true, false) != null:
			_given[id] = _wizard.text_of(id)


func _page(n: int) -> void:
	var w = _wizard
	var to := func(where: int) -> void:
		_keep()
		_page(where)
	match n:
		0:
			if _again:
				w.show_page("This computer is yours", [w.words("It came to you without a user name of your own. Choose one now, and a new password."),
					w.words("You type both every time you log on. Its files, its other users and its Event Log stay as they are."),
					w.words("It takes a minute, and you do it once.")], Callable(), to.bind(1))
				return
			w.show_page("Let us set this computer up", [w.words("It gets a name, and you get a user name and a password on it."),
				w.words("You type both every time you log on. So does everybody else: whoever stands in front of this computer may try."),
				w.words("It takes a minute, and you do it once.")], Callable(), to.bind(1))
		1:
			w.show_page("What is it called?", [w.words("Whoever wants to log on reads this name."), w.line("name", "Computer name", _given["name"], 20)], to.bind(0), func() -> void:
				_keep()
				if String(_given["name"]).strip_edges().length() < 3:
					w.say("A computer's name has 3 to 20 letters or digits")
				else:
					_page(2))
		2:
			w.show_page("Your user name and password", [
				w.warning("Pick a made up password for this computer only. Never type a real password from any site, Steam or Discord. Anyone in the city may try to guess it."),
				w.line("user", "User name", _given["user"], 12), w.line("pass", "Password", "", 16, true), w.line("again", "Once more", "", 16, true),
				w.line("hint", "Hint", _given["hint"], 60), w.words("Short passwords are easy to guess. Others can read the hint.", _os.TEXT_OFF)], to.bind(1), func() -> void:
				_keep()
				var why := user_why(_given["user"], _given["pass"])
				if why == "" and _given["pass"] != w.text_of("again"):
					why = "The two passwords are not the same"
				if why != "":
					w.say(why)
				elif _again:   # who else may use it stays as it was
					w.next_button().disabled = true
					_os.ask("setup", _given)
				else:
					_page(3), "Finish" if _again else "Next")
		3:
			w.show_page("Who else may use it?", [
				w.tick("visitors", "Visitors may log on here", _given["visitors"], func(on: bool) -> void: _given["visitors"] = on),
				w.words("With a user name and a password. Off: the computer is locked for everybody else.", _os.TEXT_OFF),
				w.tick("guest", "A Guest without a password", _given["guest"], func(on: bool) -> void: _given["guest"] = on),
				w.words("A Guest gets the Calculator and WordInTheHOOD, and may leave you a note. You can change all of this later in the Control Panel, Users.", _os.TEXT_OFF)],
				to.bind(2), func() -> void:
					w.next_button().disabled = true
					_os.ask("setup", _given), "Finish")


## The same rules as the server's (modules/machines.gd), for an answer at once. "" when it is fine. Pure.
static func user_why(name_of: String, text: String) -> String:
	if name_of.length() < 3 or name_of.length() > 12:
		return "A user name has 3 to 12 letters or digits"
	for c: String in name_of:
		if not (c == "_" or c == "-" or (c.unicode_at(0) < 128 and (c.is_valid_int() or c.to_lower() != c.to_upper()))):
			return "A user name has 3 to 12 letters or digits"
	if RESERVED.has(name_of.to_lower()):
		return "That user name is taken by the system"
	if text.length() < 4 or text.length() > 16:
		return "A password has 4 to 16 signs"
	if text.contains(" "):
		return "A password has only letters, digits and signs, no spaces"
	return "The password cannot be the user name" if text.to_lower() == name_of.to_lower() else ""


## What the server found wrong with it.
func refused(text: String) -> void:
	if _wizard != null and text != "":
		_wizard.say(text)
		_wizard.next_button().disabled = false


# ------------------------------------------------------------------ the keys

## Tab and the arrows walk through what can be pressed or typed in. True when it was for the box.
func key(event: InputEventKey) -> bool:
	var on: Control = _os.has_keys()
	var step := 0
	match event.keycode:
		KEY_TAB:
			step = -1 if event.shift_pressed else 1
		KEY_DOWN:
			step = 1
		KEY_UP:
			step = -1
		KEY_RIGHT, KEY_LEFT:
			if not on is LineEdit:
				step = 1 if event.keycode == KEY_RIGHT else -1
	if step == 0:
		return false
	var stops: Array = _panel.find_children("*", "Control", true, false).filter(func(c: Control) -> bool:
		return c.is_visible_in_tree() and ((c is LineEdit and (c as LineEdit).editable) or (c is BaseButton and not (c as BaseButton).disabled)))
	if not stops.is_empty():
		_os.focus(stops[posmod(stops.find(on) + step, stops.size())])
	return true
