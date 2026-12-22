extends VBoxContainer
## HOOD 2000: FileFinder: folders at the left, what lies in the picked one at the right, and the Recycle Bin, which is one
## of them. The files themselves are in os_files.gd. MIT License, Copyright (c) 2026 Rekington. Design 3.1 and 3.2.

const PULL := 4.0
const TREE := 204.0
const COLUMNS := [["name", "Name", 0.42], ["kind", "Kind", 0.2], ["size", "Size", 0.14], ["day", "Day", 0.24]]

var folder := "d"
var picked: Array = []
var _os
var _tree: Control
var _paper: PanelContainer
var _scroll: ScrollContainer
var _box: Container
var _head: HBoxContainer
var _empty: Label
var _address: LineEdit
var _tools := {}
var _been: Array = []          # folders before this one
var _ahead: Array = []
var _drag := {}
var _ghost: Control
var _sort := "name"


## One file, as a picture with its name under it or as a line.
class Item extends Button:
	var page
	var os
	var id := ""
	var row := {}
	var lit := false

	func _draw() -> void:
		var type: Font = os.font("main")
		var size_of: int = os.fs(15)
		var ink: Color = os.look["select_text"] if lit else os.TEXT
		var icon := String(row["icon"])
		if page.details():
			if lit:
				draw_rect(Rect2(Vector2.ZERO, size), os.look["select"])
			draw_texture(os.icon(icon, 16), Vector2(4, floorf((size.y - 16.0) * 0.5)))
			var base := floorf((size.y + type.get_ascent(size_of) - type.get_descent(size_of)) * 0.5)
			var x := 0.0
			for col: Array in page.COLUMNS:
				var left := 24.0 if x == 0.0 else x + 4.0
				draw_string(type, Vector2(left, base), page.cell(id, col[0]), HORIZONTAL_ALIGNMENT_LEFT, x + size.x * col[2] - left - 4.0, size_of, ink)
				x += size.x * col[2]
			return
		draw_texture(os.icon_picked(icon, 32) if lit else os.icon(icon, 32), Vector2(floorf((size.x - 32.0) * 0.5), 4))
		var words := TextParagraph.new()
		words.add_string(String(row["name"]), type, size_of)
		words.width = size.x - 4.0
		words.max_lines_visible = 2
		words.alignment = HORIZONTAL_ALIGNMENT_CENTER
		words.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
		words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if lit:
			draw_rect(Rect2(2, 39, size.x - 4.0, words.get_size().y + 2.0), os.look["select"])
		words.draw(get_canvas_item(), Vector2(2, 40), ink)


func setup(os, _id: String, args: Dictionary) -> void:
	_os = os
	add_theme_constant_override(&"separation", 0)
	var halves := HBoxContainer.new()
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	halves.add_theme_constant_override(&"separation", 4)
	add_child(halves)
	_tree = os.tree([], func(id: String) -> void: go(id))
	_tree.custom_minimum_size.x = TREE * (1.2 if os.large else 1.0)
	halves.add_child(_tree)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override(&"separation", 0)
	halves.add_child(right)
	_head = HBoxContainer.new()
	_head.name = "Heads"
	_head.add_theme_constant_override(&"separation", 0)
	for col: Array in COLUMNS:
		var b: Button = os.button(col[1], _sort_by.bind(col[0]), Vector2(20, 24))
		b.name = "Head_" + col[0]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = col[2]
		_head.add_child(b)
	right.add_child(_head)
	_paper = PanelContainer.new()
	_paper.name = "Paper"
	_paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_paper.mouse_filter = Control.MOUSE_FILTER_STOP
	_paper.add_theme_stylebox_override(&"panel", os.bevel(os.CONTENT, true))
	_paper.gui_input.connect(func(event: InputEvent) -> void:
		var press := event as InputEventMouseButton
		if press != null and press.pressed and press.button_index == MOUSE_BUTTON_LEFT:
			_pick([]))
	os.context(_paper, func(_at: Vector2) -> Array:
		_pick([])
		return _menu_empty())
	right.add_child(_paper)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_paper.add_child(_scroll)
	_empty = os.label("Nothing here", 15, os.TEXT_OFF)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_paper.add_child(_empty)
	var wish := String(args.get("folder", "d"))
	folder = wish if os.files.is_folder(wish) else "d"
	os.files.changed.connect(_fill)
	_fresh.call_deferred()


func open_args(args: Dictionary) -> void:
	go(String(args.get("folder", folder)))


