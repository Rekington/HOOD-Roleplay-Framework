extends Node
## ID card window (cycle 3b). F7 opens your own card; SHOW asks the server to show it to the nearest player
## (card_show). A card someone shows you (card_seen) opens the same window with their card and no SHOW button.
## The card is only what the server sent: your own comes in char_result, other people's in card_seen.
## With descriptions on (feature `intros`, docs/intros.md) your own card also shows how strangers see you; you edit
## it in one place only, the HOOD RP menu (F5, ME, views/main_menu.gd), which also links here with open_own().
## Showing your card also tells the one who sees it your name (the server does that). Shaking hands, and showing the
## card to the one player you look at, are on the Z radial (views/interact.gd).
## Other views: Engine.get_meta(&"hood_rp_id_card").open_own().
##
## Licence card (J2b, docs/id_card.md): LICENCES under your own card asks the server for it (licence_card_get ->
## licence_card) and opens it in its own window, the same card look: your name, each legal licence (weapon line and
## jobs) with its level, issued by the bank. SHOW there sends licence_show (nearest player within 3 m; Z, SHOW
## LICENCES aims it). A licence card someone shows you (licence_seen) opens that window with no SHOW button. The rows
## are only what the server sent; the illegal line is never on it (server modules/careers.gd licence_card).
## M29: a held LSSMD certificate is a row of kind "certificate" there, captioned CERTIFICATE, with no level.
##
## Game and loader pieces used:
## - hood.ui.window / open / close (loader api/ui.gd). The card inside is drawn with the game's own style pieces:
##   UITheme colours, fonts, inset and primary button (ui/ui_theme.gd), UIFrameBox (ui/ui_frame_box.gd) for the
##   frame, brackets and title bar, JuicyButton (ui/juicy_button.gd) for SHOW with the game's sounds.
## - UIManager.gameplay_has_focus(), UIManager.is_chat_composing(), UIManager.has_blocking_window() and
##   UIManager.find_window() (autoload/ui_manager.gd), so F7 does nothing while typing or in another window.
## - The game binds no action to F7 (GameConfig.DEFAULT_KEYS, autoload/game_config.gd); the loader uses F8, F10
##   and V, its admin panel F9. F6 is free (the vault opens at the bank clerk since 2026-12-10), F5 the HOOD RP menu on
##   ME and Z the RP actions radial (views/interact.gd).

const WINDOW := &"hood_rp_id_card"
const ACTION := &"hood_rp_id_card"   # F7 by default (parts/binds.gd, rebindable)
const LIC_WINDOW := &"hood_rp_licence_card"

var hood
var net: Node
var _mine := {}             # our own card, {} until the server sends it
var _shown := {}            # the card in the window
var _shown_from := ""       # "" = it is ours
var _box: VBoxContainer
var _desc_text := ""        # our description sentence, from intro_self ("" = none yet)
var _desc_short := ""       # what strangers see as our name
var _lic_box: VBoxContainer
var _lic_shown := {}        # the licence card in its window: {card, licences, issuer}
var _lic_from := ""         # "" = it is ours


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	hood.ui.window(WINDOW, "ID card", _build, {"width": 460, "on_open": _on_open})
	hood.ui.window(LIC_WINDOW, "Licences", _lic_build, {"width": 460, "on_open": _lic_on_open})
	net.on("char_result", _on_char_result)
	net.on("card_seen", _on_card_seen)
	net.on("licence_card", _on_licence_card)
	net.on("licence_seen", _on_licence_seen)
	net.on("intro_self", _on_intro_self)
	net.active_changed.connect(_on_active_changed)
	Engine.set_meta(&"hood_rp_id_card", self)


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_id_card") and Engine.get_meta(&"hood_rp_id_card") == self:
		Engine.remove_meta(&"hood_rp_id_card")


