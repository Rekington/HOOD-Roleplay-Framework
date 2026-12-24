extends Node
## Writing to The Brookhatten Herald (J57): a letter, a statement or a paid advert. MIT License, Copyright (c) 2026
## Rekington. Server: hood_rp_server modules/newspaper.gd and data/herald_desk.gd. Docs: docs/newspaper.md.
##
## No key opens it: at a shopkeeper who sells the paper, "More from the Herald", "Write to the Herald". The server sends
## `herald_desk` {open}. First the three kinds with their price, then one page: title, text, how it is signed, the
## button with the price. CLOSE on the first page shuts the window, BACK on the second returns to the first. What was typed
## stays while you look at another kind. Walking away from the counter closes it
## (the server sends {closed}). Shows and asks only: caps, names, signature, cash and staff are the server's.
##
## Messages: herald_desk {open, kinds: [{id, price, text_max, signs}], name, title_max, pen_max} | {ok, text} | {closed};
## herald_write {kind, title, text, sign, pen}; herald_desk_close {}. Engine.get_meta(&"hood_rp_herald_desk").
## Game pieces used: UIManager.find_window; UITheme.flat, font_body, FONT_SM, FONT_MD, ACCENT, BORDER_LIT, TEXT_MUTED;
## GameState.format_money.

const WINDOW := &"hood_rp_herald_desk"
const FEATURE := "newspaper"
const LABELS := {"letter": "LETTER TO THE EDITOR", "statement": "STATEMENT", "advert": "PAID ADVERT"}
const HINTS := {"letter": "What's on your mind?", "statement": "What do you want to say?", "advert": "What do you offer?"}
const SIGN_LABELS := {"none": "NO NAME", "name": "MY NAME", "pen": "PEN NAME"}
const ANSWER_MS := 6000
const TEXT_HEIGHT := 130.0

var hood
var net: Node
var _box: VBoxContainer
var _offer := {}
var _kind := ""
var _sign := ""
var _title := ""
var _text := ""
var _pen := ""
var _said := ""             # the server's last word
var _sent_at := 0           # msec of a piece on its way, 0: none
var _preview := false       # the tester's made up offer: nothing is sent
var _send_button: Button
var _count: Label
var _status: Label


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(WINDOW, self)
	hood.ui.window(WINDOW, "The Brookhatten Herald", _build, {"width": 560, "on_open": _on_open, "on_close": _on_close})
	net.on("herald_desk", _on_desk)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_offer = {}
			hood.ui.close(WINDOW))


func _exit_tree() -> void:
	if Engine.has_meta(WINDOW) and Engine.get_meta(WINDOW) == self:
		Engine.remove_meta(WINDOW)


func is_open() -> bool:
	var w: Object = UIManager.find_window(WINDOW)
	return w != null and bool(w.get(&"is_open"))


# ------------------------------------------------------------------ the server's side

