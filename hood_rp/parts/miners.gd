extends Node
## Crypto miners on this client (server: hood_rp_server modules/crypto.gd, feature `crypto`). All rights reserved (private test build, see LICENSE).,
## Copyright (c) 2026 Rekington. Docs: docs/crypto.md.
##
## - Registers the items hood_rp_miner_small / _medium / _large, derived from the game's money printers, the same way
##   the server does (keep MINER_FIELDS and KINDS equal to the server's), so the game knows them in pockets, on the
##   ground and in racks. Always, also on a server with crypto off.
## - The grey look: every money printer or item pickup whose item is a miner gets a grey film (material_overlay) over
##   its model, so a miner reads greyer than a printer with the game's own printer model and no new art.
## - The miner readout: patches/miners_status.gd and miners_readout.gd (MoneyPrinter.status_text / readout_text) ask
##   this node, Engine.get_meta(&"hood_rp_miners"):
##     status_of(printer) -> String    "Needs Power", "Tray full" or "Mining <coin>"
##     readout_of(printer) -> String   "Mined: 0.1042 CHRM"
##   from the server's shared crypto_miners {mines: {size: {id, name, tag}}, tray: {size: coins}}.
## patches/miners_is_printer.gd, miners_size_of.gd and miners_cash_total.gd make a miner mount and show like a printer
## here too (the build ghost, the rack's model, its cash readout).
##
## Game pieces used: MoneyPrinter (item_id, is_running, pocket), ItemPickup (item_id), ItemDB.has_item,
## hood.items.derive (loader api), SceneTree.node_added.

const META := &"hood_rp_miners"
const PREFIX := "hood_rp_miner_"
## Equal to hood_rp_server modules/crypto.gd MINER_FIELDS and KINDS.
const MINER_FIELDS := {
	"description": "A money printer rebuilt to mine coin instead of cash. Mount it in a printer rack on a live circuit. Slow and quiet; its coins trade downstairs at the Lucky 14.",
	"illegal": true,
}
const KINDS := {
	"small": {"id": "hood_rp_miner_small", "base": "money_printer_small", "name": "Crypto Miner (Small)",
		"tint": Color(0.34, 0.36, 0.35)},
	"medium": {"id": "hood_rp_miner_medium", "base": "money_printer_medium", "name": "Crypto Miner (Medium)",
		"tint": Color(0.33, 0.34, 0.37)},
	"large": {"id": "hood_rp_miner_large", "base": "money_printer_large", "name": "Crypto Miner (Large)",
		"tint": Color(0.25, 0.25, 0.26)},
}
## The film over a miner's model: a half see-through steel grey that washes the printer's green or blue out.
const FILM := Color(0.52, 0.53, 0.55, 0.6)

var hood
var net: Node
var _film: StandardMaterial3D
var _info := {}
var greyed := 0   # models greyed so far (the tester reads it)


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	register_items(hood)
	Engine.set_meta(META, self)
	_film = StandardMaterial3D.new()
	_film.albedo_color = FILM
	_film.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_film.metallic = 0.35
	_film.roughness = 0.55
	var shared: Variant = net.shared("crypto_miners", {})
	_info = shared if shared is Dictionary else {}
	net.shared_changed.connect(func(key: String, value: Variant) -> void:
		if key == "crypto_miners" and value is Dictionary:
			_info = value)


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


static func register_items(api) -> void:
	for size: String in KINDS:
		var kind: Dictionary = KINDS[size]
		var id := StringName(String(kind["id"]))
		var base := StringName(String(kind["base"]))
		if ItemDB.has_item(id) or not ItemDB.has_item(base):
			continue
		var fields := MINER_FIELDS.duplicate()
		fields["display_name"] = String(kind["name"])
		fields["tint"] = kind["tint"]
		api.items.derive(base, id, fields, "hood_rp")


static func is_miner(item_id: Variant) -> bool:
	return String(item_id).begins_with(PREFIX)


static func size_of(item_id: Variant) -> String:
	var size := String(item_id).trim_prefix(PREFIX)
	return size if is_miner(item_id) and KINDS.has(size) else ""


# ------------------------------------------------------------------ the grey look

func _on_node_added(node: Node) -> void:
	if not (node is MoneyPrinter or node is ItemPickup):
		return
	if not is_miner(node.get(&"item_id")):
		return
	if node.is_node_ready():
		_grey.call_deferred(node)
	else:
		node.ready.connect(func() -> void: _grey.call_deferred(node), CONNECT_ONE_SHOT)


## Lays the grey film over every mesh of the miner's model.
func grey(node: Node) -> int:
	var n := 0
	if node == null or not is_instance_valid(node):
		return n
	for mesh: Node in node.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_overlay = _film
		n += 1
	return n


func _grey(node: Node) -> void:
	if grey(node) > 0:
		greyed += 1


# ------------------------------------------------------------------ the readout (patches/miners_status.gd, _readout.gd)

func _coin(size: String) -> Dictionary:
	var mines: Dictionary = _info.get("mines", {}) if _info.get("mines") is Dictionary else {}
	return mines.get(size, {}) if mines.get(size) is Dictionary else {}


func status_of(printer: Node) -> String:
	if not bool(printer.call(&"is_running")):
		return "Needs Power"
	var size := size_of(printer.get(&"item_id"))
	var tray: Dictionary = _info.get("tray", {}) if _info.get("tray") is Dictionary else {}
	var cap := float(tray.get(size, 0.0))
	if cap > 0.0 and float(printer.call(&"pocket")) >= cap - 0.000001:
		return "Tray full"
	if not bool(_info.get("on", true)):
		return "Not mining here"
	return "Mining %s" % String(_coin(size).get("name", "coins"))


func readout_of(printer: Node) -> String:
	var size := size_of(printer.get(&"item_id"))
	return "Mined: %s %s" % [String.num(float(printer.call(&"pocket")), 4), String(_coin(size).get("tag", "coins"))]
