extends Node
## Player taxis on the phone (feature switch `taxi`; server: hood_rp_server/modules/taxi.gd, design in docs/taxi.md).
##
## 2026-12-11: there is no Taxi app any more. Its rows moved to where they belong, and this file keeps the taxi state
## and draws those rows for the two apps that show them:
##   - the driver's side is on the Taxi job's page in the Jobs app (views/jobs_levels.gd asks driver_rows): taxi
##     duty and ride share, calls to take or pass on, Pick up, Drop off and end or waive, the price level, the NPC
##     fares of the shift and its earnings, and renting or returning the depot cab;
##   - the rider's side is in the Services app, a government service now (views/stats.gd asks rider_rows): call any
##     taxi or a listed driver by name, who is coming and how far, the fare so far, Pay / Refuse at drop-off, and
##     the free rides of new players.
## The vanilla Taxi icon is hidden on RP (views/phone_layout.gd HIDDEN_ON_RP); its slot is the Vehicles app now. Off
## RP the game's own Taxi icon and stop list are back, untouched.
## For other views: Engine.get_meta(&"hood_rp_taxi") is this node; signal `changed` fires on every new taxi_state.
##   driver_rows(ui) / rider_rows(ui) -> Array[Control] (a section heading with its line of context, then the rows)
##   key() -> String: changes whenever what those rows show changes (the Jobs page redraws on it)
##   ask(): ask the server for taxi_state (at most every ASK_GAP s). The apps call it while their taxi rows are on
##   screen; drawing the rows never asks (a redraw on every answer would ask forever).
## While a driver is on the way, each side sees the other on the map and compass as one of the game's own player
## markers (ui/map_window.gd MapWindow.set_peer_marker, local to this client: nobody else sees it).
##
## Requests: `taxi` {op, ...} (ops unchanged); the server answers with an alert and `taxi_state` (modules/taxi.gd
## _state_for).

signal changed

const MOD := "hood_rp"
const FEATURE := "taxi"
const META := &"hood_rp_taxi"
const ASK_GAP := 3.0
## Chips: the game's taxi yellow (phone_window.gd TAXI_YELLOW), and the Leases app's green, red and grey.
const CHIP_TAXI := Color(0.98, 0.80, 0.16)
const CHIP_GO := Color(0.36, 0.86, 0.46)
const CHIP_STOP := Color(0.86, 0.33, 0.30)
const CHIP_INFO := Color(0.93, 0.92, 0.86)
const CHIP_OFF := Color(0.45, 0.45, 0.42)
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


## Taxi tier rows are replaced by GO ON DUTY (the server's one_duty).
func one_duty() -> bool:
	return bool(_state.get("one_duty", false))


## Is the driver on taxi duty or ride share now (views/jobs_levels.gd opens the Jobs app on the duty job)?
func on_duty() -> bool:
	return String(_state.get("duty", "")) != ""


## Changes whenever the rows would: the server's state, the price picked, the switch.
func key() -> String:
	return "%s|%s|%s|%s" % [str(net.active), str(net.feature_on(FEATURE)), str(_state.hash()), str(_price_pick)]


## The driver's side, for the Taxi job's page in Jobs.
func driver_rows(ui) -> Array[Control]:
	var out: Array[Control] = []
	var why := _off_text()
	if why != "":
		out.append(_head(ui, "TAXI DUTY", "Take player calls with your taxi."))
		out.append(_row(ui, &"taxi", hood.t("Player taxis"), why, hood.t("OFF"), CHIP_OFF))
		return out
	var mine: Dictionary = _state.get("call", {})
	var ride: Dictionary = _state.get("ride", {})
	if not ride.is_empty():
		out.append(_head(ui, "YOUR FARE", _ride_line(ride)))
		_driver_ride(ui, out, ride)
		return out   # come off duty after the ride
	var duty := String(_state.get("duty", ""))
	var offers: Array = _state.get("offers", []) if _state.get("offers") is Array else []
	if not offers.is_empty():
		out.append(_head(ui, "CALLS FOR YOU", "Someone needs a ride. Take it, or pass it to another driver."))
		_driver_offers(ui, out, offers)
	if not mine.is_empty():
		out.append(_head(ui, "TAXI DUTY", "You called a taxi yourself. Your call is in Services."))
		return out
	var duty_line: String = hood.t("Waiting for calls. They ring your phone and show here.") if duty != "" \
		else hood.t("Go on duty to take player calls. Riders pay the meter at drop-off.")
	out.append(_head(ui, "TAXI DUTY", duty_line))
	_driver_duty(ui, out, duty)
	_driver_shift(ui, out)
	_driver_price(ui, out, duty)
	_driver_cab(ui, out)
	return out


