extends VBoxContainer
## HOOD 2000: Mail: letters to and from a screen name. The letters lie on the server (modules/mail.gd) and come over the
## line; drafts lie on this player's own PC (os_store.gd, "mail_drafts"). MIT License, Copyright (c) 2026 Rekington.
## Design 3.9. Docs: docs/mail_and_printing.md.

const BOXES := [["in", "Inbox"], ["out", "Sent"], ["drafts", "Drafts"]]
const MOST := 1800
const OPENS := {"lease": "Open Lease", "bills": "Open Bills"}

var _os
var _box := "in"
var _rows: Array = []          # every letter the server told of
var _blocked: Array = []
var _drafts: Array = []        # {to, subj, text}
var _open := {}                # {id, text, opens, desk} of the letter shown
var _table
var _paper: Label
var _act: Button
var _tools := {}
var _had := false              # the list came since the line is up
var _pen := {}                 # {to, subj, text} fields while a letter is written, {} otherwise
var _photo: TextureRect        # the photo of the letter shown (parts/photo_camera.gd)
var _photo_line: HBoxContainer
var _keep: Button
var _draft := -1               # the draft that is being written on


func setup(os, _id: String, args: Dictionary) -> void:
	_os = os
	_drafts = os.store.read_list("mail_drafts")
	add_theme_constant_override(&"separation", 6)
	var cam := _camera()
	if cam != null:
		cam.connect(&"photo_came", _on_photo)
		cam.connect(&"photo_went", _on_photo.bind(false))
	_list_page()
	if args.has("text") or args.has("to") or args.has("photo"):
		_write(args)


func fill_toolbar(box: HBoxContainer) -> void:
	for row: Array in [["New", func() -> void: _write({})], ["Reply", _reply], ["Delete", _delete], ["Block", _block], ["SendReceive", _fetch]]:
		var b: Button = _os.tool_button("", "Send/Receive" if row[0] == "SendReceive" else row[0], row[1])
		b.name = row[0]
		_tools[row[0]] = b
		box.add_child(b)
	_paint()


func on_line() -> bool:
	var line: Variant = _os.state.get("line")
	return line is Dictionary and bool(line.get("on", false))


func open_args(args: Dictionary) -> void:
	if args.has("text") or args.has("to") or args.has("photo"):
		_put_away()
		_write(args)


func refresh(_state: Dictionary) -> void:
	if not on_line():
		_had = false
	elif not _had:
		_fetch()
	elif int((_os.state["mail"] as Dictionary).get("new", 0)) != _rows.filter(func(r: Dictionary) -> bool: return bool(r["new"])).size():
		_had = false
		_fetch()
	_paint()


func _fetch() -> void:
	if not on_line():
		_os.open_program("online", {"for": true})
	elif _os.ask_for(_tools.get("SendReceive"), "mail_list"):
		_had = true


func status_text() -> String:
	if not _pen.is_empty():
		return "%d of %d letters" % [(_pen["text"] as TextEdit).text.length(), MOST]
	if not on_line():
		return "Not signed on"
	var mine := _rows.filter(func(r: Dictionary) -> bool: return r["box"] == "in")
	return "%d message%s, %d unread" % [mine.size(), "" if mine.size() == 1 else "s", mine.filter(func(r: Dictionary) -> bool: return bool(r["new"])).size()]


# ------------------------------------------------------------------ the letters

func _clear() -> void:
	for old: Node in get_children():
		remove_child(old)
		old.queue_free()


