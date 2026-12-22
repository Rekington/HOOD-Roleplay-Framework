extends Node
## Tester checks for the business computer, Ledgerline 2000 (J56): server modules/business_computer.gd, the five programs
## of computer/ledgerline_os.gd and the shops' own computers (parts/computer_screen.gd). Run by parts/selftest.gd. MIT
## License, Copyright (c) 2026 Rekington. Same shape as parts/selftest_hearth.gd; the window checks use
## selftest_computers.gd fits(). Nothing is bought, ordered or paid: the programs run on made up numbers, unsent.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
##
## Checks (CHECKS):
##   ledger_engine     business_computer_selftest {}: the switches, what each right opens, who is locked out, the days of
##                     the graph, the shops' computers have a monitor.
##   ledger_refused    asking for the computer of a shop that isn't there opens nothing and says why.
##   ledger_shops      every shop computer here runs Ledgerline exactly while the switch is on and a player runs the shop,
##                     with our screen flat on its glass; else the game's picture and the phone's way are left alone.
##   ledger_programs   the desktop shows only what the server lists, also when a right is taken away.
##   ledger_stock      kinds, goods, boxes: the order asks first, then sends the phone's message; none while a van comes.
##   ledger_prices     a step changes only the page, the button sends the phone's message, never past the limits.
##   ledger_takings    the graph's line is the days it was sent, the till's buttons send the phone's messages.
##   ledger_staff      rights, wage, letting go and offering a job: the phone's messages, two presses where it has two.
##   ledger_contracts  each state of a contract offers what the phone offers; a new one is sent with the phone's fields.
##   ledger_long       long names, big numbers and long lists stay on the screen.

const CHECKS := ["ledger_engine", "ledger_refused", "ledger_shops", "ledger_programs", "ledger_stock", "ledger_prices",
	"ledger_takings", "ledger_staff", "ledger_contracts", "ledger_long"]
