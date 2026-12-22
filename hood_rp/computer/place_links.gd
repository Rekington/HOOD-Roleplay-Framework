extends VBoxContainer
## HOOD 2000: Place Links: private links from this place to others, box to box. Both sides say yes; the one that asked sets the
## link up and pays, once. Only who decides here has it. The server keeps everything and says whether a link works
## (hood_rp_server modules/net_link.gd). MIT License, Copyright (c) 2026 Rekington. Docs: docs/home_network.md.

const DOING := {"link_ask": "Asking", "link_yes": "Saying yes", "link_open": "Setting the link up", "link_end": "Ending the link"}
const RACK := {"run": "Running", "power": "No power", "full": "Tray full", "day": "Done for today", "off": "Off"}
const TOOLS := ["Link", "Accept", "Refuse", "Set Up", "Come In As", "Racks", "End", "New Code"]

var _os
var _got := {}
var _code: Label
var _table
var _racks
var _rack_of := ""             # the link whose racks are shown, "" for none
var _about: Label
var _work: HBoxContainer
var _doing: Label
var _bar: ProgressBar
var _halt: Button
var _tools := {}
var _end := 0                  # when the work is done, in ticks
var _long := 1.0


func setup(os, _id: String) -> void:
	_os = os
	add_theme_constant_override(&"separation", 6)
	_code = os.label("", 16, os.TEXT)
	_code.name = "Code"
	_code.clip_text = true
	_code.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_code)
	_table = os.table([{"title": "Place", "wide": 1.2}, {"title": "State", "wide": 1.6}, {"title": "They come in as", "wide": 0.9}], true, "Asking")
	_table.picked.connect(func(_i: int) -> void:
		_rack_of = ""
		_paint())
	add_child(_table)
	_racks = os.table([{"title": "Rack", "wide": 0.6}, {"title": "What", "wide": 1.2}, {"title": "State", "wide": 1.0}, {"title": "In the tray", "wide": 1.0, "right": true}], false, "Nothing you may see there")
	_racks.name = "Racks"
	add_child(_racks)
	_about = os.label("", 15, os.TEXT)
	_about.name = "About"
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.custom_minimum_size = Vector2(200, os.fs(15) * 4.2)
	add_child(_about)
	_work = HBoxContainer.new()
	_work.name = "Work"
	_work.add_theme_constant_override(&"separation", 8)
	_doing = os.label("", 15, os.TEXT)
	_work.add_child(_doing)
	_bar = os.progress(Vector2(160, 20))
	_bar.max_value = 100.0
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_work.add_child(_bar)
	_halt = os.button("Stop", func() -> void: _os.ask_for(_halt, "link_halt", {}, true), Vector2(90, 30))
	_halt.name = "Halt"
	_work.add_child(_halt)
	add_child(_work)
	_paint()
	os.ask.call_deferred("link_view")


func fill_toolbar(box: HBoxContainer) -> void:
	var work := {"Link": _link, "Accept": _answer.bind(true), "Refuse": _answer.bind(false), "Set Up": _set_up, "Come In As": _come_in, "Racks": _show_racks, "End": _finish, "New Code": _new_code}
	for text: String in TOOLS:
		var b: Button = _os.tool_button("", text, work[text])
		b.name = text.replace(" ", "")
		_tools[b.name] = b
		box.add_child(b)
	_paint()


func refresh(_state: Dictionary) -> void:
	pass


func _rows() -> Array:
	return (_got["rows"] as Array).filter(func(row: Variant) -> bool: return row is Dictionary) if _got.get("rows") is Array else []


func _picked() -> Dictionary:
	var rows := _rows()
	return rows[_table.selected] if _table.selected >= 0 and _table.selected < rows.size() else {}


func status_text() -> String:
	return "Asking" if _got.is_empty() else "%d of %d links" % [_rows().size(), int(_got.get("most", 0))]


func data_seen(d: Dictionary) -> void:
	var kind := str(d.get("kind", ""))
	if kind == "link_racks":
		if str(d.get("id", "")) == _rack_of and _rack_of != "":
			_racks.set_rows((d["rows"] as Array if d.get("rows") is Array else []).filter(func(row: Variant) -> bool: return row is Dictionary).map(func(row: Dictionary) -> Array:
				return ["%d, shelf %d" % [int(row.get("no", 0)), int(row.get("shelf", 0))], str(row.get("what", "")), str(RACK.get(str(row.get("state", "")), "")), str(row.get("tray", ""))]))
		return
	if kind != "links":
		return
	var was := str(_picked().get("id", ""))
	_got = d
	var job: Variant = d.get("job")
	_end = Time.get_ticks_msec() + int(float(job.get("left", 0.0)) * 1000.0) if job is Dictionary else 0
	if job is Dictionary:
		_long = maxf(float(job.get("long", 1.0)), 0.1)
		_doing.text = String(DOING.get(str(job.get("op", "")), "Working"))
	_code.text = "The link code of %s: %s" % [str(d.get("place", "")), str(d.get("code", ""))]
	_table.set_rows(_rows().map(func(row: Dictionary) -> Array:
		return [str(row.get("name", "")), _state_of(row), str(row.get("user", "")) if str(row.get("user", "")) != "" else "Nobody"]))
	var at := -1
	for i: int in _rows().size():
		if str(_rows()[i].get("id", "")) == was and was != "":
			at = i
	_table.select(at)
	if at < 0:
		_rack_of = ""
	_paint()


static func _state_of(row: Dictionary) -> String:
	var asked := bool(row.get("asked", false))
	match str(row.get("state", "")):
		"asked":
			return "Waiting for their yes" if asked else "Asks for a link"
		"agreed":
			return "They said yes" if asked else "Waiting for them"
	return "Up" if str(row.get("down", "")) == "" else "Down. " + str(row["down"])