## Open your own card (F7 does the same), or say you have none yet.
func open_own() -> void:
	if _mine.is_empty():
		hood.ui.toast("You have no ID card yet.", 2)
		return
	_open(_mine, "")


func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_refresh()


func _on_active_changed(on: bool) -> void:
	if not on:
		_mine = {}
		_desc_text = ""
		_desc_short = ""
		_lic_shown = {}
		hood.ui.close(WINDOW)
		hood.ui.close(LIC_WINDOW)


func _unhandled_input(event: InputEvent) -> void:
	if not net.active or not InputMap.has_action(ACTION) or not event.is_action_pressed(ACTION):
		return
	var w = UIManager.find_window(WINDOW)
	if w != null and w.is_open:
		hood.ui.close(WINDOW)
		get_viewport().set_input_as_handled()
		return
	if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus():
		return
	get_viewport().set_input_as_handled()
	open_own()


# ------------------------------------------------------------------ server messages

func _on_char_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	if bool(data.get("ok", false)) and data.get("card") is Dictionary:
		_mine = data["card"]
		hood.log_info("own ID card: %s" % _mine.get("number", "?"), "hood_rp")
		if _shown_from == "" and _is_open():
			_open(_mine, "")   # an admin changed it while we look at it
	elif bool(data.get("need", false)):
		_mine = {}


func _on_intro_self(data: Variant) -> void:
	if not data is Dictionary:
		return
	_desc_text = String(data.get("text", ""))
	_desc_short = String(data.get("short", ""))
	if _shown_from == "" and _is_open():
		_refresh()


func _on_card_seen(data: Variant) -> void:
	if not data is Dictionary or not data.get("card") is Dictionary:
		return
	var from := String(data.get("from_name", ""))
	if from == "":
		from = "Someone"
	var card: Dictionary = data["card"]
	hood.log_info("card_seen from %s: %s" % [from, card.get("number", "?")], "hood_rp")
	if UIManager.has_blocking_window() and not _is_open():
		hood.ui.toast("%s tried to show you their ID card." % from, 0)
		return
	hood.ui.toast("%s shows you their ID card." % from, 0)
	_open(card, from)


# ------------------------------------------------------------------ the window

func _open(card: Dictionary, from: String) -> void:
	_shown = card
	_shown_from = from
	if _is_open():
		_refresh()
	else:
		hood.ui.open(WINDOW)


func _is_open() -> bool:
	var w = UIManager.find_window(WINDOW)
	return w != null and w.is_open


func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var c := _shown
	if _shown_from != "":
		var by: String = hood.t("Shown to you by %s")
		_box.add_child(_label(by % _shown_from, UITheme.FONT_MD, UITheme.TEXT_DIM))
	_box.add_child(_card(c))
	if _shown_from == "":
		var hint: String = hood.t("SHOW holds your card out to the nearest player, within 3 m. Z aims it at the one you look at.")
		var h := _label(hint, UITheme.FONT_SM, UITheme.TEXT_DIM)
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_box.add_child(h)
		if net.feature_on("intros"):
			_box.add_child(_description())
		var buttons := HBoxContainer.new()
		buttons.add_theme_constant_override("separation", 12)
		buttons.add_child(_show_button())
		if net.feature_on("careers"):
			buttons.add_child(_button("LICENCES", _ask_licences, false))
		_box.add_child(buttons)


## The card itself: the game's window frame (UIFrameBox, as UITheme.window_style) with corner brackets
## (as UITheme.slot_box), the name in a title bar (UITheme TITLE_BAR colours), two columns of caption/value
## pairs (as the hub's _stat_pair) and the card number in an inset strip (UITheme.inset).
func _card(c: Dictionary) -> Control:
	var parts := _frame("Identity card", "%s %s" % [c.get("first", "?"), c.get("last", "?")])
	var rows: VBoxContainer = parts[1]
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	rows.add_child(cols)
	var left := _column(cols)
	var right := _column(cols)
	left.add_child(_field("Born", _born_text(String(c.get("born", "")))))
	right.add_child(_field("Nationality", String(c.get("nationality", "?"))))
	left.add_child(_field("Height", "%d cm" % int(c.get("height", 0))))
	right.add_child(_field("Issued", _issued_text(int(c.get("created", 0)))))
	rows.add_child(_strip("Card number", _number_text(String(c.get("number", "")))))
	return parts[0]


