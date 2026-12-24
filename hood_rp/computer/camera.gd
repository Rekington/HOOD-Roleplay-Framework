extends VBoxContainer
## HOOD 2000: Camera Link: a Brook 24 Camera from the pockets on the cable of this computer. Connect it (that takes a moment),
## look through its photos, copy them to My Documents, delete them from the camera. The server decides and keeps it all
## (modules/photo_cameras.gd, state part `cam`); the pictures come through parts/photo_camera.gd. MIT License, Copyright (c)
## 2026 Rekington. Docs: docs/photo_cameras.md.

const SMALL := Vector2(112, 84)
const DOING := {"link": "Connecting the camera", "copy": "Copying the photos"}

var _os
var _cam: Object               # parts/photo_camera.gd
var _picked := {}              # photo id -> true
var _last := ""                # the one shown large
var _drawn := []               # the ids the small ones were made of
var _small := {}               # photo id -> {button, face}
var _tools := {}
var _away: VBoxContainer       # nothing is connected: the cameras in the pockets
var _table
var _work: VBoxContainer
var _doing: Label
var _bar: ProgressBar
var _end := 0
var _long := 1.0
var _on: HBoxContainer         # connected: the photos
var _grid: HFlowContainer
var _none: Label
var _large: TextureRect
var _about: Label


func setup(os, _id: String) -> void:
	_os = os
	_cam = Engine.get_meta(&"hood_rp_photo_camera") if Engine.has_meta(&"hood_rp_photo_camera") else null
	add_theme_constant_override(&"separation", 6)
	_away = VBoxContainer.new()
	_away.name = "Away"
	_away.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_away)
	_table = os.table([{"title": "Camera", "wide": 1.6}, {"title": "Photos", "wide": 0.6, "right": true}], true, "No camera in your pockets")
	_table.picked.connect(func(_i: int) -> void: _paint())
	_away.add_child(_table)
	_work = VBoxContainer.new()
	_work.name = "Work"
	add_child(_work)
	_doing = os.label("", 15, os.TEXT)
	_work.add_child(_doing)
	_bar = os.progress()
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_work.add_child(_bar)
	_on = HBoxContainer.new()
	_on.name = "Photos"
	_on.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_on.add_theme_constant_override(&"separation", 6)
	add_child(_on)
	var sheet := PanelContainer.new()
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet.size_flags_stretch_ratio = 1.1
	sheet.add_theme_stylebox_override(&"panel", os.field_box(os.PAGE))
	_on.add_child(sheet)
	_none = os.label("No photos on it", 16, os.TEXT_OFF)
	_none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_none.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sheet.add_child(_none)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	sheet.add_child(scroll)
	_grid = HFlowContainer.new()
	_grid.name = "Grid"
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override(&"h_separation", 4)
	_grid.add_theme_constant_override(&"v_separation", 4)
	scroll.add_child(_grid)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_on.add_child(side)
	var dark := PanelContainer.new()
	dark.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dark.clip_contents = true
	dark.add_theme_stylebox_override(&"panel", os.field_box(Color("2b2b2b")))
	side.add_child(dark)
	_large = TextureRect.new()
	_large.name = "Large"
	_large.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_large.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	dark.add_child(_large)
	_about = os.label("", 14, os.TEXT)
	_about.name = "About"
	side.add_child(_about)
	if _cam != null:
		_cam.connect(&"photo_came", _on_came)
		_cam.connect(&"photo_went", _on_went)
	refresh({})


func fill_toolbar(box: HBoxContainer) -> void:
	for row: Array in [["Connect", _link], ["Select All", _all], ["Copy to My Documents", _copy], ["Delete", _delete]]:
		var b: Button = _os.tool_button("", row[0], row[1])
		b.name = String(row[0]).replace(" ", "")
		_tools[b.name] = b
		box.add_child(b)
	_paint()


func _state() -> Dictionary:
	var mine: Variant = _os.state.get("cam")
	return mine if mine is Dictionary else {}


func _cams() -> Array:
	var rows: Variant = _state().get("cams")
	return rows if rows is Array else []


func _photos() -> Array:
	var link: Variant = _state().get("link")
	return link["photos"] if link is Dictionary and link.get("photos") is Array else []


func linked() -> bool:
	return _state().get("link") is Dictionary


func refresh(_new: Dictionary) -> void:
	var job: Variant = _state().get("job")
	if job is Dictionary:
		_end = Time.get_ticks_msec() + int(float(job.get("left", 0.0)) * 1000.0)
		_long = maxf(float(job.get("seconds", 1.0)), 0.1)
		_doing.text = String(DOING.get(str(job.get("what", "")), "Working"))
	else:
		_end = 0
	_table.set_rows(_cams().map(func(row: Dictionary) -> Array: return ["Brook 24 Camera", "%d of %d" % [int(row.get("n", 0)), int(_state().get("most", 24))]]))
	if _table.selected < 0 and not _cams().is_empty():
		_table.select(0)
	_fill()
	_paint()


