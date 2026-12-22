extends Node
## Car keys and licence plates on the client (feature switch `car_keys`; server: hood_rp_server modules/plates.gd,
## design in docs/research/car_keys_plates.md). MIT, by Rekington. It only shows and asks; the server decides.
##
## Not an app of its own (the phone keeps its nine icons):
## - Look prompt: looking at any part of a plated car (a door, the trunk, the hood: the car's own Interactables) puts
##   "Plate ABC 123" in the game's prompt detail line, and for a key holder "[L]  Lock car" / "[L]  Unlock car" in its
##   extra line (patches/plates_prompt.gd reads lines_for). L sends `car_keys` {op: "lock"}; the key is the doors'
##   InputMap action hood_rp_door_lock (parts/binds.gd).
## - Vehicles (views/vehicles.gd hands us modes "keys*" and asks for rows): on a car's screen its doors, the buttons
##   Plates and Keys, and Report stolen / Found it; Keys (keys_list): give a spare key to a player next to you
##   (keys_give), take one back, change the locks; Plates (J33, keys_plates): type and buy a custom plate, fit or take
##   off the fake one; on the home screen a stolen car to report and the cars you hold a spare key to. On the phone kit
##   since J55 (docs/phone_kit.md), the Police rows too.
## - Police (views/police.gd hands us rows and modes "plates*"): on duty, "Plate lookup": type a plate (tap the box;
##   keys come from parts/phone_keys.gd) or tap a plated car near you; the record comes back as plates_result.
## Engine meta `hood_rp_plates` is this node (the prompt patch and both apps use it).
##
## Game parts used (decompiled scripts): player.gd `interaction` (InteractionController) and its `focused`
## Interactable, vehicles/vehicle.gd GROUP (a car's Interactables are under the car node), UIManager.local_player,
## gameplay_has_focus, is_chat_composing.
##
## Requests: `car_keys` {op: state | lock | give | take | rekey | stolen | custom | fake}, `plates` {op: lookup | nearby}.
## Replies: `car_keys_state`, `car_keys_result`, `plates_result`, `plates_nearby`. Shared: `plates` {key: {p, l}}, the
## key being the node name under props_root or a map-placed car's path from the world root (key_of_car).

const FEATURE := "car_keys"
const ACTION := &"hood_rp_door_lock"   # L by default (parts/binds.gd), the same key as doors
const META := &"hood_rp_plates"
const FIELD_MAX := 8                   # "ABC 1234"
const CUSTOM_MIN := 2                  # letters and digits in a custom plate (hood_rp_server data/plate_book.gd)
const STATE_EVERY_MS := 3000           # an open screen asks for car_keys_state this often
const NEAR_EVERY_MS := 2000            # the give-a-key list asks for the players near you this often
const NEARBY_EVERY_MS := 3000          # the plate lookup list asks for the cars near you this often
const PARENT_STEPS := 8                # how far up from the focused Interactable the car node may be
## The colours of a row's value.
const CHIP_GOOD := Color(0.36, 0.86, 0.46)
const CHIP_BAD := Color(0.86, 0.33, 0.30)
const CHIP_YELLOW := Color(0.98, 0.80, 0.16)
const CHIP_WHITE := Color(0.93, 0.92, 0.86)
const WHERE := {"out": "In the city", "stored": "Stored", "impounded": "In the pound", "unknown": "Unknown"}
const KINDS := {"private": "Private", "police": "Police", "ems": "EMS", "fleet": "Fleet", "world": "Local"}

var _Row: GDScript
var hood
var net: Node
# what the local player looks at
var _target_id := 0
var _node := ""
var _plate := ""
var _locked := false
# server answers
var _keys_state := {}            # last car_keys_state
var _mine := {}                  # node name -> true: cars we hold a key to (own or spare)
var _state_ms := -100000         # ticks msec we last asked for car_keys_state
var _near_ms := -100000
var _lookup := {}                # last plates_result
var _nearby: Array = []          # last plates_nearby cars
var _nearby_asked_ms := -100000
var _query := ""                 # the plate typed in the Police app
var _status := ""
var _custom := ""                # the custom plate typed in the Vehicles app
var _custom_typing := false      # the keys go to _custom, not to the Police app's box


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	net.on("car_keys_state", _on_keys_state)
	net.on("car_keys_result", _on_keys_result)
	net.on("plates_result", _on_plates_result)
	net.on("plates_nearby", _on_plates_nearby)
	net.active_changed.connect(func(_on: bool) -> void:
		_keys_state = {}
		_mine = {}
		_lookup = {}
		_nearby = []
		_query = ""
		_custom = ""
		_status = "")


