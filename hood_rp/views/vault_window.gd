extends Node
## Vault window (cycle 8; at the bank, with slots: CYCLES.md "The vault lives at the bank, with real slots").
## No key opens it (F6 was removed on 2026-12-10, docs/research/menus_voice_hud_and_kastel_quest.md section 4): the
## player walks to the bank counter, presses E on the clerk and asks for the vault; the server
## (hood_rp_server/modules/bank_clerk.gd, vault.gd open_at_counter) sends vault_contents with `open: true` and the
## window opens on it. Every op is checked at the counter on the server; anywhere else it answers
## {closed, away, bank}: the window shuts and the bank is marked on the map. When the player walks away from the
## counter with the vault open, the server sends {closed} and the window closes.
##
## The vault is a grid of the game's own inventory slots, like a storage box: items and bags sit in slots. Under it,
## like the game's storage window, a second grid shows your own pockets (2026-12-08).
## - Vault slot, left click: take it into your pockets (vault_take).
## - Pocket slot, left click: put that stack into the vault (vault_put). The server checks it: at the bank, the item
##   still in that slot, paid for, not cash or the phone, and a free vault slot (it says `slots`).
## - MY WALLETS (only for who has one): the crypto wallets window, with the wallets in the vault (parts/crypto_wallets.gd).
## - Right click on a bag (in either grid) opens it (bag_open, views/bag_window.gd shows it).
## Cash is not shown here: vault cash is the RP bank account, shown and moved by the phone's Economy app
## (views/bank_app.gd), which also lists the vault read only (vault_view, anywhere).
## Shows and asks only: the server decides.
##
## Message shapes (see the vault module, hood_rp_server/modules/vault.gd):
## - vault_contents {holder, cash, slots, rows: [{index, id, name, count, missing, wear, bag?}], open?}, pushed by the
##   clerk with open true; bag = {uid, label, source, packed, sealed, rows, items}; or {closed: true, away, bank}
## - vault_open {} -> vault_contents: the open window asks again (refused away from the counter)
## - vault_take {index, count}
## - vault_put {slot, id, count}: count 0 = the whole stack; id is the item seen in that pocket slot
## - bag_open {where: "vault" | "pocket", index, uid}
##
## Game and loader pieces used:
## - hood.ui.window / open / close and the style kit (loader api/ui.gd); hood.player() (loader api/hood.gd).
## - The game's slot: res://scenes/ui/inventory_slot.tscn (InventorySlot, ui/inventory_slot.gd) in show_item mode,
##   which draws the item's icon, wear bar and tooltip without an Inventory behind it (so it can't be dragged), and
##   its `clicked(index, mouse_button)` signal; its `count_label`. Laid out like StorageSheet (ui/storage_sheet.gd:
##   a GridContainer with 6 px gaps, key hints under it with InputHints.show_in).
## - MapWindow.set_marker(at) (ui/map_window.gd): the player's own map marker, as when they click the map.
## - Player.inventory.slots, the local copy the server keeps in sync (gameplay/inventory.gd _apply_slots).
## - UIManager.find_window, is_chat_composing, gameplay_has_focus (autoload/ui_manager.gd).
## - InputHints.show_in with the game's own [ui_pause] Leave hint (as the shop windows show it).

const WINDOW := &"hood_rp_vault"
const BAG_ID := "hood_rp_bag"
const HEADER := "hood_rp_bag"
const SLOT_SCENE := "res://scenes/ui/inventory_slot.tscn"
const COLUMNS := 6
## The vault always shows at least this many slots, like a box; it grows by whole rows when it holds more.
const MIN_SLOTS := 24
const FOOTER := "[LMB] Take or put in  [RMB] Open bag  [ui_pause] Leave"
const META := &"hood_rp_vault"

var hood
var net: Node
var _box: VBoxContainer
var _data := {}
var _detail: Label        # the line under the grid: what the pointer is over
var _scene: PackedScene
var _watched: Object = null   # the local inventory, while the window is open: the pocket bags follow it


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_scene = load(SLOT_SCENE) as PackedScene
	hood.ui.window(WINDOW, "Vault", _build, {"width": 540, "on_open": _on_open, "on_close": _on_close})
	Engine.set_meta(META, self)
	net.on("vault_contents", _on_contents)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_data = {}
			hood.ui.close(WINDOW))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


## The one client entry point that opens the legal vault (for a conversation view such as a shared banker menu,
## Engine meta `hood_rp_vault`): asks the server, which opens the window only if this player stands at the bank
## counter (vault.gd open_at_counter), else refuses with its line and marks the bank. The clerk's own E option goes
## server side to the same function.
func open_at_counter() -> void:
	if net.active:
		net.request("vault_open", {"open": true})


func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_refresh()
	if _data.is_empty():
		net.request("vault_open", {})   # opened some other way than the clerk: the server still decides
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
		var was_open := _is_open()
		_data = {}
		hood.ui.close(WINDOW)
		if bool(data.get("away", false)) and was_open:
			_mark_bank(data.get("bank"))
		return
	_data = data
	if _is_open():
		_refresh()
	elif bool(data.get("open", false)):
		_open_from_clerk()


## The clerk's dialogue is closing in the same moment: open once it has gone, and once more shortly after if the
## game's window manager was still busy with it.
func _open_from_clerk() -> void:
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


## The server's bank point on the map, as the player's own marker.
func _mark_bank(at: Variant) -> void:
	if not at is Array or (at as Array).size() != 3:
		return
	var point := Vector3(float(at[0]), float(at[1]), float(at[2]))
	if point != Vector3.ZERO:
		MapWindow.set_marker(point)


# ------------------------------------------------------------------ drawing

