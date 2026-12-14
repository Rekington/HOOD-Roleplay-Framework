extends Node
## Searching and robbing, client side (RELEASE.md R5, feature `robbery`; server: hood_rp_server modules/robbery.gd;
## docs/robbery.md). Shows and asks only: the server checks every request and the robber never gets the victim's
## inventory, only the list for the open session.
##
## - Z radial (views/interact.gd), aimed at a player: SEARCH (rob_begin {target, mode: "search"}) and ROB
##   (rob_begin {target, mode: "rob"}). While the feature is off they stay the menu's greyed "coming soon" rows,
##   except SEARCH while `downed` is on (J73): aimed at someone who is down, the server makes the search a loot
##   (mode "loot" in rob_view: TAKE rows like ROB, after a few seconds of going through the pockets).
## - "Search request" window (hood_rp_search_ask): someone asks to search you (search_ask {ask, face, seconds}).
##   LET THEM or NO (search_answer {ask, yes}); closing it or letting it run out is a no.
## - "Pockets" window (hood_rp_rob): what the server sends (rob_view {session, mode, face, rows, takes_left,
##   cash_left, seconds_left}). ROB: a TAKE on every row that may be taken (rob_take {session, slot, id}); rows that
##   can't be taken say why. SEARCH: the list only. DONE or closing the window ends it (rob_end {session});
##   rob_closed {session, why} closes it from the server's side.
##
## Game and loader pieces used: hood.ui.window / open / close / text / title / rule / button / toast (loader
## api/ui.gd); UIManager.find_window (autoload/ui_manager.gd).

const FEATURE := "robbery"
const LOOT_FEATURE := "downed"   # SEARCH on someone who is down (server robbery.gd, mode "loot")
const ASK_WINDOW := &"hood_rp_search_ask"
const ROB_WINDOW := &"hood_rp_rob"

var hood
var net: Node
var _ask := {}                 # the open search request {ask, face, seconds}
var _ask_box: VBoxContainer
var _view := {}                # the open session's rob_view
var _rob_box: VBoxContainer
var _closing := false          # the server closed the session: closing the window sends nothing


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	hood.ui.window(ASK_WINDOW, "Search request", _build_ask, {"width": 420, "on_open": _on_ask_open,
		"on_close": _on_ask_close})
	hood.ui.window(ROB_WINDOW, "Pockets", _build_rob, {"width": 520, "on_open": _on_rob_open,
		"on_close": _on_rob_close})
	net.on("search_ask", _on_search_ask)
	net.on("rob_view", _on_rob_view)
	net.on("rob_closed", _on_rob_closed)
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features":
			_register_menu())
	net.active_changed.connect(func(on: bool) -> void:
		_register_menu()
		if not on:
			_ask = {}
			_view = {}
			_closing = true
			hood.ui.close(ASK_WINDOW)
			hood.ui.close(ROB_WINDOW)
			_closing = false)
	_register_menu.call_deferred()   # views/interact.gd loads after this file


func _register_menu() -> void:
	var menu = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu == null or not menu.has_method(&"add"):
		return
	if not net.feature_on(FEATURE):   # off on this server (or not known yet): the menu's greyed "coming soon"
		if net.feature_on(LOOT_FEATURE):   # SEARCH still goes through a downed player's pockets
			menu.add("search", {"label": "SEARCH", "who": "player", "order": 60,
				"run": func(peer: int) -> void: _begin(peer, "search")})
		else:
			menu.add("search", {"label": "SEARCH", "who": "player", "order": 60, "soon": true})
		menu.add("rob", {"label": "ROB", "who": "player", "order": 70, "soon": true})
		return
	menu.add("search", {"label": "SEARCH", "who": "player", "order": 60, "feature": FEATURE,
		"run": func(peer: int) -> void: _begin(peer, "search")})
	menu.add("rob", {"label": "ROB", "who": "player", "order": 70, "feature": FEATURE,
		"run": func(peer: int) -> void: _begin(peer, "rob")})


func _begin(peer: int, mode: String) -> void:
	if net.request("rob_begin", {"target": peer, "mode": mode}):
		hood.log_info("rob_begin sent: %s on peer %d" % [mode, peer], "hood_rp")


# ------------------------------------------------------------------ being asked to be searched

func _on_search_ask(data: Variant) -> void:
	if not data is Dictionary or int(data.get("ask", 0)) <= 0:
		return
	_ask = (data as Dictionary).duplicate()
	var ask := int(_ask["ask"])
	var w = UIManager.find_window(ASK_WINDOW)
	if w != null and w.is_open:
		_on_ask_open(w)
	else:
		hood.ui.open(ASK_WINDOW)
	get_tree().create_timer(float(_ask.get("seconds", 15.0))).timeout.connect(func() -> void:
		if int(_ask.get("ask", 0)) == ask:
			_ask = {}
			hood.ui.close(ASK_WINDOW))