func _exit_tree() -> void:
	_stop_typing()
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _enabled() -> bool:
	return net != null and net.active and net.feature_on(FEATURE)


# ------------------------------------------------------------------ the look prompt and the L key

func _process(_delta: float) -> void:
	_look()


## Finds the plated car the local player looks at (any of its parts), from the shared `plates` table.
func _look() -> void:
	_node = ""
	_plate = ""
	if not _enabled():
		return
	var player = UIManager.local_player
	if player == null or not is_instance_valid(player):
		return
	var controller = player.get(&"interaction")
	if controller == null:
		return
	var focused = controller.get(&"focused")
	if focused == null or not is_instance_valid(focused) or not focused is Node:
		return
	var car: Node = focused
	var steps := 0
	while car != null and not car.is_in_group(Vehicle.GROUP) and steps < PARENT_STEPS:
		car = car.get_parent()
		steps += 1
	if car == null or not car.is_in_group(Vehicle.GROUP):
		return
	var table: Variant = net.shared("plates", {})
	if not table is Dictionary:
		return
	var key := key_of_car(car)
	var row: Variant = (table as Dictionary).get(key)
	if not row is Dictionary or String((row as Dictionary).get("p", "")) == "":
		return
	_target_id = (focused as Node).get_instance_id()
	_node = key
	_plate = String((row as Dictionary)["p"])
	_locked = bool((row as Dictionary).get("l", false))


## The key the server shares a car's plate under (hood_rp_server world_plates.gd key_of): its node name under
## props_root, or for a car placed in the map (the game's own parked cars) its path from the world root.
static func key_of_car(car: Node) -> String:
	var world: Node = WorldRuntime.current
	if car == null or world == null or not car.is_inside_tree():
		return String(car.name) if car != null else ""
	if car.get_parent() == world.get(&"props_root") or not world.is_ancestor_of(car):
		return String(car.name)
	return String(world.get_path_to(car))


## For patches/plates_prompt.gd (world_prompt.gd `track`): [detail, extra] for the prompt of this target, or [].
func lines_for(target_id: int) -> Array:
	if _node == "" or target_id != _target_id:
		return []
	var extra := ""
	if _mine.has(_node):
		extra = "[%s]  " % _key_text() + (hood.t("Unlock car") if _locked else hood.t("Lock car"))
	return [hood.t("Plate %s") % _plate, extra]


## The plate of a car in the world by node name, from the shared table ("" when it has none). For the tester.
func plate_of_node(node_name: String) -> String:
	var table: Variant = net.shared("plates", {}) if net != null else {}
	var row: Variant = (table as Dictionary).get(node_name) if table is Dictionary else null
	return String((row as Dictionary).get("p", "")) if row is Dictionary else ""


## Do we hold a key to this car (from the last car_keys_state)? For the tester.
func holds_key(node_name: String) -> bool:
	return _mine.has(node_name)


func _key_text() -> String:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	return String(binds.key_text("door_lock")) if binds != null and binds.has_method(&"key_text") else "L"


func _unhandled_input(event: InputEvent) -> void:
	if _node == "" or not _mine.has(_node) or not InputMap.has_action(ACTION) or not event.is_action_pressed(ACTION):
		return
	if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus():
		return
	get_viewport().set_input_as_handled()
	net.request("car_keys", {"op": "lock", "node": _node, "locked": not _locked})


# ------------------------------------------------------------------ server answers

func _on_keys_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	_keys_state = data
	_mine = {}
	var cars: Variant = _keys_state.get("cars", {})
	if cars is Dictionary:
		for node_name: Variant in (cars as Dictionary).keys():
			_mine[String(node_name)] = true
	var held: Variant = _keys_state.get("held", [])
	if held is Array:
		for h: Variant in held:
			if h is Dictionary:
				_mine[String((h as Dictionary).get("node", ""))] = true
	_redraw()


