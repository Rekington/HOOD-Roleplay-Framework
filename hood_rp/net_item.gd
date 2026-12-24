extends RefCounted
## The home network's items: Home Hub, Switch, Router, Network Cable, Wireless Card, Desk Printer, and the parts of a computer. Keep the two copies of this file
## equal: hood_rp/net_item.gd and hood_rp_server/data/net_item.gd (the same item, scene and node names on both sides: the
## spawner, the saves and the interact RPC go by them). MIT License, Copyright (c) 2026 Rekington. docs/home_network.md.
##
## It also says where every port is, on our boxes and on the game's own racks and our computers: the server measures a
## cable with it and the client draws it there.
##
## A box is drawn from plain shapes (no model of the game fits). The root runs the game's props/desk.gd (group, item id,
## collision), as data/computer_item.gd does, so it is placed, moved, sold and saved like any furniture.
## Nodes: Model (the body and its details), Shape, PowerInlet (at the back), Interactable (E) with its Shape.

const CABLE := &"hood_rp_net_cable"
const TACK := &"hood_rp_tack"            # one for each clip of a cable or a power wire
const WIFI := &"hood_rp_wifi"
const HUB := &"hood_rp_net_hub"
const SWITCH := &"hood_rp_net_switch"
const MANAGED := &"hood_rp_net_mswitch"
const ROUTER := &"hood_rp_net_router"
const MANAGED_HUB := &"hood_rp_net_mhub"
const MANAGED_ROUTER := &"hood_rp_net_mrouter"
const WARNING := "Managed gear must be set up by hand from a computer. Until then it does no more than a plain one."
const MAX_RANGE := 16.0                 # metres between two ports, or from one to the next clip
const MAX_CLIPS := 12                   # on one cable
const LINE_PORT := 0                    # of a hub or a router
const BASE := &"desk1"
const PART_BASE := &"circuit_board"
const RACK_SWITCH := &"hood_rp_net_rackswitch"   # goes in a rack by hand (switch `rack_vlans`, modules/netmap.gd)