## The rider's side, for Services: get a lift.
func rider_rows(ui) -> Array[Control]:
	var out: Array[Control] = []
	var why := _off_text()
	if why != "":
		out.append(_head(ui, "TAXI", "A player driver picks you up and drives you."))
		out.append(_row(ui, &"taxi", hood.t("Player taxis"), why, hood.t("OFF"), CHIP_OFF))
		return out
	var mine: Dictionary = _state.get("call", {})
	var ride: Dictionary = _state.get("ride", {})
	if not mine.is_empty():
		out.append(_head(ui, "TAXI", _call_line(mine)))
		_rider_call(ui, out, mine)
		return out
	if not ride.is_empty():
		out.append(_head(ui, "TAXI", "You are driving a fare right now."))
		out.append(_row(ui, &"taxi", hood.t("Your fare"), hood.t("Pick up and drop off on the taxi job, in Jobs"),
			hood.t("JOBS"), CHIP_TAXI, _open_driver_page))
		return out
	var drivers := int(_state.get("drivers", 0))
	var line: String = hood.t("A player driver picks you up. The meter runs by distance, paid at drop-off.")
	if drivers <= 0:
		line = hood.t("Nobody is driving a taxi right now. Try again later.")
	out.append(_head(ui, "TAXI", line))
	_rider_idle(ui, out, drivers)
	return out


# ------------------------------------------------------------------ driver rows

func _driver_offers(ui, out: Array[Control], offers: Array) -> void:
	for offer: Variant in offers:
		if not offer is Dictionary:
			continue
		var id := int((offer as Dictionary).get("id", 0))
		var who := String((offer as Dictionary).get("caller", ""))
		var after := bool((offer as Dictionary).get("after_fare", false))
		out.append(_row(ui, &"person", who, _far(int((offer as Dictionary).get("metres", -1))) + " " + hood.t("away") + (
			", " + hood.t("TAKE after this fare") if after else ""), hood.t("TAKE"), CHIP_GO,
			_send.bind("accept", {"id": id})))
		out.append(_row(ui, &"leave", hood.t("Pass on %s") % who, hood.t("Leave it to another driver"), hood.t("PASS"),
			CHIP_OFF, _send.bind("decline", {"id": id})))


## You are driving someone.
func _driver_ride(ui, out: Array[Control], ride: Dictionary) -> void:
	var who := String(ride.get("caller", ""))
	match String(ride.get("state", "")):
		"coming":
			out.append(_row(ui, &"person", hood.t("Pick up %s") % who, _far(int(ride.get("metres", -1))) + " "
				+ hood.t("away"), hood.t("PICK UP"), CHIP_GO, _send.bind("pickup", {})))
			out.append(_row(ui, &"leave", hood.t("Give the call back"), hood.t("Another driver can take it"),
				hood.t("CANCEL"), CHIP_STOP, _send.bind("cancel", {})))
		"riding":
			out.append(_row(ui, &"pin", hood.t("Drop off %s") % who,
				hood.t("%s driven, fare now %s") % [_far(int(ride.get("driven", 0))), _money(int(ride.get("fare_now", 0)))],
				hood.t("DROP"), CHIP_GO, _send.bind("drop", {})))
			out.append(_row(ui, &"leave", hood.t("End the ride"), hood.t("No fare"), hood.t("END"), CHIP_STOP,
				_send.bind("cancel", {})))
		"paying":
			var fare := int(ride.get("fare", 0))
			out.append(_row(ui, &"cash", hood.t("Fare %s") % _money(fare), hood.t("%s pays on their phone") % who,
				hood.t("WAIT"), CHIP_TAXI))
			out.append(_row(ui, &"leave", hood.t("Waive the fare"), hood.t("They ride for free"), hood.t("WAIVE"),
				CHIP_STOP, _send.bind("cancel", {})))