## The card frame both cards share: [card, rows]. `kind` goes small over the holder's name in the title bar; the
## caller fills `rows` (the body).
func _frame(kind: String, holder: String) -> Array:
	var frame := UIFrameBox.new()
	frame.top_color = UITheme.WINDOW_TOP
	frame.bottom_color = UITheme.WINDOW_BOTTOM
	frame.border_color = UITheme.BORDER_LIT
	frame.border_width = 1
	frame.bracket_color = UITheme.BRACKET
	frame.bracket_length = 10.0
	frame.bracket_width = 2.0
	frame.set_content_margin_all(1)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", frame)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	card.add_child(col)

	# title bar: the holder's name
	var bar_box := UIFrameBox.new()
	bar_box.top_color = UITheme.TITLE_BAR_TOP
	bar_box.bottom_color = UITheme.TITLE_BAR_BOTTOM
	bar_box.content_margin_left = UITheme.PAD_X
	bar_box.content_margin_right = UITheme.PAD_X
	bar_box.content_margin_top = 8
	bar_box.content_margin_bottom = 8
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", bar_box)
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", -2)
	var kind_t: String = hood.t(kind)
	head.add_child(_label(kind_t.to_upper(), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	head.add_child(_label(holder.to_upper(), UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true))
	bar.add_child(head)
	col.add_child(bar)
	var line := ColorRect.new()
	line.color = UITheme.TITLE_BAR_LINE
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(line)

	# body: filled by the caller
	var body := MarginContainer.new()
	body.add_theme_constant_override("margin_left", UITheme.PAD_X)
	body.add_theme_constant_override("margin_right", UITheme.PAD_X)
	body.add_theme_constant_override("margin_top", UITheme.PAD_Y)
	body.add_theme_constant_override("margin_bottom", UITheme.PAD_Y)
	col.add_child(body)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 14)
	body.add_child(rows)
	return [card, rows]


## Caption on the left, a big value on the right, in an inset strip (UITheme.inset): the card number, the issuer.
func _strip(caption: String, value: String) -> Control:
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", UITheme.inset(10))
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 12)
	strip.add_child(srow)
	var cap: String = hood.t(caption)
	var cap_l := _label(cap.to_upper(), UITheme.FONT_SM, UITheme.TEXT_MUTED, true)
	cap_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	srow.add_child(cap_l)
	var val := _label(value, UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true)
	val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	srow.add_child(val)
	return strip


