extends VBoxContainer
## HOOD 2000: HOOD Browser. An address goes to the server (modules/webnet.gd), which sends the page as data; web_blocks.gd
## draws it. Favourites and History are this player's own files. MIT License, Copyright (c) 2026 Rekington.
## Docs: docs/hoodnet_web.md.

const HOME := "start.bkh"
const LINKS := [["Herald", "herald.bkh"], ["Bank", "bank.bkh"], ["Market", "market.bkh"], ["Property", "homes.bkh"], ["Account", "account.bkh"]]
const HISTORY_MOST := 40
const ASK_GAP := 0.3           # seconds between two pages, the server refuses faster ones
const AFTER_ACT := 0.9         # a message of the phone's own has its answer by then
const AFTER_ANSWER := 0.35

var _os
var _drawer                    # web_blocks.gd
var _addr := ""                # the page that shows
var _title := ""
var _blocks: Array = []
var _private := false          # a hidden page: never kept, never named, never copied
var _more := ""                # the links of state kst that show
var _links: HBoxContainer
var _back: Array = []
var _ahead: Array = []
var _want := ""                # asked for, "" when nothing is on its way
var _how := ""                 # "back", "ahead", "same" or "": what it does to the two lists
var _token := 0
var _sent := false
var _asked_at := -10.0
var _due := 0.0
var _got := {}
var _reload_in := -1.0
var _now := 0.0
var _side := ""                # "", "favourites" or "history"
var _seen := {}
var _find := ""
var _find_at := -1
var _bar: LineEdit
var _progress: ProgressBar
var _scroll: ScrollContainer
var _panel: VBoxContainer
var _panel_box: PanelContainer
var _tools := {}
var _look := ""                # F2.8 wave 2: the look the server named for the page that shows (site_looks.gd), "" as before
var _banner := {}              # {line, foot} of that look when the server says them, {} for the look's own
var _looked := false           # a page with a look was seen: the status bar says more while a page comes


func setup(os, _id: String, args: Dictionary) -> void:
	_os = os
	_drawer = (load((get_script() as Script).resource_path.get_base_dir().path_join("web_blocks.gd")) as GDScript).new(os, self)
	for row: Dictionary in os.store.read_list("history"):
		_seen[str(row.get("addr", ""))] = true
	add_theme_constant_override(&"separation", 4)
	var top := HBoxContainer.new()
	top.add_child(os.label("Address:", 15, os.TEXT))
	_bar = os.field("", go, 200)
	_bar.name = "Address"
	_bar.max_length = 100
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_bar)
	var enter: Button = os.button("Go", func() -> void: go(_bar.text), Vector2(44, 28))
	enter.name = "GoTo"
	enter.custom_minimum_size.y = os.m("field")
	top.add_child(enter)
	add_child(top)
	var links := HBoxContainer.new()
	links.add_theme_constant_override(&"separation", 2)
	for row: Array in LINKS:
		links.add_child(os.tool_button("", row[0], go.bind(row[1])))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	links.add_child(gap)
	_links = links
	_progress = os.progress(Vector2(120, 16))
	_progress.max_value = 1.0
	_progress.visible = false
	links.add_child(_progress)
	add_child(links)
	var both := HBoxContainer.new()
	both.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(both)
	_panel_box = _sheet(os.CONTENT)
	_panel_box.name = "Side"
	_panel_box.custom_minimum_size.x = 200
	_panel_box.visible = false
	_panel = VBoxContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel_box.get_child(0).add_child(_panel)
	both.add_child(_panel_box)
	var sheet := _sheet(os.PAGE)
	sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll = sheet.get_child(0)
	_scroll.name = "PageScroll"
	both.add_child(sheet)
	var first := _clean(str(args.get("addr", "")))
	_load(first if first != "" else HOME, "")
	if not on_line():
		(func() -> void:
			if is_inside_tree() and _os.live and not on_line() and _os.model.of("online").is_empty():
				_os.open_program("online", {"for": true})).call_deferred()


func _sheet(face: Color) -> PanelContainer:
	var p := PanelContainer.new()
	var box: StyleBox = _os.field_box(face).duplicate()
	box.content_margin_left = 8
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	p.add_theme_stylebox_override(&"panel", box)
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	p.add_child(s)
	return p


func fill_toolbar(box: HBoxContainer) -> void:
	for row: Array in [["Back", back], ["Forward", forward], ["Refresh", reload], ["Home", go.bind(HOME)], ["Search", go.bind("find.bkh")],
			["Favourites", _open_side.bind("favourites")], ["History", _open_side.bind("history")]]:
		var b: Button = _os.tool_button("", row[0], row[1])
		b.name = row[0]
		_tools[row[0]] = b
		box.add_child(b)
	_paint()


