extends VBoxContainer
## HOOD 2000: the Image Viewer: the pictures in My Documents, one at a time, small ones under it. Print Screen makes them
## (os_shell.gd capture), a photo camera takes photos (camera.gd). MIT License, Copyright (c) 2026 Rekington. Design 3.13.

const SMALL := Vector2(64, 50)

var file := ""
var _os
var _shows: TextureRect
var _empty: Label
var _strip: HBoxContainer
var _tools := {}
var _cam: Object               # parts/photo_camera.gd, null without it
var _real := false             # as large as it is, not as large as the window


func setup(os, _id: String, args: Dictionary) -> void:
	_os = os
	add_theme_constant_override(&"separation", 4)
	var dark := PanelContainer.new()
	dark.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dark.add_theme_stylebox_override(&"panel", os.field_box(Color("2b2b2b")))
	dark.clip_contents = true
	add_child(dark)
	_shows = TextureRect.new()
	_shows.name = "Shows"
	_shows.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shows.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	dark.add_child(_shows)
	_empty = os.label("No pictures yet. Print Screen takes one.", 15, os.LIGHT)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dark.add_child(_empty)
	var scroll := ScrollContainer.new()
	scroll.name = "Strip"
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = SMALL.y + 26.0
	add_child(scroll)
	_strip = HBoxContainer.new()
	_strip.add_theme_constant_override(&"separation", 4)
	scroll.add_child(_strip)
	file = String(args.get("file", ""))
	os.files.changed.connect(_fill)
	_cam = Engine.get_meta(&"hood_rp_photo_camera") if Engine.has_meta(&"hood_rp_photo_camera") else null
	if _cam != null:
		_cam.connect(&"photo_came", _on_came)


func fill_toolbar(box: HBoxContainer) -> void:
	for row: Array in [["Previous", _step.bind(-1)], ["Next", _step.bind(1)], ["Take a Picture", _take], ["Set as Wallpaper", _wall], ["Report", _report], ["Delete", _delete]]:
		var b: Button = _os.tool_button("", row[0], row[1])
		b.name = String(row[0]).replace(" ", "")
		_tools[b.name] = b
		box.add_child(b)
	_fill()


func refresh(_state: Dictionary) -> void:
	_name_it()


func open_args(args: Dictionary) -> void:
	_show(String(args.get("file", file)))


func status_text() -> String:
	if file == "":
		return "No pictures"
	var row: Dictionary = _os.files.get_node(file)
	if _photo(file) != "":
		var told: Dictionary = _os.files.photos.get(_photo(file), {})
		return ", ".join(PackedStringArray([_os.files.path(file), str(told.get("at", "")), str(told.get("place", ""))].filter(func(s: String) -> bool: return s != "")))
	return "%s, %d x %d, %d MB, %s" % [_os.files.path(file), _os.files.PICTURE_SIZE.x, _os.files.PICTURE_SIZE.y, _os.files.PICTURE_MB, _cdate().day(int(row["day"]), "day %d" % row["day"])]


func _all() -> Array:
	var out: Array = _os.files.nodes.keys().filter(func(id: String) -> bool:
		return ["picture", "photo"].has(_os.files.nodes[id]["kind"]) and not _os.files.inside(id, "bin"))
	out.sort_custom(func(a: String, b: String) -> bool: return int(a.trim_prefix("n")) < int(b.trim_prefix("n")))
	return out


## The photo a file holds, "" for a picture of the desktop.
func _photo(id: String) -> String:
	return String(_os.files.nodes[id]["text"]) if _os.files.nodes.has(id) and _os.files.nodes[id]["kind"] == "photo" else ""


## What a file shows, null for nothing (yet): a photo comes from the server.
func _face(id: String) -> Texture2D:
	if _photo(id) != "":
		return _cam.call(&"texture", _photo(id)) if _cam != null and _os.files.photo_there(id) else null
	var image: Image = _os.files.picture(id) if id != "" else null
	return ImageTexture.create_from_image(image) if image != null else null


func _on_came(id: String, _ok: bool) -> void:
	if _all().any(func(node: String) -> bool: return _photo(node) == id):
		_fill()


