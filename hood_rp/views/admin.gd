extends Node
## Admin menu, client side (F9). MIT, by Rekington. Design: docs/research/voice_radio_admin.md part C section 1.
## Server: hood_rp_server modules/staff.gd (who is staff) and modules/admin_actions.gd (every action, every check).
##
## Shows and asks; never decides. The server sends `admin_me` {role, ops, duty} (on join, when staff.json changes, and
## when asked with admin {op: "me"}, which every opening does); the panel only uses it to hide buttons. On police or EMS duty
## (duty) only REPORTS is left. Each button sends `admin` {op, target,
## reason, text, id} and the server answers `admin_result` {op, ok, text, rows}; its text is shown as a toast.
## F9 on an account that is not staff shows one toast: "No admin access on this server".
##
## Pages, switched with the header buttons (the same way as the interact menu's MYSELF switch):
##   PLAYERS: one row per online player; a row opens that player's page with REASON and WARN, KICK, GO TO, BRING,
##            HEAL, REVIVE, MUTE or UNMUTE (their voice; each only if the server lists it for your role), and LICENCES: every job licence and
##            the three weapon licences (careers.gd licence_rows), held or not; pressing one gives it (or takes it, when held) with the REASON
##            (licence_give / licence_take, admin and owner; for testing jobs).
##            MEDICAL RECORD (J50, read only; parts/medical.gd staff_lines).
##   REPORTS: the newest /report lines first, with GO TO and HANDLED (and a NOTE for HANDLED).
##   SERVER:  ANNOUNCE, EMS CALLS (J50), and INVASION (J41): how it stands, START and CALL OFF, each with a second press.
## Not on the phone: the phone keeps its nine icons. The key is the InputMap action hood_rp_admin (parts/binds.gd).
##
## Game pieces used: the game's window (hood.ui.window, a JuicyWindow), UITheme item rows and text buttons on
## JuicyButton (ui/ui_theme.gd, ui/juicy_button.gd), LineEdit and ScrollContainer in the game's theme,
## UIManager.find_window / gameplay_has_focus / is_chat_composing (autoload/ui_manager.gd).

const MOD := "hood_rp"
const WINDOW := &"hood_rp_admin"
const ACTION := &"hood_rp_admin"   # F9 by default (parts/binds.gd)
const NO_ACCESS := "No admin access on this server"
const ME_WAIT := 3.0               # seconds F9 waits for admin_me before saying no
const PLAYER_OPS := [["warn", "WARN"], ["kick", "KICK"], ["goto", "GO TO"], ["bring", "BRING"], ["heal", "HEAL"],
	["revive", "REVIVE"], ["mute", "MUTE"], ["unmute", "UNMUTE"]]
const REASON_MAX := 200

var hood
var net: Node
var role := ""                     # from admin_me: "", "mod", "admin", "owner"
var ops: Array = []                # from admin_me: the actions the server allows this role
var held := false                  # tester: what it shows is made up, the server's answer waits
var on_duty := false               # from admin_me: on police or EMS duty, only the reports
var page := "players"              # players, reports, server
var _player := {}                  # the player row whose page is open ({} = the list)
var _players: Array = []
var _reports: Array = []
var _licences: Array = []          # licence rows {id, title, held} of _licences_peer
var _licences_peer := 0
var _medical := {}                 # "medical" -> {peer, rows}, "ems_calls" -> {peer: 0, rows}
var _invasion: Array = []          # the lines of `invasion`, [] until asked
var _invasion_sure := ""           # the op that waits for its second press
var _pages: Array = []             # the rows of `pages`, [] until asked
var _pages_sure := ""              # "<at>.<thread>" that waits for its second press
var _pages_why := ""               # what is typed as the reason
var _status := ""
var _want_open := false
var _box: VBoxContainer
var _reason: LineEdit
var _note: LineEdit
var _announce: LineEdit


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_admin", self)
	hood.ui.window(WINDOW, "Admin", _build, {"width": 600, "on_open": _on_open})
	net.on("admin_me", _on_me)
	net.on("admin_result", _on_result)
	net.active_changed.connect(func(on: bool) -> void:
		role = ""
		ops = []
		_want_open = false
		if on:
			net.request("admin", {"op": "me"})
		else:
			hood.ui.close(WINDOW))


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_admin") and Engine.get_meta(&"hood_rp_admin") == self:
		Engine.remove_meta(&"hood_rp_admin")


