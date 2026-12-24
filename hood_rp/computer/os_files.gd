extends RefCounted
## HOOD 2000: the files and folders of whoever sits here. One tree for the desktop, FileFinder, WordInTheHOOD and every box
## that opens or saves. They lie on this player's own PC, follow the account to any computer on this server and are never
## sent anywhere. MIT License, Copyright (c) 2026 Rekington. Design 3.0 to 3.2.
##
## A node is {name, kind: "folder" "note" "picture" or "shortcut", in: the id of its folder, text, opens, day, time}. What is
## deleted lies in "bin" and knows where it was (`from`). Places that are always there: computer, c, d, desktop, bin; a
## program on C: is "p:<program>", a paper the city sent "r:<its id>": the server keeps those and only lists them here. What
## A "photo" is a picture of a photo camera: its text is the photo's id, the server has the picture and the list of them
## (state cam.files, modules/photo_cameras.gd); set_photos makes a file for each and photo_drop tells of one deleted for good.
## What others keep on the network is "w:<place>/<name>", in "net" (os_network.gd). Everything that changes something gives "" or
## why not.

signal changed

const FILE := "documents.json"
const FILES_MAX := 200
const FOLDERS_MAX := 64
const DEPTH := 4
const ON_DESKTOP := 25         # so that the desktop has room for all of them in every size
const IN_BIN := 50
const TEXT_MAX := 8000
const DISK_MB := 64            # of a computer as it is bought: disk_mb()
const MOST_BYTES := 4000000
const FIXED := {"computer": ["My Computer", "", "my_computer"], "c": ["HOOD (C:)", "computer", "drive_c"],
	"d": ["My Documents (D:)", "computer", "my_documents"], "desktop": ["Desktop", "d", "folder"], "received": ["Received", "d", "folder"],
	"receipts": ["Receipts", "received", "folder"], "statements": ["Statements", "received", "folder"], "contracts": ["Contracts", "received", "folder"],
	"net": ["Network (N:)", "computer", "network"], "bin": ["Recycle Bin", "computer", "recycle_empty"]}
const KINDS := {"folder": "Folder", "note": "Note", "shortcut": "Shortcut", "program": "Program", "picture": "Picture", "photo": "Photo", "receipt": "Receipt",
	"statement": "Statement", "contract": "Contract", "letter": "Letter"}
const PAPERS := {"receipt": "receipts", "statement": "statements", "contract": "contracts"}   # any other lies in Received itself
const SEALED := ["computer", "c", "bin", "net", "received", "receipts", "statements", "contracts"]   # nothing is put here or taken away
const PICTURES_MAX := 24
const PICTURE_MB := 6
const PICTURE_SIZE := Vector2i(400, 317)

var nodes := {}
var papers := {}               # "r:<id>" -> {name, kind, day, time}, from the server
var _pictures := {}            # id -> Image
var photos := {}               # photo id -> {at, place}, from the server
var photos_known := false      # the server told them
var _dropping := {}            # photo id -> true until the server was told, false until it answers
var clip := {}                 # {ids, cut}: files that were cut or copied
var network                    # os_network.gd
var _next := 1
var _path := ""
var _desk: GDScript            # os_desktop.gd, for its name rule only: photos become files before there is a desktop
var _os


func setup(os) -> void:
	_os = os
	_desk = load((get_script() as Script).resource_path.get_base_dir().path_join("os_desktop.gd"))
	network = (load((get_script() as Script).resource_path.get_base_dir().path_join("os_network.gd")) as GDScript).new(os, self)


## How much My Documents holds on this computer: more with another drive in it (hardware.gd).
func disk_mb() -> int:
	return int(_os.state["hw"].get("docs", DISK_MB)) if _os.state.get("hw") is Dictionary else DISK_MB


## Reads them for whoever the store was opened for. `dir` "": nothing is kept.
func open(dir: String) -> void:
	nodes = {}
	papers = {}
	_pictures = {}
	photos = {}
	photos_known = false
	_dropping = {}
	clip = {}
	network.forget()
	_next = 1
	_path = dir.path_join(FILE) if dir != "" else ""
	if _path == "" or not FileAccess.file_exists(_path):
		return
	var got := _read(_path)
	if got.is_empty():   # damaged: aside with it, and what it was when somebody last sat down
		DirAccess.rename_absolute(_path, _path + ".corrupt")
		_os.store.damaged = true
		got = _read(_path + ".bak")
	else:
		DirAccess.copy_absolute(_path, _path + ".bak")
	nodes = checked(got.get("nodes", {}))
	_next = maxi(int(got["next"]), 1) if got.get("next") is float else 1   # a deleted file's number is never another's
	for id: String in nodes:
		_next = maxi(_next, int(id.trim_prefix("n")) + 1)