func _on_keys_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	if String((data as Dictionary).get("op", "")) == "custom" and bool((data as Dictionary).get("ok", false)):
		_custom = ""   # bought: it is the car's plate now
		_stop_typing()
	var reason := String((data as Dictionary).get("reason", ""))
	if reason != "":
		hood.ui.toast(hood.t(reason), 1 if bool((data as Dictionary).get("ok", false)) else 2)   # 1 good, 2 warn
	_redraw()


func _on_plates_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if not bool(d.get("ok", false)):
		_status = String(d.get("reason", ""))
		hood.ui.toast(hood.t(_status), 2)
		_redraw()
		return
	_lookup = d
	_status = ""
	_stop_typing()
	_police_go("plates_result")


func _on_plates_nearby(data: Variant) -> void:
	if data is Dictionary and (data as Dictionary).get("cars") is Array:
		_nearby = (data as Dictionary)["cars"]
		_redraw()


func _redraw() -> void:
	var vehicles: Object = _view(&"hood_rp_vehicles")
	if vehicles != null and vehicles.has_method(&"_refresh"):
		vehicles.call(&"_refresh")
	var police: Object = _view(&"hood_rp_police_view")
	if police != null and police.has_method(&"refresh"):
		police.call(&"refresh")


func _view(meta: StringName) -> Object:
	if not Engine.has_meta(meta):
		return null
	var v: Object = Engine.get_meta(meta)
	return v if v != null and is_instance_valid(v) else null


func _ask_state(near: bool = false) -> void:
	var now := Time.get_ticks_msec()
	if near:
		if now - _near_ms < NEAR_EVERY_MS:
			return
		_near_ms = now
	elif now - _state_ms < STATE_EVERY_MS:
		return
	_state_ms = now
	net.request("car_keys", {"op": "state", "near": near})


func _keys(op: String, extra: Dictionary = {}) -> void:
	var data := {"op": op}
	data.merge(extra)
	net.request("car_keys", data)


# ------------------------------------------------------------------ Vehicles (views/vehicles.gd)

## Every screen here is rows of the phone kit (docs/phone_kit.md). For Vehicles these functions return the rows and
## views/vehicles.gd puts them in its list; the Police app hands us its list (add_rows, fill_police).

## Vehicles home: the cars you hold a spare key to (tap: lock or unlock it, within 30 m).
func home_rows() -> Array:
	var out: Array = []
	if not _enabled():
		return out
	_ask_state()
	for h: Variant in (_keys_state.get("held") if _keys_state.get("held") is Array else []):
		if not h is Dictionary:
			continue
		var car: Dictionary = h
		var node_name := String(car.get("node", ""))
		var title := "%s, %s" % [String(car.get("name", "Car")), String(car.get("plate", ""))]
		var from: String = hood.t("Key from %s") % String(car.get("owner", ""))
		if String(car.get("where", "")) == "out":
			out.append(_lock_row(title, node_name, bool(car.get("locked", false)), from + ". "))
		else:
			out.append(_Row.row(title, hood.t(String(WHERE.get(car.get("where", ""), "Unknown"))), PhoneWindow.DIM,
				Callable(), from))
	if not out.is_empty():
		out.push_front(_Row.head(hood.t("Keys to other cars")))
	return out


## A car's doors: the state on the right, a tap turns it.
func _lock_row(title: String, node_name: String, locked: bool, before := "") -> Control:
	var tip: String = hood.t("Tap to unlock, or %s at the car") if locked else hood.t("Tap to lock, or %s at the car")
	var gadgets: Object = _view(&"hood_rp_car_gadgets")
	var ours := String(gadgets.call(&"door_tip", node_name, locked, _key_text())) if gadgets != null else ""
	tip = ours if ours != "" else tip % _key_text()
	return _Row.row(title, hood.t("Locked") if locked else hood.t("Unlocked"), CHIP_WHITE,
		_keys.bind("lock", {"node": node_name, "locked": not locked}), before + tip)