## Placeable boxes. A Line port, when there is one, is port 0. sell_value: the shop asks twice this. cheap: what a plain box is worth
## instead while the switch `managed_boxes` is on (price_boxes). managed: it has settings of its own (data/net_rules.gd on the server).
const BOXES := {
	"hood_rp_net_hub": {"kind": "hub", "name": "Home Hub", "sell_value": 90, "cheap": 30, "ports": 5, "icon_shape": 3,
		"watts": 12, "description": "The box that brings broadband into a home. One line port, four cables. Needs power.",
		"size": Vector3(0.30, 0.07, 0.20), "color": Color(0.82, 0.82, 0.78), "aerials": 2},
	"hood_rp_net_switch": {"kind": "switch", "name": "Switch", "sell_value": 60, "cheap": 20, "ports": 8, "icon_shape": 4,
		"watts": 18, "description": "Eight more cable ports for a network. Racks on a switch work better. Needs power.",
		"size": Vector3(0.44, 0.06, 0.20), "color": Color(0.16, 0.2, 0.28), "aerials": 0},
	"hood_rp_net_mswitch": {"kind": "switch", "managed": true, "name": "Managed Switch", "sell_value": 180, "ports": 8, "icon_shape": 4,
		"watts": 24, "description": "A Switch with settings. Give each port a VLAN of its own from a computer. Needs power.",
		"size": Vector3(0.44, 0.06, 0.24), "color": Color(0.14, 0.26, 0.22), "aerials": 0,
		"extras": [["Console", Vector3(0.03, 0.012, 0.004), Vector3(-0.19, 0.05, 0.121), Color(0.35, 0.65, 0.85)]]},
	"hood_rp_net_router": {"kind": "router", "name": "Router", "sell_value": 130, "cheap": 40, "ports": 5, "icon_shape": 0,
		"watts": 25, "description": "For a business. A home uses a Home Hub. Needs power.",
		"size": Vector3(0.40, 0.09, 0.26), "color": Color(0.2, 0.2, 0.22), "aerials": 0},
	"hood_rp_net_mhub": {"kind": "hub", "managed": true, "name": "Managed Home Hub", "sell_value": 210, "ports": 5, "icon_shape": 3,
		"watts": 16, "description": "A Home Hub that serves the VLANs you list. For a home. You must set it up by hand from a computer. Needs power.",
		"size": Vector3(0.32, 0.08, 0.22), "color": Color(0.14, 0.26, 0.22), "aerials": 2,
		"extras": [["Console", Vector3(0.03, 0.012, 0.004), Vector3(-0.13, 0.068, 0.111), Color(0.35, 0.65, 0.85)]]},
	"hood_rp_net_mrouter": {"kind": "router", "managed": true, "name": "Managed Router", "sell_value": 300, "ports": 5, "icon_shape": 0,
		"watts": 32, "description": "A Router that serves the VLANs you list. For a business. You must set it up by hand from a computer. Needs power.",
		"size": Vector3(0.42, 0.10, 0.28), "color": Color(0.12, 0.22, 0.19), "aerials": 0,
		"extras": [["Console", Vector3(0.03, 0.012, 0.004), Vector3(-0.18, 0.086, 0.141), Color(0.35, 0.65, 0.85)]]},
	"hood_rp_net_printer": {"kind": "printer", "name": "Desk Printer", "sell_value": 175, "ports": 1, "icon_shape": 0,
		"watts": 40, "description": "Prints what you write on a computer. One cable to a Home Hub or a Switch. Needs power, Paper and Ink.",
		"size": Vector3(0.44, 0.18, 0.34), "color": Color(0.80, 0.78, 0.70), "aerials": 0,
		"extras": [["Feed", Vector3(0.30, 0.16, 0.02), Vector3(0.0, 0.25, -0.13), Color(0.72, 0.70, 0.62)],
			["Stack", Vector3(0.23, 0.15, 0.012), Vector3(0.0, 0.26, -0.112), Color(0.95, 0.95, 0.92)],
			["Slot", Vector3(0.30, 0.03, 0.006), Vector3(-0.03, 0.12, 0.17), Color(0.05, 0.05, 0.05)],
			["Out", Vector3(0.28, 0.012, 0.10), Vector3(-0.03, 0.035, 0.21), Color(0.72, 0.70, 0.62)]]},
}
const PARTS := {
	"hood_rp_net_cable": {"display_name": "Network Cable", "description": "One cable, port to port, 16 metres from tack to tack. Left click a port to plug.",
		"max_stack": 20, "sell_value": 1, "buy_price": 4, "icon_shape": 5, "tint": Color(0.3, 0.36, 0.45)},
	"hood_rp_tack": {"display_name": "Wall Tack", "description": "Holds a wire or a Network Cable on a wall or a ceiling. Left click the wall while you run it.",
		"max_stack": 50, "sell_value": 0, "buy_price": 1, "icon_shape": 5, "tint": Color(0.85, 0.7, 0.25)},
	"hood_rp_wifi": {"display_name": "Wireless Card", "description": "Goes in a computer. When its cable fails, Wi-Fi takes over by itself.",
		"max_stack": 4, "sell_value": 75, "buy_price": 150, "icon_shape": 8, "tint": Color(0.25, 0.5, 0.35)},
	"hood_rp_paper": {"display_name": "Paper", "description": "50 sheets for a Desk Printer.",
		"max_stack": 5, "sell_value": 3, "buy_price": 12, "icon_shape": 0, "tint": Color(0.93, 0.93, 0.9)},
	"hood_rp_ink": {"display_name": "Ink", "description": "For a Desk Printer. 40 sheets, or 80 in draft.",
		"max_stack": 5, "sell_value": 6, "buy_price": 25, "icon_shape": 3, "tint": Color(0.12, 0.12, 0.16)},
	"hood_rp_sheet": {"display_name": "Printed Sheet", "description": "A sheet of paper with words on it. Double click to read.",
		"max_stack": 1, "sell_value": 0, "buy_price": 0, "icon_shape": 0, "tint": Color(0.95, 0.95, 0.92)},
	"hood_rp_ram32": {"display_name": "RAM Stick 32 MB", "description": "Memory for a home computer. More windows at once.",
		"max_stack": 4, "sell_value": 35, "buy_price": 140, "icon_shape": 5, "tint": Color(0.2, 0.45, 0.3)},
	"hood_rp_ram128": {"display_name": "RAM Stick 128 MB", "description": "Memory for a home computer. As much as four small sticks.",
		"max_stack": 4, "sell_value": 70, "buy_price": 0, "icon_shape": 5, "tint": Color(0.16, 0.3, 0.5)},
	"hood_rp_drive512": {"display_name": "Hard Drive 512 MB", "description": "For a home computer. Room for programs and documents.",
		"max_stack": 4, "sell_value": 70, "buy_price": 320, "icon_shape": 0, "tint": Color(0.6, 0.62, 0.65)},
	"hood_rp_drive2g": {"display_name": "Hard Drive 2 GB", "description": "For a home computer. Nobody has ever filled one.",
		"max_stack": 4, "sell_value": 120, "buy_price": 0, "icon_shape": 0, "tint": Color(0.35, 0.37, 0.42)},
	"hood_rp_net_rackswitch": {"display_name": "Managed Rack Switch", "description": "Makes a printer rack a managed rack. Fit it with the Networking and Diagnostic Tools.",
		"max_stack": 4, "sell_value": 120, "buy_price": 240, "icon_shape": 0, "tint": Color(0.14, 0.26, 0.22)},
	"hood_rp_watchdog": {"display_name": "Watchdog Card", "description": "An expansion card for a home computer. It tells you when somebody guesses your password.",
		"max_stack": 4, "sell_value": 50, "buy_price": 0, "icon_shape": 8, "tint": Color(0.55, 0.2, 0.18)},
}
## The game's own printer racks with a Managed Rack Switch in them: the same rack, shelves and all, under an id of its own, so the save, the
## vault and a saved setup remember by themselves what is in it. done: finished by hand too, which is what makes it a managed rack.
const RACKS := {
	"hood_rp_net_rack_small": {"of": "money_printer_rack_small", "done": true, "name": "Small Managed Rack", "tint": Color(0.16, 0.34, 0.27)},
	"hood_rp_net_rack_medium": {"of": "money_printer_rack_medium", "done": true, "name": "Medium Managed Rack", "tint": Color(0.16, 0.34, 0.27)},
	"hood_rp_net_rack_large": {"of": "money_printer_rack_large", "done": true, "name": "Big Managed Rack", "tint": Color(0.16, 0.34, 0.27)},
	"hood_rp_net_rack_small_open": {"of": "money_printer_rack_small", "done": false, "name": "Small Managed Rack, not finished", "tint": Color(0.42, 0.36, 0.2)},
	"hood_rp_net_rack_medium_open": {"of": "money_printer_rack_medium", "done": false, "name": "Medium Managed Rack, not finished", "tint": Color(0.42, 0.36, 0.2)},
	"hood_rp_net_rack_large_open": {"of": "money_printer_rack_large", "done": false, "name": "Big Managed Rack, not finished", "tint": Color(0.42, 0.36, 0.2)},
}
const RACK_DONE := "Printer rack with a rack switch: a VLAN for each kind of machine."
const RACK_OPEN := "Printer rack with a rack switch in it. Finish it by hand first."
const FACTS := {
	"hood_rp_ram32": "32 MB of memory", "hood_rp_ram128": "128 MB of memory", "hood_rp_drive512": "512 MB for programs, 64 MB for documents",
	"hood_rp_drive2g": "2048 MB for programs, 256 MB for documents", "hood_rp_watchdog": "Goes in the first slot",
	"hood_rp_net_hub": "1 line port, 4 cable ports, 12 W", "hood_rp_net_switch": "8 cable ports, 18 W",
	"hood_rp_net_mswitch": "8 cable ports, a VLAN for each, set up by hand, 24 W",
	"hood_rp_net_mhub": "For a home: 1 line port, 4 cable ports, set up by hand, 16 W",
	"hood_rp_net_mrouter": "For a business: 3 front ports, 1 Office port, set up by hand, 32 W",
	"hood_rp_net_router": "For a business: 3 front ports, 1 Office port, 25 W", "hood_rp_net_cable": "Up to 16 metres", "hood_rp_tack": "One for each turn",
	"hood_rp_wifi": "Any card socket. Joins the Home Hub or the Router", "hood_rp_net_printer": "1 cable port, 40 W", "hood_rp_paper": "50 sheets",
	"hood_rp_ink": "40 sheets", "hood_rp_sheet": "Double click to read",
	"hood_rp_net_rackswitch": "Goes in a rack, by hand",
	"hood_rp_net_rack_small": "2 shelves, address in VLAN 10", "hood_rp_net_rack_medium": "4 shelves, address in VLAN 10",
	"hood_rp_net_rack_large": "6 shelves, address in VLAN 10", "hood_rp_net_rack_small_open": "2 shelves, not finished",
	"hood_rp_net_rack_medium_open": "4 shelves, not finished", "hood_rp_net_rack_large_open": "6 shelves, not finished",
}
## Other things with a port: their kind. `pc` are the three home computers (data/computer_item.gd), each good for a rack's
## link; a shop's computer is not one.
const OTHERS := {"hood_rp_pc_hearth": "pc", "hood_rp_pc_pressroom": "pc", "hood_rp_pc_nodeos": "pc",
	"money_printer_rack_small": "rack", "money_printer_rack_medium": "rack", "money_printer_rack_large": "rack",
	"hood_rp_net_rack_small": "rack", "hood_rp_net_rack_medium": "rack", "hood_rp_net_rack_large": "rack",
	"hood_rp_net_rack_small_open": "rack", "hood_rp_net_rack_medium_open": "rack", "hood_rp_net_rack_large_open": "rack"}
