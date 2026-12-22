extends Node
## Tester checks for the city's shops (F4; server modules/stock_rooms.gd, hardware_store.gd, more_shops.gd, this client's
## parts/city_shops.gd and shop_rows.gd), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. Nothing is bought.
##
## Checks:
##   cityshops_engine    stock_rooms_selftest: the server's rules all pass.
##   cityshops_list      the four added shops and three bars are in this client's list exactly while their switch is on, with a kind and goods.
##   cityshops_shelves   the hardware store's shelves here show the server's plan, every thing on one shelf only.
##   cityshops_window    the hardware store's window on a scratch shopkeeper: its tabs hold every thing it sells, once each,
##                       and a stock room's numbers are what the window sells at most.

const CHECKS := ["cityshops_engine", "cityshops_list", "cityshops_shelves", "cityshops_window"]
const ENGINE_CHECKS := ["stock_room_rules", "stock_room_couriers", "stock_rooms", "more_shops", "hardware_store"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0

var net: Node
var Rows: GDScript
var _on := false
var _engine: Array = []


func setup(_hood, net_in: Node) -> void:
	net = net_in
	Rows = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("shop_rows.gd"))
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("stock_rooms_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"cityshops_engine":
			return await _check_engine()
		"cityshops_list":
			return _check_list()
		"cityshops_shelves":
			return _check_shelves()
		"cityshops_window":
			return _check_window()
	return _done(["no such check"], "")


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("stock_rooms_selftest", {}):
		return _done(["could not ask (RP not active)"], "")
	var waited := 0.0
	while _engine.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.size() <= since:
		return _done(["no answer within %.0f s" % WAIT], "")
	var bad: Array = []
	var seen: Array = []
	var said: Array = []
	for r: Dictionary in _engine[since].get("results", []):
		seen.append(String(r["name"]))
		said.append(String(r["detail"]))
		if not bool(r["ok"]):
			bad.append("%s: %s" % [r["name"], r["detail"]])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "; ".join(PackedStringArray(said)))


func _check_list() -> Dictionary:
	var bad: Array = []
	var some := false
	for row: Dictionary in Rows.ROWS:
		var id: StringName = row["id"]
		var on: bool = net.feature_on("bars" if bool(row.get("bar", false)) else "more_shops")
		some = some or on
		if TurfCatalog.business(id).is_empty() == on:
			bad.append("%s is in the list: %s, switched on: %s" % [id, not on, on])
		if StoreCatalog.kind_of(id) == &"" or StoreCatalog.product_ids(id).is_empty():
			bad.append("%s sells nothing here" % id)
	if some and Rows.shop_of(null) != &"":
		bad.append("nobody keeps a shop")
	return _done(bad, "four shops and three bars, in the list: %s" % some)


func _check_shelves() -> Dictionary:
	var plan: Dictionary = net.shared("shelf_plan", {})
	if plan.is_empty():
		return _done(["the hardware store is switched on and there is no plan"] if net.feature_on("hardware_store") else [], "off: the shelves are the game's own")
	var bad: Array = []
	var seen := {}
	for node: Node in get_tree().get_nodes_in_group(&"store_shelf"):
		var shelf := node as StoreShelf
		if shelf == null or shelf.business != Rows.HARDWARE or not plan.has(String(shelf.name)):
			continue
		for item: StringName in shelf.sold_items():
			if not (plan[String(shelf.name)] as Array).has(String(item)):
				bad.append("%s still has %s" % [shelf.name, item])
			if seen.has(item):
				bad.append("%s stands on two shelves" % item)
			seen[item] = true
	if seen.is_empty():
		bad.append("no shelf of the hardware store is here")
	return _done(bad, "%d things, each on one shelf" % seen.size())


func _check_window() -> Dictionary:
	var bad: Array = []
	var seller := Npc.new()   # never in the world: only its list is read
	seller.archetype = &"hardware_vendor"
	var stock: Array = seller.shop_catalog()
	if seller.shop_quantity(&"gear") != -1:
		bad.append("a shopkeeper nobody told us about has a number")
	seller.free()
	var count := 0
	for tab: Dictionary in Rows.tabs(stock):
		var goods: Array = Rows.narrow(stock, String(tab["id"]))
		count += goods.size()
		if goods.is_empty():
			bad.append("the tab %s is empty" % tab["label"])
	if count != stock.size() or stock.is_empty():
		bad.append("%d things on the tabs, %d sold" % [count, stock.size()])
	if Rows.tabbed() != net.feature_on("hardware_store"):
		bad.append("the window has tabs: %s" % Rows.tabbed())
	var window: Object = UIManager.find_window(&"shop")
	if window != null and Rows.tabbed():
		var one := Npc.new()
		one.archetype = &"hardware_vendor"
		var before: Variant = window.get(&"_vendor")
		window.set(&"_vendor", one)
		if not bool(window.call(&"_has_tabs")) or (window.call(&"_tab_defs") as Array).size() != Rows.tabs(stock).size():
			bad.append("the shop window doesn't show them (patches/hardware_tabs.gd)")
		window.set(&"_vendor", before)
		one.free()
	return _done(bad, "%d things on %d tabs" % [stock.size(), Rows.tabs(stock).size()])


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
