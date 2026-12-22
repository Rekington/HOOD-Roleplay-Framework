extends Node
## The city's shops on this client (F4; docs/more_shops.md, docs/stock_rooms.md, docs/hardware_store.md). MIT, by Rekington.
##
## - Puts the shops the server added in this world's list (shop_rows.gd; shared value `shop_rows`), as the server did.
## - Puts the server's goods on the hardware store's shelves (shared value `shelf_plan`).
## - Keeps what a shopkeeper's stock room holds (message shop_left) for patches/stock_left.gd.
## A world streams its shelves in, so both are looked at again and again.

const META := &"hood_rp_city_shops"
const EVERY := 1.0
const WINDOWS := [&"shop", &"clothing_shop"]

var net: Node
var Rows: GDScript
var _in := 0.0
var _npc := ""
var _left := {}


func setup(_hood, net_in: Node) -> void:
	net = net_in
	Rows = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("shop_rows.gd"))
	Engine.set_meta(META, self)
	Engine.set_meta(Rows.SELF, Rows)
	net.on("shop_left", _on_left)
	net.active_changed.connect(func(_on: bool) -> void:
		_npc = ""
		_left = {})


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _process(delta: float) -> void:
	_in -= delta
	if _in > 0.0:
		return
	_in = EVERY
	if net == null or not net.active or WorldRuntime.current == null or not is_inside_tree():
		return
	var ids: Variant = net.shared("shop_rows", [])
	if ids is Array and not (ids as Array).is_empty():
		Rows.add(get_tree(), ids)
	var plan: Variant = net.shared("shelf_plan", {})
	if plan is Dictionary and not (plan as Dictionary).is_empty():
		Rows.shelve(get_tree(), plan, false)


func _on_left(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("items") is Dictionary:
		return
	_npc = String(data.get("npc", ""))
	_left = data["items"]
	for id: StringName in WINDOWS:
		var window = UIManager.find_window(id)
		if window != null and is_instance_valid(window) and bool(window.get(&"is_open")) and window.has_method(&"_rebuild"):
			window.call(&"_rebuild")


## Units of a thing at this shopkeeper: -1 when the server said nothing, which is no end of them.
func left(npc: Node, item: StringName) -> int:
	if net == null or not net.active or not is_instance_valid(npc) or not npc.is_inside_tree() or String(npc.get_path()) != _npc:
		return -1
	return int(_left.get(String(item), 0))