func _list_page() -> void:
	_clear()
	_pen = {}
	_draft = -1
	add_child(_os.tabs(BOXES, _box, func(id: String) -> void:
		_box = id
		_open = {}
		_list_page()))
	_table = _os.table([{"title": "From" if _box == "in" else "To", "wide": 1.0}, {"title": "Subject", "wide": 1.35}, {"title": "Day", "wide": 0.95}], true,
		"Sign on to fetch your mail" if not on_line() and _box != "drafts" else "No letters")
	_table.size_flags_stretch_ratio = 1.0
	_table.picked.connect(_pick)
	add_child(_table)
	var sheet := PanelContainer.new()
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet.size_flags_stretch_ratio = 1.2
	sheet.add_theme_stylebox_override(&"panel", _os.field_box(_os.PAGE))
	add_child(sheet)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(scroll)
	_paper = _os.label("", 16, _os.TEXT)
	_paper.name = "Paper"
	_paper.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_paper.custom_minimum_size.x = 200
	_paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var inside := VBoxContainer.new()
	inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inside.add_child(_paper)
	scroll.add_child(inside)
	_photo = TextureRect.new()
	_photo.name = "Photo"
	_photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_photo.custom_minimum_size = Vector2(400, 300)
	_photo.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_photo.visible = false
	inside.add_child(_photo)
	_photo_line = HBoxContainer.new()
	_photo_line.name = "PhotoLine"
	_photo_line.visible = false
	_photo_line.add_theme_constant_override(&"separation", 8)
	_keep = _os.button("Keep Photo", func() -> void: _os.ask_for(_keep, "mail_keep", {"id": _open.get("id", -1)}, true), Vector2(130, 32))
	_keep.name = "KeepPhoto"
	_photo_line.add_child(_keep)
	var tell: Button = _os.button("Report Photo", _report, Vector2(130, 32))
	tell.name = "ReportPhoto"
	_photo_line.add_child(tell)
	_act = _os.button("", _do_open, Vector2(170, 32))
	_act.name = "Act"
	_act.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_act.visible = false
	add_child(_act)
	add_child(_photo_line)
	_fill()


func _shown() -> Array:
	return _drafts if _box == "drafts" else _rows.filter(func(r: Dictionary) -> bool: return r["box"] == _box)


func _fill() -> void:
	if not _pen.is_empty():
		return
	_table.set_rows(_shown().map(func(r: Dictionary) -> Array:
		if _box == "drafts":
			return [str(r.get("to", "")), str(r.get("subj", "")), ""]
		return [("* " if bool(r["new"]) else "") + str(r["from" if _box == "in" else "to"]), str(r["subj"]) + (" (photo)" if bool(r.get("photo", false)) else ""), _cdate().stamp(int(r["day"]), String(r["time"]), "%d, %s" % [int(r["day"]), r["time"]])]))
	if _box != "drafts" and not _open.is_empty():
		var at := -1
		for i: int in _shown().size():
			if int(_shown()[i]["id"]) == int(_open["id"]):
				at = i
		_table.select(at)
		if at < 0:
			_open = {}
	_paint()


func _row() -> Dictionary:
	var i: int = _table.selected if _pen.is_empty() else -1
	return _shown()[i] if i >= 0 and i < _shown().size() else {}


func _pick(_i: int) -> void:
	var r := _row()
	if r.is_empty():
		return
	if _box == "drafts":
		var at: int = _table.selected
		_write(r)
		_draft = at
		return
	if _open.get("id") != r["id"]:
		_open = {"id": r["id"]}
		_os.ask_for(self, "mail_open", {"id": r["id"]})
	_paint()


func data_seen(d: Dictionary) -> void:
	match str(d.get("kind", "")):
		"mail_list":
			if d.get("rows") is Array:
				_rows = (d["rows"] as Array).filter(func(r: Variant) -> bool: return r is Dictionary and r.has_all(["id", "box", "from", "to", "subj", "day", "time", "new"]))
				_blocked = d["blocked"] if d.get("blocked") is Array else []
				_had = true
				_fill()
		"mail":
			if not _open.is_empty() and int(d.get("id", -1)) == int(_open["id"]):
				_open = d.duplicate()
				_paint()


