extends Node
## Car pins on the game's map and compass on an RP server (J97, docs/vehicles.md "Stolen cars"). MIT, by Rekington.
##
## The game pins every bought car for everybody, with the buyer's name ("Crew car"). Here a player sees only the cars
## they bought, and each stands at its last known place, not where the car is: the server says it in `car_places`
## {cars: {node: {at, name, live, keep}}} (hood_rp_server modules/car_theft.gd). `live`: a key holder drives it, the pin
## follows the car. `keep`: pinned even when the car is wrecked or gone, so a theft isn't given away.
##
## With the server's `car_gadgets` on: `off` = no pin, and a car with a tracker stands where it is now, for its owner and
## who holds a spare key (set_tracks, from parts/car_gadgets.gd).
##
## patches/car_pins.gd hands CompassCatalog.owned_car_marks (ui/compass_catalog.gd) to marks(): the map, its moving pins
## (MapWindow.refresh_car_pins), the compass and place marks all read that one list, the only place the game shows a
## buyer's name. Without RP the game's own list is used.

const META := &"hood_rp_car_pins"

var hood
var net: Node
var _places := {}   # node name -> {at: Vector3 (INF: follow the car), keep, name}
var _tracks := {}   # node name -> {at: Vector3, area, name, mine}: a tracker's live place
var _compass := 200.0   # metres: a tracked car is on the compass from here
var _stands := {}   # node name -> Node3D standing in for a car that is gone: the map needs a node per pin


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	net.on("car_places", _on_places)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			set_places({})
			set_tracks({}, _compass))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


## Do our rules hold (on an RP server)?
func rules() -> bool:
	return net != null and bool(net.active)


func _on_places(data: Variant) -> void:
	if data is Dictionary and (data as Dictionary).get("cars") is Dictionary:
		set_places((data as Dictionary)["cars"])


func set_places(cars: Dictionary) -> void:
	_places = {}
	for key: Variant in cars:
		var row: Variant = cars[key]
		if not row is Dictionary:
			continue
		var at: Variant = (row as Dictionary).get("at")
		var held := Vector3.INF
		if at is Array and (at as Array).size() == 3:
			held = Vector3(float(at[0]), float(at[1]), float(at[2]))
		_places[String(key)] = {"at": held, "keep": bool((row as Dictionary).get("keep", false)),
			"name": String((row as Dictionary).get("name", "Car")), "off": bool((row as Dictionary).get("off", false))}
	_drop_stands()


func set_tracks(cars: Dictionary, compass: float) -> void:
	_tracks = cars
	_compass = compass
	_drop_stands()


func _drop_stands() -> void:
	for key: String in _stands.keys():
		if not _tracks.has(key) and (not _places.has(key) or not bool(_places[key]["keep"])):
			(_stands[key] as Node).queue_free()
			_stands.erase(key)


## Did the local player buy this car? A car nobody is named for is nobody's here.
static func is_mine(car: Vehicle) -> bool:
	return car.bought_by_local() and not car.net_buyer.is_empty()


## In place of CompassCatalog.owned_car_marks: the same marks, own cars only, at their last known place.
func marks(tree: SceneTree, from: Vector3 = Vector3.INF, reach: float = INF) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if tree == null:
		return out
	var me := UIManager.local_player as Player if UIManager != null else null
	var riding: Node = me.occupied_vehicle() if me != null and me.is_in_vehicle() else null
	var seen := {}
	for node: Node in tree.get_nodes_in_group(Vehicle.GROUP):
		var car := node as Vehicle
		if car == null or not CompassCatalog.shows_car_pin(car) or not is_mine(car):
			continue
		var key := String(car.name)
		if _tracks.has(key):
			continue   # below
		seen[key] = true
		if car == riding or _places.has(key) and bool(_places[key]["off"]):
			continue
		var at: Vector3 = car.global_position
		if _places.has(key) and _places[key]["at"] != Vector3.INF:
			at = _places[key]["at"]
		if _beyond(at, from, reach):
			continue
		var mark := CompassCatalog.car_mark(car)
		mark["world"] = at
		out.append(mark)
	for key: String in _tracks:
		if riding == null or String(riding.name) != key:
			out.append(_tracked(key, _tracks[key]))   # whatever the reach: the compass fades it at `far`
	for key: String in _places:
		var row: Dictionary = _places[key]
		if seen.has(key) or _tracks.has(key) or not bool(row["keep"]) or row["at"] == Vector3.INF or _beyond(row["at"], from, reach):
			continue
		out.append(_mark(key, String(row["name"]), row["at"], "Your car", true, CompassCatalog.CAR_FAR))
	return out


## The pin of a car with a tracker: where the server says it is. Also one too far away to exist on this client.
func _tracked(key: String, row: Dictionary) -> Dictionary:
	var mine := bool(row["mine"])
	return _mark(key, String(row["name"]), row["at"], "Your car" if mine else "You have a key", mine, _compass)


func _mark(key: String, title: String, at: Vector3, body: String, mine: bool, far: float) -> Dictionary:
	return {"id": StringName(key), "kind": CompassCatalog.OWNED_CAR,
		"color": CompassCatalog.CAR_COLOR if mine else CompassCatalog.CREW_CAR_COLOR, "glyph": &"car", "icon": null,
		"world": at, "node": _stand(key, at), "title": Loc.text(title), "body": Loc.text(body), "mine": mine,
		"near": CompassCatalog.POI_NEAR, "far": far}


func _stand(key: String, at: Vector3) -> Node3D:
	if not _stands.has(key):
		var node := Node3D.new()
		add_child(node)
		_stands[key] = node
	(_stands[key] as Node3D).global_position = at
	return _stands[key]


static func _beyond(at: Vector3, from: Vector3, reach: float) -> bool:
	return from.is_finite() and from.distance_squared_to(at) > reach * reach