func fill_toolbar(box: HBoxContainer) -> void:
	for row: Array in [["Back", "Back", _back], ["Forward", "Forward", _forward], ["Up", "Up", _up], ["Restore", "Restore", _restore],
			["Empty", "Empty Bin", _ask_empty]]:
		var b: Button = _os.tool_button("", row[1], row[2])
		b.name = row[0]
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_tools[row[0]] = b
		box.add_child(b)
	_address = _os.field("", func(text: String) -> void:
		var to: String = _os.files.at_path(text)
		if to == "":
			_os.message("error", "FileFinder", "Cannot find '%s'. Check the name and try again." % text.left(40))
		elif _os.files.is_folder(to):
			go(to)
		else:
			_os.open_file(to), 120)
	_address.name = "Address"
	_address.max_length = 120
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(_address)
	_fill()


func refresh(_state: Dictionary) -> void:
	if folder == "c" or folder == "computer" or not _os.files.is_folder(folder):   # or it is gone: somebody left the gang
		_fill()
	_os.set_title(self, String(_os.files.get_node(folder)["name"]))


func status_text() -> String:
	var shown: Array = picked if not picked.is_empty() else _os.files.list(folder)
	var sum := 0
	for id: String in shown:
		sum += _os.files.megabytes(id)
	return "%d object%s%s, %d MB    D: %d of %d MB used" % [shown.size(), "" if shown.size() == 1 else "s",
		" picked" if not picked.is_empty() else "", sum, _os.files.used(), _os.files.disk_mb()]


# ------------------------------------------------------------------ where

func go(to: String, remember := true) -> void:
	if not _os.files.is_folder(to) or to == folder:
		_fill()
		return
	var from := folder
	if remember:
		_been.append(folder)
		_ahead = []
	folder = to
	picked = []
	if not (_os.files.inside(from, "received") and _os.files.inside(to, "received")):
		_fresh()
	_fill()


## What the server keeps is asked for when its folder opens.
func _fresh() -> void:
	if _os.files.inside(folder, "received"):
		_os.ask("papers")
	elif _os.files.inside(folder, "net") or folder == "computer":
		_os.files.network.ask()


func _back() -> void:
	if not _been.is_empty():
		_ahead.append(folder)
		go(_been.pop_back(), false)


func _forward() -> void:
	if not _ahead.is_empty():
		_been.append(folder)
		go(_ahead.pop_back(), false)


func _up() -> void:
	var up := String(_os.files.get_node(folder)["in"])
	if up != "":
		go(up)


func details() -> bool:
	return bool(_os.store.settings["file_details"])


func _set_details(on: bool) -> void:
	_os.store.set_setting("file_details", on)
	_fill()


func _sort_by(what: String) -> void:
	_sort = what
	_fill()


## What stands in a column of the list.
func cell(id: String, what: String) -> String:
	var row: Dictionary = _os.files.get_node(id)
	match what:
		"name":
			return String(row["name"])
		"kind":
			return _os.files.KINDS[row["kind"]]
		"size":
			return "%d MB" % _os.files.megabytes(id) if row["kind"] != "program" and row["kind"] != "shortcut" else ""
	return _cdate().stamp(int(row["day"]), String(row["time"]), "Day %d, %s" % [row["day"], row["time"]]) if int(row["day"]) > 0 else ""


# ------------------------------------------------------------------ drawing it

func _tree_rows(id: String) -> Dictionary:
	var under: Array = [] if id == "c" or id == "bin" else _os.files.list(id).filter(_os.files.is_folder)
	var row: Dictionary = _os.files.get_node(id)
	return {"id": id, "text": row["name"], "icon": row["icon"], "rows": under.map(_tree_rows), "open": id == "computer" or id == "d"}


