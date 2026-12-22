extends Node
## Car tunes on this client: stock cars are slower, Brakes and Tyres at Car Pimp do something. MIT License, Copyright
## (c) 2026 Rekington. Server: hood_rp_server modules/car_tunes.gd (the rules and why). Docs: docs/car_tunes.md.
##
## The driver's own game simulates the car, so this is where a tune is really felt. The server says how big the cut is
## (shared `car_tunes`), which cars have a timed tune (shared `car_tunes_timed`) and, through the game's own
## `net_mods`, what is fitted; nothing is asked or decided here.
##
## - The car's multipliers and fields are written from scratch each time, from the figures it had when first seen (meta
##   BASE), so nothing adds up.
## - Our two rows sit on the game's own catalogue, which Car Pimp's window and the car's save row both read. They are put
##   there before any world loads (a car arriving without them in the catalogue would drop its Brakes and Tyres on this
##   side) and taken off in your own game or where the feature is off.
## - The car dealer's top speed (CarDealerCatalog.stats, which the game keeps per car) shows what the car does now.
##
## Engine meta `hood_rp_car_tunes` is this node.
##
## Game pieces used: as the server module, and CarDealerCatalog (ids, row, stats).

const META := &"hood_rp_car_tunes"
const FEATURE := "car_tunes"
const SHARED := "car_tunes"
const SHARED_TIMED := "car_tunes_timed"
const GROUP := &"vehicle"
const MAX_CUT := 0.5
const SWEEP := 0.25                      # seconds between two looks at the cars
const BASE := &"hood_rp_tune_base"       # meta on a car: its own figures as first seen
const BOUND := &"hood_rp_tune_bound"     # meta on a car's CarMods: we listen to it
const PERFORMANCE := "performance"
const STOCK_KMH := "hood_rp_stock_kmh"   # our key in a CarDealerCatalog.stats row

## Keep the same as hood_rp_server/modules/car_tunes.gd (tester check cartune_rows compares them).
const SLOTS := [
	{"id": "brakes", "label": "BRAKES", "stat": "brakes", "tiers": [
		{"id": "street", "label": "STREET", "price": 1200, "mult": 1.2},
		{"id": "sport", "label": "SPORT", "price": 3000, "mult": 1.4},
		{"id": "race", "label": "RACE", "price": 6000, "mult": 1.6},
	]},
	{"id": "tyres", "label": "TYRES", "stat": "tyres", "tiers": [
		{"id": "street", "label": "STREET", "price": 1000, "mult": 1.15},
		{"id": "sport", "label": "SPORT", "price": 2500, "mult": 1.3},
		{"id": "race", "label": "RACE", "price": 5000, "mult": 1.5},
	]},
]
## The car fields each of our stats scales, always from the car's base value.
const FIELDS := {
	"brakes": [&"brake_force"],
	"tyres": [&"wheel_grip", &"drift_handbrake_grip", &"drift_slow_grip", &"drift_hold_grip", &"drift_power_grip"],
}
## The cars of the game without body parts of their own in CarModCatalog.MODELS.
const PLAIN_MODELS := [
	"res://assets/Vehicles/Hatchback/Hatchback.blend",
	"res://assets/Vehicles/USPSVan/USPSVan.blend",
	"res://assets/Vehicles/PoliceSedan/PoliceSedan.blend",
]

var hood
var net: Node
var _selections := {}    # net_mods text -> decoded selection
var _left := 0.0
var _listed := true      # our rows are on the catalogue
var _dealer_next := 0    # the dealer row to look at next


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	_list(true)


func _on() -> bool:
	return net != null and net.feature_on(FEATURE)


func _table(key: String) -> Dictionary:
	var value: Variant = net.shared(key, {}) if net != null else {}
	return value if value is Dictionary else {}


# ------------------------------------------------------------------ the catalogue (same as the server's module)

## Our rows on every model the game has, or off again.
func _list(on: bool) -> void:
	_listed = on
	for key: Variant in CarModCatalog.MODELS.keys() + PLAIN_MODELS:
		if on:
			extend_catalogue(String(key))
		else:
			_trim_catalogue(String(key))


func _trim_catalogue(key: String) -> void:
	for category: Dictionary in CarModCatalog.categories_for(key):
		if String(category["id"]) != PERFORMANCE:
			continue
		var rows: Array = category["slots"]
		for i: int in range(rows.size() - 1, -1, -1):
			for slot: Dictionary in SLOTS:
				if String((rows[i] as Dictionary)["id"]) == String(slot["id"]):
					rows.remove_at(i)
					break


## Puts our rows on a model's PERFORMANCE list, once.
func extend_catalogue(key: String) -> void:
	for category: Dictionary in CarModCatalog.categories_for(key):
		if String(category["id"]) != PERFORMANCE:
			continue
		var rows: Array = category["slots"]
		for slot: Dictionary in SLOTS:
			var there := false
			for row: Dictionary in rows:
				there = there or String(row["id"]) == String(slot["id"])
			if there:
				continue
			var options: Array = [{"id": CarModCatalog.DEFAULT, "label": CarModCatalog.DEFAULT_LABEL, "price": 0}]
			options.append_array(slot["tiers"])
			rows.append({"id": slot["id"], "label": slot["label"], "options": options, "stat": slot["stat"]})


# ------------------------------------------------------------------ the cars (same as the server's module)

func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = SWEEP
	if not is_inside_tree() or WorldRuntime.current == null:
		return
	var mine: bool = not Net.is_online() or Net.is_server()   # your own game: no server of ours decides there
	var want: bool = not mine and not (net.active and not _on())
	if want != _listed:
		_list(want)
	if mine:
		return
	_look_at_dealer()
	for car: Node in get_tree().get_nodes_in_group(GROUP):
		_look_at(car)


