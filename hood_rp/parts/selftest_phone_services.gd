extends Node
## Tester checks for the Services app and the taxi rows on the phone kit (J55: views/stats.gd, views/taxi_app.gd), run
## by parts/selftest.gd (prefix svcapp_). MIT License, Copyright (c) 2026 Rekington. Docs: docs/services.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## It never presses Panic, Call a dispatch, Send, Pay or Refuse: those pages are drawn from made-up server answers, and
## the real ones are put back after.
##
## Checks (CHECKS, normal mode, in game with RP on):
##   svcapp_walk    every page opens with rows that have a size and fit the screen; the game's Back goes one page back
##                  at a time and leaves the app from the first page.
##   svcapp_front   the panic button is the first thing and full width; the summon buttons are in order of use; "Call a
##                  dispatch" shows only while the shared value police_dispatch says on; more than nine go behind More.
##   svcapp_search  the app's own rows in the quick search, each once; a row opens its page and sends nothing.
##   svcapp_long    the longest names, reasons and reports: nothing cut, nothing wider than the screen.
##   svcapp_rider   the rider's rows in every state of a call: Cancel, Pay and Refuse, a busy driver can't be pressed.
##   svcapp_driver  the driver's rows: the duty button, the tick box when it can be ticked and the reason when it
##                  can't, Take and Pass, Pick up, Drop off, Waive.

const CHECKS := ["svcapp_walk", "svcapp_front", "svcapp_search", "svcapp_long", "svcapp_rider", "svcapp_driver"]
const SELFTEST_ARG := "--hood-rp-selftest="
const APP := "hood_rp_stats"
const SCREEN := Vector2(320, 426)
const LONG_NAME := "Maximiliana Featherstonehaugh-Montgomery"
const LONG_TEXT := "Two people in a stolen delivery van drove off from the corner shop with the till and went north past the bridge, then left at the lights. "
const LONG_WHY := "Sit at the wheel of a car you own, or untick your own vehicle."