func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_detail = null
	if _data.is_empty():
		_box.add_child(hood.ui.text("Opening your vault...", true))
		return
	var rows: Array = []
	for row: Variant in _data.get("rows", []):
		if row is Dictionary:
			rows.append(row)
	var slots := int(_data.get("slots", MIN_SLOTS))
	_box.add_child(hood.ui.text("Your vault at the bank. %d of %d slots in use." % [rows.size(), slots], true))
	if bool(_data.get("wallets", false)):
		var wallets: Control = hood.ui.button("MY WALLETS", func() -> void:
			hood.ui.close(WINDOW)
			net.request("wallet_open", {"bank": true}))
		wallets.name = "VaultWallets"
		_box.add_child(wallets)

	var grid := _grid()
	var shown := maxi(maxi(MIN_SLOTS, slots), ceili(rows.size() / float(COLUMNS)) * COLUMNS)
	for i in shown:
		var row: Dictionary = rows[i] if i < rows.size() else {}
		_add_slot(grid, row, _vault_click.bind(row))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 230)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_child(grid)
	scroll.add_child(center)
	_box.add_child(scroll)

	_box.add_child(hood.ui.rule())
	_box.add_child(hood.ui.text("Your pockets. Click a slot to put it in the vault.", true))
	var pockets := _grid()
	for row: Dictionary in _pocket_rows():
		_add_slot(pockets, row, _pocket_click.bind(row))
	var pocket_scroll := ScrollContainer.new()
	pocket_scroll.custom_minimum_size = Vector2(0, 150)
	pocket_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pocket_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pocket_center := CenterContainer.new()
	pocket_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pocket_center.add_child(pockets)
	pocket_scroll.add_child(pocket_center)
	_box.add_child(pocket_scroll)

	_box.add_child(hood.ui.rule())
	_detail = hood.ui.text(" ", true)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(_detail)
	var footer: Label = hood.ui.text(FOOTER, true)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(footer)
	InputHints.show_in(footer, FOOTER)   # the game's key glyphs, as under a storage box


func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	return grid


## One of the game's slots showing a vault row ({} for an empty slot). on_click(mouse_button).
func _add_slot(grid: GridContainer, row: Dictionary, on_click: Callable) -> void:
	var slot := _scene.instantiate() as InventorySlot if _scene != null else null
	if slot == null:
		return
	slot.interactive = true
	slot.show_hotkey = false
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_child(slot)   # in the tree first: the slot's @onready parts exist after this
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
			slot.count_label.text = "?"   # its mod is not installed: shown, can't be taken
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
	var pocket := row.has("slot")
	if row.get("bag") is Dictionary:
		var bag: Dictionary = row["bag"]
		var text := String(bag.get("label", "Bag"))
		if bag.has("items"):
			text += ": %d item%s" % [int(bag["items"]), "" if int(bag["items"]) == 1 else "s"]
		if bool(bag.get("sealed", false)):
			text += ", sealed"
		if pocket:
			_detail.text = text + ". Left click to put it in the vault, right click to open."
		else:
			_detail.text = text + ". Left click to take, right click to open."
		return
	var item_name := String(row.get("name", row.get("id", "?")))
	if bool(row.get("missing", false)):
		_detail.text = "%s x%d: its mod is not installed on this server, so it stays here." % [item_name,
			int(row.get("count", 0))]
		return
	if pocket:
		_detail.text = "%s x%d, in your pockets. Click to put it in the vault." % [item_name, int(row.get("count", 0))]
		return
	_detail.text = "%s x%d. Click to take." % [item_name, int(row.get("count", 0))]


# ------------------------------------------------------------------ clicks

func _vault_click(button: int, row: Dictionary) -> void:
	var index := int(row.get("index", -1))
	if index < 0 or bool(row.get("missing", false)):
		return
	if row.get("bag") is Dictionary:
		var bag: Dictionary = row["bag"]
		if button == MOUSE_BUTTON_RIGHT:
			net.request("bag_open", {"where": "vault", "index": index, "uid": String(bag.get("uid", ""))})
		elif button == MOUSE_BUTTON_LEFT:
			net.request("vault_take", {"index": index, "count": 1})
		return
	if button == MOUSE_BUTTON_LEFT:
		net.request("vault_take", {"index": index, "count": int(row.get("count", 0))})


## A pocket slot: left click puts the whole stack in the vault; right click on a bag opens it.
func _pocket_click(button: int, row: Dictionary) -> void:
	var slot := int(row.get("slot", -1))
	if slot < 0:
		return
	if button == MOUSE_BUTTON_RIGHT and row.get("bag") is Dictionary:
		var bag: Dictionary = row["bag"]
		net.request("bag_open", {"where": "pocket", "index": slot, "uid": String(bag.get("uid", ""))})
	elif button == MOUSE_BUTTON_LEFT:
		net.request("vault_put", {"slot": slot, "id": String(row.get("id", "")), "count": 0})


## Every slot of the local player's pockets, read from the synced inventory, as rows the slot drawing takes:
## {slot, id, name, count, wear, bag?} for a full slot, {} for an empty one.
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
		var entry := {"slot": i, "id": id, "count": int(row.get("count", 0)), "wear": Inventory.wear_of(row),
			"name": ItemDB.display_name(StringName(id)) if ItemDB.has_item(StringName(id)) else id}
		if id == BAG_ID:
			var head := _header(row)
			entry["bag"] = {"uid": String(head.get("uid", "")), "label": String(head.get("label", "Bag"))}
		out.append(entry)
	return out


static func _header(row: Dictionary) -> Dictionary:
	var contents: Variant = row.get("contents", [])
	if contents is Array and not (contents as Array).is_empty() and contents[0] is Dictionary:
		var head: Variant = (contents[0] as Dictionary).get(HEADER)
		if head is Dictionary:
			return head
	return {}
