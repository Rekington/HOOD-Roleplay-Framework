extends Node
## Rack Rigs on this client (features `rack_rigs` and `rack_share`; server modules/rigs.gd; docs/rack_rigs.md). MIT License, Copyright (c) 2026
## Rekington.
##
## The open board, its sockets, the bar and the keys are parts/pc_open.gd's; this part says how large a rig's board is, where each socket is on
## it, and what its last socket, Finish, says. Also: the frames as items and the names of finished rigs (rig_rules.gd, equal on both sides), the
## line under a rig that lies there, and why a machine on a rack earns less (patches/rigs_status.gd). Nothing is decided here, and on a server
## that isn't ours nothing changes.

const META := &"hood_rp_rigs"
const FEATURE := "rack_rigs"
const SHARES := "rig_shares"
const FINISH := "finish"
const REACH := 3.0
const AIM := 0.6                # radians off the crosshair, for O
## One board's panel, as large as a computer's, and where they stand: metres from the middle of the plate.
const PANEL := Vector2(0.44, 0.38)
const STRIP := 0.08             # under the panels: the link cables and Finish
const PANELS := {"small": [Vector2(0, 0.04)], "medium": [Vector2(-0.24, 0.04), Vector2(0.24, 0.04)],
	"large": [Vector2(-0.24, 0.25), Vector2(0.24, 0.25), Vector2(-0.24, -0.17), Vector2(0.24, -0.17)]}
const PLATES := {"small": Vector2(0.46, 0.48), "medium": Vector2(0.96, 0.48), "large": Vector2(0.96, 0.9)}
const PRINT_SPOT := [Vector2(0.13, -0.095), Vector2(0.12, 0.11)]
const LINK_SIZE := Vector2(0.1, 0.04)
const FINISH_SIZE := Vector2(0.16, 0.05)
const ABOVE := 0.4              # metres between the middle of the rig and the foot of its plate

var net: Node
var Rules: RefCounted
var _was_names := {}


func setup(hood, net_in: Node) -> void:
	net = net_in
	Rules = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("rig_rules.gd")).new()
	Rules.register(hood, "hood_rp")
	Engine.set_meta(META, self)
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features":
			_names())
	net.active_changed.connect(func(_on: bool) -> void: _names())
	_names.call_deferred()


func _exit_tree() -> void:
	Rules.set_names(false, _was_names)
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _names() -> void:
	Rules.set_names(is_on(), _was_names)


func is_on() -> bool:
	return net != null and net.active and net.feature_on(FEATURE) and net.feature_on("pc_open_case") and net.feature_on("pc_part_items")


func _bench() -> Object:
	var bench: Variant = Engine.get_meta(&"hood_rp_pc_open") if Engine.has_meta(&"hood_rp_pc_open") else null
	return bench as Object if bench is Object and is_instance_valid(bench) else null


# ------------------------------------------------------------------ the board of a rig (parts/pc_open.gd)

## {socket: [middle, size]} for every socket of a rig of this size, and Finish. `one`: where a computer has them on its one board.
func spots(size: String, one: Dictionary) -> Dictionary:
	var out := {}
	var whole: Vector2 = PLATES[size]
	for place: String in Rules.Catalog.sockets(Rules.shape(size)):
		var kind := String(Rules.Catalog.takes(place))
		if kind == "link":
			out[place] = [Vector2(-whole.x / 2.0 + 0.08 + int(place.get_slice(".", 1)) * 0.13, -whole.y / 2.0 + STRIP / 2.0), LINK_SIZE]
			continue
		var by_board := place.begins_with("b")   # b2.cpu.0, but fan.2 and print.2
		var at: Vector2 = PANELS[size][int(place.get_slice(".", 0).trim_prefix("b")) if by_board else int(place.get_slice(".", 1))]
		var spot: Array = PRINT_SPOT if kind == "print" else one["b0." + place.get_slice(".", 1) + ("." + place.get_slice(".", 2) if kind != "board" else "") if by_board else "fan.0"]
		out[place] = [at + (spot[0] as Vector2), spot[1]]
	out[FINISH] = [Vector2(whole.x / 2.0 - 0.09, -whole.y / 2.0 + STRIP / 2.0), FINISH_SIZE]
	return out


