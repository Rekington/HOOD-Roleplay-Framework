extends Node
## Player taxis on the phone (feature switch `taxi`; server: hood_rp_server/modules/taxi.gd, design in docs/taxi.md).
##
## There is no Taxi app (2026-12-11). This file keeps the taxi state and draws its rows, in the phone kit's look (J55,
## docs/phone_kit.md), for the two apps that show them:
##   - the driver's side is on the Taxi job's page in the Jobs app (views/jobs_levels.gd asks driver_rows): taxi
##     duty with the tick box "use my own vehicle" (ride share is part of it now), calls to take or pass on, Pick up,
##     Drop off and end or waive, the price level, the NPC fares of the shift and its earnings, and renting or
##     returning the depot cab;
##   - the rider's side is the Taxi page in the Services app (views/stats.gd asks rider_rows, and rider_line for its
##     first page): call any taxi or a listed driver by name, who is coming and how far, the fare so far, Pay / Refuse
##     at drop-off, and the free rides of new players.
## The vanilla Taxi icon is hidden on RP (views/phone_layout.gd HIDDEN_ON_RP); its slot is the Vehicles app now. Off
## RP the game's own Taxi icon and stop list are back, untouched.
## For other views: Engine.get_meta(&"hood_rp_taxi") is this node; signal `changed` fires on every new taxi_state.
##   driver_rows(ui) / rider_rows(ui) -> Array[Control]
##   rider_line() -> {title, value, colour}: the rider's own call in one line, {} without one
##   key() -> String: changes whenever what those rows show changes (both pages redraw on it)
##   ask(): ask the server for taxi_state (at most every ASK_GAP s). The apps call it while their taxi rows are on
##   screen; drawing the rows never asks (a redraw on every answer would ask forever).
## While a driver is on the way, each side sees the other on the map and compass as one of the game's own player
## markers (ui/map_window.gd MapWindow.set_peer_marker, local to this client: nobody else sees it).
##
## Requests: `taxi` {op, ...}; the server answers with an alert and `taxi_state` (modules/taxi.gd _state_for).

signal changed

const MOD := "hood_rp"
const FEATURE := "taxi"
const META := &"hood_rp_taxi"
const ASK_GAP := 3.0
## The game's taxi yellow (phone_window.gd TAXI_YELLOW), and the phone's green, red and plain white.
const YELLOW := Color(0.98, 0.80, 0.16)
const GREEN := Color(0.36, 0.86, 0.46)
const RED := Color(0.86, 0.33, 0.30)
const PLAIN := Color(0.92, 0.92, 0.86)
const PRICE_NAMES := ["Basic", "Professional", "V.I.P"]

var _Row: GDScript
var hood
var net: Node
var _state := {}                     # the server's last taxi_state
var _marked := {}                    # peer -> true: map markers this view set
var _price_pick := 0                 # the price level picked before listing (0 = the highest allowed)
var _asked_ms := -100000


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	net.active_changed.connect(func(_on: bool) -> void:
		_state = {}
		_asked_ms = -100000
		_clear_markers()
		changed.emit())
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features":
			if not net.feature_on(FEATURE):
				_state = {}
				_clear_markers()
			_asked_ms = -100000
			changed.emit())
	net.on("taxi_state", func(data: Variant) -> void:
		if data is Dictionary:
			_state = data
			_update_markers()
			changed.emit())


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ for other views

## Asks for taxi_state, at most every ASK_GAP seconds (the apps call it whenever they draw the taxi rows).
func ask() -> void:
	if not net.active or not net.feature_on(FEATURE):
		return
	var now: int = Time.get_ticks_msec()
	if now - _asked_ms < int(ASK_GAP * 1000.0):
		return
	_asked_ms = now
	_send("state")


## Taxi tier rows are replaced by Go on duty (the server's one_duty).
func one_duty() -> bool:
	return bool(_state.get("one_duty", false))


## Is the driver on taxi duty now (views/jobs_levels.gd opens the Jobs app on the duty job)?
func on_duty() -> bool:
	return String(_state.get("duty", "")) != ""


