extends Node
## Text messages on the phone (feature switch `messages`), between phone numbers: the inbox, one conversation, a
## screen to start a new one, saving a number as a contact, and My phone (your number, snapping the phone). The
## server (hood_rp_server modules/texts.gd and modules/phones.gd) checks and stores everything; this only shows and
## asks. See docs/texts.md and docs/phones.md.
##
## For other views (the Contacts app, hood_rp_contacts): `Engine.get_meta(&"hood_rp_texts")` is this node.
##   open_inbox(phone = null)                       opens the phone on the inbox
##   open_thread(phone, who)                        opens the phone on one conversation: a number ("555-0142"),
##                                                  an account, or the character name of someone you know
##   unread() -> int                                texts waiting, as the server last said
##   signal unread_changed(count)
## Both open_* work with or without an icon: the page is always registered as app `hood_rp_texts` (it lives inside
## Contacts, phone_layout.gd NESTED), and hood.phone.open() reaches a mod page by id.
##
## Names: the server sends each number already named for you: your saved contact name, else the person's name if
## you know them (intros), else the number itself.
##
## Typing: the text box is drawn by us (a panel and a label, the game chat input's look, hud_chat.gd `_build`), and
## keys come from parts/phone_keys.gd, which takes every key while you type (see why there). Tap the box to type;
## Enter sends (and keeps typing), Esc stops typing, Backspace deletes (Ctrl+Backspace clears), Ctrl+V pastes.
##
## No calls here (2026-12-10): calling lives in Contacts (views/contacts.gd: Recent, Your Friends, Your Gang, the dial
## pad). Texts keeps only text threads. The KASTEL Network thread is not listed here either: it lives in Contacts >
## KASTEL Network, where its reply options are (`open_thread(phone, "KASTEL")` still opens it read-only here).
##   inbox_rows() -> Array[String]                  the row titles the inbox drew last (tester: no call rows)
##
## Requests: text_threads {}, text_thread {with}, text_send {to, body}, text_block {with, blocked},
## text_contact {with, name}, text_contacts {}, phone_info {}, phone_snap {}.
## Replies and pushes: text_threads, text_thread, text_result, text_new, text_unread, text_contacts, phone_info,
## phone_result.

signal unread_changed(count: int)

const APP_ID := "hood_rp_texts"
const CONTACTS := "hood_rp_contacts"
const KASTEL_LINE := "KASTEL"      # server modules/texts.gd KASTEL_LINE: shown in Contacts > KASTEL Network
const MOD := "hood_rp"
const FEATURE := "messages"
const BODY_MAX := 280            # the server's limit (modules/texts.gd BODY_MAX)
const TO_MAX := 41               # a number, or "First Last" at the characters module's 20 + 1 + 20
const CONTACT_NAME_MAX := 24     # modules/texts.gd CONTACT_NAME_MAX
const SHOWN_MAX := 120           # characters of a long draft shown in the box (the end of it)
const CARET_EVERY := 0.5
const CHIP_NEW := Color(0.36, 0.86, 0.46)
const CHIP_TIME := Color(0.45, 0.45, 0.42)
const CHIP_ONLINE := Color(0.98, 0.80, 0.16)
const CHIP_BAD := Color(0.93, 0.36, 0.30)
const BUBBLE_MINE := Color(0.92, 0.92, 0.86)
const BUBBLE_THEIRS := Color(0.0, 0.0, 0.0)

