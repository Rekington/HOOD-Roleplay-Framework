extends Node
## Other people's mods beside ours (F12.6). MIT License, Copyright (c) 2026 Rekington. Docs: docs/other_mods.md.
##
## Nothing of another mod is in here: this part only looks whether one is loaded and, where it covers a screen of the
## game that our patches hang on, asks our own pieces the same thing by another way. Server switch `mods_beside`
## (hood_rp_server main.gd FEATURES); off, or on a server that is not ours, this part does nothing.
##
## Reshape UI (mod id reshape_inventory) draws its own bag over the game's inventory window and never calls the
## window's double click. Our openers hang on that double click (mod.json: phones_double_click.gd,
## wallet_double_click.gd, newspaper_double_click.gd), so under it a phone, a wallet, a Herald or a printed sheet
## did not open. Here a double click on one of its pocket slots asks the same openers, with the same slot number,
## in the same order. Its own double click still runs as it does.
## Engine.get_meta(&"hood_rp_mods_beside").

const META := &"hood_rp_mods_beside"
const FEATURE := "mods_beside"
const LOADER := ^"/root/HoodModLoader"
## Mod ids we know of. The Outfitters and Vault ids are a guess (their files are not on this PC); Outfitters is also
## found by the "Backpacks" node Reshape UI itself looks for.
const KNOWN := {
	"reshape_inventory": "Reshape UI",
	"reshape_arms": "Reshape Arms",
	"reshape_outfitters": "Reshape Outfitters",
	"reshape_vault": "Reshape Vault",
	"better-casino": "Better Casino",
}
## Reshape UI's own files: a slot of its bag is a Control made by one of them.
const RESHAPE_UI_DIR := "res://mods/reshape_inventory/"
const SLOT_BAG := 0            # its slots' `kind` for a pocket slot
const CLIMB := 4               # how far up from the control under the mouse a slot may be
## Our openers, as the window's double click asks them (mod.json order).
const OPENERS := [&"hood_rp_phone_item", &"hood_rp_wallets", &"hood_rp_newspaper", &"hood_rp_desk_printer"]
const NOTE := "Reshape UI is on: the Kit and Disguise tabs are under its bag."

var hood
var net: Node
var _found := {}               # mod id -> true, filled once the loader is there
var _looked := false
var _noted := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	return net != null and bool(net.active) and bool(net.feature_on(FEATURE))


# ------------------------------------------------------------------ which mods are here

## {mod id: true} for every known mod that is loaded. Read once: mods do not come and go while the game runs.
func loaded() -> Dictionary:
	if _looked:
		return _found
	var loader: Node = get_node_or_null(LOADER)
	if loader == null:
		return {}
	_looked = true
	for id: String in KNOWN:
		if _has_mod(loader, id):
			_found[id] = true
	if not _found.has("reshape_outfitters"):
		for m: Node in loader.get_children():
			var bp: Node = m.get_node_or_null(^"Backpacks")
			if bp != null and bp.has_method(&"kind_of"):
				_found["reshape_outfitters"] = true
				break
	if not _found.is_empty():
		var names := PackedStringArray()
		for id: String in _found:
			names.append(String(KNOWN[id]))
		hood.log_info("other mods beside ours: %s (docs/other_mods.md)" % ", ".join(names), "hood_rp")
	return _found


func has_other(id: String) -> bool:
	return loaded().has(id)


static func _has_mod(loader: Node, id: String) -> bool:
	if loader.has_method(&"is_mod_loaded") and bool(loader.call(&"is_mod_loaded", id)):
		return true
	return loader.get_node_or_null(NodePath(id)) != null


# ------------------------------------------------------------------ Reshape UI's bag

## The pocket slot a Reshape UI slot stands for, -1 for none. Pure: `props` holds the slot's kind, index and item_id,
## `path` its script's file, `held` what our own pockets hold at that index.
static func bag_index(props: Dictionary, path: String, held: StringName) -> int:
	if not path.begins_with(RESHAPE_UI_DIR):
		return -1
	var kind: Variant = props.get("kind")
	var index: Variant = props.get("index")
	var id: Variant = props.get("item_id")
	if not kind is int or not index is int or not (id is StringName or id is String):
		return -1
	if int(kind) != SLOT_BAG or int(index) < 0 or String(id) == "" or StringName(String(id)) != held:
		return -1
	return int(index)


func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or not mb.double_click or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if not is_on() or not has_other("reshape_inventory"):
		return
	var index := _slot_under_mouse()
	if index >= 0:
		_open(index)


## A pocket slot of Reshape UI's bag under the mouse while the inventory is open and not at a container, or -1.
func _slot_under_mouse() -> int:
	var win: Object = UIManager.find_window(&"inventory")
	if win == null or not bool(win.get(&"is_open")):
		return -1
	if win.has_method(&"_storage_mode") and bool(win.call(&"_storage_mode")):
		return -1
	var player: Node = hood.player()
	if player == null or not is_instance_valid(player) or player.get(&"inventory") == null:
		return -1
	var slots: Variant = (player.get(&"inventory") as Object).get(&"slots")
	if not slots is Array or not win is Node:
		return -1
	var node: Node = (win as Node).get_viewport().gui_get_hovered_control()
	var steps := 0
	while node != null and steps < CLIMB:
		var script: Script = node.get_script() as Script
		if script != null and "item_id" in node and "index" in node and "kind" in node:
			var index: Variant = node.get(&"index")
			var held: StringName = &""
			if index is int and int(index) >= 0 and int(index) < (slots as Array).size():
				var row: Variant = (slots as Array)[int(index)]
				if row is Dictionary:
					held = StringName(String((row as Dictionary).get("id", "")))
			var props := {"kind": node.get(&"kind"), "index": index, "item_id": node.get(&"item_id")}
			return bag_index(props, script.resource_path, held)
		node = node.get_parent()
		steps += 1
	return -1


## As the window's own double click: the first opener that takes the slot opens it.
func _open(index: int) -> void:
	for key: StringName in OPENERS:
		var opener: Object = Engine.get_meta(key) if Engine.has_meta(key) else null
		if opener != null and is_instance_valid(opener) and opener.has_method(&"open_slot") \
				and bool(opener.call(&"open_slot", index)):
			_note_once()
			return


## Once a session, after we opened something from under Reshape UI: where the Kit and Disguise tabs went.
func _note_once() -> void:
	if _noted:
		return
	_noted = true
	hood.ui.toast(NOTE, 0)
