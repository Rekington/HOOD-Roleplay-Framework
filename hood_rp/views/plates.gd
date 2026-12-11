extends Node
## Car keys and licence plates on the client (feature switch `car_keys`; server: hood_rp_server modules/plates.gd,
## design in docs/research/car_keys_plates.md). By Rekington. All rights reserved (private test build, see LICENSE). It only shows and asks; the server decides.
##
## Not an app of its own (the phone keeps its nine icons):
## - Look prompt: looking at any part of a plated car (a door, the trunk, the hood: the car's own Interactables) puts
##   "Plate ABC 123" in the game's prompt detail line, and for a key holder "[L]  Lock car" / "[L]  Unlock car" in its
##   extra line (patches/plates_prompt.gd reads lines_for). L sends `car_keys` {op: "lock"}; the key is the doors'
##   InputMap action hood_rp_door_lock (parts/binds.gd).
## - Vehicles (inside Leases, views/vehicles.gd hands us rows and modes "keys*"): on a car's screen its plate and lock,
##   Report stolen / Found it, the spare keys (GIVE to a player next to you, TAKE BACK), Change the locks; on the home
##   screen the cars you hold a spare key to.
## - Police (views/police.gd hands us rows and modes "plates*"): on duty, "Plate lookup": type a plate (tap the box;
##   keys come from parts/phone_keys.gd) or tap a plated car near you; the record comes back as plates_result.
## Engine meta `hood_rp_plates` is this node (the prompt patch and both apps use it).
##
## Game parts used (decompiled scripts): player.gd `interaction` (InteractionController) and its `focused`
## Interactable, vehicles/vehicle.gd GROUP (a car's Interactables are under the car node), UIManager.local_player,
## gameplay_has_focus, is_chat_composing.
##
## Requests: `car_keys` {op: state | lock | give | take | rekey | stolen}, `plates` {op: lookup | nearby}.
## Replies: `car_keys_state`, `car_keys_result`, `plates_result`, `plates_nearby`. Shared: `plates` {key: {p, l}}, the
## key being the node name under props_root or a map-placed car's path from the world root (key_of_car).

const FEATURE := "car_keys"
const ACTION := &"hood_rp_door_lock"   # L by default (parts/binds.gd), the same key as doors
const META := &"hood_rp_plates"
const FIELD_MAX := 8                   # "ABC 1234"
const STATE_EVERY_MS := 3000           # an open screen asks for car_keys_state this often
const NEAR_EVERY_MS := 2000            # the give-a-key list asks for the players near you this often
const NEARBY_EVERY_MS := 3000          # the plate lookup list asks for the cars near you this often
const PARENT_STEPS := 8                # how far up from the focused Interactable the car node may be
## Chips, as in the Leases app.
const CHIP_GOOD := Color(0.36, 0.86, 0.46)
const CHIP_BAD := Color(0.86, 0.33, 0.30)
const CHIP_YELLOW := Color(0.98, 0.80, 0.16)
const CHIP_WHITE := Color(0.93, 0.92, 0.86)
const CHIP_GREY := Color(0.45, 0.45, 0.42)
const WHERE := {"out": "In the city", "stored": "Stored", "impounded": "In the pound", "unknown": "Unknown"}
const KINDS := {"private": "PRIVATE", "police": "POLICE", "ems": "EMS", "fleet": "FLEET", "world": "LOCAL"}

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

## Vehicles home: the cars you hold a spare key to (tap: lock or unlock it, within 30 m).
func home_rows(ui, list: VBoxContainer) -> void:
	if not _enabled():
		return
	_ask_state()
	for h: Variant in _keys_state.get("held", []):
		if not h is Dictionary:
			continue
		var car: Dictionary = h
		var node_name := String(car.get("node", ""))
		var out := String(car.get("where", "")) == "out"
		var locked := bool(car.get("locked", false))
		list.add_child(_Row.make(ui, &"key", "%s, %s" % [String(car.get("name", "Car")), String(car.get("plate", ""))],
			hood.t("Spare key from %s") % String(car.get("owner", "")),
			(hood.t("LOCKED") if locked else hood.t("OPEN")) if out else hood.t(String(WHERE.get(car.get("where", ""), ""))).to_upper(),
			CHIP_WHITE if out else CHIP_GREY,
			_keys.bind("lock", {"node": node_name, "locked": not locked}) if out else Callable()))