## Changes whenever the rows would: the server's state, the price picked, the switch.
func key() -> String:
	return "%s|%s|%s|%s" % [str(net.active), str(net.feature_on(FEATURE)), str(_state.hash()), str(_price_pick)]


## The driver's side, for the Taxi job's page in Jobs.
func driver_rows(_ui) -> Array[Control]:
	var out: Array[Control] = []
	var why := _off_text()
	if why != "":
		out.append(_Row.head(hood.t("Taxi duty")))
		out.append(_Row.para(why))
		return out
	var ride: Dictionary = _state.get("ride", {})
	if not ride.is_empty():
		_driver_ride(out, ride)
		return out   # come off duty after the ride
	var offers: Array = _state.get("offers", []) if _state.get("offers") is Array else []
	if not offers.is_empty():
		_driver_offers(out, offers)
	if not (_state.get("call", {}) as Dictionary).is_empty():
		out.append(_Row.para(hood.t("You called a taxi yourself. Your call is in Services.")))
		return out
	var duty := String(_state.get("duty", ""))
	_driver_duty(out, duty)
	_driver_own(out)
	_driver_shift(out)
	_driver_price(out, duty)
	_driver_cab(out)
	return out


## The rider's side, for the Taxi page in Services: get a lift.
func rider_rows(_ui) -> Array[Control]:
	var out: Array[Control] = []
	var why := _off_text()
	if why != "":
		out.append(_Row.para(why))
		return out
	var mine: Dictionary = _state.get("call", {})
	if not mine.is_empty():
		_rider_call(out, mine)
		return out
	if not (_state.get("ride", {}) as Dictionary).is_empty():
		out.append(_Row.para(hood.t("You are driving a fare right now.")))
		out.append(_Row.action(hood.t("Open the taxi job"), _open_driver_page))
		return out
	_rider_idle(out, int(_state.get("drivers", 0)))
	return out


## The rider's own call in one line for the first page of Services, or {}.
func rider_line() -> Dictionary:
	if _off_text() != "":
		return {}
	var mine: Dictionary = _state.get("call", {})
	var driver := String(mine.get("driver", ""))
	match String(mine.get("state", "")):
		"waiting":
			return {"title": hood.t("Your taxi"), "value": hood.t("Calling"), "colour": YELLOW}
		"coming":
			return {"title": hood.t("%s is coming") % driver, "value": _far(int(mine.get("metres", -1))), "colour": YELLOW}
		"riding":
			return {"title": hood.t("Fare so far"), "value": _money(int(mine.get("fare_now", 0))), "colour": PLAIN}
		"paying":
			return {"title": hood.t("Pay %s") % driver, "value": _money(int(mine.get("fare", 0))), "colour": GREEN}
	return {}


# ------------------------------------------------------------------ driver rows

## Calls you could take: who and how far, then Take and Pass.
func _driver_offers(out: Array[Control], offers: Array) -> void:
	out.append(_Row.head(hood.t("Calls for you")))
	for offer: Variant in offers:
		if not offer is Dictionary:
			continue
		var id := int((offer as Dictionary).get("id", 0))
		var after := bool((offer as Dictionary).get("after_fare", false))
		out.append(_Row.row(String((offer as Dictionary).get("caller", "")), _far(int((offer as Dictionary).get("metres", -1))),
			YELLOW, Callable(), hood.t("After the fare you have") if after else ""))
		out.append(_Row.grid([
			{"id": "Take%d" % id, "title": hood.t("Take"), "colour": GREEN, "press": _send.bind("accept", {"id": id})},
			{"id": "Pass%d" % id, "title": hood.t("Pass"), "press": _send.bind("decline", {"id": id})}], {"columns": 2}))


