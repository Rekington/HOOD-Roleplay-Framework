extends Node
## Tester checks for Car Pimp's garage (J44; server modules/car_garage.gd, client views/car_garage.gd, docs/car_tunes.md
## "The garage"), run by parts/selftest.gd through its has_check and run_check (prefix garage_). By Rekington. All rights reserved (private test build, see LICENSE).
## Same shape as parts/selftest_chopshop.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## No car, item or money is touched: the window is shown with made-up states and its buttons send nothing.
##
## Checks (CHECKS), in this order:
##   garage_engine        the server's own checks (car_garage_selftest, ENGINE lists them): prices and materials of every
##                        tier, levels and refusals, nothing taken unless the tune is fitted, the shelf, the game's
##                        list marked up, the money sums at every sell bonus, the yard's price, bad settings, the bays.
##   garage_refused_away  open, give and offer away from Car Pimp are answered {ok: false, reason}.
##   garage_prices        the game's own Car Pimp list on this client has the server's self service prices on every car.
##   garage_slice         the GARAGE slice is registered on the Quick menu ring and left out away from Car Pimp.
##   garage_rows          a car: its name, the five rows, SHELF and CLOSE are whole on the screen and can be pressed.
##   garage_tiers         one row: three tiers with price, pay and materials; a refused one is greyed with its reason.
##   garage_shelf         the shelf: every material with its count; what you carry can be given, the rest is greyed.
##   garage_offer         the owner's offer: part, price, who fits it, ACCEPT and NO; NO closes it.

const CHECKS := ["garage_engine", "garage_refused_away", "garage_prices", "garage_slice", "garage_rows", "garage_tiers",
	"garage_shelf", "garage_offer"]