func _is_car(car: Variant) -> bool:
	if not is_instance_valid(car) or not car is Node3D:
		return false
	var body: Node3D = car
	return body.is_inside_tree() and body.is_in_group(GROUP) and body.has_method(&"mods") and body.call(&"mods") != null


func _look_at(car: Variant) -> void:
	if not _is_car(car):
		return
	var body: Node3D = car
	var mods: Node = body.call(&"mods")
	if not mods.has_meta(BOUND) and mods.has_signal(&"look_changed"):
		mods.set_meta(BOUND, true)
		mods.connect(&"look_changed", _apply.bind(body))   # the game has just written its own multipliers
		if _listed:
			extend_catalogue(CarModCatalog.model_key(body))   # a modded car's model
	_apply(body)


## Writes a car's figures from scratch: the game's multipliers as tier x (1 - cut), our fields as base x tier.
func _apply(car: Variant) -> void:
	if not _is_car(car):
		return
	var body: Node3D = car
	var on := _on()
	var fitted := _selection(String(body.get(&"net_mods")))
	var timed := int(_table(SHARED_TIMED).get(String(body.get_path()), 0)) if on else 0
	var keep := 1.0 - cut_of(body) if on else 1.0
	_put(body, &"mod_top_speed", _mult(fitted, "speed", timed) * keep)
	_put(body, &"mod_accel", _mult(fitted, "accel", timed) * keep)
	_put(body, &"mod_steer", _mult(fitted, "steer", timed))
	var base := _base_of(body)
	var grip_changed := false
	for stat: String in FIELDS:
		var mult := _mult(fitted, stat, timed) if on else 1.0
		for field: StringName in FIELDS[stat]:
			if base.has(field) and _put(body, field, float(base[field]) * mult):
				grip_changed = grip_changed or field == &"wheel_grip"
	if grip_changed:
		_regrip(body)


## The share this car loses now: none for NPC traffic.
func cut_of(car: Node) -> float:
	if int(car.get(&"net_driver")) == 0 and car.has_method(&"is_ambient_traffic") and bool(car.call(&"is_ambient_traffic")):
		return 0.0
	return cut_for(car.scene_file_path)


## The share a car of this scene loses, as the server shared it.
func cut_for(scene: String) -> float:
	var t := _table(SHARED)
	var own: Variant = t.get("cars", {})
	var cut: Variant = (own as Dictionary).get(scene.get_file().get_basename()) if own is Dictionary else null
	if cut == null:
		cut = t.get("cut", 0.0)
	return clampf(float(cut), 0.0, MAX_CUT)


## The car's own figures, read once and kept on the car.
func _base_of(car: Node) -> Dictionary:
	if car.has_meta(BASE):
		return car.get_meta(BASE)
	var base := {}
	for stat: String in FIELDS:
		for field: StringName in FIELDS[stat]:
			var value: Variant = car.get(field)
			if value is float or value is int:
				base[field] = float(value)
	car.set_meta(BASE, base)
	return base


## The multiplier of one stat: what is bought, or the timed tune's tier when that is more.
func _mult(fitted: Dictionary, stat: String, timed: int) -> float:
	var best := 1.0
	var rows: Array = []
	rows.append_array(CarModCatalog.PERF)
	rows.append_array(SLOTS)
	for row: Dictionary in rows:
		if String(row["stat"]) != stat:
			continue
		var tiers: Array = row["tiers"]
		var want := CarModCatalog.chosen(fitted, String(row["id"]))
		for i: int in tiers.size():
			var tier: Dictionary = tiers[i]
			if String(tier["id"]) == want or i == timed - 1:
				best = maxf(best, float(tier["mult"]))
	return best


func _selection(text: String) -> Dictionary:
	if not _selections.has(text):
		if _selections.size() > 300:
			_selections.clear()
		_selections[text] = CarModCatalog.decode(text)
	return _selections[text]


func _put(car: Node, field: StringName, value: float) -> bool:
	var now: Variant = car.get(field)
	if not (now is float or now is int) or absf(float(now) - value) < 0.0001:
		return false
	car.set(field, value)
	return true


## The wheels got their grip when the car was built: hand them the new one (the rear axle keeps its share of a slide).
func _regrip(car: Node) -> void:
	var rows: Variant = car.get(&"_wheels")
	if not rows is Array or not car.has_method(&"base_wheel_grip"):
		return
	var grip := float(car.call(&"base_wheel_grip"))
	var slide: Variant = car.get(&"_drift_grip")
	var rear := grip * (float(slide) if slide is float else 1.0)
	for row: Variant in rows:
		if not row is Dictionary or bool((row as Dictionary).get("flat", false)):
			continue
		var wheel: Variant = (row as Dictionary).get("node")
		if is_instance_valid(wheel) and wheel is VehicleWheel3D:
			(wheel as VehicleWheel3D).wheel_friction_slip = grip if bool((row as Dictionary).get("steer", false)) else rear


# ------------------------------------------------------------------ the car dealer

## One row of the dealer's catalogue per look: its top speed as the car drives here.
func _look_at_dealer() -> void:
	var ids: Array = CarDealerCatalog.ids()
	if ids.is_empty():
		return
	_dealer_next = (_dealer_next + 1) % ids.size()
	var id := StringName(ids[_dealer_next])
	var stats: Dictionary = CarDealerCatalog.stats(id)   # the game's own kept row: the window reads this same one
	if not stats.has("top_kmh"):
		return
	if not stats.has(STOCK_KMH):
		stats[STOCK_KMH] = int(stats["top_kmh"])
	var keep := 1.0 - cut_for(String(CarDealerCatalog.row(id).get("scene", ""))) if _on() else 1.0
	stats["top_kmh"] = roundi(float(int(stats[STOCK_KMH])) * keep)
