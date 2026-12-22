extends RefCounted
## J56: our own computers as placeable items. Keep the two copies of this file equal: hood_rp/computer/computer_item.gd
## and hood_rp_server/data/computer_item.gd (the same item, scene and node names on both sides: the spawner, the saves
## and the interact RPC go by them). MIT License, Copyright (c) 2026 Rekington.
##
## The prop is built here from the game's own models: its office desk with its monitor, keyboard and tower on top, the
## player's side is +Z. The root runs the game's props/desk.gd (group, item id, collision), so it is placed, moved, sold
## and saved like any desk. The map's own computers are not touched.
##
## Nodes: Model (desk), Monitor, Keyboard, Tower, Backing (black over the whole glass), Screen (the picture, a quad
## facing +Z), PowerInlet (behind the tower: the game's wires), Interactable (E) with its Shape.

const PREFIX := "hood_rp_pc_"
const BASE := &"desk1"
## device id -> its item. A new computer is one row here and one in views/computer_os.gd DEVICES.
## sell_value: the game's shop price is twice this ($1000), the Black Market locals ask 1.8 to 3 times that.
const DEVICES := {
	"pressroom": {
		"id": "hood_rp_pc_pressroom", "name": "PressRoom Computer", "sell_value": 500,
		"description": "Desk computer. Runs PressRoom, for your printers and miners.",
	},
	"nodeos": {   # J43, J48: needs crypto, and one of the two switches to have anything to run
		"id": "hood_rp_pc_nodeos", "name": "KASTEL Crypto Terminal", "sell_value": 600,
		"description": "Desk computer. Runs KASTEL NodeOS, for your miners and USB wallets.",
		"needs": ["crypto"], "any": ["crypto_terminal", "usb_wallets"],
	},
	"hearth": {   # J56: modules/home_computer.gd. "store": the hardware store sells it, at its shop price ($900)
		"id": "hood_rp_pc_hearth", "name": "Hearth Home Computer", "sell_value": 450,
		"description": "Desk computer. Runs Hearth 98: your lease, storage, machines and bills.",
		"needs": ["home_computer"], "store": true,
	},
}
## J56: the computer or till the game itself has in a shop (store_computer.gd) is no item of ours: nobody buys or places
## it. While its switches are on it runs Ledgerline (modules/business_computer.gd).
const SHOP_DEVICE := "ledgerline"
const FIXED := {"ledgerline": {"needs": ["businesses", "business_computer"]}}
## J48: the USB wallet (modules/usb_wallets.gd). Derived from the game's battery; its picture and its model are ours
## (item_looks.gd, tools/make_item_icons.py). Which coins are on it is never on the item, only a random id in its row
## (USB_KEY, one of Inventory.INSTANCE_KEYS through our patch in hood_rp_server/mod.json).
const USB := &"hood_rp_usb_wallet"
const USB_BASE := &"battery"
const USB_KEY := "rp_usb"
const USB_FIELDS := {
	"display_name": "USB Wallet", "description": "Carries one coin. Read and written at a KASTEL terminal.",
	"category": 3,          # ItemData.Category.TOOL
	"max_stack": 1, "illegal": true, "is_scrappable": false,
	"sell_value": 0,        # no shop, pawnbroker or NPC buyer takes one: its coins would go with it
	"buy_price": 100,       # the Black Market locals ask 1.8 to 3 times this
	"icon": null, "icon_shape": 4,   # ItemData.IconShape.BAR
	"tint": Color(0.12, 0.5, 0.48),
}
## The Tunnel Card (modules/kastel_link.gd): an expansion card for a home computer. Its picture: tools/make_item_icons.py.
const TUNNEL := &"hood_rp_tunnel"
const TUNNEL_BASE := &"circuit_board"
const TUNNEL_FIELDS := {
	"display_name": "Tunnel Card", "description": "An expansion card with no maker on it. Goes in the second slot of a home computer.",
	"category": 3, "max_stack": 1, "illegal": true, "is_scrappable": false,
	"sell_value": 0, "buy_price": 2500, "unlock_tier": 0,
	"icon": null, "icon_shape": 8, "tint": Color(0.1, 0.1, 0.12),
}
const FOOTPRINT := Vector3(2.2, 1.4, 1.1)
const MODELS := "res://assets/Furniture/OFFICE/"
const DESK_TOP := 0.888
const MONITOR_AT := Vector3(0.0, DESK_TOP, -0.2)
const KEYBOARD_AT := Vector3(0.0, 0.909, 0.3)
const TOWER_AT := Vector3(0.85, DESK_TOP, -0.05)
const INLET_AT := Vector3(0.85, DESK_TOP, -0.41)
const WATTS := 250
## The monitor's opening, in the monitor's own space, from the corners of computer_monitor.glb: x -0.2391 to 0.2391,
## y 0.1126 to 0.4921. The glass is flat and upright at z 0.2518, 14.6 mm behind the bezel's front (z 0.2664), and the
## four walls between them are square to it.
const GLASS_SIZE := Vector2(0.4782, 0.3795)
const GLASS_AT := Vector3(0.0, 0.30235, 0.2518)
## The picture: the opening less 2 mm of black all round, so that it never lies over a wall of the bezel, also seen from
## the side of the seat. Its shape is the desktop's (views/computer_os.gd SCREEN, 800 x 634). Close to the glass: each
## millimetre it stands out covers more of the walls.
const SCREEN_SIZE := Vector2(0.4742, 0.3758)
const BACKING_OUT := 0.0008
const SCREEN_OUT := 0.0016
## Metres from the eye to the middle of the E volume.
const REACH := 2.4


