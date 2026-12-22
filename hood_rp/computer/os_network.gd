extends RefCounted
## HOOD 2000: the Network drive (N:) of FileFinder: the gang's folder and the Shared folders of this computer and of those
## joined to it. The files lie on the server (modules/gang_terminal.gd, modules/machines.gd): what is here is its last
## list, and a text only comes when somebody wants it. MIT License, Copyright (c) 2026 Rekington. Design 3.0 and 4.9.
##
## Ids: a place is "w:crew" or "w:<the computer>", a file in it "w:<place>/<name>". A file goes there and comes back as a
## copy, one at a time.

const LEAST := 3               # letters of a name there
const MOST := 20

var _os
var _files
var _lists := {}               # "crew_" or "shared_" -> the server's last list
var _wanted := {}              # {id, to}: a text that is on its way to a folder of ours


func _init(os, files) -> void:
	_os = os
	_files = files


func forget() -> void:
	_lists = {}
	_wanted = {}


## The places this player may open from here, the gang's first.
func places() -> Array:
	var out: Array = ["w:crew"] if _os.can_open("crew_shelf") else []
	if _os.can_open("shared"):
		out.append_array(_joined().map(func(row: Dictionary) -> String: return "w:" + str(row["at"])))
	return out


func _joined() -> Array:
	var rows: Variant = (_lists.get("shared_", {}) as Dictionary).get("places")
	var out: Array = (rows as Array).filter(func(row: Variant) -> bool: return row is Dictionary and row.has("at")) if rows is Array else []
	return out if not out.is_empty() else [{"at": "here", "name": str(_os.state.get("access", {}).get("name", "This computer"))}]


func is_place(id: String) -> bool:
	return id.begins_with("w:") and not id.contains("/") and places().has(id)


func has(id: String) -> bool:
	return is_place(id) or (id.contains("/") and not _row(id).is_empty())


static func _place(id: String) -> String:
	return id.get_slice("/", 0)


static func _side(id: String) -> String:
	return "crew_" if _place(id) == "w:crew" else "shared_"


func _rows(place: String) -> Array:
	var rows: Variant = (_lists.get(_side(place), {}) as Dictionary).get("rows")
	if not rows is Array:
		return []
	return (rows as Array).filter(func(row: Variant) -> bool:
		return row is Dictionary and str(row.get("name", "")) != "" and (place == "w:crew" or "w:" + str(row.get("at", "")) == place))


func _row(id: String) -> Dictionary:
	for row: Dictionary in _rows(_place(id)):
		if str(row["name"]) == id.get_slice("/", 1):
			return row
	return {}


func list(folder: String) -> Array:
	return places() if folder == "net" else _rows(folder).map(func(row: Dictionary) -> String: return folder + "/" + str(row["name"]))


## As os_files.gd get_node() gives one, {} for none. del: it may be deleted.
func node(id: String) -> Dictionary:
	if is_place(id):
		if id == "w:crew":
			return {"name": str(_os.state.get("crew", {}).get("name", "The gang")), "kind": "folder", "in": "net", "icon": "crew_shelf", "day": 0, "time": ""}
		var all := _joined()
		for row: Dictionary in all:
			if "w:" + str(row["at"]) == id:
				return {"name": str(row["name"]) + (", here" if row == all[0] else ""), "kind": "folder", "in": "net", "icon": "shared", "day": 0, "time": ""}
	var row := _row(id)
	if row.is_empty():
		return {}
	var written := str(row.get("t", "")).split(", ")
	return {"name": str(row["name"]), "kind": "note", "in": _place(id), "icon": "note", "day": written[0].to_int(), "time": written[-1] if written.size() > 1 else "",
		"by": str(row.get("by", "")), "del": bool(row.get("del", false))}


## May whoever sits here put a file there? Before the first list: yes, the server says no soon enough.
func takes(place: String) -> bool:
	for row: Dictionary in _joined():   # a folder of a File Server says it for itself
		if "w:" + str(row["at"]) == place and row.has("put"):
			return bool(row["put"])
	return is_place(place) and bool((_lists.get(_side(place), {}) as Dictionary).get("put", true))


