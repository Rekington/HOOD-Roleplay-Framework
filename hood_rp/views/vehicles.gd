extends Node
## Vehicles on the in-game phone (feature switch `vehicles`; server: hood_rp_server modules/vehicles.gd, design in
## docs/vehicles.md). Its own icon since J3 (2026-12-14), in the slot that was Territory's (phone_layout.gd), so the
## phone keeps its nine icons; with the feature off the app says so. Drawn like the Leases app with the shared row
## (phone_row.gd). It only shows and asks; the server checks everything.
## Manage your cars from the phone: each car's name, plate and where it is, and its upgrades as read only facts.
## Nothing is bought here except the impound fee (`release`, the server's own payment). Getting a stored car out
## needs you at the public parking (the parking attendant, server modules/parking.gd): no remote spawn.
##
## Screens (`_mode`):
##   home    WHILE YOU WERE AWAY (the server's `notices`: a car of yours put away or towed while you were offline,
##           newest first), then your cars, each with one state from the server (`status`): OUT, TICKETED (the time
##           left to move it), STORED (at the public parking), IMPOUNDED (the release fee), the plate and where it
##           is under the name; and for an officer on duty a row to the cars parked nearby
##   car     one of your cars: where it is and what to do (the attendant, Pay and get it back, Move it), then
##           UPGRADES: what is fitted, read only
##   nearby  officer on duty: player-owned cars around you; TICKET, the time left (tap: the server refuses with the
##           time), or IMPOUND once it ran out; a car whose owner is away shows how long until it is put away (a
##           ticketed one is towed to the pound then)
##   keys*   car keys: giving a spare key to a player next to you, drawn by views/plates.gd (fill / back); the car
##           screen and home also get rows from it (car_rows, home_rows), feature car_keys
## The phone's back button steps back through these (loader api/phone.gd `on_back`).
##
## Requests: `vehicles` {op: state | release {node} | ticket {node} | impound {node}} (the server refuses `bring`).
## Replies: `vehicles_state` {ok, on, cars, fee, cash, officer, nearby, ticket_range, notices, away_minutes},
## `vehicles_result` {ok, reason}.
## Each car: {node, name, state, status, left, due, fee, where, plate, upgrades: [{slot, label}], ticket?}
## (docs/vehicles.md, Messages).

const APP_ID := "hood_rp_vehicles"
const MOD := "hood_rp"
const FEATURE := "vehicles"
## Game seconds per real second (game_state.gd DAY_LENGTH_SECONDS 720 for 86400).
const GAME_PER_REAL := 120
## How often the open app asks the server again (real seconds): distances and timers.
const ASK_EVERY := 3.0
const REDRAW_EVERY := 1.0
## Chips, as in the Leases app.
const CHIP_GOOD := Color(0.36, 0.86, 0.46)
const CHIP_BAD := Color(0.86, 0.33, 0.30)
const CHIP_YELLOW := Color(0.98, 0.80, 0.16)
const CHIP_WHITE := Color(0.93, 0.92, 0.86)
const CHIP_GREY := Color(0.45, 0.45, 0.42)

var _Row: GDScript
var hood
var net: Node
var _pages: Array[Dictionary] = []   # {page, ui, list, status, title} per built phone
var _state := {}                     # last vehicles_state
var _state_ms := 0                   # Time.get_ticks_msec() when it came, to count timers down
var _mode := "home"
var _node := ""                      # the car shown in "car"
var _status := ""
var _ask_left := 0.0
var _redraw_left := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	var added: bool = hood.phone.add_app({"id": APP_ID, "label": "Vehicles", "glyph": &"car", "build": _build,
		"on_open": _on_open, "on_back": _on_back}, MOD)
	if not added:
		hood.log_info("the phone can't take apps in this game version: no Vehicles app", MOD)
		return
	net.active_changed.connect(func(_on: bool) -> void:
		_state = {}
		_mode = "home"
		_status = ""
		_refresh())
	net.shared_changed.connect(func(key: String, _v: Variant) -> void:
		if key == "features":
			_refresh())
	net.on("vehicles_state", _on_state)
	net.on("vehicles_result", _on_result)
	Engine.set_meta(&"hood_rp_vehicles", self)


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_vehicles") and Engine.get_meta(&"hood_rp_vehicles") == self:
		Engine.remove_meta(&"hood_rp_vehicles")


func _process(delta: float) -> void:
	if not _visible():
		return
	_ask_left -= delta
	if _ask_left <= 0.0:
		_ask_left = ASK_EVERY
		_ask()
	_redraw_left -= delta
	if _redraw_left <= 0.0:
		_redraw_left = REDRAW_EVERY
		_refresh()