var hood
var net: Node
var _Row: GDScript
var _pages: Array[Dictionary] = []   # per built phone: {page, ui, list, scroll, status, title, compose, box, shown, send, count}
var _mode := "inbox"                 # "inbox", "thread", "new", "save" or "phone"
var _threads: Array = []             # from text_threads
var _line := ""                      # this phone's number, from text_threads
var _thread := {}                    # from text_thread: {with, name, saved, msgs, blocked, out}
var _contacts: Array = []            # from text_contacts: [{number, name, out}]
var _phone := {}                     # from phone_info
var _snap_armed := false             # My phone: the first tap on Snap arms it, the second snaps
var _phone_direct := false           # open_my_phone: the next on_open stays on My phone (not the inbox)
var _unread := 0
var _status := ""
var _draft := ""
var _caret := true
var _caret_wait := 0.0
var _inbox_rows: Array[String] = []  # titles drawn in the inbox last (inbox_rows)


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(&"hood_rp_texts", self)
	var added: bool = hood.phone.add_app({
		"id": APP_ID,
		"label": "Texts",
		"glyph": &"messages",
		"build": _build,
		"on_open": _on_open,
		"on_close": _on_close,
		"on_back": _on_back,
	}, MOD)
	if not added:
		hood.log_info("the phone can't take apps in this game version: no Texts app", MOD)
		return
	net.active_changed.connect(_on_active_changed)
	net.shared_changed.connect(_on_shared_changed)
	net.on("text_threads", _on_threads)
	net.on("text_thread", _on_thread)
	net.on("text_result", _on_result)
	net.on("text_new", _on_new)
	net.on("text_unread", _on_unread)
	net.on("text_contacts", _on_contacts)
	net.on("phone_info", _on_phone_info)
	net.on("phone_result", _on_phone_result)


func _exit_tree() -> void:
	_stop_typing()
	if Engine.has_meta(&"hood_rp_texts") and Engine.get_meta(&"hood_rp_texts") == self:
		Engine.remove_meta(&"hood_rp_texts")


# ------------------------------------------------------------------ API for other views

## Open the phone on the inbox. `phone` is unused (the game has one phone window); kept so callers can pass theirs.
func open_inbox(_phone_window = null) -> void:
	_phone_direct = false
	_mode = "inbox"
	_status = ""
	hood.phone.open(APP_ID)
	_ask_threads()
	_refresh()


## Open the phone on one conversation: a number, an account, or a character name. The server resolves it and
## answers "Who's that?" or "This number is out of service." when it can't.
func open_thread(_phone_window, who: String) -> void:
	_phone_direct = false
	hood.phone.open(APP_ID)
	_open_with(who)


## Open the phone straight on My phone (your number, Snap). views/contacts.gd THIS PHONE row: it calls the
## layout's came_from first (first: true), so Back returns to Contacts.
func open_my_phone(_phone_window = null) -> void:
	_my_phone()
	_phone_direct = true
	hood.phone.open(APP_ID)
	_refresh()


func unread() -> int:
	return _unread


func available() -> bool:
	return net.feature_on(FEATURE)


func inbox_rows() -> Array[String]:
	return _inbox_rows.duplicate()


# ------------------------------------------------------------------ phone hooks

func _build(page: VBoxContainer, ui) -> void:
	var title: Control = ui.title("TEXTS")
	page.add_child(title)
	var status: Label = ui.phone._mono_label("", 13, PhoneWindow.FG)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	page.add_child(ui.padded(status, 10, 0, 10, 6))
	var list: VBoxContainer = _Row.list(ui, page)
	var scroll := list.get_parent().get_parent() as ScrollContainer   # list <- margin <- scroll (api/phone.gd `list`)
	# the text box: the game's chat field look (hud_chat.gd `_build`) in a phone box; tapping it starts typing
	var compose := VBoxContainer.new()
	compose.add_theme_constant_override("separation", 4)
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	var shown := Label.new()
	shown.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shown.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shown.max_lines_visible = 4
	shown.add_theme_font_override("font", UIThemeClassic.font_body())
	shown.add_theme_font_size_override("font_size", UIThemeClassic.FONT_SM + 1)
	box.add_child(shown)
	box.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_start_typing()
			box.accept_event())
	compose.add_child(box)
	var row := HBoxContainer.new()
	var count: Label = ui.phone._mono_label("", 11, PhoneWindow.DIM)
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(count)
	var send: Button = ui.button("Send", _submit)
	row.add_child(send)
	compose.add_child(row)
	page.add_child(ui.padded(compose, 10, 4, 10, 0))
	page.add_child(_Row.back_hint(ui))
	var entry := {"page": page, "ui": ui, "list": list, "scroll": scroll, "status": status, "title": title.get_child(0),
		"compose": compose, "box": box, "shown": shown, "send": send, "count": count}
	_pages.append(entry)
	_fill(entry)