## Why a file shows nothing.
func _why_empty(id: String) -> String:
	if _photo(id) == "":
		return "This picture is damaged."
	if not _os.files.photo_there(id):
		return "This photo is gone."
	return "This photo did not come." if _cam == null or bool(_cam.call(&"missing", _photo(id))) else "Opening..."


func _report() -> void:
	var id := _photo(file)
	if id != "" and _cam != null:
		_os.message("ask", "Report", "Tell the staff about this photo?", [["Yes", func() -> void: _cam.call(&"report", id)], ["No", Callable()]])


func _fill() -> void:
	if _tools.is_empty() or not is_inside_tree():
		return
	for old: Node in _strip.get_children():
		_strip.remove_child(old)
		old.queue_free()
	for id: String in _all():
		var b: Button = _os.button("", _show.bind(id), SMALL + Vector2(6, 6))
		b.name = "Small_" + id
		_os.tip(b, String(_os.files.get_node(id)["name"]))
		var face := _face(id)
		if face != null:
			var t := TextureRect.new()
			t.texture = face
			t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t.position = Vector2(3, 3)
			t.size = SMALL
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(t)
		_strip.add_child(b)
	_show(file)


func _show(id: String) -> void:
	var all := _all()
	file = id if all.has(id) else (String(all[-1]) if not all.is_empty() else "")
	_shows.texture = _face(file)
	_shows.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED if _real else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_empty.visible = _shows.texture == null
	_empty.text = "No pictures yet. Print Screen takes one." if file == "" else _why_empty(file)
	_tools["Report"].visible = _photo(file) != ""
	for what: String in ["SetasWallpaper", "Delete"]:
		_tools[what].disabled = _shows.texture == null and (what != "Delete" or file == "")
	_tools["SetasWallpaper"].visible = _photo(file) == ""   # the wallpaper is read before the server sends photos
	_tools["Previous"].disabled = all.size() < 2
	_tools["Next"].disabled = all.size() < 2
	_name_it()


func _name_it() -> void:
	_os.set_title(self, String(_os.files.get_node(file)["name"]) if file != "" else "")
	_os.write_status()


func _step(by: int) -> void:
	var all := _all()
	if not all.is_empty():
		_show(all[posmod(all.find(file) + by, all.size())])


## Its own window goes aside for the moment.
func _take() -> void:
	var node: Control = _os.window_of(self).node
	node.modulate.a = 0.0
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var why: String = _os.capture()
	node.modulate.a = 1.0
	if why != "":
		_os.message("error", "Image Viewer", why)
	else:
		_show(_all()[-1])


func _wall() -> void:
	if file != "":
		_os.set_wall(file)
		_os.note(true, "It is the wallpaper now")


func _delete() -> void:
	if file != "":
		_os.message("ask", "Delete", "Send '%s' to the Recycle Bin?" % _os.files.get_node(file)["name"],
			[["Yes", func() -> void: _os.files.remove(file)], ["No", Callable()]])


func on_key(event: InputEventKey) -> bool:
	match event.keycode:
		KEY_LEFT, KEY_PAGEUP:
			_step(-1)
		KEY_RIGHT, KEY_PAGEDOWN:
			_step(1)
		KEY_DELETE:
			_delete()
		_:
			return false
	return true


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
			return [_os.word("rename", func() -> void:
					_os.ask_name(self, "Rename", String(_os.files.get_node(file)["name"]), func(text: String) -> String: return _os.files.rename(file, text)), {"enabled": file != "", "keys": ""}),
				{"id": "mail", "text": "Send by Mail...", "enabled": _photo(file) != "" and _os.can_open("mail"), "do": func() -> void:
					_os.open_program("mail", {"photo": _photo(file), "subj": String(_os.files.get_node(file)["name"])})},
				_os.word("delete", _delete, {"enabled": file != ""}), {"sep": true}, _os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]},
		{"title": "View", "items": func() -> Array:
			return [{"id": "fit", "text": "Fit the Window", "radio": not _real, "do": _size_it.bind(false)}, {"id": "real", "text": "Real Size", "radio": _real, "do": _size_it.bind(true)}]}]


func _size_it(real: bool) -> void:
	_real = real
	_show(file)


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