const PORTS := {"line": 1, "hub": 5, "switch": 8, "router": 5, "pc": 1, "rack": 1, "printer": 1, "till": 1}   # till: the computer a shop came with
const LABELS := {"line": "Internet slot", "hub": "Home Hub", "switch": "Switch", "router": "Router", "pc": "Computer",
	"rack": "Rack", "printer": "Desk Printer", "till": "Shop computer"}
const JOINS := ["hub", "switch", "router"]   # one end of every cable is one of these
const PC_PORT := Vector3(0.91, 0.95, 0.262)   # low on the front of the tower
const RACK_PORT := Vector3(0.0, 0.16, 0.825)   # low on the rack's front end; its power goes in at the other end


## The root of our boxes: the game's desk that runs on the house's power. Its PowerInlet at the back is the game's own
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



# ------------------------------------------------------------------ kinds and ports

static func kind_of(item_id: Variant) -> String:
	var id := String(item_id)
	if BOXES.has(id):
		return String(BOXES[id]["kind"])
	return String(OTHERS.get(id, ""))


## A box with settings of its own (hood_rp_server data/net_rules.gd): the ports of a switch, the VLANs a hub or a router serves. In
## everything else it is a box of its kind.
static func is_managed(item_id: Variant) -> bool:
	return bool((BOXES.get(String(item_id), {}) as Dictionary).get("managed", false))