func open_args(args: Dictionary) -> void:
	go(str(args.get("addr", HOME)))


func line() -> Dictionary:
	return _os.state["line"] if _os.state.get("line") is Dictionary else {}


func on_line() -> bool:
	return bool(line().get("on", false))


func refresh(_state: Dictionary) -> void:
	if _want != "" and not on_line():
		_offline()
	var mine: Variant = _os.state.get("kst")
	var more: Array = mine["links"] if mine is Dictionary and mine.get("links") is Array else []
	if str(more) != _more:
		_more = str(more)
		for old: Node in _links.get_children().filter(func(n: Node) -> bool: return n.has_meta(&"kst")):
			_links.remove_child(old)
			old.queue_free()
		for row: Array in more:
			var b: Button = _os.tool_button("", str(row[0]), go.bind(str(row[1])))
			b.name = "Kst" + str(row[0])
			b.set_meta(&"kst", true)
			_links.add_child(b)
			_links.move_child(b, LINKS.size())
	_paint()


func status_text() -> String:
	if not on_line():
		return "Not signed on"
	if _looked and _want != "":
		var host := _want.get_slice("/", 0)
		return "Waiting for reply..." if _sent else ("Contacting %s..." % host if host.ends_with(".bkh") else "Contacting the site...")
	return "Opening page..." if _want != "" else ("Done" if _private else _title if _title != "" else "Done")


# ------------------------------------------------------------------ going somewhere

static func _clean(text: String) -> String:
	return text.strip_edges().to_lower().trim_prefix("http:").lstrip("/").left(100)


func seen(addr: String) -> bool:
	return _seen.has(addr)


func go(text: String) -> void:
	var to := _clean(text)
	if to == "@online":
		_os.open_program("online", {"for": true})
	elif to != "":
		_load(to, "same" if to == _addr else "")


func back() -> void:
	if not _back.is_empty():
		_load(String(_back.back()), "back")


func forward() -> void:
	if not _ahead.is_empty():
		_load(String(_ahead.back()), "ahead")


func reload() -> void:
	if _addr != "":
		_load(_addr, "same")
	elif _want == "":
		_load(HOME, "")


## The page is asked for in _process: at once, or when the line is there.
func _load(to: String, how: String) -> void:
	_want = to
	_how = how
	_got = {}
	_sent = false
	_token += 1
	_bar.text = to
	if not on_line():
		_offline()
	_paint()


## What was open stays to read.
func _offline() -> void:
	_sent = false
	_got = {}
	if _addr == "" and _blocks.is_empty():
		_show([{"b": "head", "text": "You are not signed on"}, {"b": "text", "text": "HOOD Browser needs HOOD.Net Online to open a page."},
			{"b": "row", "text": "Sign on to HOOD.Net", "go": "@online"}])


func _process(delta: float) -> void:
	_now += delta
	if _reload_in >= 0.0:
		_reload_in -= delta
		if _reload_in < 0.0 and _want == "":
			reload()
	if _want == "" or not on_line():
		_progress.visible = false
		return
	if not _sent and _now - _asked_at > ASK_GAP and _os.ask_for(self, "web", {"addr": _want, "win": str(_token)}):
		_sent = true
		_asked_at = _now
		if _looked:
			_paint()   # the status bar: waiting for the reply
		_due = _now + (0.0 if _os.instant else (1.0 if line().get("via") == "modem" else 0.2))
	_progress.visible = true
	_progress.value = clampf((_now - _asked_at) / maxf(_due - _asked_at, 0.1), 0.0, 1.0) if _sent else 0.0
	if not _got.is_empty() and _now >= _due:
		_open(_got)


func data_seen(d: Dictionary) -> void:
	if str(d.get("kind", "")) != "web" or str(d.get("win", "")) != str(_token) or not _sent:
		return
	_got = d
	if line().get("via") == "modem" and not _os.instant and d.get("blocks") is Array:
		_due += (2.0 if bool(d.get("private", false)) else 0.0) + minf((d["blocks"] as Array).size() * 0.02, 1.0)


## The answer to an ask of this window.
func answered(ok: bool, op: String) -> void:
	if op == "web":
		if not ok:
			_sent = false   # too soon, or the line went: once more
	elif ok and (op.begins_with("web_") or op == "net_handle"):
		_reload_in = AFTER_ANSWER


## A message of the phone's own was answered (os_shell.gd).
func paid() -> void:
	_reload_in = AFTER_ANSWER