func _on_open(_page: Control, _phone_window) -> void:
	if _phone_direct:   # open_my_phone: stay on My phone
		_phone_direct = false
		_refresh()
		return
	if _mode != "thread":   # open_thread sets the mode before the phone shows the page
		_mode = "inbox"
		_status = ""
	_ask_threads()
	_refresh()


func _on_close(_page: Control, _phone_window) -> void:
	_stop_typing()


## Back steps out of a screen (save -> thread -> inbox; new and phone -> inbox); from the inbox the phone goes
## back to its parent app.
func _on_back(_page: Control, _phone_window) -> bool:
	_stop_typing()
	if _mode == "inbox":
		return false
	if _mode == "save" and not _thread.is_empty():
		_mode = "thread"
		_draft = ""
		_status = ""
		_refresh()
		return true
	_mode = "inbox"
	_status = ""
	_draft = ""
	_snap_armed = false
	_ask_threads()
	_refresh()
	return true


func _on_active_changed(_on: bool) -> void:
	_mode = "inbox"
	_status = ""
	_threads = []
	_thread = {}
	_contacts = []
	_phone = {}
	_line = ""
	_unread = 0
	_stop_typing()
	_refresh()


func _on_shared_changed(key: String, _value: Variant) -> void:
	if key == "features":
		_refresh()
	elif key == "names" and _mode == "new":
		_refresh()


# ------------------------------------------------------------------ typing (parts/phone_keys.gd)

func _keys():
	return Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null


func _typing() -> bool:
	var keys = _keys()
	return keys != null and is_instance_valid(keys) and bool(keys.typing_for(self))


func _start_typing() -> void:
	if not _has_box():
		return
	var keys = _keys()
	if keys == null or not is_instance_valid(keys):
		_status = hood.t("Typing isn't available: the HOOD RP client is incomplete.")
		_refresh_status()
		return
	keys.begin(self, _type_key)
	_caret = true
	_caret_wait = CARET_EVERY
	_show_draft()


func _stop_typing() -> void:
	var keys = _keys()
	if keys != null and is_instance_valid(keys):
		keys.end(self)
	_show_draft()


## One key press while typing.
func _type_key(event: InputEventKey) -> void:
	if not _has_box():
		_stop_typing()
		return
	var code := event.keycode
	if code == KEY_ESCAPE:
		_stop_typing()
		return
	if code == KEY_ENTER or code == KEY_KP_ENTER:
		_submit()
		return
	if code == KEY_BACKSPACE:
		_draft = "" if event.ctrl_pressed else _draft.left(-1)
	elif code == KEY_V and (event.ctrl_pressed or event.meta_pressed):
		var pasted := DisplayServer.clipboard_get().replace("\n", " ").replace("\r", " ").replace("\t", " ")
		_draft = (_draft + pasted).left(_max_len())
	else:
		if event.unicode < 32 or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
			return
		if _draft.length() >= _max_len():
			return
		_draft += char(event.unicode)
	_caret = true
	_caret_wait = CARET_EVERY
	_show_draft()


func _max_len() -> int:
	match _mode:
		"new":
			return TO_MAX
		"save":
			return CONTACT_NAME_MAX
	return BODY_MAX


## Does the current screen have a text box?
func _has_box() -> bool:
	if _mode == "thread":
		return not _thread.is_empty() and not bool(_thread.get("blocked", false)) and not bool(_thread.get("out", false))
	return _mode == "new" or _mode == "save"