## Vehicles home: a car of yours you saw is gone (J97, the server's `told`), with the report one tap away.
func stolen_rows() -> Array:
	var out: Array = []
	var cars := _own_cars()
	if not _enabled():
		return out
	for node_name: Variant in cars.keys():
		var row: Variant = cars[node_name]
		if row is Dictionary and bool((row as Dictionary).get("told", false)) and not bool((row as Dictionary).get("stolen", false)):
			out.append(_Row.row(hood.t("%s stolen") % String((row as Dictionary).get("name", "Car")), hood.t("Report"),
				CHIP_BAD, _keys.bind("stolen", {"node": String(node_name), "on": true}), hood.t("Tell the police")))
	return out


## The cars we own in the last car_keys_state: node name -> row.
func _own_cars() -> Dictionary:
	return _keys_state.get("cars", {}) if _keys_state.get("cars") is Dictionary else {}


## One of our cars in the last car_keys_state, or {} before the server's answer.
func _own_car(node_name: String) -> Dictionary:
	var car: Variant = _own_cars().get(node_name)
	return car if car is Dictionary else {}


## Vehicles, one of your cars: its doors, while it is out in the city.
func door_rows(node_name: String) -> Array:
	if not _enabled():
		return []
	_ask_state()
	var car := _own_car(node_name)
	if car.is_empty():
		return [_Row.para(hood.t("Loading..."))]
	if String(car.get("where", "")) != "out":
		return []
	return [_lock_row(hood.t("Doors"), node_name, bool(car.get("locked", false)))]


## Vehicles, one of your cars: the buttons to its plates and its spare keys (entries of the kit's grid).
func car_buttons(node_name: String) -> Array:
	var car := _own_car(node_name)
	if not _enabled() or car.is_empty():
		return []
	var fake := bool(car.get("fake_on", false))
	return [{"id": "Plates", "title": hood.t("Plates"), "press": _open_plates.bind(node_name),
			"parts": [[hood.t("Fake") if fake else hood.t("Real"), CHIP_YELLOW if fake else CHIP_WHITE]]},
		{"id": "Keys", "title": hood.t("Keys"), "press": _open_screen.bind("keys_list", node_name),
			"parts": [[hood.t("%d out") % _spares(car).size(), CHIP_WHITE]]}]


func _spares(car: Dictionary) -> Array:
	var keys: Array = car.get("keys", []) if car.get("keys") is Array else []
	return keys.filter(func(k: Variant) -> bool: return k is Dictionary)


## Vehicles, one of your cars: driven without a key, and the stolen report.
func car_rows(node_name: String) -> Array:
	var out: Array = []
	var car := _own_car(node_name)
	if not _enabled() or car.is_empty():
		return out
	if bool(car.get("flagged", false)):
		out.append(_Row.row(hood.t("Driven without a key"), hood.t("%s ago") % _ago_text(int(car.get("flag_ago", 0))),
			CHIP_YELLOW, Callable(), hood.t("The police see it as possibly stolen")))
	if bool(car.get("stolen", false)):
		out.append(_Row.row(hood.t("Reported stolen"), hood.t("Found it"), CHIP_BAD,
			_keys.bind("stolen", {"node": node_name, "on": false}), hood.t("Tap when you have it back")))
	else:
		out.append(_Row.row(hood.t("Report stolen"), hood.t("Report"), CHIP_YELLOW,
			_keys.bind("stolen", {"node": node_name, "on": true}), hood.t("Officers who run the plate see it")))
	return out


## Vehicles, a car's keys: give one, take one back, change the locks.
func _keys_rows(node_name: String, car: Dictionary) -> Array:
	var keys := _spares(car)
	var most := int(_keys_state.get("max_spares", 3))
	var out: Array = [_Row.row(hood.t("Give a spare key"), hood.t("%d of %d out") % [keys.size(), most],
		CHIP_GOOD if keys.size() < most else PhoneWindow.DIM, _open_give.bind(node_name),
		hood.t("To a player next to you"))]
	for k: Dictionary in keys:
		out.append(_Row.row(String(k.get("name", "")), hood.t("Take back"), CHIP_WHITE,
			_keys.bind("take", {"node": node_name, "key": String(k.get("id", ""))})))
	var fee := int(_keys_state.get("fee", 0))
	var cash := int(_keys_state.get("cash", 0))
	out.append(_Row.row(hood.t("Change the locks"), GameState.format_money(fee), CHIP_GOOD if cash >= fee else CHIP_BAD,
		_keys.bind("rekey", {"node": node_name}), hood.t("At the car dealer. Every spare key stops working")))
	return out


