extends Node
## Power lines (feature `power_grid`, server modules/power_grid.gd, docs/power_grid.md). Copyright (c) 2026 Rekington.
## All rights reserved (private test build, see LICENSE).
##
## The game decides a knocked street lamp on every machine by itself and stands it up again after 60 s. On an RP server
## with the power grid on, the server's outage list is the truth: the shared table `power_outages`
## {rows: [{id, at: [x, y, z]}], fallen_seconds}. This part keeps every listed lamp down here (shape off, pole and
## light hidden, wires down, phase DOWN, its reset timer stopped), quietly: no debris, no sound, so a lamp this
## client never saw fall, or one it saw stand up, matches everyone else's. A lamp that leaves the list (repaired, or
## the city fixed it) stands up again. Checked every CHECK_EVERY seconds, which also catches lamps that come back into
## the tree. RP off or the switch off: every lamp it holds stands up, the game's own 60 s again.
##
## The loose fallen pole of a knock this client saw is removed after `fallen_seconds`, so many outages cost no
## physics; the stump stays.
##
## The fix prompt (J14): while this player is on Maintenance duty (the server's `power_grid_state` {on, repairing}),
## every listed outage gets a game Interactable (gameplay/interactable.gd) at its pole, inside a small Node3D of ours
## under the game world. Looking at it shows the game's own world prompt, "Fix power line" with the game's interact
## keycap (prompt_key "E" is the game's name for the `interact` action, whatever key it is bound to), and pressing
## interact runs our activate_local: `power_grid` {op: "repair", id}. The server checks duty, range and the rest and
## answers with its alerts; while it repairs, the prompt counts down. Off duty, RP off or the line fixed: the spot
## goes. The Interactable is this client's only: the game's own interact RPC finds no node on the server and stops.
##
## Game parts used, every one guarded (a renamed member means: leave lamps alone, vanilla 60 s): Knockable
## (props/knockable.gd: reset_seconds, phase, _shape, _timer, _fallen, stand_up(), spot_clear(), is_down(),
## fallen_body(), static _cells by 16 m cell), StreetLamp (props/street_lamp.gd: _pole, _light), PoleWires
## (world/city/pole_wires.gd: group pole_wires, poles, index_of, drop_pole, restore_pole), Interactable (verb,
## display_name, max_distance, prompt_provider; the host's activate_local), WorldRuntime.current.

const FEATURE := "power_grid"
const SHARE_KEY := "power_outages"
const CHECK_EVERY := 2.0
const HOLD_SECONDS := 1.0e9
const VANILLA_RESET := 60.0
const PHASE_STANDING := 0
const PHASE_DOWN := 2
const CELL := 16.0
const MATCH_METRES := 0.6
const STAND_FORCE_MS := 10000      # a lamp to stand up waits this long for a clear spot, then stands anyway
const SPOT_PREFIX := "RPPowerFix_"
const SPOT_HEIGHT := 2.2           # the fix spot's cylinder, standing on the stump
const SPOT_RADIUS := 0.5
const SPOT_REACH := 3.0            # Interactable.max_distance (the server's repair_range is 4 m, flat)

## The host of one fix spot: the game's Interactable calls activate_local on its parent when interact is pressed.
class FixSpot extends Node3D:
	var id := ""
	var part: Object
	func activate_local(_player: Node) -> void:
		if part != null and is_instance_valid(part):
			part.call(&"_press", id)

var hood
var net: Node
var _rows: Array = []              # the shared list, as [{id, at: Vector3}]
var _fallen_seconds := 30.0
var _held := {}                    # outage id -> lamp node held down here
var _seen_ms := {}                 # outage id -> Time.get_ticks_msec() first held (for fallen_seconds)
var _release := {}                 # instance id -> {lamp, since_ms}: lamps waiting to stand up
var _internals_ok := -1            # -1 unknown, 0 missing (leave lamps alone), 1 fine
var _left := CHECK_EVERY
var _duty := false                 # on Maintenance duty (the last power_grid_state)
var _repair_id := ""               # the outage being repaired, and when it ends here
var _repair_until_ms := 0
var _spots := {}                   # outage id -> FixSpot


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	net.shared_changed.connect(func(key: String, value: Variant) -> void:
		if key == SHARE_KEY:
			_take(value)
			_check())
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_duty = false
		_take(net.shared(SHARE_KEY, {}))
		_check())
	net.on("power_grid_state", _on_state)


func _exit_tree() -> void:
	_rows.clear()
	_duty = false
	_check()


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = CHECK_EVERY
	_check()


# ------------------------------------------------------------------ for the selftest

## How many street lamps this client can see in the game's knockable grid (0: none loaded, or the grid moved).
func lamps_known() -> int:
	var count := 0
	var cells: Variant = (Knockable as Script).get(&"_cells")
	if cells is Dictionary:
		for list: Variant in (cells as Dictionary).values():
			if list is Array:
				for piece: Variant in list:
					if _is_lamp(piece):
						count += 1
	return count


