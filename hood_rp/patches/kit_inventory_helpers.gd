## HOOD RP kit: the inventory's Kit and Disguise tabs, and the item menu (hood_rp mod.json; views/kit.gd, docs/kit.md).
## MIT License, Copyright (c) 2026 Rekington. Appended to ui/inventory_window.gd.
## On an RP server with kitting on, the sheet gets two more tab tiles after Pockets and Character, drawn with the
## game's own glyphs: KIT (`gear`, a cog; your main set) and DISGUISE (`face`). Each is a page of the game's own
## inventory slots:
##   Kit:      Head, Mask, Chest armor, Legs armor (worn only while kitted; a filled Head replaces your hat).
##   Disguise: Head, Glasses, Body, Gloves, Pants, Boots (replace your clothes slot by slot while kitted).
## A slot HOLDS its piece (J1): it leaves your pockets and the server keeps it. Marked like the game's worn mark: a
## green ON when worn (kitted), a red OFF when it sits in the slot. Left click an empty slot puts the first matching
## piece from your pockets in it; left click a filled one takes it back to your pockets. Changes only while civilian.
## The Character tab (Clothes) no longer shows Mask, Chest armor and Legs armor slots.
## Item menu (J1, patches/kit_inventory_menu.gd on _on_sheet_gui_input): on an RP server a right click over a pocket
## item opens a small menu in the game's window look: Open (a phone), Look at card and Tear up card (a business card),
## Wear (clothing) or Hold (hotbar), Set as main
## set / Set as disguise (clothing that fits a slot there, kitting on), Split (a stack), Drop. Over a Kit or Disguise
## slot: Back to pockets, and Put in / Swap for each matching pocket piece. Elsewhere right click closes, as before.
## Off the RP server (or kitting off) the extra tiles are hidden and the window is the game's own.
const __HOOD_RP_KIT_TABS := [["kit", &"gear", "Kit"], ["disguise", &"face", "Disguise"]]
const __HOOD_RP_KIT_SET_SLOTS := {"kit": [1, 9, 5, 6], "disguise": [1, 8, 2, 7, 3, 4]}
const __HOOD_RP_KIT_HIDE_WORN := [9, 5, 6]
const __HOOD_RP_KIT_FOOTER := "[LMB] Put in / take out  [RMB] Options"
const __HOOD_RP_KIT_INTRO := {
	"kit": "KIT, your main set. Pieces here are kept for you, out of your pockets. They go on when you kit up (KIT on the Z menu) and come back here when you put your gear away. A Head here replaces your hat. Every piece adds kitting time.",
	"disguise": "DISGUISE. Kept for you, out of your pockets. Replaces your clothes while kitted; empty slots keep yours. Each piece adds a lot of kitting time."}
const __HOOD_RP_MENU_MAX_PUT := 6   # Put in / Swap for lines on a set slot's menu
var __hood_rp_kit_ui := {}   # set -> {page, hint, tile, slots: {slot: InventorySlot}, off: {slot: Label}}
var __hood_rp_menu: Control           # the item menu overlay (built on first use)
var __hood_rp_menu_panel: PanelContainer
var __hood_rp_menu_title: Label
var __hood_rp_menu_box: VBoxContainer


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
		var offs := {}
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
			var off := Label.new()   # the red OFF beside the game's green ON (InventorySlot._worn_mark), same place
			off.name = "HoodRpOff"
			off.text = "OFF"
			off.visible = false
			off.mouse_filter = Control.MOUSE_FILTER_IGNORE
			off.position = Vector2(28, 1)
			off.add_theme_font_size_override("font_size", 10)
			off.add_theme_color_override("font_color", UITheme.ERROR)
			slot.add_child(off)
			offs[slot_id] = off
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
		__hood_rp_kit_ui[set_name] = {"page": page, "hint": hint, "slots": slots, "off": offs, "tile": tile}
	__hood_rp_kit_sync()


## Shows or hides the extra tiles and the Character tab's Kit slots, keeps the view's signal, refreshes the pages.
func __hood_rp_kit_sync() -> void:
	__hood_rp_menu_hide()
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


## Each set slot shows the piece it holds: green ON when worn (kitted), red OFF when it sits in the slot.
func __hood_rp_kit_refresh() -> void:
	if __hood_rp_kit_ui.is_empty() or _player == null or _player.inventory == null:
		return
	for set_name: String in __hood_rp_kit_ui:
		var ui: Dictionary = __hood_rp_kit_ui[set_name]
		for slot_id: int in ui["slots"]:
			var slot: InventorySlot = ui["slots"][slot_id]
			if not is_instance_valid(slot):
				continue
			var entry := __hood_rp_kit_entry(set_name, slot_id)
			var id := String(entry.get("id", ""))
			var on: bool = id != "" and bool(entry.get("on", false)) and _player.worn_id(slot_id) == id
			slot.show_item(StringName(id), _player.worn_wear(slot_id) if on else float(entry.get("wear", 1.0)))
			slot.set_equipped(on)
			slot.modulate.a = 1.0
			var off: Variant = (ui.get("off", {}) as Dictionary).get(slot_id)
			if off is Label and is_instance_valid(off):
				(off as Label).visible = id != "" and not on