func _paint() -> void:
	_racks.visible = _rack_of != ""
	_work.visible = _end > 0
	_about.text = _words()
	if _tools.is_empty():
		return
	var row := _picked()
	var state := str(row.get("state", ""))
	var asked := bool(row.get("asked", false))
	var busy := _end > 0 or _got.is_empty()
	_tools["Link"].disabled = busy or _rows().size() >= int(_got.get("most", 0))
	_tools["Accept"].visible = state == "asked" and not asked
	_tools["Refuse"].visible = _tools["Accept"].visible
	_tools["Accept"].disabled = busy
	_tools["SetUp"].visible = state == "agreed" and asked
	_tools["SetUp"].disabled = busy
	_tools["ComeInAs"].visible = state == "on" or state == "agreed"
	_tools["Racks"].visible = state == "on"
	_tools["Racks"].disabled = str(row.get("down", "")) != ""
	_tools["End"].visible = state == "on" or state == "agreed" or (state == "asked" and asked)
	_tools["End"].disabled = busy
	_tools["NewCode"].disabled = _got.is_empty()
	_os.write_status()


func _words() -> String:
	var row := _picked()
	if _got.is_empty():
		return ""
	if row.is_empty():
		if str(_got.get("here", "")) != "":
			return "Nothing can be linked now: %s." % str(_got["here"])
		return "A link joins two places from box to box. Give somebody your code, or press Link and type theirs. Both sides say yes, then who asked pays %s, once." % GameState.format_money(int(_got.get("price", 0)))
	match str(row.get("state", "")):
		"asked":
			return "The other place has to say yes at a computer of its own." if bool(row.get("asked", false)) else "They want to join their network to yours. They see only what you let them: see Come In As, once you said yes."
		"agreed":
			return "Both sides said yes. Press Set Up: it costs %s, once." % GameState.format_money(int(_got.get("price", 0))) if bool(row.get("asked", false)) else "You said yes. The other place sets the link up."
	return "You reach their File Servers in Shared Folder, the printers of their Print Servers, and their racks to look at. The same for them here, as the user you name. Your own people are themselves everywhere."


func _process(_delta: float) -> void:
	if _end > 0:
		_bar.value = clampf(1.0 - (_end - Time.get_ticks_msec()) / (_long * 1000.0), 0.0, 1.0) * 100.0


func _ask(tool: String, op: String, data: Dictionary) -> void:
	_os.ask_for(_tools[tool], op, data, true)


func _id() -> String:
	return str(_picked().get("id", ""))


func _link() -> void:
	_os.ask_name(self, "The other place's code", "", func(text: String) -> String:
		var digits := text.replace(" ", "").replace("-", "")
		if digits.length() != 6 or not digits.is_valid_int():
			return "A link code has 6 digits"
		_ask("Link", "link_ask", {"code": digits})
		return "")


func _answer(yes: bool) -> void:
	_ask("Accept" if yes else "Refuse", "link_answer", {"id": _id(), "yes": yes})


func _set_up() -> void:
	var id := _id()
	_os.dialog(self, {"title": "Set the link up", "kind": "ask", "text": "Pay %s for the link to %s? There is no rent, and nothing is paid back when it ends." % [GameState.format_money(int(_got.get("price", 0))), str(_picked().get("name", ""))],
		"buttons": [["Yes", func() -> void: _ask("SetUp", "link_open", {"id": id})], ["No", Callable()]]})


func _finish() -> void:
	var id := _id()
	_os.dialog(self, {"title": "End the link", "kind": "ask", "text": "End the link to %s? A new one costs %s again." % [str(_picked().get("name", "")), GameState.format_money(int(_got.get("price", 0)))],
		"buttons": [["Yes", func() -> void: _ask("End", "link_end", {"id": id})], ["No", Callable()]]})


func _new_code() -> void:
	_os.dialog(self, {"title": "New Code", "kind": "ask", "text": "Take a new code? Nobody can ask with the old one any more. Your links stay.",
		"buttons": [["Yes", func() -> void: _ask("NewCode", "link_code", {})], ["No", Callable()]]})


func _show_racks() -> void:
	_rack_of = "" if _rack_of != "" else _id()
	_racks.set_rows([])
	if _rack_of != "":
		_os.ask("link_racks", {"id": _rack_of})
	_paint()


## As which added user of a computer here the people of the other place come in.
func _come_in() -> void:
	var id := _id()
	var users: Array = _got["users"] if _got.get("users") is Array else []
	var now := [str(_picked().get("user", ""))]
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override(&"separation", 6)
	var said: Label = _os.label("On your computers they may do what this user may: see Users. An officer or a Guest never comes in." if not users.is_empty() else "Add a user in Users first, with the rights they shall have.", 15, _os.TEXT)
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.custom_minimum_size.x = 300
	body.add_child(said)
	var pick: Button = _os.drop([["", "Nobody"]] + users.map(func(user: Variant) -> Array: return [str(user), str(user)]), now[0], func(user: String) -> void: now[0] = user, 190)
	pick.name = "User"
	body.add_child(pick)
	_os.dialog(self, {"title": "They come in as", "body": body, "wide": 360, "right": true,
		"buttons": [["OK", func() -> void: _ask("ComeInAs", "link_user", {"id": id, "user": now[0]})], ["Cancel", Callable()]]})


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
			return [_os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]},
		{"title": "View", "items": func() -> Array:
			return [_os.word("refresh", func() -> void: _os.ask("link_view"))]}]
