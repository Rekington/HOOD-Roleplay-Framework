extends Node
## Tester checks for businesses (C1; server modules/businesses.gd and business_contracts.gd, docs/businesses.md, the screens
## in views/businesses.gd), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Nothing is bought, ordered or paid: the rules run on scratch rows, the screens on made-up answers.
##
## Checks:
##   biz_engine    business_selftest: the server's rules all pass (ENGINE_CHECKS). Also with the switch off: not_carried,
##                 no_resale and no_crafting are the money hole, over every shop and every item.
##   biz_refused   buying from far away, a shop that isn't there, and running or dealing for a shop that isn't yours are
##                 refused and cost nothing. While `businesses` is off: the state says so.
##   biz_shops     the game's marks here agree with the shared value `businesses`: an owned shop's shelf asks for money at
##                 the owner's price, a shop of the city at the game's. While off: no shop is owned.
##   biz_walk      on: Economy has the Business management button, its screens open and Back comes back. Off: no button.
##   biz_long      every business screen with the longest texts: on the screen, nothing cut; a payment asks before it does anything.
##   biz_buy_walk  on this server's own answers, as a player: Economy, Business management, Shops for sale, a district, a shop
##                 with its price, its page with Buy (standing in it) or Mark it on the map; then Leases, Businesses, its kind:
##                 the same shop shows its price and opens that same page. Fails when nothing is for sale. The buying and
##                 owning are the server's sale_listed and sale_owned (biz_engine).
##
## Uses the walking helpers of parts/selftest_phone_economy.gd (_open_app, _look, _press, _back_to, _all_text).

const CHECKS := ["biz_engine", "biz_refused", "biz_shops", "biz_walk", "biz_long", "biz_buy_walk"]
const ENGINE_CHECKS := ["live", "sale_listed", "sale_owned", "not_carried", "no_resale", "no_crafting", "part_worth", "rights", "prices", "takings", "till_class", "books", "fired_told", "order_strays", "shop_paid_once", "shop_traded", "shop_owner_gone",
	"wash_split", "wash_split_short", "wash_allow", "wash_base_clean", "wash_week", "wash_sold", "bag_rules", "wash_many", "wash_limit", "wash_two",   # data/till_wash.gd
	"wash_counter", "wash_staff", "wash_coins", "wash_excluded", "wash_books", "wash_crash_lost", "wash_crash_kept",
	"contract_late", "contract_paid", "contract_ends", "contract_sides", "contract_city", "contract_books"]
const FEATURE := "businesses"
const VIEW_META := &"hood_rp_businesses"
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0
const LONG := "Retired Corner Store of the Upper Heights"
const BIG := 99999999

