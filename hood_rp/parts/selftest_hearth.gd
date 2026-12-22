extends Node
## Tester checks for the home computer, Hearth 98 (J56): server modules/home_computer.gd, the four programs of
## computer/hearth_os.gd and the hardware store's shelf. Run by parts/selftest.gd. MIT License, Copyright (c) 2026
## Rekington. Same shape as parts/selftest_terminal.gd; the window checks use selftest_computers.gd fits().
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
##
## Checks (CHECKS):
##   hearth_engine      home_computer_selftest {}: the server's own checks on scratch data pass: the switches, the
##                      programs, a guest reads that it is locked, the lease's numbers, the boxes, the bills, the shop.
##   hearth_item        this client knows the computer, and the hardware store sells it exactly while the switch is on.
##   hearth_programs    the desktop shows only the programs that are switched on, also when that changes.
##   hearth_lease       Lease on made up numbers: its rows, and renewing needs two presses and sends the phone's message.
##   hearth_storage     Storage: a box picked shows what is in it, the pick stays when numbers come in.
##   hearth_production  Production: machines added up by kind, the boost in the miners, nothing to press.
##   hearth_bills       Bills: only a bill that can be paid can be pressed, twice, and it sends that bill's own message.
##   hearth_long        long names, many boxes and many bills stay on the screen.

