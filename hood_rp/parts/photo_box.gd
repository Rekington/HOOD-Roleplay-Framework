extends Node
## The pictures this client got from the server's photo store (hood_rp_server data/photo_store.gd, docs/photo_store.md): puts the
## parts together, checks them, and keeps each picture by its id, so it comes only once. MIT License, Copyright (c) 2026 Rekington.
##
## For other parts and views: Engine.get_meta(&"hood_rp_photo_box").
##   want(id, ask): `ask` is a Callable that sends the caller's own request, which the server answers with the store's
##     send() when this player may see the picture. Called at once, and again when nothing came, ASKS_MOST times. Nothing
##     happens for a picture that is here.
##   has(id), lost(id) (the server has none, or it never came), image(id) -> Image or null, bytes(id), forget(id)
##   signal came(id, ok)
## Only a picture somebody wanted is taken. Kept in user://hood_photos, the last KEEP.
## Message: photo_part {id, i, of, data}.

signal came(id: String, ok: bool)

const META := &"hood_rp_photo_box"
const FOLDER := "user://hood_photos"
const KEEP := 150
const BYTES_MOST := 204800
const PARTS_MOST := 40
const ASK_AGAIN_MS := 8000
const ASKS_MOST := 3
const LOST_MS := 60000           # after this one that was not there may be wanted again

var net: Node
var _coming := {}                # id -> {parts: {i: bytes}, of, at: msec, asks, ask: Callable}
var _lost := {}                  # id -> msec
var _wait := 0.0


func setup(_hood, net_in: Node) -> void:
	net = net_in
	Engine.set_meta(META, self)
	net.on("photo_part", _on_part)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_coming.clear()
			_lost.clear())


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


static func id_ok(id: String) -> bool:
	if id.length() < 3 or id.length() > 60:
		return false
	for c: String in id:
		if not (c >= "a" and c <= "z") and not (c >= "0" and c <= "9") and c != "_":
			return false
	return true


func path_of(id: String) -> String:
	return FOLDER.path_join(id + ".img")


func has(id: String) -> bool:
	return id_ok(id) and FileAccess.file_exists(path_of(id))


func lost(id: String) -> bool:
	return _lost.has(id) and Time.get_ticks_msec() - int(_lost[id]) < LOST_MS


func want(id: String, ask: Callable) -> void:
	if has(id) or lost(id) or _coming.has(id):
		return
	if not id_ok(id):
		_lose(id)
		return
	_coming[id] = {"parts": {}, "of": 0, "at": Time.get_ticks_msec(), "asks": 1, "ask": ask}
	ask.call()


func bytes(id: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path_of(id)) if has(id) else PackedByteArray()


func image(id: String) -> Image:
	if not has(id):
		return null
	var out := picture_of(bytes(id))
	if out == null:   # a file that went bad is fetched again
		forget(id)
	return out


func forget(id: String) -> void:
	if has(id):
		DirAccess.remove_absolute(path_of(id))
	_lost.erase(id)


static func picture_of(data: PackedByteArray) -> Image:
	if data.size() < 100 or data.size() > BYTES_MOST:
		return null
	var out := Image.new()
	var err: int = ERR_INVALID_DATA
	if data[0] == 0xFF and data[1] == 0xD8:
		err = out.load_jpg_from_buffer(data)
	elif data[0] == 0x89 and data[1] == 0x50:
		err = out.load_png_from_buffer(data)
	return out if err == OK and not out.is_empty() else null


func _lose(id: String) -> void:
	_coming.erase(id)
	_lost[id] = Time.get_ticks_msec()
	came.emit(id, false)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _coming.is_empty():
		return
	_wait = 0.5
	var now := Time.get_ticks_msec()
	for id: String in _coming.keys():
		var one: Dictionary = _coming[id]
		if now - int(one["at"]) < ASK_AGAIN_MS:
			continue
		if int(one["asks"]) >= ASKS_MOST or not (one["ask"] as Callable).is_valid():
			_lose(id)
			continue
		one["asks"] = int(one["asks"]) + 1
		one["at"] = now
		(one["ask"] as Callable).call()


func _on_part(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("id") is String or not (data as Dictionary).get("data") is PackedByteArray:
		return
	var id := String(data["id"])
	if not _coming.has(id):
		return
	var one: Dictionary = _coming[id]
	var of := int(data.get("of", 0))
	var i := int(data.get("i", 0))
	if of <= 0 or of > PARTS_MOST or i < 0 or i >= of:
		_lose(id)
		return
	one["of"] = of
	one["at"] = Time.get_ticks_msec()
	one["parts"][i] = data["data"]
	if (one["parts"] as Dictionary).size() < of:
		return
	var whole := PackedByteArray()
	for k in of:
		whole.append_array(one["parts"].get(k, PackedByteArray()))
	if picture_of(whole) == null:
		_lose(id)
		return
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var f := FileAccess.open(path_of(id), FileAccess.WRITE)
	if f == null:
		_lose(id)
		return
	f.store_buffer(whole)
	f.close()
	_coming.erase(id)
	_prune()
	came.emit(id, true)


func _prune() -> void:
	var files := Array(DirAccess.get_files_at(FOLDER))
	if files.size() <= KEEP:
		return
	files.sort_custom(func(a: String, b: String) -> bool:
		return FileAccess.get_modified_time(FOLDER.path_join(a)) < FileAccess.get_modified_time(FOLDER.path_join(b)))
	for file: String in files.slice(0, files.size() - KEEP):
		DirAccess.remove_absolute(FOLDER.path_join(file))
