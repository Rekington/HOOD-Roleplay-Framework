extends Node
## Bag window (cycle 7). Opens when the server answers a bag_open (sent by views/vault_window.gd) with
## bag_contents, lists what is in the bag, and asks to take things out (bag_take) or, for a bag in your pockets, to
## put things in (bag_put). Shows and asks only: the server checks every request.
##
## Also registers the bag item `hood_rp_bag` on this client, the same way the server does, so the game knows the
## item when it shows a bag in your pockets or in storage. Keep BAG_FIELDS equal to the server's
## (hood_rp_server/modules/vault.gd).
##
## Message shapes (see hood_rp_server/modules/vault.gd):
## - bag_open {where: "vault" | "pocket", index, uid}
## - bag_take {where, index, uid, row, count}
## - bag_put {where, index, uid, slot, count}: `slot` is the pocket slot to put in; only for a bag in your pockets.
## - bag_contents {ok: true, where, index, uid, label, source, packed, sealed, can_put, max_rows,
##                 rows: [{row, id, name, count, missing}]}  or  {ok: false, reason}
##
## A bag that is in the vault can only be opened at the bank: when the server closes the vault (vault_contents
## {closed: true}, the player left the bank), this window closes too if it shows a vault bag.
##
## Game and loader pieces used:
## - hood.items.derive / create (loader api/items.gd); ItemDB.has_item / get_item (autoload/item_db.gd).
## - hood.ui.window / open / close and the style kit (loader api/ui.gd); hood.player() (loader api/hood.gd).
## - Player.inventory.slots and its `changed` signal (gameplay/inventory.gd), kept in sync by the server.

const WINDOW := &"hood_rp_bag"
const BAG_ID := &"hood_rp_bag"
const BAG_BASE := &"screw_bag"
const BAG_FIELDS := {
	"display_name": "Bag",
	"max_stack": 1,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"tint": Color(0.36, 0.28, 0.2),
}

var hood
var net: Node
var _box: VBoxContainer
var _data := {}
var _watched: Object = null    # the local inventory, while the window is open


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	if not ItemDB.has_item(BAG_ID):
		var item = hood.items.derive(BAG_BASE, BAG_ID, BAG_FIELDS, "hood_rp") if ItemDB.has_item(BAG_BASE) else null
		if item == null:
			hood.items.create(BAG_ID, BAG_FIELDS, "hood_rp")
	hood.ui.window(WINDOW, "Bag", _build, {"width": 540, "on_open": _on_open, "on_close": _on_close})
	net.on("bag_contents", _on_contents)
	net.on("vault_contents", func(data: Variant) -> void:
		if data is Dictionary and bool(data.get("closed", false)) and String(_data.get("where", "")) == "vault":
			_data = {}
			hood.ui.close(WINDOW))
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_data = {}
			hood.ui.close(WINDOW))


func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_refresh()
	var player = hood.player()
	if player != null and player.get(&"inventory") != null and _watched == null:
		_watched = player.inventory
		_watched.changed.connect(_refresh)   # pocket list follows the server's inventory sync


func _on_close(_w: Node) -> void:
	if _watched != null and is_instance_valid(_watched) and _watched.changed.is_connected(_refresh):
		_watched.changed.disconnect(_refresh)
	_watched = null


func _on_contents(data: Variant) -> void:
	if not data is Dictionary:
		return
	if not bool(data.get("ok", false)):
		_data = {}
		hood.ui.close(WINDOW)   # the server already said why in a toast
		return
	_data = data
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
	if _data.is_empty():
		_box.add_child(hood.ui.text("Opening the bag...", true))
		return
	var where := String(_data.get("where", ""))
	var index := int(_data.get("index", -1))
	var uid := String(_data.get("uid", ""))
	var rows: Array = _data.get("rows", [])
	_box.add_child(hood.ui.title(String(_data.get("label", "Bag"))))
	var about := "%d / %d kinds of item" % [rows.size(), int(_data.get("max_rows", 0))]
	if int(_data.get("packed", 0)) > 0:
		about += ", packed %s" % _cdate().unix_day(int(_data["packed"]), Time.get_datetime_string_from_unix_time(int(_data["packed"]), true))
	if bool(_data.get("sealed", false)):
		about += ". Sealed: only its owner can open it"
	_box.add_child(hood.ui.text(about, true))
	_box.add_child(hood.ui.rule())

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if rows.is_empty():
		list.add_child(hood.ui.text("The bag is empty.", true))
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var at := int(row.get("row", -1))
		var count := int(row.get("count", 0))
		var text := "%s x%d" % [row.get("name", row.get("id", "?")), count]
		if bool(row.get("missing", false)):
			list.add_child(_line(text + "  (its mod is not installed)", []))
			continue
		list.add_child(_line(text, [["TAKE", func() -> void:
			net.request("bag_take", {"where": where, "index": index, "uid": uid, "row": at, "count": count})]]))
	if bool(_data.get("can_put", false)):
		list.add_child(hood.ui.rule())
		list.add_child(hood.ui.text("Put in from your pockets", true))
		for slot: Dictionary in _pocket_items(index):
			var put_count := int(slot["count"])
			var put_at := int(slot["slot"])
			list.add_child(_line("%s x%d" % [slot["name"], put_count], [["PUT", func() -> void:
				net.request("bag_put", {"where": where, "index": index, "uid": uid, "slot": put_at,
					"count": put_count})]]))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 340)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(list)
	_box.add_child(scroll)


func _line(text: String, buttons: Array) -> Control:
	var line := HBoxContainer.new()
	var label: Label = hood.ui.text(text)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_child(label)
	for b: Array in buttons:
		line.add_child(hood.ui.button(String(b[0]), b[1]))
	return line


## Pocket slots that could go into the bag: [{slot, name, count}]. Not the bag itself, no other bags, nothing unpaid.
## The server checks all of this again.
func _pocket_items(bag_slot: int) -> Array:
	var out: Array = []
	var player = hood.player()
	if player == null or player.get(&"inventory") == null:
		return out
	var slots: Array = player.inventory.slots
	for i in slots.size():
		var row: Dictionary = slots[i]
		if row.is_empty() or i == bag_slot or String(row.get("id", "")) == String(BAG_ID) \
				or String(row.get("unpaid", "")) != "":
			continue
		var data := ItemDB.get_item(StringName(String(row.get("id", ""))))
		out.append({"slot": i, "name": data.display_name if data != null else String(row.get("id", "")),
			"count": int(row.get("count", 0))})
	return out


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