const CHECKS := ["hearth_engine", "hearth_item", "hearth_programs", "hearth_lease", "hearth_storage",
	"hearth_production", "hearth_bills", "hearth_long"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0
const ENGINE := ["hearth_switches", "hearth_programs", "hearth_locked", "hearth_lease", "hearth_boxes", "hearth_bills",
	"hearth_shop"]
const ITEM := &"hood_rp_pc_hearth"

var hood
var net: Node
var _on := false
var _engine: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("home_computer_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	match check:
		"hearth_engine":
			return await _check_engine()
		"hearth_item":
			return _check_item()
		"hearth_programs":
			return await _check_window(_programs, "only what is switched on is shown")
		"hearth_lease":
			return await _check_window(_lease, "the lease is shown, renewing asks first and sends the phone's message")
		"hearth_storage":
			return await _check_window(_storage, "a box picked shows what is in it")
		"hearth_production":
			return await _check_window(_production, "machines added up by kind, nothing to press")
		"hearth_bills":
			return await _check_window(_bills, "a bill is paid in two presses with its own message")
		"hearth_long":
			return await _check_window(_long, "long names and lists stay on the screen")
	return _fail("no home computer check named " + check)


func _check_engine() -> Dictionary:
	await get_tree().create_timer(0.6).timeout
	var since := _engine.size()
	net.request("home_computer_selftest", {})
	if not await _wait(func() -> bool: return _engine.size() > since):
		return _fail("no home_computer_selftest_result within %.0f s" % WAIT)
	var d: Dictionary = _engine[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			return _fail("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")], d)
	for want: String in ENGINE:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_item() -> Dictionary:
	var item := ItemDB.get_item(ITEM)
	if item == null or item.placeable_scene == null or item.illegal:
		return _fail("this client does not know the home computer as a legal, placeable item")
	var on: bool = net.feature_on("home_computer") and net.feature_on("computers")
	var listed: Variant = net.shared("hardware_stock" if net.feature_on("hardware_store") else "furniture_stock", [])
	if not listed is Array or (listed as Array).has(String(ITEM)) != on:
		return _fail("switched on: %s, but the hardware store's list is %s" % [on, listed])
	var seller := Npc.new()   # never in the world: only its shelf is read
	seller.archetype = &"hardware_vendor" if net.feature_on("hardware_store") else &"furniture_vendor"
	var shelf: Array = seller.shop_stock()
	var price := seller.price_of(item)
	seller.free()
	if shelf.has(ITEM) != on:
		return _fail("switched on: %s, but it is on the hardware store's shelf: %s" % [on, not on])
	if shelf.size() < 5:
		return _fail("the hardware store lost its own goods: %d left" % shelf.size())
	return _pass("a legal item, $%d, %s" % [price, "on the hardware store's shelf" if on else "not sold while it is off"])


# ------------------------------------------------------------------ the windows

func _check_window(body: Callable, good: String) -> Dictionary:
	var os: Object = Engine.get_meta(&"hood_rp_computer_os") if Engine.has_meta(&"hood_rp_computer_os") else null
	if os == null:
		return _fail("views/computer_os.gd is not loaded")
	if os.live:
		return _skip("somebody sits at a computer")
	var paid: Array = []
	var ear := func(channel: String, data: Dictionary) -> void: paid.append([channel, data])
	os.paying.connect(ear)
	os.held = true   # made up bills: nothing is sent
	os.start("hearth", sample())
	os.skip_boot()
	await _frames(2)
	var bad: String = await body.call(os, paid)
	os.stop()
	os.held = false
	os.paying.disconnect(ear)
	return _pass(good) if bad == "" else _fail(bad)


func _fits(os: Object) -> String:
	var other: GDScript = load((get_script() as Script).resource_path.get_base_dir().path_join("selftest_computers.gd"))
	return other.fits(os.root)


func _open(os: Object, id: String) -> String:
	os.open_program(id)
	await _frames(3)
	if os.program != id:
		return "%s does not open" % id
	var bad := _fits(os)
	return "" if bad == "" else "%s: %s" % [id, bad]


## The text of one cell of a table's row.
func _cell(table: Object, row: int, col: int) -> String:
	var button: Button = table.row_button(row)
	if button == null:
		return "(no row)"
	var cells := button.find_children("*", "Label", true, false)
	return (cells[col] as Label).text if col < cells.size() else "(no cell)"


func _programs(os: Object, _paid: Array) -> String:
	var bad := _fits(os)
	if bad != "":
		return "desktop: " + bad
	for id: String in ["lease", "storage", "production", "bills"]:
		if os.root.find_child("Shortcut_" + id, true, false) == null:
			return "no shortcut for %s" % id
	os.open_program("bills")
	await _frames(2)
	var less := sample()
	less["programs"] = ["lease", "storage", "production"]
	(less["hearth"] as Dictionary).erase("bills")
	os.set_state(less)
	await _frames(2)
	if os.program != "" or os.root.find_child("Shortcut_bills", true, false) != null:
		return "Bills stays when invoices are switched off"
	os.open_program("bills")
	return "a program that is off opens" if os.program != "" else ""


func _lease(os: Object, paid: Array) -> String:
	var bad := await _open(os, "lease")
	if bad != "":
		return bad
	var table: Object = os.on_top().find_child("Table", true, false)
	if table.row_count() != 6 or _cell(table, 2, 1) != "$1,500 a day" or _cell(table, 5, 1) != "Only the leaseholder":
		return "the lease shows %d rows, rent \"%s\", access \"%s\"" % [table.row_count(), _cell(table, 2, 1), _cell(table, 5, 1)]
	var pay := os.on_top().find_child("Pay", true, false) as Button
	if pay == null or not pay.is_visible_in_tree() or pay.disabled:
		return "there is no Renew"
	pay.pressed.emit()
	if not paid.is_empty() or pay.text != "Pay $1,500?":
		return "the first press pays, or asks \"%s\"" % pay.text
	pay.pressed.emit()
	if paid != [["renew", {"property_id": "test_home", "days": 1}]]:
		return "the second press sent %s" % str(paid)
	pay.pressed.emit()
	if paid.size() != 1 or not pay.disabled:
		return "a third press pays again"
	var gang := sample()
	gang["hearth"]["lease"].merge({"gang": true, "holder": "Test gang", "people": ["Ann", "Bo"], "can_renew": false}, true)
	os.set_state(gang)
	await _frames(2)
	if table.row_count() != 7 or _cell(table, 6, 1) != "Bo":
		return "a gang's home does not list who has access"
	return "" if pay.disabled else "a lease that runs as long as it can may be renewed"


func _storage(os: Object, _paid: Array) -> String:
	var bad := await _open(os, "storage")
	if bad != "":
		return bad
	var boxes: Object = os.on_top().find_child("Boxes", true, false)
	var things: Object = os.on_top().find_child("Things", true, false)
	if boxes == null or things == null or boxes.row_count() != 3 or things.row_count() != 2:
		return "the boxes, or what is in the first, are not listed"
	if _cell(things, 0, 1) != "$1,250" or _cell(things, 1, 1) != "4":
		return "the things are counted as %s and %s" % [_cell(things, 0, 1), _cell(things, 1, 1)]
	if _cell(boxes, 1, 1) != "Empty" or _cell(boxes, 2, 1) != "Not opened":
		return "an empty box says \"%s\", one nobody opened \"%s\"" % [_cell(boxes, 1, 1), _cell(boxes, 2, 1)]
	boxes.row_button(1).pressed.emit()
	os.set_state(sample())
	await _frames(2)
	if boxes.selected != 1 or things.row_count() != 0 or not (things.get_node(^"Empty") as Control).is_visible_in_tree():
		return "the picked box is lost when new numbers come in"
	if os.on_top().find_child("Pay", true, false) != null:
		return "there is something to pay in Storage"
	var none := sample()
	none["hearth"]["boxes"] = []
	os.set_state(none)
	await _frames(2)
	return "" if boxes.row_count() == 0 and things.row_count() == 0 else "a home with no storage still lists some"


func _production(os: Object, _paid: Array) -> String:
	var bad := await _open(os, "production")
	if bad != "":
		return bad
	var table: Object = os.on_top().find_child("Table", true, false)
	if table.row_count() != 2:
		return "three machines of two kinds give %d rows" % table.row_count()
	if _cell(table, 0, 1) != "1 of 2" or _cell(table, 0, 2) != "$500" or _cell(table, 0, 3) != "$2,000":
		return "two printers, one running: %s, %s, %s" % [_cell(table, 0, 1), _cell(table, 0, 2), _cell(table, 0, 3)]
	if _cell(table, 1, 3) != "2.1800 KKN":   # 2 an hour and 9 %
		return "the boosted miner makes %s" % _cell(table, 1, 3)
	var body: Node = os.on_top().find_child("Body", true, false)
	for node: Node in body.find_children("*", "BaseButton", true, false):
		if not (node as BaseButton).disabled and not String(node.name).begins_with("Sort"):   # sorting is not changing
			return "%s can be pressed" % node.name
	return ""


func _bills(os: Object, paid: Array) -> String:
	var bad := await _open(os, "bills")
	if bad != "":
		return bad
	var table: Object = os.on_top().find_child("Table", true, false)
	var pay := os.on_top().find_child("Pay", true, false) as Button
	if table.row_count() != 3 or pay == null:
		return "the bills or the Pay button are missing"
	if not pay.disabled:
		return "Pay works with no bill picked"
	table.row_button(2).pressed.emit()   # parking: only to read
	if not pay.disabled:
		return "a bill that can't be paid here can be pressed"
	table.row_button(0).pressed.emit()
	pay.pressed.emit()
	table.row_button(1).pressed.emit()   # another bill: the question is gone
	if pay.text != "Pay":
		return "the question stays for another bill"
	pay.pressed.emit()
	if pay.text != "Pay $1,500?" or not paid.is_empty():
		return "the first press says \"%s\" and sent %s" % [pay.text, paid]
	var dearer := sample()
	dearer["hearth"]["bills"]["rows"][1]["owed"] = 1600
	os.set_state(dearer)
	await _frames(1)
	pay.pressed.emit()
	if not paid.is_empty():
		return "a bill that grew is paid without asking again"
	pay.pressed.emit()
	if paid != [["renew", {"property_id": "test_home", "days": 1}]]:
		return "paying the second bill sent %s" % str(paid)
	var none := sample()
	none["hearth"]["bills"] = {"total": 0, "rows": []}
	os.set_state(none)
	await _frames(2)
	return "" if pay.disabled and table.row_count() == 0 else "there is something to pay with no bills"


func _long(os: Object, _paid: Array) -> String:
	var big := sample()
	var long_name := "A very long name that goes on and on, far past the edge of any column it could stand in"
	var hearth: Dictionary = big["hearth"]
	var people: Array = []
	var boxes: Array = []
	var things: Array = []
	var rows: Array = []
	for i: int in 60:
		people.append("%s %d" % [long_name, i])
		things.append({"name": "%s %d" % [long_name, i], "count": 99999, "cash": false})
		rows.append({"kind": "ticket", "id": str(i), "title": long_name, "sub": long_name + ". " + long_name, "owed": 1234567,
			"left": 0, "warrant": false, "pay": {"channel": "police", "data": {"op": "pay", "id": str(i)}}})
	for i: int in 40:
		boxes.append({"id": "%d" % i, "name": "%s %d" % [long_name, i], "fresh": false, "more": 5, "things": things})
	hearth["lease"].merge({"name": long_name, "holder": long_name, "gang": true, "people": people}, true)
	hearth["boxes"] = boxes
	hearth["bills"] = {"total": 60 * 1234567, "rows": rows}
	os.set_state(big)
	for id: String in ["lease", "storage", "production", "bills"]:
		var bad := await _open(os, id)
		if bad != "":
			return bad
		if id == "bills":
			os.on_top().find_child("Table", true, false).row_button(0).pressed.emit()
			await _frames(2)
			bad = _fits(os)
			if bad != "":
				return "a long bill picked: " + bad
	return ""


## A made up home: two small printers (one without power), a boosted miner, three boxes and three bills.
static func sample() -> Dictionary:
	var renew := {"channel": "renew", "data": {"property_id": "test_home", "days": 1}}
	return {"home": "Test home", "racks": 1, "mining": true, "programs": ["lease", "storage", "production", "bills"],
		"coins": [{"id": "kastelkoin", "name": "KastelKoin", "tag": "KKN"}],
		"rows": [{"rack": "/r1", "rack_no": 1, "shelf": 1, "index": 0, "kind": "printer", "size": "small", "status": "run",
				"tray": 200.5, "cap": 400.0, "per_hour": 2000.0, "coin": "", "down": "", "pending": ""},
			{"rack": "/r1", "rack_no": 1, "shelf": 2, "index": 1, "kind": "printer", "size": "small", "status": "power",
				"tray": 300.0, "cap": 400.0, "per_hour": 2000.0, "coin": "", "down": "", "pending": ""},
			{"rack": "/r1", "rack_no": 1, "shelf": 3, "index": 2, "kind": "miner", "size": "large", "status": "run",
				"tray": 1.25, "cap": 40.0, "per_hour": 2.0, "coin": "kastelkoin", "down": "", "pending": ""}],
		"hearth": {"pid": "test_home", "boost": 9.0,
			"lease": {"name": "Test home", "left": 90000, "left_text": "1 day 1 hour (about 13 real minutes)", "price": 1500,
				"locked": true, "open": false, "can_renew": true, "holder": "Test Player", "gang": false, "people": []},
			"boxes": [{"id": "Fridge 1", "name": "Fridge 1", "fresh": false, "more": 0, "things": [
					{"name": "Cash", "count": 1250, "cash": true}, {"name": "Battery", "count": 4, "cash": false}]},
				{"id": "Fridge 2", "name": "Fridge 2", "fresh": false, "more": 0, "things": []},
				{"id": "Drawer", "name": "Drawer", "fresh": true, "more": 0, "things": []}],
			"bills": {"total": 1580, "rows": [
				{"kind": "ticket", "id": "7", "title": "Ticket: Speeding", "sub": "Police ticket, due in 5 h (3 real min)",
					"owed": 80, "left": 18000, "warrant": false, "pay": {"channel": "police", "data": {"op": "pay", "id": "7"}}},
				{"kind": "lease", "id": "test_home", "title": "Lease: Test home", "sub": "Ends in 5 h. One more day",
					"owed": 1500, "left": 18000, "warrant": false, "pay": renew},
				{"kind": "parking", "id": "car", "title": "Parking: Hatchback", "sub": "Move it within 2 h", "owed": 0,
					"left": 7200, "warrant": false, "pay": {}}]}}}


# ------------------------------------------------------------------ helpers

func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame


func _wait(done: Callable) -> bool:
	var waited := 0.0
	while waited < WAIT and not bool(done.call()):
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	return bool(done.call())


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
