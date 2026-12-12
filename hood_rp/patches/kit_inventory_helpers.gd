


## HOOD RP kit: the inventory's Kit and Disguise tabs (hood_rp mod.json; views/kit.gd, docs/kit.md).
## Copyright (c) 2026 Rekington. Appended to ui/inventory_window.gd.
## On an RP server with kitting on, the sheet gets two more tab tiles after Pockets and Character, drawn with the
## game's own glyphs: KIT (`gear`, a cog) and DISGUISE (`face`). Each is a page of the game's own inventory slots:
##   Kit:      Head, Mask, Chest armor, Legs armor (worn only while kitted; a filled Head replaces your hat).
##   Disguise: Head, Glasses, Body, Gloves, Pants, Boots (replace your clothes slot by slot while kitted).
## A slot names a piece that stays in your pockets (the server keeps the sets). Left click puts the next matching
## piece from your pockets in the slot (after the last: empty); right click closes, as on the Character tab. Changes
## only while civilian. The Character tab (Clothes) no longer shows Mask, Chest armor and Legs armor slots.
## Off the RP server (or kitting off) the extra tiles are hidden and the window is the game's own.
const __HOOD_RP_KIT_TABS := [["kit", &"gear", "Kit"], ["disguise", &"face", "Disguise"]]
const __HOOD_RP_KIT_SET_SLOTS := {"kit": [1, 9, 5, 6], "disguise": [1, 8, 2, 7, 3, 4]}
const __HOOD_RP_KIT_HIDE_WORN := [9, 5, 6]
const __HOOD_RP_KIT_FOOTER := "[LMB] Next piece from your pockets  [RMB] Close"
const __HOOD_RP_KIT_INTRO := {
	"kit": "KIT. Goes on when you kit up (K) and off when you put your gear away. A Head here replaces your hat. Every piece adds kitting time.",
	"disguise": "DISGUISE. Replaces your clothes while kitted; empty slots keep yours. Each piece adds a lot of kitting time."}
var __hood_rp_kit_ui := {}   # set -> {page, hint, slots: {slot: InventorySlot}}


func __hood_rp_kit_view() -> Object:
	var kit: Variant = Engine.get_meta(&"hood_rp_kit") if Engine.has_meta(&"hood_rp_kit") else null
	return kit as Object if kit is Object and is_instance_valid(kit) else null


func __hood_rp_kit_live() -> bool:
	var kit := __hood_rp_kit_view()
	return kit != null and kit.has_method(&"sets_on") and bool(kit.call(&"sets_on"))


## Called from _build_sheet_tab_tiles before its sync: the two pages and their tiles.
func __hood_rp_kit_tabs(row: Control) -> void:
	if sheet_tabs == null or row == null or _slot_scene == null or not __hood_rp_kit_ui.is_empty():
		return
	for tab: Array in __HOOD_RP_KIT_TABS:
		var set_name := String(tab[0])
		var page := VBoxContainer.new()
		page.name = "HoodRp%s" % String(tab[2])
		page.add_theme_constant_override("separation", 8)
		var intro := UITheme.make_label(String(__HOOD_RP_KIT_INTRO[set_name]), UITheme.FONT_SM, UITheme.TEXT_DIM)
		intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		intro.custom_minimum_size = Vector2(200, 0)
		page.add_child(intro)
		var grid := GridContainer.new()
		grid.columns = worn_grid.columns if worn_grid != null else 3
		grid.add_theme_constant_override("h_separation", worn_grid.get_theme_constant(&"h_separation") if worn_grid != null else 8)
		grid.add_theme_constant_override("v_separation", worn_grid.get_theme_constant(&"v_separation") if worn_grid != null else 8)
		page.add_child(grid)
		var slots := {}
		for slot_id: int in __HOOD_RP_KIT_SET_SLOTS[set_name]:
			var column := VBoxContainer.new()
			column.add_theme_constant_override("separation", 4)
			column.alignment = BoxContainer.ALIGNMENT_CENTER
			var label := UITheme.make_label(ItemData.armor_slot_name(slot_id), UITheme.FONT_SM, UITheme.TEXT_DIM)
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.custom_minimum_size = Vector2(72, 0)
			column.add_child(label)
			var slot := _slot_scene.instantiate() as InventorySlot
			slot.slot_index = slot_id
			slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			column.add_child(slot)
			grid.add_child(column)
			slot.show_item(&"")
			var which := set_name
			slot.clicked.connect(func (index: int, button: int) -> void: __hood_rp_kit_click(which, index, button))
			slots[slot_id] = slot
		var hint := UITheme.make_label("", UITheme.FONT_SM, UITheme.TEXT_DIM)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size = Vector2(200, 0)
		page.add_child(hint)
		sheet_tabs.add_child(page)
		var tile := StoreBuildPanel.TabTile.new()
		tile.name = "Tab_%s" % String(tab[2])
		tile.glyph = tab[1]
		tile.tooltip_text = String(tab[2])
		tile.custom_minimum_size = SHEET_TAB_SIZE
		tile.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		Juicy.attach(tile)
		var index := page.get_index()
		tile.pressed.connect(func () -> void:
			if sheet_tabs.current_tab != index:
				sheet_tabs.current_tab = index
				Sfx.play_ui(&"ui_click", -14.0))
		row.add_child(tile)
		_tab_tiles.append(tile)
		__hood_rp_kit_ui[set_name] = {"page": page, "hint": hint, "slots": slots, "tile": tile}
	__hood_rp_kit_sync()