func _paint() -> void:
	if _tools.is_empty():
		return
	var r := _row()
	var theirs: bool = not r.is_empty() and _box == "in" and not bool(r.get("desk", true))
	_tools["New"].disabled = not _pen.is_empty()
	_tools["Reply"].disabled = not theirs
	_tools["Delete"].disabled = r.is_empty()
	_tools["Block"].disabled = not theirs
	_tools["Block"].text = "Let In" if theirs and _blocked.has(str(r["from"])) else "Block"
	if _pen.is_empty():
		_paper.text = "" if _open.is_empty() else str(_open.get("text", "Opening..."))
		var opens := str(_open.get("opens", ""))
		_act.visible = OPENS.has(opens) and _os.can_open(opens)
		_act.text = OPENS.get(opens, "")
		var photo := str(_open.get("photo", ""))
		var cam := _camera()
		_photo.texture = cam.call(&"texture", photo) if cam != null and photo != "" else null
		_photo.visible = _photo.texture != null
		_photo_line.visible = photo != "" and _box == "in"
		_keep.disabled = _os.files.photos.has(photo)
		if bool(_open.get("photo_off", false)):
			_paper.text += "\n\n[This photo is gone]"
		elif photo != "" and _photo.texture == null:
			_paper.text += "\n\n[%s]" % ("The photo did not come" if cam == null or bool(cam.call(&"missing", photo)) else "The photo is coming")
	_os.write_status()


func _do_open() -> void:
	_os.open_program(str(_open.get("opens", "")))


static func _camera() -> Object:
	return Engine.get_meta(&"hood_rp_photo_camera") if Engine.has_meta(&"hood_rp_photo_camera") else null


func _on_photo(id: String, _ok: bool) -> void:
	if _pen.is_empty() and str(_open.get("photo", "")) == id:
		_paint()


func _report() -> void:
	var id := str(_open.get("photo", ""))
	var cam := _camera()
	if id != "" and cam != null:
		_os.message("ask", "Report", "Tell the staff about this photo?", [["Yes", func() -> void: cam.call(&"report", id)], ["No", Callable()]])


func _delete() -> void:
	var r := _row()
	if r.is_empty():
		return
	if _box == "drafts":
		_drafts.remove_at(_table.selected)
		_os.store.keep_list("mail_drafts", _drafts)
		_fill()
	elif _os.ask_for(_tools["Delete"], "mail_del", {"id": r["id"]}, true):
		_open = {}


func _block() -> void:
	var name_of := str(_row().get("from", ""))
	var on := not _blocked.has(name_of)
	_os.message("ask", "Mail", "Take no more letters from %s?" % name_of if on else "Take letters from %s again?" % name_of,
		[["Yes", func() -> void: _os.ask_for(_tools["Block"], "mail_block", {"name": name_of, "on": on}, true)], ["No", Callable()]])


func _unread() -> void:
	var r := _row()
	if not r.is_empty() and _os.ask_for(self, "mail_unread", {"id": r["id"]}):
		_open = {}
		_table.select(-1)


# ------------------------------------------------------------------ writing one

func _reply() -> void:
	var r := _row()
	var subj := str(r.get("subj", ""))
	_write({"to": str(r.get("from", "")), "subj": (subj if subj.begins_with("Re: ") else "Re: " + subj).left(40)})


func _write(letter: Dictionary) -> void:
	_clear()
	_draft = -1
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override(&"h_separation", 8)
	add_child(grid)
	for row: Array in [["to", "To", 25], ["subj", "Subject", 40]]:
		grid.add_child(_os.label(row[1], 16, _os.TEXT))
		var f: LineEdit = _os.field(str(letter.get(row[0], "")).left(row[2]), Callable(), 300)
		f.name = "Field_" + row[0]
		f.max_length = row[2]
		f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pen[row[0]] = f
		grid.add_child(f)
	var photos := _photo_list(str(letter.get("photo", "")))
	if photos.size() > 1:
		grid.add_child(_os.label("Photo", 16, _os.TEXT))
		var pick: Button = _os.drop(photos, str(letter.get("photo", "")), func(_id: String) -> void: pass, 300)
		pick.name = "Field_photo"
		pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_pen["photo"] = pick
		grid.add_child(pick)
	var memo: TextEdit = _os.memo(str(letter.get("text", "")).left(MOST))
	memo.name = "Text"
	memo.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	memo.add_theme_font_override(&"font", _os.font("table"))
	memo.add_theme_font_size_override(&"font_size", _os.fs(16))
	memo.add_theme_color_override(&"font_color", _os.TEXT)
	memo.add_theme_stylebox_override(&"normal", _os.field_box(_os.CONTENT))
	memo.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	memo.text_changed.connect(func() -> void:
		if memo.text.length() > MOST:
			memo.text = memo.text.left(MOST)
			memo.set_caret_line(memo.get_line_count() - 1)
			memo.set_caret_column(MOST)
		_os.write_status())
	_pen["text"] = memo
	add_child(memo)
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 8)
	add_child(line)
	var send: Button = _os.button("Send", _send, Vector2(110, 32))
	send.name = "Send"
	_pen["send"] = send
	line.add_child(send)
	var later: Button = _os.button("Keep as Draft", func() -> void:
		_put_away()
		_list_page(), Vector2(150, 32))
	later.name = "Later"
	line.add_child(later)
	var away: Button = _os.button("Throw Away", func() -> void:
		_drop_draft()
		_list_page(), Vector2(130, 32))
	away.name = "Away"
	line.add_child(away)
	_paint()
	if is_inside_tree():
		_os.focus.call_deferred(_pen["to"] if (_pen["to"] as LineEdit).text == "" else memo)


