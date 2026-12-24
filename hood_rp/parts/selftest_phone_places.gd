extends Node
## Tester checks for the Vehicles and Leases apps on the phone kit (J55: views/vehicles.gd, the rows of views/plates.gd,
## views/lease_window.gd), run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/vehicles.md,
## docs/leases.md, docs/phone_kit.md.
##
## Inert for players: it works only when the game was started with --hood-rp-selftest, and only answers run_check().
## The screens are drawn from made-up server answers, and everything is put back after. Meanwhile the apps ask a stand-in
## (FakeNet), so nothing reaches the server.
##
## Checks (CHECKS, normal mode, in game with RP on):
##   places_vehicles   every screen of Vehicles: home with a few cars and with many (split by place), a place's cars, while
##                     you were away, a stored, a ticketed, a stolen, a free and a paid impounded car, upgrades, keys,
##                     give a key, plates, parked cars nearby; every row is on the screen and whole; Back goes one screen
##                     back at a time.
##   places_fee        on a car's own screen only the pound's fee has a price to press, a stored car offers nothing but the
##                     stolen report, and a stolen car at the pound is free.
##   places_officer    an officer's rows: Ticket, the time left, Impound, Yours, Parked, In use (the last three can't be
##                     pressed), a car too far away, the owner's away timer; the plate lookup's list and a record.
##   places_leases     every screen of Leases: the categories, each kind, a free, a taken and an own place, its setup
##                     (none, saved, with things missing), the businesses; Back as above.
##   places_long       worst case long names everywhere: nothing is cut, nothing runs off the screen.
##   places_quiet      drawing the same screen again keeps its rows; a timer makes only its own row new.
##   places_search     the quick search has both apps' screens, and its rows open them.
##   places_server     `listings` carry an area and `city_shops` lists real shops, none of the game's gun shops (the licensed
##                     dealer modules/more_shops.gd adds is for sale: kind guns).

const CHECKS := ["places_vehicles", "places_fee", "places_officer", "places_leases", "places_long", "places_quiet",
	"places_search", "places_server"]
const SELFTEST_ARG := "--hood-rp-selftest="
const VEHICLES := "hood_rp_vehicles"
const LEASES := "hood_rp_leases"
const HEARTH := &"hood_rp_pc_hearth"   # the home computer (computer/computer_item.gd)
const SCREEN := Vector2(320, 426)
const LONG := "The Extraordinarily Long Harbour Boulevard Warehouse Apartment"
const LONG_NAME := "Bartholomew Featherstonehaugh Witherspoon"
## What a screen may ask the server by itself.
const LOOKS := [["vehicles", "state"], ["car_keys", "state"], ["plates", "nearby"], ["lease_setup", "info"], ["home_pc", ""], ["house_list", "list"]]

var hood
var net: Node
var _on := false