func _enabled() -> bool:
	return net.active and net.feature_on(FEATURE)


func _visible() -> bool:
	for entry: Dictionary in _pages:
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return true
	return false


func _ask() -> void:
	if _enabled():
		net.request("vehicles", {"op": "state"})


# ------------------------------------------------------------------ phone hooks

func _build(page: VBoxContainer, ui) -> void:
	var title: Control = ui.title("VEHICLES")
	page.add_child(title)
	var status: Label = ui.phone._mono_label("", 13, PhoneWindow.FG)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(ui.padded(status, 10, 0, 10, 6))
	var list: VBoxContainer = _Row.list(ui, page)
	page.add_child(_Row.back_hint(ui))
	var entry := {"page": page, "ui": ui, "list": list, "status": status, "title": title.get_child(0)}
	_pages.append(entry)
	_fill(entry)


func _on_open(_page: Control, _phone) -> void:
	_mode = "home"
	_status = ""
	_ask_left = ASK_EVERY
	if _enabled() and not net.request("vehicles", {"op": "state"}):
		_status = hood.t("Not connected to an RP server.")
	_refresh()


func _on_back(_page: Control, _phone) -> bool:
	if _mode == "home":
		return false
	_mode = "car" if _mode.begins_with("keys") else "home"   # a car keys screen steps back to its car
	_status = ""
	_refresh()
	return true


func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	_state = data
	_state_ms = Time.get_ticks_msec()
	if _mode == "nearby" and not bool(_state.get("officer", false)):
		_mode = "home"
	_refresh()


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var ok := bool((data as Dictionary).get("ok", false))
	_status = String((data as Dictionary).get("reason", ""))
	hood.ui.toast(_status, 1 if ok else 2)   # 1 good, 2 warn
	_refresh()


# ------------------------------------------------------------------ drawing

func _refresh() -> void:
	_pages = _pages.filter(func(entry: Dictionary) -> bool: return is_instance_valid(entry["page"]))
	for entry: Dictionary in _pages:
		_fill(entry)


