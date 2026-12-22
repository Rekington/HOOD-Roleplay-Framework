extends Node
## Remote locks and trackers on this client (server: hood_rp_server modules/car_gadgets.gd, the rules). MIT License,
## Copyright (c) 2026 Rekington. Docs: docs/car_tunes.md "Remote locks and trackers". It only shows and asks.
##
## - Two rows, REMOTE LOCKS and TRACKER, on the game's own Car Pimp catalogue, as parts/car_tunes.gd puts Brakes and
##   Tyres there: before any world loads, off again in your own game and where the feature is off.
## - Quick menu (hold Z): LOCK CAR or UNLOCK CAR while a car you hold a key to, with remote locks on it, is near enough.
## - `car_tracks` {cars: {node: {at, area, name, mine}}}: where the cars with a tracker are now. parts/car_pins.gd pins
##   them; show_on_map opens the map there. The game's own map marker is never used for it: everybody would see that.
## - Rows for the Vehicles app (views/vehicles.gd, views/plates.gd ask): car_rows, door_tip, live_area, news_rows.
## Engine meta `hood_rp_car_gadgets` is this node.
##
## Game pieces used: CarModCatalog (_cache, MODELS, categories_for, decode, chosen), Vehicle (GROUP, net_mods),
## UIManager.open_character_sheet, WorldMapRig (current, is_active, pan_world, _target), Player.aim_direction.

const META := &"hood_rp_car_gadgets"
const FEATURE := "car_gadgets"
const NEEDS := ["car_tunes", "car_garage", "car_keys"]
const SHARED := "car_gadgets"
const PERFORMANCE := "performance"
const REMOTE := "remote"
const TRACKER := "tracker"
const TIER := "fitted"
const LOOK_EVERY := 0.5
const CONE := 25.0          # degrees off the middle of the view: the car you look at comes before a nearer one
const GOOD := Color(0.36, 0.86, 0.46)
const BAD := Color(0.86, 0.33, 0.30)
const YELLOW := Color(0.98, 0.80, 0.16)
## Keep the prices the same as hood_rp_server/modules/car_gadgets.gd CONFIG; what is sold is the server's price.
const SLOTS := [
	{"id": REMOTE, "label": "REMOTE LOCKS", "stat": REMOTE, "tiers": [
		{"id": TIER, "label": "FITTED", "price": 1500, "mult": 1.0}]},
	{"id": TRACKER, "label": "TRACKER", "stat": TRACKER, "tiers": [
		{"id": TIER, "label": "FITTED", "price": 2500, "mult": 1.0}]},
]
## The cars of the game without body parts of their own in CarModCatalog.MODELS.
const PLAIN_MODELS := [
	"res://assets/Vehicles/Hatchback/Hatchback.blend",
	"res://assets/Vehicles/USPSVan/USPSVan.blend",
	"res://assets/Vehicles/PoliceSedan/PoliceSedan.blend",
]

var hood
var net: Node
var _Row: GDScript
var _left := 0.0
var _tracks := {}           # node name -> {at: Vector3, area, name, mine}
var _near := {}             # {node, name, locked}: the car the Quick menu locks or unlocks


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("views/phone_row.gd"))
	Engine.set_meta(META, self)
	for key: Variant in CarModCatalog.MODELS.keys() + PLAIN_MODELS:
		_list(String(key), true)
	net.on("car_tracks", _on_tracks)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			set_tracks({}))
	_add_slices.call_deferred()   # views/interact.gd loads after the parts


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	if net == null or not net.active or not net.feature_on(FEATURE):
		return false
	for feature: String in NEEDS:
		if not net.feature_on(feature):
			return false
	return true


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = LOOK_EVERY
	_near = {}
	if not is_inside_tree() or WorldRuntime.current == null:
		return
	var mine: bool = not Net.is_online() or Net.is_server()   # your own game: no server of ours decides there
	var want: bool = not mine and not (net.active and not is_on())
	for key: Variant in CarModCatalog._cache.keys():
		_list(String(key), want)
	if not mine and is_on():
		_near = _find_near()


# ------------------------------------------------------------------ the catalogue