var hood
var net: Node
var _on := false
var _engine: Array = []
var _states: Array = []
var _answers: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	for pair: Array in [["business_selftest_result", _engine], ["business_state", _states], ["business_result", _answers]]:
		var list: Array = pair[1]
		net.on(String(pair[0]), func(d: Variant) -> void:
			if d is Dictionary:
				list.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"biz_engine":
			return await _check_engine()
		"biz_refused":
			return await _check_refused()
		"biz_shops":
			return _check_shops()
		"biz_walk", "biz_long":
			return await _on_phone(check)
		"biz_buy_walk":
			return await _buy_walk()
	return _fail("no business check named " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("business_selftest", {}):
		return _fail("could not ask business_selftest (RP not active)")
	if not await _wait_for(_engine, since):
		return _fail("no business_selftest_result within %.0f s (server without modules/businesses.gd?)" % WAIT)
	var d: Dictionary = _engine[since]
	var seen: Array = []
	var bad := PackedStringArray()
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String(r.get("name", "")))
		if not bool(r.get("ok", false)):
			bad.append("%s: %s" % [r.get("name", "?"), r.get("detail", "")])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	if not bad.is_empty():
		return _fail("; ".join(bad), d)
	return _pass("the server's business checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_refused() -> Dictionary:
	if not net.feature_on(FEATURE):
		var since := _states.size()
		net.request("business", {"op": "state"})
		if not await _wait_for(_states, since):
			return _fail("no business_state within %.0f s" % WAIT)
		if bool((_states[since] as Dictionary).get("ok", true)):
			return _fail("businesses are off and the server still answers", _states[since])
		return _pass("off: the server says there are no businesses")
	var player = hood.player()
	var before: int = GameState.cash_count(player) if player != null else 0
	for ask: Array in [["business", {"op": "buy", "shop": "selftest_shop", "price": 1}], ["business", {"op": "buy", "shop": 7}],
			["business", {"op": "order", "shop": "selftest_shop", "basket": {"canned_beans": 1}, "cost": 0}],
			["business", {"op": "withdraw", "shop": "selftest_shop", "amount": 100}],
			["business", {"op": "answer", "yes": true}],
			["business_contract", {"op": "city", "shop": "selftest_shop"}],
			["business_contract", {"op": "pay", "shop": "selftest_shop", "id": "b0"}]]:
		await get_tree().create_timer(0.5, true, false, true).timeout   # one request of a kind per 0.3 s
		var since := _answers.size()
		net.request(String(ask[0]), ask[1])
		if not await _wait_for(_answers, since):
			return _fail("no business_result for %s within %.0f s" % [ask, WAIT])
		if bool((_answers[since] as Dictionary).get("ok", true)):
			return _fail("%s was not refused" % str(ask), _answers[since])
	var after: int = GameState.cash_count(player) if player != null else 0
	if after != before:
		return _fail("the refusals changed the pocket cash from %d to %d" % [before, after])
	return _pass("a shop that isn't there or isn't yours is refused, and it costs nothing")


func _check_shops() -> Dictionary:
	var all: Variant = net.shared("businesses", {})
	var ours: Dictionary = all if all is Dictionary else {}
	var bad: Array[String] = []
	var shelves := 0
	var owned := 0
	if not Stores.has_method(&"__hood_rp_unit_price"):
		return _fail("the client's shop patches are not live (hood_rp patches/business_stores_helpers.gd)")
	for key: Variant in StoreCatalog.KIND_OF:
		var id := StringName(String(key))
		if Stores.owned(id) != ours.has(String(id)):
			bad.append("%s: the game says owned %s, the server %s" % [id, Stores.owned(id), ours.has(String(id))])
		owned += 1 if Stores.owned(id) else 0
	if not net.feature_on(FEATURE) and not ours.is_empty():
		bad.append("businesses are off and the server still lists %d" % ours.size())
	for node: Node in get_tree().get_nodes_in_group(&"store_shelf"):
		var shelf := node as StoreShelf
		if shelf == null or shelf.business == &"" or shelf.is_retired():
			continue
		shelves += 1
		if shelf.unpaid_tag() != String(shelf.business):
			bad.append("a shelf of %s gives its goods away" % shelf.business)
		if not ours.has(String(shelf.business)):
			continue
		var prices: Dictionary = (ours[String(shelf.business)] as Dictionary).get("prices", {})
		for item: StringName in shelf.sold_items():
			if prices.has(String(item)) and shelf.price_of(item) != int(prices[String(item)]):
				bad.append("%s in %s shows %d, the owner asks %d" % [item, shelf.business, shelf.price_of(item), int(prices[String(item)])])
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad.slice(0, 6))))
	return _pass("%d shelves ask for money, %d shops owned by players" % [shelves, owned])


# ------------------------------------------------------------------ on the phone