## Stands in for the apps' `net`: the same shared tables with ours laid over them, every feature on. Requests are kept,
## not sent.
class FakeNet:
	extends Node
	var real: Node
	var tables := {}
	var asked: Array = []
	var active := true

	func shared(key: String, fallback: Variant = null) -> Variant:
		return tables[key] if tables.has(key) else real.call(&"shared", key, fallback)

	func is_mine(holder: String) -> bool:
		return holder == "acct:tester"

	func feature_on(_key: String) -> bool:
		return true

	func request(channel: String, data: Variant = null) -> bool:
		asked.append([channel, data])
		return true


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if check == "places_server":
		return await _check_server()
	if _phone() == null or _layout() == null or _vehicles() == null or _plates() == null or _leases() == null:
		return _fail("no phone window, or views/phone_layout.gd, vehicles.gd, plates.gd or lease_window.gd is not running")
	var was_open := bool(_phone().get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(_phone().get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var result: Dictionary = await _on_phone(check)
	_phone().call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return result


func _on_phone(check: String) -> Dictionary:
	var bad: Array[String] = []
	var data := {}
	var cars := _take_cars()
	var leases := _take_leases()
	match check:
		"places_vehicles":
			await _walk_vehicles(bad, data)
		"places_fee":
			await _walk_fee(bad)
		"places_officer":
			await _walk_officer(bad, data)
		"places_leases":
			await _walk_leases(bad, data)
		"places_long":
			await _walk_long(bad, data)
		"places_quiet":
			await _walk_quiet(bad)
		"places_search":
			await _walk_search(bad, data)
	var asked: Array = (leases["fake"] as FakeNet).asked + (cars["fake"] as FakeNet).asked
	_put_leases(leases)
	_put_cars(cars)
	for ask: Array in asked:
		var op := String((ask[1] as Dictionary).get("op", "")) if ask[1] is Dictionary else ""
		if not LOOKS.has([String(ask[0]), op]):
			bad.append("showing the screens asked the server for %s" % str(ask))
	var said := {"places_vehicles": "every Vehicles screen is whole and Back goes one at a time",
		"places_fee": "only the pound asks for money, and not for a stolen car",
		"places_officer": "the ticket, impound and plate rows are right",
		"places_leases": "every Leases screen is whole and Back goes one at a time",
		"places_long": "long names stay whole and on the screen",
		"places_quiet": "only a row that changed is made new",
		"places_search": "both apps' screens are in the search and open"}
	return _done(bad, String(said.get(check, "")), data)


# ------------------------------------------------------------------ Vehicles

func _walk_vehicles(bad: Array[String], data: Dictionary) -> void:
	var v := _vehicles()
	var walked: Array = []
	await _open_app(VEHICLES)
	_hold_cars(_cars(), _keys())
	for step: Array in [
			["home", "", ["Your cars", "Sedan", "While you were away", "Stolen Coupe stolen", "Keys to other cars", "Key from"]],
			["away", "", ["Towed", "Put away"]],
			["car", "t_stored", ["Stored", "Deck Street", "Upgrades", "Report stolen"]],
			["car", "t_ticket", ["Ticketed", "Ticket: move it within", "Move it", "Doors", "Plates", "Keys"]],
			["car", "t_stolen", ["Stolen", "Left in Midtown"]],
			["car", "t_paid", ["Impounded", "Pay and get it back"]],
			["car", "t_free", ["Get it back", "Free", "It was stolen: no fee"]],
			["upgrades", "t_stored", ["Spoiler", "GT WING"]],
			["upgrades", "t_ticket", ["No upgrades fitted"]],
			["keys_list", "t_ticket", ["Give a spare key", "1 of 3 out", "Take back", "Change the locks"]],
			["keys_give", "t_ticket", ["Stand next to", "Near Player", "Give"]],
			["keys_plates", "t_ticket", ["Custom plate", "Type your plate", "No fake plate"]],
			["nearby", "", ["Cars within 8 m"]]]:
		v.call(&"_go", step[0], step[1])
		await _look(VEHICLES, step[2], "%s %s" % [step[0], step[1]], bad, walked)
	var all := _cars()
	for i in 6:
		(all["cars"] as Array).append(_car("t_more%d" % i, "Van %d" % i, "stored", "stored"))
	_hold_cars(all, _keys())
	v.call(&"_go", "home", "")
	await _look(VEHICLES, ["Out in the city", "At the public parking", "In the pound"], "home, many cars", bad, walked)
	v.call(&"_open_group", "stored")
	await _look(VEHICLES, ["Van 5"], "cars stored", bad, walked)
	v.call(&"_go", "car", "t_stored")
	await _frames(3)
	v.call(&"_go", "keys_list", "t_stored")
	v.call(&"_go", "keys_give", "t_stored")
	await _frames(3)
	await _back_through(VEHICLES, v, ["keys_list", "car", "cars", "home"], bad)
	data["walked"] = walked


func _walk_fee(bad: Array[String]) -> void:
	var v := _vehicles()
	await _open_app(VEHICLES)
	_hold_cars(_cars(), _keys())
	for row: Array in [["t_stored", ["Report stolen"]], ["t_ticket", ["Doors", "Report stolen"]],
			["t_paid", ["Pay and get it back", "Report stolen"]], ["t_free", ["Get it back", "Report stolen"]]]:
		v.call(&"_go", "car", row[0])
		await _frames(3)
		var pressable: Array = []
		for child: Node in _list(VEHICLES).get_children():
			if not child is Button:
				continue
			pressable.append(_first(child))
			if _first(child) != "Pay and get it back" and _words(child).contains("$"):
				bad.append("%s: '%s' has a price" % [row[0], _words(child)])
		if pressable != row[1]:
			bad.append("%s: the rows to press are %s, want %s" % [row[0], str(pressable), str(row[1])])
	if _all_words(VEHICLES).contains("$"):   # t_free is still up
		bad.append("a stolen car at the pound shows a price")


func _walk_officer(bad: Array[String], data: Dictionary) -> void:
	var v := _vehicles()
	var walked: Array = []
	await _open_app(VEHICLES)
	_hold_cars(_cars(), _keys())
	v.call(&"_go", "nearby", "")
	await _look(VEHICLES, ["owner away: 1:"], "nearby", bad, walked)
	var want := {"Open car": ["Ticket", true], "Timed car": ["", true], "Due car": ["Impound", true],
		"My car": ["Yours", false], "Garage car": ["Parked", false], "Busy car": ["In use", false], "Far car": ["Ticket", true]}
	for child: Node in _list(VEHICLES).get_children():
		var title := _first(child)
		if not want.has(title):
			continue
		var value := child.find_child("Value", true, false) as Label
		var says := value.text if value != null else ""
		if title == "Timed car":
			if not says.contains(":"):
				bad.append("a ticketed car shows '%s', not its time left" % says)
		elif says != String(want[title][0]):
			bad.append("%s says '%s', want '%s'" % [title, says, want[title][0]])
		if (child is Button) != bool(want[title][1]):
			bad.append("%s %s be pressed" % [title, "can" if child is Button else "can't"])
		want.erase(title)
	if not want.is_empty():
		bad.append("missing on the list: %s" % str(want.keys()))
	# the Police app's plate rows, in a list of their own as its page hands them over
	var plates := _plates()
	var was := {"_lookup": plates.get(&"_lookup"), "_nearby": plates.get(&"_nearby"),
		"_nearby_asked_ms": plates.get(&"_nearby_asked_ms")}
	plates.set(&"_nearby_asked_ms", Time.get_ticks_msec())
	plates.set(&"_nearby", [{"plate": "ABC 123", "name": "Sedan", "distance": 4.0}])
	plates.set(&"_lookup", {"ok": true, "found": true, "plate": "OLD 111", "record": {"kind": "private", "name": "Sedan",
		"plate": "ABC 123", "owner": "Test Owner", "card": "1234", "old": ["OLD 111"], "stolen": true, "stolen_ago": 90,
		"possibly": true, "flag_ago": 600, "where": "impounded", "ticket": {"state": "due"}, "tickets": 2, "warrants": 1,
		"keys": 1, "history": [{"text": "Lock forced", "ago": 4000}]}})
	for row: Array in [["plates", ["ABC 123", "Run"]], ["plates_result", ["Test Owner", "ID card 1234", "Old plate",
			"Reported stolen", "Possibly stolen", "In the pound", "Parking ticket", "Warrants", "Lock forced"]]]:
		var page := VBoxContainer.new()
		var list := VBoxContainer.new()
		var title := Label.new()
		var status := Label.new()
		for c: Control in [title, status, list]:
			page.add_child(c)
		plates.call(&"fill_police", {"page": page, "list": list, "title": title, "status": status}, row[0])
		var words := _words(list)
		if title.text == "" or status.text == "":
			bad.append("the plate lookup (%s) has no title or status" % row[0])
		for text: String in row[1]:
			if not words.contains(text):
				bad.append("the plate lookup (%s) doesn't show '%s'" % [row[0], text])
		page.free()
	for key: String in was:
		plates.set(key, was[key])
	data["walked"] = walked


# ------------------------------------------------------------------ Leases

func _walk_leases(bad: Array[String], data: Dictionary) -> void:
	var l := _leases()
	var walked: Array = []
	await _open_app(LEASES)
	await _look(LEASES, ["Next lease ends in", "Your places", "Housing", "Garages", "Businesses"], "categories", bad, walked)
	l.call(&"_open_kind", "_mine")
	await _look(LEASES, ["Own Flat"], "yours", bad, walked)
	l.call(&"_open_kind", "flat")
	await _look(LEASES, ["Own Flat", "Free Flat", "Taken Flat", "Taken", "The Square"], "housing", bad, walked)
	for child: Node in _list(LEASES).get_children():
		if _first(child) == "Taken Flat" and child is Button:
			bad.append("a taken place opens")
	l.call(&"_open_kind", "garage")
	await _look(LEASES, ["Free Garage"], "garages", bad, walked)
	l.call(&"_open_place", "t_garage")
	await _look(LEASES, ["Lease 1 day", "Garages", "Price a day", "Your cash"], "a free place", bad, walked)
	if _all_words(LEASES).contains("Home computer"):
		bad.append("a free place says where to buy the home computer")
	if _all_words(LEASES).contains("Unlock doors") or _all_words(LEASES).contains("Saved setup"):
		bad.append("a free place shows the doors or a setup")
	l.call(&"_open_kind", "flat")
	l.call(&"_open_place", "t_own")
	await _look(LEASES, ["Unlock doors", "Renew 1 day", "Ends in", "closed, locked", "Saved setup", "Home computer",
		"$%d" % Npc.vendor_price(ItemDB.get_item(HEARTH), &"hardware_vendor"), "Hardware store, Downtown", "mark it on your map"],
		"your place", bad, walked)
	# with a computer standing there the row opens what it has, on or without power
	var one := {"name": "Test Computer", "power": true, "used": false, "online": true, "racks": 2, "boost": 15.0}
	l.set(&"_pc", {"pid": "t_own", "computers": [one]})
	l.call(&"_refresh")
	await _frames(4)
	if _all_words(LEASES).contains("Hardware store, Downtown"):
		bad.append("a home with a computer still says where to buy one")
	l.call(&"_open_computer")
	await _look(LEASES, ["Test Computer", "On", "Online", "Racks it reads", "Memory", "Disk", "Expansion card", "Overclock", "15%"],
		"the computer", bad, walked)
	one["power"] = false
	l.call(&"_refresh")
	await _look(LEASES, ["Test Computer", "No power", "splitter"], "the computer without power", bad, walked)
	_phone().call(&"_back_step")
	await _frames(4)
	if String(l.get(&"_mode")) != "place":
		bad.append("Back from the computer went to '%s'" % l.get(&"_mode"))
	l.set(&"_pc", {})
	(l.get(&"net") as FakeNet).tables["hardware_stock"] = []   # as while the switch is off
	l.call(&"_refresh")
	await _frames(4)
	if _all_words(LEASES).contains("Home computer"):
		bad.append("the home computer is advertised while nobody sells it")
	for saved: Array in [[{"saved": false}, ["Save setup", "Nothing saved yet"]],
			[{"saved": true, "items": 12, "standing": 3, "have": 8, "price": 340,
				"missing": [{"name": "Couch", "count": 2}, {"name": "Small printer", "count": 1}]},
				["Load setup", "$340", "12 items", "2x Couch, 1x Small printer"]]]:
		l.set(&"_setup", saved[0])
		l.set(&"_setup_pid", "t_own")
		l.call(&"_open_setup")
		await _look(LEASES, saved[1], "setup", bad, walked)
	await _back_through(LEASES, l, ["place", "places", "kinds"], bad)
	await _open_app(LEASES)
	l.call(&"_open_shops")
	await _look(LEASES, ["The city's shops", "Food and drink", "Clothes", "Other"], "businesses", bad, walked)
	l.call(&"_open_shop_list", "food")
	await _look(LEASES, ["Test Market", "Market Street", "Map"], "food shops", bad, walked)
	await _back_through(LEASES, l, ["shops", "kinds"], bad)
	var fake: FakeNet = l.get(&"net")
	fake.tables["city_shops"] = {}
	await _open_app(LEASES)
	if _all_words(LEASES).contains("Businesses"):
		bad.append("Businesses shows while the server lists none")
	fake.tables["listings"] = {}
	l.call(&"_refresh")
	await _look(LEASES, ["No places to lease"], "nothing to lease", bad, walked)
	data["walked"] = walked


# ------------------------------------------------------------------ long texts, quiet drawing, search

func _walk_long(bad: Array[String], data: Dictionary) -> void:
	var v := _vehicles()
	var l := _leases()
	var walked: Array = []
	var cars := _cars()
	for car: Dictionary in cars["cars"]:
		car["name"] = LONG
		car["where"] = LONG
		car["place"] = LONG
		if not (car["upgrades"] as Array).is_empty():
			car["upgrades"] = [{"slot": LONG, "label": LONG}]
	for row: Dictionary in cars["nearby"]:
		row["name"] = LONG
		row["owner"] = LONG_NAME
	for n: Dictionary in cars["notices"]:
		n["text"] = LONG + " " + LONG
	var keys := _keys()
	for node: String in keys["cars"]:
		keys["cars"][node]["name"] = LONG
		for k: Dictionary in keys["cars"][node]["keys"]:
			k["name"] = LONG_NAME
	for h: Dictionary in keys["held"]:
		h["name"] = LONG
		h["owner"] = LONG_NAME
	keys["near"][0]["name"] = LONG_NAME
	await _open_app(VEHICLES)
	_hold_cars(cars, keys)
	for step: Array in [["home", ""], ["away", ""], ["car", "t_stored"], ["car", "t_ticket"], ["car", "t_paid"],
			["upgrades", "t_stored"], ["keys_list", "t_ticket"], ["keys_give", "t_ticket"], ["keys_plates", "t_ticket"],
			["nearby", ""]]:
		v.call(&"_go", step[0], step[1])
		await _look(VEHICLES, [], "long %s %s" % [step[0], step[1]], bad, walked)
	var fake: FakeNet = l.get(&"net")
	for pid: String in fake.tables["listings"]:
		fake.tables["listings"][pid]["name"] = LONG
		fake.tables["listings"][pid]["area"] = LONG_NAME
		fake.tables["listings"][pid]["price_per_day"] = 1234567
	for id: String in fake.tables["city_shops"]:
		fake.tables["city_shops"][id]["name"] = LONG
		fake.tables["city_shops"][id]["area"] = LONG_NAME
	await _open_app(LEASES)
	await _look(LEASES, [], "long categories", bad, walked)
	l.call(&"_open_kind", "flat")
	await _look(LEASES, [], "long housing", bad, walked)
	l.call(&"_open_place", "t_own")
	await _look(LEASES, [], "long place", bad, walked)
	l.set(&"_setup", {"saved": true, "items": 120, "standing": 100, "have": 10, "price": 2500,
		"missing": [{"name": LONG, "count": 12}, {"name": LONG_NAME, "count": 1}]})
	l.set(&"_setup_pid", "t_own")
	l.call(&"_open_setup")
	await _look(LEASES, [], "long setup", bad, walked)
	l.call(&"_open_shops")
	l.call(&"_open_shop_list", "food")
	await _look(LEASES, [], "long shops", bad, walked)
	data["walked"] = walked


func _walk_quiet(bad: Array[String]) -> void:
	var v := _vehicles()
	await _open_app(VEHICLES)
	_hold_cars(_cars(), _keys())
	v.call(&"_go", "car", "t_stored")
	await _frames(3)
	var before: Array = _list(VEHICLES).get_children()
	v.call(&"_refresh")
	var after: Array = _list(VEHICLES).get_children()
	if after != before:
		bad.append("drawing a car again made new rows")
	v.call(&"_go", "car", "t_ticket")
	before = _list(VEHICLES).get_children()
	v.set(&"_state_ms", int(v.get(&"_state_ms")) - 5000)   # five seconds later: only the ticket's time changed
	v.call(&"_refresh")
	after = _list(VEHICLES).get_children()
	var fresh := 0
	for i in mini(before.size(), after.size()):
		if before[i] != after[i]:
			fresh += 1
	if after.size() != before.size() or fresh != 1:
		bad.append("a ticket's timer made %d rows new, want 1" % fresh)


func _walk_search(bad: Array[String], data: Dictionary) -> void:
	var search := _meta(&"hood_rp_phone_search")
	if search == null:
		bad.append("views/phone_search.gd is not running")
		return
	var v := _vehicles()
	var phone := _phone()
	_hold_cars(_cars(), _keys())
	var rows := {}
	for row: Dictionary in search.call(&"destinations", phone):
		rows[String(row["id"])] = row
	data["found"] = rows.keys()
	for id: String in ["leases_mine", "leases_flat", "leases_garage", "leases_businesses", "vehicles_away", "vehicles_nearby",
			"vehicles_car_t_stored"]:
		var app := LEASES if id.begins_with("leases") else VEHICLES
		if bool(_layout().call(&"can_open", phone, app)) != rows.has(id):
			bad.append("'%s' is %s the search" % [id, "in" if rows.has(id) else "not in"])
	if rows.has("leases_garage"):
		(rows["leases_garage"]["go"] as Callable).call(phone)
		await _frames(4)
		if String(phone.get(&"_page")) != "mod:" + LEASES or not _all_words(LEASES).contains("Free Garage"):
			bad.append("Garages from the search did not open")
	if rows.has("vehicles_car_t_stored"):
		(rows["vehicles_car_t_stored"]["go"] as Callable).call(phone)
		await _frames(4)
		if String(phone.get(&"_page")) != "mod:" + VEHICLES or String(v.get(&"_node")) != "t_stored" \
				or String(v.get(&"_mode")) != "car":
			bad.append("a car from the search did not open")


# ------------------------------------------------------------------ the server's lists

func _check_server() -> Dictionary:
	var bad: Array[String] = []
	var listings := {}
	var shops := {}
	for i in 60:   # they come once the city is in, the server looks every five seconds
		listings = _table("listings")
		shops = _table("city_shops")
		if not shops.is_empty() and listings.values().all(func(r: Dictionary) -> bool: return String(r.get("area", "")) != ""):
			break
		await _wait(0.5)
	if listings.is_empty():
		return _fail("the server lists no places")
	for pid: String in listings:
		if String((listings[pid] as Dictionary).get("area", "")) == "":
			bad.append("%s has no area" % pid)
	if shops.is_empty():
		bad.append("the server lists no shops")
	for id: String in shops:
		var shop: Dictionary = shops[id]
		if String(shop.get("name", "")) == "" or not shop.get("at") is Array or (shop["at"] as Array).size() != 3:
			bad.append("%s has no name or place" % id)
		if String(shop.get("name", "")).to_lower().contains("gun") and String(shop.get("kind", "")) != "guns":   # Licensed Guns is for sale: kind guns
			bad.append("a gun shop is listed: %s" % shop["name"])
	return _done(bad, "%d places with their area, %d shops" % [listings.size(), shops.size()],
		{"listings": listings, "shops": shops})


func _table(key: String) -> Dictionary:
	var t: Variant = net.shared(key, {})
	return t if t is Dictionary else {}


# ------------------------------------------------------------------ made-up answers

func _car(node: String, title: String, state: String, status: String, more := {}) -> Dictionary:
	var car := {"node": node, "name": title, "state": state, "status": status, "left": 0, "due": false, "fee": 0,
		"where": "", "plate": "ABC 123", "upgrades": [], "place": "Midtown", "driven": false}
	car.merge(more, true)
	return car


func _cars() -> Dictionary:
	var now := int(Time.get_unix_time_from_system())
	return {"ok": true, "on": true, "fee": 500, "cash": 800, "officer": true, "ticket_range": 8.0, "away_minutes": 5.0,
		"cars": [
			_car("t_stored", "Sedan", "stored", "stored", {"upgrades": [{"slot": "SPOILER", "label": "GT WING"}]}),
			_car("t_ticket", "Hatchback", "out", "ticketed", {"left": 60000, "ticket": {"left": 60000, "due": false}}),
			_car("t_stolen", "Stolen Coupe", "out", "stolen"),
			_car("t_paid", "Pickup", "impounded", "impounded", {"fee": 500}),
			_car("t_free", "Taken Van", "impounded", "impounded", {"theft": true})],
		"notices": [{"at": now - 7200, "text": "Your Pickup was towed to the pound.", "kind": "bad"},
			{"at": now - 90, "text": "Nobody used your Sedan for 5 minutes.", "kind": "info"}],
		"nearby": [
			{"node": "n1", "name": "Open car", "owner": "Some Body", "distance": 3.0, "away": 110},
			{"node": "n2", "name": "Timed car", "owner": "Some Body", "distance": 3.0, "ticket": {"left": 60000, "due": false}},
			{"node": "n3", "name": "Due car", "owner": "Some Body", "distance": 3.0, "ticket": {"left": 0, "due": true}},
			{"node": "n4", "name": "My car", "owner": "Me", "distance": 3.0, "mine": true},
			{"node": "n5", "name": "Garage car", "owner": "Some Body", "distance": 3.0, "off_street": true},
			{"node": "n6", "name": "Busy car", "owner": "Some Body", "distance": 3.0, "occupied": true},
			{"node": "n7", "name": "Far car", "owner": "Some Body", "distance": 25.0}]}


func _keys() -> Dictionary:
	var cars := {}
	for row: Array in [["t_stored", "stored"], ["t_ticket", "out"], ["t_stolen", "out"], ["t_paid", "impounded"],
			["t_free", "impounded"]]:
		var stolen: bool = row[0] == "t_stolen"
		cars[row[0]] = {"plate": "ABC 123", "name": "Stolen Coupe" if stolen else "Car", "where": row[1], "locked": true,
			"stolen": false, "told": stolen, "flagged": stolen, "flag_ago": 300, "fake": "", "fake_on": false,
			"keys": [{"id": "k1", "name": "Key Holder"}] if row[0] == "t_ticket" else []}
	return {"ok": true, "on": true, "fee": 250, "cash": 800, "max_spares": 3, "custom_price": 5000, "loose_fake": "",
		"cars": cars, "held": [{"node": "h1", "name": "Wagon", "plate": "XYZ 789", "owner": "A Friend", "locked": false,
			"where": "out"}], "near": [{"peer": 99, "name": "Near Player", "distance": 2.0}]}


## Show our own cars.
func _hold_cars(state: Dictionary, keys: Dictionary) -> void:
	var v := _vehicles()
	v.set(&"_state", state)
	v.set(&"_state_ms", Time.get_ticks_msec())
	_plates().set(&"_keys_state", keys)
	v.call(&"_refresh")


## Vehicles and the plates view as they are, to put back. Their asks go to a stand-in meanwhile.
func _take_cars() -> Dictionary:
	var v := _vehicles()
	var p := _plates()
	var fake := _fake_net()
	var was := {"state": v.get(&"_state"), "state_ms": v.get(&"_state_ms"), "net": v.get(&"net"),
		"keys": p.get(&"_keys_state"), "plates_net": p.get(&"net"), "fake": fake}
	v.set(&"net", fake)
	p.set(&"net", fake)
	return was


func _put_cars(was: Dictionary) -> void:
	var v := _vehicles()
	var p := _plates()
	v.set(&"net", was["net"])
	p.set(&"net", was["plates_net"])
	v.set(&"_state", was["state"])
	v.set(&"_state_ms", was["state_ms"])
	p.set(&"_keys_state", was["keys"])
	v.set(&"_ask_left", 0.0)
	v.call(&"_go", "home", "")
	(was["fake"] as Node).queue_free()


func _take_leases() -> Dictionary:
	var l := _leases()
	var fake := _fake_net()
	var ends := int(GameState.clock() * 86400.0) + 200000
	fake.tables = {
		"hardware_stock": [String(HEARTH)],
		"listings": {
			"t_own": {"name": "Own Flat", "kind": "flat", "price_per_day": 500, "area": "The Square"},
			"t_free": {"name": "Free Flat", "kind": "flat", "price_per_day": 700, "area": "The Square"},
			"t_taken": {"name": "Taken Flat", "kind": "flat", "price_per_day": 900, "area": "Old Brook"},
			"t_garage": {"name": "Free Garage", "kind": "garage", "price_per_day": 1000}},
		"leases": {"t_own": {"holder": "acct:tester", "ends_at": ends, "locked": true, "open": false},
			"t_taken": {"holder": "acct:somebody", "ends_at": ends, "locked": true, "open": false}},
		"city_shops": {"s1": {"name": "Test Market", "kind": "food", "area": "Market Street", "at": [0.0, 0.0, 0.0]},
			"s2": {"name": "Test Threads", "kind": "clothes", "area": "Pizza Row", "at": [0.0, 0.0, 0.0]},
			"hardware_test": {"name": "Test Hardware", "kind": "home", "area": "Downtown", "at": [0.0, 0.0, 0.0]},
			"s3": {"name": "Test Thing", "kind": "unheard_of", "area": "", "at": [0.0, 0.0, 0.0]}}}
	var was := {"net": l.get(&"net"), "setup": l.get(&"_setup"), "fake": fake}
	l.set(&"net", fake)
	return was


func _put_leases(was: Dictionary) -> void:
	var l := _leases()
	l.set(&"net", was["net"])
	l.set(&"_setup", was["setup"])
	l.set(&"_setup_pid", "")
	l.set(&"_pc", {})
	l.set(&"_status", "")
	l.set(&"_mode", "kinds")
	l.call(&"_refresh")
	(was["fake"] as Node).queue_free()


func _fake_net() -> FakeNet:
	var fake := FakeNet.new()
	fake.real = net
	add_child(fake)
	return fake


# ------------------------------------------------------------------ looking

func _open_app(app: String) -> void:
	var phone := _phone()
	_layout().call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	await _frames(2)
	_layout().call(&"open_app", phone, app)
	await _frames(3)


## The list the open page of this app shows its rows in.
func _list(app: String) -> Control:
	var view := _vehicles() if app == VEHICLES else _leases()
	var pages: Array = view.get(&"_pages")
	for entry: Dictionary in pages:
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return entry["list"]
	return (pages[0] as Dictionary)["list"]


## The screen that shows: has it these texts, and is every row and every word of it whole and inside the screen's width?
func _look(app: String, want: Array, what: String, bad: Array[String], walked: Array) -> void:
	await _frames(6)
	walked.append(what)
	var list := _list(app)
	if not list.is_visible_in_tree():
		bad.append("%s: the app is not on the screen" % what)
		return
	var words := _all_words(app)
	for text: String in want:
		if not words.contains(text):
			bad.append("%s: no '%s'" % [what, text])
	var page := list.get_parent().get_parent().get_parent()   # list, its margins, the scrolling box, the page
	var head := page.get_node_or_null(^"KitHeader") as Control
	if head == null or not head.is_visible_in_tree() or head.size.y < 10.0:
		bad.append("%s: no header" % what)
	else:
		_whole(head.get_node(^"Pad/Title") as Label, head, what, bad)
	if list.get_child_count() == 0:
		bad.append("%s: it is empty" % what)
	var end := 0.0
	for child: Node in list.get_children():
		var c := child as Control
		if c.size.x < 100.0 or c.size.y < 10.0 or c.get_global_rect().end.x > SCREEN.x + 0.5:
			bad.append("%s: row '%s' is %s at %s" % [what, _first(c), c.size, c.global_position])
		if c.position.y < end - 0.5:
			bad.append("%s: row '%s' lies over the one above" % [what, _first(c)])
		end = c.position.y + c.size.y
		var boxes: Array = c.find_children("*", "Button", true, false)   # a grid's buttons hold their own texts
		boxes.append(c)
		for box: Control in boxes:
			if box is Label:
				_whole(box as Label, box, what, bad)
			for l: Node in box.find_children("*", "Label", true, false):
				_whole(l as Label, box, what, bad)


func _whole(l: Label, box: Control, what: String, bad: Array[String]) -> void:
	if l == null or not l.is_visible_in_tree():
		return
	var rect := l.get_global_rect()
	var room := box.get_global_rect()
	if l.get_line_count() > l.get_visible_line_count() or rect.end.x > minf(room.end.x, SCREEN.x) + 0.5 \
			or rect.end.y > room.end.y + 0.5:
		bad.append("%s: '%s' is cut (%d of %d lines, %s in %s)" % [what, l.text, l.get_visible_line_count(),
			l.get_line_count(), rect, room])


## The game's Back, one step at a time: the screens it should go through, then out of the app.
func _back_through(app: String, view: Object, modes: Array, bad: Array[String]) -> void:
	var phone := _phone()
	for mode: String in modes:
		phone.call(&"_back_step")
		await _frames(4)
		if String(view.get(&"_mode")) != mode:
			bad.append("Back went to '%s', want '%s'" % [view.get(&"_mode"), mode])
	if String(phone.get(&"_page")) != "mod:" + app:
		bad.append("Back left %s before its first screen" % app)
	phone.call(&"_back_step")
	await _frames(4)
	if String(phone.get(&"_page")) == "mod:" + app:
		bad.append("Back on the first screen did not leave %s" % app)


func _all_words(app: String) -> String:
	return _words(_list(app))


## Every text in a control.
func _words(c: Node) -> String:
	var out := PackedStringArray()
	if c is Label:
		out.append((c as Label).text)
	for l: Node in c.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return "\n".join(out)


## A row's name.
func _first(c: Node) -> String:
	var l := c.find_child("Title", true, false) as Label
	return l.text if l != null else _words(c)


# ------------------------------------------------------------------ helpers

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


func _vehicles() -> Object:
	return _meta(&"hood_rp_vehicles")


func _plates() -> Object:
	return _meta(&"hood_rp_plates")


func _leases() -> Object:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	var v: Variant = (views as Dictionary).get("lease_window") if views is Dictionary else null
	return v as Object if v is Object and is_instance_valid(v) else null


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