## The server's entry for a set slot: {id, on, wear}, or {} when empty.
func __hood_rp_kit_entry(set_name: String, slot_id: int) -> Dictionary:
	var kit := __hood_rp_kit_view()
	var sets: Variant = kit.call(&"sets") if kit != null and kit.has_method(&"sets") else {}
	var chosen: Variant = (sets as Dictionary).get(set_name, {}) if sets is Dictionary else {}
	var entry: Variant = (chosen as Dictionary).get(str(slot_id), {}) if chosen is Dictionary else {}
	return entry if entry is Dictionary else {}


## Pocket pieces that fit a slot: [[pocket index, id]], one per kind, the first copy of each.
func __hood_rp_kit_fits(slot_id: int) -> Array:
	var out: Array = []
	var seen := {}
	if _player == null or _player.inventory == null:
		return out
	for i in _player.inventory.slots.size():
		var id := String(_player.inventory.slot_id(i))
		if id == "" or seen.has(id):
			continue
		var item := ItemDB.get_item(StringName(id))
		if item != null and item.is_armor() and int(item.armor_slot) == slot_id:
			seen[id] = true
			out.append([i, id])
	return out


func __hood_rp_kit_set_name(set_name: String) -> String:
	return "main set" if set_name == "kit" else set_name


func __hood_rp_kit_hint(set_name: String, text: String) -> void:
	var hint: Variant = (__hood_rp_kit_ui.get(set_name, {}) as Dictionary).get("hint")
	if hint is Label and is_instance_valid(hint):
		(hint as Label).text = text


## Left click: a filled slot's piece back to your pockets; an empty slot takes the first matching pocket piece.
func __hood_rp_kit_click(set_name: String, slot_id: int, button: int) -> void:
	if button == MOUSE_BUTTON_RIGHT:
		close()
		return
	if button != MOUSE_BUTTON_LEFT or _player == null or _player.inventory == null:
		return
	var kit := __hood_rp_kit_view()
	if kit == null:
		return
	var label := ItemData.armor_slot_name(slot_id)
	if String(kit.call(&"mode")) != "civ":
		__hood_rp_kit_hint(set_name, "Put your gear away before you change your %s." % __hood_rp_kit_set_name(set_name))
		return
	var held := String(__hood_rp_kit_entry(set_name, slot_id).get("id", ""))
	if held != "":
		__hood_rp_kit_hint(set_name, "%s back to your pockets." % ItemDB.display_name(StringName(held)))
		kit.call(&"assign", set_name, slot_id, "")
	else:
		var fits := __hood_rp_kit_fits(slot_id)
		if fits.is_empty():
			__hood_rp_kit_hint(set_name, "No %s piece in your pockets." % label)
			return
		var first: Array = fits[0]
		__hood_rp_kit_hint(set_name, "%s: %s" % [label, ItemDB.display_name(StringName(String(first[1])))])
		kit.call(&"assign", set_name, slot_id, String(first[1]), int(first[0]))
	Sfx.play_ui(&"ui_menu_click", -12.0)


# ------------------------------------------------------------------ the item menu (J1)

func __hood_rp_rp_on() -> bool:
	var net: Variant = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
	return net is Object and is_instance_valid(net) and bool((net as Object).get(&"active"))


## _on_sheet_gui_input (patches/kit_inventory_menu.gd): a right click over an item on the sheet opens its menu.
## True when it did (the window then stays open).
func __hood_rp_menu_click() -> bool:
	if not __hood_rp_rp_on() or _player == null or _player.inventory == null or _tab != Tab.INVENTORY \
			or sheet_tabs == null or _hover_face != 1 or _drop_prompt_open():
		return false
	if sheet_tabs.current_tab == 0:
		var index := _hovered_slot_index()
		if index < 0 or index >= _player.inventory.slots.size() or _player.inventory.is_slot_empty(index):
			return false
		var entries := __hood_rp_menu_entries(index)
		if entries.is_empty():
			return false
		__hood_rp_menu_show(ItemDB.display_name(_player.inventory.slot_id(index)), entries)
		return true
	if sheet_tabs.current_tab <= CHARACTER_TAB:
		return false
	for set_name: String in __hood_rp_kit_ui:
		var ui: Dictionary = __hood_rp_kit_ui[set_name]
		if not is_instance_valid(ui.get("page")) or (ui["page"] as Control).get_index() != sheet_tabs.current_tab:
			continue
		for slot_id: int in ui["slots"]:
			var slot: Variant = ui["slots"][slot_id]
			if not is_instance_valid(slot) or not (slot as InventorySlot).is_hovered():
				continue
			var entries := __hood_rp_kit_entries(set_name, slot_id)
			if entries.is_empty():
				var kit := __hood_rp_kit_view()
				__hood_rp_kit_hint(set_name, ("Put your gear away before you change your %s." % __hood_rp_kit_set_name(set_name))
					if kit != null and String(kit.call(&"mode")) != "civ"
					else "No %s piece in your pockets." % ItemData.armor_slot_name(slot_id))
				return true
			var held := String(__hood_rp_kit_entry(set_name, slot_id).get("id", ""))
			__hood_rp_menu_show(ItemDB.display_name(StringName(held)) if held != "" else ItemData.armor_slot_name(slot_id), entries)
			return true
	return false