## What stands in a printer rack: "" nothing (or no rack), "open" a Managed Rack Switch, "managed" the same and finished.
static func rack_state(item_id: Variant) -> String:
	var row: Dictionary = RACKS.get(String(item_id), {})
	return "" if row.is_empty() else ("managed" if bool(row["done"]) else "open")


## The game's own rack behind this id, "" for anything that is no rack.
static func plain_rack(item_id: Variant) -> String:
	var id := String(item_id)
	if RACKS.has(id):
		return String(RACKS[id]["of"])
	return id if kind_of(id) == "rack" else ""


## The id of the same rack in another state ("", "open", "managed"), "" for no rack.
static func rack_as(item_id: Variant, state: String) -> String:
	var plain := plain_rack(item_id)
	for id: String in RACKS:
		if String(RACKS[id]["of"]) == plain and rack_state(id) == state:
			return id
	return plain if state == "" else ""


static func ports(kind: String) -> int:
	return int(PORTS.get(kind, 0))


static func label(kind: String) -> String:
	return String(LABELS.get(kind, ""))


## A Router runs a business; a home needs a Home Hub instead.
static func fits_home(kind: String) -> bool:
	return kind != "router"


## The same for any place: a shop a player runs ("shop:<id>", modules/shop_fit.gd) has a Router and no Home Hub.
static func fits(kind: String, pid: String) -> bool:
	return kind != "hub" if pid.begins_with("shop:") else fits_home(kind)


## "Managed Switch" for a managed box, else the name of its kind.
static func label_of_item(item_id: Variant) -> String:
	if rack_state(item_id) == "managed":
		return "Managed Rack"
	return String(BOXES[String(item_id)]["name"]) if is_managed(item_id) else label(kind_of(item_id))


static func managed_label(kind: String) -> String:
	return "Managed " + label(kind)


