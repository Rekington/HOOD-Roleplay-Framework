extends Node
## J56: our in-world computers, the client's side in the world: the item, what every monitor shows, its E prompt, and
## the talk with the server (hood_rp_server modules/computers.gd). Copyright (c) 2026 Rekington.
## See docs/computers.md.
##
##   views/computer_os.gd          the desktop (a SubViewport)
##   computer/computer_window.gd   sitting at it: camera, mouse, keys, looking away, leaving
##   computer/computer_item.gd     the item and its model (an equal copy in hood_rp_server/data)
##
## A monitor nobody here uses shows a still picture: READY, or IN USE while somebody sits at it (shared
## `computers_in_use`, node paths only). What that player does is never sent to anybody else.
##
## A shop a player runs has a computer or a till of the game's own (group store_computer). While `business_computer` is on
## it gets our screen and runs Ledgerline 2000 (docs/business_computer.md): E asks the server for the shop's computer
## (open_shop, from patches/business_computer.gd), whose path is "shop:<shop id>". Off: the game's picture, the phone's way.
##
## Does nothing on a server that isn't ours: no such item stands there and no computer_open ever comes.

const META := &"hood_rp_computer_screen"
const OS_META := &"hood_rp_computer_os"
const FEATURE := "computers"
const TIED := ["cuffed", "surrendered", "kidnap"]   # shared tables with a row per tied player (parts/lean.gd)
const SHOP := "shop:"         # modules/computers.gd SHOP
const SHOP_GROUP := &"store_computer"
const LOST_SECONDS := 15.0   # no answer for this long: the desktop says so

var hood
var net: Node
var Item: GDScript
var window                   # computer/computer_window.gd, made the first time
var path := ""               # the computer we sit at, "" at none
var _computers: Array = []   # instance ids of the computers in the world
var _asked_at := 0           # instance id of the shop computer we pressed E on
var _beat := 5.0
var _next_beat := 0.0
var _heard := 0.0            # seconds since the server last answered
var _dir := ""


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	_dir = (get_script() as Script).resource_path.get_base_dir().get_base_dir()
	Item = load(_dir.path_join("computer/computer_item.gd"))
	Item.register(hood, "hood_rp")
	net.on("computer_open", _on_open)
	net.on("computer_state", _on_state)
	net.on("computer_result", _on_result)
	net.on("computer_closed", _on_closed)
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "computers_in_use" or key == "features" or key == "businesses":
			_paint_all())
	net.active_changed.connect(func(on: bool) -> void:
		if not on and path != "":
			window.get_up(true)
		_paint_all())
	get_tree().node_added.connect(_on_node_added)
	set_process(false)


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func os() -> Object:
	return Engine.get_meta(OS_META) if Engine.has_meta(OS_META) else null


# ------------------------------------------------------------------ the monitors in the world

func _on_node_added(node: Node) -> void:
	if node is Desk and Item.device_of((node as Desk).item_id) != "":
		_meet.call_deferred(node.get_instance_id())
	elif node is StaticBody3D and node.has_method(&"activate_local"):   # its group is only set once it is ready
		_meet_shop.call_deferred(node.get_instance_id())


func _meet(id: int) -> void:
	var node := instance_from_id(id) as Node3D
	if node == null or not node.is_inside_tree() or _is_ghost(node) or _computers.has(id):
		return
	_computers.append(id)
	var area := node.get_node_or_null(^"Interactable") as Interactable
	if area != null:
		area.prompt_provider = prompt_for.bind(id)
		area.info_provider = func(_player: Node) -> bool: return not usable(id)
	paint(node)


func _meet_shop(id: int) -> void:
	var node := instance_from_id(id) as Node3D
	if node != null and node.is_inside_tree() and node.is_in_group(SHOP_GROUP) and not _computers.has(id):
		_computers.append(id)
		paint(node)


func _is_ghost(node: Node) -> bool:
	var n := node
	while n != null:
		if n.has_meta(&"build_ghost"):
			return true
		n = n.get_parent()
	return false


## Which of our systems a computer runs, "" for none.
func device_of(node: Node) -> String:
	if node is Desk:
		return Item.device_of((node as Desk).item_id)
	return Item.SHOP_DEVICE if node != null and node.is_in_group(SHOP_GROUP) else ""


## What the server calls this computer: the path of its node, or the shop it stands in.
func key_of(node: Node) -> String:
	if node.is_in_group(SHOP_GROUP):
		return SHOP + String(node.get(&"business"))
	return String(node.get_path())


func _node_at(at: String) -> Node3D:
	if not at.begins_with(SHOP):
		return get_tree().root.get_node_or_null(NodePath(at)) as Node3D if at != "" else null
	for id: int in [_asked_at] + _computers:
		var node: Node3D = instance_from_id(id) as Node3D if is_instance_id_valid(id) else null
		if node != null and node.is_inside_tree() and key_of(node) == at:
			return node
	return null


func in_use(node: Node) -> bool:
	var table: Variant = net.shared("computers_in_use", {})
	return table is Dictionary and node != null and node.is_inside_tree() \
		and (table as Dictionary).has(key_of(node))


func usable(id: int) -> bool:
	return runs(instance_from_id(id) as Node) and not in_use(instance_from_id(id) as Node)


## Is anything on this computer switched on?
func runs(node: Node) -> bool:
	if node == null or not bool(Item.switched_on(device_of(node), net.feature_on)):
		return false
	if node is Desk:
		return true
	var run_by_players: Variant = net.shared("businesses", {})
	return run_by_players is Dictionary and (run_by_players as Dictionary).has(String(node.get(&"business")))


