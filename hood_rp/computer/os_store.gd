extends RefCounted
## HOOD 2000: what the computer remembers on this player's own PC: how they like it (settings, on every machine) and how
## they left this one (machine: where the icons are, the last programs, the Network map). Only looks: nothing of value is
## here and the server never reads it. MIT License, Copyright (c) 2026 Rekington. Style sheet 21, design 7.2.
##
## A file is written to <file>.tmp and renamed. A damaged one is moved aside and the defaults are used. Every value is
## checked when it is read: another kind of value than the default is not taken. Without a known server nothing is saved.

const DIR := "user://hood_mods/hood_rp/hood2000"
const WHO_META := &"hood_rp_account"    # [server id, account], from parts/identity.gd
const MOST_BYTES := 65536
const EVERY := 120.0
const SETTINGS := {"hour24": true, "clock": true, "small_start": false, "recents": 2, "mute": false, "volume": 75, "run": [],
	"file_details": false, "note_wrap": true, "note_size": 18, "large": false, "saver": true, "saver_wait": 1, "double": 450, "blink": 50}
const MACHINE := {"cells": {}, "auto": false, "sort": "", "gone": [], "names": {}, "recent": [], "files": [], "start": [], "map": {}, "scheme": "", "wall": ""}

var settings := {}
var machine := {}
var damaged := false
var dir := ""                  # this account's folder, "" when nothing is kept
var _files := {}               # "settings" or "machine" -> its path, empty: nothing is saved
var _lists := {}
var _old := {}                 # the same -> true: changed since it was written
var _wait := 0.0


## `place`: which machine. `keep` false: nothing is read or written (the tests, and nobody known).
func open(place: String, keep: bool) -> void:
	settings = SETTINGS.duplicate(true)
	machine = MACHINE.duplicate(true)
	_files = {}
	_old = {}
	_lists = {}
	dir = ""
	damaged = false
	_wait = EVERY
	var who: Variant = Engine.get_meta(WHO_META) if Engine.has_meta(WHO_META) else null
	if not keep or not who is Array or (who as Array).size() != 2:
		return
	dir = DIR.path_join(String(who[0])).path_join(String(who[1]).sha256_text().left(24))
	_files = {"settings": dir.path_join("settings.json"), "machine": dir.path_join("machines").path_join(place.sha256_text().left(24) + ".json")}
	settings = checked(_read(_files["settings"]), SETTINGS)
	machine = checked(_read(_files["machine"]), MACHINE)


## A list of this player's own, the same on every machine (the Address Book, the Calendar). Only Dictionaries.
func read_list(which: String) -> Array:
	if not _lists.has(which):
		var got: Variant = _read(dir.path_join(which + ".json")).get("rows") if dir != "" else []
		_lists[which] = (got as Array).filter(func(row: Variant) -> bool: return row is Dictionary).slice(0, 200) if got is Array else []
	return _lists[which]


func keep_list(which: String, rows: Array) -> void:
	_lists[which] = rows
	if dir != "":
		write(dir.path_join(which + ".json"), {"v": 1, "rows": rows})


func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	_old["settings"] = true


func put(key: String, value: Variant) -> void:
	machine[key] = value
	_old["machine"] = true


func tick(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		save()


func save() -> void:
	for what: String in _old:
		if _files.has(what):
			write(_files[what], settings if what == "settings" else machine)
	_old = {}


## Every key of `plain` with the saved value when it is of the same kind. JSON knows no whole numbers. Lists and names hold
## only words. Pure.
static func checked(saved: Dictionary, plain: Dictionary) -> Dictionary:
	var out := saved.duplicate(true)   # keys of a later version are kept
	for key: String in plain:
		var got: Variant = saved.get(key)
		if plain[key] is int and (got is float or got is int):
			out[key] = int(got)
		elif typeof(got) != typeof(plain[key]):
			out[key] = plain[key].duplicate(true) if plain[key] is Array or plain[key] is Dictionary else plain[key]
		elif got is Array:
			out[key] = (got as Array).filter(func(one: Variant) -> bool: return one is String)
		elif key == "names":
			for id: String in got:
				if not got[id] is String:
					out[key].erase(id)
	return out


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	var text := f.get_as_text() if f != null and f.get_length() <= MOST_BYTES else ""
	if f != null:
		f.close()
	var parser := JSON.new()
	if parser.parse(text) == OK and parser.data is Dictionary:
		return parser.data
	damaged = true
	DirAccess.rename_absolute(path, path + ".corrupt")
	return {}


static func write(path: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	var ok := f.get_error() == OK
	f.close()
	return ok and DirAccess.rename_absolute(path + ".tmp", path) == OK