func plate(size: String) -> Vector2:
	return PLATES[size]


func panels(size: String) -> Array:
	return PANELS[size]


## Where the plate stands: over the rig, its front to whoever looks from `eye`.
func stand(node: Node3D, size: String, eye: Vector3) -> Transform3D:
	var at: Vector3 = node.global_position + Vector3.UP * (ABOVE + PLATES[size].y / 2.0)
	var to := eye - at
	return Transform3D(Basis(Vector3.UP, atan2(to.x, to.z)), at)


## The coins a miner can be finished for, [] for a printer.
func coins(h: Dictionary) -> Array:
	var info: Variant = net.shared("crypto_miners", {}) if net != null and net.active else {}
	var all: Variant = (info as Dictionary).get("coins", {}) if info is Dictionary else {}
	return (all as Dictionary).keys() if String(Rules.kind_of(h)) == "miner" and all is Dictionary else []


func finish_line(h: Dictionary, coin: String, key: String) -> String:
	var why := String(Rules.why_unfinished(h))
	if why != "":
		return why
	if String(Rules.kind_of(h)) == "printer":
		return "Finish it: prints money"
	var info: Variant = net.shared("crypto_miners", {}) if net != null and net.active else {}
	var named: Variant = ((info as Dictionary).get("coins", {}) as Dictionary).get(coin, {}) if info is Dictionary and (info as Dictionary).get("coins") is Dictionary else {}
	if coin == "" or not named is Dictionary:
		return "Mining is off here"
	return "Finish it: mines %s   %s: another" % [String((named as Dictionary).get("name", coin)), key]


## The rig in front of us on the ground, null for none. `open`: the paths whose case is open; those are looked at higher up, at their plate.
func ahead(me: Player, open: Dictionary) -> Node3D:
	if not is_on() or me == null:
		return null
	var eye: Transform3D = me.camera.global_transform
	var best: Node3D = null
	var least := AIM
	for node: Node in get_tree().get_nodes_in_group(&"pickup"):
		var rig := node as ItemPickup
		if rig == null or not Rules.is_rig(rig.item_id) or rig.net_carried_by != 0 or me.global_position.distance_to(rig.global_position) > REACH:
			continue
		var at := rig.global_position + (Vector3.UP * (ABOVE + 0.3) if open.has(String(rig.get_path())) else Vector3.ZERO)
		var off := (-eye.basis.z).angle_to(at - eye.origin)
		if off < least:
			least = off
			best = rig
	return best


## Under a rig that lies there (parts/item_facts.gd): what O does with the tools in the hand, or that it takes tools.
func hint(pickup: Node) -> String:
	if not is_on() or not pickup is ItemPickup or not Rules.is_rig((pickup as ItemPickup).item_id) or _bench() == null:
		return ""
	var does := String(_bench().call(&"prompt_part", pickup))
	return does if does != "" else ("Precision Computing Tools open it" if Rules.is_frame((pickup as ItemPickup).item_id) else "")


# ------------------------------------------------------------------ a machine on a rack (patches/rigs_status.gd)

## The status line of a money printer that earns less than it could, "" for the game's own. A miner's is parts/miners.gd status_of.
func status_of(printer: Node) -> String:
	var item := StringName(String(printer.get(&"item_id")))
	if String(Rules.kind_of_item(item)) != "printer" or float(printer.call(&"pocket")) >= float(MoneyPrinterCatalog.daily_cap(item)):
		return ""
	return why_less(printer)


## Why a running machine on a rack earns less, "" when it earns in full.
func why_less(printer: Node) -> String:
	if net == null or not net.active or not net.feature_on("rack_share") or not bool(printer.call(&"is_running")):
		return ""
	var rack: Variant = printer.get(&"rack")
	if not is_instance_valid(rack) or not rack is Node or not (rack as Node).is_inside_tree():
		return ""
	var table: Variant = net.shared(SHARES, {})
	var shelves: Variant = (table as Dictionary).get(String((rack as Node).get_path()), {}) if table is Dictionary else {}
	var row: Variant = (shelves as Dictionary).get(str(int(printer.get(&"slot_index")))) if shelves is Dictionary else null
	if not row is Array or (row as Array).size() < 2:
		return ""
	return String(Rules.share_line(float(row[0]), int(row[1])))