# ------------------------------------------------------------------ the key

func _unhandled_input(event: InputEvent) -> void:
	if not net.active or not InputMap.has_action(ACTION) or not event.is_action_pressed(ACTION):
		return
	if _is_open():
		hood.ui.close(WINDOW)
		get_viewport().set_input_as_handled()
		return
	if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus() or _phone_typing():
		return
	get_viewport().set_input_as_handled()
	open_panel()


## Opens the panel for staff; otherwise asks the server once more, then says no.
func open_panel() -> void:
	if role != "":
		hood.ui.open(WINDOW)
		return
	_want_open = true
	net.request("admin", {"op": "me"})
	get_tree().create_timer(ME_WAIT).timeout.connect(func() -> void:
		if _want_open:
			_want_open = false
			hood.ui.toast(hood.t(NO_ACCESS), 2))


func _phone_typing() -> bool:
	var keys = Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null
	return keys != null and keys.has_method(&"typing") and bool(keys.typing())


func _is_open() -> bool:
	var w = UIManager.find_window(WINDOW)
	return w != null and w.is_open


# ------------------------------------------------------------------ server messages

func _on_me(data: Variant) -> void:
	if not data is Dictionary or held:
		return
	role = String((data as Dictionary).get("role", ""))
	var got: Variant = (data as Dictionary).get("ops", [])
	ops = (got as Array).duplicate() if got is Array else []
	on_duty = bool((data as Dictionary).get("duty", false))
	hood.log_info("admin: role '%s', %d action(s)" % [role, ops.size()], MOD)
	if _want_open:
		_want_open = false
		if role != "":
			hood.ui.open(WINDOW)
		else:
			hood.ui.toast(hood.t(NO_ACCESS), 2)
	elif role == "":
		hood.ui.close(WINDOW)
	elif _is_open():
		if _page_shut(page):
			show_page(_first_page())
		else:
			_refresh()


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var op := String((data as Dictionary).get("op", ""))
	var ok := bool((data as Dictionary).get("ok", false))
	var text := String((data as Dictionary).get("text", ""))
	var rows: Variant = (data as Dictionary).get("rows", [])
	if ok and op == "players" and rows is Array:
		_players = rows
		if not _player.is_empty():
			var still := _players.filter(func(r: Variant) -> bool: return r is Dictionary and int(r.get("peer", 0)) == int(_player.get("peer", 0)))
			_player = still[0] if not still.is_empty() else {}
	elif ok and op == "reports_list" and rows is Array:
		_reports = rows
	elif ok and op == "licences" and rows is Array:
		_licences = rows
		_licences_peer = int(_player.get("peer", 0))
		_medical.erase("medical")   # one list at a time on the page
	elif ok and op == "pages" and rows is Array:
		_pages = rows
		if _pages.is_empty():
			hood.ui.toast(hood.t("There are no pages yet."), 1)
	elif ok and op == "invasion" and rows is Array:
		_invasion = rows
	elif ok and op in ["medical", "ems_calls"] and rows is Array:
		_medical[op] = {"peer": int(_player.get("peer", 0)) if op == "medical" else 0, "rows": rows}
		if op == "medical":
			_licences_peer = 0
	else:
		_status = text
		if text != "":
			hood.ui.toast(text, 1 if ok else 2)
		if ok and op == "report_handled":
			_ask("reports_list")
		elif ok and op in ["kick", "heal", "revive", "bring", "warn", "mute", "unmute"]:
			_ask("players")
		if op in ["page_down", "page_up"]:
			_ask("pages")
		if op in ["invasion_start", "invasion_stop", "dealer_undo"]:
			_ask("invasion")
		if op in ["licence_give", "licence_take"] and not _player.is_empty():
			_ask("licences", {"target": int(_player.get("peer", 0))})
	if _is_open():
		_refresh()