func _open_give(node_name: String) -> void:
	_near_ms = -100000
	_ask_state(true)
	_open_screen("keys_give", node_name)


func _open_plates(node_name: String) -> void:
	_custom = ""
	_open_screen("keys_plates", node_name)


func _open_screen(mode: String, node_name: String) -> void:
	var vehicles: Object = _view(&"hood_rp_vehicles")
	if vehicles != null and vehicles.has_method(&"_go"):
		vehicles.call(&"_go", mode, node_name)


## J33, one car's plates: the custom plate box with its price, and the fake plate to fit or take off.
func _plate_rows(page: Control, node_name: String, car: Dictionary) -> Array:
	var out: Array = [_Row.row(hood.t("Registered plate"), String(car.get("plate", "")))]
	out.append(_Row.head(hood.t("Custom plate, 2 to 7 letters or numbers")))
	out.append(_field(page, true))
	var price := int(_keys_state.get("custom_price", 5000))
	var cash := int(_keys_state.get("cash", 0))
	var typed := _custom.replace(" ", "").length() >= CUSTOM_MIN
	out.append(_Row.row(hood.t("Buy %s") % _custom.strip_edges() if typed else hood.t("Type your plate"),
		GameState.format_money(price), CHIP_GOOD if cash >= price else CHIP_BAD,
		_buy_custom.bind(node_name) if typed else Callable(),
		hood.t("You have %s in cash") % GameState.format_money(cash)))
	out.append(_Row.head(hood.t("Fake plate")))
	var fake := String(car.get("fake", ""))
	var loose := String(_keys_state.get("loose_fake", ""))
	if fake != "":
		var on := bool(car.get("fake_on", false))
		out.append(_Row.row(fake, hood.t("Take off") if on else hood.t("Fit"), CHIP_YELLOW if on else CHIP_GOOD,
			_keys.bind("fake", {"node": node_name, "on": not on}),
			hood.t("Everyone sees this one. Swap it at your car") if on
				else hood.t("Your real plate shows. Swap it at your car")))
	elif loose != "":
		out.append(_Row.row(loose, hood.t("Fit"), CHIP_GOOD, _keys.bind("fake", {"node": node_name, "on": true}),
			hood.t("At your car. Then it only fits this car")))
	else:
		out.append(_Row.para(hood.t("No fake plate")))
	return out


func _buy_custom(node_name: String) -> void:
	_stop_typing()
	_keys("custom", {"node": node_name, "text": _custom})


## Vehicles: the name of a "keys*" screen.
func car_title(mode: String) -> String:
	match mode:
		"keys_plates":
			return hood.t("Plates")
		"keys_give":
			return hood.t("Give a key")
	return hood.t("Keys")


## Vehicles: the rows of a "keys*" screen. keys_list: the car's keys. keys_give: the players next to you; tap one to
## give them a spare key. keys_plates: the car's plates.
func car_screen(page: Control, mode: String) -> Array:
	var vehicles: Object = _view(&"hood_rp_vehicles")
	var node_name := String(vehicles.get(&"_node")) if vehicles != null else ""
	if not _enabled() or node_name == "":
		return [_Row.para(hood.t("Car keys are off on this server."))]
	_ask_state(mode == "keys_give")
	var car := _own_car(node_name)
	if mode != "keys_give" and car.is_empty():
		return [_Row.para(hood.t("Loading..."))]
	if mode == "keys_plates":
		return _plate_rows(page, node_name, car)
	if mode != "keys_give":
		return _keys_rows(node_name, car)
	var out: Array = [_Row.para(hood.t("Stand next to the player who gets the key."))]
	var near: Array = _keys_state.get("near", []) if _keys_state.get("near") is Array else []
	for p: Variant in near:
		if p is Dictionary:
			out.append(_Row.row(String((p as Dictionary).get("name", "")), hood.t("Give"), CHIP_GOOD,
				_keys.bind("give", {"node": node_name, "peer": int((p as Dictionary).get("peer", 0))}),
				"%.0f m" % float((p as Dictionary).get("distance", 0.0))))
	if out.size() == 1:
		out.append(_Row.para(hood.t("Nobody next to you.")))
	return out