func _ride_line(ride: Dictionary) -> String:
	var who := String(ride.get("caller", ""))
	match String(ride.get("state", "")):
		"coming":
			return hood.t("Drop your fare first, then pick up %s.") % who if bool(ride.get("after_fare", false)) \
				else hood.t("Pick up %s. They're on your map.") % who
		"riding":
			return hood.t("Driving %s. Drop them off where they ask.") % who
		"paying":
			return hood.t("Waiting for %s to pay.") % who
	return ""


## The one switch: go on duty (taxi duty, or ride-share in a car you own). The server sends why neither can go on.
func _driver_duty(ui, out: Array[Control], duty: String) -> void:
	var cab: Dictionary = _state.get("cab", {}) if _state.get("cab") is Dictionary else {}
	var about: String = hood.t("Take calls in a taxi: sit at the wheel of a sedan in taxi paint")
	if bool(cab.get("needs", false)):
		about = hood.t("Take calls at the wheel of your depot cab or a taxi you bought")
	var away := int(_state.get("away_left", -1))
	if duty != "" and away >= 0:
		out.append(_row(ui, &"leave", hood.t("Get back in your car"), hood.t("%d s left, or you lose your fares") % away,
			"%d s" % away, CHIP_STOP))
	# One GO ON DUTY: the server picks taxi duty or ride-share from the car; your unlocked levels pick the fares.
	var why := String(_state.get("duty_why", ""))
	if String(_state.get("share_why", "")) == "":
		why = ""
	out.append(_switch(ui, &"taxi", hood.t("GO ON DUTY"), duty != "", why,
		about + ". " + hood.t("Fares follow the levels you unlocked"), "auto"))


## The duty job (taxi_state duty_job): the NPC fares the server runs for the driver and the shift's earnings.
func _driver_shift(ui, out: Array[Control]) -> void:
	var dj: Dictionary = _state.get("duty_job", {}) if _state.get("duty_job") is Dictionary else {}
	if dj.is_empty():
		return
	var sub := ""
	var chip := ""
	var colour := CHIP_INFO
	match String(dj.get("state", "")):
		"running":
			var tier := String(dj.get("tier_name", ""))
			sub = (hood.t("%s fare aboard") if bool(dj.get("aboard", false)) else hood.t("%s fare: pick them up")) \
				% hood.t(tier if tier != "" else "NPC")
			chip = hood.t("ON JOB")
			colour = CHIP_GO
		"gap":
			sub = hood.t("Next fare in %d s") % int(dj.get("next_in", 0))
			chip = hood.t("NEXT")
			colour = CHIP_TAXI
		"paused":
			sub = hood.t("Paused: players first")
			chip = hood.t("PAUSED")
			colour = CHIP_OFF
		_:
			return
	out.append(_head(ui, "THIS SHIFT", "Between player calls the city sends you NPC fares."))
	out.append(_row(ui, &"taxi", hood.t("NPC fares"), sub, chip, colour))
	out.append(_row(ui, &"cash", hood.t("Earned this shift"), hood.t("NPC and player fares"),
		_money(int(dj.get("earned_shift", 0))), CHIP_INFO))