func _on_phone(check: String) -> Dictionary:
	var eco := _eco()
	if eco == null or eco.call(&"_phone") == null or eco.call(&"_layout") == null or eco.call(&"_bank") == null:
		return _skip("the phone, its layout or the Economy app isn't here")
	var view: Variant = Engine.get_meta(VIEW_META) if Engine.has_meta(VIEW_META) else null
	if not view is Object or not is_instance_valid(view):
		return _fail("views/businesses.gd is not loaded")
	var was_open: bool = bool(eco.call(&"_phone").get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await get_tree().create_timer(0.8).timeout
	if not bool(eco.call(&"_phone").get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var bad: Array[String] = []
	var walked: Array = []
	await eco.call(&"_open_app")
	if check == "biz_walk":
		await _walk(eco, view, bad, walked)
	else:
		await _long(eco, view, bad, walked)
	eco.call(&"_phone").call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)), {"walked": walked})
	return _pass("%d screens, every one on the screen and nothing cut" % walked.size(), {"walked": walked})


func _walk(eco: Object, view: Object, bad: Array[String], walked: Array) -> void:
	await get_tree().create_timer(1.5).timeout   # the server's answers
	var list: Node = eco.call(&"_bank").call(&"shown_list")
	var btn: Node = list.find_child("Business", true, false) if list != null else null
	if not net.feature_on(FEATURE):
		if btn != null:
			bad.append("businesses are off and Economy has their button")
		if not String(eco.call(&"_all_text")).contains(hood.t("Coming soon")):
			bad.append("Business management does not say Coming soon")
		return
	await eco.call(&"_press", "Business", "business", "Business", bad, walked)
	await get_tree().create_timer(1.0).timeout
	list = eco.call(&"_bank").call(&"shown_list")
	if list != null and list.find_child("Sale", true, false) != null:
		await eco.call(&"_press", "Sale", "business", "Shops for sale", bad, walked)
		await eco.call(&"_back")
		if not String(view.call(&"screen_of")).begins_with("front/"):
			bad.append("Back from the shops for sale ends on %s" % view.call(&"screen_of"))
	await eco.call(&"_back_to", "home", bad)


func _long(eco: Object, view: Object, bad: Array[String], walked: Array) -> void:
	var bank: Object = eco.call(&"_bank")
	view.call(&"preview", _state(), _deals())
	bank.call(&"_open_business")
	var name_at := {"person": {"_person": 1}, "area": {"_area": LONG}, "buy": {"_area": LONG, "_sale": "selftest_sale"},
		"goods": {"_group": "Food and drink"}, "item": {"_group": "Food and drink", "_item": "selftest_0"}}
	for screen: String in ["front", "sale", "area", "buy", "shop", "stock", "goods", "item", "order", "till", "moves", "staff",
			"person", "near", "deals", "city", "room", "more", "trade"]:
		if screen != "front" and screen != "sale" and screen != "area" and screen != "buy":
			view.set(&"_shop", "selftest_shop")
		view.set(&"_basket", {"selftest_0": 20, "selftest_1": 12})
		view.call(&"go", screen, name_at.get(screen, {}))
		if screen == "till" or screen == "person":
			view.call(&"_want_amount", 1000000)
		await eco.call(&"_look", "business", "", bad, walked)
		if not String(view.call(&"screen_of")).begins_with(screen + "/"):
			bad.append("%s shows %s" % [screen, view.call(&"screen_of")])
	await _bag_counts(eco, view, bank, bad, walked)
	for row: Dictionary in _deals()["rows"]:
		view.call(&"go", "deal", {"_deal": String(row["id"])})
		await eco.call(&"_look", "business", "", bad, walked)
	view.call(&"go", "deal", {"_deal": "done_buyer"})
	await _asks_first(eco, bank, "PayNow", "Pay $", bad, walked)
	view.call(&"go", "order")
	await _asks_first(eco, bank, "OrderNow", "Pay $", bad, walked)
	view.call(&"_start_new")
	await eco.call(&"_look", "business", "", bad, walked)
	view.call(&"_pick_other", "selftest_other")
	await eco.call(&"_look", "business", "", bad, walked)
	view.call(&"go", "group", {"_group": ""})
	await eco.call(&"_look", "business", "", bad, walked)
	view.call(&"_pick_goods", (_state()["detail"] as Dictionary)["stock"][0])
	await eco.call(&"_look", "business", "", bad, walked)
	view.call(&"_pick_work", "Other work")
	await _asks_first(eco, bank, "Send", "send it?", bad, walked)
	view.call(&"preview", {}, {})
	bank.call(&"_go", "home")