## Our rows at the end of a model's PERFORMANCE list, once each, or off it.
func _list(key: String, on: bool) -> void:
	for category: Dictionary in CarModCatalog.categories_for(key):
		if String(category["id"]) != PERFORMANCE:
			continue
		var rows: Array = category["slots"]
		var ids: Array = rows.map(func(row: Dictionary) -> String: return String(row["id"]))
		if on and ids.slice(-2) == [REMOTE, TRACKER]:
			continue
		var ours := {}
		for i: int in range(rows.size() - 1, -1, -1):
			if [REMOTE, TRACKER].has(ids[i]):
				ours[ids[i]] = rows[i]   # with the price the server set on it
				rows.remove_at(i)
		if not on:
			continue
		for slot: Dictionary in SLOTS:
			if ours.has(slot["id"]):
				rows.append(ours[slot["id"]])
				continue
			var options: Array = [{"id": CarModCatalog.DEFAULT, "label": CarModCatalog.DEFAULT_LABEL, "price": 0}]
			options.append_array(slot["tiers"])
			rows.append({"id": slot["id"], "label": slot["label"], "options": options, "stat": slot["stat"]})


# ------------------------------------------------------------------ remote locks

func _numbers() -> Dictionary:
	var value: Variant = net.shared(SHARED, {}) if net != null else {}
	return value if value is Dictionary else {}


static func has_gadget(mods: String, slot: String) -> bool:
	return mods.contains(slot) and CarModCatalog.chosen(CarModCatalog.decode(mods), slot) == TIER


func _car(node_name: String) -> Node3D:
	var world: Node = WorldRuntime.current
	var root: Variant = world.get(&"props_root") if world != null else null
	if not root is Node or node_name == "" or node_name.validate_node_name() != node_name:
		return null
	var car: Node = (root as Node).get_node_or_null(NodePath(node_name))
	return car as Node3D if car != null and car.is_in_group(Vehicle.GROUP) and not car.is_queued_for_deletion() else null


func has_remote(node_name: String) -> bool:
	var car := _car(node_name)
	return car != null and has_gadget(String(car.get(&"net_mods")), REMOTE)


## The car the Quick menu offers: one we hold a key to, with remote locks, within reach. The one looked at first, else
## the nearest. {} for none.
func _find_near() -> Dictionary:
	var plates: Variant = Engine.get_meta(&"hood_rp_plates") if Engine.has_meta(&"hood_rp_plates") else null
	var me: Variant = hood.player()
	var table: Variant = net.shared("plates", {})
	if not plates is Object or not is_instance_valid(plates) or not me is Node3D or not table is Dictionary:
		return {}
	var from: Vector3 = (me as Node3D).global_position
	var dir: Vector3 = (me as Node).call(&"aim_direction") if (me as Node).has_method(&"aim_direction") else Vector3.ZERO
	var reach := float(_numbers().get("remote", 0.0))
	var best := {}
	var best_score := INF
	for key: Variant in table:
		var node_name := String(key)
		if not bool((plates as Object).call(&"holds_key", node_name)) or not has_remote(node_name):
			continue
		var car := _car(node_name)
		var away := from.distance_to(car.global_position)
		if away > reach or car.has_meta(&"net_parked"):
			continue
		var looked: bool = away > 0.1 and dir != Vector3.ZERO \
			and rad_to_deg(dir.angle_to(car.global_position - from)) <= CONE
		var score := away if looked else away + 1000.0
		if score < best_score:
			best_score = score
			best = {"node": node_name, "name": String(car.get(&"display_name")),
				"locked": bool((table[key] as Dictionary).get("l", false))}
	return best


func _add_slices() -> void:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if not menu is Object or not is_instance_valid(menu) or not (menu as Object).has_method(&"add_slice"):
		return
	for locks: bool in [true, false]:
		(menu as Object).call(&"add_slice", "car_lock" if locks else "car_unlock", {
			"label": "LOCK CAR" if locks else "UNLOCK CAR", "key": "", "order": 16, "feature": FEATURE,
			"show": func() -> bool: return not _near.is_empty() and bool(_near["locked"]) != locks,
			"sub": func() -> String: return String(_near.get("name", "")), "run": _turn.bind(locks)})


## The same request as L at the door: the server looks at the key, the reach and the remote locks.
func _turn(locked: bool) -> void:
	if not _near.is_empty():
		net.request("car_keys", {"op": "lock", "node": String(_near["node"]), "locked": locked})