## The server's checks (hood_rp_server modules/car_garage.gd run_selftest), all required.
const ENGINE := ["table", "refusals", "settle", "shelf", "catalogue", "money", "yard", "settings", "place"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "car_garage"
const WINDOW := &"hood_rp_car_garage"
const SLICE := "car_garage"
const SLOTS := ["accel", "speed", "steer", "brakes", "tyres"]
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _engine: Array = []   # every car_garage_selftest_result, in order
var _states: Array = []   # every car_garage_state, in order


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("car_garage_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))
		net.on("car_garage_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on(FEATURE) or not net.feature_on("car_tunes"):
		return _skip("car_garage or car_tunes is off on this server")
	if _view() == null:
		return _fail("views/car_garage.gd is not loaded")
	match check:
		"garage_engine":
			return await _check_engine()
		"garage_refused_away":
			return await _check_away()
		"garage_prices":
			return await _check_prices()
		"garage_slice":
			return _check_slice()
		"garage_rows":
			return await _check_rows()
		"garage_tiers":
			return await _check_tiers()
		"garage_shelf":
			return await _check_shelf()
		"garage_offer":
			return await _check_offer()
	return _fail("no garage check named " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("car_garage_selftest", {}):
		return _fail("could not ask car_garage_selftest (RP not active)")
	if not await _wait_for(func() -> bool: return _engine.size() > since, WAIT):
		return _fail("no car_garage_selftest_result within %.0f s (server without modules/car_garage.gd?)" % WAIT)
	var d: Dictionary = _engine[since]
	var seen := PackedStringArray()
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String(r.get("name", "")))
		if not bool(r.get("ok", false)):
			return _fail("%s: %s" % [r.get("name", "?"), r.get("detail", "")], d)
	for want: String in ENGINE:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's garage checks all pass: %s" % ", ".join(seen), d)


func _check_away() -> Dictionary:
	if bool(_view().call(&"is_near")):
		return _skip("the tester stands at Car Pimp")
	var reasons := PackedStringArray()
	for ask: Dictionary in [{"op": "open"}, {"op": "give", "item": "gear"},
			{"op": "offer", "car": "1", "slot": "speed", "tier": "race"}]:
		var since := _states.size()
		if not net.request("car_garage", ask):
			return _fail("could not send car_garage (RP not active)")
		if not await _wait_for(func() -> bool: return _states.size() > since, WAIT):
			return _fail("no answer to car_garage %s within %.0f s" % [ask["op"], WAIT])
		var d: Dictionary = _states[since]
		if bool(d.get("ok", true)) or String(d.get("reason", "")) == "":
			return _fail("car_garage %s away from Car Pimp was not refused" % ask["op"], d)
		reasons.append(String(d["reason"]))
	return _pass("open, give and offer away from Car Pimp are refused (%s)" % ", ".join(reasons))


func _check_prices() -> Dictionary:
	await _wait(1.0)   # the view writes them every half second
	var shared: Variant = net.shared("car_garage", {})
	var prices: Dictionary = (shared as Dictionary).get("prices", {}) if shared is Dictionary else {}
	for id: String in SLOTS:
		if not prices.has(id):
			return _fail("the server shared no price for %s" % id, {"shared": shared})
	var bad := PackedStringArray()
	var seen := 0
	for key: Variant in CarModCatalog.MODELS:
		for category: Dictionary in CarModCatalog.categories_for(String(key)):
			if String(category["id"]) != "performance":
				continue
			for slot: Dictionary in category["slots"]:
				for option: Dictionary in (slot["options"] as Array).slice(1):
					var own: Dictionary = prices.get(String(slot["id"]), {})
					seen += 1
					if int(option["price"]) != int(own.get(String(option["id"]), -1)):
						bad.append("%s %s %s is $%d" % [String(key).get_file(), slot["id"], option["id"], int(option["price"])])
	var data := {"shared": shared, "tiers": seen}
	if seen == 0 or not bad.is_empty():
		return _fail("Car Pimp shows other prices: %s" % "; ".join(bad), data)
	return _pass("%d tiers show the server's self service price" % seen, data)


func _check_slice() -> Dictionary:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if not menu is Object:
		return _fail("views/interact.gd is not loaded")
	var slices: Variant = (menu as Object).get(&"_slice_reg")
	if not slices is Dictionary or not (slices as Dictionary).has(SLICE):
		return _fail("no GARAGE slice on the Quick menu")
	if bool(_view().call(&"is_near")):
		return _skip("the tester stands at Car Pimp")
	var shown: Array = []
	for depth: int in [0, 1]:
		shown.append_array((menu as Object).call(&"ring_ids", "top", depth))
	if shown.has(SLICE):
		return _fail("the GARAGE slice shows away from Car Pimp", {"shown": shown})
	return _pass("the GARAGE slice is there, and hidden away from Car Pimp", {"shown": shown})


func _check_rows() -> Dictionary:
	var w: Variant = await _show(_made_up(), {})
	var ids: Array = ["Car", "Shelf", "Close"]
	for id: String in SLOTS:
		ids.append("Row_" + id)
	var data := {}
	var bad := _all_shown(w, ids, data)
	await _hide()
	if not bad.is_empty():
		return _fail("not on screen: %s" % "; ".join(bad), data)
	if not String(data["Car"]["text"]).to_lower().contains("tester's sedan"):
		return _fail("the car is not named", data)
	return _pass("the car, five rows, SHELF and CLOSE are on screen", data)


func _check_tiers() -> Dictionary:
	var w: Variant = await _show(_made_up(), {})
	_press(w, "Row_brakes")
	await _wait(0.4)
	var data := {}
	var bad := _all_shown(w, ["Tier_street", "Tier_streetLine", "Tier_sport", "Tier_sportLine", "Tier_raceLine", "Back"], data)
	var race := _shown(w, "Tier_race")
	data["Tier_race"] = race
	if not bool(race["ok"]) or not bool(race["disabled"]):
		bad.append("a refused tier is not greyed on screen %s" % race["why"])
	if bad.is_empty() and not String(data["Tier_raceLine"]["text"]).contains(hood.t("Needs Maintenance level 3.")):
		bad.append("the refusal is not said")
	if bad.is_empty() and (not String(data["Tier_street"]["text"]).contains(GameState.format_money(1200))
			or not String(data["Tier_streetLine"]["text"]).contains(GameState.format_money(120))
			or not String(data["Tier_streetLine"]["text"]).contains("3 Metal Scrap")):
		bad.append("price, pay or materials are missing")
	_press(w, "Back")
	await _wait(0.4)
	if not bool(_shown(w, "Row_brakes")["ok"]):
		bad.append("BACK does not go back to the rows")
	await _hide()
	if not bad.is_empty():
		return _fail("; ".join(bad), data)
	return _pass("three tiers with price, pay and materials, the refused one greyed with its reason", data)


func _check_shelf() -> Dictionary:
	var w: Variant = await _show(_made_up(), {})
	_press(w, "Shelf")
	await _wait(0.4)
	var data := {}
	var bad := _all_shown(w, ["ShelfTitle", "Give_gear", "Back"], data)
	var none := _shown(w, "Give_sheet_metal")
	data["Give_sheet_metal"] = none
	if not bool(none["ok"]) or not bool(none["disabled"]):
		bad.append("a material you don't have is not greyed on screen %s" % none["why"])
	if bad.is_empty() and not String(data["Give_gear"]["text"]).contains("5 / 100"):
		bad.append("the count is missing")
	await _hide()
	if not bad.is_empty():
		return _fail("; ".join(bad), data)
	return _pass("the shelf shows its materials; only what you carry can be given", data)


func _check_offer() -> Dictionary:
	var w: Variant = await _show({}, {"id": 1, "car": "Tester's Sedan", "slot": "BRAKES", "tier": "RACE", "price": 6000,
		"self": 7500, "by": "Jo Tester"})
	var data := {}
	var bad := _all_shown(w, ["OfferTitle", "OfferCar", "OfferPrice", "Accept", "Refuse"], data)
	if bad.is_empty() and (not String(data["OfferPrice"]["text"]).contains(GameState.format_money(6000))
			or not String(data["Accept"]["text"]).contains(GameState.format_money(6000))
			or not String(data["OfferCar"]["text"]).contains("Jo Tester")):
		bad.append("the price or the mechanic is missing")
	_press(w, "Refuse")
	if not await _wait_for(func() -> bool: return not _open(), 3.0):
		bad.append("NO left the window open")
	await _hide()
	if not bad.is_empty():
		return _fail("; ".join(bad), data)
	return _pass("the offer shows part, price and mechanic, with ACCEPT and NO; NO closes it", data)


# ------------------------------------------------------------------ helpers

## A car_garage_state with a made-up car: every Race tier refused, gears to give, no sheet metal.
func _made_up() -> Dictionary:
	var rows: Array = []
	for id: String in SLOTS:
		var tiers: Array = []
		for tier: Array in [["street", 1200, ""], ["sport", 3000, ""], ["race", 6000, "Needs Maintenance level 3."]]:
			tiers.append({"id": tier[0], "label": String(tier[0]).to_upper(), "price": tier[1], "pay": int(tier[1]) / 10,
				"why": tier[2], "parts": [{"name": "Sheet Metal", "count": 1}, {"name": "Just Screws", "count": 2},
				{"name": "Metal Scrap", "count": 3}]})
		rows.append({"id": id, "label": {"accel": "ACCELERATION", "speed": "TOP SPEED", "steer": "STEERING"}.get(id, id.to_upper()),
			"tiers": tiers})
	var shelf: Array = []
	for row: Array in [["gear", "Gear", 5, 3, 15], ["screw_bag", "Just Screws", 7, 0, 0], ["metal_scrap", "Metal Scrap", 16, 0, 0],
			["electrical_component", "Electrical Component", 2, 12, 29], ["sheet_metal", "Sheet Metal", 1, 0, 0],
			["plastic_shard", "Plastic Shard", 4, 0, 0]]:
		shelf.append({"id": row[0], "name": row[1], "count": row[2], "cap": 100, "give": row[3], "pay": row[4]})
	return {"ok": true, "reason": "", "level": 2, "car": {"key": "selftest", "name": "Tester's Sedan", "mine": false},
		"rows": rows, "shelf": shelf}


## Shows a made-up state or offer and gives the window time to lay out and fade in. The window, or null.
func _show(state: Dictionary, offer: Dictionary) -> Variant:
	_view().call(&"preview", state, offer)
	await _wait_for(_open, 3.0)
	await _wait(0.8)
	return UIManager.find_window(WINDOW)


func _hide() -> void:
	_view().call(&"preview", {}, {})
	await _wait_for(func() -> bool: return not _open(), 3.0)


func _press(w: Variant, id: String) -> void:
	var button: Node = (w as Node).find_child(id, true, false) if w is Node else null
	if button is BaseButton:
		(button as BaseButton).pressed.emit()


func _open() -> bool:
	var w: Variant = UIManager.find_window(WINDOW)
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


## What is wrong with these controls: not shown, or greyed. Their _shown rows go into `data`.
func _all_shown(w: Variant, ids: Array, data: Dictionary) -> PackedStringArray:
	var bad := PackedStringArray()
	for id: String in ids:
		data[id] = _shown(w, id)
		if not bool(data[id]["ok"]):
			bad.append("%s: %s" % [id, data[id]["why"]])
		elif bool(data[id]["disabled"]):
			bad.append("%s can't be pressed" % id)
	return bad


## Whether the control `id` is really drawn: every node from it up to the window is visible, not faded out and not zero
## sized, and it sits whole inside the screen.
func _shown(w: Variant, id: String) -> Dictionary:
	var out := {"ok": false, "why": "", "text": "", "disabled": false, "rect": ""}
	if not w is Node:
		out["why"] = "no window"
		return out
	var found := (w as Node).find_child(id, true, false) as Control
	if found == null:
		out["why"] = "no control named " + id
		return out
	out["text"] = str(found.get(&"text"))
	out["disabled"] = found is BaseButton and (found as BaseButton).disabled
	out["rect"] = str(found.get_global_rect())
	var why := ""
	var n: Node = found
	while n != null and why == "":
		if n is CanvasItem and (not (n as CanvasItem).visible or (n as CanvasItem).modulate.a < 0.05):
			why = "%s hidden" % n.name
		elif n is Control and ((n as Control).size.x < 1.0 or (n as Control).size.y < 1.0):
			why = "%s has no size" % n.name
		if n == w:
			break
		n = n.get_parent()
	if why == "" and not get_viewport().get_visible_rect().encloses(found.get_global_rect()):
		why = "not whole on the screen at %s" % out["rect"]
	out["ok"] = why == ""
	out["why"] = why
	return out


func _view() -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var view: Variant = (views as Dictionary).get("car_garage") if views is Dictionary else null
	return view as Object if view is Object and (view as Object).has_method(&"preview") else null


func _wait_for(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not bool(done.call()):
		if Time.get_ticks_msec() > end:
			return false
		await _wait(0.1)
	return true


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