## The way a player finds a shop to buy, on this server's own answers. Nothing is bought here.
func _buy_walk() -> Dictionary:
	if not net.feature_on(FEATURE):
		return _skip("businesses are off")
	var eco := _eco()
	var view: Variant = Engine.get_meta(VIEW_META) if Engine.has_meta(VIEW_META) else null
	if eco == null or eco.call(&"_phone") == null or eco.call(&"_layout") == null or eco.call(&"_bank") == null:
		return _skip("the phone, its layout or the Economy app isn't here")
	if not view is Object or not is_instance_valid(view):
		return _fail("views/businesses.gd is not loaded")
	var was_open: bool = bool(eco.call(&"_phone").get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await get_tree().create_timer(0.8).timeout
	if not bool(eco.call(&"_phone").get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var bad: Array[String] = []
	var walked: Array = []
	var picked: String = await _walk_economy(eco, view, bad, walked)
	if picked != "":
		await _walk_leases(eco, view, picked, bad, walked)
	eco.call(&"_phone").call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)), {"walked": walked})
	return _pass("%s is for sale on the phone with its price, in Economy and in Leases" % picked, {"walked": walked})


## Economy, Business management, Shops for sale, the district of the first shop, the shop: its name, its price, and Buy or
## the map. The shop's id, "" when the walk ended early.
func _walk_economy(eco: Object, view: Object, bad: Array[String], walked: Array) -> String:
	await eco.call(&"_open_app")
	await get_tree().create_timer(1.5).timeout   # the server's answers
	await eco.call(&"_press", "Business", "business", "Business", bad, walked)
	await get_tree().create_timer(1.5).timeout
	var state: Variant = view.get(&"_state")
	var sale: Array = (state as Dictionary).get("sale", []) if state is Dictionary else []
	if sale.is_empty():
		bad.append("the server lists no shop for sale: %s" % JSON.stringify(state).left(200))
		return ""
	var row: Dictionary = sale[0]
	var id := String(row["id"])
	await eco.call(&"_press", "Sale", "business", "Shops for sale", bad, walked)
	await eco.call(&"_press", ("Area_" + String(row["area"])).validate_node_name(), "business", "", bad, walked)
	await eco.call(&"_press", ("Sale_" + id).validate_node_name(), "business", "Shop for sale", bad, walked)
	if not String(view.call(&"screen_of")).begins_with("buy/") or String(view.get(&"_sale")) != id:
		bad.append("the shop's row opens %s, not its page" % view.call(&"screen_of"))
		return ""
	var text := String(eco.call(&"_all_text"))
	if not text.contains(String(row["name"])) or not text.contains(GameState.format_money(int(row["price"]))):
		bad.append("%s's page does not show its name and price" % id)
	var button := "Buy" if String((state as Dictionary).get("here", "")) == id else "Map"
	var list: Node = eco.call(&"_bank").call(&"shown_list")
	var btn: Control = list.find_child(button, true, false) as Control if list != null else null
	if btn == null or not btn.is_visible_in_tree() or btn.size.x < 1.0 or btn.size.y < 1.0:
		bad.append("%s's page has no %s button" % [id, button])
	return id