## Shows or hides the extra tiles and the Character tab's Kit slots, keeps the view's signal, refreshes the pages.
func __hood_rp_kit_sync() -> void:
	if __hood_rp_kit_ui.is_empty():
		return
	var live := __hood_rp_kit_live()
	for set_name: String in __hood_rp_kit_ui:
		var tile: Variant = (__hood_rp_kit_ui[set_name] as Dictionary).get("tile")
		if is_instance_valid(tile):
			(tile as Control).visible = live
	for slot: InventorySlot in _worn_slots:
		if is_instance_valid(slot) and slot.get_parent() is Control:
			(slot.get_parent() as Control).visible = not (live and __HOOD_RP_KIT_HIDE_WORN.has(slot.slot_index))
	if not live and sheet_tabs != null and sheet_tabs.current_tab > CHARACTER_TAB:
		sheet_tabs.current_tab = 0
	var kit := __hood_rp_kit_view()
	if kit != null and kit.has_signal(&"state_changed") and not kit.is_connected(&"state_changed", __hood_rp_kit_refresh):
		kit.connect(&"state_changed", __hood_rp_kit_refresh)
	__hood_rp_kit_refresh()


## Each set slot shows its piece: dim when it is no longer in your pockets, marked worn when it is on you.
func __hood_rp_kit_refresh() -> void:
	if __hood_rp_kit_ui.is_empty() or _player == null or _player.inventory == null:
		return
	var kit := __hood_rp_kit_view()
	var sets: Variant = kit.call(&"sets") if kit != null and kit.has_method(&"sets") else {}
	var have := __hood_rp_kit_have()
	for set_name: String in __hood_rp_kit_ui:
		var ui: Dictionary = __hood_rp_kit_ui[set_name]
		var chosen: Variant = (sets as Dictionary).get(set_name, {}) if sets is Dictionary else {}
		for slot_id: int in ui["slots"]:
			var slot: InventorySlot = ui["slots"][slot_id]
			if not is_instance_valid(slot):
				continue
			var id := String((chosen as Dictionary).get(str(slot_id), "")) if chosen is Dictionary else ""
			var worn: bool = id != "" and _player.worn_id(slot_id) == id
			slot.show_item(StringName(id), _player.worn_wear(slot_id) if worn else 1.0)
			slot.set_equipped(worn)
			slot.modulate.a = 0.4 if id != "" and not worn and int(have.get(id, 0)) <= 0 else 1.0


## {id: count} of the pockets.
func __hood_rp_kit_have() -> Dictionary:
	var out := {}
	if _player == null or _player.inventory == null:
		return out
	for raw: Variant in _player.inventory.slots:
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			var id := String((raw as Dictionary).get("id", ""))
			if id != "":
				out[id] = int(out.get(id, 0)) + 1
	return out


## Left click: the next piece for this slot from your pockets (or the one you wear there), then empty.
func __hood_rp_kit_click(set_name: String, slot_id: int, button: int) -> void:
	if button == MOUSE_BUTTON_RIGHT:
		close()
		return
	if button != MOUSE_BUTTON_LEFT or _player == null or _player.inventory == null:
		return
	var kit := __hood_rp_kit_view()
	var ui: Dictionary = __hood_rp_kit_ui.get(set_name, {})
	var hint: Variant = ui.get("hint")
	if kit == null:
		return
	if String(kit.call(&"mode")) != "civ":
		if hint is Label:
			(hint as Label).text = "Put your gear away before you change your %s." % set_name
		return
	var choices: Array = []
	var ids: Array = __hood_rp_kit_have().keys()
	var on_now := String(_player.worn_id(slot_id))
	if on_now != "" and not ids.has(on_now):
		ids.append(on_now)
	ids.sort()
	for id: Variant in ids:
		var item := ItemDB.get_item(StringName(String(id)))
		if item != null and item.is_armor() and int(item.armor_slot) == slot_id:
			choices.append(String(id))
	var sets: Variant = kit.call(&"sets")
	var chosen: Variant = (sets as Dictionary).get(set_name, {}) if sets is Dictionary else {}
	var current := String((chosen as Dictionary).get(str(slot_id), "")) if chosen is Dictionary else ""
	var next := ""
	if choices.is_empty() and current == "":
		if hint is Label:
			(hint as Label).text = "No %s piece in your pockets." % ItemData.armor_slot_name(slot_id)
		return
	var at := choices.find(current)
	if at + 1 < choices.size():
		next = String(choices[at + 1])
	if hint is Label:
		(hint as Label).text = ("%s: %s" % [ItemData.armor_slot_name(slot_id), ItemDB.display_name(StringName(next))]) \
			if next != "" else "%s left empty." % ItemData.armor_slot_name(slot_id)
	kit.call(&"assign", set_name, slot_id, next)
	Sfx.play_ui(&"ui_menu_click", -12.0)


## _sync_footer: on the Kit and Disguise tabs, their own hint line. True when it set it.
func __hood_rp_kit_footer() -> bool:
	if footer == null or sheet_tabs == null or _tab != Tab.INVENTORY or sheet_tabs.current_tab <= CHARACTER_TAB:
		return false
	InputHints.show_in(footer, __HOOD_RP_KIT_FOOTER)
	if _drop_hint != null:
		_drop_hint.visible = false
	return true
