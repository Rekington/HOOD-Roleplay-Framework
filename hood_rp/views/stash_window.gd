extends Node
## The illegal vault ("the stash") at the casino downstairs (docs/underground.md). By Rekington. All rights reserved (private test build, see LICENSE). The same window
## as the bank vault (views/vault_window.gd): a grid of the game's own inventory slots for the stash and, under it,
## your pockets. It opens when you ask the cashier OPEN THE STASH (server banker_talk.gd), with stash_open; the server
## (hood_rp_server modules/underground.gd) answers only at the cashier's counter, and closes it once you walk away.
## Since G1 (2026-12-11) also from the KASTEL Network app (views/darkweb.gd, stash_open {app: true}) anywhere
## downstairs at the Lucky 14; opened that way it closes when you leave the Lucky 14.
## - Stash slot, left click: take it into your pockets (stash_take).
## - Pocket slot, left click: put that stack in (stash_put). The server checks it: at the counter, the item still in
##   that slot, paid for, not cash, the phone or a bag, and a free slot.
## - J65 (Rekington, 2026-12-14): the stash is bought, then grown. Not owned: the window offers the setup (rows and
##   price from the server) and nothing else; owned: the grid shows its slots and, under the pockets, the next
##   upgrade's button while there is one (stash_buy {to}, cash from the pockets).
## - J65 fix: OPEN THE STASH asks on the server, so the answer comes without our asking; stash_contents with
##   `open: true` opens the window (after the cashier's talk has closed), like the bank vault's clerk.
## Shows and asks only: the server decides.
##
## Message shapes:
## - stash_open {app?} -> stash_contents {holder, owned, level, max_level, slots, setup_slots, columns, price, open?,
##   rows: [{index, id, name, count, missing, wear}]} or {closed: true, away}
## - stash_take {index, count}, or {coin}: the wallet in that coin's slot (J87)
## - stash_put {slot, id, count}: count 0 = the whole stack
## - stash_buy {to}: 0 sets it up, level + 1 grows it
##
## Game and loader pieces used: as views/vault_window.gd (hood.ui.window, res://scenes/ui/inventory_slot.tscn in
## show_item mode with its `clicked` signal and `count_label`, InputHints.show_in, Player.inventory.slots,
## UIManager.find_window).

const WINDOW := &"hood_rp_stash"
const META := &"hood_rp_stash"
const SLOT_SCENE := "res://scenes/ui/inventory_slot.tscn"
const COLUMNS := 6
const MIN_SLOTS := 18
const FOOTER := "[LMB] Take or put in"
const ASK_WAIT := 3.0

var hood
var net: Node
var _box: VBoxContainer
var _data := {}
var _asked_at := -1.0
var _detail: Label
var _scene: PackedScene
var _watched: Object = null


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_scene = load(SLOT_SCENE) as PackedScene
	hood.ui.window(WINDOW, "Stash", _build, {"width": 540, "on_open": _on_open, "on_close": _on_close})
	Engine.set_meta(META, self)
	net.on("stash_contents", _on_contents)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_data = {}
			_asked_at = -1.0
			hood.ui.close(WINDOW))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


## Ask the server for the stash (the cashier's OPEN THE STASH asks on the server; app true: the KASTEL Network app's Illegal banking,
## views/darkweb.gd, which the server allows anywhere downstairs). The window opens on its answer.
func ask_open(app := false) -> void:
	if not net.active:
		return
	if _is_open():
		_refresh()
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _asked_at >= 0.0 and now - _asked_at < ASK_WAIT:
		return
	_asked_at = now
	net.request("stash_open", {"app": true} if app else {})


func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_refresh()
	if _data.is_empty():
		net.request("stash_open", {})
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
	var asked := _asked_at >= 0.0
	_asked_at = -1.0
	if bool(data.get("closed", false)):
		_data = {}
		hood.ui.close(WINDOW)
		return
	_data = data
	if _is_open():
		_refresh()
	elif asked:
		hood.ui.open(WINDOW)
	elif bool(data.get("open", false)):
		_open_from_cashier()