func _fill() -> void:
	if _address == null or not is_inside_tree():
		return
	if folder == "w:here" and not _os.files.is_folder(folder):   # the list came: now this computer has its own name
		folder = _os.files.network.places()[-1] if _os.files.network.places().size() == 1 else "net"
	if not _os.files.is_folder(folder) or (folder != "bin" and _os.files.inside(folder, "bin")):
		folder = "d"
	end_drag()
	_tree.call(&"set_rows", [_tree_rows("computer")])
	_tree.call(&"pick", folder)
	_address.text = _os.files.path(folder)
	_os.set_title(self, String(_os.files.get_node(folder)["name"]))
	_tools["Back"].disabled = _been.is_empty()
	_tools["Forward"].disabled = _ahead.is_empty()
	_tools["Up"].disabled = folder == "computer"
	_tools["Restore"].visible = folder == "bin"
	_tools["Empty"].visible = folder == "bin"
	_paper.set_meta(_os.FOLDER_META, folder)
	_head.visible = details()
	var ids: Array = _os.files.list(folder)
	if _sort == "size":
		ids.sort_custom(func(a: String, b: String) -> bool: return _os.files.megabytes(a) > _os.files.megabytes(b))
	elif _sort == "day":
		ids.sort_custom(func(a: String, b: String) -> bool: return _os.files.get_node(a)["day"] > _os.files.get_node(b)["day"])
	elif _sort == "kind":
		ids.sort_custom(func(a: String, b: String) -> bool: return cell(a, "kind") + cell(a, "name") < cell(b, "kind") + cell(b, "name"))
	picked = picked.filter(func(id: String) -> bool: return ids.has(id))
	var had: bool = _os.has_keys() is Item and is_ancestor_of(_os.has_keys())
	if _box != null:
		_scroll.remove_child(_box)
		_box.queue_free()
	_box = VBoxContainer.new() if details() else HFlowContainer.new()
	_box.name = "Files"
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.mouse_filter = Control.MOUSE_FILTER_PASS
	for gap: StringName in [&"separation", &"h_separation", &"v_separation"]:
		_box.add_theme_constant_override(gap, 0)
	_scroll.add_child(_box)
	for id: String in ids:
		var b := Item.new()
		b.page = self
		b.os = _os
		b.id = id
		b.row = _os.files.get_node(id)
		b.name = "File_" + id.replace(":", "_")
		b.custom_minimum_size = Vector2(0, _os.m("row")) if details() else Vector2(_os.m("cell_w") + 8.0, _os.m("cell_h") + 4.0)
		for part: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			b.add_theme_stylebox_override(part, StyleBoxEmpty.new())
		if _os.files.is_folder(id):
			b.set_meta(_os.FOLDER_META, id)
		b.gui_input.connect(_on_item.bind(b))
		_os.tip(b, String(b.row["name"]))
		_os.context(b, func(_at: Vector2) -> Array:
			if not picked.has(id):
				_pick([id])
			return _menu_item())
		_box.add_child(b)
	_empty.text = "The Recycle Bin is empty" if folder == "bin" else "This folder is empty"
	_empty.visible = ids.is_empty()
	_pick(picked)
	if had and _box.get_child_count() > 0:
		_os.focus(_button_of(picked[0]) if not picked.is_empty() else _box.get_child(0))


func _button_of(id: String) -> Item:
	for b: Item in _box.get_children():
		if b.id == id:
			return b
	return null


func _pick(ids: Array) -> void:
	picked = ids.duplicate()
	for b: Item in _box.get_children():
		b.lit = picked.has(b.id)
		b.queue_redraw()
	(_tools["Restore"] as Button).disabled = picked.is_empty()
	_os.write_status()


# ------------------------------------------------------------------ the mouse and the keys

func _on_item(event: InputEvent, b: Item) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		_pull(motion)
		return
	var press := event as InputEventMouseButton
	if press == null or press.button_index != MOUSE_BUTTON_LEFT:
		return
	if not press.pressed:
		var was := _drag
		end_drag()
		if bool(was.get("on", false)):
			_os.drop_files(picked, press.global_position)
		elif bool(was.get("late", false)):
			_pick([b.id])
		return
	if _os.twice("file_" + b.id, press.global_position):
		_pick([b.id])
		_open.call_deferred(b.id)
		return
	_drag = {"at": press.global_position, "on": false, "late": picked.size() > 1 and picked.has(b.id)}
	if press.ctrl_pressed:
		_pick(picked.filter(func(id: String) -> bool: return id != b.id) if picked.has(b.id) else picked + [b.id])
	elif press.shift_pressed and not picked.is_empty():
		var all: Array = _box.get_children().map(func(one: Item) -> String: return one.id)
		var ends := [all.find(picked[0]), all.find(b.id)]
		_pick([picked[0]] + all.slice(ends.min(), ends.max() + 1).filter(func(id: String) -> bool: return id != picked[0]))
	elif not picked.has(b.id):
		_pick([b.id])


