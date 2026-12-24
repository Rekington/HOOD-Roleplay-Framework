extends RefCounted
## The four shops and three street bars the game's own list of this city leaves out, the kinds of goods the hardware store has,
## and how both are put in (F4, F8.4; docs/more_shops.md, docs/bars.md, docs/hardware_store.md). Two equal copies: hood_rp/shop_rows.gd and
## hood_rp_server/data/shop_rows.gd. MIT License, Copyright (c) 2026 Rekington.
##
## A shop in the game's list (TurfCatalog.businesses) is found by the phone, the map, the van, the shelves, the prices and
## territory by itself. The list is a constant; what this world has of it is on its TurfDistricts, and there ours go in.
## `arch`: the shopkeeper is found by his kind near `at`, he does not stand under the game's Vendors (patches/more_shops_*.gd).
## `van`: where the stock van parks, its yaw. `spawned`: no shopkeeper stands there until somebody comes near. `bar`: a street
## bar (switch `bars`), found by its place: all three have a "Bartender". `node`: its name under City/Props.

const CLOTHES := &"clothing_downtown"
const GUNS := &"gunshop_narrows"
const SKATES := &"skate_curb"
const OLD_FURNITURE := &"furniture_lockup"
const HARDWARE := &"hardware_downtown"

const ROWS := [
	{"id": CLOTHES, "name": "Velvet Brick", "vendor": "Clothier", "arch": &"clothing_vendor", "at": Vector3(-27.0, 0.0, 74.0),
		"owner": &"neutral", "income": 7, "price": 19000, "blurb": "Coats, suits and hats on Pizza Row.",
		"van": [Vector3(-27.0, 0.0, 64.0), 90.0]},
	{"id": SKATES, "name": "Curb Kings", "vendor": "SkateVendor", "arch": &"skate_vendor", "at": Vector3(-44.0, 0.0, 68.0),
		"owner": &"neutral", "income": 7, "price": 22500, "blurb": "Five boards on the wall, and none of them cheap.",
		"van": [Vector3(-50.0, 0.0, 68.0), 0.0]},
	{"id": GUNS, "name": "Licensed Guns", "vendor": "LicensedGunDealer", "arch": &"gun_vendor", "at": Vector3(53.5, 0.0, 188.5),
		"owner": &"neutral", "income": 14, "price": 36000, "blurb": "Papers first, then the case comes open.", "spawned": true,
		"van": [Vector3(53.5, 0.0, 182.5), 90.0]},
	{"id": OLD_FURNITURE, "name": "Lockup Furniture", "vendor": "LockupFurnitureClerk", "arch": &"furniture_vendor", "at": Vector3(-86.2, 3.1, 2.0),
		"owner": &"neutral", "income": 6, "price": 17000, "blurb": "Shut for years. The lights are on again.", "spawned": true, "yaw": 0.0,
		"van": [Vector3(-80.2, 3.0, -6.0), 90.0]},
	{"id": &"bar_square", "name": "The Low Stool", "vendor": "Bartender", "arch": &"casino_bartender", "at": Vector3(52.1, 2.95, 33.3),
		"owner": &"neutral", "income": 6, "price": 16500, "blurb": "Four stools and a view of The Square.", "bar": true, "node": "corner_street_bar",
		"van": [Vector3(61.5, 2.95, 31.0), 0.0]},
	{"id": &"bar_tenements", "name": "Last Call", "vendor": "Bartender", "arch": &"casino_bartender", "at": Vector3(-94.0, 0.0, 80.3),
		"owner": &"neutral", "income": 6, "price": 14000, "blurb": "Cold bottles between the Tenements.", "bar": true, "node": "corner_street_bar2",
		"van": [Vector3(-99.0, 0.02, 88.0), 90.0]},
	{"id": &"bar_lockup", "name": "Hilltop Taps", "vendor": "Bartender", "arch": &"casino_bartender", "at": Vector3(-120.3, 3.0, 30.3),
		"owner": &"neutral", "income": 6, "price": 13500, "blurb": "Up the hill, and nobody asks why.", "bar": true, "node": "corner_street_bar3",
		"van": [Vector3(-109.0, 3.02, 34.0), 90.0]},
]
const NEAR := 9.0            # metres from `at` the shopkeeper is looked for
const META := &"hood_rp_rows"
const SELF := &"hood_rp_shop_rows"   # Engine meta: this script, for the patches (both sides set it)
const SHOW_FROM := ^"City/Interiors/downtown_furniture"    # the open furniture store: its show pieces stand in the old one too
const SHOW_TO := ^"City/Interiors/downtown_furniture2"
const JUNK := ^"City/Props/corner_junk_pile12"   # the heap in front of the old furniture store
const OLD_ZONE := ^"City/Interiors/downtown_furniture2/StoreZone"   # a copy of the other store's: it still says so

## The hardware store's shelves (their names in the shop's scene) and what stands on each, by the tabs of its window.
const SHELVES := {"Shelf0W": ["raw"], "Shelf0E": ["craft"], "Shelf1W": ["power"], "Shelf1E": ["network"], "Shelf2W": ["computers", "tools", "fans"],
	"Shelf2E": ["parts"], "ShelfWall": ["racks", "disks"]}