## You are driving someone.
func _driver_ride(out: Array[Control], ride: Dictionary) -> void:
	var who := String(ride.get("caller", ""))
	out.append(_Row.head(hood.t("Your fare")))
	match String(ride.get("state", "")):
		"coming":
			out.append(_Row.row(who, _far(int(ride.get("metres", -1))), YELLOW, Callable(),
				hood.t("Drop your fare first") if bool(ride.get("after_fare", false)) else hood.t("On your map")))
			out.append(_Row.grid([
				{"id": "PickUp", "title": hood.t("Pick up"), "colour": GREEN, "press": _send.bind("pickup", {})},
				{"id": "GiveBack", "title": hood.t("Give it back"), "press": _send.bind("cancel", {})}], {"columns": 2}))
		"riding":
			out.append(_Row.row(who, _money(int(ride.get("fare_now", 0))), GREEN, Callable(),
				hood.t("%s driven") % _far(int(ride.get("driven", 0)))))
			out.append(_Row.grid([
				{"id": "DropOff", "title": hood.t("Drop off"), "colour": GREEN, "press": _send.bind("drop", {})},
				{"id": "EndRide", "title": hood.t("End, no fare"), "colour": RED, "press": _send.bind("cancel", {})}],
				{"columns": 2}))
		"paying":
			out.append(_Row.row(hood.t("%s is paying") % who, _money(int(ride.get("fare", 0))), YELLOW))
			out.append(_Row.action(hood.t("Waive the fare"), _send.bind("cancel", {}), RED))


## Go on or off duty. The server says why you can't go on (its car, licence and level rules).
func _driver_duty(out: Array[Control], duty: String) -> void:
	var away := int(_state.get("away_left", -1))
	if duty != "" and away >= 0:
		out.append(_Row.row(hood.t("Get back in your car"), "%d s" % away, RED, Callable(), hood.t("Or you lose your fares")))
	if duty != "":
		out.append(_Row.row(hood.t("Go off duty"), hood.t("On duty"), GREEN, _send.bind("duty", {"mode": ""})))
		return
	var send := func() -> void: _send("duty", {"mode": "duty", "price": _price_pick})
	out.append(_Row.row(hood.t("Go on duty"), hood.t("Off"), PhoneWindow.DIM, send, hood.t(String(_state.get("duty_why", "")))))


## The tick box. A button while it can be changed, plain text with the reason while it can't.
func _driver_own(out: Array[Control]) -> void:
	var own: Dictionary = _state.get("own", {}) if _state.get("own") is Dictionary else {}
	if own.is_empty():
		return
	var on := bool(own.get("on", false))
	var title: String = hood.t("Use my own vehicle")
	var value: String = hood.t("Yes") if on else hood.t("No")
	if not bool(own.get("can", false)):
		out.append(_Row.row(title, value, GREEN if on else PhoneWindow.DIM, Callable(), hood.t(String(own.get("why", "")))))
		return
	out.append(_Row.grid([{"id": "OwnVehicle", "title": title, "parts": [[value, GREEN if on else PhoneWindow.DIM]],
		"selected": on, "press": _send.bind("duty", {"own": not on})}], {"columns": 1}))
	out.append(_Row.para(hood.t(String(own.get("line", ""))), PhoneWindow.DIM))


## The duty job (taxi_state duty_job): the NPC fares the server runs for the driver and the shift's earnings.
func _driver_shift(out: Array[Control]) -> void:
	var dj: Dictionary = _state.get("duty_job", {}) if _state.get("duty_job") is Dictionary else {}
	var line := ""
	var colour := PLAIN
	match String(dj.get("state", "")):
		"running":
			line = hood.t("Aboard") if bool(dj.get("aboard", false)) else hood.t("Pick them up")
			var tier := String(dj.get("tier_name", ""))
			if tier != "":
				line = hood.t(tier) + ", " + line.to_lower()
			colour = GREEN
		"gap":
			line = hood.t("Next in %d s") % int(dj.get("next_in", 0))
			colour = YELLOW
		"paused":
			line = hood.t("Paused, players first")
		_:
			return
	out.append(_Row.row(hood.t("City fares"), line, colour))
	out.append(_Row.row(hood.t("Earned this shift"), _money(int(dj.get("earned_shift", 0))), GREEN))


