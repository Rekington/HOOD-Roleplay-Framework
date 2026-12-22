extends Node
## The bankers on this client (I3, Rekington 2026-12-12). MIT License, Copyright (c) 2026 Rekington.
## Docs: docs/vault_bank.md "Talking to the bankers". Server: hood_rp_server modules/banker_talk.gd,
## data/banker_lines.gd.
##
## The bank clerk and the Lucky 14 cashiers talk in the game's own chat box (the dialogue window the shops use): the
## server sends the lines and the buttons, and picks up the answers itself. Before I3 this file drew a list window of
## entries (banker_open {kind}); that window is gone. What is left on the client:
##   - The teller's amount window: after DEPOSIT or WITHDRAW at the clerk's counter the server sends
##     teller_amount {dir, pocket, vault}. You type the amount (or ALL) and confirm; the client sends
##     bank_move {dir, amount, req, via: "teller"} and the server checks everything again (at the counter, the cash,
##     the vault, room in your pockets). The window closes when the server's bank_state says money moved (move.ok for
##     our req), else it shows the server's reason and stays open.
##   - banker_run {what: "shares"}: the clerk's SHOW THE MARKET opens Stocks and Shares (views/shares.gd).
##   - banker_run {what: "licences"}: the clerk's SHOW THE LICENCES opens the phone on Services, Careers
##     (views/stats.gd open_careers). banker_run {what: "kastel", screen}: the cashier's TRADE COINS and TRADE STOCKS
##     open the phone on the KASTEL Network app at "crypto" or "stocks" (views/darkweb.gd open_screen). J62: nobody
##     is told to open an app; the banker opens it.
##   - banker_lines_state: the tree a banker would offer you (the tester reads it with lines(kind)).
##
## Hooks: Engine.get_meta(&"hood_rp_banker") is this node.
##   ask_lines(kind)          banker_lines {kind}; lines(kind) -> Dictionary, the last answer ({} until one came)
##   amount_open() -> bool    the amount window is open; amount_dir() -> String
##
## Game pieces used: UITheme (make_label, apply_item_button, font_title, FONT_*, TEXT_*, ACCENT_BRIGHT), JuicyButton,
## UIManager.find_window, GameState.format_money; the loader's hood.ui.window / open / close / rule / toast.

const WINDOW := &"hood_rp_teller"
const META := &"hood_rp_banker"
const TITLES := {"deposit": "DEPOSIT", "withdraw": "WITHDRAW"}
const MAX_DIGITS := 9
const WAIT_MS := 6000

var hood
var net: Node
var _lines := {}        # kind -> last banker_lines_state
var _dir := ""
var _pocket := 0
var _vault := 0
var _req := 0
var _pending := 0
var _sent_at := 0
var _box: VBoxContainer
var _field: LineEdit
var _status: Label
var _confirm: Button


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Bank clerk", _build, {"width": 380, "on_open": func(_w: Node) -> void: _refresh()})
	net.on("teller_amount", _on_amount)
	net.on("banker_run", _on_run)
	net.on("banker_lines_state", func(d: Variant) -> void:
		if d is Dictionary:
			_lines[String((d as Dictionary).get("kind", ""))] = (d as Dictionary).duplicate(true))
	net.on("bank_state", _on_bank_state)
	net.active_changed.connect(func(on: bool) -> void:
		_lines = {}
		_pending = 0
		if not on:
			hood.ui.close(WINDOW))
	set_process(false)


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ hooks

func ask_lines(kind: String) -> bool:
	_lines.erase(kind)
	return net.request("banker_lines", {"kind": kind})


func lines(kind: String) -> Dictionary:
	return _lines.get(kind, {})


func amount_open() -> bool:
	var w = UIManager.find_window(WINDOW)
	return w != null and w.is_open


func amount_dir() -> String:
	return _dir


# ------------------------------------------------------------------ server messages

func _on_amount(data: Variant) -> void:
	if not data is Dictionary or not net.active:
		return
	var d: Dictionary = data
	var dir := String(d.get("dir", ""))
	if not TITLES.has(dir):
		return
	_dir = dir
	_pocket = int(d.get("pocket", 0))
	_vault = int(d.get("vault", 0))
	_pending = 0
	if amount_open():
		_refresh()
	else:
		hood.ui.open(WINDOW)


func _on_run(data: Variant) -> void:
	if not data is Dictionary or not net.active:
		return
	if String((data as Dictionary).get("what", "")) == "shares":
		var shares = Engine.get_meta(&"hood_rp_shares") if Engine.has_meta(&"hood_rp_shares") else null
		if shares != null and shares.has_method(&"ask_open"):
			shares.ask_open()   # views/shares.gd: stocks_open, the window opens on the answer
		else:
			net.request("stocks_open", {})
		return
	var what := String((data as Dictionary).get("what", ""))
	if what == "licences" or what == "kastel":
		_open_phone(what, String((data as Dictionary).get("screen", "")))