## Plain boxes are cheap while managed ones are sold: both sides ask this when the switch changes.
static func price_boxes(cheap: bool) -> void:
	for id: String in BOXES:
		if BOXES[id].has("cheap") and ItemDB.has_item(StringName(id)):
			ItemDB.get_item(StringName(id)).sell_value = int(BOXES[id]["cheap"] if cheap else BOXES[id]["sell_value"])


static func has_line_port(kind: String) -> bool:
	return kind == "hub" or kind == "router"


## Where a port is, in the prop's own space (+Z is its front).
static func port_local(item_id: Variant, port: int) -> Vector3:
	var id := String(item_id)
	if not BOXES.has(id):
		return RACK_PORT if kind_of(id) == "rack" else PC_PORT
	var size: Vector3 = BOXES[id]["size"]
	var count := int(BOXES[id]["ports"])
	if count == 1:
		return Vector3(size.x * 0.43, 0.03, size.z * 0.5)
	var step := size.x * 0.84 / float(count)
	return Vector3((float(clampi(port, 0, count - 1)) - float(count - 1) * 0.5) * step, size.y * 0.45, size.z * 0.5)


## The same in the world. `prop` is a placed prop in the tree.
static func port_point(prop: Node3D, port: int) -> Vector3:
	return prop.global_transform.orthonormalized() * port_local(prop.get_meta(&"prop_item_id", &""), port)


# ------------------------------------------------------------------ the clips of a cable

## A cable's clips on walls and ceilings, from its first port to its second: [x, y, z, nx, ny, nz] each, whole
## millimetres in the world and thousandths of the surface's normal, so a saved one is exactly the one that was placed.
static func clip_row(point: Vector3, normal: Vector3) -> Array:
	var out: Array = []
	for value: float in [point.x, point.y, point.z, normal.x, normal.y, normal.z]:
		out.append(roundi(value * 1000.0))
	return out


## The clips of a message or a save, [] when one of them is no clip.
static func clips_of(value: Variant) -> Array:
	var out: Array = []
	if not value is Array or (value as Array).size() > MAX_CLIPS:
		return out
	for row: Variant in value:
		if not row is Array or (row as Array).size() != 6:
			return []
		var clip: Array = []
		for v: Variant in row:
			if not (v is int or v is float) or not is_finite(float(v)) or absf(float(v)) > 1.0e8:
				return []
			clip.append(roundi(float(v)))
		if absf(clip_normal(clip).length() - 1.0) > 0.02:
			return []
		out.append(clip)
	return out


static func clip_point(clip: Array) -> Vector3:
	return Vector3(float(clip[0]), float(clip[1]), float(clip[2])) * 0.001


static func clip_normal(clip: Array) -> Vector3:
	return Vector3(float(clip[3]), float(clip[4]), float(clip[5])) * 0.001


## Where the cable runs on a clip: a little off the wall.
static func clip_hold(clip: Array) -> Vector3:
	return clip_point(clip) + clip_normal(clip) * 0.03


## The longest stretch of a cable between two things that hold it.
static func longest(from: Vector3, to: Vector3, clips: Array) -> float:
	var out := 0.0
	var at := from
	for clip: Array in clips:
		out = maxf(out, at.distance_to(clip_hold(clip)))
		at = clip_hold(clip)
	return maxf(out, at.distance_to(to))


# ------------------------------------------------------------------ the items

