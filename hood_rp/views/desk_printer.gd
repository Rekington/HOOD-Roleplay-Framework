extends Node
## A Printed Sheet held up to read. The server decides everything (modules/print_jobs.gd; docs/mail_and_printing.md).
## MIT License, Copyright (c) 2026 Rekington.
##
## The Desk Printer itself has no window (Rekington, 2026-12-22): E on it does what the hand holds (the server's print_jobs.gd
## used), with the bar of views/net_hub.gd (`net_job`); how full it is is read on a computer (Printers, the Network Map).
## A double click on a sheet in the pockets comes here (patches/newspaper_double_click.gd). Tester: preview_sheet(sheet).

const META := &"hood_rp_desk_printer"
const PAGE := &"hood_rp_printed_sheet"
const FEATURE := "printing"
const SHEET := "hood_rp_sheet"

var hood
var net: Node
var _sheet := {}
var _paper: VBoxContainer


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(PAGE, "Printed sheet", _build_sheet, {"width": 520, "on_open": func(_w: Node) -> void: _draw_sheet()})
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
			hood.ui.close(PAGE))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func preview_sheet(sheet: Dictionary) -> void:
	_sheet = sheet
	if sheet.is_empty():
		hood.ui.close(PAGE)
	else:
		_open(PAGE, _draw_sheet)


func _is_open(id: StringName) -> bool:
	var w: Variant = UIManager.find_window(id)
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


func _open(id: StringName, draw: Callable) -> void:
	if _is_open(id):
		draw.call()
	else:
		hood.ui.open(id)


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


func _line(to: Control, id: String, text: String) -> void:
	var l: Label = hood.ui.text(text, true)
	l.name = id
	to.add_child(l)


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