func _open(d: Dictionary) -> void:
	var at := _scroll.scroll_vertical if _how == "same" else 0
	var was := _addr
	match _how:
		"back":
			_back.pop_back()
			_ahead.append(was)
		"ahead":
			_ahead.pop_back()
			_back.append(was)
		"":
			if was != "":
				_back.append(was)
			_ahead.clear()
	_addr = str(d.get("addr", _want))
	_want = ""
	_got = {}
	_title = str(d.get("title", ""))
	_bar.text = _addr
	_private = bool(d.get("private", false))
	_look = str(d["site"]) if d.get("site") is String else ""
	_banner = d["banner"] if d.get("banner") is Dictionary else {}
	_looked = _looked or _look != ""
	_os.window_of(self).private = _private
	if _private:
		_seen[_addr] = true
	elif bool(d.get("ok", false)):
		_remember()
	_show(d["blocks"] if d.get("blocks") is Array else [])
	(func() -> void: _scroll.scroll_vertical = at).call_deferred()
	_os.set_title(self, _title if not _private else "")
	_paint()


func _show(blocks: Array) -> void:
	_blocks = blocks
	_find_at = -1
	var keys: Control = _os.has_keys()
	var had_keys := keys != null and _scroll.is_ancestor_of(keys)
	for child: Node in _scroll.get_children():
		_scroll.remove_child(child)
		child.queue_free()
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.add_theme_constant_override(&"margin_right", 10)
	room.add_child(_drawer.build(blocks) if _look == "" else _drawer.build_site(_look, _addr, _title, blocks, _banner))
	_scroll.add_child(room)
	_paper()
	if had_keys:
		_os.focus(_bar)


## F2.8 wave 2: the sheet behind a page in a look has the look's colour; once there was one it goes back to the page's own.
func _paper() -> void:
	var sheet := _scroll.get_parent() as PanelContainer
	if _look == "" and not sheet.has_meta(&"looked"):
		return
	var box: StyleBox = _os.field_box(_drawer.page_colour(_look) if _look != "" else _os.PAGE).duplicate()
	box.content_margin_left = 8
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	sheet.add_theme_stylebox_override(&"panel", box)
	sheet.set_meta(&"looked", true)


func _remember() -> void:
	_seen[_addr] = true
	var rows: Array = _os.store.read_list("history").filter(func(row: Dictionary) -> bool: return str(row.get("addr", "")) != _addr)
	rows.push_front({"title": _title, "addr": _addr, "day": GameState.day})
	_os.store.keep_list("history", rows.slice(0, HISTORY_MOST))
	if _side == "history":
		_fill_side()


# ------------------------------------------------------------------ a button on a page

func press(act: Dictionary, values: Dictionary, from: Control) -> void:
	if str(act.get("find", "")) != "":
		var typed := str(values.get("find", "")).replace("/", " ").strip_edges()
		if typed != "":
			go(str(act["find"]) + typed)
	elif str(act.get("ask", "")) != "":
		_os.dialog(self, {"title": _title, "kind": "ask", "text": str(act["ask"]),
			"buttons": [["Yes", _do.bind(act, values, from)], ["No", Callable()]]})
	else:
		_do(act, values, from)


func _do(act: Dictionary, values: Dictionary, from: Variant) -> void:
	var data: Dictionary = (act["data"] as Dictionary).merged(values, true) if act.get("data") is Dictionary else values
	if str(act.get("channel", "")) != "":
		_os.pay(str(act["channel"]), data)
		_reload_in = AFTER_ACT
	elif str(act.get("op", "")) != "":
		_os.ask_for(from if is_instance_valid(from) else self, str(act["op"]), data, true)


# ------------------------------------------------------------------ the panel at the left

func _open_side(which: String) -> void:
	_side = "" if _side == which else which
	_panel_box.visible = _side != ""
	_fill_side()


func _fill_side() -> void:
	for child: Node in _panel.get_children():
		_panel.remove_child(child)
		child.queue_free()
	if _side == "":
		return
	_panel.add_child(_os.bold("Favourites" if _side == "favourites" else "History", 16, _os.TEXT))
	var rows: Array = _os.store.read_list(_side)
	if rows.is_empty():
		_panel.add_child(_os.label("Nothing here yet", 14, _os.TEXT_OFF))
	for i: int in rows.size():
		var one := HBoxContainer.new()
		one.add_child(_drawer.link(str(rows[i].get("title", "")), str(rows[i].get("addr", "")), 15))
		if _side == "favourites":
			var off: Button = _os.tool_button("", "x", _forget.bind(i), "Take off")
			off.name = "Off"
			one.add_child(off)
		_panel.add_child(one)


func _forget(i: int) -> void:
	var rows: Array = _os.store.read_list("favourites").duplicate()
	if i < rows.size():
		rows.remove_at(i)
		_os.store.keep_list("favourites", rows)
	_fill_side.call_deferred()