func _ask(op: String, extra: Dictionary = {}) -> void:
	var d := extra.duplicate()
	d["op"] = op
	net.request("admin", d)


# ------------------------------------------------------------------ the window

func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_player = {}
	_status = ""
	_ask("me")   # a duty may have begun or ended since
	show_page(_first_page())


func _first_page() -> String:
	if ops.has("players"):
		return "players"
	if ops.has("reports_list"):
		return "reports"
	return "server"


## This page's list is not ours to see now (on duty, or another role).
func _page_shut(which: String) -> bool:
	return (which == "players" and not ops.has("players")) or (which == "reports" and not ops.has("reports_list")) \
		or (which == "server" and not ops.has("announce"))


func show_page(which: String) -> void:
	page = which
	_player = {}
	_invasion_sure = ""
	_pages_sure = ""
	if which == "reports":
		_ask("reports_list")
	elif which == "players":
		_ask("players")
	_refresh()


func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_reason = null
	_note = null
	_announce = null
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	for p: Array in [["players", "PLAYERS", "players"], ["reports", "REPORTS", "reports_list"], ["server", "SERVER", "announce"]]:
		if not ops.has(p[2]):
			continue
		var b := _text_button(hood.t(String(p[1])), show_page.bind(String(p[0])))
		b.add_theme_color_override("font_color", UITheme.ACCENT_BRIGHT if page == p[0] else UITheme.TEXT_MUTED)
		head.add_child(b)
	var line: String = hood.t("On duty: reports only") if on_duty else hood.t("Role: %s") % role.to_upper()
	var who := _label(line, UITheme.FONT_SM, UITheme.TEXT_MUTED)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(who)
	_box.add_child(head)
	_box.add_child(hood.ui.rule())
	match page:
		"players":
			if _player.is_empty():
				_players_page()
			else:
				_player_page()
		"reports":
			_reports_page()
		_:
			_server_page()
	_box.add_child(hood.ui.rule())
	var foot := HBoxContainer.new()
	var status := _label(_status, UITheme.FONT_SM, UITheme.TEXT_DIM)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(status)
	foot.add_child(_label(hood.t("%s or Esc closes") % _key_text(), UITheme.FONT_SM, UITheme.TEXT_MUTED))
	_box.add_child(foot)


func _players_page() -> void:
	_box.add_child(_text_button(hood.t("REFRESH"), _ask.bind("players")))
	var list := _scroll_list()
	for row: Variant in _players:
		if not row is Dictionary:
			continue
		var r: Dictionary = row
		var text := "#%d  %s" % [int(r.get("peer", 0)), _who(r)]
		if String(r.get("role", "")) != "":
			text += "   [%s]" % String(r["role"]).to_upper()
		if String(r.get("duty", "")) != "":
			text += "   %s on duty" % String(r["duty"]).to_upper()
		list.add_child(_item_row(text, func() -> void:
			_player = r
			_refresh()))
	if _players.is_empty():
		list.add_child(_label(hood.t("Nobody listed yet."), UITheme.FONT_MD, UITheme.TEXT_MUTED))