## What may go with a letter: [["", "No photo"], [photo id, its file's name], ...]. Nothing but the first: no such line.
func _photo_list(now: String) -> Array:
	var out: Array = [["", "No photo"]]
	for id: String in _os.files.photo_files():
		var photo := String(_os.files.nodes[id]["text"])
		if not out.any(func(row: Array) -> bool: return row[0] == photo):
			out.append([photo, String(_os.files.nodes[id]["name"])])
	if now != "" and not out.any(func(row: Array) -> bool: return row[0] == now):
		out.append([now, "A photo that is gone"])
	return out


func _letter() -> Dictionary:
	var out := {"to": _pen["to"].text.strip_edges(), "subj": _pen["subj"].text.strip_edges(), "text": _pen["text"].text}
	if _pen.has("photo") and String((_pen["photo"] as Button).get_meta(&"now")) != "":
		out["photo"] = String((_pen["photo"] as Button).get_meta(&"now"))
	return out


func _send() -> void:
	if not on_line():
		_os.open_program("online", {"for": true})
	else:
		_os.ask_for(_pen["send"], "mail_send", _letter(), true)


func answered(ok: bool, op: String) -> void:
	if op == "mail_send" and ok and not _pen.is_empty():
		_drop_draft()
		_box = "out"
		_open = {}
		_list_page()
	elif op == "mail_keep" and _pen.is_empty():
		_paint()
	elif op == "mail_open" and not ok:
		_open = {}
		_paint()
	elif op == "mail_list" and not ok:
		_had = false


func _drop_draft() -> void:
	if _draft >= 0 and _draft < _drafts.size():
		_drafts.remove_at(_draft)
		_os.store.keep_list("mail_drafts", _drafts)
	_draft = -1


## What was begun goes into Drafts.
func _put_away() -> void:
	if _pen.is_empty():
		return
	var letter := _letter()
	_drop_draft()
	if String(letter["text"]).strip_edges() != "" or letter["subj"] != "" or letter.has("photo"):
		_drafts.push_front(letter)
		_drafts.resize(mini(_drafts.size(), 50))
		_os.store.keep_list("mail_drafts", _drafts)
	_pen = {}


func can_close() -> bool:
	_put_away()
	return true


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
			return [_os.word("new", func() -> void: _write({}), {"enabled": _pen.is_empty()}),
				_os.word("print", func() -> void: _os.print_text(self, str(_row().get("subj", "")), "From: %s\nTo: %s\n\n%s" % [_row().get("from", ""), _row().get("to", ""), _open.get("text", "")]), {"enabled": _os.can_print() and _open.has("text") and not _row().is_empty()}), {"sep": true},
				_os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]},
		{"title": "Edit", "items": func() -> Array:
			return [_os.word("delete", _delete, {"enabled": not _row().is_empty()}),
				_os.word("mark_unread", _unread, {"enabled": _box == "in" and not _row().is_empty()})]},
		{"title": "Tools", "items": func() -> Array:
			return [{"id": "people", "text": "Address Book", "do": func() -> void: _os.open_program("address_book")}]}]


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