## {listed, held, missing: [ids], standing: [ids]}: the shared outages against the lamps held down here.
func hold_report() -> Dictionary:
	var missing: Array = []
	var standing: Array = []
	for row: Dictionary in _rows:
		var id := String(row["id"])
		var lamp: Variant = _held.get(id)
		if lamp == null or not is_instance_valid(lamp):
			missing.append(id)
		elif not bool((lamp as Node).call(&"is_down")):
			standing.append(id)
	return {"listed": _rows.size(), "held": _held.size(), "missing": missing, "standing": standing,
		"internals": _internals_ok}


## {duty, listed, spots}: the fix prompts this client has up (the tester's power_fix_prompt).
func fix_report() -> Dictionary:
	var live := 0
	for id: String in _spots:
		if is_instance_valid(_spots[id]):
			live += 1
	return {"duty": _duty, "listed": _rows.size(), "spots": live}


# ------------------------------------------------------------------ the fix prompt (J14)

func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	_duty = bool(d.get("feature", false)) and bool(d.get("on", false))
	var rep: Variant = d.get("repairing")
	if _duty and rep is Dictionary and not (rep as Dictionary).is_empty():
		_repair_id = String((rep as Dictionary).get("id", ""))
		_repair_until_ms = Time.get_ticks_msec() + int(float((rep as Dictionary).get("left", 0.0)) * 1000.0)
	else:
		_repair_id = ""
	_sync_spots()


## Interact at a pole: the server decides (duty, range, on foot, someone else on it).
func _press(id: String) -> void:
	if net != null and net.active:
		net.request("power_grid", {"op": "repair", "id": id})


func _prompt_for(_player: Node, id: String) -> String:
	if id == _repair_id:
		var left := ceili(maxf(float(_repair_until_ms - Time.get_ticks_msec()) / 1000.0, 0.0))
		return "Fixing, stay close (%d s)" % left
	return "Fix power line"


## One spot per listed outage while on duty; none otherwise.
func _sync_spots() -> void:
	var want := {}
	var world: Node = null
	if WorldRuntime.current != null and is_instance_valid(WorldRuntime.current):
		world = WorldRuntime.current
	if _duty and world != null and world.is_inside_tree() and net != null and net.active and net.feature_on(FEATURE):
		for row: Dictionary in _rows:
			want[String(row["id"])] = row["at"]
	for id: String in _spots.keys():
		var old: Variant = _spots[id]
		if want.has(id) and is_instance_valid(old) and (old as Node).is_inside_tree():
			continue
		_spots.erase(id)
		if is_instance_valid(old):
			(old as Node).queue_free()
	for id: String in want:
		if _spots.has(id):
			continue
		var spot := _make_spot(id)
		world.add_child(spot)
		spot.global_position = want[id]
		_spots[id] = spot


func _make_spot(id: String) -> FixSpot:
	var spot := FixSpot.new()
	spot.name = SPOT_PREFIX + id.validate_node_name().replace(".", "_")
	spot.id = id
	spot.part = self
	var target := Interactable.new()
	target.name = "Interactable"
	target.display_name = "power line"
	target.verb = "Fix"
	target.max_distance = SPOT_REACH
	target.sound_on_interact = &""
	target.punch_on_interact = false
	target.prompt_provider = _prompt_for.bind(id)
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.height = SPOT_HEIGHT
	cylinder.radius = SPOT_RADIUS
	shape.shape = cylinder
	shape.position = Vector3(0.0, SPOT_HEIGHT * 0.5, 0.0)
	target.add_child(shape)
	spot.add_child(target)
	return spot


# ------------------------------------------------------------------ the list

func _take(value: Variant) -> void:
	_rows.clear()
	if not value is Dictionary:
		return
	var d: Dictionary = value
	_fallen_seconds = float(d.get("fallen_seconds", 30))
	var rows: Variant = d.get("rows")
	if not rows is Array:
		return
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var at_v: Variant = (row as Dictionary).get("at")
		var id := String((row as Dictionary).get("id", ""))
		if id == "" or not at_v is Array or (at_v as Array).size() < 3:
			continue
		var at := Vector3(float((at_v as Array)[0]), float((at_v as Array)[1]), float((at_v as Array)[2]))
		_rows.append({"id": id, "at": at})


