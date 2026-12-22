extends Node
## Power wires in one piece on this client: the wire being run keeps its tacks here and nothing stands in the world until its
## far end is plugged. The server checks and lays it (server modules/wire_runs.gd). MIT License, Copyright (c) 2026
## Rekington. Docs: docs/wire_runs.md.
##
## Patches on the game's circuit_net.gd ask this part by its meta: patches/wire_tack.gd (a wall under the crosshair),
## wire_ghost.gd (the yellow wire), wire_plug.gd (the far end), wire_back.gd (right click), wire_word.gd (the hint).

const FEATURE := "wire_runs"
const META := &"hood_rp_wire_runs"
const TACK := &"hood_rp_tack"
const WAIT_MS := 2000

var hood
var net: Node
var Item: GDScript
var via: Array = []            # tacks so far, net_item.gd clip_row
var _from: CircuitNode         # where the run that `via` belongs to starts
var _wait_until := 0
var _hint: Label
var _tacks: Node3D


func setup(hood_in, net_in: Node) -> void:
	hood = hood_in
	net = net_in
	Item = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("net_item.gd"))
	Engine.set_meta(META, self)
	net.on("wire_run", _on_answer)
	hood.ui.add_hud(_make_hint, "hood_rp")


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


## A power wire is being run and this server keeps wires in one piece.
func ours() -> bool:
	var start := CircuitNet.linking_from()
	if start == null or start.is_water() or net == null or not net.active or not net.feature_on(FEATURE):
		via = []
		_from = null
		return false
	if start != _from:
		_from = start
		via = []
		_wait_until = 0
	return true


func waits() -> bool:
	return Time.get_ticks_msec() < _wait_until


func left(player: Node) -> int:
	var inv := player.get(&"inventory") as Inventory if player != null else null
	return maxi(int(inv.count_of(TACK)) - via.size(), 0) if inv != null else 0


func _last_hold() -> Vector3:
	return Item.clip_hold(via.back()) if not via.is_empty() else _from.port_point()


## The wall or ceiling under the crosshair: {row} or {why}, {} when there is none in reach.
func spot(player: Player) -> Dictionary:
	if player == null or not player.is_inside_tree():
		return {}
	var from := player.aim_origin()
	var query := PhysicsRayQueryParameters3D.create(from, from + player.aim_direction() * CircuitNet.PIN_REACH, 1 | 16)
	query.exclude = [player.get_rid()]
	var hit := player.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var normal := (hit["normal"] as Vector3).normalized()
	if not CircuitNet.is_pin_surface(hit.get("collider")) or not CircuitNet.is_pin_normal(normal):
		return {"why": CircuitNet.PIN_SURFACE_TEXT}
	var row: Array = Item.clip_row(hit["position"], normal)
	if _last_hold().distance_to(Item.clip_hold(row)) > CircuitNet.MAX_RANGE:
		return {"why": "Too far. Tack the wire on the way."}
	if via.size() >= int(Item.MAX_CLIPS):
		return {"why": "That is enough tacks for one wire."}
	if left(player) < 1:
		return {"why": "No Wall Tacks left. The hardware store sells them."}
	return {"row": row}


## patches/wire_tack.gd: left click on no device. True: it was ours.
func tack(player: Node) -> bool:
	var me := player as Player
	if not ours() or me == null or not me.is_local:
		return false
	if waits():
		return true
	var found := spot(me)
	if found.is_empty():
		return false
	if found.has("why"):
		hood.ui.toast(hood.t(String(found["why"])), 2)
		return true
	via.append(found["row"])
	Sfx.play_ui(&"ui_click", -14.0)
	return true


## patches/wire_plug.gd: left click on a device while a wire is run. False: no tacks, the game plugs it.
func plug(node: CircuitNode) -> bool:
	if not ours() or node == null or node == _from or node.is_water():
		return false
	if waits():
		return true
	if via.is_empty():
		return false
	if _last_hold().distance_to(node.port_point()) > CircuitNet.MAX_RANGE:
		hood.ui.toast(hood.t("Too far. Tack the wire on the way."), 2)
		return true
	_wait_until = Time.get_ticks_msec() + WAIT_MS
	net.request("wire_run", {"a": String(_from.get_path()), "b": String(node.get_path()), "via": via.duplicate(true)})
	return true