func _pull(motion: InputEventMouseMotion) -> void:
	if _drag.is_empty():
		return
	if motion.button_mask & MOUSE_BUTTON_MASK_LEFT == 0:
		end_drag()
		return
	if not bool(_drag["on"]):
		if motion.global_position.distance_to(_drag["at"]) < PULL or picked.is_empty():
			return
		_drag["on"] = true
		_os.hide_tip()
		_ghost = _os.picture(String(_os.files.get_node(picked[0])["icon"]), 32)
		_ghost.name = "FileGhost"
		_ghost.modulate.a = 0.5
		_os.over.add_child(_ghost)
	_ghost.position = (motion.global_position - Vector2(16, 16)).floor()


func end_drag() -> void:
	_drag = {}
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null


func _exit_tree() -> void:
	end_drag()


func on_key(event: InputEventKey) -> bool:
	if not _os.has_keys() is Item:
		return false
	var on: Item = _os.has_keys()
	match event.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			_open(on.id)
		KEY_SPACE:
			_pick([on.id])
		KEY_BACKSPACE:
			_up()
		KEY_F2:
			_pick([on.id])
			_rename()
		KEY_DELETE:
			if picked.is_empty():
				_pick([on.id])
			_delete()
		_:
			return false
	return true


# ------------------------------------------------------------------ what it does

func _open(id: String) -> void:
	if _os.files.inside(id, "bin") and id != "bin":
		_os.message("info", "Recycle Bin", "Restore it first, then it opens.")
	elif _os.files.is_folder(id):
		go(id)
	else:
		_os.open_file(id)


func _say(why: String) -> void:
	if why != "":
		_os.message("error", "FileFinder", why)


func _new(kind: String) -> void:
	var made: Array = _os.files.make(kind, _os.files.free_name("New Folder" if kind == "folder" else "New Note", folder), folder)
	_say(made[1])
	if made[1] == "":
		_pick([made[0]])
		_rename()


## Is this on the Network drive?
func _far() -> bool:
	return folder == "net" or folder.begins_with("w:")


func _rename() -> void:
	if picked.size() != 1:
		return
	var id := String(picked[0])
	if not _os.files.nodes.has(id) or _os.files.inside(id, "bin"):
		_say("This item cannot be renamed.")
		return
	_os.ask_name(self, "Rename", String(_os.files.get_node(id)["name"]), func(text: String) -> String: return _os.files.rename(id, text))


func _delete() -> void:
	if picked.is_empty():
		return
	var ids := picked.duplicate()
	if _far():
		if ids.size() > 1 or not bool(_os.files.get_node(ids[0]).get("del", false)):
			_say("Delete one file at a time here." if ids.size() > 1 else "This file is not yours to delete.")
			return
		_os.message("ask", "Delete", "Delete '%s' for everybody? It does not go to the Recycle Bin." % _os.files.get_node(ids[0])["name"],
			[["No", Callable()], ["Yes", func() -> void: _os.files.network.delete(ids[0])]])
		return
	if ids.any(func(id: String) -> bool: return not _os.files.nodes.has(id)):
		_say("This item cannot be deleted.")
		return
	var what := "'%s'" % _os.files.get_node(ids[0])["name"] if ids.size() == 1 else "these %d items" % ids.size()
	if folder == "bin":
		_os.message("ask", "Recycle Bin", "Delete %s for good? It cannot come back." % what, [["No", Callable()], ["Yes", func() -> void:
			for id: String in ids:
				_os.files.wipe(id)]])
		return
	_os.message("ask", "Delete", "Send %s to the Recycle Bin?" % what, [["Yes", func() -> void:
		for id: String in ids:
			_os.files.remove(id)], ["No", Callable()]])


func _restore() -> void:
	for id: String in picked.duplicate():
		_say(_os.files.restore(id))


func _restore_all() -> void:
	for id: String in _os.files.list("bin"):
		_say(_os.files.restore(id))


func _ask_empty() -> void:
	_os.ask_empty_bin()


func _clip(cut: bool) -> void:
	if not picked.is_empty():
		_os.files.clip = {"ids": picked.duplicate(), "cut": cut}


func _paste() -> void:
	_say(_os.files.paste(folder))


func _about() -> void:
	if not picked.is_empty():
		_os.about_file(String(picked[0]))


func _changes() -> bool:
	return not _os.files.SEALED.has(folder) and not _far()


func _takes() -> bool:
	return _changes() or _os.files.network.takes(folder)


## Straight into a folder on the network, for one note of one's own.
func _send_rows(id: String) -> Array:
	return _os.files.network.places().filter(_os.files.network.takes).map(func(to: String) -> Dictionary:
		var row: Dictionary = _os.files.get_node(to)
		return {"id": "send_" + to.substr(2), "text": row["name"], "icon": row["icon"], "do": func() -> void: _say(_os.files.copy(id, to))})