func _check() -> void:
	if not is_inside_tree():
		return
	var live := {}
	if net != null and net.active and net.feature_on(FEATURE):
		for row: Dictionary in _rows:
			live[String(row["id"])] = row
	# lamps that left the list stand up
	for id: String in _held.keys():
		if live.has(id):
			continue
		var lamp: Variant = _held[id]
		_held.erase(id)
		_seen_ms.erase(id)
		if lamp != null and is_instance_valid(lamp):
			_release[(lamp as Object).get_instance_id()] = {"lamp": lamp, "since_ms": Time.get_ticks_msec()}
	_stand_released()
	# listed lamps stay down
	var now_ms := Time.get_ticks_msec()
	for id: String in live:
		var lamp: Variant = _held.get(id)
		if lamp == null or not is_instance_valid(lamp) or not (lamp as Node).is_inside_tree():
			lamp = _find_lamp((live[id] as Dictionary)["at"])
			if lamp == null:
				_held.erase(id)
				continue
			_held[id] = lamp
			_release.erase((lamp as Object).get_instance_id())
		if not _hold(lamp as Node3D):
			continue
		if not _seen_ms.has(id):
			_seen_ms[id] = now_ms
		elif now_ms - int(_seen_ms[id]) >= int(_fallen_seconds * 1000.0):
			var body: Variant = (lamp as Node).call(&"fallen_body")
			if body is Node:
				(body as Node).queue_free()
				(lamp as Node).set(&"_fallen", null)
	_sync_spots()


func _stand_released() -> void:
	var now_ms := Time.get_ticks_msec()
	for key: Variant in _release.keys():
		var entry: Dictionary = _release[key]
		var lamp: Variant = entry["lamp"]
		if lamp == null or not is_instance_valid(lamp):
			_release.erase(key)
			continue
		var node := lamp as Node
		if not _internals(node):
			_release.erase(key)
			continue
		node.set(&"reset_seconds", VANILLA_RESET)
		if not bool(node.call(&"is_down")):
			_release.erase(key)
			continue
		if bool(node.call(&"spot_clear")) or now_ms - int(entry["since_ms"]) >= STAND_FORCE_MS:
			node.call(&"stand_up")
			_release.erase(key)


# ------------------------------------------------------------------ lamps

func _is_lamp(node: Variant) -> bool:
	return is_instance_valid(node) and node is StaticBody3D and (node as Node).has_method(&"stand_up") \
		and (node as Node).get(&"_pole") is Node3D


func _internals(lamp: Node) -> bool:
	if _internals_ok >= 0:
		return _internals_ok == 1
	var ok := true
	for prop: String in ["reset_seconds", "phase", "_shape", "_pole", "_light", "_timer", "_fallen"]:
		if not (prop in lamp):
			ok = false
	for method: String in ["stand_up", "spot_clear", "is_down", "fallen_body"]:
		if not lamp.has_method(method):
			ok = false
	_internals_ok = 1 if ok else 0
	if not ok:
		hood.log_error("power lines: the game's street lamps changed, broken lights follow the game (60 s)", "hood_rp")
	return ok


func _find_lamp(at: Vector3) -> Node3D:
	var cells: Variant = (Knockable as Script).get(&"_cells")
	if cells is Dictionary and not (cells as Dictionary).is_empty():
		var cx := floori(at.x / CELL)
		var cz := floori(at.z / CELL)
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var list: Variant = (cells as Dictionary).get(Vector2i(cx + dx, cz + dz))
				if not list is Array:
					continue
				for piece: Variant in list:
					if _is_lamp(piece) and _flat_dist((piece as Node3D).global_position, at) <= MATCH_METRES:
						return piece as Node3D
	for wires: Node in get_tree().get_nodes_in_group(&"pole_wires"):
		var poles: Variant = wires.get(&"poles")
		if not poles is Array:
			continue
		for pole: Variant in poles:
			if _is_lamp(pole) and _flat_dist((pole as Node3D).global_position, at) <= MATCH_METRES:
				return pole as Node3D
	return null


## Down and quiet. False when the lamp's members are not what this was written for.
func _hold(lamp: Node3D) -> bool:
	if not _internals(lamp):
		return false
	lamp.set(&"reset_seconds", HOLD_SECONDS)
	var phase := int(lamp.get(&"phase"))
	if phase == PHASE_STANDING:
		var shape: Variant = lamp.get(&"_shape")
		if shape is CollisionShape3D:
			(shape as CollisionShape3D).set_deferred(&"disabled", true)
		var pole: Variant = lamp.get(&"_pole")
		if pole is Node3D:
			(pole as Node3D).visible = false
		var light: Variant = lamp.get(&"_light")
		if light is Node3D:
			(light as Node3D).visible = false
		_wires(lamp, true)
		lamp.set(&"phase", PHASE_DOWN)
		phase = PHASE_DOWN
	if phase == PHASE_DOWN:
		var timer: Variant = lamp.get(&"_timer")
		if timer is Timer:
			(timer as Timer).stop()
	return true


func _wires(lamp: Node, down: bool) -> void:
	for node: Node in get_tree().get_nodes_in_group(&"pole_wires"):
		if not node.has_method(&"index_of"):
			continue
		var index := int(node.call(&"index_of", lamp))
		if index >= 0:
			node.call(&"drop_pole" if down else &"restore_pole", index)


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