func _column(parent: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_stretch_ratio = 1.0
	parent.add_child(v)
	return v


## Caption over value, like the hub's stat pairs (small muted title-font caption, value under it).
func _field(caption: String, value: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap: String = hood.t(caption)
	box.add_child(_label(cap.to_upper(), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	box.add_child(_label(value, UITheme.FONT_MD, UITheme.TEXT, true))
	return box


## A label in the game's own fonts (UITheme.make_label). No wrapping: inside the card's columns a wrapping label
## gets no width and breaks after every letter. Server values are never machine-translated.
func _label(text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## SHOW as the game's primary button (JuicyButton + UITheme.apply_primary_button, as the hub's _button):
## the game's own hover and click sounds come with JuicyButton.
func _show_button() -> Button:
	return _button("SHOW", _show_card, true)


## A JuicyButton in the game's look: primary (SHOW) or the text button style (UITheme.apply_text_button).
func _button(text: String, on_press: Callable, primary: bool) -> Button:
	var b := JuicyButton.new()
	var t: String = hood.t(text)
	b.text = t
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.custom_minimum_size = Vector2(140 if primary else 0, 32)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_override("font", UITheme.font_title())
	b.add_theme_font_size_override("font_size", UITheme.FONT_MD)
	if primary:
		UITheme.apply_primary_button(b)
	else:
		UITheme.apply_text_button(b, UITheme.FONT_MD)
	b.add_theme_stylebox_override("focus", UITheme.empty())
	b.pressed.connect(on_press)
	return b


## How strangers see you: the description sentence (wrapping, in an inset like the number strip), or "???".
func _description() -> Control:
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", UITheme.inset(10))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	strip.add_child(col)
	var cap: String = hood.t("Strangers see you as")
	col.add_child(_label(cap.to_upper(), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	var text := _desc_text if _desc_text != "" else "???"
	var l := _label(text, UITheme.FONT_MD, UITheme.ACCENT_BRIGHT if _desc_text != "" else UITheme.TEXT_DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(380, 0)   # a wrapping label needs a width of its own (see _label)
	col.add_child(l)
	if _desc_text == "":
		var hint: String = hood.t("Nobody knows your name until you shake hands or show your card. Add a description in the HOOD RP menu (F5), ME, so they see more than ???.")
		var h := _label(hint, UITheme.FONT_SM, UITheme.TEXT_DIM)
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.custom_minimum_size = Vector2(380, 0)
		col.add_child(h)
	return strip


func _show_card() -> void:
	if net.request("card_show", {}):
		hood.log_info("card_show sent", "hood_rp")
		hood.ui.close(WINDOW)


# ------------------------------------------------------------------ licence card (J2b)

func _ask_licences() -> void:
	if net.request("licence_card_get", {}):
		hood.log_info("licence_card_get sent", "hood_rp")


## Our own licence card, asked for with LICENCES.
func _on_licence_card(data: Variant) -> void:
	if not data is Dictionary:
		return
	if not bool(data.get("ok", false)):
		hood.ui.toast(String(data.get("reason", "No licence card.")), 2)
		return
	hood.log_info("own licence card: %d licence(s)" % (data.get("licences", []) as Array).size(), "hood_rp")
	_lic_open(data, "")


func _on_licence_seen(data: Variant) -> void:
	if not data is Dictionary or not data.get("card") is Dictionary or not data.get("licences") is Array:
		return
	var from := String(data.get("from_name", ""))
	if from == "":
		from = "Someone"
	hood.log_info("licence_seen from %s: %d licence(s)" % [from, (data["licences"] as Array).size()], "hood_rp")
	if UIManager.has_blocking_window() and not _lic_is_open():
		hood.ui.toast("%s tried to show you their licences." % from, 0)
		return
	hood.ui.toast("%s shows you their licences." % from, 0)
	_lic_open(data, from)


func _lic_build(box: VBoxContainer, _w: Node) -> void:
	_lic_box = box


func _lic_on_open(_w: Node) -> void:
	_lic_refresh()


func _lic_open(data: Dictionary, from: String) -> void:
	_lic_shown = data
	_lic_from = from
	if from == "" and _is_open():
		hood.ui.close(WINDOW)   # LICENCES under our own ID card: the licence card takes its place
	if _lic_is_open():
		_lic_refresh()
	else:
		hood.ui.open(LIC_WINDOW)


func _lic_is_open() -> bool:
	var w = UIManager.find_window(LIC_WINDOW)
	return w != null and w.is_open


func _lic_refresh() -> void:
	if not is_instance_valid(_lic_box):
		return
	for child in _lic_box.get_children():
		_lic_box.remove_child(child)
		child.queue_free()
	if _lic_from != "":
		var by: String = hood.t("Shown to you by %s")
		_lic_box.add_child(_label(by % _lic_from, UITheme.FONT_MD, UITheme.TEXT_DIM))
	_lic_box.add_child(_licence_card(_lic_shown))
	if _lic_from == "":
		var hint: String = hood.t("SHOW holds your licences out to the nearest player, within 3 m. Z aims it at the one you look at.")
		var h := _label(hint, UITheme.FONT_SM, UITheme.TEXT_DIM)
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_lic_box.add_child(h)
		_lic_box.add_child(_button("SHOW", _show_licences, true))


## The licence card: the ID card's frame, the holder's name in the title bar, a row per licence (title on the left,
## LEVEL n on the right, SUSPENDED or REVOKED under a licence that is not valid), the card number and the issuer.
func _licence_card(d: Dictionary) -> Control:
	var c: Dictionary = d.get("card", {}) if d.get("card") is Dictionary else {}
	var parts := _frame("Licence card", "%s %s" % [c.get("first", "?"), c.get("last", "?")])
	var rows: VBoxContainer = parts[1]
	var list: Array = d.get("licences", []) if d.get("licences") is Array else []
	if list.is_empty():
		var none: String = hood.t("No licences held.")
		rows.add_child(_label(none, UITheme.FONT_MD, UITheme.TEXT_DIM, true))
	for row: Variant in list:
		if row is Dictionary:
			rows.add_child(_licence_row(row))
	rows.add_child(_strip("Card number", _number_text(String(c.get("number", "")))))
	rows.add_child(_strip("Issued by", String(d.get("issuer", ""))))
	return parts[0]


func _licence_row(r: Dictionary) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var state := String(r.get("state", "valid"))
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kind := String(r.get("kind", ""))
	var cap: String = hood.t("Weapon licence" if kind == "weapon" else ("Certificate" if kind == "certificate" else "Job licence"))
	left.add_child(_label(cap.to_upper(), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	var ink := UITheme.TEXT if state == "valid" else UITheme.TEXT_DIM
	left.add_child(_label(String(r.get("title", "?")), UITheme.FONT_MD, ink, true))
	if state != "valid":
		left.add_child(_label(state.to_upper(), UITheme.FONT_SM, UITheme.ERROR, true))
	line.add_child(left)
	if kind == "certificate":   # M29: the LSSMD certificate (server modules/lssmd.gd card_row) has no level
		return line
	var lvl: String = hood.t("Level %d")
	var lv := _label((lvl % int(r.get("level", 0))).to_upper(), UITheme.FONT_MD, UITheme.ACCENT_BRIGHT, true)
	lv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(lv)
	return line


func _show_licences() -> void:
	if net.request("licence_show", {}):
		hood.log_info("licence_show sent", "hood_rp")
		hood.ui.close(LIC_WINDOW)


# ------------------------------------------------------------------ formatting

## "1990-04-12" -> "12/04/1990 (age 36)".
func _born_text(born: String) -> String:
	var p := born.split("-")
	if p.size() != 3:
		return born
	var real := Time.get_date_dict_from_system()
	var today: Dictionary = _cdate().today_dict(real)   # the city's date while city_date is on
	var year := p[0].to_int()
	if year > int(today["year"]):   # made before the city's date began: moved back with it, so the age stays
		year -= int(real["year"]) - int(today["year"])
	var age := int(today["year"]) - year
	if int(today["month"]) < p[1].to_int() or (int(today["month"]) == p[1].to_int() and int(today["day"]) < p[2].to_int()):
		age -= 1
	return "%s/%s/%04d (age %d)" % [p[2], p[1], year, age]


## "HC12345678" -> "HC 1234 5678".
func _number_text(number: String) -> String:
	if number.length() != 10:
		return number
	return "%s %s %s" % [number.substr(0, 2), number.substr(2, 4), number.substr(6, 4)]


func _issued_text(unix: int) -> String:
	if unix <= 0:
		return "?"
	var d: Dictionary = _cdate().unix_dict(unix, Time.get_date_dict_from_unix_time(unix))
	return "%02d/%02d/%04d" % [d["day"], d["month"], d["year"]]


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