func _player_page() -> void:
	var r := _player
	_box.add_child(_head(hood.t("Player #%d") % int(r.get("peer", 0)), _who(r)))
	for line: Array in [["Account", r.get("account", "")], ["Job", r.get("job", "")], ["Duty", r.get("duty", "")],
			["Staff role", r.get("role", "")], ["Ping", "%d ms" % int(r.get("ping", -1)) if int(r.get("ping", -1)) >= 0 else ""],
			["State", "down" if bool(r.get("downed", false)) else ("dead" if bool(r.get("dead", false)) else "")],
			["Voice", "muted" if bool(r.get("muted", false)) else ""]]:
		if String(line[1]) == "":
			continue
		_box.add_child(_label("%s: %s" % [hood.t(String(line[0])), String(line[1])], UITheme.FONT_SM, UITheme.TEXT_DIM))
	_box.add_child(_label(hood.t("REASON"), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	_reason = LineEdit.new()
	_reason.max_length = REASON_MAX
	_reason.placeholder_text = hood.t("Needed for everything except heal and go to")
	_box.add_child(_reason)
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", 16)
	for op: Array in PLAYER_OPS:
		if String(op[0]) == ("mute" if bool(r.get("muted", false)) else "unmute"):
			continue   # the one that would change nothing
		if ops.has(op[0]):
			buttons.add_child(_text_button(hood.t(String(op[1])), _on_player_op.bind(String(op[0]))))
	_box.add_child(buttons)
	if ops.has("licences"):
		_licences_part(int(r.get("peer", 0)))
	_medical_part("medical", "MEDICAL RECORD", int(r.get("peer", 0)))
	_box.add_child(_text_button(hood.t("BACK TO THE LIST"), func() -> void:
		_player = {}
		_refresh()))


## LICENCES on a player's page: SHOW asks the server; each row gives (or takes, when held) that licence.
func _licences_part(peer: int) -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	top.add_child(_label(hood.t("LICENCES"), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	top.add_child(_text_button(hood.t("SHOW") if _licences_peer != peer else hood.t("REFRESH"),
		_ask.bind("licences", {"target": peer})))
	_box.add_child(top)
	if _licences_peer != peer:
		return
	var can_give := ops.has("licence_give")
	var can_take := ops.has("licence_take")
	var list := _scroll_list()
	for row: Variant in _licences:
		if not row is Dictionary:
			continue
		var l: Dictionary = row
		var held := bool(l.get("held", false))
		var text := "%s   %s" % [String(l.get("title", l.get("id", ""))), hood.t("HELD: press to take") if held and can_take 			else (hood.t("HELD") if held else (hood.t("press to give") if can_give else ""))]
		var id := String(l.get("id", ""))
		var op := "licence_take" if held else "licence_give"
		list.add_child(_item_row(text, func() -> void:
			if not ops.has(op):
				hood.ui.toast(hood.t("Your role can't do that."), 2)
				return
			_ask(op, {"target": peer, "licence": id,
				"reason": _reason.text.strip_edges() if is_instance_valid(_reason) else ""})))


## J50: a player's medical record, or the EMS calls on the SERVER page: SHOW asks the server, the lines are only read.
func _medical_part(op: String, title: String, peer: int) -> void:
	var part: Object = Engine.get_meta(&"hood_rp_medical") if Engine.has_meta(&"hood_rp_medical") else null
	if not ops.has(op) or part == null or not bool(part.call(&"on")):
		return
	var got: Dictionary = _medical.get(op, {})
	var here: bool = not got.is_empty() and int(got["peer"]) == peer
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	top.add_child(_label(hood.t(title), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	top.add_child(_text_button(hood.t("REFRESH") if here else hood.t("SHOW"), _ask.bind(op, {"target": peer} if peer > 0 else {})))
	_box.add_child(top)
	if not here:
		return
	var lines: Array = part.call(&"staff_lines", op, got["rows"])
	var list := _scroll_list()
	(list.get_parent() as Control).custom_minimum_size.y = 160
	for line: String in (lines if not lines.is_empty() else [hood.t("Nothing yet.")]):
		var l := _label(line, UITheme.FONT_SM, UITheme.TEXT_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(l)


func _on_player_op(op: String) -> void:
	if _player.is_empty():
		return
	_ask(op, {"target": int(_player.get("peer", 0)), "reason": _reason.text.strip_edges() if is_instance_valid(_reason) else ""})


func _reports_page() -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	top.add_child(_label(hood.t("NOTE"), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	_note = LineEdit.new()
	_note.max_length = REASON_MAX
	_note.placeholder_text = hood.t("What was done (needed for HANDLED)")
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_note)
	top.add_child(_text_button(hood.t("REFRESH"), _ask.bind("reports_list")))
	_box.add_child(top)
	var list := _scroll_list()
	for row: Variant in _reports:
		if not row is Dictionary:
			continue
		var r: Dictionary = row
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		var who := String(r.get("character", ""))
		if who == "":
			who = String(r.get("account", "?"))
		var line := _label("#%s  %s  %s" % [String(r.get("id", "")), String(r.get("at", "")), who], UITheme.FONT_SM,
			UITheme.TEXT_MUTED if bool(r.get("handled", false)) else UITheme.ACCENT_BRIGHT, true)
		v.add_child(line)
		var body := _label(String(r.get("text", "")), UITheme.FONT_SM, UITheme.TEXT_DIM)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size = Vector2(520, 0)
		v.add_child(body)
		var actions := HBoxContainer.new()
		actions.add_theme_constant_override("separation", 16)
		var id := String(r.get("id", ""))
		if r.get("position") is Array and ops.has("report_goto"):
			actions.add_child(_text_button(hood.t("GO TO"), _ask.bind("report_goto", {"id": id})))
		if bool(r.get("handled", false)):
			actions.add_child(_label(hood.t("handled by %s") % String(r.get("handled_by", "?")), UITheme.FONT_SM, UITheme.TEXT_MUTED))
		elif ops.has("report_handled"):
			actions.add_child(_text_button(hood.t("HANDLED"), func() -> void:
				_ask("report_handled", {"id": id, "reason": _note.text.strip_edges() if is_instance_valid(_note) else ""})))
		v.add_child(actions)
		list.add_child(v)
	if _reports.is_empty():
		list.add_child(_label(hood.t("No reports."), UITheme.FONT_MD, UITheme.TEXT_MUTED))


func _server_page() -> void:
	_box.add_child(_label(hood.t("ANNOUNCEMENT"), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	_announce = LineEdit.new()
	_announce.max_length = REASON_MAX
	_announce.placeholder_text = hood.t("Shown to every player")
	_box.add_child(_announce)
	if ops.has("announce"):
		_box.add_child(_text_button(hood.t("ANNOUNCE"), func() -> void:
			var text := _announce.text.strip_edges() if is_instance_valid(_announce) else ""
			if text == "":
				hood.ui.toast(hood.t("Type the announcement first."), 2)
				return
			_ask("announce", {"text": text})))
	_medical_part("ems_calls", "EMS CALLS", 0)
	_pages_part()
	_invasion_part()


## Web pages and boards of players, shops and gangs (modules/own_pages.gd): what they say, and TAKE DOWN with a reason.
func _pages_part() -> void:
	if not ops.has("pages") or not net.feature_on("own_pages"):
		return
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	top.add_child(_label(hood.t("WEB PAGES"), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	top.add_child(_text_button(hood.t("SHOW") if _pages.is_empty() else hood.t("REFRESH"), _ask.bind("pages")))
	_box.add_child(top)
	if _pages.is_empty():
		return
	var why := LineEdit.new()
	why.max_length = 100
	why.text = _pages_why
	why.placeholder_text = hood.t("Why, for taking something down")
	why.text_changed.connect(func(text: String) -> void: _pages_why = text)
	_box.add_child(why)
	var list := _scroll_list()
	(list.get_parent() as Control).custom_minimum_size.y = 200
	for row: Variant in _pages:
		if not row is Dictionary:
			continue
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		var off := str(row.get("off", ""))
		var l := _label("%s\n%s\n%s" % [str(row.get("title", "")), str(row.get("text", "")) if off == "" else hood.t("Taken down: %s") % off, str(row.get("by", ""))], UITheme.FONT_SM, UITheme.TEXT_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(l)
		var key := "%s.%d" % [str(row.get("at", "")), int(row.get("thread", 0))]
		var text: String = hood.t("PUT BACK") if off != "" else hood.t("SURE?") if _pages_sure == key else hood.t("TAKE DOWN")
		line.add_child(_text_button(text, _on_page.bind(row, key)))
		list.add_child(line)


func _on_page(row: Dictionary, key: String) -> void:
	var data := {"at": str(row.get("at", "")), "thread": int(row.get("thread", 0)), "reason": _pages_why.strip_edges()}
	if str(row.get("off", "")) != "":
		_ask("page_up", data)
	elif data["reason"] == "":
		hood.ui.toast(hood.t("Type the reason first."), 2)
	elif _pages_sure == key:
		_pages_sure = ""
		_ask("page_down", data)
	else:
		_pages_sure = key
	_refresh()


## J41. Nothing of it shows on a server without the switch.
func _invasion_part() -> void:
	if not ops.has("invasion") or (not net.feature_on("invasion") and _invasion.is_empty()):
		return
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	top.add_child(_label(hood.t("INVASION"), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	top.add_child(_text_button(hood.t("SHOW") if _invasion.is_empty() else hood.t("REFRESH"), _ask.bind("invasion")))
	for row: Array in [["invasion_start", "START"], ["invasion_stop", "CALL OFF"], ["dealer_undo", "UNDO ROBBERY"]]:
		if ops.has(row[0]) and (row[0] != "dealer_undo" or net.feature_on("dealer_robbery")):
			var sure: bool = _invasion_sure == row[0]
			top.add_child(_text_button(hood.t("SURE? %s") % hood.t(row[1]) if sure else hood.t(row[1]), _on_invasion.bind(row[0])))
	_box.add_child(top)
	if _invasion.is_empty():
		return
	var list := _scroll_list()
	(list.get_parent() as Control).custom_minimum_size.y = 160
	for line: Variant in _invasion:
		var l := _label(String(line), UITheme.FONT_SM, UITheme.TEXT_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(l)


func _on_invasion(op: String) -> void:
	if _invasion_sure == op:
		_invasion_sure = ""
		_ask(op)
	else:
		_invasion_sure = op
	_refresh()


# ------------------------------------------------------------------ pieces (the game's own)

func _who(r: Dictionary) -> String:
	var character := String(r.get("character", ""))
	var game_name := String(r.get("name", ""))
	if character == "" or character == String(r.get("account", "")):
		return game_name if game_name != "" else String(r.get("account", "?"))
	return "%s (%s)" % [character, game_name] if game_name != "" else character


func _key_text() -> String:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	return String(binds.key_text("admin")) if binds != null and binds.has_method(&"key_text") else "F9"


func _scroll_list() -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 320)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_box.add_child(scroll)
	return list


## Caption over a line, like the interact menu's head.
func _head(caption: String, line: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.add_child(_label(caption.to_upper(), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	var l := _label(line, UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	return v


## The game's item row (UITheme.apply_item_button) on a JuicyButton, as in the interact menu.
func _item_row(text: String, on_press: Callable) -> Button:
	var b := JuicyButton.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 34)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.apply_item_button(b)
	b.add_theme_font_override("font", UITheme.font_title())
	b.add_theme_font_size_override("font_size", UITheme.FONT_SM)
	b.pressed.connect(on_press)
	return b


## The game's text button (UITheme.apply_text_button).
func _text_button(text: String, on_press: Callable) -> Button:
	var b := JuicyButton.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UITheme.apply_text_button(b, UITheme.FONT_MD)
	b.add_theme_stylebox_override("focus", UITheme.empty())
	b.pressed.connect(on_press)
	return b


func _label(text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
