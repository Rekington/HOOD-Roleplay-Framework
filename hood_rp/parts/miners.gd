extends Node
## Crypto miners on this client (server: hood_rp_server modules/crypto.gd, feature `crypto`). All rights reserved (private test build, see LICENSE).,
## Copyright (c) 2026 Rekington. Docs: docs/crypto.md.
##
## - Registers the items hood_rp_miner_small / _medium / _large and one id per coin (hood_rp_miner_large_harbourium,
##   a miner switched to that coin), derived from the game's money printers, the same way the server does (keep
##   MINER_FIELDS, KINDS and COINS equal to the server's), so the game knows them in pockets, on the ground and in
##   racks. Always, also on a server with crypto off.
## - The grey look: every money printer or item pickup whose item is a miner gets a grey film (material_overlay) over
##   its model, so a miner reads greyer than a printer with the game's own printer model and no new art.
## - The miner readout: patches/miners_status.gd and miners_readout.gd (MoneyPrinter.status_text / readout_text) ask
##   this node, Engine.get_meta(&"hood_rp_miners"):
##     status_of(printer) -> String    "Needs Power", "Tray full" or "Mining <coin>"
##     readout_of(printer) -> String   "Mined: 0.1042 CHRM"
##   and patches/miners_prompt.gd (MoneyPrinter.prompt_text) asks prompt_of(printer, player): the game's "Hold" and
##   "[use_item] Collect", then "Press [alt_use_item] to change coin mining. Head to the Lucky 14 to check the value of
##   your coin." with the right mouse as the game's keycap (the look prompt turns "[action]" into a keycap; never on a
##   police phone; only with empty hands, as Collect: with a gun the right mouse aims).
##   All from the server's shared crypto_miners {mines: {size: {id, name, tag}}, coins: {coin: {id, name, tag}},
##   tray: {size: {coin: coins}}, on}; the coin a miner mines is in its item id (coin_of).
## - The coin switch is the miner's own interaction (J81, off C): the game's alt use (right mouse) on a mounted miner
##   the look prompt is on, hands free of a weapon, sends crypto_miner_coin {rack, index}. The server collects its tray
##   into your wallet, moves it on to the next coin and answers with an alert. Read in _input, so the game's own right
##   mouse (a quick pickup) does not take that press.
## - The devalue setting (J42): shift + the same right mouse sends crypto_miner_coin {rack, index, devalue: true}: the
##   miner keeps mining its coin and pushes the next coin down (off, then each coin it does not mine, then off). It is
##   in the item id too (hood_rp_miner_large_harbourium_chromecoin), so it travels with the miner. The status reads
##   "Mining Harbourium, ChromeCoin down"; the prompt adds DEVALUE_LINE.
## patches/miners_is_printer.gd, miners_size_of.gd and miners_cash_total.gd make a miner mount and show like a printer
## here too (the build ghost, the rack's model, its cash readout).
##
## Game pieces used: MoneyPrinter (item_id, is_running, pocket, rack, slot_index, display_label), ItemPickup (item_id),
## ItemDB.has_item, hood.items.derive (loader api), SceneTree.node_added, Player.interaction.focused, Player.carry
## (holds_hands_only, is_dragging_body), CarryController.lmb_grabs, UIManager (local_player, gameplay_has_focus,
## is_chat_composing).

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
## Equal to the ids of hood_rp_server modules/crypto.gd COINS, in the order the coin key goes through them.
const COINS := ["kastelkoin", "harbourium", "chromecoin"]
## The game action that switches the coin (the miner's own interaction: right mouse by default).
const ACTION := &"alt_use_item"
## The line the coin switch adds to a miner's look prompt ([%s]: the keycap of ACTION).
const SWITCH_LINE := "Press [%s] to change coin mining. Head to the Lucky 14 to check the value of your coin."
## J42: the devalue line after it ([%s]: the same keycap; then the coin pushed down, or "off").
const DEVALUE_LINE := "Shift + [%s] pushes a coin down: %s."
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


