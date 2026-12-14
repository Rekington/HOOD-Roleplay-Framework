extends Node
## Pawn box window (J8, "wholesale rid of"; server hood_rp_server/modules/pawn_box.gd, docs/pawn_box.md). All rights reserved, by
## Rekington. Same layout as views/vault_window.gd: the box's 9 slots on top, the player's pockets under it.
## No key opens it: E on the pawnbroker, "Leave things for you to sell"; the server sends pawn_box_contents with
## `open: true`. Walking away from the counter closes it (the server sends {closed}).
## - Box slot, left click: take that row back into your pockets (pawn_box_take).
## - Pocket slot, left click: leave that stack in the box (pawn_box_put). The server checks it and sets the price.
## Shows and asks only: the server decides, prices included.
##
## Messages: pawn_box_contents {ok, open?, slots, rows: [{index, id, name, count, wear, price, missing}], next_in,
## sold_total} or {closed, away}; pawn_box_open {}; pawn_box_put {slot, id, count}; pawn_box_take {index}.
## Game pieces used: res://scenes/ui/inventory_slot.tscn (InventorySlot show_item, clicked, count_label), InputHints,
## UIManager.find_window, Player.inventory.slots and changed, Inventory.wear_of, ItemDB.

const WINDOW := &"hood_rp_pawn_box"
const FEATURE := "pawn_box"
const SLOT_SCENE := "res://scenes/ui/inventory_slot.tscn"
const COLUMNS := 9
const FOOTER := "[LMB] Leave or take back  [ui_pause] Leave"

var hood
var net: Node
var _box: VBoxContainer
var _data := {}
var _detail: Label
var _scene: PackedScene
var _watched: Object = null


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_scene = load(SLOT_SCENE) as PackedScene
	hood.ui.window(WINDOW, "Pawnbroker", _build, {"width": 660, "on_open": _on_open, "on_close": _on_close})
	net.on("pawn_box_contents", _on_contents)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_data = {}
			hood.ui.close(WINDOW))


func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_refresh()
	if _data.is_empty() and net.feature_on(FEATURE):
		net.request("pawn_box_open", {})
	var player = hood.player()
	if player != null and player.get(&"inventory") != null and _watched == null:
		_watched = player.inventory
		_watched.changed.connect(_refresh)


func _on_close(_w: Node) -> void:
	_data = {}
	if _watched != null and is_instance_valid(_watched) and _watched.changed.is_connected(_refresh):
		_watched.changed.disconnect(_refresh)
	_watched = null


func _on_contents(data: Variant) -> void:
	if not data is Dictionary:
		return
	if bool(data.get("closed", false)):
		_data = {}
		hood.ui.close(WINDOW)
		return
	_data = data
	if _is_open():
		_refresh()
	elif bool(data.get("open", false)):
		_open_from_talk()


## The pawnbroker's dialogue closes in the same moment: open once it has gone, once more shortly after if needed.
func _open_from_talk() -> void:
	await get_tree().process_frame
	if _data.is_empty():
		return
	hood.ui.open(WINDOW)
	await get_tree().create_timer(0.3).timeout
	if not _data.is_empty() and not _is_open():
		hood.ui.open(WINDOW)


func _is_open() -> bool:
	var w = UIManager.find_window(WINDOW)
	return w != null and w.is_open


# ------------------------------------------------------------------ drawing