func _fill(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var status: Label = entry["status"]
	var title: Label = entry["title"]
	title.text = "VEHICLES"
	if not net.active:
		status.text = hood.t("Vehicles work on HOOD RP servers only.")
		return
	if not net.feature_on(FEATURE) or not bool(_state.get("on", true)):
		status.text = hood.t("Vehicle storage is off on this server.")
		return
	if _state.is_empty():
		status.text = _status if _status != "" else hood.t("Loading...")
		return
	match _mode:
		"car":
			_fill_car(entry)
		"nearby":
			title.text = "PARKED CARS"
			status.text = _status if _status != "" else hood.t("Cars within %d m can be ticketed.") % int(_state.get("ticket_range", 8))
			_fill_nearby(entry)
		_:
			if _mode.begins_with("keys") and _plates_view() != null:   # car keys screens (views/plates.gd)
				status.text = _status
				_plates_view().call(&"fill", entry, _mode)
				return
			status.text = _status if _status != "" else hood.t("Your cars.")
			_fill_home(entry)


func _fill_home(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	if bool(_state.get("officer", false)):
		var nearby: Array = _state.get("nearby", [])
		list.add_child(_Row.section(ui, hood.t("PATROL"), hood.t("Ticket or tow badly parked cars near you.")))
		list.add_child(_Row.make(ui, &"vest", hood.t("Parked cars nearby"), hood.t("Tickets and impounds"),
			"%d" % nearby.size(), CHIP_WHITE, _go.bind("nearby", "")))
	var notices: Array = _state.get("notices", []) if _state.get("notices") is Array else []
	if not notices.is_empty():
		list.add_child(_Row.section(ui, hood.t("WHILE YOU WERE AWAY"),
			hood.t("What happened to your cars while you were offline.")))
		for n: Variant in notices:
			if not n is Dictionary:
				continue
			var kind := String((n as Dictionary).get("kind", "info"))
			list.add_child(_Row.make(ui, &"car", hood.t("Towed") if kind == "bad" else hood.t("Put away"),
				String((n as Dictionary).get("text", "")), _ago(int((n as Dictionary).get("at", 0))),
				CHIP_BAD if kind == "bad" else CHIP_GREY, Callable()))
	if _plates_view() != null:   # cars you hold a spare key to (views/plates.gd)
		_plates_view().call(&"home_rows", ui, list)
	var cars: Array = _state.get("cars", [])
	list.add_child(_Row.section(ui, hood.t("YOUR CARS"),
		hood.t("Tap a car to see where it is, its upgrades, its ticket or the pound.")))
	if cars.is_empty():
		list.add_child(_Row.make(ui, &"car", hood.t("No cars"), hood.t("Cars you buy show up here."), "-", CHIP_GREY,
			Callable()))
		return
	for car: Dictionary in cars:
		var chip := _car_chip(car)
		list.add_child(_Row.make(ui, &"car", String(car.get("name", "Car")), _car_line(car), chip["text"],
			chip["color"], _go.bind("car", String(car.get("node", "")))))


func _fill_car(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var status: Label = entry["status"]
	var car := _my_car(_node)
	if car.is_empty():
		_mode = "home"
		_fill(entry)
		return
	(entry["title"] as Label).text = String(car.get("name", "Car")).to_upper()
	status.text = _status if _status != "" else _car_line(car)
	var chip := _car_chip(car)
	list.add_child(_Row.make(ui, &"car", String(car.get("name", "Car")), _car_line(car), chip["text"], chip["color"],
		Callable()))
	match String(car.get("state", "")):
		"stored":   # no remote spawn: the attendant brings it out, you have to be there
			list.add_child(_Row.make(ui, &"garage", hood.t("Get it at the public parking"),
				hood.t("The parking attendant on Deck Street brings it round"), hood.t("GO THERE"), CHIP_GREY,
				Callable()))
		"impounded":
			var fee := int(car.get("fee", 0))
			var cash := int(_state.get("cash", 0))
			list.add_child(_Row.make(ui, &"cash", hood.t("Pay and get it back"),
				hood.t("You have %s in cash") % _money(cash), _money(fee), CHIP_GOOD if cash >= fee else CHIP_BAD,
				_send.bind("release", _node)))
		_:
			if car.has("ticket"):
				list.add_child(_Row.make(ui, &"map", hood.t("Move it"),
					hood.t("A ticketed car that is moved is cleared"), "-", CHIP_GREY, Callable()))
	if _plates_view() != null:   # plate, lock, stolen report, spare keys (views/plates.gd)
		_plates_view().call(&"car_rows", ui, list, _node)
	_upgrade_rows(ui, list, car)


## UPGRADES: what is fitted to the car (the server names them from the game's mod catalog). Facts only: nothing is
## bought or changed here.
func _upgrade_rows(ui, list: VBoxContainer, car: Dictionary) -> void:
	var ups: Array = car.get("upgrades", []) if car.get("upgrades") is Array else []
	list.add_child(_Row.section(ui, hood.t("UPGRADES"), hood.t("What is fitted to it. Change them at a tuning shop.")))
	if ups.is_empty():
		list.add_child(_Row.make(ui, &"wrench", hood.t("Stock"), hood.t("No upgrades fitted"), "-", CHIP_GREY,
			Callable()))
		return
	for up: Variant in ups:
		if up is Dictionary:
			list.add_child(_Row.make(ui, &"wrench", String((up as Dictionary).get("slot", "")).capitalize(),
				String((up as Dictionary).get("label", "")), hood.t("FITTED"), CHIP_WHITE, Callable()))


func _fill_nearby(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var nearby: Array = _state.get("nearby", [])
	if nearby.is_empty():
		list.add_child(_Row.make(ui, &"car", hood.t("No player cars here"), hood.t("Walk up to a parked car."), "-",
			CHIP_GREY, Callable()))
		return
	var reach := float(_state.get("ticket_range", 8.0))
	for car: Dictionary in nearby:
		var node := String(car.get("node", ""))
		var sub := "%s, %.0f m" % [String(car.get("owner", "")), float(car.get("distance", 0.0))]
		if car.has("away"):   # the owner is offline: put away (or towed, if ticketed) when this runs out
			var away := maxi(int(car["away"]) - int((Time.get_ticks_msec() - _state_ms) / 1000), 0)
			sub += hood.t(", owner away: %d:%02d left") % [away / 60, away % 60]
		var text: String = hood.t("TICKET")
		var color := CHIP_YELLOW
		var press := _send.bind("ticket", node)
		if bool(car.get("mine", false)):
			text = hood.t("YOURS")
			color = CHIP_GREY
			press = Callable()
		elif car.has("ticket"):
			var t: Dictionary = car["ticket"]
			if bool(t.get("due", false)) or _left(t) <= 0:
				text = hood.t("IMPOUND")
				color = CHIP_BAD
				press = _send.bind("impound", node)
			else:
				text = _clock(_left(t))
				color = CHIP_WHITE
				press = _send.bind("impound", node)   # the server says how long is left
		elif bool(car.get("off_street", false)):
			text = hood.t("PARKED")
			color = CHIP_GREY
			press = Callable()
		elif bool(car.get("occupied", false)):
			text = hood.t("IN USE")
			color = CHIP_GREY
			press = Callable()
		if press.is_valid() and float(car.get("distance", 0.0)) > reach:
			color = CHIP_GREY   # still pressable: the server says how much closer
		list.add_child(_Row.make(ui, &"car", String(car.get("name", "Car")), sub, text, color, press))


## The one state the server gives each car: out | stored | ticketed | impounded (`status`; an older server only sends
## `state` and `ticket`, read the same way).
func _status_of(car: Dictionary) -> String:
	var status := String(car.get("status", ""))
	if status != "":
		return status
	if String(car.get("state", "")) == "out" and car.has("ticket"):
		return "ticketed"
	return String(car.get("state", "out"))


## Game seconds left on the car's ticket, counted down since the state came; 0 once it ran out.
func _ticket_left(car: Dictionary) -> int:
	if bool(car.get("due", false)):
		return 0
	var t: Variant = car.get("ticket")
	if t is Dictionary:
		return 0 if bool((t as Dictionary).get("due", false)) else maxi(_left(t), 0)
	return maxi(_left({"left": int(car.get("left", 0))}), 0)


func _car_chip(car: Dictionary) -> Dictionary:
	match _status_of(car):
		"stored":
			return {"text": hood.t("STORED"), "color": CHIP_GREY}
		"impounded":
			return {"text": hood.t("IMPOUNDED"), "color": CHIP_BAD}
		"ticketed":
			return {"text": hood.t("TICKETED"), "color": CHIP_YELLOW if _ticket_left(car) > 0 else CHIP_BAD}
	return {"text": hood.t("OUT"), "color": CHIP_WHITE}


## The line under the car's name: its plate, then where it is, with the fee and the time left where they apply.
func _car_line(car: Dictionary) -> String:
	var plate := String(car.get("plate", ""))
	var where := _where_line(car)
	return (plate + ". " + where) if plate != "" else where


func _where_line(car: Dictionary) -> String:
	match _status_of(car):
		"stored":
			var where := String(car.get("where", ""))
			if where != "":
				return hood.t("Parked in the public parking (from %s)") % where
			return hood.t("Parked in the public parking")
		"impounded":
			var fee := int(car.get("fee", 0))
			var cash := int(_state.get("cash", 0))
			if cash >= fee:
				return hood.t("In the pound. Release fee %s") % _money(fee)
			return hood.t("In the pound. Release fee %s, you have %s") % [_money(fee), _money(cash)]
		"ticketed":
			var left := _ticket_left(car)
			if left <= 0:
				return hood.t("Ticket ran out: it can be impounded (%s fee)") % _money(int(_state.get("fee", 0)))
			return hood.t("Ticket: move it within %s") % _clock(left)
	return hood.t("Out in the city")


# ------------------------------------------------------------------ actions and helpers

func _go(mode: String, node: String) -> void:
	_mode = mode
	_node = node
	_status = ""
	_ask()
	_refresh()


func _send(op: String, node: String) -> void:
	if not net.request("vehicles", {"op": op, "node": node}):
		_status = hood.t("Not connected to an RP server.")
		_refresh()


## views/plates.gd (car keys), or null when it isn't loaded.
func _plates_view() -> Object:
	var v: Object = Engine.get_meta(&"hood_rp_plates") if Engine.has_meta(&"hood_rp_plates") else null
	return v if v != null and is_instance_valid(v) else null


func _my_car(node: String) -> Dictionary:
	for car: Dictionary in _state.get("cars", []):
		if String(car.get("node", "")) == node:
			return car
	return {}


## Game seconds left on a ticket, counted down since the state came.
func _left(t: Dictionary) -> int:
	var since := (Time.get_ticks_msec() - _state_ms) / 1000.0 * GAME_PER_REAL
	return int(t.get("left", 0)) - int(since)


## Game seconds as the real time they take: "2:45".
func _clock(game_seconds: int) -> String:
	var real := maxi(ceili(game_seconds / float(GAME_PER_REAL)), 0)
	return "%d:%02d" % [real / 60, real % 60]


## "5m ago", "2h ago", "1d ago" from a unix time.
func _ago(at: int) -> String:
	var s := maxi(int(Time.get_unix_time_from_system()) - at, 0)
	if s < 3600:
		return "%dm ago" % maxi(s / 60, 1)
	if s < 86400:
		return "%dh ago" % (s / 3600)
	return "%dd ago" % (s / 86400)


func _money(amount: int) -> String:
	return GameState.format_money(amount)
