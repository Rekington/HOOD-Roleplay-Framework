extends Node
## Vehicles on the in-game phone (feature switch `vehicles`; server: hood_rp_server modules/vehicles.gd, design in
## docs/vehicles.md). Its own icon since J3 (2026-12-14), in the slot that was Territory's (phone_layout.gd), so the
## phone keeps its nine icons; with the feature off the app says so. On the phone kit since J55 (docs/phone_kit.md).
## It only shows and asks; the server checks everything.
## Manage your cars from the phone: each car's name, plate and where it is, and its upgrades as read only facts.
## Nothing is paid here except the impound fee (`release`, the server's own payment) and the car keys' own prices
## (views/plates.gd). Getting a stored car out needs you at the public parking (the parking attendant, server
## modules/parking.gd): no remote spawn.
##
## Screens (`_mode`):
## A car out says where it was left, never where it is (J97): Stolen only once the server says its owner found out.
##   home      for an officer on duty the parked cars nearby; a stolen car to report; "While you were away"; your cars,
##             each with one state from the server (`status`): Out, Ticketed, Stored, Impounded, Stolen, with the plate
##             and where it is under the name; then the keys you hold to other cars. More than CARS_FLAT cars: one row
##             per place (GROUPS) that opens its cars
##   cars      the cars of one place (`_group`)
##   away      the server's `notices`: a car of yours put away or towed while you were offline, newest first
##   car       one of your cars: where it is and what to do (the attendant, Pay and get it back, Move it), its doors,
##             the stolen report, and buttons to its upgrades, plates and keys
##   upgrades  what is fitted, read only
##   gadgets   what changed with remote locks and trackers (parts/car_gadgets.gd news_rows), told once: home has a row
##             for it while the state says `gadget_news`
##   nearby    officer on duty: player-owned cars around you; Ticket, the time left (tap: the server refuses with the
##             time), or Impound once it ran out; a car whose owner is away shows how long until it is put away (a
##             ticketed one is towed to the pound then)
##   keys*     car keys and plates, drawn by views/plates.gd (car_screen, car_title, back), feature car_keys; the car
##             screen and home also get rows from it (car_rows, car_buttons, stolen_rows, home_rows)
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
## Up to this many cars stand in one list; more are split by place.
const CARS_FLAT := 6
## The places, in order: group -> name. A car's group is its `state`.
const GROUPS := {"out": "Out in the city", "stored": "At the public parking", "impounded": "In the pound"}
const GOOD := Color(0.36, 0.86, 0.46)
const BAD := Color(0.86, 0.33, 0.30)
const YELLOW := Color(0.98, 0.80, 0.16)
const WHITE := Color(0.92, 0.92, 0.86)
## What a drawn row says (see refill).
const KEY := &"hood_rp_row_key"

var _Row: GDScript
var hood
var net: Node
var _pages: Array[Dictionary] = []   # {page, list, head, screen} per built phone
var _state := {}                     # last vehicles_state
var _state_ms := 0                   # Time.get_ticks_msec() when it came, to count timers down
var _mode := "home"
var _node := ""                      # the car shown in "car" and the screens under it
var _group := ""                     # the place shown in "cars"; Back from a car goes there, "" = home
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
		_group = ""
		_status = ""
		_refresh())
	net.shared_changed.connect(func(key: String, _v: Variant) -> void:
		if key == "features":
			_refresh())
	net.on("vehicles_state", _on_state)
	net.on("vehicles_result", _on_result)
	Engine.set_meta(&"hood_rp_vehicles", self)
	_add_to_search.call_deferred()   # views/phone_search.gd loads after this view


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
	var head: Control = _Row.header(hood.t("Vehicles"))
	page.add_child(head)
	var list: VBoxContainer = _Row.column(_Row.list(ui, page))
	var entry := {"page": page, "list": list, "head": head, "screen": ""}
	_pages.append(entry)
	_fill(entry)


func _on_open(_page: Control, _phone) -> void:
	_mode = "home"
	_group = ""
	_status = ""
	_ask_left = ASK_EVERY
	if _enabled() and not net.request("vehicles", {"op": "state"}):
		_status = hood.t("Not connected to an RP server.")
	_refresh()


