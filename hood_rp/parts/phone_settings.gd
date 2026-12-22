extends Node
## What this player hides on their phone (F12.1, switch `phone_settings`; server modules/phone_settings.gd, which owns the
## list and keeps it; docs/phone_settings.md). MIT, by Rekington. It only asks and remembers the answer.
##
## The page itself is in Services (views/stats.gd, SETTINGS AND STATISTICS). The apps ask before drawing a part:
##   Engine.get_meta(&"hood_rp_phone_settings").shown("economy_stocks") -> bool
## shown() is true for anything while the switch is off, off our servers, or before the first answer.
## `changed` fires on every answer; `key()` is something to put in a view's redraw key.

signal changed

const FEATURE := "phone_settings"
const META := &"hood_rp_phone_settings"
## A change waits this long for its answer before the page says so.
const SENT_WAIT_MS := 6000

var hood
var net: Node
var _parts: Array = []      # [{id, app, title, illegal}] from the server
var _hidden := {}           # id -> true
var _reason := ""           # the server's last refusal
var _answered := false
var _sent := ""             # the id sent last, "" when none waits
var _sent_ms := 0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	net.on("phone_settings_state", _on_state)
	net.active_changed.connect(func(on: bool) -> void:
		_parts = []
		_hidden = {}
		_reason = ""
		_answered = false
		_sent = ""
		if on:
			ask()
		changed.emit())
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features" and is_on() and not _answered:
			ask())


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	return net != null and net.active and net.feature_on(FEATURE)


## Does this part of the phone show? Always yes while the switch is off.
func shown(id: String) -> bool:
	return not (is_on() and _hidden.has(id))


func ask() -> void:
	if is_on():
		net.request("phone_settings", {"op": "state"})


## Hide or show one part. Sent once; the page shows "Sent..." until the answer (sending()).
func set_shown(id: String, show: bool) -> bool:
	if not is_on() or sending():
		return false
	if not net.request("phone_settings", {"op": "set", "id": id, "hide": not show}):
		return false
	_sent = id
	_sent_ms = Time.get_ticks_msec()
	changed.emit()
	return true


## The id that waits for its answer, "" when none (or it waited too long).
func sending() -> String:
	if _sent != "" and Time.get_ticks_msec() - _sent_ms > SENT_WAIT_MS:
		_sent = ""
	return _sent


func answered() -> bool:
	return _answered


func reason() -> String:
	return _reason


## The parts of one app ("economy", "contacts", "services"), or all with "". An officer's phone never lists the illegal ones.
func parts_of(app: String, police_phone: bool) -> Array:
	return _parts.filter(func(p: Dictionary) -> bool:
		return (app == "" or String(p.get("app", "")) == app) and not (police_phone and bool(p.get("illegal", false))))


func hidden_count(app: String, police_phone: bool) -> int:
	var n := 0
	for p: Dictionary in parts_of(app, police_phone):
		if _hidden.has(String(p.get("id", ""))):
			n += 1
	return n


func key() -> String:
	return "%s|%s|%s|%s" % [is_on(), str(_hidden.keys()), _reason, sending()]


func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	_answered = true
	_sent = ""
	_reason = String(d.get("reason", "")) if d.get("reason") is String else ""
	if d.get("parts") is Array:
		_parts = []
		for p: Variant in d["parts"]:
			if p is Dictionary and (p as Dictionary).get("id") is String and (p as Dictionary).get("title") is String:
				_parts.append(p)
	if d.get("hidden") is Array:
		_hidden = {}
		for id: Variant in d["hidden"]:
			if id is String:
				_hidden[id] = true
	changed.emit()