## The price level: what players pay (the meter times x1, x1.5 or x2), up to the driver's own level. A press steps to
## the next level; while listed it is sent at once, before listing it goes with the switch.
func _driver_price(ui, out: Array[Control], duty: String) -> void:
	var top := clampi(int(_state.get("max_price", 1)), 1, 3)
	var now := _current_price(duty, top)
	var mults: Array = _state.get("price_mult", [1.0, 1.5, 2.0]) if _state.get("price_mult") is Array else [1.0, 1.5, 2.0]
	var mult := float(mults[now - 1]) if mults.size() == 3 else 1.0
	var sub: String = hood.t("x%s the meter for players") % _mult_text(mult)
	if top > 1:
		sub += ". " + hood.t("Press to change (up to level %d)") % top
	else:
		sub += ". " + hood.t("Level up to charge more")
	out.append(_head(ui, "YOUR PRICES", "What riders pay you. Higher levels may charge more."))
	out.append(_row(ui, &"cash", hood.t("Price level: %s") % hood.t(_price_name(now)), sub, "%d/%d" % [now, top],
		CHIP_TAXI if top > 1 else CHIP_OFF, _next_price.bind(duty, top) if top > 1 else Callable()))


## The depot cab: rent one at the Cab depot for a deposit, return it there for the deposit back. The server sends
## why a press can't go through now (why); the row stays pressable so it can say so again.
func _driver_cab(ui, out: Array[Control]) -> void:
	var cab: Dictionary = _state.get("cab", {}) if _state.get("cab") is Dictionary else {}
	if not bool(cab.get("open", false)):
		return
	var deposit := _money(int(cab.get("deposit", 0)))
	var why := String(cab.get("why", ""))
	out.append(_head(ui, "DEPOT CAB", "No taxi of your own? Rent one at the Cab depot for a deposit."))
	if bool(cab.get("out", false)):
		out.append(_row(ui, &"taxi", hood.t("Return the depot cab"), hood.t(why) if why != ""
			else hood.t("Your %s deposit back, if it's in one piece") % deposit, hood.t("RETURN"),
			CHIP_OFF if why != "" else CHIP_GO, _send.bind("return", {})))
	else:
		out.append(_row(ui, &"taxi", hood.t("Rent a depot cab"), hood.t(why) if why != ""
			else hood.t("%s deposit, back when you return it in one piece") % deposit, deposit,
			CHIP_OFF if why != "" else CHIP_TAXI, _send.bind("rent", {})))


func _switch(ui, glyph: StringName, title: String, on: bool, why: String, about: String, mode: String) -> Control:
	if on:
		return _row(ui, glyph, title, hood.t("On. Press to stop taking calls"), hood.t("ON"), CHIP_GO,
			_send.bind("duty", {"mode": ""}))
	return _row(ui, glyph, title, hood.t(why) if why != "" else about, hood.t("OFF"), CHIP_OFF,
		_send.bind("duty", {"mode": mode, "price": _price_pick}))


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
func _rider_idle(ui, out: Array[Control], drivers: int) -> void:
	if drivers > 0:
		var line: String = hood.t("1 driver on duty") if drivers == 1 else hood.t("%d drivers on duty") % drivers
		out.append(_row(ui, &"taxi", hood.t("Call any taxi"), line, hood.t("CALL"), CHIP_TAXI, _send.bind("call", {})))
	else:
		out.append(_row(ui, &"taxi", hood.t("Call a taxi"), hood.t("No drivers on duty"), hood.t("NONE"), CHIP_OFF))
	for d: Variant in (_state.get("list", []) if _state.get("list") is Array else []):
		if not d is Dictionary:
			continue
		var sub: String = hood.t("Level %d, %s prices, %s away") % [int(d.get("level", 1)),
			hood.t(_price_name(int(d.get("price", 1)))), _far(int(d.get("metres", -1)))]
		if bool(d.get("busy", false)):
			out.append(_row(ui, &"person", String(d.get("name", "")), sub + ", " + hood.t("busy"), hood.t("BUSY"),
				CHIP_OFF))
		else:
			out.append(_row(ui, &"person", String(d.get("name", "")), sub, hood.t("CALL"), CHIP_GO,
				_send.bind("call", {"driver_peer": int(d.get("peer", 0))})))
	if bool(_state.get("free_rides", false)):
		out.append(_row(ui, &"cash", hood.t("You ride free"), hood.t("New in the city: the city pays your driver"),
			hood.t("FREE"), CHIP_GO))
	else:
		out.append(_row(ui, &"cash", hood.t("Fares"), hood.t("%s + %s a metre at Basic prices, paid at drop-off") % [
			_money(int(_state.get("base_fare", 25))), "$%.2f" % float(_state.get("per_metre", 0.6))],
			_money(int(_state.get("base_fare", 25))) + "+", CHIP_INFO))