## One screen back; on the first screen the phone goes back to its icons.
func _on_back(_page: Control, _phone) -> bool:
	if _mode == "home":
		return false
	if _mode.begins_with("keys"):
		# plates.gd may be typing a plate: it stops, and says which screen is above
		_mode = String(_plates_view().call(&"back", _mode)) if _plates_view() != null else "car"
	elif _mode == "upgrades":
		_mode = "car"
	elif _mode == "car" and _group != "":
		_mode = "cars"
	else:
		_mode = "home"
	if _mode == "home":
		_group = ""
	_status = ""
	_refresh()
	return true


## The app's screens for the quick search (views/phone_search.gd): what this player has right now.
func _add_to_search() -> void:
	var search: Variant = Engine.get_meta(&"hood_rp_phone_search") if Engine.has_meta(&"hood_rp_phone_search") else null
	if search is Object and is_instance_valid(search):
		(search as Object).call(&"add_source", "vehicles", _search_rows)


func _search_rows() -> Array:
	var out: Array = []
	if not _enabled():
		return out
	if bool(_state.get("officer", false)):
		out.append({"id": "vehicles_nearby", "title": hood.t("Parked cars nearby"), "app": APP_ID,
			"words": "ticket impound tow police", "go": _open_on.bind("nearby", "")})
	if not _notices().is_empty():
		out.append({"id": "vehicles_away", "title": hood.t("While you were away"), "app": APP_ID,
			"words": "car towed put away", "go": _open_on.bind("away", "")})
	for car: Dictionary in _cars():
		out.append({"id": "vehicles_car_" + String(car.get("node", "")), "title": String(car.get("name", "Car")),
			"app": APP_ID, "words": "my car plate keys upgrades pound " + String(car.get("plate", "")),
			"go": _open_on.bind("car", String(car.get("node", "")))})
	return out


## `phone` comes first: the search calls it with the phone, the rest is bound.
func _open_on(phone, mode: String, node: String) -> void:
	var layout: Variant = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout is Object and is_instance_valid(layout):
		(layout as Object).call(&"open_app", phone, APP_ID)
		_go(mode, node)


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
	var rows := _rows(entry["page"])   # first: a car that is gone puts the mode back
	var list: VBoxContainer = entry["list"]
	refill(list, rows)
	_Row.set_header(entry["head"], _title())
	var screen := "%s/%s/%s" % [_mode, _node, _group]
	if screen != String(entry["screen"]):
		entry["screen"] = screen
		var scroll := list.get_parent().get_parent() as ScrollContainer
		if scroll != null:
			scroll.scroll_vertical = 0


## Puts `rows` into `list`, keeping every row that still says and does the same: only a row that changed (a timer, a
## distance) is made new, so the list doesn't jump and the row under the pointer stays. `rows` are used up.
## views/lease_window.gd draws with it too.
static func refill(list: Control, rows: Array) -> void:
	for i in rows.size():
		var fresh := rows[i] as Control
		var key := row_key(fresh)
		var old: Control = list.get_child(i) as Control if i < list.get_child_count() else null
		if old != null and String(old.get_meta(KEY, "")) == key:
			fresh.free()
			continue
		fresh.set_meta(KEY, key)
		if old != null:
			list.remove_child(old)
			old.queue_free()
		list.add_child(fresh)
		list.move_child(fresh, i)
	while list.get_child_count() > rows.size():
		var extra := list.get_child(-1)
		list.remove_child(extra)
		extra.queue_free()


## Everything a row shows and does, as one text.
static func row_key(row: Control) -> String:
	var nodes: Array = [row]
	nodes.append_array(row.find_children("*", "", true, false))
	var out := PackedStringArray()
	for n: Node in nodes:
		out.append(n.get_class())
		if n is Label:
			out.append("%s|%s" % [(n as Label).text, (n as Label).get_theme_color(&"font_color")])
		elif n is LineEdit:
			out.append("%s|%s" % [(n as LineEdit).text, (n as LineEdit).placeholder_text])
		elif n is Button:
			out.append("%s|%s" % [(n as Button).disabled, (n as Button).custom_minimum_size])
			for link: Dictionary in (n as Button).pressed.get_connections():
				var to: Callable = link["callable"]
				out.append("%s%s" % [str(to), str(to.get_bound_arguments())])
	return "\n".join(out)


func _title() -> String:
	match _mode:
		"car":
			return String(_my_car(_node).get("name", hood.t("Vehicles")))
		"cars":
			return hood.t(String(GROUPS.get(_group, "Vehicles")))
		"away":
			return hood.t("While you were away")
		"upgrades":
			return hood.t("Upgrades")
		"nearby":
			return hood.t("Parked cars")
		"gadgets":
			return hood.t("New at Car Pimp")
	if _mode.begins_with("keys") and _plates_view() != null:
		return String(_plates_view().call(&"car_title", _mode))
	return hood.t("Vehicles")