## The caret blinks while typing.
func _process(delta: float) -> void:
	if not _typing():
		return
	if not _page_visible():   # left for another app without Back: stop taking keys
		_stop_typing()
		return
	_caret_wait -= delta
	if _caret_wait <= 0.0:
		_caret_wait = CARET_EVERY
		_caret = not _caret
		_show_draft()


## Redraw only the box and the counter (no list rebuild while typing).
func _show_draft() -> void:
	var typing := _typing()
	var placeholder := _placeholder()
	for entry: Dictionary in _pages:
		if not is_instance_valid(entry.get("shown")):
			continue
		var shown: Label = entry["shown"]
		var box: PanelContainer = entry["box"]
		var text := _draft if _draft.length() <= SHOWN_MAX else "..." + _draft.right(SHOWN_MAX - 3)
		if text == "" and not typing:
			shown.text = placeholder
			shown.add_theme_color_override("font_color", UIThemeClassic.TEXT_MUTED)
		else:
			shown.text = text + ("|" if typing and _caret else " ")
			shown.add_theme_color_override("font_color", Color.WHITE)
		box.add_theme_stylebox_override("panel", UIThemeClassic.flat(Color(0, 0, 0, 0.22),
			Color(1, 1, 1, 0.55) if typing else Color(1, 1, 1, 0.16), 1, 6, 3, false))
		if is_instance_valid(entry.get("count")):
			(entry["count"] as Label).text = "%d/%d" % [_draft.length(), BODY_MAX] if _mode == "thread" else (
				hood.t("Enter: OK, Esc: stop typing") if typing else "")


func _placeholder() -> String:
	match _mode:
		"new":
			return hood.t("Tap here: a number (555-0142) or a name")
		"save":
			return hood.t("Tap here: a name for this number")
	return hood.t("Tap here to write a text...")


# ------------------------------------------------------------------ server answers

func _on_threads(data: Variant) -> void:
	if not data is Dictionary:
		return
	var rows: Variant = (data as Dictionary).get("threads", [])
	_threads = (rows as Array).filter(func(r) -> bool: return r is Dictionary) if rows is Array else []
	_line = String((data as Dictionary).get("line", _line))
	_set_unread(int((data as Dictionary).get("unread", _unread)))
	if _mode == "inbox":
		_refresh()


func _on_thread(data: Variant) -> void:
	if not data is Dictionary:
		return
	var keep_draft := _mode == "thread" and String(_thread.get("with", "")) == String((data as Dictionary).get("with", ""))
	_thread = data
	_mode = "thread"
	if not keep_draft:
		_draft = ""
	_set_unread(int((data as Dictionary).get("unread", _unread)))
	_refresh()
	_scroll_to_end()


func _on_contacts(data: Variant) -> void:
	if not data is Dictionary:
		return
	var rows: Variant = (data as Dictionary).get("contacts", [])
	_contacts = (rows as Array).filter(func(r) -> bool: return r is Dictionary) if rows is Array else []
	if _mode == "new":
		_refresh()


