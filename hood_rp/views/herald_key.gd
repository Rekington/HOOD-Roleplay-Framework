extends Node
## The folded note of the Herald's Small Ads: this week's words, in pencil (row 8; design docs/research/herald_newsroom.md
## 4.13.7). MIT License, Copyright (c) 2026 Rekington. Server: hood_rp_server modules/herald_smallads.gd (message shapes
## there). Docs: docs/herald_smallads.md. Shows and asks only.
##
## - Registers the item `hood_rp_herald_key` always (also with the switch off), so kept notes stay in saves. Its picture
##   and model come from tools/make_item_icons.py (parts/item_looks.gd puts them on).
## - A double-click on a note in your pockets (patches/newspaper_double_click.gd) asks the server; it unfolds with a bar
##   (views/territory.gd `territory_step`, walking off stops it), then the words of that note's week come to you only.
##   Nothing of it is kept here after the window closes.
## - Does nothing on a server that isn't ours: a double-click is then the game's own.
## Engine.get_meta(&"hood_rp_herald_key"): open_slot(index) -> bool, show_note(note) (the tester's made up note).
##
## Messages: herald_key_open {slot}; herald_key {ok, title, lines, week} | {ok: false, reason}; herald_key_close {}.
## Game pieces used: hood.ui window / open / close / text / title / button / toast; UIManager.find_window; ItemDB.

const META := &"hood_rp_herald_key"
const WINDOW := &"hood_rp_herald_key"
const FEATURE := "smallads"
const KEY_ITEM := &"hood_rp_herald_key"
## Equal to hood_rp_server modules/herald_smallads.gd ITEM_FIELDS.
const ITEM_FIELDS := {
	"display_name": "A folded note",
	"description": "Pencil on a page from a notebook. Double-click to read.",
	"category": 5,
	"max_stack": 1,
	"sell_value": 0,
	"buy_price": 0,
	"illegal": false,
	"is_scrappable": false,
	"tint": Color(0.93, 0.90, 0.80),
	"icon_shape": 0,
	"mesh_kind": 1,
	"mesh_size": Vector3(0.10, 0.01, 0.14),
}
const WIDTH := 560
const TEXT_WIDTH := 520.0
const PENCIL := Color(0.30, 0.30, 0.34)

var hood
var net: Node
var _box: VBoxContainer
var _note := {}
var _asked := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	if not ItemDB.has_item(KEY_ITEM):
		hood.items.create(KEY_ITEM, ITEM_FIELDS, "hood_rp")
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "A folded note", func(b: VBoxContainer, _w: Node) -> void: _box = b,
		{"width": WIDTH, "on_open": func(_w: Node) -> void: _draw(), "on_close": _on_close})
	net.on("herald_key", _on_key)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_note = {}
			hood.ui.close(WINDOW))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	return net != null and net.active and net.feature_on(FEATURE)


## InventoryWindow double-click: a note in this slot of our pockets? True when handled.
func open_slot(index: int) -> bool:
	if not is_on():
		return false
	var player = hood.player()
	if player == null or not is_instance_valid(player) or player.get(&"inventory") == null:
		return false
	var slots: Array = player.inventory.slots
	if index < 0 or index >= slots.size() or String(slots[index].get("id", "")) != String(KEY_ITEM):
		return false
	_asked = true
	net.request("herald_key_open", {"slot": index})
	return true


func _on_key(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	_asked = false
	if not bool(d.get("ok", false)):
		hood.ui.toast(String(d.get("reason", d.get("text", ""))), 2)
		return
	show_note(d)


## Shows a note. Also used by parts/selftest_smallads.gd with a made up one (nothing is asked of the server).
func show_note(note: Dictionary) -> void:
	_note = note
	for id: StringName in [&"inventory"]:
		var w: Object = UIManager.find_window(id)
		if w != null and bool(w.get(&"is_open")):
			w.call(&"close")
	if is_open():
		_draw()
	else:
		hood.ui.open(WINDOW)


func is_open() -> bool:
	var w: Object = UIManager.find_window(WINDOW)
	return w != null and bool(w.get(&"is_open"))


func _on_close(_w: Node) -> void:
	if _asked and net != null:
		net.request("herald_key_close", {})   # the bar of unfolding may be running
	_asked = false
	_note = {}


func _draw() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_box.add_child(_named("NoteTitle", hood.ui.title(String(_note.get("title", "A folded note")))))
	for line: Variant in _note.get("lines", []):
		var label: Label = hood.ui.text(str(line), true)
		label.name = "NoteLine"
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = TEXT_WIDTH
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.add_theme_color_override("font_color", PENCIL.lightened(0.55))
		_box.add_child(label)
	_box.add_child(_named("NoteFold", hood.ui.button("FOLD IT AWAY", func() -> void: hood.ui.close(WINDOW))))


func _named(id: String, c: Control) -> Control:
	c.name = id
	return c