## The cashier's talk is closing in the same moment: open once it has gone, and once more shortly after if the
## game's window manager was still busy with it (views/vault_window.gd _open_from_clerk).
func _open_from_cashier() -> void:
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
		_box.add_child(hood.ui.text("Opening your stash...", true))
		return
	var rows: Array = []
	for row: Variant in _data.get("rows", []):
		if row is Dictionary:
			rows.append(row)
	var price := int(_data.get("price", 0))
	if not bool(_data.get("owned", true)) and rows.is_empty():
		_box.add_child(_offer(("You have no stash down here yet. The KASTEL Network sets one up: %d slots, items "
			+ "only, no money. $%d in cash.") % [int(_data.get("setup_slots", MIN_SLOTS)), price],
			"SET UP ($%d)" % price, 0))
		return
	var slots := int(_data.get("slots", MIN_SLOTS))
	var level := int(_data.get("level", 0))
	_box.add_child(hood.ui.text("Your stash downstairs. %d of %d slots in use. Upgrades: %d of %d." % [rows.size(), slots,
		level, int(_data.get("max_level", 0))], true))
	var grid := _grid()
	var shown := maxi(slots, ceili(rows.size() / float(COLUMNS)) * COLUMNS)
	for i in shown:
		var row: Dictionary = rows[i] if i < rows.size() else {}
		_add_slot(grid, row, _stash_click.bind(row))
	_box.add_child(_scroll(grid, 230))
	_box.add_child(hood.ui.rule())
	_add_wallets()
	_box.add_child(hood.ui.text("Your pockets. Click a slot to put it in the stash.", true))
	var pockets := _grid()
	for row: Dictionary in _pocket_rows():
		_add_slot(pockets, row, _pocket_click.bind(row))
	_box.add_child(_scroll(pockets, 150))
	_box.add_child(hood.ui.rule())
	if bool(_data.get("owned", true)) and price > 0:
		_box.add_child(_offer("Upgrade: two more rows (%d slots) for $%d in cash." % [COLUMNS * 2, price],
			"UPGRADE ($%d)" % price, level + 1))
	_detail = hood.ui.text(" ", true)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(_detail)
	var footer: Label = hood.ui.text(FOOTER, true)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(footer)
	InputHints.show_in(footer, FOOTER)


## J87: three slots for crypto wallets, one per coin in its own frame (parts/crypto_wallets.gd frame_style): a click
## takes the wallet out; a wallet clicked in your pockets goes to its slot.
func _add_wallets() -> void:
	var slots: Array = _data.get("wallets", []) if _data.get("wallets") is Array else []
	var part = Engine.get_meta(&"hood_rp_wallets") if Engine.has_meta(&"hood_rp_wallets") else null
	if slots.is_empty() or part == null:
		return
	_box.add_child(hood.ui.text("Crypto wallets", true))
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 14)
	for w: Variant in slots:
		if not w is Dictionary:
			continue
		var coin := String((w as Dictionary).get("coin", ""))
		var frame := PanelContainer.new()
		frame.name = "WalletSlot_" + coin
		frame.add_theme_stylebox_override("panel", part.frame_style(coin, 4))
		line.add_child(frame)
		var row: Dictionary = (w as Dictionary).duplicate()
		if row.has("id"):
			row["count"] = 1
		_add_slot(frame, row, _wallet_click.bind(coin))
	_box.add_child(line)
	_box.add_child(hood.ui.rule())


func _wallet_click(button: int, coin: String) -> void:
	if button == MOUSE_BUTTON_LEFT:
		net.request("stash_take", {"coin": coin})


## A line of text and a button that asks stash_buy {to}.
func _offer(text: String, label: String, to: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	var line: Label = hood.ui.text(text, true)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(line)
	box.add_child(hood.ui.button(label, func() -> void: net.request("stash_buy", {"to": to})))
	return box


func _scroll(grid: GridContainer, height: int) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, height)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(grid)
	scroll.add_child(center)
	return scroll


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	return grid


func _add_slot(grid: Container, row: Dictionary, on_click: Callable) -> void:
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
	if not row.is_empty() and (not row.has("coin") or row.has("id")):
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
	if row.has("coin"):
		_detail.text = "%s: %s. Click to take." % [item_name, String(row.get("text", ""))] if row.has("id") \
			else "%s slot, empty" % item_name
		return
	if bool(row.get("missing", false)):
		_detail.text = "%s x%d: its mod is not installed on this server, so it stays here." % [item_name,
			int(row.get("count", 0))]
	elif row.has("slot"):
		_detail.text = "%s x%d, in your pockets. Click to put it in the stash." % [item_name, int(row.get("count", 0))]
	else:
		_detail.text = "%s x%d. Click to take." % [item_name, int(row.get("count", 0))]


func _stash_click(button: int, row: Dictionary) -> void:
	var index := int(row.get("index", -1))
	if index < 0 or bool(row.get("missing", false)) or button != MOUSE_BUTTON_LEFT:
		return
	net.request("stash_take", {"index": index, "count": int(row.get("count", 0))})


func _pocket_click(button: int, row: Dictionary) -> void:
	var slot := int(row.get("slot", -1))
	if slot >= 0 and button == MOUSE_BUTTON_LEFT:
		net.request("stash_put", {"slot": slot, "id": String(row.get("id", "")), "count": 0})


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