## Leases, Businesses, the shop's kind, the shop: it shows its price, and a tap opens its page in Business management.
func _walk_leases(eco: Object, view: Object, id: String, bad: Array[String], walked: Array) -> void:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	var leases: Variant = (views as Dictionary).get("lease_window") if views is Dictionary else null
	if not leases is Object:
		bad.append("views/lease_window.gd is not loaded")
		return
	var shops: Variant = net.shared("city_shops", {})
	if not shops is Dictionary or not (shops as Dictionary).has(id):
		bad.append("Leases, Businesses does not list %s" % id)
		return
	var price := GameState.format_money(int((view.call(&"sale_row", id) as Dictionary).get("price", 0)))
	eco.call(&"_layout").call(&"open_app", eco.call(&"_phone"), "hood_rp_leases")
	await get_tree().create_timer(0.5).timeout
	for step: String in ["Businesses", "Shops_" + String(((shops as Dictionary)[id] as Dictionary).get("kind", "")), "Shop_" + id]:
		await get_tree().create_timer(1.2).timeout   # the app draws again once a second
		var page: Node = null
		for entry: Dictionary in (leases as Object).get(&"_pages"):
			if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
				page = entry["list"]
		var node: Node = page.find_child(step.validate_node_name(), true, false) if page != null else null
		if not node is BaseButton or not (node as Control).is_visible_in_tree() or (node as Control).size.x < 1.0:
			bad.append("Leases: no %s to press" % step)
			return
		walked.append("leases/" + step)
		if step.begins_with("Shop_"):
			var said := PackedStringArray()
			for label: Node in node.find_children("*", "Label", true, false):
				said.append((label as Label).text)
			if not " ".join(said).contains(price):
				bad.append("Leases shows %s without its price %s: %s" % [id, price, " ".join(said)])
		(node as BaseButton).pressed.emit()
	await get_tree().create_timer(1.0).timeout
	if String(eco.call(&"_mode")) != "business" or not String(view.call(&"screen_of")).begins_with("buy/") or String(view.get(&"_sale")) != id:
		bad.append("the shop in Leases opens %s / %s, not its page in Business management" % [eco.call(&"_mode"), view.call(&"screen_of")])


## A bag offered can be answered, one being counted shows its bar and can be stopped, on both sides.
func _bag_counts(eco: Object, view: Object, bank: Object, bad: Array[String], walked: Array) -> void:
	var state := _state()
	for counting: bool in [false, true]:
		state["bag"]["counting"] = counting
		state["room"]["now"] = {"amount": BIG, "counting": counting, "seconds": 7, "of": 12}
		view.call(&"preview", state, _deals())
		for side: Array in [["front", ["BagStop", "BagBar"] if counting else ["BagYes", "BagNo"]], ["room", ["BagStop", "BagBar"] if counting else ["BagStop"]]]:
			view.call(&"go", side[0])
			await eco.call(&"_look", "business", "", bad, walked)
			var list: Node = bank.call(&"shown_list")
			for id: String in side[1]:
				var node: Control = list.find_child(id, true, false) as Control if list != null else null
				if node == null or not node.is_visible_in_tree() or node.size.x < 1.0 or node.size.y < 1.0:
					bad.append("%s: no %s while a bag is %s" % [side[0], id, "counted" if counting else "offered"])
	view.call(&"preview", _state(), _deals())
	view.set(&"_shop", "selftest_shop")
	view.set(&"_basket", {"selftest_0": 20, "selftest_1": 12})   # preview() empties it


## One press must ask and nothing else; the question still fits.
func _asks_first(eco: Object, bank: Object, button: String, question: String, bad: Array[String], walked: Array) -> void:
	await eco.call(&"_look", "business", "", bad, walked)
	var list: Node = bank.call(&"shown_list")
	var btn: Button = list.find_child(button, true, false) as Button if list != null else null
	if btn == null:
		bad.append("no %s button" % button)
		return
	btn.pressed.emit()
	await eco.call(&"_look", "business", "", bad, walked)
	var text := String(eco.call(&"_all_text"))
	if not text.contains(question) or not text.contains("?"):
		bad.append("one press on %s does not ask first" % button)