## The game's pop up, and the same line in this player's chat history (parts/alerts.gd chat_line, J10).
func _notify(text: String, kind: int) -> void:
	hood.ui.toast(text, kind)
	var notes: Object = Engine.get_meta(&"hood_rp_alerts") if Engine.has_meta(&"hood_rp_alerts") else null
	if notes != null and is_instance_valid(notes):
		notes.call(&"chat_line", text, kind)


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if not bool(d.get("ok", false)):
		_status = String(d.get("reason", ""))
		if not bool(d.get("quiet", false)):
			_notify(_status, 2)   # UIManager.ToastKind.WARN
		if bool(d.get("no_phone", false)):
			_threads = []
			_line = ""
		if _mode == "thread" and not _thread.is_empty():
			_refresh_status()
		else:
			_refresh()
		return
	if d.has("blocked") or bool(d.get("contact", false)):   # text_block / text_contact answers
		if String(d.get("with", "")) == String(_thread.get("with", "")):
			if d.has("blocked"):
				_thread["blocked"] = bool(d["blocked"])
			if d.has("saved"):
				_thread["saved"] = bool(d["saved"])
			_thread["name"] = String(d.get("name", _thread.get("name", "")))
		_status = String(d.get("reason", ""))
		_notify(_status, 0)
		if _mode == "save":
			_mode = "thread" if not _thread.is_empty() else "inbox"
			_draft = ""
			_stop_typing()
		_refresh()
		return
	# a sent text: show it at once; the server's copy is the truth next time the thread loads
	var with := String(d.get("with", ""))
	if _mode == "thread" and with == String(_thread.get("with", "")) and d.get("msg") is Dictionary:
		(_thread.get("msgs", []) as Array).append(d["msg"])
		_draft = ""
		_status = ""
		_refresh()
		_scroll_to_end()
	elif _mode != "thread":   # sent by another view: show that conversation
		_open_with(with)