## The price level: what players pay (the meter times x1, x1.5 or x2), up to the driver's own level. A press steps to
## the next level; while listed it is sent at once, before listing it goes with the duty button.
func _driver_price(out: Array[Control], duty: String) -> void:
	var top := clampi(int(_state.get("max_price", 1)), 1, 3)
	var now := _current_price(duty, top)
	var mults: Array = _state.get("price_mult", [1.0, 1.5, 2.0]) if _state.get("price_mult") is Array else [1.0, 1.5, 2.0]
	var mult := float(mults[now - 1]) if mults.size() == 3 else 1.0
	out.append(_Row.row(hood.t("Price level"), "%s, x%s" % [hood.t(_price_name(now)), _mult_text(mult)],
		YELLOW if top > 1 else PhoneWindow.DIM, _next_price.bind(duty, top) if top > 1 else Callable()))


## The depot cab: rent one at the Cab depot for a deposit, return it there for the deposit back. The server sends
## why a press can't go through now (why); the row stays pressable so it can say so again.
func _driver_cab(out: Array[Control]) -> void:
	var cab: Dictionary = _state.get("cab", {}) if _state.get("cab") is Dictionary else {}
	if not bool(cab.get("open", false)):
		return
	var why := hood.t(String(cab.get("why", ""))) as String
	var rented := bool(cab.get("out", false))
	out.append(_Row.row(hood.t("Return the depot cab") if rented else hood.t("Rent a depot cab"),
		_money(int(cab.get("deposit", 0))), PhoneWindow.DIM if why != "" else (GREEN if rented else YELLOW),
		_send.bind("return" if rented else "rent", {}),
		why if why != "" else hood.t("Deposit, back if it returns in one piece")))


func _current_price(duty: String, top: int) -> int:
	if duty != "" and int(_state.get("price", 0)) > 0:
		return clampi(int(_state["price"]), 1, top)
	return clampi(_price_pick if _price_pick > 0 else top, 1, top)


func _next_price(duty: String, top: int) -> void:
	var next := _current_price(duty, top) % top + 1
	_price_pick = next
	if duty != "":
		_send("duty", {"mode": duty, "price": next})
	else:
		changed.emit()


# ------------------------------------------------------------------ rider rows

## Nothing going on: call any taxi, or a listed driver by name; the fares or the free rides.
func _rider_idle(out: Array[Control], drivers: int) -> void:
	if drivers > 0:
		out.append(_Row.action(hood.t("Call any taxi"), _send.bind("call", {}), YELLOW))
	else:
		out.append(_Row.para(hood.t("No taxi drivers on duty. Try again later.")))
	if bool(_state.get("free_rides", false)):
		out.append(_Row.row(hood.t("Fare"), hood.t("Free"), GREEN, Callable(), hood.t("New in the city: the city pays")))
	else:
		out.append(_Row.row(hood.t("Fare"), hood.t("%s + %s a metre") % [_money(int(_state.get("base_fare", 25))),
			"$%.2f" % float(_state.get("per_metre", 0.6))], PLAIN, Callable(), hood.t("Cash, at drop-off")))
	var list: Array = _state.get("list", []) if _state.get("list") is Array else []
	if not list.is_empty():
		out.append(_Row.head(hood.t("Call a driver")))
	for d: Variant in list:
		if not d is Dictionary:
			continue
		var busy := bool((d as Dictionary).get("busy", false))
		out.append(_Row.row(String(d.get("name", "")), hood.t("Busy") if busy else _far(int(d.get("metres", -1))),
			PhoneWindow.DIM if busy else YELLOW,
			Callable() if busy else _send.bind("call", {"driver_peer": int(d.get("peer", 0))}),
			hood.t("Level %d, %s prices") % [int(d.get("level", 1)), hood.t(_price_name(int(d.get("price", 1))))]))


