extends Node
## The Desk Printer in the room (E on it) and a Printed Sheet held up to read. The server decides everything
## (modules/print_jobs.gd; docs/mail_and_printing.md). MIT License, Copyright (c) 2026 Rekington.
##
## The bar while paper or ink goes in is the one of views/net_hub.gd (`net_job`). A double click on a sheet in the pockets
## comes here (patches/newspaper_double_click.gd). Tester: preview(view), preview_sheet(sheet), sent.

const META := &"hood_rp_desk_printer"
const WINDOW := &"hood_rp_desk_printer"
const PAGE := &"hood_rp_printed_sheet"
const FEATURE := "printing"
const SHEET := "hood_rp_sheet"

var hood
var net: Node
var sent: Array = []
var _preview := false
var _view := {}
var _sheet := {}
var _box: VBoxContainer
var _paper: VBoxContainer


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Desk Printer", _build, {"width": 400, "on_open": func(_w: Node) -> void: _draw(),
		"on_close": func(_w: Node) -> void: _send({"op": "close"})})
	hood.ui.window(PAGE, "Printed sheet", _build_sheet, {"width": 520, "on_open": func(_w: Node) -> void: _draw_sheet()})
	net.on("print_view", func(d: Variant) -> void:
		if d is Dictionary and net.feature_on(FEATURE):
			_seen(d))
	net.on("print_sheet", func(d: Variant) -> void:
		if not d is Dictionary or not net.feature_on(FEATURE):
			return
		if not bool(d.get("ok", false)):
			hood.ui.toast(str(d.get("text", "")), 2)
			return
		_sheet = d
		_open(PAGE, _draw_sheet))
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			for id: StringName in [WINDOW, PAGE]:
				hood.ui.close(id))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func preview(view: Dictionary) -> void:
	_preview = not view.is_empty()
	sent = []
	if _preview:
		_seen(view)
	else:
		hood.ui.close(WINDOW)


func preview_sheet(sheet: Dictionary) -> void:
	_sheet = sheet
	if sheet.is_empty():
		hood.ui.close(PAGE)
	else:
		_open(PAGE, _draw_sheet)


func _send(ask: Dictionary) -> void:
	if _preview:
		sent.append(ask)
	elif net.active:
		net.request("print", ask)


func _is_open(id: StringName) -> bool:
	var w: Variant = UIManager.find_window(id)
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


func _open(id: StringName, draw: Callable) -> void:
	if _is_open(id):
		draw.call()
	else:
		hood.ui.open(id)


func _seen(d: Dictionary) -> void:
	if bool(d.get("open", false)):
		_view = d
		_open(WINDOW, _draw)
	elif _is_open(WINDOW) and d.get("nid") == _view.get("nid"):
		_view = d
		_draw()


# ------------------------------------------------------------------ the printer

func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _line(to: VBoxContainer, id: String, text: String) -> void:
	var l: Label = hood.ui.text(text, true)
	l.name = id
	to.add_child(l)


func _button(id: String, text: String, ask: Dictionary, works: bool) -> void:
	var b: Button = hood.ui.button(text, func() -> void: _send(ask))
	b.name = id
	b.disabled = not works
	_box.add_child(b)


func _draw() -> void:
	if not is_instance_valid(_box) or _view.is_empty():
		return
	for old: Node in _box.get_children():
		_box.remove_child(old)
		old.queue_free()
	var v := _view
	var nid := str(v.get("nid", ""))
	_line(_box, "Title", str(v.get("name", "")))
	var tray := int(v.get("tray", 0))
	if not bool(v.get("power", true)):
		_line(_box, "State", hood.t("No power. Run a wire from a splitter to the socket at its back."))
	elif bool(v.get("jam", false)):
		_line(_box, "State", hood.t("A sheet is stuck."))
	elif int(v.get("queue", 0)) > 0:
		_line(_box, "State", hood.t("Jobs waiting: %d") % int(v["queue"]))
	else:
		_line(_box, "State", hood.t("Ready."))
	_line(_box, "Paper", hood.t("Paper: %d sheets. Ink: %d sheets.") % [int(v.get("paper", 0)), int(v.get("ink", 0))])
	_box.add_child(hood.ui.rule())
	_button("Take", hood.t("TAKE THE SHEETS: %d") % tray if tray > 0 else hood.t("THE TRAY IS EMPTY"), {"op": "take", "nid": nid}, tray > 0)
	if bool(v.get("jam", false)):
		_button("Jam", hood.t("PULL THE PAPER OUT"), {"op": "jam", "nid": nid}, true)
	_button("LoadPaper", hood.t("PUT PAPER IN, YOU HAVE %d") % int(v.get("has_paper", 0)), {"op": "load", "nid": nid, "what": "paper"}, int(v.get("has_paper", 0)) > 0)
	_button("LoadInk", hood.t("CHANGE THE INK, YOU HAVE %d") % int(v.get("has_ink", 0)), {"op": "load", "nid": nid, "what": "ink"}, int(v.get("has_ink", 0)) > 0)
	_line(_box, "Note", hood.t("Take the sheets out before you pack it up. What is inside is lost."))
	var shut: Button = hood.ui.button(hood.t("CLOSE"), func() -> void: hood.ui.close(WINDOW))
	shut.name = "Close"
	_box.add_child(shut)


# ------------------------------------------------------------------ a sheet

## InventoryWindow._on_slot_double_clicked: is there a sheet in this slot of our pockets? True when handled.
func open_slot(index: int) -> bool:
	if net == null or not net.active or not net.feature_on(FEATURE):
		return false
	var player = hood.player()
	if player == null or not is_instance_valid(player) or player.get(&"inventory") == null:
		return false
	var slots: Array = player.inventory.slots
	if index < 0 or index >= slots.size() or String(slots[index].get("id", "")) != SHEET:
		return false
	net.request("print", {"op": "read", "slot": index})
	return true


func _build_sheet(box: VBoxContainer, _w: Node) -> void:
	_paper = box


func _draw_sheet() -> void:
	if not is_instance_valid(_paper) or _sheet.is_empty():
		return
	for old: Node in _paper.get_children():
		_paper.remove_child(old)
		old.queue_free()
	var page := PanelContainer.new()
	page.name = "Page"
	var white := StyleBoxFlat.new()
	white.bg_color = Color(0.95, 0.94, 0.9)
	white.set_content_margin_all(18)
	page.add_theme_stylebox_override(&"panel", white)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 420
	page.add_child(scroll)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override(&"separation", 10)
	scroll.add_child(lines)
	var ink := Color(0.42, 0.42, 0.45) if bool(_sheet.get("draft", false)) else Color(0.1, 0.1, 0.12)
	for row: Array in [["Head", str(_sheet.get("title", ""))], ["Words", str(_sheet.get("text", ""))]]:
		var l: Label = hood.ui.text(row[1], false)
		l.name = row[0]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 200
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_color_override(&"font_color", ink)
		lines.add_child(l)
	_paper.add_child(page)
	_line(_paper, "Day", ((hood.t("Printed on %s.") % _cdate().day(int(_sheet.get("day", 0)), "")) if bool(_cdate().on()) else hood.t("Printed on day %d.") % int(_sheet.get("day", 0))) + (" " + hood.t("Printed by %s.") % str(_sheet["by"]) if str(_sheet.get("by", "")) != "" else ""))
	var shut: Button = hood.ui.button(hood.t("CLOSE"), func() -> void: hood.ui.close(PAGE))
	shut.name = "Close"
	_paper.add_child(shut)


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