## The root of our computers (the same as in net_item.gd): the game's desk that runs on the house's power. Its PowerInlet at the back is the game's own
## (props/circuit_node.gd, as on a printer rack), so the game's wires go in, the fuse box counts the watts and the save
## keeps the wire.
class Powered extends Desk:
	@export var watts := 0
	var live := false

	func set_circuit_live(on: bool) -> void:
		live = on

	func watt_usage() -> int:
		return watts if live else 0

	func watt_peak() -> int:
		return watts

	## `at`: the middle of the floor under the socket, in our own space.
	func add_inlet(at: Vector3) -> void:
		var inlet := CircuitNode.new()
		inlet.name = "PowerInlet"
		inlet.kind = &"load"
		inlet.port_count = 1
		inlet.item_id = item_id
		inlet.world_fixture = true
		inlet.position = at
		add_child(inlet)
		inlet.owner = self

	## The id of its record goes in the world file with it (server modules/pc_cases.gd). {} for one without.
	func to_save_state() -> Dictionary:
		var state: Variant = get_meta(&"save_state", {})
		return {"rp_pc": str(state["rp_pc"])} if state is Dictionary and (state as Dictionary).has("rp_pc") else {}


## The device id of an item, "" when it is none of our computers.
static func device_of(item_id: Variant) -> String:
	for device: String in DEVICES:
		if String(DEVICES[device]["id"]) == String(item_id):
			return device
	return ""


## Sold by the hardware store, not by the Black Market locals.
static func in_store(device: String) -> bool:
	return DEVICES.has(device) and bool(DEVICES[device].get("store", false))


## Does this device have anything to run? `on`: func(feature: String) -> bool.
static func switched_on(device: String, on: Callable) -> bool:
	var row: Dictionary = DEVICES.get(device, FIXED.get(device, {}))
	if row.is_empty() or not bool(on.call("computers")):
		return false
	if device != "hearth" and DEVICES.has(device) and bool(on.call("one_computer")) and bool(on.call("pc_cases")) and bool(on.call("pc_logon")):
		return false   # one kind of computer: the others turn into it (server modules/pc_cases.gd)
	for feature: String in row.get("needs", []):
		if not bool(on.call(feature)):
			return false
	var one_of: Array = row.get("any", [])
	for feature: String in one_of:
		if bool(on.call(feature)):
			return true
	return one_of.is_empty()