func _read(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MOST_BYTES:
		return {}
	var parser := JSON.new()
	return parser.data if parser.parse(f.get_as_text()) == OK and parser.data is Dictionary else {}


## Only nodes that are whole and hang somewhere on the tree. Pure.
static func checked(saved: Variant) -> Dictionary:
	var out := {}
	if not saved is Dictionary:
		return out
	for id: Variant in saved:
		var row: Variant = saved[id]
		if not str(id).begins_with("n") or not row is Dictionary or not row.get("name") is String or not row.get("in") is String \
				or not ["folder", "note", "shortcut", "picture", "photo"].has(row.get("kind")):
			continue
		out[str(id)] = {"name": String(row["name"]).left(24), "kind": row["kind"], "in": row["in"], "day": int(str(row.get("day", 0))),
			"time": str(row.get("time", "")).left(8), "text": str(row.get("text", "")).left(TEXT_MAX), "opens": str(row.get("opens", "")),
			"from": str(row.get("from", "d"))}
	for id: String in out.keys():
		var up := String(out[id]["in"])
		var steps := 0
		while out.has(up) and steps < 100:
			up = String(out[up]["in"])
			steps += 1
		if not ["d", "desktop", "bin"].has(up):
			out[id]["in"] = "d"
	return out


func _keep() -> void:
	if _path != "":
		_os.store.write(_path, {"v": 1, "nodes": nodes, "next": _next})
	changed.emit()


# ------------------------------------------------------------------ looking

func has(id: String) -> bool:
	return nodes.has(id) or papers.has(id) or FIXED.has(id) or (id.begins_with("p:") and _os.can_open(id.substr(2))) or network.has(id)


func is_folder(id: String) -> bool:
	return FIXED.has(id) or (nodes.has(id) and nodes[id]["kind"] == "folder") or network.is_place(id)


## {name, kind, in, icon, day, time, text, opens} of anything, the fixed places and the programs too.
func get_node(id: String) -> Dictionary:
	if FIXED.has(id):
		var icon := "recycle_full" if id == "bin" and not list("bin").is_empty() else String(FIXED[id][2])
		return {"name": FIXED[id][0], "kind": "folder", "in": FIXED[id][1], "icon": icon, "day": 0, "time": ""}
	if id.begins_with("p:"):
		var row: Dictionary = _os.registry.row(id.substr(2))
		return {"name": row["title"], "kind": "program", "in": "c", "icon": row["icon"], "day": 0, "time": "", "opens": id.substr(2)}
	if papers.has(id):
		return (papers[id] as Dictionary).merged({"in": PAPERS.get(papers[id]["kind"], "received"), "icon": papers[id]["kind"]})
	if id.begins_with("w:"):
		return network.node(id)
	if not nodes.has(id):
		return {}
	var out: Dictionary = (nodes[id] as Dictionary).duplicate()
	out["icon"] = out["kind"] if out["kind"] != "photo" else "picture"
	if out["kind"] == "shortcut":
		out["icon"] = (String(_os.registry.row(out["opens"])["icon"]) if _os.registry.has(out["opens"]) else "program_file") + "+arrow"
	return out


## What lies in a folder: folders first, then by name.
func list(folder: String) -> Array:
	if folder == "computer":
		return ["c", "d"] + (["net"] if not network.places().is_empty() else []) + ["bin"]
	if folder == "net" or folder.begins_with("w:"):
		return network.list(folder)
	if folder == "received" or PAPERS.values().has(folder):
		var here: Array = papers.keys().filter(func(id: String) -> bool: return PAPERS.get(papers[id]["kind"], "received") == folder)
		return PAPERS.values() + here if folder == "received" else here
	if folder == "c":
		var all: Array = _os.all_programs().map(func(id: String) -> String: return "p:" + id)
		all.sort_custom(func(a: String, b: String) -> bool: return String(get_node(a)["name"]).naturalnocasecmp_to(get_node(b)["name"]) < 0)
		return all
	var out: Array = nodes.keys().filter(func(id: String) -> bool: return nodes[id]["in"] == folder)
	out.sort_custom(func(a: String, b: String) -> bool:
		var first: bool = nodes[a]["kind"] == "folder"
		if first != (nodes[b]["kind"] == "folder"):
			return first
		return String(nodes[a]["name"]).naturalnocasecmp_to(nodes[b]["name"]) < 0)
	return ["desktop", "received"] + out if folder == "d" else out


## "D:" and the names down to it.
func path(id: String) -> String:
	if id == "c" or id == "d" or id == "net":
		return id.left(1).to_upper() + ":" + char(92)
	if id == "computer" or id == "bin" or not has(id):
		return String(get_node(id).get("name", ""))
	var up := path(String(get_node(id)["in"]))
	return up + ("" if up.ends_with(char(92)) else char(92)) + String(get_node(id)["name"])


## The folder or file somebody typed the path of, "" for none.
func at_path(text: String) -> String:
	var want := text.strip_edges().replace("/", char(92)).trim_suffix(char(92)).to_lower()
	for id: String in FIXED.keys() + nodes.keys() + network.places():
		if path(id).trim_suffix(char(92)).to_lower() == want or (FIXED.has(id) and String(FIXED[id][0]).to_lower() == want):
			return id
	return ""


## As the disk counts it: a megabyte for every 1,000 letters of a note, what is in a folder for a folder.
func megabytes(id: String) -> int:
	if FIXED.has(id) or (nodes.has(id) and nodes[id]["kind"] == "folder"):
		var sum := 0
		for one: String in list(id) if not ["c", "computer", "net"].has(id) else []:
			sum += megabytes(one)
		return sum
	if id.begins_with("w:"):
		return 1
	if nodes.has(id) and nodes[id]["kind"] == "picture":
		return PICTURE_MB
	if nodes.has(id) and nodes[id]["kind"] == "photo":
		return 1
	return maxi(ceili(String(nodes[id]["text"]).length() / 1000.0), 1) if nodes.has(id) and nodes[id]["kind"] == "note" else 0


func used() -> int:
	return megabytes("d") + megabytes("bin")


## Does it lie in this folder, however deep?
func inside(id: String, folder: String) -> bool:
	var at := id
	for i: int in 100:
		if at == folder:
			return true
		if not has(at) or at == "":
			return false
		at = String(get_node(at)["in"])
	return false


func _depth(folder: String) -> int:
	var deep := 0
	var at := folder
	while nodes.has(at):
		deep += 1
		at = String(nodes[at]["in"])
	return deep


func _height(id: String) -> int:
	if not is_folder(id):
		return 0
	var most := 0
	for one: String in list(id):
		most = maxi(most, _height(one))
	return most + 1


func free_name(wish: String, folder: String, but := "") -> String:
	var taken := _names(folder, but)
	var out := wish.left(24)
	var n := 2
	while taken.has(out.to_lower()):
		out = "%s %d" % [wish.left(20), n]
		n += 1
	return out


func _names(folder: String, but: String) -> Array:
	return list(folder).filter(func(id: String) -> bool: return id != but).map(func(id: String) -> String: return String(get_node(id)["name"]).to_lower())


# ------------------------------------------------------------------ changing

## Why nothing new can go into this folder, "" when it can.
func _room_why(folder: String, high := 0) -> String:
	if not is_folder(folder) or SEALED.has(folder) or folder.begins_with("w:") or inside(folder, "bin"):
		return "You cannot put anything here."
	if folder == "desktop" and list("desktop").size() >= ON_DESKTOP:
		return "The desktop is full. Put some items in a folder."
	if _depth(folder) + high > DEPTH:
		return "Too many folders inside each other."
	return ""


func _many(kind_is_folder: bool) -> int:
	return nodes.values().filter(func(row: Dictionary) -> bool: return (row["kind"] == "folder") == kind_is_folder).size()


## Makes one. Gives [its id, why not].
func make(kind: String, name_of: String, folder: String, more: Dictionary = {}) -> Array:
	var why := _room_why(folder, 1 if kind == "folder" else 0)
	if why == "":
		why = _desk.name_why(name_of, _names(folder, ""))
	if why == "" and _many(kind == "folder") >= (FOLDERS_MAX if kind == "folder" else FILES_MAX):
		why = "There are too many %s. Delete some and empty the Recycle Bin." % ("folders" if kind == "folder" else "files")
	if why == "" and kind == "note" and used() + maxi(ceili(String(more.get("text", "")).length() / 1000.0), 1) > disk_mb():
		why = "The disk D: is full. Empty the Recycle Bin."
	if why == "" and kind == "picture":
		if nodes.values().filter(func(row: Dictionary) -> bool: return row["kind"] == "picture").size() >= PICTURES_MAX:
			why = "There are %d pictures already. Delete one and empty the Recycle Bin." % PICTURES_MAX
		elif used() + PICTURE_MB > disk_mb():
			why = "The disk D: is full. Empty the Recycle Bin."
	if why != "":
		return ["", why]
	var id := "n%d" % _next
	_next += 1
	nodes[id] = {"name": name_of, "kind": kind, "in": folder, "day": GameState.day, "time": GameState.clock_string(), "text": "", "opens": "", "from": "d"}
	(nodes[id] as Dictionary).merge(more, true)
	_keep()
	return [id, ""]


## A new picture. Gives [its id, why not].
func make_picture(name_of: String, folder: String, image: Image) -> Array:
	var made := make("picture", name_of, folder)
	if made[1] == "":
		_pictures[made[0]] = image
		if _path != "":
			DirAccess.make_dir_recursive_absolute(_picture_path("").get_base_dir())
			image.save_png(_picture_path(made[0]))
	return made


## The photos the server has for whoever sits here, [{id, at, place}]: one without a file gets one in My Documents. Files of a
## photo that is gone stay, empty (photo_there), until they are deleted.
func set_photos(rows: Array) -> void:
	var before := photos
	photos = {}
	for row: Variant in rows:
		if row is Dictionary and row.get("id") is String:
			photos[String(row["id"])] = {"at": str(row.get("at", "")), "place": str(row.get("place", ""))}
	photos_known = true
	var have := {}
	for row: Dictionary in nodes.values():
		if row["kind"] == "photo":
			have[row["text"]] = true
	for id: String in photos:
		if not have.has(id) and not _dropping.has(id):
			make("photo", free_name("Photo " + (String(photos[id]["place"]) if String(photos[id]["place"]) != "" else String(photos[id]["at"])), "d"), "d", {"text": id})
	for id: String in _dropping.keys():
		if not photos.has(id):
			_dropping.erase(id)
	if photos != before:
		changed.emit()


func photo_there(id: String) -> bool:
	return nodes.has(id) and nodes[id]["kind"] == "photo" and photos.has(nodes[id]["text"])


## Every photo file that is there and not in the bin, by name: [file ids].
func photo_files() -> Array:
	var out: Array = nodes.keys().filter(func(id: String) -> bool: return photo_there(id) and not inside(id, "bin"))
	out.sort_custom(func(a: String, b: String) -> bool: return String(nodes[a]["name"]).naturalnocasecmp_to(nodes[b]["name"]) < 0)
	return out


## The name the player gave this photo, "" when no file of it is here.
func photo_name(photo: String) -> String:
	for id: String in nodes:
		if nodes[id]["kind"] == "photo" and nodes[id]["text"] == photo and not inside(id, "bin"):
			return nodes[id]["name"]
	return ""


func _picture_path(id: String) -> String:
	return _path.get_base_dir().path_join("pictures").path_join(id + ".png")


## What is on a picture, null when its file is gone or is no picture of ours.
func picture(id: String) -> Image:
	if not _pictures.has(id) and _path != "" and nodes.has(id) and nodes[id]["kind"] == "picture" and FileAccess.file_exists(_picture_path(id)):
		var bytes := FileAccess.get_file_as_bytes(_picture_path(id)) if FileAccess.get_size(_picture_path(id)) < MOST_BYTES else PackedByteArray()
		var got := Image.new()
		if not bytes.is_empty() and got.load_png_from_buffer(bytes) == OK and got.get_size() == PICTURE_SIZE:
			_pictures[id] = got
	return _pictures.get(id)


## Which papers the server has for whoever sits here.
func set_papers(rows: Array) -> void:
	papers = {}
	for row: Variant in rows:
		if row is Dictionary and KINDS.has(str(row.get("kind"))):
			papers["r:" + str(row.get("id"))] = {"name": str(row.get("title")).left(40), "kind": str(row["kind"]), "day": int(row.get("day", 0)), "time": str(row.get("time", ""))}
	changed.emit()


func write(id: String, text: String) -> String:
	if not nodes.has(id) or nodes[id]["kind"] != "note":
		return "The file is gone. Use Save As."
	if used() - megabytes(id) + maxi(ceili(text.length() / 1000.0), 1) > disk_mb():
		return "The disk D: is full. Empty the Recycle Bin."
	nodes[id]["text"] = text.left(TEXT_MAX)
	nodes[id]["day"] = GameState.day
	nodes[id]["time"] = GameState.clock_string()
	_keep()
	return ""


func rename(id: String, name_of: String) -> String:
	if not nodes.has(id) or inside(id, "bin"):
		return "This item cannot be renamed."
	var why: String = _desk.name_why(name_of, _names(nodes[id]["in"], id))
	if why == "":
		nodes[id]["name"] = name_of
		_keep()
	return why


## Nothing is moved over the network: what goes there or comes from there is a copy.
func move(id: String, to: String) -> String:
	if id.begins_with("w:") or to.begins_with("w:"):
		return copy(id, to) if to != "bin" else "Use Delete. Others read that file too."
	if to == "bin":
		return remove(id)
	if not nodes.has(id):
		return "This item cannot be moved."
	if nodes[id]["in"] == to:
		return ""
	if inside(to, id):
		return "Cannot move '%s'. The folder is inside it." % nodes[id]["name"]
	var why := _room_why(to, _height(id))
	if why == "":
		nodes[id]["name"] = free_name(nodes[id]["name"], to)
		nodes[id]["in"] = to
		_keep()
	return why


func copy(id: String, to: String) -> String:
	if id.begins_with("w:") or to.begins_with("w:"):
		return network.copy(id, to)
	if id.begins_with("p:"):
		return make("shortcut", free_name(String(get_node(id)["name"]), to), to, {"opens": id.substr(2)})[1]
	if papers.has(id):
		return "Open it and use Copy to My Documents."
	if not nodes.has(id):
		return "This item cannot be copied."
	if inside(to, id):
		return "Cannot copy '%s'. The folder is inside it." % nodes[id]["name"]
	var row: Dictionary = nodes[id]
	if row["kind"] == "picture":
		return make_picture(free_name(row["name"], to), to, picture(id))[1] if picture(id) != null else "This picture is damaged."
	var made := make(row["kind"], free_name(row["name"], to), to, {"text": row["text"], "opens": row["opens"]})
	if made[1] != "" or row["kind"] != "folder":
		return made[1]
	for one: String in list(id):
		var why := copy(one, made[0])
		if why != "":
			return why
	return ""


## Into the Recycle Bin. The oldest go for good when it is too full.
func remove(id: String) -> String:
	if not nodes.has(id):
		return "This item cannot be deleted."
	if nodes[id]["in"] != "bin":
		nodes[id]["from"] = nodes[id]["in"]
		nodes[id]["in"] = "bin"
		var row: Dictionary = nodes[id]
		nodes.erase(id)   # the last one deleted is the last one in it
		nodes[id] = row
		var all: Array = nodes.keys().filter(func(one: String) -> bool: return nodes[one]["in"] == "bin")
		for old: String in all.slice(0, maxi(all.size() - IN_BIN, 0)):
			_wipe(old)
		_keep()
	return ""


## Back to where it was, or to My Documents when that folder is gone.
func restore(id: String) -> String:
	if not nodes.has(id) or nodes[id]["in"] != "bin":
		return "It is not in the Recycle Bin."
	var to := String(nodes[id]["from"])
	if not has(to) or inside(to, "bin") or _room_why(to, _height(id)) != "":
		to = "d"
	return move(id, to)


## For good.
func wipe(id: String) -> void:
	if nodes.has(id) and inside(id, "bin"):
		_wipe(id)
		_keep()


func empty_bin() -> void:
	for id: String in list("bin"):
		_wipe(id)
	_keep()


func _wipe(id: String) -> void:
	for one: String in list(id):
		_wipe(one)
	if nodes[id]["kind"] == "picture":
		_pictures.erase(id)
		if _path != "" and FileAccess.file_exists(_picture_path(id)):
			DirAccess.remove_absolute(_picture_path(id))
	var photo := String(nodes[id]["text"]) if nodes[id]["kind"] == "photo" else ""
	nodes.erase(id)
	if photo != "" and not nodes.values().any(func(row: Dictionary) -> bool: return row["kind"] == "photo" and row["text"] == photo):
		_dropping[photo] = true
		_tell_dropped.call_deferred()


## The last file of these is gone for good: the server may let go of them. All at once, an emptied bin is one ask.
func _tell_dropped() -> void:
	var ids: Array = _dropping.keys().filter(func(id: String) -> bool: return _dropping[id])
	if ids.is_empty():
		return
	for id: String in ids:
		_dropping[id] = false
	_os.ask("photo_drop", {"ids": ids})


## Puts what was cut or copied into a folder.
func paste(folder: String) -> String:
	var why := ""
	for id: String in clip.get("ids", []):
		if why == "":
			why = move(id, folder) if bool(clip["cut"]) else copy(id, folder)
	if bool(clip.get("cut", false)):
		clip = {}
	return why