## The menu of a pocket item: [[label, Callable]]. The game's own actions where it has them, then ours.
func __hood_rp_menu_entries(index: int) -> Array:
	var out: Array = []
	if _player == null or _player.inventory == null or index < 0 or index >= _player.inventory.slots.size():
		return out
	var inv := _player.inventory
	var id := inv.slot_id(index)
	var item := ItemDB.get_item(id)
	if item == null:
		return out
	var phone := __hood_rp_menu_phone(id)
	if phone != null:
		out.append(["Open", func () -> void: phone.call(&"open_slot", index)])
	var cards: Variant = Engine.get_meta(&"hood_rp_front_cards") if Engine.has_meta(&"hood_rp_front_cards") else null
	if cards is Object and is_instance_valid(cards):   # a business card: Look at card, Tear up card (views/front_cards.gd)
		out.append_array((cards as Object).call(&"menu_entries", index, id))
	var bins: Variant = Engine.get_meta(&"hood_rp_city_bins") if Engine.has_meta(&"hood_rp_city_bins") else null
	if bins is Object and is_instance_valid(bins):   # perfume: Put on (views/city_bins.gd)
		out.append_array((bins as Object).call(&"menu_entries", index, id))
	var house_keys: Variant = Engine.get_meta(&"hood_rp_house_keys") if Engine.has_meta(&"hood_rp_house_keys") else null
	if house_keys is Object and is_instance_valid(house_keys):   # a house key: Look at key (parts/house_keys.gd)
		out.append_array((house_keys as Object).call(&"menu_entries", index, id))
	if item.is_armor():
		out.append(["Wear", func () -> void: _wear_slot(index)])
	elif index < Inventory.HOTBAR_SIZE:
		out.append(["Hold", func () -> void: inv.request_select(index)])
	var kit := __hood_rp_kit_view()
	if item.is_armor() and kit != null and __hood_rp_kit_live():
		var slot_id := int(item.armor_slot)
		for set_name: String in ["kit", "disguise"]:
			if (__HOOD_RP_KIT_SET_SLOTS[set_name] as Array).has(slot_id):
				var which := set_name
				var act := func () -> void: kit.call(&"assign", which, slot_id, String(id), index)
				out.append(["Set as main set" if which == "kit" else "Set as disguise", act])
	if inv.slot_count_at(index) > 1:
		out.append(["Split", func () -> void: split_stack(1, index)])
	out.append(["Drop", func () -> void: __hood_rp_menu_drop(index)])
	return out


## The labels of a pocket item's menu (the tester reads them).
func __hood_rp_menu_labels(index: int) -> PackedStringArray:
	var out := PackedStringArray()
	for e: Array in __hood_rp_menu_entries(index):
		out.append(String(e[0]))
	return out


## The menu of a Kit or Disguise slot: Back to pockets, then Put in / Swap for each fitting pocket piece. Civilian only.
func __hood_rp_kit_entries(set_name: String, slot_id: int) -> Array:
	var out: Array = []
	var kit := __hood_rp_kit_view()
	if kit == null or String(kit.call(&"mode")) != "civ":
		return out
	var held := String(__hood_rp_kit_entry(set_name, slot_id).get("id", ""))
	if held != "":
		out.append(["Back to pockets", func () -> void: kit.call(&"assign", set_name, slot_id, "")])
	for fit: Array in __hood_rp_kit_fits(slot_id):
		if String(fit[1]) == held:
			continue
		if out.size() > __HOOD_RP_MENU_MAX_PUT:
			break
		var at := int(fit[0])
		var id := String(fit[1])
		out.append(["%s %s" % ["Swap for" if held != "" else "Put in", ItemDB.display_name(StringName(id))],
			func () -> void: kit.call(&"assign", set_name, slot_id, id, at)])
	return out