const TABS := [["materials", "Materials"], ["power", "Power"], ["network", "Network"], ["computers", "Computers"], ["parts", "Parts"], ["tools", "Tools and disks"], ["racks", "Racks"]]
const GROUPS := {
	"raw": ["sheet_metal", "plastic_shard", "screw_bag", "gear"],
	"craft": ["circuit_wire", "electrical_component", "crafting_table_kit"],
	"power": ["circuit_splitter", "hood_rp_tack", "gas_can"],
	"network": ["hood_rp_net_cable", "hood_rp_net_hub", "hood_rp_net_switch", "hood_rp_net_router", "hood_rp_net_mhub", "hood_rp_net_mswitch", "hood_rp_net_mrouter", "hood_rp_net_rackswitch", "hood_rp_wifi"],
	"computers": ["hood_rp_pc_hearth", "hood_rp_net_printer", "hood_rp_paper", "hood_rp_ink", "hood_rp_camera"],
	"tools": ["hood_rp_tools_pc", "hood_rp_tools_net", "hood_rp_line_tester", "hood_rp_box_padlock"],   # the line box tools (modules/line_box.gd)
	"fans": ["hood_rp_fan1", "hood_rp_fan2"],
	"racks": ["money_printer_rack_large", "money_printer_rack_medium", "money_printer_rack_small", "hood_rp_rig_link", "hood_rp_server_card"],
	"disks": ["hood_rp_disk_pressroom", "hood_rp_disk_ledger", "hood_rp_disk_servers"],
}


static func row_of(id: String) -> Dictionary:
	for row: Dictionary in ROWS:
		if String(row["id"]) == id:
			return row
	return {}


## Puts these shops in this world's list. True when something was put in (a new world has a new list).
static func add(tree: SceneTree, ids: Array) -> bool:
	var grid := TurfDistricts.current
	if grid == null or not is_instance_valid(grid) or grid.has_meta(META):
		return false
	grid.set_meta(META, true)
	TurfCatalog.businesses()   # builds the world's own list
	for row: Dictionary in ROWS:
		if ids.has(String(row["id"])) and TurfCatalog.business(row["id"]).is_empty():
			grid._merged_businesses.append(row.duplicate())
	for node: Node in tree.get_nodes_in_group(BuildingInterior.GROUP):   # these looked before the list was whole
		if node is BuildingInterior and (node as BuildingInterior).shop_business() == &"":
			(node as BuildingInterior).set(&"_shop_checked", false)
	if ids.has(String(OLD_FURNITURE)) and WorldRuntime.current != null:
		_clear(WorldRuntime.current.get_node_or_null(JUNK))
		var zone := WorldRuntime.current.get_node_or_null(OLD_ZONE)
		if zone is ApartmentZone:
			(zone as ApartmentZone).business_id = OLD_FURNITURE
		_dress(WorldRuntime.current)
	return true


static func in_world() -> bool:
	return TurfDistricts.current != null and is_instance_valid(TurfDistricts.current) and TurfDistricts.current.has_meta(META)


## The same couches, beds and lamps as in the other store, on the same spots of the same room. Bare copies: nothing of them
## is a prop, a shelf or a light switch.
static func _dress(world: Node) -> void:
	var from := world.get_node_or_null(SHOW_FROM) as Node3D
	var to := world.get_node_or_null(SHOW_TO) as Node3D
	if from == null or to == null or to.has_node(^"HoodRpShow"):
		return
	var decor := from.find_child("Decor", true, false) as Node3D
	if decor == null:
		return
	var copy := decor.duplicate(0) as Node3D
	copy.name = "HoodRpShow"
	to.add_child(copy)
	copy.global_transform = to.global_transform * from.global_transform.affine_inverse() * decor.global_transform
	copy.visible = true


## Out of sight and out of the way, on every machine alike. Nothing is freed.
static func _clear(heap: Node) -> void:
	if heap == null:
		return
	if heap is Node3D:
		(heap as Node3D).visible = false
	for body: Node in heap.find_children("*", "CollisionObject3D", true, false) + ([heap] if heap is CollisionObject3D else []):
		(body as CollisionObject3D).collision_layer = 0
		(body as CollisionObject3D).collision_mask = 0
		if body is RigidBody3D:
			(body as RigidBody3D).freeze = true


## The shopkeeper of one of ours, or null. Asked for all the time: the last one found is kept.
static var _kept := {}

static func keeper(id: StringName) -> Npc:
	var row := row_of(String(id))
	if row.is_empty() or not in_world() or WorldRuntime.current == null or not WorldRuntime.current.is_inside_tree():
		return null
	var last: Variant = _kept.get(id)
	if is_instance_valid(last) and _is_keeper(last, row):
		return last
	_kept.erase(id)
	for node: Node in WorldRuntime.current.get_tree().get_nodes_in_group(Npc.GROUP):
		if _is_keeper(node, row):
			_kept[id] = node
			return node
	return null