func _on_answer(value: Variant) -> void:
	if not value is Dictionary:
		return
	_wait_until = 0
	var ok := bool((value as Dictionary).get("ok", false))
	hood.ui.toast(hood.t(str((value as Dictionary).get("text", ""))), 1 if ok else 2)
	if ok and CircuitNet.is_linking():
		via = []
		_from = null
		CircuitNet._linking_from = null
		CircuitNet._hide_ghost()
		CircuitNet.set_process(false)


## patches/wire_back.gd: right click. The newest tack comes off first; with none left the game stops the run.
func back() -> bool:
	if not ours() or via.is_empty():
		return false
	via.pop_back()
	Sfx.play_ui(&"ui_click", -16.0)
	return true


## patches/wire_word.gd: the word of the left click, "" for the game's own.
func word(player: Player) -> String:
	if not ours() or CircuitNet.resolve_circuit_for_player(player, true) != null:
		return ""
	return "Tack" if spot(player).has("row") else ""


# ------------------------------------------------------------------ what is seen

## The whole wire from its start over its tacks to `dest`, in world metres. Pure.
static func line_through(start: Vector3, holds: Array, dest: Vector3, last_tacked: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	var stops: Array = [start] + holds + [dest]
	for i: int in stops.size() - 1:
		var far: float = (stops[i] as Vector3).distance_to(stops[i + 1])
		var tight: bool = not holds.is_empty() or last_tacked
		var part := CircuitNet._cable_points(stops[i], stops[i + 1], CircuitNet._pin_sag(far) if tight else CircuitNet._device_sag(far))
		out.append_array(part if i == 0 else part.slice(1))
	return out


## patches/wire_ghost.gd: draws the wire being run. False: the game draws it.
func ghost() -> bool:
	if not ours():
		return false
	var me := UIManager.local_player as Player
	if me == null or me.camera == null:
		return false
	var dest: Vector3 = me.camera.global_position - me.camera.global_basis.z * 2.2
	dest.y = maxf(dest.y, 0.08)
	var on_wall := false
	var other := CircuitNet.resolve_circuit_for_player(me, true)
	if other != null and other != _from:
		dest = other.port_point()
	elif other == null:
		var found := spot(me)
		if found.has("row"):
			dest = Item.clip_hold(found["row"])
			on_wall = true
	CircuitNet._ensure_ghost()
	var mesh: MeshInstance3D = CircuitNet._ghost
	var holds := via.map(func(row: Array) -> Vector3: return Item.clip_hold(row))
	mesh.mesh = CircuitNet._tube_mesh(CircuitNet._to_parent_all(line_through(_from.port_point(), holds, dest, on_wall)), CircuitNet.CABLE_RADIUS)
	mesh.material_override = CircuitNet._ghost_material()
	mesh.extra_cull_margin = 4.0
	mesh.visible = true
	_draw_tacks(mesh, holds)
	return true


func _draw_tacks(under: MeshInstance3D, holds: Array) -> void:
	if not is_instance_valid(_tacks) or _tacks.get_parent() != under:
		_tacks = Node3D.new()
		under.add_child(_tacks)
	while _tacks.get_child_count() > holds.size():
		var last := _tacks.get_child(_tacks.get_child_count() - 1)
		_tacks.remove_child(last)
		last.queue_free()
	while _tacks.get_child_count() < holds.size():
		var head := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.035
		ball.height = 0.07
		head.mesh = ball
		head.material_override = CircuitNet._ghost_material()
		_tacks.add_child(head)
	for i: int in holds.size():
		(_tacks.get_child(i) as Node3D).global_position = holds[i]


func _make_hint() -> Control:
	var label: Label = hood.ui.text("", false)
	label.name = "HoodRpWireHint"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	label.offset_left = -300.0
	label.offset_right = 300.0
	label.offset_top = -260.0
	label.offset_bottom = -230.0
	label.visible = false
	_hint = label
	return label


func hint_text(player: Node) -> String:
	if via.is_empty():
		return hood.t("One wire to the other end. Wall Tacks in your bag: %d") % left(player)
	return hood.t("Wire on %d tacks, %d left in your bag. Right click takes the last one off.") % [via.size(), left(player)]


func _process(_delta: float) -> void:
	if not is_instance_valid(_hint):
		return
	var show := CircuitNet.is_linking() and ours()
	_hint.visible = show
	if show:
		var text := hint_text(UIManager.local_player)
		if _hint.text != text:
			_hint.text = text
