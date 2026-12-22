extends VBoxContainer
## HOOD 2000: the Calculator. Counts as a pocket calculator does: what was pressed first is worked out first. MIT License,
## Copyright (c) 2026 Rekington. Design 3.4.

const KEYS := [["MC", "MR", "MS", "M+"], ["CE", "C", "Back", "/"], ["7", "8", "9", "*"], ["4", "5", "6", "-"], ["1", "2", "3", "+"],
	["+/-", "0", ".", "="], ["sqrt", "%", "1/x", "x^2"]]
const DIGITS := 12

var _os
var _show: Label
var _typed := "0"
var _fresh := true             # the next digit begins a new number
var _sum := 0.0
var _work := ""                # the sign that waits for its second number
var _memory := 0.0
var _money := false
var _bad := ""


func setup(os, _id: String) -> void:
	_os = os
	add_theme_constant_override(&"separation", 4)
	var glass := PanelContainer.new()
	glass.add_theme_stylebox_override(&"panel", os.bevel(os.CONTENT, true))
	glass.custom_minimum_size.y = 44
	add_child(glass)
	_show = os.label("0", 26, os.TEXT)
	_show.name = "Shows"
	_show.add_theme_font_override(&"font", os.font("terminal"))
	_show.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_show.clip_text = true
	glass.add_child(_show)
	for line: Array in KEYS:
		var row := HBoxContainer.new()
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override(&"separation", 4)
		add_child(row)
		for what: String in line:
			var b: Button = os.button(what, press.bind(what), Vector2(40, 28))
			b.name = "Key_" + what.validate_node_name().replace("/", "by")
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.size_flags_vertical = Control.SIZE_EXPAND_FILL
			b.add_theme_font_override(&"font", os.font("table"))   # * and ^ read badly in the other one
			b.focus_mode = Control.FOCUS_ALL
			row.add_child(b)


func fill_toolbar(_box: HBoxContainer) -> void:
	pass


func refresh(_state: Dictionary) -> void:
	pass


func status_text() -> String:
	return ("Memory  " if _memory != 0.0 else "") + _work


func menus() -> Array:
	return [{"title": "Edit", "items": func() -> Array:
			return [_os.word("copy", func() -> void: _os.clip_put(_show.text.trim_prefix("$"), self)), _os.word("paste", func() -> void:
				var got: String = _os.clip_text(self).strip_edges().trim_prefix("$")
				if got.is_valid_float():
					_put(got.to_float()))]},
		{"title": "View", "items": func() -> Array:
			return [_os.word("standard", _set_money.bind(false), {"radio": not _money}), _os.word("money", _set_money.bind(true), {"radio": _money})]}]


func _set_money(on: bool) -> void:
	_money = on
	_fresh = true
	_write()


func on_key(event: InputEventKey) -> bool:
	if event.ctrl_pressed or event.alt_pressed:
		return false
	var what: String = {KEY_ENTER: "=", KEY_KP_ENTER: "=", KEY_BACKSPACE: "Back", KEY_DELETE: "CE", KEY_KP_ADD: "+", KEY_KP_SUBTRACT: "-",
		KEY_KP_MULTIPLY: "*", KEY_KP_DIVIDE: "/", KEY_KP_PERIOD: "."}.get(event.keycode, "")
	if what == "" and event.keycode >= KEY_KP_0 and event.keycode <= KEY_KP_9:
		what = str(event.keycode - KEY_KP_0)
	if what == "" and event.unicode > 0:
		what = char(event.unicode).replace(",", ".")
		if not "0123456789.+-*/=%".contains(what):
			return false
	if what == "":
		return false
	press(what)
	return true


func press(what: String) -> void:
	if _bad != "" and what != "C":
		press("C")
	if what.is_valid_int() or what == ".":
		if _fresh:
			_typed = "0"
			_fresh = false
		if what == "." and _typed.contains("."):
			return
		if _typed.trim_prefix("-").replace(".", "").length() < DIGITS:
			_typed = what if _typed == "0" and what != "." else _typed + what
		_write()
		return
	var now := _typed.to_float()
	match what:
		"+", "-", "*", "/":
			if not _fresh or _work == "":
				_put(count(_sum, now, _work) if _work != "" else now)
				_sum = _typed.to_float()
			_work = what
			_fresh = true
		"=":
			_put(count(_sum, now, _work) if _work != "" else now)
			_work = ""
		"C":
			_bad = ""
			_sum = 0.0
			_work = ""
			_put(0.0)
		"CE":
			_put(0.0)
		"Back":
			if not _fresh:
				_typed = _typed.left(-1)
				if _typed == "" or _typed == "-":
					_typed = "0"
		"+/-":
			if now != 0.0:
				_typed = _typed.trim_prefix("-") if _typed.begins_with("-") else "-" + _typed
		"sqrt":
			_put(sqrt(now) if now >= 0.0 else NAN)
		"%":
			_put(_sum * now / 100.0 if _work != "" else now / 100.0)
			_fresh = _work == ""
		"1/x":
			_put(count(1.0, now, "/"))
		"x^2":
			_put(now * now)
		"MC":
			_memory = 0.0
		"MR":
			_put(_memory)
			_fresh = _work == ""
		"MS":
			_memory = now
			_fresh = true
		"M+":
			_memory += now
			_fresh = true
	_write()


## Pure. Nothing (NAN) when there is no answer.
static func count(a: float, b: float, how: String) -> float:
	match how:
		"+":
			return a + b
		"-":
			return a - b
		"*":
			return a * b
		"/":
			return a / b if b != 0.0 else NAN
	return b


## A number as the glass shows it: 12 digits at most, no zeros behind. Pure.
static func words(n: float) -> String:
	if absf(n) >= 1e12:
		return String.num_scientific(n).left(DIGITS + 2)
	var before := str(int(absf(n))).length()
	var out := String.num(n, maxi(DIGITS - before, 0))
	if out.contains("."):
		out = out.rstrip("0").trim_suffix(".")
	return "0" if out == "-0" else out


func _put(n: float) -> void:
	if is_nan(n) or is_inf(n):
		_bad = "Cannot divide by zero" if _typed.to_float() == 0.0 else "No answer"
		n = 0.0
	_typed = words(snappedf(n, 0.01) if _money else n)
	_fresh = true
	_write()


func _write() -> void:
	_show.text = _bad if _bad != "" else ("$" + _typed if _money else _typed)
	_os.write_status()