# ------------------------------------------------------------------ the tracker

func _on_tracks(data: Variant) -> void:
	if data is Dictionary and (data as Dictionary).get("cars") is Dictionary:
		set_tracks((data as Dictionary)["cars"])


func set_tracks(cars: Dictionary) -> void:
	_tracks = {}
	for key: Variant in cars:
		var row: Variant = cars[key]
		var at: Variant = (row as Dictionary).get("at") if row is Dictionary else null
		if at is Array and (at as Array).size() == 3:
			_tracks[String(key)] = {"at": Vector3(float(at[0]), float(at[1]), float(at[2])),
				"area": String(row.get("area", "")), "name": String(row.get("name", "Car")), "mine": bool(row.get("mine", false))}
	var pins: Variant = Engine.get_meta(&"hood_rp_car_pins") if Engine.has_meta(&"hood_rp_car_pins") else null
	if pins is Object and is_instance_valid(pins):
		(pins as Object).call(&"set_tracks", _tracks, float(_numbers().get("compass", 200.0)))


## The area a tracked car is in now, "" for one without a signal.
func live_area(node_name: String) -> String:
	return String((_tracks[node_name] as Dictionary)["area"]) if _tracks.has(node_name) else ""


## The map, opened as the phone's own Map icon does, with the car in the middle.
func show_on_map(node_name: String) -> void:
	if not _tracks.has(node_name):
		hood.ui.toast(hood.t("Signal lost"), 2)
		return
	UIManager.open_character_sheet(&"map")
	await get_tree().process_frame
	var rig := WorldMapRig.current
	if rig == null or not rig.is_active() or not _tracks.has(node_name):
		return
	var at: Vector3 = _tracks[node_name]["at"]
	var middle: Variant = rig.get(&"_target")
	if middle is Vector3:
		rig.pan_world(Vector2(at.x - (middle as Vector3).x, at.z - (middle as Vector3).z), true)


# ------------------------------------------------------------------ rows for the Vehicles app

## A car's tracker: SHOW ON MAP while there is a signal, else what is the matter. Nothing on a car without one.
func car_rows(car: Dictionary) -> Array:
	var facts: Dictionary = car.get("gadgets", {}) if car.get("gadgets") is Dictionary else {}
	var node_name := String(car.get("node", ""))
	if not is_on():
		return []
	if bool(facts.get("tracker", false)):
		if _tracks.has(node_name):
			var area := live_area(node_name)
			return [_Row.row(hood.t("Tracker"), hood.t("Show on map"), GOOD, show_on_map.bind(node_name),
				hood.t("Live in %s") % area if area != "" else hood.t("Live"))]
		return [_Row.row(hood.t("Tracker"), hood.t("Fitted"), PhoneWindow.DIM, Callable(),
			hood.t("Live on the map while it is out"))]
	if bool(facts.get("lost", false)):
		return [_Row.row(hood.t("Tracker"), hood.t("Signal lost"), BAD, Callable(), hood.t("Car Pimp fits a new one"))]
	return []


## The line under a car's doors, "" where nothing of ours changes it.
func door_tip(node_name: String, locked: bool, key_text: String) -> String:
	if not is_on():
		return ""
	if has_remote(node_name):
		return (hood.t("Tap to unlock, up to %d m away") if locked else hood.t("Tap to lock, up to %d m away")) \
			% roundi(float(_numbers().get("remote", 25.0)))
	return hood.t("At its door, %s. Remote locks reach further") % key_text


## What changed, for who has not read it yet (the screen behind the row NEW AT CAR PIMP).
func news_rows() -> Array:
	return [_Row.head(hood.t("Remote locks")),
		_Row.para(hood.t("Lock a car at its door with your key. From up to %d m away it takes remote locks.") \
			% roundi(float(_numbers().get("remote", 25.0)))),
		_Row.head(hood.t("Tracker")),
		_Row.para(hood.t("The map shows where you left your car. With a tracker it shows where it is, stolen or not.")),
		_Row.head(hood.t("Where to get them")),
		_Row.para(hood.t("Car Pimp, PERFORMANCE. A mechanic fits them for less."))]


## The player has read it: the server does not show it again.
func read_news() -> void:
	net.request("car_gadgets", {"op": "seen"})