## views/vehicles.gd and views/police.gd: Back from one of our screens; returns the mode to go to.
func back(mode: String) -> String:
	_status = ""
	match mode:
		"keys_give":
			return "keys_list"
		"keys_plates":
			_stop_typing()
			return "car"
		"keys_list":
			return "car"
		"plates_result":
			return "plates"
	_stop_typing()
	return "home"


# ------------------------------------------------------------------ Police (views/police.gd)

## Police home, on duty: the Plate lookup row.
func add_rows(_ui, list: VBoxContainer) -> void:
	if not _enabled():
		return
	list.add_child(_Row.row(hood.t("Plate lookup"), hood.t("Run"), CHIP_YELLOW, _police_go.bind("plates")))


func _police_go(mode: String) -> void:
	if mode == "plates":
		_nearby_asked_ms = -100000
		_ask_nearby()
	var police: Object = _view(&"hood_rp_police_view")
	if police != null and police.has_method(&"go"):
		police.call(&"go", mode)


func _ask_nearby() -> void:
	var now := Time.get_ticks_msec()
	if now - _nearby_asked_ms < NEARBY_EVERY_MS:
		return
	_nearby_asked_ms = now
	net.request("plates", {"op": "nearby"})


## The Police app's own title and status line, if its page has them: a page on the kit has a header instead
## (entry "head"), and then the status is a line in the list.
func _police_title(entry: Dictionary, text: String) -> void:
	if entry.get("head") is Control:
		_Row.set_header(entry["head"], text)
	elif entry.get("title") is Label:
		(entry["title"] as Label).text = text.to_upper()


func _police_status(entry: Dictionary, text: String) -> void:
	if entry.get("status") is Label:
		(entry["status"] as Label).text = text
	else:
		(entry["list"] as VBoxContainer).add_child(_Row.para(text))


## views/police.gd: draw a "plates*" screen.
func fill_police(entry: Dictionary, mode: String) -> void:
	var list: VBoxContainer = entry["list"]
	_police_title(entry, hood.t("Plates"))
	if not _enabled():
		_police_status(entry, hood.t("Plates are off on this server."))
		return
	if mode == "plates_result" and not _lookup.is_empty():
		_fill_result(entry, list)
		return
	_ask_nearby()
	_police_status(entry, _status if _status != "" else hood.t("Type a plate, or tap a car near you."))
	list.add_child(_field(entry["page"]))
	for c: Variant in _nearby:
		if not c is Dictionary:
			continue
		var car: Dictionary = c
		list.add_child(_Row.row(String(car.get("plate", "")), hood.t("Run"), CHIP_YELLOW,
			_run.bind(String(car.get("plate", ""))),
			"%s, %.0f m" % [String(car.get("name", "Car")), float(car.get("distance", 0.0))]))
	if _nearby.is_empty():
		list.add_child(_Row.para(hood.t("No plated cars near you. Walk up to a car.")))