func _on_new(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	_set_unread(int(d.get("unread", _unread + 1)))
	var with := String(d.get("with", ""))
	var page_shown := _page_visible()
	if page_shown and _mode == "thread" and with == String(_thread.get("with", "")):
		net.request("text_thread", {"with": with})   # marks it read on the server and redraws
	elif page_shown and _mode == "inbox":
		_ask_threads()


func _on_unread(data: Variant) -> void:
	if data is Dictionary:
		_set_unread(int((data as Dictionary).get("unread", 0)))
		if _mode == "inbox":
			_refresh()


func _on_phone_info(data: Variant) -> void:
	if data is Dictionary:
		_phone = data
		if _mode == "phone":
			_refresh()


func _on_phone_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	if String((data as Dictionary).get("action", "")) == "snap_start":
		_snap_armed = false
		_status = String((data as Dictionary).get("reason", ""))
		_refresh()
		return
	if String((data as Dictionary).get("action", "")) != "snap":
		return
	_snap_armed = false
	_status = String((data as Dictionary).get("reason", ""))
	if bool((data as Dictionary).get("ok", false)):
		_threads = []
		_line = ""
		_thread = {}
		_mode = "inbox"   # the phone is gone: parts/phone_item.gd closes the phone menu
	else:
		_notify(_status, 2)
	_refresh()


func _set_unread(count: int) -> void:
	count = maxi(count, 0)
	if count != _unread:
		_unread = count
		unread_changed.emit(count)


# ------------------------------------------------------------------ actions

func _ask_threads() -> void:
	if net.feature_on(FEATURE):
		net.request("text_threads", {})


func _open_with(who: String) -> void:
	_stop_typing()
	_status = hood.t("Opening...")
	_draft = ""
	if not net.feature_on(FEATURE) or not net.request("text_thread", {"with": who}):
		_status = hood.t("Text messages are off on this server.")
	_refresh()


func _new_text() -> void:
	_stop_typing()
	_mode = "new"
	_status = ""
	_draft = ""
	net.request("text_contacts", {})
	_refresh()


func _my_phone() -> void:
	_stop_typing()
	_phone_direct = false
	_mode = "phone"
	_status = ""
	_snap_armed = false
	_phone = {}
	net.request("phone_info", {})
	_refresh()


func _save_contact() -> void:
	if _thread.is_empty():
		return
	_stop_typing()
	_mode = "save"
	_status = ""
	_draft = String(_thread.get("name", "")) if bool(_thread.get("saved", false)) else ""
	_refresh()


func _forget_contact() -> void:
	net.request("text_contact", {"with": String(_thread.get("with", "")), "name": ""})


func _submit() -> void:
	var text := _draft.strip_edges()
	match _mode:
		"new":
			if text != "":
				_open_with(text.left(TO_MAX))
		"save":
			if text != "":
				net.request("text_contact", {"with": String(_thread.get("with", "")), "name": text.left(CONTACT_NAME_MAX)})
		"thread":
			if text == "" or _thread.is_empty():
				return
			if not net.request("text_send", {"to": String(_thread.get("with", "")), "body": text}):
				_status = hood.t("Not connected to an RP server.")
				_refresh_status()
				return
			_status = hood.t("Sending...")
			_refresh_status()


func _toggle_block() -> void:
	if _thread.is_empty():
		return
	net.request("text_block", {"with": String(_thread.get("with", "")), "blocked": not bool(_thread.get("blocked", false))})


func _open_counter() -> void:
	var counter = Engine.get_meta(&"hood_rp_phone_item") if Engine.has_meta(&"hood_rp_phone_item") else null
	if counter != null and is_instance_valid(counter):
		counter.open_counter()


func _snap() -> void:
	if not _snap_armed:
		_snap_armed = true
		_status = hood.t("Sure? Tap again to snap this phone. Its contacts, Recent and texts are wiped and its number goes out of service for good. It takes a few seconds; getting hit stops you.")
		_refresh()
		return
	_snap_armed = false
	_status = hood.t("Snapping...")
	if not net.request("phone_snap", {}):
		_status = hood.t("Not connected to an RP server.")
	_refresh()


# ------------------------------------------------------------------ drawing

func _refresh() -> void:
	_pages = _pages.filter(func(entry: Dictionary) -> bool: return is_instance_valid(entry["page"]))
	for entry: Dictionary in _pages:
		_fill(entry)


func _refresh_status() -> void:
	for entry: Dictionary in _pages:
		if is_instance_valid(entry["status"]):
			(entry["status"] as Label).text = _status


func _page_visible() -> bool:
	for entry: Dictionary in _pages:
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return true
	return false


func _fill(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var status: Label = entry["status"]
	var title: Label = entry["title"]
	var compose: Control = entry["compose"]
	title.text = "TEXTS"
	if not net.feature_on(FEATURE):
		compose.visible = false
		status.text = hood.t("Text messages are off on this server.")
		_stop_typing()
		return
	match _mode:
		"thread":
			title.text = String(_thread.get("name", "")).to_upper()
			var number := String(_thread.get("with", ""))
			status.text = _status if _status != "" else (number if number != String(_thread.get("name", "")) else "")
			_fill_thread(entry)
		"new":
			title.text = "NEW TEXT"
			status.text = _status if _status != "" else hood.t("Pick a contact, or type a number or a name.")
			_fill_new(entry)
		"save":
			title.text = "SAVE CONTACT"
			status.text = _status if _status != "" else hood.t("Save %s as:") % String(_thread.get("with", ""))
			_fill_save(entry)
		"phone":
			title.text = "MY PHONE"
			status.text = _status
			_fill_phone(entry)
		_:
			var head: String = hood.t("Your number: %s") % _line if _line != "" else hood.t("Your texts.")
			if _unread > 0:
				head += "  " + hood.t("%d unread.") % _unread
			status.text = _status if _status != "" else head
			_fill_inbox(entry)
	var has_box := _has_box()
	# set only when it changes: hiding the row each redraw would flicker it
	if compose.visible != has_box:
		compose.visible = has_box
	if not has_box and _typing():
		_stop_typing()
	match _mode:
		"new":
			(entry["send"] as Button).text = hood.t("Open")
		"save":
			(entry["send"] as Button).text = hood.t("Save")
		_:
			(entry["send"] as Button).text = hood.t("Send")
	_show_draft()


## The inbox: New text, My phone, then one row per conversation, newest first.
func _fill_inbox(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	list.add_child(_Row.make(ui, &"contact", hood.t("New text"), hood.t("To a number or a contact"), "+", CHIP_ONLINE,
		_new_text))
	list.add_child(_Row.make(ui, &"contact", hood.t("My phone"), hood.t("Your number, snap this phone"),
		_line if _line != "" else "###", CHIP_TIME, _my_phone))
	_inbox_rows = [hood.t("New text"), hood.t("My phone")]
	var shown := 0
	for row: Dictionary in _threads:
		if String(row.get("with", "")) == KASTEL_LINE:
			continue   # Contacts > KASTEL Network
		var last: Dictionary = row.get("last", {}) if row.get("last") is Dictionary else {}
		var line := String(last.get("body", ""))
		if bool(last.get("mine", false)):
			line = hood.t("You: %s") % line
		var unread := int(row.get("unread", 0))
		var chip: String = hood.t("%d NEW") % unread if unread > 0 else _clock(int(last.get("gt", 0)))
		var color := CHIP_NEW if unread > 0 else CHIP_TIME
		if bool(row.get("out", false)):
			chip = hood.t("OFF")
			color = CHIP_BAD
		list.add_child(_Row.make(ui, &"messages", String(row.get("name", "?")), line, chip, color,
			_open_with.bind(String(row.get("with", "")))))
		_inbox_rows.append(String(row.get("name", "?")))
		shown += 1
	if shown == 0:
		var none: Label = ui.label(hood.t("No texts yet."), 14, true)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(none)


## Someone to text: this phone's contacts, then (while intros are off) everyone in the city.
func _fill_new(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	for row: Dictionary in _contacts:
		var out := bool(row.get("out", false))
		list.add_child(_Row.make(ui, &"person", String(row.get("name", "")), String(row.get("number", "")),
			hood.t("OFF") if out else hood.t("TEXT"), CHIP_BAD if out else CHIP_ONLINE,
			_open_with.bind(String(row.get("number", "")))))
	var people: Array = []
	if not net.feature_on("intros"):
		var names: Variant = net.shared("names", {})
		var mine := str(multiplayer.get_unique_id())
		if names is Dictionary:
			for peer: Variant in names:
				if str(peer) != mine and String((names as Dictionary)[peer]) != "":
					people.append(String((names as Dictionary)[peer]))
		people.sort()
	for person: String in people:
		list.add_child(_Row.make(ui, &"person", person, hood.t("In the city now"), hood.t("TEXT"), CHIP_ONLINE,
			_open_with.bind(person)))
	if _contacts.is_empty() and people.is_empty():
		var none: Label = ui.label(hood.t("No contacts yet. Type a number below."), 13, true)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(none)


func _fill_save(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	if bool(_thread.get("saved", false)):
		list.add_child(ui.button(hood.t("Forget this contact"), _forget_contact))


## My phone: the number of the phone in your hand, your own number (### once snapped), and Snap.
func _fill_phone(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	if _phone.is_empty():
		list.add_child(ui.label(hood.t("Checking..."), 13, true))
		return
	var in_hand := String(_phone.get("in_hand", ""))
	var own := String(_phone.get("own", ""))
	list.add_child(ui.big(in_hand if in_hand != "" else hood.t("NO SERVICE")))
	var note: Label = ui.label(hood.t("This phone's number.") if in_hand != "" else hood.t("This phone has no service."), 13, true)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(note)
	var is_mine := bool(_phone.get("mine", true))
	if not is_mine:
		var whose: Label = ui.label(hood.t("This is %s's phone.") % String(_phone.get("owner_name", "")), 13, true)
		whose.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(whose)
	if own != "" and own != in_hand:
		var mine: Label = ui.label(hood.t("Your own number: %s") % own, 13, true)
		mine.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(mine)
	if bool(_phone.get("feature", false)):
		var price := int(_phone.get("price", 0))
		var how: Label = ui.label(hood.t("Snapping breaks your phone and wipes it: its saved numbers, blocks, Recent and texts are gone, and its number goes out of service for good. You keep a fried phone that still shows the old number. It takes a few seconds, and getting hit stops it. A new phone costs $%d at the bank or a hardware store, with a new number and a clean start.") % price, 12, true)
		list.add_child(how)
		if in_hand != "" and is_mine:
			list.add_child(_Row.make(ui, &"contact", hood.t("SNAP PHONE"), in_hand,
				hood.t("SURE?") if _snap_armed else hood.t("SNAP"), CHIP_BAD, _snap))
		# holding only a dead or someone else's phone: the Phone counter (parts/phone_item.gd) gets you your own
		if String(_phone.get("own_state", "")) in ["first", "lost", "snapped", "none"]:
			list.add_child(_Row.make(ui, &"contact", hood.t("Get your own phone"),
				hood.t("First one free, then at the bank or a hardware store"), "+", CHIP_ONLINE, _open_counter))


## One conversation: bubbles, yours on the right in the phone's light fill, theirs on the left outlined.
func _fill_thread(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var msgs: Array = _thread.get("msgs", []) if _thread.get("msgs") is Array else []
	if msgs.is_empty():
		var none: Label = ui.label(hood.t("No texts yet. Say hello."), 13, true)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(none)
	for msg: Variant in msgs:
		if msg is Dictionary:
			list.add_child(_bubble(phone, msg))
	if bool(_thread.get("out", false)):
		var gone: Label = ui.label(hood.t("This number is out of service."), 12, true)
		gone.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(gone)
	var blocked := bool(_thread.get("blocked", false))
	if blocked:
		var note: Label = ui.label(hood.t("You blocked this number."), 12, true)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(note)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	buttons.add_child(ui.button(hood.t("Rename") if bool(_thread.get("saved", false)) else hood.t("Save number"),
		_save_contact))
	buttons.add_child(ui.button(hood.t("Unblock") if blocked else hood.t("Block"), _toggle_block))
	list.add_child(buttons)


func _bubble(phone, msg: Dictionary) -> Control:
	var mine := bool(msg.get("mine", false))
	var box := PanelContainer.new()
	var sb: StyleBoxFlat = phone._phone_box(BUBBLE_MINE if mine else BUBBLE_THEIRS, PhoneWindow.OUTLINE)
	sb.set_border_width_all(1 if not mine else 0)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	box.add_theme_stylebox_override("panel", sb)
	box.size_flags_horizontal = Control.SIZE_SHRINK_END if mine else Control.SIZE_SHRINK_BEGIN
	box.custom_minimum_size = Vector2(0, 0)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	box.add_child(col)
	var body: Label = phone._mono_label(String(msg.get("body", "")), 13, Color.BLACK if mine else PhoneWindow.FG)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	body.custom_minimum_size = Vector2(minf(13.0 * 0.62 * String(msg.get("body", "")).length() + 4.0, 220.0), 0)
	col.add_child(body)
	var when: Label = phone._mono_label(_clock(int(msg.get("gt", 0))), 10, Color(0.25, 0.25, 0.22) if mine else PhoneWindow.DIM)
	when.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(when)
	return box


func _scroll_to_end() -> void:
	await get_tree().process_frame
	for entry: Dictionary in _pages:
		var scroll: Variant = entry.get("scroll")
		if is_instance_valid(scroll):
			(scroll as ScrollContainer).scroll_vertical = int((scroll as ScrollContainer).get_v_scroll_bar().max_value)


## Game seconds -> "Day 3 14:05" style, short: "D3 14:05". Today's texts show only the time.
func _clock(game_seconds: int) -> String:
	if game_seconds <= 0:
		return ""
	var day := game_seconds / 86400 + 1
	var minutes := (game_seconds % 86400) / 60
	var hm := "%02d:%02d" % [minutes / 60, minutes % 60]
	var today := int(GameState.clock()) + 1
	return hm if day == today else "D%d %s" % [day, hm]