## E on a shop's own computer: asks the server to sit down. False when it isn't ours to open (the phone's way then).
func open_shop(node: Node) -> bool:
	if not node is Node3D or not runs(node) or os() == null or not bool(Item.add_shop_screen(node as Node3D)):
		return false
	_asked_at = node.get_instance_id()
	net.request("computer", {"op": "shop", "shop": String(node.get(&"business"))})
	return true


## The prompt of a shop's own computer, "" when it isn't ours to open.
func shop_prompt(node: Node) -> String:
	if not runs(node) or os() == null:
		return ""
	return "In use" if in_use(node) else "Use %s" % String(os().DEVICES[device_of(node)]["os"])


func prompt_for(_player: Node, id: int) -> String:
	var node := instance_from_id(id) as Desk
	if not runs(node):
		return "Switched off"
	if in_use(node):
		return "In use"
	var desktop := os()
	var device: String = Item.device_of(node.item_id) if node != null else ""
	if desktop == null or not desktop.DEVICES.has(device):
		return "Use computer"
	return "Use %s" % String(desktop.DEVICES[device]["os"])


func _paint_all() -> void:
	for id: int in _computers.duplicate():
		var node := instance_from_id(id) as Node3D
		if node == null or not node.is_inside_tree():
			_computers.erase(id)
		elif key_of(node) != path:
			paint(node)


## The resting picture of a computer: dark while the feature is off.
func paint(node: Node3D) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.is_in_group(SHOP_GROUP):   # while it isn't ours the game's own picture is on it
		var ours: bool = runs(node) and bool(Item.add_shop_screen(node))
		for part: String in ["Backing", "Screen"]:
			if node.has_node(NodePath(part)):
				(node.get_node(NodePath(part)) as Node3D).visible = ours
	var quad := node.get_node_or_null(^"Screen") as MeshInstance3D
	var desktop := os()
	if quad == null or desktop == null:
		return
	if not runs(node):
		put_picture(quad, null)
		return
	var busy: bool = in_use(node) and key_of(node) != path
	put_picture(quad, desktop.idle_texture(device_of(node), busy))


func put_picture(quad: MeshInstance3D, picture: Texture2D) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color.WHITE if picture != null else Color(0.02, 0.02, 0.02)
	mat.albedo_texture = picture
	quad.material_override = mat


# ------------------------------------------------------------------ the server

func _on_open(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	var at := String(d.get("path", ""))
	var desktop := os()
	var node := _node_at(at)
	var device := String(d.get("device", ""))
	if path != "":
		window.get_up(true)
	if node == null or desktop == null or not desktop.DEVICES.has(device) or node.get_node_or_null(^"Screen") == null \
			or not _ensure_window(desktop):
		_send("close", at)
		return
	path = at
	_beat = maxf(float(d.get("beat", 5.0)), 1.0)
	_next_beat = _beat
	_heard = 0.0
	window.sit(node, device, d.get("state", {}) if d.get("state") is Dictionary else {})
	if not window.is_open:
		path = ""
		_send("close", at)
		return
	set_process(true)


func _on_state(data: Variant) -> void:
	if path == "" or not data is Dictionary or String((data as Dictionary).get("path", "")) != path:
		return
	_heard = 0.0
	var fresh: Variant = (data as Dictionary).get("state")
	if fresh is Dictionary:
		os().set_state(fresh)


func _on_result(data: Variant) -> void:
	if path == "" or not data is Dictionary or String((data as Dictionary).get("path", "")) != path:
		return
	_heard = 0.0
	os().note(bool((data as Dictionary).get("ok", false)), String((data as Dictionary).get("text", "")))


func _on_closed(data: Variant) -> void:
	if path == "" or not data is Dictionary or String((data as Dictionary).get("path", "")) != path:
		return
	var why := String((data as Dictionary).get("why", ""))
	window.get_up(true)
	if why != "":
		UIManager.toast(why, UIManager.ToastKind.WARN)


func _process(delta: float) -> void:
	if path == "":
		set_process(false)
		return
	_heard += delta
	if _heard > LOST_SECONDS:
		os().set_lost(true)
	_next_beat -= delta
	if _next_beat <= 0.0:
		_next_beat = _beat
		_send("ping", path)


func _send(op: String, at: String, more: Dictionary = {}) -> void:
	var ask := more.duplicate()
	ask["op"] = op
	ask["path"] = at
	net.request("computer", ask)


func _on_left(told: bool) -> void:
	var was := path
	path = ""
	set_process(false)
	if was != "" and not told:
		_send("close", was)


func _ensure_window(desktop: Object) -> bool:
	if window != null and is_instance_valid(window):
		return true
	var layer: Node = hood.ui.call(&"_ui_parent") if hood.ui.has_method(&"_ui_parent") else null
	if layer == null:
		return false
	window = (load(_dir.path_join("computer/computer_window.gd")) as Script).new()
	window.part = self
	window.os = desktop
	window.left.connect(_on_left)
	if not desktop.leave_asked.is_connected(_get_up):
		desktop.leave_asked.connect(_get_up)
		desktop.asked.connect(func(op: String, more: Dictionary) -> void:
			if path != "":
				_send(op, path, more))
	layer.add_child(window)
	return true


func _get_up() -> void:
	if path != "":
		window.get_up()


## Cuffed, hands up or held, as the server shares it.
func tied(player: Player) -> bool:
	for key: String in TIED:
		var table: Variant = net.shared(key, {})
		if table is Dictionary and (table as Dictionary).has(str(player.peer_id)):
			return true
	return false