func _fill_result(entry: Dictionary, list: VBoxContainer) -> void:
	var ran := String(_lookup.get("plate", ""))
	var plate := ran
	if not bool(_lookup.get("found", false)) or not _lookup.get("record") is Dictionary:
		_police_status(entry, hood.t("No record for %s.") % plate)
		return
	var r: Dictionary = _lookup["record"]
	var kind := String(r.get("kind", "private"))
	plate = String(r.get("plate", ran))   # an old plate finds the car that had it, under its plate now
	_police_status(entry, hood.t("Plate %s") % plate)
	list.add_child(_Row.row(String(r.get("name", "Car")), hood.t(String(KINDS.get(kind, "?")))))
	if kind == "world":
		_fill_world(list, r)
		return
	var card := String(r.get("card", ""))
	list.add_child(_Row.row(hood.t("Owner"), String(r.get("owner", "")), CHIP_WHITE, Callable(),
		hood.t("ID card %s") % card if card != "" else ""))
	if kind != "private":
		return
	_theft_rows(list, r)
	if plate != ran:
		list.add_child(_Row.row(ran, hood.t("Old plate"), CHIP_YELLOW, Callable(), hood.t("The car has a new one")))
	var old: Array = r.get("old", []) if r.get("old") is Array else []
	if not old.is_empty():
		list.add_child(_Row.row(hood.t("Earlier plates"), ", ".join(PackedStringArray(old))))
	if bool(r.get("fake_found", false)):
		list.add_child(_Row.row(hood.t("Fake plate found"), hood.t("%s ago") % _ago_text(int(r.get("fake_found_ago", 0))),
			CHIP_YELLOW))
	var where := String(r.get("where", "unknown"))
	list.add_child(_Row.row(hood.t("Where it is"), hood.t(String(WHERE.get(where, "Unknown"))),
		CHIP_BAD if where == "impounded" else CHIP_WHITE))
	var ticket: Dictionary = r.get("ticket", {}) if r.get("ticket") is Dictionary else {}
	if not ticket.is_empty():
		var due := String(ticket.get("state", "")) == "due"
		list.add_child(_Row.row(hood.t("Parking ticket"), hood.t("Ran out") if due else hood.t("Open"),
			CHIP_BAD if due else CHIP_YELLOW, Callable(),
			hood.t("It can be impounded") if due else hood.t("Given by %s") % String(ticket.get("by", ""))))
	var tickets := int(r.get("tickets", 0))
	var warrants := int(r.get("warrants", 0))
	list.add_child(_Row.head(hood.t("The owner")))
	list.add_child(_Row.row(hood.t("Unpaid tickets"), str(tickets), CHIP_YELLOW if tickets > 0 else CHIP_WHITE))
	list.add_child(_Row.row(hood.t("Warrants"), str(warrants), CHIP_BAD if warrants > 0 else CHIP_WHITE))
	list.add_child(_Row.row(hood.t("Spare keys given out"), str(int(r.get("keys", 0)))))
	_fill_history(list, r)


## Is it reported, or driven without a key?
func _theft_rows(list: VBoxContainer, r: Dictionary) -> void:
	var stolen := bool(r.get("stolen", false))
	if stolen:
		list.add_child(_Row.row(hood.t("Reported stolen"), hood.t("%s ago") % _ago_text(int(r.get("stolen_ago", 0))), CHIP_BAD))
	if bool(r.get("possibly", false)):
		list.add_child(_Row.row(hood.t("Possibly stolen"), hood.t("%s ago") % _ago_text(int(r.get("flag_ago", 0))),
			CHIP_YELLOW, Callable(), hood.t("Driven without a key")))
	elif not stolen:
		list.add_child(_Row.row(hood.t("Reported stolen"), hood.t("No"), CHIP_GOOD))


## What happened to the car (J39, J47), newest first: what and when, never who.
func _fill_history(list: VBoxContainer, r: Dictionary) -> void:
	var lines: Array = r.get("history", []) if r.get("history") is Array else []
	if not lines.is_empty():
		list.add_child(_Row.head(hood.t("History")))
	for line: Variant in lines:
		if line is Dictionary:
			list.add_child(_Row.row(hood.t(String(line.get("text", ""))),
				hood.t("%s ago") % _ago_text(int(line.get("ago", 0))), CHIP_YELLOW))


## A local car (the game's own parked or traffic car, server modules/world_plates.gd): colour, owner, stolen report.
func _fill_world(list: VBoxContainer, r: Dictionary) -> void:
	var colour := String(r.get("colour", ""))
	if colour != "":
		list.add_child(_Row.row(hood.t("Colour"), colour))
	list.add_child(_Row.row(hood.t("Owner"), String(r.get("owner", "")) if bool(r.get("registered", false))
		else hood.t("Unregistered")))
	_theft_rows(list, r)
	var out := String(r.get("where", "out")) == "out"
	list.add_child(_Row.row(hood.t("Where it is"), hood.t("In the city") if out else hood.t("No longer seen")))
	_fill_history(list, r)