## The rows of the screen that shows.
func _rows(page: Control) -> Array:
	if not net.active:
		return [_Row.para(hood.t("Vehicles work on HOOD RP servers only."))]
	if not net.feature_on(FEATURE) or not bool(_state.get("on", true)):
		return [_Row.para(hood.t("Vehicle storage is off on this server."))]
	if _state.is_empty():
		return [_Row.para(_status if _status != "" else hood.t("Loading..."))]
	if (_mode == "car" or _mode == "upgrades") and _my_car(_node).is_empty():
		_mode = "home"   # sold, or gone
		_group = ""
	var out: Array = []
	if _status != "":
		out.append(_Row.para(_status, YELLOW))
	match _mode:
		"car":
			out.append_array(_car_rows(_my_car(_node)))
		"cars":
			out.append_array(_car_list(_cars().filter(func(c: Dictionary) -> bool: return _group_of(c) == _group)))
		"away":
			out.append_array(_away_rows())
		"upgrades":
			out.append_array(_upgrade_rows(_my_car(_node)))
		"nearby":
			out.append_array(_nearby_rows())
		"gadgets":
			if _gadgets() != null:
				out.append_array(_gadgets().call(&"news_rows"))
		_:
			if _mode.begins_with("keys") and _plates_view() != null:   # car keys screens (views/plates.gd)
				out.append_array(_plates_view().call(&"car_screen", page, _mode))
			else:
				out.append_array(_home_rows())
	return out


func _home_rows() -> Array:
	var out: Array = []
	if bool(_state.get("officer", false)):
		out.append(_Row.row(hood.t("Parked cars nearby"), str(_nearby().size()), WHITE, _go.bind("nearby", "")))
	if bool(_state.get("gadget_news", false)) and _gadgets() != null:
		out.append(_Row.row(hood.t("New at Car Pimp"), hood.t("Read"), YELLOW, _read_news,
			hood.t("Remote locks and trackers")))
	var plates := _plates_view()
	if plates != null:   # a car of yours you saw is gone, to report
		out.append_array(plates.call(&"stolen_rows"))
	var notices := _notices()
	if not notices.is_empty():
		var towed := notices.any(func(n: Dictionary) -> bool: return String(n.get("kind", "")) == "bad")
		out.append(_Row.row(hood.t("While you were away"), str(notices.size()), BAD if towed else WHITE,
			_go.bind("away", "")))
	var cars := _cars()
	out.append(_Row.head(hood.t("Your cars")))
	if cars.is_empty():
		out.append(_Row.para(hood.t("No cars yet. Cars you buy show up here.")))
	elif cars.size() <= CARS_FLAT:
		out.append_array(_car_list(cars))
	else:
		for group: String in GROUPS:
			var count := cars.filter(func(c: Dictionary) -> bool: return _group_of(c) == group).size()
			if count > 0:
				out.append(_Row.row(hood.t(String(GROUPS[group])), str(count), BAD if group == "impounded" else WHITE,
					_open_group.bind(group)))
	if plates != null:   # cars you hold a spare key to (views/plates.gd)
		out.append_array(plates.call(&"home_rows"))
	return out


func _car_list(cars: Array) -> Array:
	var out: Array = []
	for car: Dictionary in cars:
		var chip := _car_chip(car)
		out.append(_Row.row(String(car.get("name", "Car")), chip["text"], chip["color"],
			_go.bind("car", String(car.get("node", ""))), _car_line(car)))
	if out.is_empty():
		out.append(_Row.para(hood.t("No cars here now.")))
	return out


func _away_rows() -> Array:
	var out: Array = []
	for n: Dictionary in _notices():
		var bad := String(n.get("kind", "info")) == "bad"
		out.append(_Row.row(hood.t("Towed") if bad else hood.t("Put away"), _ago(int(n.get("at", 0))),
			BAD if bad else WHITE, Callable(), String(n.get("text", ""))))
	if out.is_empty():
		out.append(_Row.para(hood.t("Nothing happened to your cars.")))
	return out