## Vehicles, one of your cars: plate and lock, stolen report, spare keys, changing the locks.
func car_rows(ui, list: VBoxContainer, node_name: String) -> void:
	if not _enabled():
		return
	_ask_state()
	var cars: Dictionary = _keys_state.get("cars", {}) if _keys_state.get("cars") is Dictionary else {}
	if not cars.get(node_name) is Dictionary:
		list.add_child(_Row.make(ui, &"key", hood.t("Plate and keys"), hood.t("Loading..."), "-", CHIP_GREY, Callable()))
		return
	var car: Dictionary = cars[node_name]
	var out := String(car.get("where", "")) == "out"
	var locked := bool(car.get("locked", false))
	list.add_child(_Row.make(ui, &"lock", hood.t("Plate %s") % String(car.get("plate", "")),
		(hood.t("Tap to unlock (L at the car)") if locked else hood.t("Tap to lock (L at the car)")) if out
			else hood.t("Registered to you"),
		(hood.t("LOCKED") if locked else hood.t("OPEN")) if out else "-", CHIP_WHITE if out else CHIP_GREY,
		_keys.bind("lock", {"node": node_name, "locked": not locked}) if out else Callable()))
	if bool(car.get("flagged", false)):
		list.add_child(_Row.make(ui, &"news", hood.t("Driven without a key"),
			hood.t("%s ago. The police see it as possibly stolen") % _ago_text(int(car.get("flag_ago", 0))),
			hood.t("FLAG"), CHIP_YELLOW, Callable()))
	if bool(car.get("stolen", false)):
		list.add_child(_Row.make(ui, &"news", hood.t("Reported stolen"), hood.t("Tap when you have it back"),
			hood.t("FOUND IT"), CHIP_BAD, _keys.bind("stolen", {"node": node_name, "on": false})))
	else:
		list.add_child(_Row.make(ui, &"news", hood.t("Report stolen"), hood.t("Officers who run the plate see it"),
			hood.t("REPORT"), CHIP_YELLOW, _keys.bind("stolen", {"node": node_name, "on": true})))
	var keys: Array = car.get("keys", []) if car.get("keys") is Array else []
	var spares := int(_keys_state.get("max_spares", 3))
	list.add_child(_Row.make(ui, &"key", hood.t("Give a spare key"),
		hood.t("%d of %d spare keys out. To a player next to you") % [keys.size(), spares], hood.t("GIVE"),
		CHIP_GOOD if keys.size() < spares else CHIP_GREY, _open_give.bind(node_name)))
	for k: Variant in keys:
		if k is Dictionary:
			list.add_child(_Row.make(ui, &"person", hood.t("Key: %s") % String((k as Dictionary).get("name", "")),
				hood.t("Tap to take it back"), hood.t("TAKE BACK"), CHIP_WHITE,
				_keys.bind("take", {"node": node_name, "key": String((k as Dictionary).get("id", ""))})))
	var fee := int(_keys_state.get("fee", 0))
	var cash := int(_keys_state.get("cash", 0))
	list.add_child(_Row.make(ui, &"cash", hood.t("Change the locks"),
		hood.t("Lost or stolen keys: at the car dealer, every spare key stops working"),
		GameState.format_money(fee), CHIP_GOOD if cash >= fee else CHIP_BAD, _keys.bind("rekey", {"node": node_name})))


func _open_give(node_name: String) -> void:
	_near_ms = -100000
	_ask_state(true)
	var vehicles: Object = _view(&"hood_rp_vehicles")
	if vehicles != null and vehicles.has_method(&"_go"):
		vehicles.call(&"_go", "keys_give", node_name)


## views/vehicles.gd: draw a "keys*" screen. keys_give: the players next to you; tap one to give them a spare key.
func fill(entry: Dictionary, mode: String) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "SPARE KEY"
	var vehicles: Object = _view(&"hood_rp_vehicles")
	var node_name := String(vehicles.get(&"_node")) if vehicles != null else ""
	if mode != "keys_give" or not _enabled() or node_name == "":
		(entry["status"] as Label).text = hood.t("Car keys are off on this server.")
		return
	_ask_state(true)
	(entry["status"] as Label).text = hood.t("Stand next to the player who gets the key.")
	var near: Array = _keys_state.get("near", []) if _keys_state.get("near") is Array else []
	if near.is_empty():
		list.add_child(_Row.make(ui, &"person", hood.t("Nobody next to you"), hood.t("Walk up to them"), "-", CHIP_GREY,
			Callable()))
		return
	for p: Variant in near:
		if not p is Dictionary:
			continue
		var who: Dictionary = p
		list.add_child(_Row.make(ui, &"person", String(who.get("name", "")), "%.0f m" % float(who.get("distance", 0.0)),
			hood.t("GIVE"), CHIP_GOOD, _keys.bind("give", {"node": node_name, "peer": int(who.get("peer", 0))})))