## Always, also while the feature is off: a saved home keeps its computer.
static func register(hood, mod_id: String) -> void:
	if ItemDB.has_item(USB_BASE) and not ItemDB.has_item(USB):
		hood.items.derive(USB_BASE, USB, USB_FIELDS, mod_id)
	if ItemDB.has_item(TUNNEL_BASE) and not ItemDB.has_item(TUNNEL):
		hood.items.derive(TUNNEL_BASE, TUNNEL, TUNNEL_FIELDS, mod_id)
	if not ItemDB.has_item(BASE):
		return
	for device: String in DEVICES:
		var row: Dictionary = DEVICES[device]
		var id := StringName(String(row["id"]))
		if ItemDB.has_item(id):
			continue
		var scene := build_scene(id, String(row["name"]))
		if scene == null:
			continue
		hood.items.derive(BASE, id, {"display_name": String(row["name"]), "description": String(row["description"]),
			"sell_value": int(row["sell_value"]), "buy_price": 0, "max_stack": 1, "placement_size": FOOTPRINT,
			"placeable_scene": scene}, mod_id)


static func build_scene(id: StringName, shown: String) -> PackedScene:
	var root := Powered.new()
	root.name = "Computer"
	root.item_id = id
	root.watts = WATTS
	root.furniture_name = shown
	var fits := _add_model(root, "Model", "desks/desk1.glb", Vector3.ZERO) \
		and _add_model(root, "Monitor", "computers/computer_monitor.glb", MONITOR_AT)
	if not fits:
		root.free()
		return null
	_add_model(root, "Keyboard", "computers/computer_keyboard.glb", KEYBOARD_AT)
	_add_model(root, "Tower", "computers/computer_tower.glb", TOWER_AT)
	_add_quad(root, "Backing", GLASS_SIZE, MONITOR_AT + GLASS_AT + Vector3(0.0, 0.0, BACKING_OUT), Color.BLACK)
	_add_quad(root, "Screen", SCREEN_SIZE, MONITOR_AT + GLASS_AT + Vector3(0.0, 0.0, SCREEN_OUT), Color(0.02, 0.02, 0.02))
	root.add_inlet(INLET_AT)
	var area := Interactable.new()
	area.name = "Interactable"
	area.display_name = shown
	area.verb = "Use"
	area.max_distance = REACH
	area.punch_on_interact = false
	area.sound_on_interact = &"ui_open"
	root.add_child(area)
	area.owner = root
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(0.9, 0.6, 0.8)
	shape.shape = box
	shape.position = Vector3(0.0, 1.2, 0.0)
	area.add_child(shape)
	shape.owner = root
	var packed := PackedScene.new()
	var err := packed.pack(root)
	root.free()
	return packed if err == OK else null


## Puts our screen on the glass of a shop's own computer or till: the same monitor model as ours, so the same glass.
## Nodes Backing and Screen right under it, as on our own. False when it has no monitor.
static func add_shop_screen(node: Node3D) -> bool:
	if node.get_node_or_null(^"Screen") != null:
		return true
	var monitor := node.get_node_or_null(^"Visual/Monitor") as Node3D
	if monitor == null:
		return false
	var at := node.global_transform.affine_inverse() * monitor.global_transform.orthonormalized()
	_add_quad(node, "Backing", GLASS_SIZE, Vector3.ZERO, Color.BLACK)
	_add_quad(node, "Screen", SCREEN_SIZE, Vector3.ZERO, Color(0.02, 0.02, 0.02))
	(node.get_node(^"Backing") as Node3D).transform = at \
		* Transform3D(Basis.IDENTITY, GLASS_AT + Vector3(0.0, 0.0, BACKING_OUT))
	(node.get_node(^"Screen") as Node3D).transform = at * Transform3D(Basis.IDENTITY, GLASS_AT + Vector3(0.0, 0.0, SCREEN_OUT))
	return true


static func _add_model(root: Node3D, node_name: String, file: String, at: Vector3) -> bool:
	var path := MODELS + file
	if not ResourceLoader.exists(path):
		return false
	var scene := load(path) as PackedScene
	var node: Node3D = scene.instantiate() as Node3D if scene != null else null
	if node == null:
		return false
	node.name = node_name
	node.position = at
	root.add_child(node)
	node.owner = root
	return true


static func _add_quad(root: Node3D, node_name: String, size: Vector2, at: Vector3, color: Color) -> void:
	var quad := MeshInstance3D.new()
	quad.name = node_name
	var mesh := QuadMesh.new()
	mesh.size = size
	quad.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	quad.material_override = mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.position = at
	root.add_child(quad)
	quad.owner = root
