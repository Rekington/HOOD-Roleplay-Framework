extends Node
## J56: our in-world computers, the client's side in the world: the item, what every monitor shows, its E prompt, and
## the talk with the server (hood_rp_server modules/computers.gd). MIT License, Copyright (c) 2026 Rekington.
## See docs/computers.md.
##
##   views/computer_os.gd          the desktop (a SubViewport)
##   computer/os_shell.gd          HOOD 2000, the desktop while `pc_shell` is on (docs/computer_kit.md)
##   computer/computer_window.gd   sitting at it: camera, mouse, keys, looking away, leaving
##   computer/computer_item.gd     the item and its model (an equal copy in hood_rp_server/data)
##
## A monitor nobody here uses shows a still picture: READY, or IN USE while somebody sits at it (shared
## `computers_in_use`, node paths only). What that player does is never sent to anybody else.
##
## The picture is the screensaver of that system. It moves on twice a second, and only while this player stands near.
##
## A shop a player runs has a computer or a till of the game's own (group store_computer). While `business_computer` is on
## it gets our screen and runs Ledgerline 2000 (docs/business_computer.md): E asks the server for the shop's computer
## (open_shop, from patches/business_computer.gd), whose path is "shop:<shop id>". Off: the game's picture, the phone's way.
##
## Does nothing on a server that isn't ours: no such item stands there and no computer_open ever comes.

const META := &"hood_rp_computer_screen"
const OS_META := &"hood_rp_computer_os"
const FEATURE := "computers"
const SHELL := "pc_shell"
const POWER := "pc_power"
const TIED := ["cuffed", "surrendered", "kidnap"]   # shared tables with a row per tied player (parts/lean.gd)
const SHOP := "shop:"         # modules/computers.gd SHOP
const SHOP_GROUP := &"store_computer"
const IDLE_STEP := 0.5       # seconds between two pictures on a resting monitor
const IDLE_METRES := 8.0     # further off it stands still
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
var _shell                   # computer/os_shell.gd, made the first time `pc_shell` is on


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
		if key == "computers_in_use" or key == "pc_cases_open" or key == "pc_dead" or key == "computers_on" or key == "features" or key == "businesses":
			_paint_all())
	net.active_changed.connect(func(on: bool) -> void:
		if not on and path != "":
			window.get_up(true)
		_paint_all())
	get_tree().node_added.connect(_on_node_added)
	var clock := Timer.new()
	clock.name = "IdleClock"
	clock.wait_time = IDLE_STEP
	clock.autostart = true
	clock.timeout.connect(_stir)
	add_child(clock)
	set_process(false)


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


## The desktop our computers run: HOOD 2000 while `pc_shell` is on, else the one before. Whoever sits keeps what they have.
func os() -> Object:
	var before: Object = Engine.get_meta(OS_META) if Engine.has_meta(OS_META) else null
	if before != null and before.live:
		return before
	if _shell != null and _shell.live:
		return _shell
	return shell() if net.feature_on(SHELL) else before


func shell() -> Node:
	if _shell == null:
		_shell = (load(_dir.path_join("computer/os_shell.gd")) as Script).new()
		_shell.name = "Shell"
		add_child(_shell)
		_shell.setup(hood, net)
	return _shell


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


## Is it switched on? Everybody sees the same: shared `computers_on` (modules/pc_power.gd). Always while that is off.
func turned_on(node: Node) -> bool:
	if not net.feature_on(POWER) or not net.feature_on(SHELL):
		return true
	var table: Variant = net.shared("computers_on", {})
	return table is Dictionary and (table as Dictionary).has(key_of(node))


func usable(id: int) -> bool:
	var node := instance_from_id(id) as Node
	return runs(node) and (not in_use(node) or (node is Desk and net.feature_on("pc_logon")))   # its owner may put somebody out (modules/computers.gd)