## One car: its plate, its state and where it is, what to do about it, its doors and report, then its sub screens.
func _car_rows(car: Dictionary) -> Array:
	var out: Array = []
	var chip := _car_chip(car)
	var plate := String(car.get("plate", ""))
	out.append(_Row.row(plate if plate != "" else hood.t("No plate"), chip["text"], chip["color"], Callable(),
		_where_line(car)))
	var finance: Variant = car.get("finance")
	if finance is Dictionary:   # J53: still being paid off (views/bank_app.gd has the screen to pay on)
		out.append(_finance_row(finance))
	match String(car.get("state", "")):
		"stored":   # no remote spawn: the attendant brings it out, you have to be there
			out.append(_Row.para(hood.t("Go to the public parking on Deck Street. The attendant brings it round.")))
		"impounded":
			var fee := int(car.get("fee", 0))
			var cash := int(_state.get("cash", 0))
			if fee <= 0:
				out.append(_Row.row(hood.t("Get it back"), hood.t("Free"), GOOD, _send.bind("release", _node),
					hood.t("It was stolen: no fee") if bool(car.get("theft", false)) else hood.t("No fee")))
			else:
				out.append(_Row.row(hood.t("Pay and get it back"), _money(fee), GOOD if cash >= fee else BAD,
					_send.bind("release", _node), hood.t("You have %s in cash") % _money(cash)))
		_:
			if car.has("ticket"):
				out.append(_Row.para(hood.t("Move it and the ticket is cleared.")))
	var plates := _plates_view()
	var buttons: Array = []
	if plates != null:   # its doors, plates and spare keys (views/plates.gd)
		out.append_array(plates.call(&"door_rows", _node))
		buttons.append_array(plates.call(&"car_buttons", _node))
	if _gadgets() != null:   # its tracker, with Show on map (parts/car_gadgets.gd)
		out.append_array(_gadgets().call(&"car_rows", car))
	var fitted := _upgrades(car).size()
	buttons.append({"id": "Upgrades", "title": hood.t("Upgrades"), "press": _go.bind("upgrades", _node),
		"parts": [[str(fitted) if fitted > 0 else hood.t("Stock"), WHITE if fitted > 0 else PhoneWindow.DIM]]})
	out.append(_Row.grid(buttons))
	if plates != null:   # driven without a key, the stolen report
		out.append_array(plates.call(&"car_rows", _node))
	return out


## What is owed on a car bought on finance, and what happens next (server car_finance.gd car_note).
func _finance_row(note: Dictionary) -> Control:
	var minutes := int(note.get("minutes", 0))
	var line: String = hood.t("Next payment in %d min, in Economy") % minutes
	var colour := WHITE
	match String(note.get("stage", "")):
		"due":
			line = hood.t("Pay within %d min, in Economy") % minutes
		"late":
			line = hood.t("Late. Pay within %d min, in Economy") % minutes
			colour = BAD
		"take":
			line = hood.t("The bank is coming for it. Pay in Economy")
			colour = BAD
		"held":
			line = hood.t("The bank sells it in %d min") % minutes
			colour = BAD
	return _Row.row(hood.t("Still owed"), _money(int(note.get("owed", 0))), colour, Callable(), line)


func _upgrades(car: Dictionary) -> Array:
	var ups: Array = car.get("upgrades", []) if car.get("upgrades") is Array else []
	return ups.filter(func(up: Variant) -> bool: return up is Dictionary)


## What is fitted to the car (the server names them from the game's mod catalog). Facts only: nothing is bought or
## changed here.
func _upgrade_rows(car: Dictionary) -> Array:
	var ups := _upgrades(car)
	var out: Array = [_Row.para(hood.t("No upgrades fitted.") if ups.is_empty() else String(car.get("name", "Car")))]
	for up: Dictionary in ups:
		out.append(_Row.row(String(up.get("slot", "")).capitalize(), String(up.get("label", ""))))
	out.append(_Row.para(hood.t("Change them at Car Pimp."), PhoneWindow.DIM))
	return out