## Keep equal to hood_rp_server modules/crypto.gd register_items.
static func register_items(api) -> void:
	for size: String in KINDS:
		var kind: Dictionary = KINDS[size]
		var base := StringName(String(kind["base"]))
		if not ItemDB.has_item(base):
			continue
		var ids: Array = [String(kind["id"])]
		for coin: String in COINS:
			ids.append("%s%s_%s" % [PREFIX, size, coin])
			for down: String in COINS:
				if down != coin:
					ids.append("%s%s_%s_%s" % [PREFIX, size, coin, down])
		for one: Variant in ids:
			var id := StringName(String(one))
			if ItemDB.has_item(id):
				continue
			var fields := MINER_FIELDS.duplicate()
			fields["display_name"] = String(kind["name"])
			fields["tint"] = kind["tint"]
			api.items.derive(base, id, fields, "hood_rp")


static func is_miner(item_id: Variant) -> bool:
	return String(item_id).begins_with(PREFIX)


## "small" / "medium" / "large" for a miner id (plain, with a coin, or with a coin and a devalued coin), "" for
## anything else. Keep equal to hood_rp_server modules/crypto.gd size_of_miner.
static func size_of(item_id: Variant) -> String:
	if not is_miner(item_id):
		return ""
	var rest := String(item_id).trim_prefix(PREFIX)
	var size := rest.get_slice("_", 0)
	if not KINDS.has(size):
		return ""
	var coins := rest.trim_prefix(size).trim_prefix("_")
	if coins == "":
		return size
	var parts := coins.split("_")
	if parts.size() == 1:
		return size if COINS.has(parts[0]) else ""
	if parts.size() == 2 and COINS.has(parts[0]) and COINS.has(parts[1]) and parts[0] != parts[1]:
		return size
	return ""


static func _coins_in_id(item_id: Variant) -> PackedStringArray:
	var size := size_of(item_id)
	if size == "":
		return PackedStringArray()
	var rest := String(item_id).trim_prefix(PREFIX + size).trim_prefix("_")
	return rest.split("_") if rest != "" else PackedStringArray()


## The coin written into a miner id, "" for a plain id (that one mines its size's coin, from the server).
static func coin_in_id(item_id: Variant) -> String:
	var parts := _coins_in_id(item_id)
	return parts[0] if parts.size() >= 1 else ""


## J42: the coin this miner pushes down, "" when off.
static func devalue_in_id(item_id: Variant) -> String:
	var parts := _coins_in_id(item_id)
	return parts[1] if parts.size() == 2 else ""


## {id, name, tag} of a coin by id, from the server's share ({id} until it has said).
func coin_info(id: String) -> Dictionary:
	var coins: Dictionary = _info.get("coins", {}) if _info.get("coins") is Dictionary else {}
	return coins.get(id, {"id": id}) if coins.get(id) is Dictionary else {"id": id}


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

## {id, name, tag} of the coin this miner mines: the one in its id, else its size's (both from the server's share).
func coin_of(item_id: Variant) -> Dictionary:
	var id := coin_in_id(item_id)
	if id != "":
		var coins: Dictionary = _info.get("coins", {}) if _info.get("coins") is Dictionary else {}
		return coins.get(id, {"id": id}) if coins.get(id) is Dictionary else {"id": id}
	var mines: Dictionary = _info.get("mines", {}) if _info.get("mines") is Dictionary else {}
	var size := size_of(item_id)
	return mines.get(size, {}) if mines.get(size) is Dictionary else {}


## The tray's cap in coins for this miner (0 when the server has not said).
func tray_of(item_id: Variant) -> float:
	var tray: Dictionary = _info.get("tray", {}) if _info.get("tray") is Dictionary else {}
	var caps: Variant = tray.get(size_of(item_id))
	if caps is Dictionary:
		return float((caps as Dictionary).get(String(coin_of(item_id).get("id", "")), 0.0))
	return float(caps) if (caps is float or caps is int) else 0.0