## Is anything on this computer switched on?
func runs(node: Node) -> bool:
	if node == null or not bool(Item.switched_on(device_of(node), net.feature_on)):
		return false
	if node is Desk:
		return not dark(node) and dead(node) == ""
	var run_by_players: Variant = net.shared("businesses", {})
	return run_by_players is Dictionary and (run_by_players as Dictionary).has(String(node.get(&"business")))


## Why it does not start, "" when it does: what its case lacks, or that it is open (parts/pc_open.gd).
func dead(node: Node) -> String:
	var bench := _bench()
	return String(bench.call(&"dead_text", node)) if bench != null and node is Desk else ""


func _bench() -> Object:
	var bench: Variant = Engine.get_meta(&"hood_rp_pc_open") if Engine.has_meta(&"hood_rp_pc_open") else null
	return bench as Object if bench is Object and is_instance_valid(bench) else null


## No power at its inlet, as parts/net_world.gd heard from the server.
func dark(node: Node) -> bool:
	var world: Variant = Engine.get_meta(&"hood_rp_net_world") if Engine.has_meta(&"hood_rp_net_world") else null
	return world is Object and is_instance_valid(world) and bool((world as Object).call(&"dark_node", node))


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
	if not in_use(node) and not turned_on(node):
		return "Use computer (off)"
	return "In use" if in_use(node) else "Use %s" % String(os().DEVICES[device_of(node)]["os"])


func prompt_for(_player: Node, id: int) -> String:
	var node := instance_from_id(id) as Desk
	var bench: Object = _bench()
	var more := String(bench.call(&"prompt_part", node)) if bench != null else ""
	if more != "":
		return more
	if dark(node):
		return "No power. Run a wire from a splitter to the back of it"
	if dead(node) != "":
		return dead(node)
	if not runs(node):
		return "Switched off"
	if in_use(node):
		return "In use"
	if not turned_on(node):
		return "Use computer (off)"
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


## The resting picture of a computer: dark while it is switched off, or the feature is.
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
	if not runs(node) or not turned_on(node):
		put_picture(quad, null)
		return
	var busy: bool = in_use(node) and key_of(node) != path
	put_picture(quad, desktop.idle_texture(device_of(node), busy))


## The resting monitors near this player move on, one picture for each kind.
func _stir() -> void:
	var desktop := os()
	var cam := net.camera() as Camera3D
	if desktop == null or cam == null or _computers.is_empty():
		return
	var near := {}
	for id: int in _computers:
		var node: Node3D = instance_from_id(id) as Node3D if is_instance_id_valid(id) else null
		if node != null and node.is_inside_tree() and node.global_position.distance_to(cam.global_position) < IDLE_METRES \
				and runs(node) and key_of(node) != path:
			near["%s|%s" % [device_of(node), in_use(node)]] = [device_of(node), in_use(node)]
	for row: Array in near.values():
		desktop.step_idle(String(row[0]), bool(row[1]), IDLE_STEP)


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
		if os() == _shell and int((data as Dictionary).get("rq", 0)) > 0:
			_shell.result(int(data["rq"]), true, "")


func _on_result(data: Variant) -> void:
	if path == "" or not data is Dictionary or String((data as Dictionary).get("path", "")) != path:
		return
	_heard = 0.0
	if os() == _shell:
		_shell.result(int((data as Dictionary).get("rq", 0)), bool((data as Dictionary).get("ok", false)), String((data as Dictionary).get("text", "")))
		return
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
	if not desktop.leave_asked.is_connected(_get_up):
		desktop.leave_asked.connect(_get_up)
		desktop.asked.connect(func(op: String, more: Dictionary) -> void:
			if path != "":
				_send(op, path, more))
	if window != null and is_instance_valid(window):
		window.os = desktop
		return true
	var layer: Node = hood.ui.call(&"_ui_parent") if hood.ui.has_method(&"_ui_parent") else null
	if layer == null:
		return false
	window = (load(_dir.path_join("computer/computer_window.gd")) as Script).new()
	window.part = self
	window.os = desktop
	window.left.connect(_on_left)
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