## Always, also while the feature is off: a saved home and saved pockets keep them.
static func register(hood, mod_id: String) -> void:
	if ItemDB.has_item(PART_BASE):
		for id: String in PARTS:
			if not ItemDB.has_item(StringName(id)):
				var fields: Dictionary = (PARTS[id] as Dictionary).duplicate()
				fields.merge({"illegal": false, "is_scrappable": false, "unlock_tier": 0, "icon": null})
				hood.items.derive(PART_BASE, StringName(id), fields, mod_id)
	for id: String in RACKS:   # as contraband as the rack it is (ItemDB.is_contraband knows those by their own ids)
		var plain := StringName(plain_rack(id))
		if not ItemDB.has_item(StringName(id)) and ItemDB.has_item(plain):
			var made := rack_scene(id)
			if made != null:
				hood.items.derive(plain, StringName(id), {"display_name": String(RACKS[id]["name"]), "description": RACK_DONE if bool(RACKS[id]["done"]) else RACK_OPEN,
					"illegal": true, "is_scrappable": false, "unlock_tier": 0, "icon": null, "tint": RACKS[id]["tint"], "placeable_scene": made}, mod_id)
	if not ItemDB.has_item(BASE):
		return
	for id: String in BOXES:
		if ItemDB.has_item(StringName(id)):
			continue
		var row: Dictionary = BOXES[id]
		var scene := build_scene(id)
		if scene == null:
			continue
		hood.items.derive(BASE, StringName(id), {"display_name": String(row["name"]),
			"description": String(row["description"]), "sell_value": int(row["sell_value"]), "buy_price": 0,
			"max_stack": 4, "carry_only": false, "bulky": false, "illegal": false, "is_scrappable": false,
			"unlock_tier": 0, "icon": null, "icon_shape": int(row["icon_shape"]), "tint": row["color"],
			"placement_size": row["size"], "placement_grid": 0.1, "ground_only": false, "allow_walls": false,
			"placeable_scene": scene}, mod_id)


## The game's rack scene with our id on it. The rack names itself by that id when it wakes, on every side.
static func rack_scene(id: String) -> PackedScene:
	var from := StringName(plain_rack(id))
	var base := ItemDB.get_item(from)
	if base == null or base.placeable_scene == null:
		return null
	var root := base.placeable_scene.instantiate()
	root.set(&"item_id", StringName(id))
	root.set(&"rack_kind", MoneyPrinterCatalog.rack_kind_of(from))
	var packed := PackedScene.new()
	var err := packed.pack(root)
	root.free()
	return packed if err == OK else null


static func build_scene(id: String) -> PackedScene:
	var row: Dictionary = BOXES[id]
	var size: Vector3 = row["size"]
	var root := Powered.new()
	root.name = "NetworkBox"
	root.item_id = StringName(id)
	root.watts = int(row["watts"])
	root.furniture_name = String(row["name"])
	var model := Node3D.new()
	model.name = "Model"
	root.add_child(model)
	model.owner = root
	_add_box(root, model, "Body", size, Vector3(0.0, size.y * 0.5, 0.0), row["color"], false)
	for i: int in int(row["ports"]):
		var line := i == LINE_PORT and has_line_port(String(row["kind"]))
		var at := port_local(id, i)
		_add_box(root, model, "Port%d" % i, Vector3(0.026, 0.02, 0.004), at,
			Color(0.75, 0.6, 0.15) if line else Color(0.03, 0.03, 0.03), false)
		_add_box(root, model, "Light%d" % i, Vector3(0.006, 0.004, 0.003), at + Vector3(0.0, 0.016, 0.0),
			Color(0.2, 0.9, 0.35), true)
	for part: Array in row.get("extras", []):
		_add_box(root, model, part[0], part[1], part[2], part[3], false)
	for i: int in int(row["aerials"]):
		var side := -1.0 if i == 0 else 1.0
		_add_box(root, model, "Aerial%d" % i, Vector3(0.012, 0.16, 0.012),
			Vector3(side * size.x * 0.42, size.y + 0.07, -size.z * 0.42), Color(0.1, 0.1, 0.1), false)
	_add_shape(root, root, size, Vector3(0.0, size.y * 0.5, 0.0))
	root.add_inlet(Vector3(0.0, -0.035, -size.z * 0.5 - 0.03))
	var area := Interactable.new()
	area.name = "Interactable"
	area.display_name = String(row["name"])
	area.verb = "Use"
	area.max_distance = 2.4
	area.punch_on_interact = false
	area.sound_on_interact = &""
	root.add_child(area)
	area.owner = root
	_add_shape(root, area, size + Vector3(0.04, 0.06, 0.04), Vector3(0.0, size.y * 0.5, 0.0))
	var packed := PackedScene.new()
	var err := packed.pack(root)
	root.free()
	return packed if err == OK else null


static func _add_box(root: Node, under: Node, node_name: String, size: Vector3, at: Vector3, color: Color,
		lit: bool) -> void:
	var box := MeshInstance3D.new()
	box.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	box.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	if lit:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	box.material_override = mat
	box.position = at
	under.add_child(box)
	box.owner = root


static func _add_shape(root: Node, under: Node, size: Vector3, at: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	under.add_child(shape)
	shape.owner = root