func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_detail = null
	if _data.is_empty():
		_box.add_child(hood.ui.text("Opening the pawn box...", true))
		return
	var rows: Array = []
	for row: Variant in _data.get("rows", []):
		if row is Dictionary:
			rows.append(row)
	var slots := int(_data.get("slots", COLUMNS))
	var intro: Label = hood.ui.text(("Leave things here and I'll sell them, a few at a time, second hand. "
		+ "The money goes to your bank. %d of %d slots in use.") % [rows.size(), slots], true)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(intro)
	var status := "Sold so far: $%d." % int(_data.get("sold_total", 0))
	if not rows.is_empty():
		status += " Next sale in about %s." % _minutes(int(_data.get("next_in", 0)))
	_box.add_child(hood.ui.text(status, true))

	var grid := _grid()
	for i in maxi(slots, rows.size()):
		var row: Dictionary = rows[i] if i < rows.size() else {}
		_add_slot(grid, row, _box_click.bind(row))
	_box.add_child(_centered(grid, 80))

	_box.add_child(hood.ui.rule())
	_box.add_child(hood.ui.text("Your pockets. Click a slot to leave it with the pawnbroker.", true))
	var pockets := _grid()
	for row: Dictionary in _pocket_rows():
		_add_slot(pockets, row, _pocket_click.bind(row))
	_box.add_child(_centered(pockets, 150))

	_box.add_child(hood.ui.rule())
	_detail = hood.ui.text(" ", true)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(_detail)
	var footer: Label = hood.ui.text(FOOTER, true)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(footer)
	InputHints.show_in(footer, FOOTER)


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	return grid


func _centered(grid: GridContainer, height: int) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, height)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(grid)
	scroll.add_child(center)
	return scroll


func _add_slot(grid: GridContainer, row: Dictionary, on_click: Callable) -> void:
	var slot := _scene.instantiate() as InventorySlot if _scene != null else null
	if slot == null:
		return
	slot.interactive = true
	slot.show_hotkey = false
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(slot)
	var fill := func() -> void: _fill_slot(slot, row)
	if slot.is_node_ready():
		fill.call()
	else:
		slot.ready.connect(fill, CONNECT_ONE_SHOT)
	if not row.is_empty():
		slot.clicked.connect(func(_index: int, button: int) -> void: on_click.call(button))
	slot.mouse_entered.connect(func() -> void: _show_detail(row))


func _fill_slot(slot: InventorySlot, row: Dictionary) -> void:
	var id := String(row.get("id", ""))
	if id == "" or bool(row.get("missing", false)) or not ItemDB.has_item(StringName(id)):
		slot.show_item(&"")
		if id != "" and slot.count_label != null:
			slot.count_label.text = "?"
		return
	slot.show_item(StringName(id), float(row.get("wear", 1.0)))
	var count := int(row.get("count", 0))
	if slot.count_label != null:
		slot.count_label.text = str(count) if count > 1 else ""


func _show_detail(row: Dictionary) -> void:
	if not is_instance_valid(_detail):
		return
	if row.is_empty():
		_detail.text = " "
		return
	var item_name := String(row.get("name", row.get("id", "?")))
	var count := int(row.get("count", 0))
	if row.has("slot"):
		_detail.text = "%s x%d, in your pockets. Click to leave it with the pawnbroker." % [item_name, count]
		return
	_detail.text = "%s x%d: sells for $%d each. Click to take it back." % [item_name, count, int(row.get("price", 0))]


static func _minutes(seconds: int) -> String:
	if seconds < 60:
		return "a minute"
	var m := ceili(seconds / 60.0)
	return "%d minutes" % m


# ------------------------------------------------------------------ clicks

func _box_click(button: int, row: Dictionary) -> void:
	var index := int(row.get("index", -1))
	if index >= 0 and button == MOUSE_BUTTON_LEFT and not bool(row.get("missing", false)):
		net.request("pawn_box_take", {"index": index})


func _pocket_click(button: int, row: Dictionary) -> void:
	var slot := int(row.get("slot", -1))
	if slot >= 0 and button == MOUSE_BUTTON_LEFT:
		net.request("pawn_box_put", {"slot": slot, "id": String(row.get("id", "")), "count": 0})


func _pocket_rows() -> Array:
	var out: Array = []
	var player = hood.player()
	if player == null or player.get(&"inventory") == null:
		return out
	var slots: Array = player.inventory.slots
	for i in slots.size():
		var row: Dictionary = slots[i]
		var id := String(row.get("id", ""))
		if id == "" or int(row.get("count", 0)) <= 0:
			out.append({})
			continue
		out.append({"slot": i, "id": id, "count": int(row.get("count", 0)), "wear": Inventory.wear_of(row),
			"name": ItemDB.display_name(StringName(id)) if ItemDB.has_item(StringName(id)) else id})
	return out