var hood
var net: Node
var _Row: GDScript
var _on := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		_Row = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("views/phone_row.gd"))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if _services() == null or _taxi() == null:
		return _fail("views/stats.gd or views/taxi_app.gd is not running")
	match check:
		"svcapp_rider":
			return await _check_rider()
		"svcapp_driver":
			return await _check_driver()
	if _phone() == null or _layout() == null:
		return _fail("no phone window, or views/phone_layout.gd is not running")
	if not bool(_layout().call(&"can_open", _phone(), APP)):
		return _skip("Services can't be opened now (police on duty?)")
	var was_open := bool(_phone().get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(_phone().get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var result: Dictionary = await _on_phone(check)
	if not was_open:
		UIManager.close(&"phone")
	return result


## The checks that need the phone open.
func _on_phone(check: String) -> Dictionary:
	await _open_app()
	if _entry().is_empty():
		return _fail("the Services app did not open")
	match check:
		"svcapp_walk":
			return await _check_walk()
		"svcapp_front":
			return await _check_front()
		"svcapp_search":
			return await _check_search()
		"svcapp_long":
			return await _check_long()
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ checks

func _check_walk() -> Dictionary:
	var view := _services()
	var phone := _phone()
	var bad: Array[String] = []
	var walked: Array = []
	_look("", bad, walked)
	var pages: Array = []
	for row: Array in [["taxi", "taxi"], ["report", "service_calls"], ["couriers", "courier_hire"], ["careers", "careers"],
			["achievements", "statistics"], ["numbers", "statistics"]]:
		if net.feature_on(String(row[1])):
			pages.append(String(row[0]))
	for page: String in pages:
		view.call(&"_show", page)
		await _wait(0.8)
		_look(page, bad, walked)
		if page == "numbers" and not (view.get(&"_answer") as Dictionary).is_empty():
			view.call(&"_show", "numbers/life")
			await _frames(6)
			_look("numbers/life", bad, walked)
			await _back()
			_look("numbers", bad, walked)
		await _back()
		_look("", bad, walked)
	if StringName(phone.get(&"_page")) != StringName("mod:" + APP):
		bad.append("Back left the app before its first page (the phone is on '%s')" % phone.get(&"_page"))
	await _back()
	if StringName(phone.get(&"_page")) == StringName("mod:" + APP):
		bad.append("Back on the first page did not leave the app")
	phone.call(&"show_page", &"menu")
	return _done(bad, "%d pages open, Back goes one at a time" % pages.size(), {"walked": walked})


func _check_front() -> Dictionary:
	var view := _services()
	var kept := _keep()
	var bad: Array[String] = []
	var data := {}
	view.set(&"_svc", {"officer": false, "calls": [], "cooldown": 0})
	(_taxi().get(&"_state") as Dictionary).erase("call")
	_set_dispatch(null)
	view.call(&"_show", "")
	await _frames(4)
	var list := _list()
	var panic := list.get_node_or_null(^"Panic") as Button
	if bool(view.call(&"_calls_on")):
		if panic == null:
			bad.append("no panic button")
		else:
			if panic.get_index() != 0:
				bad.append("the panic button is not the first thing on the page")
			if panic.size.x < list.size.x - 1.0 or panic.size.y < 40.0 or panic.disabled:
				bad.append("the panic button is %s in a list %s wide" % [panic.size, list.size.x])
	if list.get_node_or_null(^"Dispatch") != null:
		bad.append("Call a dispatch shows with nobody on dispatch")
	var grid := list.get_node_or_null(^"Summons") as GridContainer
	var order: Array = []
	for btn: Node in (grid.get_children() if grid != null else []):
		order.append(String(btn.name))
	data["order"] = order
	data["columns"] = grid.columns if grid != null else 0
	var want := ["Taxi", "Police", "Courier", "Computing"].filter(func(id: String) -> bool: return order.has(id))
	if order.is_empty() or order != want:
		bad.append("the summon buttons are %s" % str(order))
	if bool(net.get(&"_wire_native")):
		for on: bool in [true, false]:
			_set_dispatch({"on": on})
			await _frames(4)
			var dispatch := list.get_node_or_null(^"Dispatch") as Button
			if (dispatch != null) != on:
				bad.append("police_dispatch %s: the button %s" % [str(on), "is missing" if on else "still shows"])
			elif on and (dispatch.size.x < list.size.x - 1.0 or dispatch.get_global_rect().end.x > SCREEN.x + 0.5):
				bad.append("Call a dispatch is %s" % dispatch.size)
		data["dispatch"] = "checked"
	else:
		data["dispatch"] = "not checked: this loader keeps the shared values itself"
	for count: int in [9, 10, 12]:
		var entries: Array = []
		for i in count:
			entries.append({"id": "S%d" % i, "title": "Service", "press": Callable()})
		var split: Array = view.call(&"_split", entries)
		var front: Array = split[0]
		var behind: Array = split[1]
		if front.size() != 9 or (count == 9) != behind.is_empty():
			bad.append("%d services: %d in front, %d behind More" % [count, front.size(), behind.size()])
		elif count > 9 and (String((front.back() as Dictionary)["id"]) != "More" or behind.size() != count - 8):
			bad.append("%d services: the last button is not More, or some are lost" % count)
	_put_back(kept)
	return _done(bad, "panic on top, summons in order, dispatch only while on", data)


func _check_search() -> Dictionary:
	var search := _meta(&"hood_rp_phone_search")
	if search == null:
		return _fail("views/phone_search.gd is not running")
	var view := _services()
	var bad: Array[String] = []
	for row: Dictionary in search.call(&"_old_apps"):
		if String(row["id"]).begins_with("services_"):
			bad.append("%s is still in the old list" % row["id"])
	var rows: Array = search.call(&"destinations", _phone())
	var ids: Array = rows.map(func(r: Dictionary) -> String: return String(r["id"]))
	for row: Array in [["services_panic", bool(view.call(&"_calls_on"))], ["services_report", bool(view.call(&"_calls_on"))],
			["services_taxi", net.feature_on("taxi")], ["services_couriers", net.feature_on("courier_hire")],
			["services_careers", net.feature_on("careers")], ["services_numbers", net.feature_on("statistics")],
			["services_achievements", net.feature_on("statistics")], ["services_dispatch", bool(view.call(&"_dispatch_on"))]]:
		var count := ids.count(String(row[0]))
		if count != (1 if bool(row[1]) else 0):
			bad.append("%s is listed %d times" % [row[0], count])
	for row: Dictionary in rows:
		var page: String = {"services_taxi": "taxi", "services_numbers": "numbers", "services_report": "report"}.get(String(row["id"]), "")
		if page == "":
			continue
		(row["go"] as Callable).call(_phone())
		await _frames(6)
		if String(view.get(&"_view")) != page or String(view.get(&"_pending")) != "":
			bad.append("%s opens '%s'" % [row["id"], view.get(&"_view")])
		_phone().call(&"show_page", &"menu")
		await _frames(3)
		(row["go"] as Callable).call(_phone())   # from outside the app this time
		await _frames(6)
		if String(view.get(&"_view")) != page:
			bad.append("%s from the home screen opens '%s'" % [row["id"], view.get(&"_view")])
	view.call(&"_show", "")
	return _done(bad, "the app's own search rows open their pages", {"ids": ids.filter(func(id: String) -> bool:
		return id.begins_with("services_"))})


func _check_long() -> Dictionary:
	var view := _services()
	var kept := _keep()
	var bad: Array[String] = []
	var walked: Array = []
	var call := {"id": "selftest", "kind": "report", "caller": LONG_NAME, "text": (LONG_TEXT + LONG_TEXT + LONG_TEXT).left(400),
		"area": "Brookhatten Central Railway Station", "ago": 3700, "lead": LONG_NAME, "lead_me": false, "officers": 12,
		"at": [0.0, 0.0, 0.0]}
	var led: Dictionary = call.duplicate()
	led["lead_me"] = true
	var mine := {"kind": "panic", "state": "accepted", "lead": LONG_NAME, "officers": 12, "ago": 3700}
	var earned := {"id": "a", "name": "Featherstonehaugh's extraordinarily long achievement", "how": LONG_TEXT, "earned": true, "at": 1}
	var locked: Dictionary = earned.merged({"earned": false, "have": 999999, "goal": 1000000}, true)
	var hire := {"id": "selftest", "role": "customer", "state": "posted", "name": "Extra large reinforced duffel bag", "fee": 1250000,
		"pays": "Pays by card", "minutes_left": 120}
	for row: Array in [["", mine], ["", {}], ["taxi", {}], ["report", {}], ["couriers", {}], ["call", call], ["call", led],
			["end", led], ["achievements", {}], ["achievements", {"locked": true}], ["numbers", {}]]:
		var page := String(row[0])
		view.set(&"_call_id", "selftest")
		view.set(&"_locked_tab", bool((row[1] as Dictionary).get("locked", false)))
		view.call(&"_show", page)
		await _wait(0.8)   # what the page asked for has come: now the made-up answers stay
		var svc := {"officer": page in ["call", "end"], "calls": [row[1]] if page in ["call", "end"] else [], "cooldown": 0}
		if row[1] == mine:
			svc["mine"] = mine
		elif page == "":
			svc["cooldown"] = 60
			svc["ended"] = {"reason": LONG_TEXT.left(80)}
		view.set(&"_svc", svc)
		view.set(&"_svc_ms", Time.get_ticks_msec())
		view.set(&"_view", page)
		view.set(&"_report", (LONG_TEXT + LONG_TEXT + LONG_TEXT).left(400))
		view.set(&"_reason", LONG_TEXT.left(80))
		view.set(&"_hires", {"on": true, "contracts": [hire]})
		view.set(&"_answer", {"ok": true, "name": LONG_NAME, "since": 1, "achievements": [earned, locked],
			"values": {"money_earned": 987654321.0, "playtime": 9999999.0}, "units": {"money_earned": "money", "playtime": "time"}})
		_taxi().set(&"_state", _rider_state({"state": "paying", "driver": LONG_NAME, "fare": 1250000}))
		view.call(&"_refresh")
		await _frames(5)
		_look(page, bad, walked)
	_put_back(kept)
	return _done(bad, "the longest texts are whole on %d pages" % walked.size(), {"walked": walked})


func _check_rider() -> Dictionary:
	var bad: Array[String] = []
	var drivers: Array = [{"peer": 2, "name": LONG_NAME, "level": 3, "price": 3, "metres": 12500, "busy": false},
		{"peer": 3, "name": "Busy Driver", "level": 1, "price": 1, "metres": 90, "busy": true}]
	for row: Array in [
			["idle", {"drivers": 1, "list": drivers}, [LONG_NAME, "Busy", "Call any taxi"], []],
			["nobody", {"drivers": 0, "list": []}, ["No taxi drivers"], []],
			["waiting", {"call": {"state": "waiting", "direct": true}}, ["Cancel the call"], []],
			["coming", {"call": {"state": "coming", "driver": LONG_NAME, "metres": 400}}, [LONG_NAME, "Cancel the taxi"], []],
			["riding", {"call": {"state": "riding", "driver": LONG_NAME, "fare_now": 45, "driven": 900}}, ["Fare so far", "$45"], []],
			["paying", {"call": {"state": "paying", "driver": LONG_NAME, "fare": 120}}, ["$120"], ["Pay", "Refuse"]],
			["free", {"call": {"state": "paying", "driver": "Someone", "fare": 120, "free": true}}, ["The city pays"], ["Pay"]]]:
		await _draw_taxi(&"rider_rows", String(row[0]), row[1], row[2], row[3], bad)
	var rows := _taxi_rows(&"rider_rows", {"drivers": 1, "list": drivers})
	for r: Control in rows:
		if _words(r).contains("Busy Driver") and r is Button:
			bad.append("a busy driver can be pressed")
		if _words(r).contains(LONG_NAME) and not r is Button:
			bad.append("a free driver can't be called")
		r.free()
	return _done(bad, "the rider's rows are right in every state")


func _check_driver() -> Dictionary:
	var bad: Array[String] = []
	var can := {"on": true, "can": true, "why": "", "line": "A sedan you own, in taxi paint."}
	var cannot := {"on": false, "can": false, "why": "From Cabbie level 2.", "line": "A sedan you own, in taxi paint."}
	var cab := {"open": true, "deposit": 500, "out": false, "needs": true, "why": "Go to the Cab depot."}
	var offers: Array = [{"id": 7, "caller": LONG_NAME, "metres": 900, "after_fare": true}, {"id": 8, "caller": "Someone", "metres": 50}]
	for row: Array in [
			["off, box open", {"own": can, "duty_why": LONG_WHY, "cab": cab, "max_price": 3},
				["Go on duty", LONG_WHY, "Use my own vehicle", "taxi paint", "Price level", "Rent a depot cab"], ["OwnVehicle"]],
			["off, box shut", {"own": cannot, "duty_why": ""}, ["Go on duty", "Use my own vehicle", "From Cabbie level 2."], []],
			["on duty", {"duty": "duty", "own": can.merged({"can": false, "why": "Come off duty to change it."}, true), "away_left": 20,
				"duty_job": {"state": "gap", "next_in": 12, "earned_shift": 340}},
				["Go off duty", "Come off duty to change it.", "Get back in your car", "$340"], []],
			["offers", {"duty": "duty", "own": can, "offers": offers}, [LONG_NAME, "After the fare you have"], ["Take7", "Pass7", "Take8", "Pass8"]],
			["coming", {"duty": "duty", "ride": {"state": "coming", "caller": LONG_NAME, "metres": 90}}, [LONG_NAME], ["PickUp", "GiveBack"]],
			["riding", {"duty": "duty", "ride": {"state": "riding", "caller": LONG_NAME, "fare_now": 90, "driven": 800}}, ["$90"], ["DropOff", "EndRide"]],
			["paying", {"duty": "duty", "ride": {"state": "paying", "caller": LONG_NAME, "fare": 90}}, ["$90", "Waive the fare"], []]]:
		await _draw_taxi(&"driver_rows", String(row[0]), row[1], row[2], row[3], bad)
	for own: Dictionary in [can, cannot]:
		var rows := _taxi_rows(&"driver_rows", {"own": own})
		var box: Node = null
		for r: Control in rows:
			if r.has_node(^"OwnVehicle"):
				box = r.get_node(^"OwnVehicle")
		if (box != null) != bool(own["can"]):
			bad.append("the tick box %s" % ("is missing" if bool(own["can"]) else "can be pressed although it can't be ticked"))
		for r: Control in rows:
			r.free()
	return _done(bad, "duty, the tick box, calls and fares show right")


# ------------------------------------------------------------------ helpers

## The taxi rows for a made-up taxi_state, drawn off the screen at the phone's width.
func _draw_taxi(side: StringName, what: String, state: Dictionary, texts: Array, buttons: Array, bad: Array[String]) -> void:
	var rows := _taxi_rows(side, state)
	var holder := VBoxContainer.new()
	holder.custom_minimum_size = Vector2(float(_Row.CONTENT_W), 0)
	holder.position = Vector2(-2000, 0)
	var layer := CanvasLayer.new()
	layer.add_child(holder)
	add_child(layer)
	for r: Control in rows:
		holder.add_child(r)
	await _frames(4)
	var all := _words(holder)
	for want: String in texts:
		if not all.contains(want):
			bad.append("%s %s: no '%s'" % [side, what, want])
	for id: String in buttons:
		var btn := holder.find_child(id, true, false) as Button
		if btn == null or btn.disabled or btn.size.x < 60.0 or btn.size.y < 30.0:
			bad.append("%s %s: no working button %s" % [side, what, id])
	if holder.size.x > float(_Row.CONTENT_W) + 0.5:
		bad.append("%s %s: %s px wide" % [side, what, holder.size.x])
	_cut(holder, "%s %s" % [side, what], bad)
	layer.queue_free()


func _taxi_rows(side: StringName, state: Dictionary) -> Array:
	var taxi := _taxi()
	var was: Variant = taxi.get(&"_state")
	taxi.set(&"_state", _rider_state({}).merged(state, true))
	var rows: Array = taxi.call(side, null)
	taxi.set(&"_state", was)
	return rows


## A whole taxi_state with nothing going on, but this call.
func _rider_state(mine: Dictionary) -> Dictionary:
	return {"on": true, "drivers": 0, "duty": "", "duty_why": "", "own": {}, "price": 0, "max_price": 1,
		"price_mult": [1.0, 1.5, 2.0], "free_rides": false, "away_left": -1, "list": [], "duty_job": {}, "call": mine, "ride": {},
		"offers": [], "base_fare": 25, "per_metre": 0.6, "one_duty": true, "per_fare": true, "cab": {}}


## The page that shows: is it the one, has it rows, do they fit and are their texts whole?
func _look(want: String, bad: Array[String], walked: Array) -> void:
	var page := String(_services().get(&"_view"))
	walked.append(page)
	var entry := _entry()
	if page != want or entry.is_empty():
		bad.append("page '%s' shows, want '%s'" % [page, want])
		return
	if page == "careers":
		var careers := entry["careers"] as Control
		if not careers.is_visible_in_tree() or careers.size.y < 100.0 or (entry["own"] as Control).visible:
			bad.append("Careers does not show in the app")
		return
	var rows := 0
	for child: Node in _list().get_children():
		var c := child as Control
		if c == null or not c.is_visible_in_tree():
			continue
		rows += 1
		if c.size.x < 100.0 or c.size.y < 10.0 or c.get_global_rect().end.x > SCREEN.x + 0.5:
			bad.append("'%s': %s is %s at %s" % [want, c.name, c.size, c.global_position])
	if rows == 0:
		bad.append("'%s' is empty" % want)
	_cut(_list(), "'%s'" % want, bad)


## Every text under this node is whole: all its lines, inside its button and inside the node.
func _cut(root: Control, what: String, bad: Array[String]) -> void:
	for l: Node in root.find_children("*", "Label", true, false):
		var label := l as Label
		if not label.is_visible_in_tree() or label.text == "":
			continue
		var room := root.get_global_rect()
		var up := label.get_parent()
		while up != null and up != root:
			if up is Button:
				room = (up as Button).get_global_rect()
				break
			up = up.get_parent()
		var rect := label.get_global_rect()
		if label.get_line_count() > label.get_visible_line_count() or rect.end.x > room.end.x + 0.5 or rect.end.y > room.end.y + 0.5:
			bad.append("%s: '%s' is cut (%d of %d lines, %s in %s)" % [what, label.text.left(30), label.get_visible_line_count(),
				label.get_line_count(), rect, room])


func _open_app() -> void:
	var layout := _layout()
	layout.call(&"clear_came_from")
	_phone().call(&"show_page", &"menu")
	await _frames(3)
	layout.call(&"open_app", _phone(), APP)
	await _wait(1.5)   # its first answers


## The app on the phone that is open: {page, own, list, careers ...}, or {}.
func _entry() -> Dictionary:
	for entry: Dictionary in _services().get(&"_pages"):
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return entry
	return {}


func _list() -> VBoxContainer:
	return _entry()["list"]


## What a check is about to overwrite. The app and the taxi ask for nothing until it is put back.
func _keep() -> Dictionary:
	var out := {"taxi": _taxi().get(&"_state"), "shared": (net.get(&"_shared") as Dictionary).get("police_dispatch")}
	_taxi().set(&"_state", (out["taxi"] as Dictionary).duplicate(true))
	for key: String in ["_svc", "_svc_ms", "_hires", "_answer", "_report", "_reason", "_call_id", "_locked_tab"]:
		out[key] = _services().get(key)
	_services().set(&"_ask_left", 600.0)
	_services().set(&"_svc_left", 600.0)
	_taxi().set(&"_asked_ms", Time.get_ticks_msec() + 600000)
	return out


func _put_back(kept: Dictionary) -> void:
	for key: String in kept:
		if key.begins_with("_"):
			_services().set(key, kept[key])
	_taxi().set(&"_state", kept["taxi"])
	_taxi().set(&"_asked_ms", -100000)
	_set_dispatch(kept["shared"])
	_services().set(&"_ask_left", 0.0)
	_services().set(&"_svc_left", 0.0)
	_services().call(&"_show", "")


## The shared value as if the server had sent it (null: not sent), on this client only.
func _set_dispatch(value: Variant) -> void:
	var shared: Dictionary = net.get(&"_shared")
	if value == null:
		shared.erase("police_dispatch")
	else:
		shared["police_dispatch"] = value
	net.emit_signal(&"shared_changed", "police_dispatch", value)


func _words(row: Node) -> String:
	var out := PackedStringArray()
	if row is Label:
		out.append((row as Label).text)
	for l: Node in row.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return "\n".join(out)


func _back() -> void:
	_phone().call(&"_back_step")
	await _frames(6)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _phone() -> Object:
	return UIManager.find_window(&"phone") if UIManager != null else null


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _layout() -> Object:
	return _meta(&"hood_rp_phone")


func _services() -> Object:
	return _meta(&"hood_rp_services")


func _taxi() -> Object:
	return _meta(&"hood_rp_taxi")


func _done(bad: Array[String], detail: String, data: Variant = {}) -> Dictionary:
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)), data)
	return _pass(detail, data)


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