func _fill() -> void:
	var ids := _photos().map(func(row: Dictionary) -> String: return String(row.get("id", "")))
	for id: String in _picked.keys():
		if not ids.has(id):
			_picked.erase(id)
	if not ids.has(_last):
		_last = String(ids[-1]) if not ids.is_empty() else ""
	if ids == _drawn:
		return
	_drawn = ids
	_small = {}
	for old: Node in _grid.get_children():
		_grid.remove_child(old)
		old.queue_free()
	for id: String in ids:
		var b: Button = _os.button("", _pick.bind(id), SMALL + Vector2(10, 10))
		b.name = "Small%d" % _small.size()
		var face := TextureRect.new()
		face.name = "Face"
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 5)
		b.add_child(face)
		b.draw.connect(func() -> void:
			if _picked.has(id):
				b.draw_rect(Rect2(Vector2(2, 2), b.size - Vector2(4, 4)), _os.look["select"], false, 3.0))
		_small[id] = {"button": b, "face": face}
		_grid.add_child(b)


func _picture(id: String) -> Texture2D:
	return _cam.call(&"texture", id) if _cam != null and id != "" else null


func _paint() -> void:
	if _tools.is_empty():
		return
	var on := linked()
	var busy := _end > 0
	_away.visible = not on and not busy
	_work.visible = busy
	_on.visible = on
	for id: String in _small:
		var face: TextureRect = _small[id]["face"]
		if face.texture == null and on:
			face.texture = _picture(id)
		(_small[id]["button"] as Button).queue_redraw()
	_none.visible = _small.is_empty()
	_large.texture = _picture(_last) if on else null
	_about.text = ""
	for row: Dictionary in _photos():
		if row.get("id") == _last:
			_about.text = _line(row)
	_tools["Connect"].text = "Disconnect" if on else "Connect"
	_tools["Connect"].disabled = busy or (not on and _table.selected < 0)
	_tools["SelectAll"].disabled = busy or _small.is_empty()
	_tools["CopytoMyDocuments"].disabled = busy or _picked.is_empty()
	_tools["Delete"].disabled = busy or _picked.is_empty()
	_os.write_status()


static func _line(row: Dictionary) -> String:
	var parts := PackedStringArray([str(row.get("at", "")), str(row.get("place", ""))])
	return ", ".join(PackedStringArray(Array(parts).filter(func(s: String) -> bool: return s != "")))


func status_text() -> String:
	if not linked():
		return ""
	return "%d of %d photos, %d picked. My Documents holds %d of %d" % [_photos().size(), int(_state().get("most", 24)), _picked.size(),
		(_state()["files"] as Array).size() if _state().get("files") is Array else 0, int(_state().get("files_most", 60))]


func _process(_delta: float) -> void:
	if _end > 0:
		_bar.value = clampf(1.0 - (_end - Time.get_ticks_msec()) / (_long * 1000.0), 0.0, 1.0) * 100.0


func _on_came(id: String, _ok: bool) -> void:
	if _small.has(id):
		_paint()


func _on_went(id: String) -> void:
	if _small.has(id):
		(_small[id]["face"] as TextureRect).texture = null
		_paint()


func answered(_ok: bool, _op: String) -> void:
	_paint()


# ------------------------------------------------------------------ what is done with it

func _link() -> void:
	if linked():
		_os.ask_for(_tools["Connect"], "cam_unlink", {}, true)
	elif _table.selected >= 0 and _table.selected < _cams().size():
		_os.ask_for(_tools["Connect"], "cam_link", {"slot": int(_cams()[_table.selected]["slot"])}, true)


func _pick(id: String) -> void:
	if _picked.has(id):
		_picked.erase(id)
	else:
		_picked[id] = true
	_last = id
	_paint()


func _all() -> void:
	var every := _picked.size() == _small.size()
	_picked = {}
	if not every:
		for id: String in _small:
			_picked[id] = true
	_paint()


func _copy() -> void:
	_os.ask_for(_tools["CopytoMyDocuments"], "cam_copy", {"ids": _picked.keys()}, true)


func _delete() -> void:
	var ids := _picked.keys()
	if ids.is_empty():
		return
	_os.message("ask", "Delete", "Delete %s from the camera? They cannot come back." % ("%d photos" % ids.size() if ids.size() > 1 else "this photo"),
		[["No", Callable()], ["Yes", func() -> void: _os.ask_for(_tools["Delete"], "cam_del", {"ids": ids}, true)]])


func on_key(event: InputEventKey) -> bool:
	if event.keycode == KEY_DELETE and not _picked.is_empty() and _end == 0:
		_delete()
		return true
	return false


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
			return [_os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]},
		{"title": "View", "items": func() -> Array:
			return [_os.word("refresh", func() -> void: _os.ask("ping"))]}]