func _nearby_rows() -> Array:
	var reach := float(_state.get("ticket_range", 8.0))
	var out: Array = [_Row.para(hood.t("Cars within %d m can be ticketed.") % int(reach))]
	for car: Dictionary in _nearby():
		var node := String(car.get("node", ""))
		var sub := "%s, %.0f m" % [String(car.get("owner", "")), float(car.get("distance", 0.0))]
		if car.has("away"):   # the owner is offline: put away (or towed, if ticketed) when this runs out
			var away := maxi(int(car["away"]) - int((Time.get_ticks_msec() - _state_ms) / 1000), 0)
			sub += hood.t(", owner away: %d:%02d left") % [away / 60, away % 60]
		var text: String = hood.t("Ticket")
		var color := YELLOW
		var press := _send.bind("ticket", node)
		if bool(car.get("mine", false)):
			text = hood.t("Yours")
			press = Callable()
		elif car.has("ticket"):
			var t: Dictionary = car["ticket"]
			press = _send.bind("impound", node)
			if bool(t.get("due", false)) or _left(t) <= 0:
				text = hood.t("Impound")
				color = BAD
			else:
				text = _clock(_left(t))   # pressable: the server says how long is left
				color = WHITE
		elif bool(car.get("off_street", false)):
			text = hood.t("Parked")
			press = Callable()
		elif bool(car.get("occupied", false)):
			text = hood.t("In use")
			press = Callable()
		if not press.is_valid() or float(car.get("distance", 0.0)) > reach:
			color = PhoneWindow.DIM   # too far is still pressable: the server says how much closer
		out.append(_Row.row(String(car.get("name", "Car")), text, color, press, sub))
	if out.size() == 1:
		out.append(_Row.para(hood.t("No player cars here. Walk up to a parked car.")))
	return out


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
			return {"text": hood.t("Stored"), "color": PhoneWindow.DIM}
		"impounded":
			return {"text": hood.t("Impounded"), "color": BAD}
		"stolen":
			return {"text": hood.t("Stolen"), "color": BAD}
		"ticketed":
			return {"text": hood.t("Ticketed"), "color": YELLOW if _ticket_left(car) > 0 else BAD}
	return {"text": hood.t("Out"), "color": WHITE}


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
			if fee <= 0:
				return hood.t("In the pound. Free to collect")
			if cash >= fee:
				return hood.t("In the pound. Release fee %s") % _money(fee)
			return hood.t("In the pound. Release fee %s, you have %s") % [_money(fee), _money(cash)]
		"ticketed":
			var left := _ticket_left(car)
			if left <= 0:
				return hood.t("Ticket ran out: it can be impounded (%s fee)") % _money(int(_state.get("fee", 0)))
			return hood.t("Ticket: move it within %s") % _clock(left)
	var live := String(_gadgets().call(&"live_area", String(car.get("node", "")))) if _gadgets() != null else ""
	if live != "":   # it has a tracker
		return hood.t("Live in %s") % live
	var place := String(car.get("place", ""))
	if place == "" or bool(car.get("driven", false)):
		return hood.t("Out in the city")
	return hood.t("Left in %s") % place


# ------------------------------------------------------------------ actions and helpers

func _go(mode: String, node: String) -> void:
	_mode = mode
	_node = node
	if mode == "home":
		_group = ""
	_status = ""
	_ask()
	_refresh()


func _open_group(group: String) -> void:
	_group = group
	_go("cars", "")


func _cars() -> Array:
	return _dicts("cars")


func _nearby() -> Array:
	return _dicts("nearby")


func _notices() -> Array:
	return _dicts("notices")


## A list of the last state, dictionaries only.
func _dicts(key: String) -> Array:
	var all: Array = _state.get(key, []) if _state.get(key) is Array else []
	return all.filter(func(row: Variant) -> bool: return row is Dictionary)


## The place a car is listed under (GROUPS).
static func _group_of(car: Dictionary) -> String:
	var state := String(car.get("state", "out"))
	return state if GROUPS.has(state) else "out"


func _send(op: String, node: String) -> void:
	if not net.request("vehicles", {"op": op, "node": node}):
		_status = hood.t("Not connected to an RP server.")
		_refresh()


## views/plates.gd (car keys), or null when it isn't loaded.
func _plates_view() -> Object:
	var v: Object = Engine.get_meta(&"hood_rp_plates") if Engine.has_meta(&"hood_rp_plates") else null
	return v if v != null and is_instance_valid(v) else null


## parts/car_gadgets.gd (remote locks and trackers), or null when it isn't loaded.
func _gadgets() -> Object:
	var v: Object = Engine.get_meta(&"hood_rp_car_gadgets") if Engine.has_meta(&"hood_rp_car_gadgets") else null
	return v if v != null and is_instance_valid(v) else null


func _read_news() -> void:
	_gadgets().call(&"read_news")
	_go("gadgets", "")


func _my_car(node: String) -> Dictionary:
	for car: Dictionary in _cars():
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