## Asks for fresh lists, one after the other: the server takes one ask at a time.
func ask() -> void:
	if _os.can_open("shared"):
		_os.ask("shared_list")
	elif _os.can_open("crew_shelf"):
		_os.ask("crew_list")


func heard(d: Dictionary) -> void:
	var kind := str(d.get("kind", ""))
	if kind == "shared_list" or kind == "crew_list":
		var first: bool = not _lists.has("crew_") and kind == "shared_list" and _os.can_open("crew_shelf")
		_lists[kind.trim_suffix("list")] = d.duplicate()
		_files.changed.emit()
		if first:
			_os.get_tree().create_timer(0.15).timeout.connect(func() -> void:
				if _os.can_open("crew_shelf"):
					_os.ask("crew_list"))
	elif (kind == "shared_get" or kind == "crew_get") and not _wanted.is_empty() and _side(_wanted["id"]) + "get" == kind \
			and str(d.get("name", "")) == String(_wanted["id"]).get_slice("/", 1) and (kind == "crew_get" or "w:" + str(d.get("at", "")) == _place(_wanted["id"])):
		var to := String(_wanted["to"])
		_wanted = {}
		var made: Array = _files.make("note", _files.free_name(_os.desktop.plain_name(str(d["name"])), to), to, {"text": str(d.get("text", ""))})
		_os.note(made[1] == "", "A copy lies in %s" % _files.get_node(to)["name"] if made[1] == "" else made[1], true)


func _at(id: String) -> String:
	return "" if _side(id) == "crew_" or _place(id) == "w:here" else _place(id).substr(2)


## Opens it in the program its folder belongs to.
func open(id: String) -> void:
	_os.open_program("crew_shelf" if _side(id) == "crew_" else "shared", {"at": _at(id), "name": id.get_slice("/", 1)})


## A file of ours onto the network, or one of there into a folder of ours. "" or why not: the server's own no comes later.
func copy(id: String, to: String) -> String:
	if id.begins_with("w:") and to.begins_with("w:"):
		return "Copy it to My Documents first." if _place(id) != to else ""
	if id.begins_with("w:"):
		if is_place(id):
			return "Open it and copy the files."
		var why: String = _files._room_why(to)
		if why == "" and not _os.ask_for(null, _side(id) + "get", {"at": _at(id), "name": id.get_slice("/", 1)}, true):
			why = "One file at a time over the network."
		if why == "":
			_wanted = {"id": id, "to": to}
		return why
	var row: Dictionary = _files.get_node(id)
	if row.get("kind") != "note" or not _files.nodes.has(id):
		return "Only notes go over the network."
	if not takes(to):
		return "You may not write there."
	var list_of: Dictionary = _lists.get(_side(to), {})
	if String(row["text"]).length() > int(list_of.get("long", 4096)):
		return "It is too long for the network. %d letters fit." % int(list_of.get("long", 4096))
	if String(row["name"]).length() < LEAST:
		return "A file on the network needs a name of %d letters." % LEAST
	if not _os.ask_for(null, _side(to) + "put", {"at": _at(to), "name": _free(String(row["name"]), to), "text": row["text"]}, true):
		return "One file at a time over the network."
	return ""


## A name nobody there has: a copy never writes over somebody's file.
func _free(wish: String, place: String) -> String:
	var taken := _rows(place).map(func(row: Dictionary) -> String: return str(row["name"]).to_lower())
	var out := wish.left(MOST).strip_edges()
	var n := 2
	while taken.has(out.to_lower()):
		out = "%s %d" % [wish.left(MOST - 3).strip_edges(), n]
		n += 1
	return out


func delete(id: String) -> void:
	if not _os.ask_for(null, _side(id) + "del", {"at": _at(id), "name": id.get_slice("/", 1)}, true):
		_os.note(false, "One file at a time over the network.", true)