func _run(plate: String) -> void:
	_stop_typing()
	if plate.strip_edges() == "":
		_status = hood.t("Type a plate like ABC 123.")
		_redraw()
		return
	_status = hood.t("Running %s...") % plate
	if not net.request("plates", {"op": "lookup", "plate": plate}):
		_status = hood.t("Not connected to an RP server.")
	_redraw()


# ------------------------------------------------------------------ typing (parts/phone_keys.gd)

## The plate box: a LineEdit for its look only (as the Records search box); a tap starts typing.
## `custom`: the custom plate box of the Vehicles app instead of the Police app's.
func _field(page: Control, custom := false) -> Control:
	var field := LineEdit.new()
	field.editable = false
	field.focus_mode = Control.FOCUS_NONE
	field.selecting_enabled = false
	field.context_menu_enabled = false
	field.placeholder_text = hood.t("Tap here: your plate") if custom else hood.t("Tap here: plate")
	field.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size = Vector2(0, _Row.ROW_H)
	field.add_theme_font_override("font", UIThemeLegacy.font_title())
	field.add_theme_font_size_override("font_size", _Row.TEXT)
	field.add_theme_color_override("font_color", PhoneWindow.FG)
	field.add_theme_color_override("font_uneditable_color", PhoneWindow.FG)
	field.add_theme_color_override("font_placeholder_color", PhoneWindow.DIM)
	var typing := _typing() and _custom_typing == custom
	var sb: StyleBoxFlat = _Row.frame_box(PhoneWindow.BG, PhoneWindow.OUTLINE if typing else PhoneWindow.DIM, _Row.BORDER)
	for state: String in ["normal", "focus", "read_only"]:
		field.add_theme_stylebox_override(state, sb)
	field.text = (_custom if custom else _query) + ("_" if typing else "")
	field.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_start_typing(page, custom)
			field.accept_event())
	return field


func _phone_keys():
	return Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null


func _typing() -> bool:
	var keys = _phone_keys()
	return keys != null and is_instance_valid(keys) and bool(keys.typing_for(self))


func _start_typing(page: Control, custom := false) -> void:
	var keys = _phone_keys()
	if keys == null or not is_instance_valid(keys):
		_status = hood.t("Typing isn't available: the HOOD RP client is incomplete.")
		_redraw()
		return
	if not keys.stopped.is_connected(_on_keys_stopped):
		keys.stopped.connect(_on_keys_stopped)
	_custom_typing = custom
	keys.begin(self, _on_key, page)
	_redraw()


func _stop_typing() -> void:
	var keys = _phone_keys()
	if keys != null and is_instance_valid(keys):
		keys.end(self)   # nothing if another screen is typing


func _on_keys_stopped(who: Object) -> void:
	if who == self:
		_redraw()


## One key typed: Enter runs the plate (a custom one is bought with its row, not with Enter), Esc stops typing, the
## rest edits it.
func _on_key(event: InputEventKey) -> void:
	var keys = _phone_keys()
	if keys == null or not is_instance_valid(keys):
		return
	match event.keycode:
		KEY_ESCAPE:
			_stop_typing()
			return
		KEY_ENTER, KEY_KP_ENTER:
			if _custom_typing:
				_stop_typing()
			else:
				_run(_query)
			return
	if _custom_typing:
		var edited: String = keys.edit(_custom, event, FIELD_MAX)
		if edited != _custom:
			_custom = edited.to_upper()
			_redraw()
		return
	var typed: String = keys.edit(_query, event, FIELD_MAX)
	if typed != _query:
		_query = typed.to_upper()
		_redraw()


# ------------------------------------------------------------------ helpers

## Real seconds as "40 s", "12 min", "3 h".
func _ago_text(seconds: int) -> String:
	if seconds < 60:
		return hood.t("%d s") % maxi(seconds, 0)
	if seconds < 3600:
		return hood.t("%d min") % (seconds / 60)
	return hood.t("%d h") % (seconds / 3600)