func _build_ask(box: VBoxContainer, _w: Node) -> void:
	_ask_box = box


func _on_ask_open(_w: Node) -> void:
	if not is_instance_valid(_ask_box):
		return
	_clear(_ask_box)
	if _ask.is_empty():
		_ask_box.add_child(hood.ui.text("Nobody is asking.", true))
		return
	var face := String(_ask.get("face", "Someone"))
	var line: Label = hood.ui.text(hood.t("%s wants to search your pockets.") % face)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ask_box.add_child(line)
	_ask_box.add_child(hood.ui.text("They only look: nothing is taken.", true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.add_child(hood.ui.button("LET THEM", _answer.bind(true)))
	row.add_child(hood.ui.button("NO", _answer.bind(false)))
	_ask_box.add_child(row)


func _on_ask_close(_w: Node) -> void:
	if not _ask.is_empty():
		_answer(false)   # closed with BACK or Esc: a no


func _answer(yes: bool) -> void:
	if _ask.is_empty():
		return
	var ask := int(_ask["ask"])
	_ask = {}
	net.request("search_answer", {"ask": ask, "yes": yes})
	hood.log_info("search_answer sent: %s" % ("yes" if yes else "no"), "hood_rp")
	hood.ui.close(ASK_WINDOW)


# ------------------------------------------------------------------ the pockets window

func _on_rob_view(data: Variant) -> void:
	if not data is Dictionary or int(data.get("session", 0)) <= 0:
		return
	_view = (data as Dictionary).duplicate(true)
	var w = UIManager.find_window(ROB_WINDOW)
	if w != null and w.is_open:
		_refresh()
	else:
		hood.ui.open(ROB_WINDOW)


func _on_rob_closed(data: Variant) -> void:
	if not data is Dictionary or _view.is_empty() or int(data.get("session", 0)) != int(_view.get("session", 0)):
		return
	var why := String(data.get("why", ""))
	_view = {}
	_closing = true
	hood.ui.close(ROB_WINDOW)
	_closing = false
	if why != "" and why != "you stopped":
		hood.ui.toast(hood.t("It's over: %s.") % why, 0)


func _build_rob(box: VBoxContainer, _w: Node) -> void:
	_rob_box = box


func _on_rob_open(_w: Node) -> void:
	_refresh()


func _on_rob_close(_w: Node) -> void:
	if _closing or _view.is_empty():
		return
	var session := int(_view.get("session", 0))
	_view = {}
	net.request("rob_end", {"session": session})


func _refresh() -> void:
	if not is_instance_valid(_rob_box):
		return
	_clear(_rob_box)
	if _view.is_empty():
		_rob_box.add_child(hood.ui.text("Nothing open.", true))
		return
	var rob := String(_view.get("mode", "")) != "search"   # rob and loot both take
	var session := int(_view.get("session", 0))
	var face := String(_view.get("face", "Someone"))
	_rob_box.add_child(hood.ui.title(hood.t("%s's pockets") % face))
	if rob:
		_rob_box.add_child(hood.ui.text(hood.t("Takes left: %d. Cash you can still take: $%d.") % [
			int(_view.get("takes_left", 0)), int(_view.get("cash_left", 0))], true))
	else:
		_rob_box.add_child(hood.ui.text("A search: you only look.", true))
	_rob_box.add_child(hood.ui.rule())
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rows: Array = _view.get("rows", [])
	if rows.is_empty():
		list.add_child(hood.ui.text("Empty pockets.", true))
	for r: Variant in rows:
		if not r is Dictionary:
			continue
		var row: Dictionary = r
		var count := int(row.get("count", 0))
		var text := String(row.get("name", row.get("id", "?")))
		if GameState.is_cash(StringName(String(row.get("id", "")))) and count >= 0:
			text = "%s $%d" % [text, count]
		elif count > 1:
			text = "%s x%d" % [text, count]
		var why := String(row.get("why", ""))
		if not rob or (why == "" and not bool(row.get("takeable", false))):
			list.add_child(_line(text, ""))
			continue
		if why != "":
			list.add_child(_line("%s  (%s)" % [text, why], ""))
			continue
		var slot := int(row.get("slot", -1))
		var id := String(row.get("id", ""))
		list.add_child(_line(text, "TAKE", func() -> void:
			net.request("rob_take", {"session": session, "slot": slot, "id": id})))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(list)
	_rob_box.add_child(scroll)
	_rob_box.add_child(hood.ui.rule())
	_rob_box.add_child(hood.ui.button("DONE", func() -> void: hood.ui.close(ROB_WINDOW)))


func _line(text: String, button: String, on_press: Callable = Callable()) -> Control:
	var line := HBoxContainer.new()
	var label: Label = hood.ui.text(text)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_child(label)
	if button != "":
		line.add_child(hood.ui.button(button, on_press))
	return line


func _clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