func _state() -> Dictionary:
	var stock: Array = []
	for i in 14:
		stock.append({"id": "selftest_%d" % i, "name": LONG, "group": ["Food and drink", "Materials", "Tools"][i % 3], "units": 9999 if i % 4 != 1 else 0,
			"price": 999, "normal": 900, "low": 720, "high": 1350, "cost": 700, "box": 60})
	var staff: Array = []
	for i in 6:
		staff.append({"n": i + 1, "name": "Maximiliana Featherstonehaugh", "rights": ["stock", "prices", "till", "hire"], "me": i == 5, "can": i != 5})
	var moves: Array = []
	var sales: Array = []
	for i in 10:
		moves.append([0, BIG if i % 2 == 0 else -BIG, "contract back", "Maximiliana Featherstonehaugh" if i % 3 != 0 else ""])
		sales.append([0, BIG, 1 + i % 2, LONG])
	var sale: Array = []
	for i in 9:
		sale.append({"id": "selftest_sale" if i == 0 else "selftest_sale%d" % i, "name": LONG, "price": BIG, "area": LONG if i < 5 else "Area %d" % i})
	return {"ok": true, "here": "selftest_sale", "max": 1, "sale": sale, "job": {"shop": "selftest_shop", "name": LONG},
		"bag": {"shop": LONG, "amount": BIG, "counting": false, "seconds": 60, "of": 12},
		"trade": {"name": LONG, "price": BIG, "signing": false, "seconds": 60},
		"guard": {"shop": "selftest_shop", "name": LONG, "cut": 100},
		"room": {"low": 500, "high": 5000, "step": 100, "near": [{"peer": 2, "name": "???"}, {"peer": 3, "name": "Maximiliana Featherstonehaugh"}]},
		"shops": [{"id": "selftest_shop", "name": LONG, "mine": true, "open": false, "till": BIG}],
		"detail": {"id": "selftest_shop", "name": LONG, "mine": true, "rights": ["stock", "prices", "till", "hire"], "open": false, "in": true,
			"stock": stock, "staff": staff, "near": [{"peer": 2, "name": "???"}, {"peer": 3, "name": "Maximiliana Featherstonehaugh"}],
			"order": {}, "guard": 100, "trade_most": 5000000, "today": BIG, "week": BIG, "back": BIG, "till": BIG, "moves": moves, "sales": sales}}


func _deals() -> Dictionary:
	var rows: Array = []
	for side: String in ["seller", "buyer"]:
		for state: String in ["open", "running", "done", "dispute", "paid", "failed"]:
			rows.append({"id": "%s_%s" % [state, side], "side": side, "title": "960 x " + LONG if state != "done" else "Other work", "with": LONG,
				"at": LONG, "kind": "goods" if state != "done" and state != "dispute" else "work", "state": state, "mine": side == "seller",
				"units": 960, "delivered": 60, "out": 60, "box": 60, "price": BIG, "half": side == "buyer", "asked": true, "minutes": 2880,
				"hours": 48, "live": ["open", "running", "done", "dispute"].has(state), "ended": 0, "may": true, "stock": true})
	var both: Array = []
	for i in 14:
		both.append("selftest_%d" % i)
	return {"ok": true, "shop": "selftest_shop", "rows": rows, "others": [{"id": "selftest_other", "name": LONG, "goods": both}],
		"city": {"title": "120 x " + LONG, "at": LONG, "price": BIG, "hours": 6.0}, "max_boxes": 16, "work_most": 25000, "goods_most": 2.0,
		"works": ["Cleaning", "Security", "Repairs", "Advertising", "Driving", "Other work"], "hours": [2, 6, 24, 48]}


# ------------------------------------------------------------------ helpers

func _eco() -> Object:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	var node: Variant = (views as Dictionary).get("selftest_phone_economy") if views is Dictionary else null
	return node as Object if node is Object else null


func _wait_for(list: Array, since: int) -> bool:
	var waited := 0.0
	while list.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	return list.size() > since


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