## You called a taxi.
func _rider_call(out: Array[Control], mine: Dictionary) -> void:
	var driver := String(mine.get("driver", ""))
	match String(mine.get("state", "")):
		"waiting":
			out.append(_Row.row(hood.t("Calling a taxi"), hood.t("Waiting"), YELLOW, Callable(), hood.t("Your driver answers on their phone")
				if bool(mine.get("direct", false)) else hood.t("The first driver to accept comes")))
			out.append(_Row.action(hood.t("Cancel the call"), _send.bind("cancel", {}), RED))
		"coming":
			out.append(_Row.row(hood.t("%s is coming") % driver, _far(int(mine.get("metres", -1))), YELLOW, Callable(),
				hood.t("Drops a fare first") if bool(mine.get("after_fare", false)) else hood.t("On your map")))
			out.append(_Row.action(hood.t("Cancel the taxi"), _send.bind("cancel", {}), RED))
		"riding":
			out.append(_Row.row(hood.t("Driver"), driver))
			out.append(_Row.row(hood.t("Fare so far"), _money(int(mine.get("fare_now", 0))), YELLOW, Callable(),
				hood.t("%s driven, paid at drop-off") % _far(int(mine.get("driven", 0)))))
		"paying":
			out.append(_Row.row(hood.t("Fare to %s") % driver, _money(int(mine.get("fare", 0))), GREEN, Callable(),
				hood.t("The city pays your driver") if bool(mine.get("free", false))
					else hood.t("From your pocket cash. Refusing goes on the log")))
			out.append(_Row.grid([
				{"id": "Pay", "title": hood.t("Pay"), "colour": GREEN, "press": _send.bind("pay", {})},
				{"id": "Refuse", "title": hood.t("Refuse"), "colour": RED, "press": _send.bind("refuse", {})}], {"columns": 2}))


## The Taxi job's page in Jobs (views/jobs_levels.gd open_page).
func _open_driver_page() -> void:
	var jobs: Object = Engine.get_meta(&"hood_rp_jobs") if Engine.has_meta(&"hood_rp_jobs") else null
	if jobs != null and jobs.has_method(&"open_page"):
		jobs.call(&"open_page", "taxi")
	else:
		hood.ui.toast(hood.t("Open Jobs, then the taxi job."), 0)


# ------------------------------------------------------------------ helpers

## Why there are no taxi rows ("" when there are).
func _off_text() -> String:
	if not net.active or not net.feature_on(FEATURE):
		return hood.t("Player taxis are switched off on this server.")
	if _state.is_empty():
		return hood.t("Connecting...")
	if not bool(_state.get("on", false)):
		return hood.t("Player taxis are switched off on this server.")
	return ""


func _send(op: String, data: Dictionary = {}) -> void:
	var out := data.duplicate()
	out["op"] = op
	net.request("taxi", out)


func _price_name(level: int) -> String:
	return PRICE_NAMES[clampi(level, 1, 3) - 1]


func _mult_text(mult: float) -> String:
	return ("%d" % int(mult)) if is_equal_approx(mult, roundf(mult)) else ("%.2f" % mult).rstrip("0")


func _money(amount: int) -> String:
	return "$%d" % amount


func _far(metres: int) -> String:
	if metres < 0:
		return hood.t("somewhere")
	return "%d m" % metres if metres < 1000 else "%.1f km" % (metres / 1000.0)


# ------------------------------------------------------------------ map markers

## Show the other side of a ride on the map: the caller sees their driver coming, the driver sees the caller. Uses
## the game's player markers (MapWindow.set_peer_marker), set only on this client. Cleared once the two are together.
func _update_markers() -> void:
	var want := {}   # peer -> Vector3
	var mine: Dictionary = _state.get("call", {})
	var ride: Dictionary = _state.get("ride", {})
	if String(mine.get("state", "")) == "coming" and mine.get("driver_at") is Array:
		want[int(mine.get("driver_peer", 0))] = _vec(mine["driver_at"])
	if String(ride.get("state", "")) == "coming" and ride.get("caller_at") is Array:
		want[int(ride.get("caller_peer", 0))] = _vec(ride["caller_at"])
	for peer: int in _marked.keys():
		if not want.has(peer):
			MapWindow.set_peer_marker(peer, Vector3.ZERO)
			_marked.erase(peer)
	for peer: int in want:
		if peer > 0 and want[peer] != Vector3.ZERO:
			MapWindow.set_peer_marker(peer, want[peer])
			_marked[peer] = true


func _clear_markers() -> void:
	for peer: int in _marked:
		MapWindow.set_peer_marker(peer, Vector3.ZERO)
	_marked.clear()


func _vec(xyz: Array) -> Vector3:
	if xyz.size() < 3:
		return Vector3.ZERO
	return Vector3(float(xyz[0]), float(xyz[1]), float(xyz[2]))