# ------------------------------------------------------------------ menus

func _new_rows() -> Array:
	return [{"id": "new_folder", "text": "Folder", "icon": "folder", "do": _new.bind("folder"), "enabled": _changes()},
		{"id": "new_note", "text": "Note", "icon": "note", "do": _new.bind("note"), "enabled": _changes()}]


func _edit_rows() -> Array:
	var some := not picked.is_empty()
	return [_os.word("cut", _clip.bind(true), {"enabled": some and _changes()}), _os.word("copy", _clip.bind(false), {"enabled": some and folder != "bin" and folder != "net"}),
		_os.word("paste", _paste, {"enabled": _takes() and not _os.files.clip.is_empty()})]


func _menu_empty() -> Array:
	if folder == "bin":
		return [{"id": "restore_all", "text": "Restore All", "do": _restore_all, "enabled": not _os.files.list("bin").is_empty()},
			_os.word("empty_bin", _ask_empty, {"enabled": not _os.files.list("bin").is_empty()})]
	return [_os.word("large_icons", _set_details.bind(false), {"radio": not details()}), _os.word("details", _set_details.bind(true), {"radio": details()}),
		{"sep": true}, _os.word("paste", _paste, {"enabled": _takes() and not _os.files.clip.is_empty()}), {"sep": true},
		{"id": "new", "text": "New", "sub": _new_rows()}]


func _menu_item() -> Array:
	var one := picked.size() == 1
	var id := String(picked[0])
	if folder == "bin":
		return [_os.word("restore", _restore, {"bold": true}), _os.word("delete", _delete), {"sep": true}, _os.word("properties", _about, {"enabled": one})]
	var own: bool = _os.files.nodes.has(id)
	var sends: Array = _send_rows(id) if own and one and _os.files.nodes[id]["kind"] == "note" else []
	var out: Array = [_os.word("context_open", _open.bind(id), {"bold": true, "enabled": one}), {"sep": true},
		{"id": "send_desktop", "text": "Shortcut on the Desktop", "enabled": one and id.begins_with("p:"), "do": func() -> void: _say(_os.files.copy(id, "desktop"))}]
	if not sends.is_empty():
		out.append(_os.word("send_to", Callable(), {"sub": sends}))
	return out + [{"sep": true}] + _edit_rows().slice(0, 2) + [{"sep": true},
		_os.word("delete", _delete, {"enabled": own or bool(_os.files.get_node(id).get("del", false))}),
		_os.word("rename", _rename, {"enabled": own and one, "keys": "F2"}), {"sep": true}, _os.word("properties", _about, {"enabled": one})]


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
			return [{"id": "new_rows", "text": "New", "sub": _new_rows()}, {"sep": true},
				_os.word("rename", _rename, {"enabled": picked.size() == 1 and _changes()}), _os.word("delete", _delete, {"enabled": not picked.is_empty()}),
				_os.word("properties", _about, {"enabled": picked.size() == 1}), {"sep": true},
				_os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]},
		{"title": "Edit", "items": func() -> Array:
			return _edit_rows() + [{"sep": true}, _os.word("select_all", func() -> void: _pick(_os.files.list(folder)))]},
		{"title": "View", "items": func() -> Array:
			var sorts: Array = COLUMNS.map(func(col: Array) -> Dictionary:
				return {"id": "sort_" + col[0], "text": col[1], "radio": _sort == col[0], "do": _sort_by.bind(col[0])})
			return [_os.word("large_icons", _set_details.bind(false), {"radio": not details()}), _os.word("details", _set_details.bind(true), {"radio": details()}),
				{"sep": true}, _os.word("sort_by", Callable(), {"sub": sorts}), _os.word("refresh", _fill)]},
		{"title": "Go", "items": func() -> Array:
			return [_os.word("back", _back, {"enabled": not _been.is_empty()}), _os.word("forward", _forward, {"enabled": not _ahead.is_empty()}),
				_os.word("up", _up, {"enabled": folder != "computer", "keys": ""}), {"sep": true}] + ["computer", "d", "received", "desktop", "net", "bin"].filter(
				func(id: String) -> bool: return id != "net" or not _os.files.network.places().is_empty()).map(
				func(id: String) -> Dictionary: return {"id": "go_" + id, "text": String(_os.files.FIXED[id][0]), "icon": String(_os.files.get_node(id)["icon"]), "do": go.bind(id)})}]


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