func _on_desk(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if bool(d.get("closed", false)):
		_offer = {}
		hood.ui.close(WINDOW)
		return
	if bool(d.get("open", false)):
		_offer = d
		_kind = ""
		_said = ""
		_sent_at = 0
		_open_from_talk()
		return
	if _sent_at == 0:
		return
	_sent_at = 0
	if bool(d.get("ok", false)):
		_title = ""
		_text = ""
		hood.ui.toast(String(d.get("text", "")), 1)
		hood.ui.close(WINDOW)
		return
	_say(String(d.get("text", "")))
	_check()


## The shopkeeper's dialogue closes in the same moment: open once it has gone, once more shortly after if needed.
func _open_from_talk() -> void:
	await get_tree().process_frame
	if _offer.is_empty():
		return
	hood.ui.open(WINDOW)
	await get_tree().create_timer(0.3).timeout
	if not _offer.is_empty() and not is_open():
		hood.ui.open(WINDOW)


func _process(_delta: float) -> void:
	if _sent_at != 0 and Time.get_ticks_msec() - _sent_at > ANSWER_MS:
		_sent_at = 0
		_say("No answer. Try again.")
		_check()


func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(w: Node) -> void:
	hide_window_back(w)
	_refresh()


## The game's window puts a BACK of its own under the content (loader api/mod_window.gd), which only shuts it. Every page here
## has its own way out, so that one stays hidden: one button, and it says what it does.
static func hide_window_back(w: Node) -> void:
	var content: Node = w.get(&"content") as Node if w != null else null
	var col: Node = content.get_parent() if content != null else null
	var last: Node = col.get_child(col.get_child_count() - 1) if col != null else null
	if last is Button:
		(last as Button).visible = false


func _on_close(_w: Node) -> void:
	if not _offer.is_empty() and not _preview:
		net.request("herald_desk_close", {})
	_offer = {}
	_sent_at = 0
	_preview = false


# ------------------------------------------------------------------ for parts/selftest_newspaper.gd

## An offer or an answer as the server would send it. Nothing that happens next is sent.
func preview(data: Dictionary) -> void:
	_preview = true
	_title = ""
	_text = ""
	_pen = ""
	_on_desk(data)


func pick(kind: String) -> void:
	_go(kind)


func sign_as(id: String) -> void:
	_set_sign(id)


func fill(title: String, text: String) -> void:
	_title = title.left(int(_offer.get("title_max", 40)))
	_text = text
	_refresh()
	var area := _box.find_child("DeskText", true, false) as TextEdit
	if area != null:
		_on_text(area)


# ------------------------------------------------------------------ drawing

func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_send_button = null
	_count = null
	_status = null
	if _kind == "":
		_draw_kinds()
	else:
		_draw_page(_kind_row(_kind))


func _draw_kinds() -> void:
	_box.add_child(hood.ui.text("What do you hand in?", true))
	for row: Variant in _kinds():
		var id := String((row as Dictionary).get("id", ""))
		if LABELS.has(id):
			_box.add_child(_named("DeskKind_" + id, hood.ui.button("%s  %s" % [hood.t(String(LABELS[id])),
				_price((row as Dictionary))], _go.bind(id))))
		elif id == "smallad" and Engine.has_meta(&"hood_rp_herald_smallads"):   # herald_smallads: the composer
			_box.add_child(_named("DeskKind_smallad", hood.ui.button("%s  %s" % [hood.t("SMALL AD"), _price((row as Dictionary))],
				func() -> void:
					hood.ui.close(WINDOW)
					Engine.get_meta(&"hood_rp_herald_smallads").open_compose())))
	_box.add_child(hood.ui.rule())
	_box.add_child(_named("DeskClose", hood.ui.button("CLOSE", func() -> void: hood.ui.close(WINDOW))))


func _draw_page(row: Dictionary) -> void:
	_box.add_child(hood.ui.title(String(LABELS.get(_kind, ""))))
	var title := LineEdit.new()
	title.name = "DeskTitle"
	title.max_length = int(_offer.get("title_max", 40))
	title.placeholder_text = hood.t("Title")
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	title.text = _title
	title.text_changed.connect(func(typed: String) -> void:
		_title = typed
		_check())
	_box.add_child(title)
	var area := TextEdit.new()
	area.name = "DeskText"
	area.placeholder_text = hood.t(String(HINTS.get(_kind, "")))
	area.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	area.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	area.custom_minimum_size = Vector2(0, TEXT_HEIGHT)
	area.add_theme_font_override("font", UITheme.font_body())
	area.add_theme_font_size_override("font_size", UITheme.FONT_MD)
	area.add_theme_stylebox_override("normal", UITheme.flat(Color(0.02, 0.02, 0.02, 0.9), UITheme.BORDER_LIT, 1, 10))
	area.add_theme_stylebox_override("focus", UITheme.flat(Color(0.02, 0.02, 0.02, 0.9), UITheme.ACCENT, 1, 10))
	area.text = _text.left(_text_max())
	area.text_changed.connect(_on_text.bind(area))
	_box.add_child(area)
	_count = hood.ui.text("", true)
	_count.name = "DeskCount"
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_box.add_child(_count)
	_draw_signs(row)
	_status = hood.ui.text("", true)
	_status.name = "DeskStatus"
	_box.add_child(_status)
	_box.add_child(hood.ui.rule())
	_send_button = hood.ui.button(hood.t("HAND IN %s") % _price(row), _send)
	_box.add_child(_named("DeskSend", _send_button))
	_box.add_child(_named("DeskBack", hood.ui.button("BACK", _go.bind(""))))
	_say(_said)
	_check()


func _draw_signs(row: Dictionary) -> void:
	var signs: Array = _signs(row)
	if not signs.has(_sign):
		_sign = String(signs[0]) if not signs.is_empty() else ""
	var line := HBoxContainer.new()
	line.name = "DeskSigns"
	line.add_theme_constant_override("separation", 14)
	_box.add_child(line)
	line.add_child(hood.ui.text("Signed:", true))
	(line.get_child(0) as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
	for id: Variant in signs:
		var button: Button = hood.ui.button(String(SIGN_LABELS.get(id, "?")), _set_sign.bind(String(id)), UITheme.FONT_MD)
		button.name = "DeskSign_" + String(id)
		button.modulate.a = 1.0 if String(id) == _sign else 0.45   # the chosen one stands out
		line.add_child(button)
	if _sign == "name":
		_box.add_child(_named("DeskName", hood.ui.text(String(_offer.get("name", "")), true)))
	elif _sign == "pen":
		var pen := LineEdit.new()
		pen.name = "DeskPen"
		pen.max_length = int(_offer.get("pen_max", 24))
		pen.placeholder_text = hood.t("Pen name")
		pen.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		pen.text = _pen
		pen.text_changed.connect(func(typed: String) -> void:
			_pen = typed
			_check())
		_box.add_child(pen)


## A text box has no cap of its own: what is too much goes again, the caret stays where it was.
func _on_text(area: TextEdit) -> void:
	var most := _text_max()
	if area.text.length() > most:
		var line := area.get_caret_line()
		var column := area.get_caret_column()
		area.text = area.text.left(most)
		area.set_caret_line(mini(line, area.get_line_count() - 1))
		area.set_caret_column(mini(column, area.get_line(area.get_caret_line()).length()))
	_text = area.text
	_check()


## The count, and whether it can be handed in (the server looks at all of it again).
func _check() -> void:
	if is_instance_valid(_count):
		_count.text = "%d / %d" % [mini(_text.length(), _text_max()), _text_max()]
	if is_instance_valid(_send_button):
		_send_button.disabled = _sent_at != 0 or _title.strip_edges().length() < 3 or _text.strip_edges().length() < 10 \
			or (_sign == "pen" and _pen.strip_edges().length() < 2) \
			or (_sign == "name" and String(_offer.get("name", "")) == "")
		_send_button.modulate.a = 0.45 if _send_button.disabled else 1.0


func _say(text: String) -> void:
	_said = text
	if is_instance_valid(_status):
		_status.text = hood.t(text) if text != "" else ""


func _send() -> void:
	if _sent_at != 0 or _kind == "" or _preview:
		return
	if not net.request("herald_write", {"kind": _kind, "title": _title, "text": _text.left(_text_max()), "sign": _sign,
			"pen": _pen if _sign == "pen" else ""}):
		_say("No answer. Try again.")
		return
	_sent_at = Time.get_ticks_msec()
	_say("One moment...")
	_check()


func _go(kind: String) -> void:
	_kind = kind
	_said = ""
	_refresh()


func _set_sign(id: String) -> void:
	_sign = id
	_refresh()


func _kinds() -> Array:
	var v: Variant = _offer.get("kinds")
	return (v as Array).filter(func(row: Variant) -> bool: return row is Dictionary) if v is Array else []


func _kind_row(kind: String) -> Dictionary:
	for row: Dictionary in _kinds():
		if String(row.get("id", "")) == kind:
			return row
	return {}


## The ways to sign this kind. "My name" only with a name to sign with.
func _signs(row: Dictionary) -> Array:
	var v: Variant = row.get("signs")
	var own := String(_offer.get("name", ""))
	return (v as Array).filter(func(id: Variant) -> bool: return SIGN_LABELS.has(id) and (id != "name" or own != "")) \
		if v is Array else []


func _text_max() -> int:
	return maxi(1, int(_kind_row(_kind).get("text_max", 160)))


func _price(row: Dictionary) -> String:
	return GameState.format_money(int(row.get("price", 0)))


func _named(id: String, c: Control) -> Control:
	c.name = id
	return c