func add_favourite() -> void:
	if _addr == "" or _private:
		return
	_os.ask_name(self, "Add to Favourites", _title.left(24), func(text: String) -> String:
		if text == "":
			return "It needs a name"
		var rows: Array = _os.store.read_list("favourites").filter(func(row: Dictionary) -> bool: return str(row.get("addr", "")) != _addr)
		_os.store.keep_list("favourites", (rows + [{"title": text, "addr": _addr}]).slice(-60))
		if _side == "favourites":
			_fill_side()
		return "")


# ------------------------------------------------------------------ menus and keys

func _paint() -> void:
	if _tools.is_empty():
		return
	_tools["Back"].disabled = _back.is_empty()
	_tools["Forward"].disabled = _ahead.is_empty()
	_os.write_status()


## The controls of the page with words on them: lines and links.
func _lines() -> Array:
	return _scroll.find_children("*", "Control", true, false).filter(func(n: Node) -> bool:
		return n is Label or (n is Button and String(n.name).contains("Link")))


func _text() -> String:
	return "\n".join(PackedStringArray(_lines().map(func(n: Node) -> String: return str(n.get(&"text")))))


func _save_as() -> void:
	var made: Array = _os.files.make("note", _os.files.free_name(_title if _title != "" else "Page", "d"), "d", {"text": _text().left(4000)})
	_os.note(made[1] == "", "Saved in My Documents" if made[1] == "" else made[1])


## The box stays shut after a hit; Ctrl+F and Enter go to the next one.
func _find_on() -> void:
	_os.ask_name(self, "Find on this page", _find, func(text: String) -> String:
		if text == "":
			return "Type a word"
		var hits := _lines().filter(func(n: Node) -> bool: return str(n.get(&"text")).to_lower().contains(text.to_lower()))
		if hits.is_empty():
			return "Not on this page"
		_find_at = (_find_at + 1) % hits.size() if text == _find else 0
		_find = text
		_scroll.ensure_control_visible(hits[_find_at])
		_os.note(true, "Found %d of %d" % [_find_at + 1, hits.size()])
		return "", false, false)


func _set_zoom(to: float) -> void:
	_drawer.zoom = to
	_show(_blocks)


func on_key(event: InputEventKey) -> bool:
	if event.keycode == KEY_F6 or (event.ctrl_pressed and event.keycode == KEY_L):
		_os.focus(_bar)
		_bar.select_all()
		return true
	return false


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
			return [_os.word("save_as", _save_as, {"enabled": not _private}),
				_os.word("print", func() -> void: _os.print_text(self, _title, _text()), {"enabled": _os.can_print() and not _private and _addr != ""}), {"sep": true}, _os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]},
		{"title": "Edit", "items": func() -> Array:
			return [{"id": "copy_page", "text": "Copy the Page", "do": func() -> void: _os.clip_put(_text(), self), "enabled": not _private}, _os.word("find", _find_on)]},
		{"title": "View", "items": func() -> Array:
			var sizes: Array = [100, 125, 150].map(func(n: int) -> Dictionary:
				return {"id": "zoom_%d" % n, "text": "%d%%" % n, "radio": is_equal_approx(_drawer.zoom, n / 100.0), "do": _set_zoom.bind(n / 100.0)})
			var flip := func() -> void:
				_drawer.plain = not _drawer.plain
				_show(_blocks)
			return [_os.word("zoom", Callable(), {"sub": sizes}), _os.word("text_only", flip, {"check": _drawer.plain}), {"sep": true}, _os.word("refresh", reload)]},
		{"title": "Go", "items": func() -> Array:
			return [_os.word("back", back, {"enabled": not _back.is_empty()}), _os.word("forward", forward, {"enabled": not _ahead.is_empty()}),
				_os.word("home", go.bind(HOME))]},
		{"title": "Favourites", "items": func() -> Array:
			var rows: Array = _os.store.read_list("favourites").slice(0, 12).map(func(row: Dictionary) -> Dictionary:
				return {"id": "fav_" + str(row.get("addr", "")), "text": str(row.get("title", "")), "do": go.bind(str(row.get("addr", "")))})
			var show := func() -> void:
				if _side != "favourites":
					_open_side("favourites")
			return [_os.word("add_favourite", add_favourite, {"enabled": _addr != "" and not _private}), _os.word("organise", show)] \
				+ ([{"sep": true}] + rows if not rows.is_empty() else [])},
		{"title": "Help", "items": func() -> Array:
			return [{"id": "web_help", "text": "Help Pages", "do": go.bind("help.bkh")}]}]