## The phone, then the page a banker opened for you: Services on Careers, or the KASTEL Network app on a screen. The
## talk window closes first (a few frames); the phone's own gate (parts/phone_item.gd) still decides.
func _open_phone(what: String, screen: String) -> void:
	for i in 3:
		await get_tree().process_frame
	var phone: Object = UIManager.find_window(&"phone")
	if phone == null:
		return
	if not bool(phone.get(&"is_open")):
		UIManager.open(&"phone")
		for i in 3:
			await get_tree().process_frame
	if not bool(phone.get(&"is_open")):
		return
	if what == "licences":
		var services: Object = Engine.get_meta(&"hood_rp_services") if Engine.has_meta(&"hood_rp_services") else null
		if services != null and services.has_method(&"open_careers"):
			services.call(&"open_careers", phone, "")
	else:
		var app: Object = Engine.get_meta(&"hood_rp_darkweb") if Engine.has_meta(&"hood_rp_darkweb") else null
		if app != null and app.has_method(&"open_screen"):
			app.call(&"open_screen", phone, screen)


func _on_bank_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if bool(d.get("ok", false)):
		_pocket = int(d.get("pocket", _pocket))
		_vault = int(d.get("vault", _vault))
	var move: Variant = d.get("move", null)
	if not move is Dictionary or _pending == 0 or int((move as Dictionary).get("req", 0)) != _pending:
		if amount_open():
			_refresh_numbers()
		return
	_pending = 0
	set_process(false)
	if bool((move as Dictionary).get("ok", false)):
		hood.ui.close(WINDOW)   # the server's alert says how much moved
		return
	_refresh()
	_say(String((move as Dictionary).get("reason", "")))


func _process(_delta: float) -> void:
	if _pending != 0 and Time.get_ticks_msec() - _sent_at > WAIT_MS:
		_pending = 0
		set_process(false)
		_refresh()
		_say(hood.t("The bank didn't answer. Try again."))


# ------------------------------------------------------------------ the amount window

func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 0)
	var who: String = hood.t("Bank clerk")
	head.add_child(_label(who.to_upper(), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	head.add_child(_label(hood.t(String(TITLES.get(_dir, ""))), UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true))
	_box.add_child(head)
	_status = _label("", UITheme.FONT_MD, UITheme.TEXT_MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(320, 0)
	_box.add_child(_status)
	_field = LineEdit.new()
	_field.max_length = MAX_DIGITS
	_field.placeholder_text = hood.t("Amount in dollars")
	_field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_field.add_theme_font_override("font", UITheme.font_title())
	_field.add_theme_font_size_override("font_size", UITheme.FONT_LG)
	_field.text_changed.connect(_on_text)
	_field.text_submitted.connect(func(_t: String) -> void: _send())
	_box.add_child(_field)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var all := _button(hood.t("ALL"))
	all.pressed.connect(func() -> void:
		_field.text = str(_most())
		_on_text(_field.text))
	row.add_child(all)
	_confirm = _button(hood.t(String(TITLES.get(_dir, "OK"))))
	_confirm.pressed.connect(_send)
	row.add_child(_confirm)
	_box.add_child(row)
	_box.add_child(hood.ui.rule())
	var bye := _button(hood.t("CANCEL"))
	bye.pressed.connect(func() -> void: hood.ui.close(WINDOW))
	_box.add_child(bye)
	_refresh_numbers()
	_field.grab_focus.call_deferred()


func _refresh_numbers() -> void:
	if not is_instance_valid(_status):
		return
	var fmt: String = hood.t("Cash on you %s. In your vault %s.")
	_status.text = fmt % [GameState.format_money(_pocket),
		GameState.format_money(_vault)]
	_on_text(_field.text if is_instance_valid(_field) else "")


## The most this move can be: the cash on you for a deposit, the vault for a withdraw (the server checks again).
func _most() -> int:
	return maxi(0, _pocket if _dir == "deposit" else _vault)


func _amount() -> int:
	if not is_instance_valid(_field):
		return 0
	var digits := ""
	for ch: String in _field.text:
		if ch >= "0" and ch <= "9":
			digits += ch
	return int(digits) if digits != "" else 0


func _on_text(text: String) -> void:
	if not is_instance_valid(_field):
		return
	var digits := ""
	for ch: String in text:
		if ch >= "0" and ch <= "9":
			digits += ch
	if digits != text:
		_field.text = digits
		_field.caret_column = digits.length()
	if is_instance_valid(_confirm):
		_confirm.disabled = _amount() <= 0 or _pending != 0


func _send() -> void:
	var amount := _amount()
	if amount <= 0 or _pending != 0 or not TITLES.has(_dir):
		return
	_req += 1
	if not net.request("bank_move", {"dir": _dir, "amount": amount, "req": _req, "via": "teller"}):
		_say(hood.t("The bank didn't answer. Try again."))
		return
	_pending = _req
	_sent_at = Time.get_ticks_msec()
	set_process(true)
	if is_instance_valid(_confirm):
		_confirm.disabled = true
	_say(hood.t("One moment..."))


func _say(text: String) -> void:
	if is_instance_valid(_status) and text != "":
		_status.text = text


func _button(text: String) -> Button:
	var b := JuicyButton.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 38)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.apply_item_button(b)
	b.add_theme_font_override("font", UITheme.font_title())
	b.add_theme_font_size_override("font_size", UITheme.FONT_MD)
	b.add_theme_color_override("font_disabled_color", UITheme.TEXT_MUTED)
	return b


func _label(text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