## views/vehicles.gd and views/police.gd: Back from one of our screens; returns the mode to go to.
func back(mode: String) -> String:
	_status = ""
	match mode:
		"keys_give":
			return "car"
		"plates_result":
			return "plates"
	_stop_typing()
	return "home"


# ------------------------------------------------------------------ Police (views/police.gd)

## Police home, on duty: the Plate lookup row.
func add_rows(ui, list: VBoxContainer) -> void:
	if not _enabled():
		return
	list.add_child(_Row.make(ui, &"car", hood.t("Plate lookup"), hood.t("Who owns a car, and is it stolen"),
		hood.t("RUN"), CHIP_YELLOW, _police_go.bind("plates")))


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


## views/police.gd: draw a "plates*" screen.
func fill_police(entry: Dictionary, mode: String) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var status: Label = entry["status"]
	(entry["title"] as Label).text = "PLATES"
	if not _enabled():
		status.text = hood.t("Plates are off on this server.")
		return
	if mode == "plates_result" and not _lookup.is_empty():
		_fill_result(ui, list, status)
		return
	_ask_nearby()
	status.text = _status if _status != "" else hood.t("Type a plate, or tap a car near you.")
	list.add_child(_field(ui, entry["page"]))
	if _nearby.is_empty():
		list.add_child(_Row.make(ui, &"car", hood.t("No plated cars near you"), hood.t("Walk up to a car"), "-",
			CHIP_GREY, Callable()))
		return
	for c: Variant in _nearby:
		if not c is Dictionary:
			continue
		var car: Dictionary = c
		list.add_child(_Row.make(ui, &"car", String(car.get("plate", "")),
			"%s, %.0f m" % [String(car.get("name", "Car")), float(car.get("distance", 0.0))], hood.t("RUN"),
			CHIP_YELLOW, _run.bind(String(car.get("plate", "")))))


func _fill_result(ui, list: VBoxContainer, status: Label) -> void:
	var plate := String(_lookup.get("plate", ""))
	if not bool(_lookup.get("found", false)) or not _lookup.get("record") is Dictionary:
		status.text = hood.t("No record for %s.") % plate
		list.add_child(_Row.make(ui, &"car", plate, hood.t("No car with this plate"), hood.t("NONE"), CHIP_GREY,
			Callable()))
		return
	var r: Dictionary = _lookup["record"]
	var kind := String(r.get("kind", "private"))
	status.text = hood.t("Plate %s") % plate
	list.add_child(_Row.make(ui, &"car", plate, String(r.get("name", "Car")), hood.t(String(KINDS.get(kind, "?"))),
		CHIP_WHITE, Callable()))
	if kind == "world":
		_fill_world(ui, list, r)
		return
	var card := String(r.get("card", ""))
	list.add_child(_Row.make(ui, &"person", String(r.get("owner", "")),
		hood.t("Registered owner, ID card %s") % card if card != "" else hood.t("Registered owner"), "-", CHIP_GREY,
		Callable()))
	if kind != "private":
		return
	if bool(r.get("stolen", false)):
		list.add_child(_Row.make(ui, &"news", hood.t("REPORTED STOLEN"),
			hood.t("By the owner, %s ago") % _ago_text(int(r.get("stolen_ago", 0))), hood.t("STOLEN"), CHIP_BAD,
			Callable()))
	if bool(r.get("possibly", false)):
		list.add_child(_Row.make(ui, &"news", hood.t("Possibly stolen"),
			hood.t("Driven without a key, %s ago") % _ago_text(int(r.get("flag_ago", 0))), hood.t("CHECK"), CHIP_YELLOW,
			Callable()))
	if not bool(r.get("stolen", false)) and not bool(r.get("possibly", false)):
		list.add_child(_Row.make(ui, &"news", hood.t("Not reported stolen"), hood.t("Nothing on file"), hood.t("CLEAR"),
			CHIP_GOOD, Callable()))
	var where := String(r.get("where", "unknown"))
	list.add_child(_Row.make(ui, &"map", hood.t(String(WHERE.get(where, "Unknown"))), hood.t("Where the car is"),
		hood.t("IMPOUNDED") if where == "impounded" else "-", CHIP_BAD if where == "impounded" else CHIP_GREY,
		Callable()))
	var ticket: Dictionary = r.get("ticket", {}) if r.get("ticket") is Dictionary else {}
	if not ticket.is_empty():
		var due := String(ticket.get("state", "")) == "due"
		list.add_child(_Row.make(ui, &"news", hood.t("Parking ticket"),
			hood.t("Ran out: it can be impounded") if due else hood.t("Given by %s") % String(ticket.get("by", "")),
			hood.t("DUE") if due else hood.t("OPEN"), CHIP_BAD if due else CHIP_YELLOW, Callable()))
	var tickets := int(r.get("tickets", 0))
	var warrants := int(r.get("warrants", 0))
	list.add_child(_Row.make(ui, &"cash", hood.t("Owner's record"),
		hood.t("%d unpaid tickets, %d warrants") % [tickets, warrants],
		hood.t("WARRANT") if warrants > 0 else str(tickets), CHIP_BAD if warrants > 0 else (CHIP_YELLOW if tickets > 0 else CHIP_GREY),
		Callable()))
	list.add_child(_Row.make(ui, &"key", hood.t("Spare keys"), hood.t("Keys the owner gave out"),
		str(int(r.get("keys", 0))), CHIP_GREY, Callable()))