static func _is_keeper(node: Variant, row: Dictionary) -> bool:
	return node is Npc and (node as Npc).archetype == row["arch"] and (node as Npc).is_inside_tree() and not (node as Npc).is_queued_for_deletion() \
		and (node as Npc).global_position.distance_to(row["at"]) <= NEAR


## Which of ours this shopkeeper keeps, or &"".
static func shop_of(npc: Node) -> StringName:
	if npc is Npc and in_world():
		for row: Dictionary in ROWS:
			if _is_keeper(npc, row):
				return row["id"] if not TurfCatalog.business(row["id"]).is_empty() else &""
	return &""


# ------------------------------------------------------------------ the hardware store

## Which tab a thing is on. What nobody listed: a computer part, or a disk.
static func tab_of(item: String) -> String:
	for group: String in GROUPS:
		if (GROUPS[group] as Array).has(item):
			return {"raw": "materials", "craft": "materials", "fans": "parts", "disks": "tools"}.get(group, group)
	if item.begins_with("hood_rp_disk"):
		return "tools"
	return "parts" if item.begins_with("hood_rp_") else "materials"


static func narrow(stock: Array, tab: String) -> Array[StringName]:
	var out: Array[StringName] = []
	for item: Variant in stock:
		if tab_of(String(item)) == tab:
			out.append(StringName(String(item)))
	return out


static func tabs(stock: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for tab: Array in TABS:
		if not narrow(stock, tab[0]).is_empty():
			out.append({"id": StringName(tab[0]), "label": String(tab[1])})
	return out


static func label_of(item: String) -> String:
	for tab: Array in TABS:
		if tab[0] == tab_of(item):
			return tab[1]
	return "Other"


## The counter's window has tabs while the server has the store tidied up (a client asks; patches/hardware_tabs.gd).
static func tabbed() -> bool:
	var net: Variant = Engine.get_meta(&"hood_rp_net") if Engine.has_meta(&"hood_rp_net") else null
	if not is_instance_valid(net) or not net.active:
		return false
	var set_out: Variant = net.shared("shelf_plan", {})
	return set_out is Dictionary and not (set_out as Dictionary).is_empty()


## {shelf name: [items]} of what the store sells now. A shelf whose goods are all switched off is left as the game has it.
static func plan(goods: Array) -> Dictionary:
	var out := {}
	for shelf: String in SHELVES:
		var list: Array = []
		for group: String in SHELVES[shelf]:
			for item: Variant in (narrow(goods, "parts") if group == "parts" else GROUPS[group]):
				if group == "parts" and (GROUPS["fans"] as Array).has(String(item)):
					continue   # one shelf has eleven spots
				if goods.has(StringName(String(item))) or goods.has(String(item)):
					list.append(String(item))
		if not list.is_empty():
			out[shelf] = list
	return out


## Takes the old block and its grab spot off a shelf at once. The game only frees them at the end of the frame, so the new grab spot
## would find its name taken and get another one on each machine: E goes by that name, and nobody could take the new thing.
static func _bare(socket: ShelfSocket) -> void:
	for old: Variant in [socket._display, socket._interact]:
		if is_instance_valid(old) and (old as Node).get_parent() == socket:
			socket.remove_child(old as Node)
	socket.release()


## The spots of the hardware store whose grab spot has a name of its own on this machine, as [item]: E does nothing there.
static func lost_spots(tree: SceneTree) -> Array:
	var out: Array = []
	for node: Node in tree.get_nodes_in_group(&"store_shelf"):
		var shelf := node as StoreShelf
		if shelf == null or shelf.business != HARDWARE:
			continue
		for socket: ShelfSocket in shelf._sockets:
			if is_instance_valid(socket._interact) and String(socket._interact.name) != "Grab":
				out.append(String(socket.stock_item()))
	return out


## Puts the plan on the shelves that stand in the world and don't have it yet. How many shelves changed.
static func shelve(tree: SceneTree, plan_in: Dictionary, server: bool) -> int:
	var changed := 0
	for node: Node in tree.get_nodes_in_group(&"store_shelf"):
		var shelf := node as StoreShelf
		if shelf == null or shelf.business != HARDWARE or not plan_in.has(String(shelf.name)) or shelf.has_meta(StoreShelf.PROP_ITEM_META):
			continue
		var want: Array = plan_in[String(shelf.name)]
		if shelf.get_meta(META, []) == want:
			continue
		shelf.set_meta(META, want.duplicate())
		var typed: Array[StringName] = []
		for item: Variant in want:
			typed.append(StringName(String(item)))
		shelf.items = typed
		for socket: ShelfSocket in shelf._sockets:
			socket.item = &""
			_bare(socket)
		if server:
			var had := Stores.owned(HARDWARE)
			shelf._fill_sockets()
			if had:
				for i: int in shelf._filled.size():
					shelf._filled[i] = 0
				shelf._reconcile_owned()
			shelf._push_state()
		else:
			for i: int in shelf._sockets.size():
				shelf._sockets[i].assign(shelf._item_for(i))
			shelf._rpc_request_state.rpc_id(NetUtil.SERVER_ID)
		shelf._show_all()
		changed += 1
	return changed