## You called a taxi.
func _rider_call(ui, out: Array[Control], mine: Dictionary) -> void:
	var driver := String(mine.get("driver", ""))
	match String(mine.get("state", "")):
		"waiting":
			out.append(_row(ui, &"taxi", hood.t("Waiting for a driver"), hood.t("Your driver answers on their phone")
				if bool(mine.get("direct", false)) else hood.t("The first to accept comes for you"),
				hood.t("WAIT"), CHIP_TAXI))
			out.append(_row(ui, &"leave", hood.t("Cancel the call"), hood.t("Nobody comes"), hood.t("CANCEL"), CHIP_STOP,
				_send.bind("cancel", {})))
		"coming":
			out.append(_row(ui, &"car", driver, _far(int(mine.get("metres", -1))) + " " + hood.t("away, on your map"),
				hood.t("COMING"), CHIP_TAXI))
			out.append(_row(ui, &"leave", hood.t("Cancel the taxi"), hood.t("Tell your driver not to come"),
				hood.t("CANCEL"), CHIP_STOP, _send.bind("cancel", {})))
		"riding":
			out.append(_row(ui, &"car", driver, hood.t("Your driver"), hood.t("RIDING"), CHIP_TAXI))
			out.append(_row(ui, &"cash", hood.t("Fare so far"),
				hood.t("%s driven, paid at drop-off") % _far(int(mine.get("driven", 0))),
				_money(int(mine.get("fare_now", 0))), CHIP_INFO))
		"paying":
			var fare := int(mine.get("fare", 0))
			if bool(mine.get("free", false)):
				out.append(_row(ui, &"cash", hood.t("Free ride (%s)") % _money(fare), hood.t("The city pays your driver"),
					hood.t("PAY"), CHIP_GO, _send.bind("pay", {})))
			else:
				out.append(_row(ui, &"cash", hood.t("Pay %s") % _money(fare), hood.t("From your pocket cash"),
					hood.t("PAY"), CHIP_GO, _send.bind("pay", {})))
			out.append(_row(ui, &"leave", hood.t("Refuse to pay"), hood.t("It goes on the log"), hood.t("REFUSE"),
				CHIP_STOP, _send.bind("refuse", {})))


func _call_line(mine: Dictionary) -> String:
	var driver := String(mine.get("driver", ""))
	match String(mine.get("state", "")):
		"waiting":
			return hood.t("Calling a taxi...")
		"coming":
			return hood.t("%s drops a fare first, then comes for you.") % driver if bool(mine.get("after_fare", false)) \
				else hood.t("%s is coming.") % driver
		"riding":
			return hood.t("On your way with %s.") % driver
		"paying":
			return hood.t("Fare to %s: %s") % [driver, _money(int(mine.get("fare", 0)))]
	return ""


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


func _head(ui, title: String, context: String) -> Control:
	return _Row.section(ui, hood.t(title), hood.t(context) if context != "" else "")


func _row(ui, glyph: StringName, title: String, sub: String, chip: String, colour: Color,
		on_press := Callable()) -> Control:
	return _Row.make(ui, glyph, title, sub, chip, colour, on_press)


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