## A local car (the game's own parked or traffic car, server modules/world_plates.gd): colour, owner, stolen report.
func _fill_world(ui, list: VBoxContainer, r: Dictionary) -> void:
	var colour := String(r.get("colour", ""))
	if colour != "":
		list.add_child(_Row.make(ui, &"car", colour, hood.t("Colour"), "-", CHIP_GREY, Callable()))
	var registered := bool(r.get("registered", false))
	list.add_child(_Row.make(ui, &"person", String(r.get("owner", "")) if registered else hood.t("Unregistered"),
		hood.t("Registered owner") if registered else hood.t("No registered owner on file"), "-", CHIP_GREY, Callable()))
	if bool(r.get("stolen", false)):
		list.add_child(_Row.make(ui, &"news", hood.t("REPORTED STOLEN"),
			hood.t("Reported %s ago") % _ago_text(int(r.get("stolen_ago", 0))), hood.t("STOLEN"), CHIP_BAD, Callable()))
	else:
		list.add_child(_Row.make(ui, &"news", hood.t("Not reported stolen"), hood.t("Nothing on file"), hood.t("CLEAR"),
			CHIP_GOOD, Callable()))
	var out := String(r.get("where", "out")) == "out"
	list.add_child(_Row.make(ui, &"map", hood.t("In the city") if out else hood.t("No longer seen"),
		hood.t("Where the car is"), "-", CHIP_GREY, Callable()))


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
func _field(ui, page: Control) -> Control:
	var field := LineEdit.new()
	field.editable = false
	field.focus_mode = Control.FOCUS_NONE
	field.selecting_enabled = false
	field.context_menu_enabled = false
	field.placeholder_text = hood.t("Tap here: plate")
	field.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_theme_font_override("font", UIThemeLegacy.font_title())
	field.add_theme_font_size_override("font_size", 15)
	field.add_theme_color_override("font_color", PhoneWindow.FG)
	field.add_theme_color_override("font_uneditable_color", PhoneWindow.FG)
	field.add_theme_color_override("font_placeholder_color", PhoneWindow.DIM)
	var typing := _typing()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PhoneWindow.BG
	sb.border_color = PhoneWindow.OUTLINE if typing else PhoneWindow.DIM
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	for state: String in ["normal", "focus", "read_only"]:
		field.add_theme_stylebox_override(state, sb)
	field.text = _query + ("_" if typing else "")
	field.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_start_typing(page)
			field.accept_event())
	return ui.padded(field, 10, 0, 10, 4)


func _phone_keys():
	return Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null


func _typing() -> bool:
	var keys = _phone_keys()
	return keys != null and is_instance_valid(keys) and bool(keys.typing_for(self))


func _start_typing(page: Control) -> void:
	var keys = _phone_keys()
	if keys == null or not is_instance_valid(keys):
		_status = hood.t("Typing isn't available: the HOOD RP client is incomplete.")
		_redraw()
		return
	if not keys.stopped.is_connected(_on_keys_stopped):
		keys.stopped.connect(_on_keys_stopped)
	keys.begin(self, _on_key, page)
	_redraw()


func _stop_typing() -> void:
	var keys = _phone_keys()
	if keys != null and is_instance_valid(keys):
		keys.end(self)   # nothing if another screen is typing


func _on_keys_stopped(who: Object) -> void:
	if who == self:
		_redraw()


## One key typed: Enter runs the plate, Esc stops typing, the rest edits it.
func _on_key(event: InputEventKey) -> void:
	var keys = _phone_keys()
	if keys == null or not is_instance_valid(keys):
		return
	match event.keycode:
		KEY_ESCAPE:
			_stop_typing()
			return
		KEY_ENTER, KEY_KP_ENTER:
			_run(_query)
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