func status_of(printer: Node) -> String:
	if not bool(printer.call(&"is_running")):
		return "Needs Power"
	var cap := tray_of(printer.get(&"item_id"))
	if cap > 0.0 and float(printer.call(&"pocket")) >= cap - 0.000001:
		return "Tray full"
	if not bool(_info.get("on", true)):
		return "Not mining here"
	var down := devalue_in_id(printer.get(&"item_id"))
	return "Mining %s%s" % [String(coin_of(printer.get(&"item_id")).get("name", "coins")),
		(", %s down" % String(coin_info(down).get("name", down))) if down != "" else ""]


func readout_of(printer: Node) -> String:
	return "Mined: %s %s" % [String.num(float(printer.call(&"pocket")), 4),
		String(coin_of(printer.get(&"item_id")).get("tag", "coins"))]


## The miner's look prompt (patches/miners_prompt.gd, in place of MoneyPrinter.prompt_text): the game's own hands full
## and Hold, "[use_item] Collect" while its tray holds coins, then the coin key line. The miner's name is the
## tooltip's title just above, so Hold stands alone and the row stays as short as it can.
func prompt_of(printer: Node, player: Node) -> String:
	var p := player as Player
	if p != null and p.carry != null and (p.carry.holds_hands_only() or p.carry.is_dragging_body()):
		return "%s  ·  hands full" % String(printer.call(&"display_label"))
	var text := "Hold"
	if float(printer.call(&"pocket")) >= 0.000001 and CarryController.lmb_grabs(p):
		text += "  [use_item] Collect"
	if switch_shown() and CarryController.lmb_grabs(p):
		text += "  " + switch_line() + "  " + devalue_line(printer.get(&"item_id"))
	return text


## The coin switch line, with the key as the game's keycap: "[alt_use_item]".
func switch_line() -> String:
	return SWITCH_LINE % String(ACTION)


## J42: "Shift + [alt_use_item] pushes a coin down: ChromeCoin." (or "off") for this miner.
func devalue_line(item_id: Variant) -> String:
	var down := devalue_in_id(item_id)
	return DEVALUE_LINE % [String(ACTION), String(coin_info(down).get("name", down)) if down != "" else "off"]


## The line shows while crypto is on, never on a police phone (police phones show nothing illegal).
func switch_shown() -> bool:
	if net == null or not net.active or not bool(_info.get("on", false)):
		return false
	var phone = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return not (phone != null and phone.has_method(&"police_phone") and bool(phone.police_phone()))


# ------------------------------------------------------------------ the coin switch

func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not InputMap.has_action(ACTION) or not event.is_action_pressed(ACTION):
		return
	if net == null or not net.active or not net.feature_on("crypto") or not switch_shown():
		return
	if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus():
		return
	var me = UIManager.local_player
	if not me is Player or not CarryController.lmb_grabs(me) or (me as Player).is_in_vehicle():
		return
	var carry = (me as Player).carry
	if carry != null and carry.is_carrying():
		return   # the right mouse sets down what you carry
	var miner := looked_at_miner()
	if miner == null:
		return
	var rack: Variant = miner.get(&"rack")
	if not rack is Node or not is_instance_valid(rack):
		return
	get_viewport().set_input_as_handled()
	var req := {"rack": String((rack as Node).get_path()), "index": int(miner.get(&"slot_index"))}
	if devalue_press(event):
		req["devalue"] = true   # J42: shift + right mouse moves the devalue setting on, not the coin
	net.request("crypto_miner_coin", req)


## J42: a press with shift held is the devalue setting.
static func devalue_press(event: InputEvent) -> bool:
	return event is InputEventWithModifiers and (event as InputEventWithModifiers).shift_pressed


## The mounted miner the local player's look prompt is on, or null.
func looked_at_miner() -> Node:
	var me = UIManager.local_player
	if me == null or not is_instance_valid(me):
		return null
	var controller = me.get(&"interaction")
	var focused: Variant = controller.get(&"focused") if controller != null else null
	var node: Node = focused if focused is Node and is_instance_valid(focused) else null
	for i in 3:
		if node == null:
			return null
		if node is MoneyPrinter:
			return node if is_miner(node.get(&"item_id")) and node.get(&"rack") != null else null
		node = node.get_parent()
	return null