const ENGINE := ["ledger_switches", "ledger_rights", "ledger_locked", "ledger_days", "ledger_place", "ledger_police"]
const ALL := ["stock", "prices", "takings", "staff", "contracts"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0

var hood
var net: Node
var _on := false
var _engine: Array = []
var _opened: Array = []
var _alerts: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	for pair: Array in [["business_computer_selftest_result", _engine], ["computer_open", _opened], ["alert", _alerts]]:
		var list: Array = pair[1]
		net.on(String(pair[0]), func(d: Variant) -> void:
			if d is Dictionary:
				list.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	match check:
		"ledger_engine":
			return await _check_engine()
		"ledger_refused":
			return await _check_refused()
		"ledger_shops":
			return _check_shops()
		"ledger_programs":
			return await _check_window(_programs, "only what this person may open is there")
		"ledger_stock":
			return await _check_window(_stock, "an order is made up, asked about and sent as the phone's")
		"ledger_prices":
			return await _check_window(_prices, "a price is set within its limits with the phone's message")
		"ledger_takings":
			return await _check_window(_takings, "the graph shows the days, the till sends the phone's messages")
		"ledger_staff":
			return await _check_window(_staff, "rights, wages and jobs go out as the phone's messages")
		"ledger_contracts":
			return await _check_window(_contracts, "every contract offers what the phone does, a new one is sent alike")
		"ledger_long":
			return await _check_window(_long, "long names and lists stay on the screen")
	return _fail("no business computer check named " + check)


func _check_engine() -> Dictionary:
	await get_tree().create_timer(0.6).timeout
	var since := _engine.size()
	net.request("business_computer_selftest", {})
	if not await _wait(func() -> bool: return _engine.size() > since):
		return _fail("no business_computer_selftest_result within %.0f s" % WAIT)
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


func _check_refused() -> Dictionary:
	await get_tree().create_timer(0.6).timeout
	var opened := _opened.size()
	var since := _alerts.size()
	net.request("computer", {"op": "shop", "shop": "no such shop"})
	var said := func() -> String:
		for a: Dictionary in _alerts.slice(since):
			if String(a.get("id", "")) == "computer":
				return String(a.get("text", ""))
		return ""
	await _wait(func() -> bool: return said.call() != "")
	if _opened.size() != opened:
		return _fail("the computer of a shop that does not exist opened")
	var on: bool = net.feature_on("computers") and net.feature_on("businesses") and net.feature_on("business_computer")
	var want := "That computer is gone" if on else "Computers are off here"
	if said.call() != want:
		return _fail("it says \"%s\", not \"%s\"" % [said.call(), want])
	return _pass("refused: %s" % want)


func _check_shops() -> Dictionary:
	var part: Object = Engine.get_meta(&"hood_rp_computer_screen") if Engine.has_meta(&"hood_rp_computer_screen") else null
	if part == null:
		return _fail("parts/computer_screen.gd is not loaded")
	var on: bool = net.feature_on("computers") and net.feature_on("businesses") and net.feature_on("business_computer")
	var run_by: Variant = net.shared("businesses", {})
	var ours := 0
	var all := 0
	for node: Node in get_tree().get_nodes_in_group(&"store_computer"):
		all += 1
		var id := String(node.get(&"business"))
		var want: bool = on and run_by is Dictionary and (run_by as Dictionary).has(id)
		if bool(part.runs(node)) != want or (String(part.shop_prompt(node)) != "") != want:
			return _fail("%s: it runs Ledgerline: %s, wanted %s" % [id, part.runs(node), want])
		var screen := node.get_node_or_null(^"Screen") as MeshInstance3D
		if screen != null and screen.visible != want:
			return _fail("%s: our screen shows: %s, wanted %s" % [id, screen.visible, want])
		if not want:
			continue
		ours += 1
		var monitor := node.get_node_or_null(^"Visual/Monitor") as Node3D
		if screen == null or monitor == null:
			return _fail("%s: the computer has no screen of ours" % id)
		var at := monitor.global_transform.orthonormalized().affine_inverse() * screen.global_transform
		if at.basis.z.dot(Vector3.BACK) < 0.99 or at.origin.distance_to(Vector3(0.0, 0.30235, 0.2534)) > 0.002:
			return _fail("%s: our screen is not on the glass (%s)" % [id, at])
	return _pass("%d of the %d shop computers here run Ledgerline%s" % [ours, all, "" if on else " (switched off)"])


# ------------------------------------------------------------------ the windows

func _check_window(body: Callable, good: String) -> Dictionary:
	var os: Object = Engine.get_meta(&"hood_rp_computer_os") if Engine.has_meta(&"hood_rp_computer_os") else null
	if os == null:
		return _fail("views/computer_os.gd is not loaded")
	if os.live:
		return _skip("somebody sits at a computer")
	var sent: Array = []
	var ear := func(channel: String, data: Dictionary) -> void: sent.append([channel, data.duplicate(true)])
	os.paying.connect(ear)
	os.held = true   # a made up shop: nothing is sent
	os.start("ledgerline", sample())
	os.skip_boot()
	await _frames(2)
	var bad: String = await body.call(os, sent)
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


func _table(os: Object, node_name: String) -> Object:
	return os.on_top().find_child(node_name, true, false)


func _cell(table: Object, row: int, col: int) -> String:
	var button: Button = table.row_button(row)
	if button == null:
		return "(no row)"
	var cells := button.find_children("*", "Label", true, false)
	return (cells[col] as Label).text if col < cells.size() else "(no cell)"


func _pick(os: Object, table: String, row: int) -> void:
	var b: Button = _table(os, table).row_button(row)
	if b != null:
		b.pressed.emit()


## The words of a button, "" when it is not there.
func _words(os: Object, node_name: String) -> String:
	var b := os.on_top().find_child(node_name, true, false) as Button
	return b.text if b != null and b.is_visible_in_tree() else ""


func _ticked(os: Object, node_name: String) -> bool:
	return bool((os.on_top().find_child(node_name, true, false) as Object).get(&"on"))


func _press(os: Object, node_name: String) -> void:
	var b := os.on_top().find_child(node_name, true, false) as Button
	if b != null and b.is_visible_in_tree() and not b.disabled:
		b.pressed.emit()


## Presses a button and reads what went out: `twice` when the phone asks first. Then the server is taken to have said no.
func _sends(os: Object, sent: Array, node_name: String, twice: bool, want: Array) -> String:
	sent.clear()
	if _words(os, node_name) == "":
		return "there is no %s" % node_name
	_press(os, node_name)
	if twice:
		if not sent.is_empty():
			return "%s does not ask first" % node_name
		if not _words(os, node_name).ends_with("?"):
			return "%s asks \"%s\"" % [node_name, _words(os, node_name)]
		_press(os, node_name)
	if sent != [want]:
		return "%s sent %s, not %s" % [node_name, sent, [want]]
	_press(os, node_name)
	_press(os, node_name)
	if sent.size() != 1:
		return "%s can be pressed again before the answer" % node_name
	os.answered(false, String((want[1] as Dictionary)["op"]), "Test")
	await get_tree().create_timer(0.5).timeout   # ledgerline_os.gd SOON: the buttons wake up again
	return ""


func _programs(os: Object, _sent: Array) -> String:
	var bad := _fits(os)
	if bad != "":
		return "desktop: " + bad
	for id: String in ALL:
		if os.root.find_child("Shortcut_" + id, true, false) == null:
			return "no shortcut for %s" % id
	os.open_program("takings")
	await _frames(2)
	var less := sample()
	less["programs"] = ["stock", "staff", "contracts"]
	less["ledger"]["shop"]["rights"] = ["stock"]
	less["ledger"].erase("days")
	os.set_state(less)
	await _frames(2)
	if os.program != "" or os.root.find_child("Shortcut_takings", true, false) != null:
		return "Takings stays when the right to the till is taken away"
	os.open_program("prices")
	if os.program != "":
		return "a program this person may not use opens"
	for id: String in ["stock", "staff", "contracts"]:
		bad = await _open(os, id)
		if bad != "":
			return bad
	for id: String in ["New", "Hire", "Pay", "Fire", "SetPrice"]:
		if _words(os, id) != "":
			return "%s is there for somebody who may only stock" % id
	return ""


func _stock(os: Object, sent: Array) -> String:
	var bad := await _open(os, "stock")
	if bad != "":
		return bad
	if _table(os, "Kinds").row_count() != 2 or _cell(_table(os, "Kinds"), 0, 1) != "1":
		return "two kinds of goods, one thing out: %d rows, \"%s\" out" % [_table(os, "Kinds").row_count(), _cell(_table(os, "Kinds"), 0, 1)]
	if _table(os, "Goods").row_count() != 2 or _cell(_table(os, "Goods"), 1, 1) != "Out":
		return "the goods of the first kind are not listed"
	if _words(os, "Order") != "":
		return "an empty order can be sent"
	bad = await _sends(os, sent, "Open", false, ["business", {"op": "open", "shop": "test_shop", "on": false}])
	if bad != "":
		return bad
	_press(os, "BoxesMore1")
	_press(os, "BoxesMore1")
	_pick(os, "Kinds", 1)
	_press(os, "BoxesMore1")
	os.set_state(sample())   # new numbers leave the order alone
	await _frames(2)
	bad = _fits(os)
	if bad != "":
		return "with an order made up: " + bad
	if _table(os, "Kinds").selected != 1 or _cell(_table(os, "Goods"), 0, 2) != "1":
		return "new numbers lose the picked kind or the order"
	_press(os, "Order")
	var dearer := sample()
	dearer["ledger"]["shop"]["stock"][0]["cost"] = 8
	os.set_state(dearer)
	_press(os, "Order")
	if not sent.is_empty() and String(sent[sent.size() - 1][1]["op"]) == "order":
		return "an order that got dearer is paid without asking again"
	os.set_state(sample())
	# 2 boxes of 10 at $7, 1 box of 4 at $20
	bad = await _sends(os, sent, "Order", true, ["business", {"op": "order", "shop": "test_shop",
		"basket": {"apple": 2, "nails": 1}, "cost": 220}])
	if bad != "":
		return bad
	os.open_program("prices")
	os.open_program("stock")
	await _frames(2)
	if _words(os, "Order") == "":
		return "the order is lost by looking at another program"
	var van := sample()
	van["ledger"]["shop"]["order"] = {"boxes": 3, "left": 3, "arrived": true, "seconds": 0}
	os.set_state(van)
	await _frames(2)
	if _words(os, "Order") != "" or _words(os, "BoxesMore1") != "" or _words(os, "Clear") != "":
		return "a second van can be ordered"
	os.set_state(sample())
	os.answered(true, "order", "Ordered.")
	return "" if _words(os, "Order") == "" else "what was ordered is still on the list"


func _prices(os: Object, sent: Array) -> String:
	var bad := await _open(os, "prices")
	if bad != "":
		return bad
	if _cell(_table(os, "Goods"), 0, 1) != "$10" or _cell(_table(os, "Goods"), 0, 2) != "$12":
		return "the prices are %s and %s" % [_cell(_table(os, "Goods"), 0, 1), _cell(_table(os, "Goods"), 0, 2)]
	if _words(os, "SetPrice") != "":
		return "a price that did not change can be set"
	_press(os, "PriceMore2")
	if not sent.is_empty() or _words(os, "SetPrice") != "Sell it for $13":
		return "a step sends something, or the button says \"%s\"" % _words(os, "SetPrice")
	bad = await _sends(os, sent, "SetPrice", false, ["business", {"op": "price", "shop": "test_shop", "item": "apple", "price": 13}])
	if bad != "":
		return bad
	for i: int in 6:
		_press(os, "PriceMore2")
	if _words(os, "SetPrice") != "Sell it for $15":
		return "past the limit it says \"%s\"" % _words(os, "SetPrice")
	_pick(os, "Kinds", 1)
	_press(os, "PriceMore3")   # a tenth of $100
	return "" if _words(os, "SetPrice") == "Sell it for $110" else "a big step gives \"%s\"" % _words(os, "SetPrice")


func _takings(os: Object, sent: Array) -> String:
	var bad := await _open(os, "takings")
	if bad != "":
		return bad
	var plot: Object = os.on_top().find_child("Plot", true, false)
	if plot == null or plot.line.size() != 7 or plot.line[6].y != 0.5 or plot.line[5].y != 1.0 or plot.line[0].y != 0.0:
		return "the last 7 days are drawn as %s" % [plot.line if plot != null else null]
	if (os.on_top().find_child("Best", true, false) as Label).text != "Best day: $2,000":
		return "the best day says \"%s\"" % (os.on_top().find_child("Best", true, false) as Label).text
	_press(os, "Span")
	(os.root.find_child("Pick_30", true, false) as Button).pressed.emit()
	_press(os, "Figure_n")
	if plot.line.size() != 10 or (os.on_top().find_child("Sum", true, false) as Label).text != "Together: 6":
		return "all sales together: \"%s\" over %d days" % [(os.on_top().find_child("Sum", true, false) as Label).text, plot.line.size()]
	if _cell(_table(os, "Sales"), 0, 1) != "$1,000" or _cell(_table(os, "Moves"), 0, 1) != "-$140":
		return "the last sale is %s, the last move %s" % [_cell(_table(os, "Sales"), 0, 1), _cell(_table(os, "Moves"), 0, 1)]
	if _words(os, "Figure_cash") != "" or _words(os, "Figure_top") != "":
		return "cash is there though the server sends none"
	var with_cash := sample()
	for day: Dictionary in with_cash["ledger"]["days"]:
		day.merge({"cash": floori(int(day["money"]) / 2.0), "top": floori(int(day["money"]) / 4.0)})
	os.set_state(with_cash)
	await _frames(2)
	bad = _fits(os)
	if bad != "":
		return "with cash: " + bad
	if _words(os, "Figure_cash") == "" or _words(os, "Figure_top") == "":
		return "the cash of a day can't be picked"
	_press(os, "Figure_top")
	if (os.on_top().find_child("Best", true, false) as Label).text != "Best day: $500":
		return "the biggest cash sale says \"%s\"" % (os.on_top().find_child("Best", true, false) as Label).text
	_press(os, "Figure_cash")
	if (os.on_top().find_child("Sum", true, false) as Label).text != "Together: $2,500":
		return "all cash together says \"%s\"" % (os.on_top().find_child("Sum", true, false) as Label).text
	os.set_state(sample())
	await _frames(2)
	if _words(os, "PutIn") != "":
		return "nothing can be put in"
	_press(os, "AmountMore4")
	bad = await _sends(os, sent, "PutIn", false, ["business", {"op": "deposit", "shop": "test_shop", "amount": 100}])
	if bad != "":
		return bad
	bad = await _sends(os, sent, "TakeOut", false, ["business", {"op": "withdraw", "shop": "test_shop", "amount": 100}])
	if bad != "":
		return bad
	_press(os, "AmountMore5")
	if _words(os, "TakeOut") != "":
		return "more than the till holds can be taken out"
	var new_shop := sample()
	new_shop["ledger"]["days"] = [{"n": 0, "units": 0, "money": 0}]
	os.set_state(new_shop)
	await _frames(2)
	return "" if plot.line.is_empty() and plot.message == "No history yet" else "a shop bought today has a graph"


func _staff(os: Object, sent: Array) -> String:
	var bad := await _open(os, "staff")
	if bad != "":
		return bad
	if _table(os, "People").row_count() != 2 or _cell(_table(os, "People"), 0, 1) != "Stock, Prices":
		return "who works here is not listed with their rights"
	if _words(os, "Pay") != "" or _words(os, "Fire") != "" or _words(os, "Hire") != "":
		return "there is something to press with nobody picked"
	_pick(os, "People", 0)
	await _frames(2)
	bad = _fits(os)
	if bad != "":
		return "somebody picked: " + bad
	if _words(os, "Right_stock") != "Stock" or _words(os, "Right_till") != "Till" or not _ticked(os, "Right_stock") \
			or _ticked(os, "Right_till"):
		return "the rights are not ticked as they are"
	if _words(os, "Pay") != "":
		return "a wage of nothing can be paid"
	_press(os, "WageMoreMore1")
	for row: Array in [["Right_till", false, {"op": "rights", "shop": "test_shop", "who": 4, "right": "till", "on": true}],
			["Right_stock", false, {"op": "rights", "shop": "test_shop", "who": 4, "right": "stock", "on": false}],
			["Pay", true, {"op": "wage", "shop": "test_shop", "who": 4, "amount": 100}],
			["Fire", true, {"op": "fire", "shop": "test_shop", "who": 4}]]:
		bad = await _sends(os, sent, row[0], row[1], ["business", row[2]])
		if bad != "":
			return bad
	_pick(os, "Near", 0)
	bad = await _sends(os, sent, "Hire", false, ["business", {"op": "hire", "shop": "test_shop", "peer": 9}])
	if bad != "":
		return bad
	_pick(os, "People", 1)   # yourself, and nobody you may change
	await _frames(2)
	for id: String in ["Pay", "Fire", "Right_stock", "WageMoreMore1"]:
		if _words(os, id) != "":
			return "%s is there for yourself" % id
	return ""


func _contracts(os: Object, sent: Array) -> String:
	var bad := await _open(os, "contracts")
	if bad != "":
		return bad
	var deals := _table(os, "Deals")
	if deals.row_count() != 11 or _cell(deals, 0, 1) != "The city":
		return "the city's offer and ten contracts give %d rows" % deals.row_count()
	var say := func(op: String, id: String, more: Dictionary = {}) -> Array:
		var d := {"op": op, "shop": "test_shop", "id": id}
		d.merge(more)
		return ["business_contract", d]
	# per row of the table: [button, asks first, what goes out]
	var want := {0: [["Act0", true, ["business_contract", {"op": "city", "shop": "test_shop"}]]],
		1: [["Act0", true, say.call("answer", "open_seller", {"yes": true})], ["Act1", false, say.call("answer", "open_seller", {"yes": false})]],
		2: [["Act0", false, say.call("load", "running_seller")]],
		3: [],
		4: [["Act0", true, say.call("settle", "dispute_seller", {"how": "back"})], ["Act1", true, say.call("settle", "dispute_seller", {"how": "half"})]],
		5: [],
		6: [["Act0", true, say.call("cancel", "open_buyer")]],
		7: [],
		8: [["Act0", true, say.call("pay", "done_buyer")], ["Act1", true, say.call("dispute", "done_buyer")]],
		9: [["Act0", true, say.call("settle", "dispute_buyer", {"how": "pay"})]],
		10: []}
	for row: int in want:
		_pick(os, "Deals", row)
		await _frames(2)
		bad = _fits(os)
		if bad != "":
			return "contract %d: %s" % [row, bad]
		for i: int in range((want[row] as Array).size(), 2):
			if _words(os, "Act%d" % i) != "":
				return "contract %d (%s) offers \"%s\"" % [row, _cell(deals, row, 2), _words(os, "Act%d" % i)]
		for act: Array in want[row]:
			bad = await _sends(os, sent, act[0], act[1], act[2])
			if bad != "":
				return "contract %d: %s" % [row, bad]
	_press(os, "New")
	await _frames(2)
	if _words(os, "Send") != "" or deals.is_visible_in_tree():
		return "a contract about nothing can be sent"
	_press(os, "By_offer")
	_pick(os, "With", 0)
	_pick(os, "What", 1)
	_pick(os, "Which", 0)
	_press(os, "NewBoxesMore1")
	_press(os, "NewPriceMore3")
	_press(os, "Hours6")
	await _frames(2)
	bad = _fits(os)
	if bad != "":
		return "a new contract: " + bad
	bad = await _sends(os, sent, "Send", true, ["business_contract", {"op": "offer", "shop": "test_shop", "to": "other_shop",
		"kind": "goods", "item": "apple", "what": "", "boxes": 2, "price": 150, "hours": 6}])
	if bad != "":
		return bad
	_press(os, "By_ask")
	_pick(os, "What", 0)
	_pick(os, "Which", 1)
	bad = await _sends(os, sent, "Send", true, ["business_contract", {"op": "ask", "shop": "test_shop", "to": "other_shop",
		"kind": "work", "item": "", "what": "Security", "boxes": 2, "price": 100, "hours": 6}])
	if bad != "":
		return bad
	os.answered(true, "ask", "Sent.")
	await _frames(1)
	return "" if deals.is_visible_in_tree() else "a contract that was sent stays open"


func _long(os: Object, _sent: Array) -> String:
	var big := sample()
	var long_name := "A very long name that goes on and on, far past the edge of any column it could stand in"
	var shop: Dictionary = big["ledger"]["shop"]
	var deals: Dictionary = big["ledger"]["deals"]
	var goods: Array = []
	for i: int in 60:
		goods.append({"id": "thing%d" % i, "name": "%s %d" % [long_name, i], "group": "%s %d" % [long_name, i % 12], "units": 99999,
			"price": 13000, "normal": 12000, "low": 9600, "high": 18000, "cost": 9000, "box": 60})
		(deals["rows"] as Array).append((deals["rows"][3] as Dictionary).merged({"id": "long%d" % i, "title": long_name, "with": long_name,
			"at": long_name, "price": 99999999}, true))
		(deals["others"] as Array).append({"id": "other%d" % i, "name": long_name, "goods": ["thing0", "thing1", "thing12"]})
	var people: Array = []
	var near: Array = []
	for i: int in 20:
		people.append({"n": i + 1, "name": long_name, "rights": ["stock", "prices", "till", "hire"], "me": false, "can": true})
		near.append({"peer": i + 100, "name": long_name})
	shop.merge({"name": long_name, "stock": goods, "staff": people, "near": near, "till": 99999999,
		"today": 99999999, "week": 99999999,
		"moves": [[0, -99999999, "contract back"]], "sales": [[0, 99999999, 1, long_name]]}, true)
	deals["city"] = {"title": long_name, "at": long_name, "price": 99999999, "hours": 6.0}
	big["home"] = long_name
	var days: Array = []
	for i: int in 30:
		days.append({"n": 9999, "units": 99999, "money": 99999999 * (i % 2)})
	big["ledger"]["days"] = days
	os.set_state(big)
	for id: String in ALL:
		var bad := await _open(os, id)
		if bad != "":
			return bad
		match id:
			"stock":
				_press(os, "BoxesMore1")
			"prices":
				_press(os, "PriceMore3")
			"staff":
				_pick(os, "People", 3)
				_pick(os, "Near", 3)
				_press(os, "WageMoreMore0")
			"contracts":
				_pick(os, "Deals", 14)
		await _frames(2)
		bad = _fits(os)
		if bad != "":
			return "%s, picked: %s" % [id, bad]
	_press(os, "New")
	_pick(os, "With", 3)
	_pick(os, "What", 1)
	_pick(os, "Which", 0)
	await _frames(2)
	var made := _fits(os)
	return "" if made == "" else "a new contract: " + made


## A made up shop of somebody who may do everything: three things in two kinds, one person who works there and yourself,
## ten days of takings, and the contracts of both sides.
static func sample() -> Dictionary:
	var rows: Array = []
	for side: String in ["seller", "buyer"]:
		for state: String in ["open", "running", "done", "dispute", "paid"]:
			var work: bool = state == "done" or state == "dispute"
			rows.append({"id": "%s_%s" % [state, side], "side": side, "title": "Cleaning" if work else "20 x Apple",
				"with": "Other shop", "at": "Test shop", "kind": "work" if work else "goods", "state": state, "mine": side == "buyer",
				"units": 20, "delivered": 10, "out": 0, "box": 10, "price": 300, "half": side == "buyer", "asked": side == "buyer",
				"minutes": 90, "hours": 24, "live": state != "paid", "ended": 0, "may": true, "stock": true})
	var days: Array = []
	for money: int in [0, 500, 0, 0, 1500, 0, 0, 0, 2000, 1000]:
		days.append({"n": ceili(float(money) / 1000.0), "units": floori(float(money) / 100.0), "money": money})
	return {"home": "Test shop", "programs": ALL.duplicate(), "ledger": {"days": days,
		"shop": {"id": "test_shop", "name": "Test shop", "mine": true, "rights": ["stock", "prices", "till", "hire"], "open": true,
			"in": true, "order": {}, "today": 1000, "week": 4500, "back": 6000, "till": 900,
			"moves": [[0, -140, "stock"], [0, 500, "put in"]], "sales": [[0, 1000, 1, "Nails"], [0, 40, 4, "Apple"]],
			"stock": [{"id": "apple", "name": "Apple", "group": "Food and drink", "units": 12, "price": 12, "normal": 10, "low": 8,
					"high": 15, "cost": 7, "box": 10},
				{"id": "bread", "name": "Bread", "group": "Food and drink", "units": 0, "price": 10, "normal": 10, "low": 8, "high": 15,
					"cost": 7, "box": 10},
				{"id": "nails", "name": "Nails", "group": "Materials", "units": 3, "price": 100, "normal": 100, "low": 80, "high": 150,
					"cost": 20, "box": 4}],
			"staff": [{"n": 4, "name": "Ann", "rights": ["stock", "prices"], "me": false, "can": true},
				{"n": 5, "name": "Bo", "rights": ["stock"], "me": true, "can": false}],
			"near": [{"peer": 9, "name": "Cy"}]},
		"deals": {"ok": true, "shop": "test_shop", "rows": rows, "others": [{"id": "other_shop", "name": "Other shop", "goods": ["apple"]}],
			"city": {"title": "10 x Apple", "at": "City shop", "price": 90, "hours": 6.0}, "max_boxes": 16, "work_most": 25000,
			"goods_most": 2.0, "works": ["Cleaning", "Security"], "hours": [2, 6, 24, 48]}}}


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