## The phone part (parts/phone_item.gd) when this id is one of its phones, else null.
func __hood_rp_menu_phone(id: StringName) -> Object:
	var phone: Variant = Engine.get_meta(&"hood_rp_phone_item") if Engine.has_meta(&"hood_rp_phone_item") else null
	if not phone is Object or not is_instance_valid(phone) or not (phone as Object).has_method(&"open_slot"):
		return null
	var phone_script: Variant = (phone as Object).get_script()
	var consts: Dictionary = (phone_script as Script).get_script_constant_map() if phone_script is Script else {}
	var ids := [String(consts.get("ITEM_ID", "")), String(consts.get("FRIED_ID", ""))]
	return phone as Object if ids.has(String(id)) and String(id) != "" else null


## Drop from the menu: one at once, a stack through the game's own amount prompt.
func __hood_rp_menu_drop(index: int) -> void:
	if _player == null or _player.inventory == null or _player.inventory.is_slot_empty(index):
		return
	var have := _player.inventory.slot_count_at(index)
	if have <= 1:
		_player.inventory.request_drop(index, 1)
		Sfx.play_ui(&"ui_click", -14.0)
	else:
		_show_drop_prompt(index, have)


## The menu itself: the game's window panel and chip buttons (as its drop prompt), at the mouse, kept on screen. A
## click anywhere else closes it.
func __hood_rp_menu_show(title: String, entries: Array) -> void:
	__hood_rp_menu_build()
	for child: Node in __hood_rp_menu_box.get_children():
		child.queue_free()
	__hood_rp_menu_title.text = title
	for e: Array in entries:
		var act: Callable = e[1]
		var button := _drop_chip(String(e[0]), func () -> void:
			__hood_rp_menu_hide()
			act.call()
			Sfx.play_ui(&"ui_menu_click", -12.0))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		__hood_rp_menu_box.add_child(button)
	UITheme.apply_tree(__hood_rp_menu)
	UIManager.hide_item_tip()
	__hood_rp_menu.visible = true
	__hood_rp_menu_panel.position = __hood_rp_menu.get_local_mouse_position()
	__hood_rp_menu_place.call_deferred(__hood_rp_menu_panel.position)
	Juicy.pop_in(__hood_rp_menu_panel)
	Sfx.play_ui(&"ui_open", -16.0)


func __hood_rp_menu_place(at: Vector2) -> void:
	if __hood_rp_menu == null or not is_instance_valid(__hood_rp_menu_panel):
		return
	__hood_rp_menu_panel.reset_size()
	var room := __hood_rp_menu.size - __hood_rp_menu_panel.size
	__hood_rp_menu_panel.position = Vector2(clampf(at.x, 0.0, maxf(room.x, 0.0)), clampf(at.y, 0.0, maxf(room.y, 0.0)))


func __hood_rp_menu_hide() -> void:
	if __hood_rp_menu != null and is_instance_valid(__hood_rp_menu):
		__hood_rp_menu.visible = false


func __hood_rp_menu_build() -> void:
	if __hood_rp_menu != null and is_instance_valid(__hood_rp_menu):
		return
	__hood_rp_menu = Control.new()
	__hood_rp_menu.name = "HoodRpItemMenu"
	__hood_rp_menu.visible = false
	__hood_rp_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	__hood_rp_menu.set_meta(PadNav.MODAL_META, true)
	__hood_rp_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	__hood_rp_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	__hood_rp_menu.grow_vertical = Control.GROW_DIRECTION_BOTH
	__hood_rp_menu.gui_input.connect(func (event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			__hood_rp_menu_hide()
			__hood_rp_menu.accept_event())
	add_child(__hood_rp_menu)
	__hood_rp_menu_panel = PanelContainer.new()
	__hood_rp_menu_panel.name = "Panel"
	__hood_rp_menu_panel.custom_minimum_size = Vector2(170, 0)
	__hood_rp_menu.add_child(__hood_rp_menu_panel)
	UITheme.apply_window_background(__hood_rp_menu_panel)
	var pad := MarginContainer.new()
	for side: String in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 10)
	for side: String in ["top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 8)
	__hood_rp_menu_panel.add_child(pad)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 6)
	pad.add_child(inner)
	__hood_rp_menu_title = UITheme.make_label("", UITheme.FONT_SM, UITheme.ACCENT, true)
	__hood_rp_menu_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(__hood_rp_menu_title)
	__hood_rp_menu_box = VBoxContainer.new()
	__hood_rp_menu_box.add_theme_constant_override("separation", 4)
	inner.add_child(__hood_rp_menu_box)


## _sync_footer: on the Kit and Disguise tabs, their own hint line. True when it set it.
func __hood_rp_kit_footer() -> bool:
	if footer == null or sheet_tabs == null or _tab != Tab.INVENTORY or sheet_tabs.current_tab <= CHARACTER_TAB:
		return false
	InputHints.show_in(footer, __HOOD_RP_KIT_FOOTER)
	if _drop_hint != null:
		_drop_hint.visible = false
	return true
