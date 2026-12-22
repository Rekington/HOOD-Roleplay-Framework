extends RefCounted
## HOOD 2000: what was asked of the server and has no answer yet. Every ask has a number, `rq`, which the server sends back
## with its answer. The control that asked is greyed until then, so nothing is ever sent twice. MIT License, Copyright (c)
## 2026 Rekington. Style sheet 16. Programs use os.ask_for(), os_shell.gd brings the answers.

const SAYS_WAIT := 1000        # ms until the status bar says so
const HANGS := 6000            # ms until the title says so
const GIVES_UP := 10000        # ms until the control comes back without an answer

var _os
var _next := 1
var _pending := {}             # rq -> {win, op, controls, at, box}
var _dropped := {}             # rq whose answer nobody waits for any more
var _slow_shown := {}


func setup(os) -> void:
	_os = os


func begin(from: Control, op: String, data: Dictionary, box: bool) -> bool:
	if _os.lost():
		return false
	var w = _os.window_of(from) if from != null else null
	var id: String = w.id if w != null else ""
	for row: Dictionary in _pending.values():
		if row["win"] == id and row["op"] == op:
			return false
	var rq := _next
	_next += 1
	var greyed: Array = []
	if from is BaseButton:
		greyed.append([from, (from as BaseButton).disabled])
		(from as BaseButton).disabled = true
	elif from is LineEdit or from is TextEdit:
		greyed.append([from, not bool(from.get(&"editable"))])
		from.set(&"editable", false)
	_pending[rq] = {"win": id, "op": op, "controls": greyed, "at": Time.get_ticks_msec(), "box": box}
	_os.asked.emit(op, data.merged({"rq": rq}))
	return true


func waits_for(rq: int) -> bool:
	return _pending.has(rq)


## Was this one given up, or its window closed? Its answer is not told then.
func dropped(rq: int) -> bool:
	return _dropped.has(rq)


func answer(rq: int, ok: bool, text: String) -> void:
	var row: Dictionary = _pending.get(rq, {})
	if row.is_empty():
		return
	_pending.erase(rq)
	_free(row)
	if text != "":
		_os.note(ok, text, row["box"])
	var w = _os.model.win(row["win"])
	if w != null:
		_os.tell(w.page, ok, row["op"], rq)
	_os.write_status()


## Its controls can be pressed again, with the keys where they were.
func _free(row: Dictionary) -> void:
	for pair: Array in row["controls"]:
		if not is_instance_valid(pair[0]):
			continue
		if pair[0] is BaseButton:
			(pair[0] as BaseButton).disabled = pair[1]
		else:
			(pair[0] as Control).set(&"editable", not pair[1])
	var w = _os.model.win(row["win"])
	if w != null and w.hung:
		w.hung = false
		_os.model.changed.emit(w)


## A window went: nobody waits for what it asked.
func drop(id: String) -> void:
	for rq: int in _pending.keys():
		if _pending[rq]["win"] == id:
			_dropped[rq] = true
			_pending.erase(rq)


## The line went, or the player got up.
func forget() -> void:
	for rq: int in _pending.keys():
		_dropped[rq] = true
		var row: Dictionary = _pending[rq]
		_pending.erase(rq)
		_free(row)
	_slow_shown = {}


## Is something this window asked more than a second old?
func slow(id: String) -> bool:
	for row: Dictionary in _pending.values():
		if row["win"] == id and Time.get_ticks_msec() - int(row["at"]) >= SAYS_WAIT:
			return true
	return false


func tick() -> void:
	if _pending.is_empty():
		return
	for rq: int in _pending.keys():
		var row: Dictionary = _pending[rq]
		var age := Time.get_ticks_msec() - int(row["at"])
		if age >= GIVES_UP:
			_pending.erase(rq)
			_dropped[rq] = true
			_free(row)
			_os.note(false, "No answer. Try again.")
			continue
		if age >= SAYS_WAIT and not _slow_shown.has(rq):
			_slow_shown[rq] = true
			_os.write_status()
		var w = _os.model.win(row["win"])
		if age >= HANGS and w != null and not w.hung:
			w.hung = true
			_os.model.changed.emit(w)
