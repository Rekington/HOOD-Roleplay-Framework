extends Node
## Business management in the Economy app (C1, feature `businesses`; docs/businesses.md). MIT, by Rekington.
## views/bank_app.gd draws these screens as its mode "business" and knows nothing else about them: attach, open, back, fill,
## tick, screen_of, summary (as views/market.gd). The shop's own computer opens them too (patches/business_computer.gd,
## open_shop). The server (modules/businesses.gd, business_contracts.gd) decides everything; a button is only shown to
## those who may press it. With the feature off nothing here is ever drawn.
##
## Screens (screen_of), each with Back to the one it came from (BACK_TO):
##   front     your shops, a job offered to you, Shops for sale
##   sale      the districts with a shop for sale -> area: its shops -> buy: one shop, its price
##   shop      one shop: open or closed, and Stock, Van, Till, Staff, Contracts, More
##   stock     the kinds of goods -> goods: one kind -> item: one thing: its price, boxes to order
##   order     the basket for the van, or the van on its way
##   till      what it holds, put in and take out -> moves: the last moves and sales
##   staff     who works here -> person: rights, wage, fire; near: offer a job to somebody beside you
##   deals     the contracts -> deal: one contract; city: the city's own
##   new       a new contract, one step at a time: who -> what -> terms
##   room      the owner in the shop's back room: a bag of somebody's cash, offered to whoever stands by (they answer on
##             their own front screen), counted with both standing there
##   more      sell the shop, or leave the job -> trade: the price, and who beside you is asked to buy it
##   cards     the shop's business cards, and card_print, card_list, card_who, card_one, card_sure: drawn by front_cards.gd
## Messages: `business` -> `business_state`, `business_result`; `business_contract` -> `business_contracts_state`.
## Tester: preview(state, contracts) shows made-up answers, go(screen) any screen.

const META := &"hood_rp_businesses"
const FEATURE := "businesses"
const GOOD := Color(0.35, 0.85, 0.4)
const OWED := Color(1.0, 0.75, 0.3)
const BAD := Color(0.95, 0.4, 0.35)
const PLAIN := Color(0.92, 0.92, 0.86)
const POLL := 4
const ASK_TIME := 4000     # ms a second press is waited for
const FEW := 6             # a list longer than this is put in groups
const VAN_BOXES := 32
const RIGHT_NAMES := {"stock": "Stock", "prices": "Prices", "till": "Till", "hire": "Hire"}
const TITLES := {"front": "Business", "sale": "Shops for sale", "area": "Shops for sale", "buy": "Shop for sale", "shop": "Shop",
	"stock": "Stock", "goods": "Stock", "item": "Stock", "order": "Van order", "till": "Till", "moves": "Till", "staff": "Staff",
	"person": "Staff", "near": "Offer a job", "deals": "Contracts", "deal": "Contract", "city": "City contract", "new": "New contract",
	"what": "New contract", "group": "New contract", "terms": "New contract", "room": "Back room", "more": "Shop", "trade": "Sell the shop",
	"cards": "Business cards", "card_print": "Print a card", "card_list": "Cards out", "card_who": "Cards out", "card_one": "Cards out",
	"card_sure": "Cancel card"}
const BACK_TO := {"sale": "front", "area": "sale", "buy": "area", "shop": "front", "stock": "shop", "goods": "stock", "item": "goods",
	"order": "shop", "till": "shop", "moves": "till", "staff": "shop", "person": "staff", "near": "staff", "deals": "shop",
	"deal": "deals", "city": "deals", "new": "deals", "what": "new", "group": "what", "terms": "what", "room": "shop", "more": "shop", "trade": "more",
	"cards": "shop", "card_print": "cards", "card_list": "cards", "card_who": "card_list", "card_one": "card_list", "card_sure": "card_one"}
const STATES := {"open": ["Waiting", OWED], "running": ["Running", GOOD], "done": ["Work done", OWED], "dispute": ["Disputed", BAD],
	"paid": ["Paid", GOOD], "refused": ["Refused", PLAIN], "withdrawn": ["Withdrawn", PLAIN], "unanswered": ["No answer", PLAIN],
	"failed": ["Out of time", BAD], "split": ["Half each", PLAIN], "given back": ["Money back", PLAIN]}

var hood
var net: Node
var _Row: GDScript
var _redraw := Callable()
var _state := {}
var _deals := {}
var _held := false       # made-up answers on show
var _screen := "front"
var _shop := ""          # the shop on show
var _area := ""
var _sale := ""
var _group := ""
var _item := ""
var _person := 0
var _deal := ""
var _basket := {}        # item -> boxes, for _shop
var _prices := {}        # item -> the price being set
var _amount := 0         # till and wages
var _new := {}           # the contract being made: {by: ask or offer, to, kind, item, what, boxes, price, hours}
var _confirm := ""
var _confirm_until := 0
var _poll := 0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	net.on("business_state", _on_state)
	net.on("business_contracts_state", _on_deals)
	net.active_changed.connect(func(_on: bool) -> void:
		_state = {}
		_deals = {}
		_forget_shop("")
		_screen = "front")


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ for the Economy app

func is_on() -> bool:
	return _held or net.feature_on(FEATURE)


func attach(redraw: Callable) -> void:
	_redraw = redraw


func open() -> void:
	_screen = "front"
	_confirm = ""
	_ask()


## The words on the Economy app's own button.
func summary() -> String:
	if not (_state.get("job", {}) as Dictionary).is_empty():
		return hood.t("Job offer")
	if not _part("trade").is_empty():
		return hood.t("Shop offer")
	if not _part("guard").is_empty():
		return hood.t("Protection")
	if not _part("bag").is_empty():
		return hood.t("Cash offer")
	var mine: int = _list(_state, "shops").size()
	return hood.t("None") if mine == 0 else str(mine)


func back() -> bool:
	_confirm = ""
	if _screen == "front":
		return false
	var to := String(BACK_TO.get(_screen, "front"))
	if _screen == "terms" and String(_new.get("kind", "")) == "goods":
		to = "group"
	elif _screen == "buy" and _area == "":
		to = "front"
	elif _screen == "group" and _group != "":
		to = "group"
		_group = ""
	elif _screen == "item" and _groups().size() <= 1:
		to = "stock"
	elif _screen == "card_one" and _cards() != null and _cards().shop_drills(_shop):
		to = "card_who"
	go(to)
	return true


func screen_of() -> String:
	return "%s/%s/%s/%s/%s/%d/%s" % [_screen, _shop, _area, _group, _item, _person, _deal]


## Once a second while it shows. False: draw it again.
func tick() -> bool:
	_poll += 1
	if _poll >= (1 if _counting() else POLL):
		_ask()
	if _confirm != "" and Time.get_ticks_msec() > _confirm_until:
		_confirm = ""
		return false
	return true


## For the Leases app's Businesses (views/lease_window.gd): this shop on the list for sale, {} when it is not on it.
func sale_row(id: String) -> Dictionary:
	return _find(_list(_state, "sale"), "id", id)


## Does this player work at that shop (its owner too)?
func works_in(id: String) -> bool:
	return _works(id)


## The server's answer again, without opening anything.
func ask_state() -> void:
	_ask()


## The shop's computer: this shop, on the phone. A shop of the city shows what it costs. The Leases app's Businesses too.
func open_shop(id: String) -> void:
	if not is_on():
		hood.ui.toast(hood.t("The city runs this shop."), 0)
		return
	var bank: Variant = (get_parent().get(&"views") as Dictionary).get("bank_app") if get_parent() != null \
		and get_parent().get(&"views") is Dictionary else null
	if not bank is Object or not (bank as Object).has_method(&"open_business"):
		return
	(bank as Object).call(&"open_business")   # first: opening the app puts these screens back on the front
	if _works(id):
		_show_shop(id)
		return
	_area = ""
	_sale = id
	_screen = "buy"   # if you work there the server's answer moves it on to the shop (_settle)
	_ask()
	_draw()


# ------------------------------------------------------------------ the server

func _ask() -> void:
	_poll = 0
	if _held or not is_on():
		return
	net.request("business", {"op": "state", "shop": _shop})
	if _shop != "":
		net.request("business_contract", {"op": "state", "shop": _shop})
		if _cards() != null:
			_cards().ask_state()


func _do(op: String, more := {}) -> void:
	_confirm = ""
	if _held:
		return
	var ask := {"op": op, "shop": _shop}
	ask.merge(more, true)
	net.request("business", ask)


func _contract(op: String, more := {}) -> void:
	_confirm = ""
	if _held:
		return
	var ask := {"op": op, "shop": _shop}
	ask.merge(more, true)
	net.request("business_contract", ask)


func _on_state(data: Variant) -> void:
	if _held or not data is Dictionary or _state == data:
		return
	var had: bool = not _detail().is_empty()
	_state = (data as Dictionary).duplicate(true)
	if had and _works(_shop) and _detail().is_empty():
		_ask.call_deferred()   # pushed because another shop let us go: this one's part comes with the answer
	_draw()


func _on_deals(data: Variant) -> void:
	if _held or not data is Dictionary or _deals == data:
		return
	_deals = (data as Dictionary).duplicate(true)
	_draw()


func _draw() -> void:
	if _redraw.is_valid():
		_redraw.call()


## Made-up answers for the tester; {} and {} ends it.
func preview(state: Dictionary, contracts: Dictionary) -> void:
	_held = not state.is_empty()
	_state = state
	_deals = contracts
	_forget_shop(String((state.get("detail", {}) as Dictionary).get("id", "")))
	_screen = "front"
	if not _held:
		_ask()
	_draw()


# ------------------------------------------------------------------ going

func go(screen: String, also := {}) -> void:
	_confirm = ""
	for key: String in also:
		set(key, also[key])
	if screen == "till" or screen == "person" or screen == "trade":
		_amount = 0
	elif screen == "room":
		_amount = int(_part("room").get("low", 0))
	_screen = screen
	_draw()


func _forget_shop(id: String) -> void:
	_shop = id
	_basket = {}
	_prices = {}
	_new = {}
	_group = ""
	_item = ""
	_person = 0
	_deal = ""
	_amount = 0


func _show_shop(id: String) -> void:
	if _shop != id:
		_forget_shop(id)
		_deals = {}
	_screen = "shop"
	_confirm = ""
	_ask()
	_draw()


func _set_up(key: String, value: Variant) -> void:
	_new[key] = value
	_draw()


## True on the second press.
func _sure(what: String) -> bool:
	if _confirm == what:
		_confirm = ""
		return true
	_confirm = what
	_confirm_until = Time.get_ticks_msec() + ASK_TIME
	_draw()
	return false


func _asked(what: String, question: String, plain: String) -> String:
	return question if _confirm == what else plain


# ------------------------------------------------------------------ what is known

static func _list(from: Dictionary, key: String) -> Array:
	var v: Variant = from.get(key)
	return v if v is Array else []


func _part(key: String) -> Dictionary:
	var v: Variant = _state.get(key)
	return v if v is Dictionary else {}


## A bag is being counted, ours or the one we gave.
func _counting() -> bool:
	var now: Variant = _part("room").get("now")
	return bool(_part("bag").get("counting", false)) or (now is Dictionary and bool((now as Dictionary).get("counting", false)))


func _works(id: String) -> bool:
	return not _find(_list(_state, "shops"), "id", id).is_empty()


## The shop on show, {} until the server has answered about it.
func _detail() -> Dictionary:
	var d: Variant = _state.get("detail")
	return d if d is Dictionary and String((d as Dictionary).get("id", "")) == _shop else {}


func _may(right: String) -> bool:
	return _list(_detail(), "rights").has(right)


func _inside() -> bool:
	return bool(_detail().get("in", false))


static func _find(rows: Array, key: String, value: Variant) -> Dictionary:
	for row: Variant in rows:
		if row is Dictionary and (row as Dictionary).get(key) == value:
			return row
	return {}


func _groups() -> Array:
	var out: Array = []
	for row: Dictionary in _list(_detail(), "stock"):
		if not out.has(row["group"]):
			out.append(row["group"])
	out.sort()
	return out


func _money(amount: int) -> String:
	return GameState.format_money(amount)


func _time(minutes: int) -> String:
	if minutes < 60:
		return hood.t("%d min") % maxi(minutes, 1)
	return hood.t("%d h") % ceili(float(minutes) / 60.0)


# ------------------------------------------------------------------ drawing

func fill(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	if not is_on():
		list.add_child(_Row.para(hood.t("No businesses on this server yet.")))
		return
	if _state.is_empty():
		list.add_child(_Row.para(hood.t("Connecting...")))
		return
	if not bool(_state.get("ok", false)):
		list.add_child(_Row.para(hood.t(String(_state.get("reason", "No businesses on this server yet.")))))
		return
	_settle()
	var title := String(TITLES.get(_screen, "Business"))
	match _screen:
		"shop", "more":
			_Row.set_header(entry["head"], String(_detail().get("name", hood.t(title))))
		"area":
			_Row.set_header(entry["head"], _area)
		"goods":
			_Row.set_header(entry["head"], hood.t(_group))
		_:
			_Row.set_header(entry["head"], hood.t(title))
	if not ["front", "sale", "area", "buy"].has(_screen) and _detail().is_empty():
		list.add_child(_Row.para(hood.t("Connecting...")))
		return
	if _screen.begins_with("card"):
		_cards().fill_shop(self, list, _screen, _shop)
		return
	call(StringName("_fill_" + _screen), list)


## The shop's business cards (views/front_cards.gd), null when that view is missing.
func _cards():
	var found: Variant = Engine.get_meta(&"hood_rp_front_cards") if Engine.has_meta(&"hood_rp_front_cards") else null
	return found if found is Object and is_instance_valid(found) else null


## What this screen showed is gone: the one before it.
func _settle() -> void:
	if not ["front", "sale", "area", "buy"].has(_screen) and not _works(_shop):
		_screen = "front"
	if _screen == "buy" and _find(_list(_state, "sale"), "id", _sale).is_empty():
		if _works(_sale):
			_forget_shop(_sale)
			_screen = "shop"
			_ask.call_deferred()
		elif (_state.get("signing", {}) as Dictionary).is_empty() and _area != "":
			_screen = "front"
	if _screen.begins_with("card"):   # no right to print (any more), or the card on show is gone
		if _cards() == null or _cards().shop_part(_shop).is_empty():
			_screen = "shop"
		elif _screen in ["card_who", "card_one", "card_sure"] and not _cards().shop_shows(_shop, _screen):
			_screen = "card_list"
	if _detail().is_empty():
		return
	if _screen == "room" and _part("room").is_empty():
		_screen = "shop"
	if _screen == "item" and _find(_list(_detail(), "stock"), "id", _item).is_empty():
		_screen = "stock"
	if _screen == "person" and _find(_list(_detail(), "staff"), "n", _person).is_empty():
		_screen = "staff"
	if _screen == "deal" and _find(_list(_deals, "rows"), "id", _deal).is_empty():
		_screen = "deals"
	if _screen == "city" and (_deals.get("city", {}) as Dictionary).is_empty():
		_screen = "deals"


func _named(what: String, node: Control) -> Control:
	node.name = what.validate_node_name()
	return node


func _action(list: VBoxContainer, id: String, text: String, press: Callable, colour := PLAIN) -> void:
	list.add_child(_named(id, _Row.action(text, press, colour)))


## Buttons that change a number: down and up by each step, between low and high.
func _stepper(list: VBoxContainer, value: int, low: int, high: int, steps: Array, pick: Callable) -> void:
	var entries: Array = []
	for way: int in [-1, 1]:
		for step: int in steps:
			var to := clampi(value + step * way, low, high)
			entries.append({"id": "%s%d" % ["Less" if way < 0 else "More", step], "title": "%s%d" % ["-" if way < 0 else "+", step],
				"press": pick.bind(to), "disabled": to == value})
	list.add_child(_Row.grid(entries, {"columns": steps.size()}))


# ------------------------------------------------------------------ the front, and buying

func _fill_front(list: VBoxContainer) -> void:
	var job: Dictionary = _state.get("job", {})
	if not job.is_empty():
		list.add_child(_Row.row(hood.t("Job offer"), String(job.get("name", "")), OWED))
		list.add_child(_Row.grid([{"id": "JobYes", "title": hood.t("Take it"), "press": _do.bind("answer", {"yes": true}), "colour": GOOD},
			{"id": "JobNo", "title": hood.t("No thanks"), "press": _do.bind("answer", {"yes": false})}], {"columns": 2}))
	_trade_offer(list)
	_guard_offer(list)
	_bag_offer(list)
	_signing_row(list)
	var shops := _list(_state, "shops")
	if not shops.is_empty():
		list.add_child(_Row.head(hood.t("Your work")))
	for row: Dictionary in shops:
		var on := bool(row["open"])
		list.add_child(_named("Shop_" + String(row["id"]), _Row.row(String(row["name"]), hood.t("Open") if on else hood.t("Closed"),
			GOOD if on else PhoneWindow.DIM, _show_shop.bind(String(row["id"])), hood.t("Yours") if bool(row["mine"]) else hood.t("Staff"))))
	if shops.is_empty() and job.is_empty():
		list.add_child(_Row.para(hood.t("You don't own a shop yet.")))
	var sale := _list(_state, "sale")
	if not sale.is_empty():
		_action(list, "Sale", hood.t("Shops for sale"), go.bind("sale"))


## A shop somebody beside this player sells them.
func _trade_offer(list: VBoxContainer) -> void:
	var trade := _part("trade")
	if trade.is_empty():
		return
	var price := int(trade.get("price", 0))
	list.add_child(_Row.row(hood.t("Shop offer"), _money(price), OWED, Callable(), String(trade.get("name", ""))))
	if bool(trade.get("signing", false)):
		list.add_child(_Row.row(hood.t("Signing the papers"), hood.t("%d s") % int(trade.get("seconds", 0)), OWED, Callable(),
			hood.t("Stay in the shop")))
	else:
		_action(list, "TradeYes", _asked("trade_answer", hood.t("Pay %s?") % _money(price), hood.t("Pay from the bank")),
			_press_sure.bind("trade_answer", {"yes": true}), GOOD)
	_action(list, "TradeNo", hood.t("No thanks"), _do.bind("trade_answer", {"yes": false}))


## Somebody in the shop asks its owner for protection money: the cut of the sales, yes or no.
func _guard_offer(list: VBoxContainer) -> void:
	var guard := _part("guard")
	if guard.is_empty():
		return
	list.add_child(_Row.row(hood.t("Protection"), hood.t("%d%% of sales") % int(guard.get("cut", 0)), OWED, Callable(), String(guard.get("name", ""))))
	list.add_child(_Row.grid([{"id": "GuardYes", "title": hood.t("Pay them"), "press": _do.bind("guard", {"yes": true}), "colour": GOOD},
		{"id": "GuardNo", "title": hood.t("No thanks"), "press": _do.bind("guard", {"yes": false})}], {"columns": 2}))


## Somebody's shop asks for a bag of this player's cash: the amount, yes or no, and the count.
func _bag_offer(list: VBoxContainer) -> void:
	var bag := _part("bag")
	if bag.is_empty():
		return
	list.add_child(_Row.row(hood.t("Your cash"), _money(int(bag.get("amount", 0))), OWED, Callable(), String(bag.get("shop", ""))))
	if bool(bag.get("counting", false)):
		_count_rows(list, bag)
		return
	list.add_child(_Row.grid([{"id": "BagYes", "title": hood.t("Hand it over"), "press": _do.bind("bag_answer", {"yes": true}), "colour": GOOD},
		{"id": "BagNo", "title": hood.t("No thanks"), "press": _do.bind("bag_answer", {"yes": false})}], {"columns": 2}))


func _count_rows(list: VBoxContainer, bag: Dictionary) -> void:
	var left := int(bag.get("seconds", 0))
	list.add_child(_Row.row(hood.t("Counting it"), hood.t("%d s") % left, OWED, Callable(), hood.t("Stay together")))
	var room := MarginContainer.new()   # a thin bar needs air above and below it in a list
	room.add_theme_constant_override(&"margin_top", 6)
	room.add_theme_constant_override(&"margin_bottom", 6)
	room.add_child(_Row.bar(1.0 - float(left) / float(maxi(int(bag.get("of", 1)), 1)), GOOD))
	list.add_child(_named("BagBar", room))
	_action(list, "BagStop", hood.t("Stop"), _do.bind("bag_stop"), BAD)


func _signing_row(list: VBoxContainer) -> void:
	var signing: Dictionary = _state.get("signing", {})
	if not signing.is_empty():
		list.add_child(_Row.row(hood.t("Signing the papers"), hood.t("%d s") % int(signing.get("seconds", 0)), OWED, Callable(),
			hood.t("Stay in the shop")))


func _fill_sale(list: VBoxContainer) -> void:
	var areas := {}
	for row: Dictionary in _list(_state, "sale"):
		areas[String(row["area"])] = int(areas.get(String(row["area"]), 0)) + 1
	var names := areas.keys()
	names.sort()
	var entries: Array = []
	for area: String in names:
		entries.append({"id": "Area_" + area, "title": area if area != "" else hood.t("Elsewhere"), "press": go.bind("area", {"_area": area}),
			"parts": [[str(areas[area]), PhoneWindow.DIM]]})
	if entries.is_empty():
		list.add_child(_Row.para(hood.t("Every shop is taken.")))
		return
	list.add_child(_Row.grid(entries, {"columns": 2}))


func _fill_area(list: VBoxContainer) -> void:
	for row: Dictionary in _list(_state, "sale"):
		if String(row["area"]) == _area:
			list.add_child(_named("Sale_" + String(row["id"]), _Row.row(String(row["name"]), _money(int(row["price"])), GOOD,
				go.bind("buy", {"_sale": String(row["id"])}))))
	if list.get_child_count() == 0:
		list.add_child(_Row.para(hood.t("Every shop is taken.")))


func _fill_buy(list: VBoxContainer) -> void:
	var row := _find(_list(_state, "sale"), "id", _sale)
	if row.is_empty():
		list.add_child(_Row.para(hood.t("This shop isn't for sale.")))
		return
	var price := int(row["price"])
	list.add_child(_Row.row(String(row["name"]), _money(price), GOOD, Callable(), String(row["area"])))
	_signing_row(list)
	if not (_state.get("signing", {}) as Dictionary).is_empty():
		return
	list.add_child(_Row.para(hood.t("It starts empty. You order the stock and set the prices.")))
	if String(_state.get("here", "")) != _sale:
		list.add_child(_Row.para(hood.t("Go there with the cash to buy it."), OWED))
		if row.get("at") is Array and (row["at"] as Array).size() == 3:
			_action(list, "Map", hood.t("Mark it on the map"), _mark.bind(row))
		return
	_action(list, "Buy", _asked("buy", hood.t("Pay %s?") % _money(price), hood.t("Buy with cash")), _buy.bind(price), GOOD)


func _mark(row: Dictionary) -> void:
	var at: Array = row["at"]
	MapWindow.set_marker(Vector3(float(at[0]), float(at[1]), float(at[2])))
	hood.ui.toast(hood.t("%s marked on your map.") % String(row.get("name", "")), 1)


func _buy(price: int) -> void:
	if _sure("buy"):
		_do("buy", {"shop": _sale, "price": price})


# ------------------------------------------------------------------ one shop

func _fill_shop(list: VBoxContainer) -> void:
	var d := _detail()
	var on := bool(d["open"])
	list.add_child(_Row.row(hood.t("The shop is"), hood.t("Open") if on else hood.t("Closed"), GOOD if on else BAD))
	if not _inside():
		list.add_child(_Row.para(hood.t("Come to the shop to run it."), OWED))
	elif _may("stock") or _may("prices"):
		_action(list, "Open", hood.t("Close the shop") if on else hood.t("Open the shop"), _do.bind("open", {"on": not on}),
			PLAIN if on else GOOD)
	var van: Dictionary = d.get("order", {})
	var live := _list(_deals, "rows").filter(func(r: Dictionary) -> bool: return bool(r["live"])).size()
	var entries: Array = []
	if bool(d.get("extra", false)):   # no shelves and no van (the laundromat): its own work is done at its counter
		list.add_child(_Row.para(hood.t("The work is done at the counter.")))
	else:
		entries.append({"id": "Stock", "title": hood.t("Stock"), "press": go.bind("stock"), "parts": [[_stock_text(), PhoneWindow.DIM]]})
	if _may("stock") and not bool(d.get("extra", false)):
		entries.append({"id": "Order", "title": hood.t("Van order"), "press": go.bind("order"),
			"parts": [[_van_text(van), OWED if not van.is_empty() else PhoneWindow.DIM]]})
	if _may("till"):
		entries.append({"id": "Till", "title": hood.t("Till"), "press": go.bind("till"), "parts": [[_money(int(d.get("till", 0))), GOOD]]})
	entries.append({"id": "Staff", "title": hood.t("Staff"), "press": go.bind("staff"),
		"parts": [[str(_list(d, "staff").size()), PhoneWindow.DIM]]})
	if not _list(d, "rights").is_empty():
		entries.append({"id": "Deals", "title": hood.t("Contracts"), "press": go.bind("deals"), "parts": [[str(live), OWED if live > 0 else PhoneWindow.DIM]]})
	if _cards() != null and not _cards().shop_part(_shop).is_empty():
		entries.append({"id": "Cards", "title": hood.t("Business cards"), "press": go.bind("cards"),
			"parts": [[str(int(_cards().shop_part(_shop).get("live", 0))), PhoneWindow.DIM]]})
	if not _part("room").is_empty():
		entries.append({"id": "Room", "title": hood.t("Back room"), "press": go.bind("room")})
	entries.append({"id": "More", "title": hood.t("More"), "press": go.bind("more")})
	list.add_child(_Row.grid(entries, {"columns": 2}))
	list.add_child(_Row.row(hood.t("Sales today"), _money(int(d.get("today", 0))), GOOD))
	list.add_child(_Row.row(hood.t("Last 7 days"), _money(int(d.get("week", 0))), GOOD))


func _stock_text() -> String:
	var n := 0
	for row: Dictionary in _list(_detail(), "stock"):
		n += int(row["units"])
	return hood.t("%d items") % n if n > 0 else hood.t("Empty")


func _van_text(van: Dictionary) -> String:
	if van.is_empty():
		return hood.t("None")
	if bool(van.get("arrived", false)):
		return hood.t("%d boxes out back") % int(van.get("left", 0))
	return hood.t("On its way")


func _fill_more(list: VBoxContainer) -> void:
	var d := _detail()
	if not bool(d.get("mine", false)):
		_action(list, "Quit", _asked("quit", hood.t("Really leave?"), hood.t("Leave this job")), _press_sure.bind("quit", {}), BAD)
		return
	if int(d.get("guard", 0)) > 0:
		list.add_child(_Row.row(hood.t("Protection"), hood.t("%d%% of sales") % int(d["guard"]), OWED))
		_action(list, "GuardStop", _asked("guard_stop", hood.t("Really stop?"), hood.t("Stop paying")), _press_sure.bind("guard_stop", {}), BAD)
	var gives := int(d.get("back", 0))
	list.add_child(_Row.row(hood.t("The city pays"), _money(gives), GOOD))
	list.add_child(_Row.para(hood.t("What is on the shelves goes with it.")))
	if int(d.get("till", 0)) > 0:
		list.add_child(_Row.para(hood.t("Empty the till first."), OWED))
	elif not _inside():
		list.add_child(_Row.para(hood.t("Come to the shop to sell it."), OWED))
	else:
		_action(list, "Sell", _asked("sell", hood.t("Sell for %s?") % _money(gives), hood.t("Sell it to the city")),
			_press_sure.bind("sell", {"price": gives}), BAD)
		if int(d.get("trade_most", 0)) > 0:
			_action(list, "Trade", hood.t("Sell it to a player"), go.bind("trade"))


func _fill_trade(list: VBoxContainer) -> void:
	list.add_child(_Row.row(hood.t("Your price"), _money(_amount), PLAIN))
	_stepper(list, _amount, 0, int(_detail().get("trade_most", 0)), [1000, 10000, 100000], _want_amount)
	list.add_child(_Row.para(hood.t("Stock and staff go with it.")))
	var near := _list(_detail(), "near")
	for row: Dictionary in near if _amount > 0 else []:
		var key := "trade%d" % int(row["peer"])
		list.add_child(_named("Trade_%d" % int(row["peer"]), _Row.row(String(row["name"]),
			_asked(key, hood.t("Sell to them?"), hood.t("Ask")), GOOD, _offer_trade.bind(key, int(row["peer"])))))
	if near.is_empty():
		list.add_child(_Row.para(hood.t("Nobody stands by you.")))


func _offer_trade(key: String, peer: int) -> void:
	if _sure(key):
		_do("trade", {"peer": peer, "price": _amount})


func _fill_room(list: VBoxContainer) -> void:
	var room := _part("room")
	var now: Dictionary = room.get("now", {})
	if not now.is_empty():
		list.add_child(_Row.row(hood.t("A bag of cash"), _money(int(now.get("amount", 0))), OWED))
		if bool(now.get("counting", false)):
			_count_rows(list, now)
		else:
			list.add_child(_Row.para(hood.t("Waiting for an answer.")))
			_action(list, "BagStop", hood.t("Never mind"), _do.bind("bag_stop"), BAD)
		return
	var low := int(room.get("low", 0))
	var high := int(room.get("high", 0))
	var step := maxi(int(room.get("step", 100)), 1)
	_amount = clampi(_amount, low, high)
	list.add_child(_Row.row(hood.t("A bag of cash"), _money(_amount), PLAIN))
	_stepper(list, _amount, low, high, [step, step * 10], _want_amount)
	var near := _list(room, "near")
	for row: Dictionary in near:
		list.add_child(_named("Bag_%d" % int(row["peer"]), _Row.row(String(row["name"]), hood.t("Ask"), GOOD,
			_do.bind("bag", {"peer": int(row["peer"]), "amount": _amount}))))
	if near.is_empty():
		list.add_child(_Row.para(hood.t("Nobody stands by you.")))


func _press_sure(op: String, more: Dictionary) -> void:
	if _sure(op):
		_do(op, more)


# ------------------------------------------------------------------ stock, prices, the van

func _fill_stock(list: VBoxContainer) -> void:
	var groups := _groups()
	_room_row(list)
	if groups.is_empty():
		list.add_child(_Row.para(hood.t("Nothing to sell here.")))
		return
	if groups.size() == 1:
		_goods_rows(list, String(groups[0]))
		return
	var entries: Array = []
	for group: String in groups:
		var out := 0
		for row: Dictionary in _list(_detail(), "stock"):
			if row["group"] == group and int(row["units"]) <= 0:
				out += 1
		entries.append({"id": "Group_" + group, "title": hood.t(group), "press": go.bind("goods", {"_group": group}),
			"parts": [[hood.t("%d out") % out, BAD]] if out > 0 else [[hood.t("Stocked"), GOOD]]})
	list.add_child(_Row.grid(entries, {"columns": 2}))


## How full the stock room is, for a shop that has one (server modules/stock_rooms.gd).
func _room_row(list: VBoxContainer) -> void:
	var room: Variant = _detail().get("room")
	if room is Array and (room as Array).size() == 2:
		list.add_child(_named("Room", _Row.row(hood.t("Stock room"), hood.t("%d of %d boxes") % [int(room[0]), int(room[1])],
			OWED if int(room[0]) >= int(room[1]) else PLAIN)))


func _fill_goods(list: VBoxContainer) -> void:
	_goods_rows(list, _group)


func _goods_rows(list: VBoxContainer, group: String) -> void:
	for row: Dictionary in _list(_detail(), "stock"):
		if String(row["group"]) == group:
			var units := int(row["units"])
			list.add_child(_named("Item_" + String(row["id"]), _Row.row(String(row["name"]), hood.t("%d left") % units if units > 0 else hood.t("Out"),
				PLAIN if units > 0 else BAD, go.bind("item", {"_item": String(row["id"]), "_group": group}))))


func _fill_item(list: VBoxContainer) -> void:
	var row := _find(_list(_detail(), "stock"), "id", _item)
	list.add_child(_Row.row(String(row["name"]), hood.t("%d left") % int(row["units"]), PLAIN))
	var price := int(row["price"])
	list.add_child(_Row.row(hood.t("Your price"), _money(price), GOOD, Callable(), hood.t("Normally %s") % _money(int(row["normal"]))))
	if not _inside():
		list.add_child(_Row.para(hood.t("Come to the shop to run it."), OWED))
		return
	if _may("prices") and int(row["high"]) > int(row["low"]):
		var want := clampi(int(_prices.get(_item, price)), int(row["low"]), int(row["high"]))
		var big := maxi(int(row["normal"]) / 10, 1)
		_stepper(list, want, int(row["low"]), int(row["high"]), [1, big] if big > 1 else [1], _want_price)
		if want != price:
			_action(list, "SetPrice", hood.t("Sell it for %s") % _money(want), _set_price.bind(want), GOOD)
	if _may("stock") and int(row["cost"]) > 0:
		var boxes := int(_basket.get(_item, 0))
		list.add_child(_Row.row(hood.t("Boxes to order"), str(boxes), OWED if boxes > 0 else PLAIN, Callable(),
			hood.t("%d in a box, %s") % [int(row["box"]), _money(int(row["cost"]) * int(row["box"]))]))
		_stepper(list, boxes, 0, boxes + maxi(VAN_BOXES - _boxes(), 0), [1], _want_boxes)
		if _boxes() > 0:
			_action(list, "ToOrder", hood.t("See the order"), go.bind("order"))


func _want_price(to: int) -> void:
	_prices[_item] = to
	_draw()


func _set_price(to: int) -> void:
	_prices.erase(_item)
	_do("price", {"item": _item, "price": to})


func _want_boxes(to: int) -> void:
	if to <= 0:
		_basket.erase(_item)
	else:
		_basket[_item] = to
	_draw()


func _boxes() -> int:
	var n := 0
	for item: String in _basket:
		n += int(_basket[item])
	return n


func _fill_order(list: VBoxContainer) -> void:
	var van: Dictionary = _detail().get("order", {})
	if not van.is_empty():
		list.add_child(_Row.row(hood.t("Delivery"), _van_text(van), OWED))
		var where: String = hood.t("Carry the boxes in and throw them at a shelf.") if bool(_detail().get("shelves", true)) \
			else hood.t("Carry the boxes in and set them down by the counter.")
		list.add_child(_Row.para(where if bool(van.get("arrived", false)) else hood.t("The van stops by the shop.")))
		return
	var total := 0
	for item: String in _basket:
		var row := _find(_list(_detail(), "stock"), "id", item)
		if row.is_empty():
			continue
		var cost := int(row["cost"]) * int(row["box"]) * int(_basket[item])
		total += cost
		list.add_child(_named("Line_" + item, _Row.row("%d x %s" % [int(_basket[item]), String(row["name"])], _money(cost), PLAIN,
			go.bind("item", {"_item": item, "_group": String(row["group"])}))))
	if total <= 0:
		list.add_child(_Row.para(hood.t("Pick goods under Stock first.")))
		_action(list, "ToStock", hood.t("Stock"), go.bind("stock"))
		return
	list.add_child(_Row.row(hood.t("From the till"), _money(total), OWED))
	_room_row(list)
	if not _inside():
		list.add_child(_Row.para(hood.t("Come to the shop to run it."), OWED))
		return
	_action(list, "OrderNow", _asked("order", hood.t("Pay %s?") % _money(total), hood.t("Order the van")), _order.bind(total), GOOD)


func _order(total: int) -> void:
	if _sure("order"):
		_do("order", {"basket": _basket.duplicate(), "cost": total})


# ------------------------------------------------------------------ the till

func _fill_till(list: VBoxContainer) -> void:
	var till := int(_detail().get("till", 0))
	list.add_child(_Row.row(hood.t("In the till"), _money(till), GOOD))
	list.add_child(_named("Moves", _Row.row(hood.t("Moves and sales"), "", PLAIN, go.bind("moves"))))
	if not _may("till"):
		return
	if not _inside():
		list.add_child(_Row.para(hood.t("Come to the shop to run it."), OWED))
		return
	list.add_child(_Row.row(hood.t("Amount"), _money(_amount), PLAIN))
	_stepper(list, _amount, 0, 1000000, [10, 100, 1000], _want_amount)
	if _amount > 0:
		list.add_child(_Row.grid([{"id": "PutIn", "title": hood.t("Put in"), "press": _do.bind("deposit", {"amount": _amount})},
			{"id": "TakeOut", "title": hood.t("Take out"), "press": _do.bind("withdraw", {"amount": _amount}), "disabled": _amount > till}],
			{"columns": 2}))


func _want_amount(to: int) -> void:
	_amount = to
	_draw()


func _fill_moves(list: VBoxContainer) -> void:
	var sales := _list(_detail(), "sales")
	if not sales.is_empty():
		list.add_child(_Row.head(hood.t("Sales")))
	for sale: Array in sales:
		var what := String(sale[3])
		list.add_child(_Row.row(what if int(sale[2]) <= 1 else hood.t("%d items") % int(sale[2]), _money(int(sale[1])), GOOD))
	var moves := _list(_detail(), "moves")
	if not moves.is_empty():
		list.add_child(_Row.head(hood.t("Moves")))
	for move: Array in moves:
		var amount := int(move[1])
		list.add_child(_Row.row(hood.t(String(move[2]).capitalize()), _money(amount), GOOD if amount > 0 else BAD, Callable(),
			String(move[3]) if move.size() > 3 else ""))
	if sales.is_empty() and moves.is_empty():
		list.add_child(_Row.para(hood.t("Nothing yet.")))


# ------------------------------------------------------------------ staff

func _fill_staff(list: VBoxContainer) -> void:
	var staff := _list(_detail(), "staff")
	for row: Dictionary in staff:
		var rights := PackedStringArray()
		for right: String in row["rights"]:
			rights.append(hood.t(String(RIGHT_NAMES.get(right, right))))
		list.add_child(_named("Person_%d" % int(row["n"]), _Row.row(String(row["name"]), hood.t("You") if bool(row["me"]) else "", PLAIN,
			go.bind("person", {"_person": int(row["n"])}), ", ".join(rights))))
	if staff.is_empty():
		list.add_child(_Row.para(hood.t("Nobody works here yet.")))
	if _may("hire"):
		if _inside():
			_action(list, "Hire", hood.t("Offer a job"), go.bind("near"), GOOD)
		else:
			list.add_child(_Row.para(hood.t("Come to the shop to hire."), OWED))


func _fill_near(list: VBoxContainer) -> void:
	var near := _list(_detail(), "near")
	for row: Dictionary in near:
		list.add_child(_named("Near_%d" % int(row["peer"]), _Row.row(String(row["name"]), hood.t("Offer"), GOOD,
			_do.bind("hire", {"peer": int(row["peer"])}))))
	if near.is_empty():
		list.add_child(_Row.para(hood.t("Stand next to them in the shop.")))


func _fill_person(list: VBoxContainer) -> void:
	var row := _find(_list(_detail(), "staff"), "n", _person)
	list.add_child(_Row.row(String(row["name"]), hood.t("You") if bool(row["me"]) else "", PLAIN))
	if not _inside():
		list.add_child(_Row.para(hood.t("Come to the shop to run it."), OWED))
		return
	if bool(row["can"]):
		list.add_child(_Row.head(hood.t("They may use")))
		var entries: Array = []
		for right: String in RIGHT_NAMES:
			if not _may(right) or (right == "hire" and not bool(_detail().get("mine", false))):
				continue
			var on: bool = (row["rights"] as Array).has(right)
			entries.append({"id": "Right_" + right, "title": hood.t(String(RIGHT_NAMES[right])), "selected": on,
				"parts": [[hood.t("Yes") if on else hood.t("No"), GOOD if on else PhoneWindow.DIM]],
				"press": _do.bind("rights", {"who": _person, "right": right, "on": not on})})
		if not entries.is_empty():
			list.add_child(_Row.grid(entries, {"columns": 2}))
	if _may("till") and not bool(row["me"]):
		list.add_child(_Row.row(hood.t("Wage from the till"), _money(_amount), PLAIN))
		_stepper(list, _amount, 0, int(_detail().get("till", 0)), [10, 100, 1000], _want_amount)
		if _amount > 0:
			_action(list, "Pay", _asked("wage", hood.t("Pay %s?") % _money(_amount), hood.t("Pay them")),
				_press_sure.bind("wage", {"who": _person, "amount": _amount}), GOOD)
	if bool(row["can"]):
		_action(list, "Fire", _asked("fire", hood.t("Really let them go?"), hood.t("Let them go")), _press_sure.bind("fire", {"who": _person}), BAD)


# ------------------------------------------------------------------ contracts

func _fill_deals(list: VBoxContainer) -> void:
	if String(_deals.get("shop", "")) != _shop:
		list.add_child(_Row.para(hood.t("Connecting...")))
		return
	var rows := _list(_deals, "rows")
	var city: Dictionary = _deals.get("city", {})
	if _may("prices") and not city.is_empty():
		list.add_child(_named("City", _Row.row(hood.t("The city wants goods"), _money(int(city["price"])), GOOD, go.bind("city"))))
	if _may("till") or _may("prices"):
		if _list(_deals, "others").is_empty():
			list.add_child(_Row.para(hood.t("No other business to deal with yet.")))
		else:
			_action(list, "New", hood.t("New contract"), _start_new)
	for live: bool in [true, false]:
		var some := rows.filter(func(r: Dictionary) -> bool: return bool(r["live"]) == live)
		if not some.is_empty():
			list.add_child(_Row.head(hood.t("Now") if live else hood.t("Finished")))
		for row: Dictionary in some:
			var state: Array = STATES.get(String(row["state"]), [String(row["state"]), PLAIN])
			list.add_child(_named("Deal_" + String(row["id"]), _Row.row(String(row["title"]), hood.t(String(state[0])), state[1],
				go.bind("deal", {"_deal": String(row["id"])}), String(row["with"]))))
	if rows.is_empty():
		list.add_child(_Row.para(hood.t("No contracts.")))


func _fill_city(list: VBoxContainer) -> void:
	var city: Dictionary = _deals.get("city", {})
	list.add_child(_Row.row(String(city["title"]), _money(int(city["price"])), GOOD))
	list.add_child(_Row.row(hood.t("Bring it to"), String(city["at"]), PLAIN))
	list.add_child(_Row.row(hood.t("Time"), hood.t("%d h") % int(city["hours"]), PLAIN))
	list.add_child(_Row.para(hood.t("From your own stock, one a day.")))
	_action(list, "CityTake", _asked("city", hood.t("Set the goods aside?"), hood.t("Take it")), _contract_sure.bind("city", "city", {}), GOOD)


func _contract_sure(what: String, op: String, more: Dictionary) -> void:
	if _sure(what):
		_contract(op, more)


func _fill_deal(list: VBoxContainer) -> void:
	var c := _find(_list(_deals, "rows"), "id", _deal)
	var id := {"id": _deal}
	var seller := String(c["side"]) == "seller"
	var goods := String(c["kind"]) == "goods"
	var state := String(c["state"])
	var says: Array = STATES.get(state, [state, PLAIN])
	list.add_child(_Row.row(String(c["title"]), _money(int(c["price"])), GOOD if seller else OWED,
		Callable(), hood.t("You deliver, they pay") if seller else hood.t("They deliver, you pay")))
	list.add_child(_Row.row(hood.t("With"), String(c["with"]), PLAIN))
	if goods:
		list.add_child(_Row.row(hood.t("Goes to"), String(c["at"]), PLAIN))
	list.add_child(_Row.row(hood.t("State"), hood.t(String(says[0])), says[1]))
	if bool(c["live"]):
		list.add_child(_Row.row(hood.t("Time left"), _time(int(c["minutes"])), OWED))
	if goods and state == "running":
		list.add_child(_Row.row(hood.t("Delivered"), hood.t("%d of %d") % [int(c["delivered"]), int(c["units"])], GOOD))
	var may := bool(c["may"])
	match state:
		"open":
			if not may:
				return
			if bool(c["mine"]):
				_action(list, "Cancel", _asked("cancel", hood.t("Really take it back?"), hood.t("Take it back")),
					_contract_sure.bind("cancel", "cancel", id), BAD)
				return
			list.add_child(_Row.para(hood.t("The goods are set aside when you say yes.") if seller and goods
				else hood.t("They are paid when it is done.") if seller else hood.t("The money leaves the till when you say yes.")))
			_action(list, "Yes", _asked("yes", hood.t("Really agree?"), hood.t("Agree")), _contract_sure.bind("yes", "answer",
				{"id": _deal, "yes": true}), GOOD)
			_action(list, "No", hood.t("Refuse"), _contract.bind("answer", {"id": _deal, "yes": false}), BAD)
		"running":
			var couriers: Variant = Engine.get_meta(&"hood_rp_business_couriers") if Engine.has_meta(&"hood_rp_business_couriers") else null
			if goods and couriers is Object and bool((couriers as Object).call(&"fill_deal", self, list, c)):
				return   # a courier brings it (views/business_couriers.gd, J21)
			if not seller or not bool(c["stock"]):
				return
			if goods:
				var left := int(c["units"]) - int(c["delivered"]) - int(c["out"])
				if left > 0 and _inside():
					_action(list, "Load", hood.t("Take out a box"), _contract.bind("load", id), GOOD)
				elif left > 0:
					list.add_child(_Row.para(hood.t("Get the boxes at your shop."), OWED))
				list.add_child(_Row.para(hood.t("Throw each box at a shelf over there.")))
			else:
				_action(list, "Done", _asked("done", hood.t("Really done?"), hood.t("The work is done")), _contract_sure.bind("done", "done", id), GOOD)
		"done":
			if seller or not may:
				list.add_child(_Row.para(hood.t("They pay, or it pays itself.") if seller else hood.t("Somebody with the till pays.")))
				return
			_action(list, "PayNow", _asked("pay", hood.t("Pay %s?") % _money(int(c["price"])), hood.t("Pay")), _contract_sure.bind("pay", "pay", id), GOOD)
			_action(list, "Dispute", _asked("dispute", hood.t("Really dispute it?"), hood.t("Not done right")),
				_contract_sure.bind("dispute", "dispute", id), BAD)
		"dispute":
			list.add_child(_Row.para(hood.t("No answer in time: half each.")))
			if not may:
				return
			if seller:
				_action(list, "GiveBack", _asked("back", hood.t("Give it all back?"), hood.t("Give it back")),
					_contract_sure.bind("back", "settle", {"id": _deal, "how": "back"}), PLAIN)
			else:
				_action(list, "PayAll", _asked("all", hood.t("Pay %s?") % _money(int(c["price"])), hood.t("Pay it all")),
					_contract_sure.bind("all", "settle", {"id": _deal, "how": "pay"}), PLAIN)
			if bool(c["half"]):
				list.add_child(_Row.para(hood.t("You said half each."), GOOD))
			else:
				_action(list, "Half", _asked("half", hood.t("Really half each?"), hood.t("They want half each") if bool(c["asked"])
					else hood.t("Half each")), _contract_sure.bind("half", "settle", {"id": _deal, "how": "half"}), GOOD)


# ------------------------------------------------------------------ a new contract

func _start_new() -> void:
	_new = {"by": "ask" if _may("till") else "offer", "to": "", "kind": "", "item": "", "what": "", "boxes": 1, "price": 0, "hours": 0}
	go("new")


## Who: you need something, or you have something, and which business.
func _fill_new(list: VBoxContainer) -> void:
	if _new.is_empty():
		_start_new.call_deferred()
		return
	var ways: Array = []
	if _may("till"):
		ways.append({"id": "Ask", "title": hood.t("We need"), "selected": _new["by"] == "ask", "press": _set_up.bind("by", "ask")})
	if _may("prices"):
		ways.append({"id": "Offer", "title": hood.t("We offer"), "selected": _new["by"] == "offer", "press": _set_up.bind("by", "offer")})
	list.add_child(_Row.grid(ways, {"columns": 2}))
	list.add_child(_Row.head(hood.t("With")))
	for row: Dictionary in _list(_deals, "others"):
		list.add_child(_named("To_" + String(row["id"]), _Row.row(String(row["name"]), "", PLAIN, _pick_other.bind(String(row["id"])))))


func _pick_other(id: String) -> void:
	_new["to"] = id
	go("what")


func _both() -> Array:
	return _list(_find(_list(_deals, "others"), "id", _new.get("to", "")), "goods")


## Goods both shops sell, or a job.
func _fill_what(list: VBoxContainer) -> void:
	if not _both().is_empty():
		_action(list, "Goods", hood.t("Goods"), go.bind("group", {"_group": ""}))
	list.add_child(_Row.head(hood.t("Work")))
	var entries: Array = []
	for what: String in _list(_deals, "works"):
		entries.append({"id": "Work_" + what, "title": hood.t(what), "press": _pick_work.bind(what)})
	list.add_child(_Row.grid(entries, {"columns": 2}))


func _pick_work(what: String) -> void:
	_new.merge({"kind": "work", "what": what, "item": "", "price": 100, "hours": 24}, true)
	go("terms")


func _fill_group(list: VBoxContainer) -> void:
	var both := _both()
	var rows := _list(_detail(), "stock").filter(func(r: Dictionary) -> bool: return both.has(r["id"]))
	var groups: Array = []
	for row: Dictionary in rows:
		if not groups.has(row["group"]):
			groups.append(row["group"])
	if _group == "" and groups.size() > 1 and rows.size() > FEW:
		var entries: Array = []
		for group: String in groups:
			entries.append({"id": "Kind_" + group, "title": hood.t(group), "press": go.bind("group", {"_group": group})})
		list.add_child(_Row.grid(entries, {"columns": 2}))
		return
	for row: Dictionary in rows:
		if _group == "" or row["group"] == _group:
			list.add_child(_named("Good_" + String(row["id"]), _Row.row(String(row["name"]), hood.t("%d left") % int(row["units"]), PLAIN,
				_pick_goods.bind(row))))


func _pick_goods(row: Dictionary) -> void:
	_new.merge({"kind": "goods", "what": "", "item": String(row["id"]), "boxes": 1, "price": int(row["cost"]) * int(row["box"]), "hours": 24}, true)
	go("terms")


func _most_price() -> int:
	if String(_new["kind"]) == "work":
		return int(_deals.get("work_most", 1))
	var row := _find(_list(_detail(), "stock"), "id", _new["item"])
	return floori(float(int(row.get("normal", 1)) * int(row.get("box", 1)) * int(_new["boxes"])) * float(_deals.get("goods_most", 1.0)))


func _fill_terms(list: VBoxContainer) -> void:
	if String(_new.get("kind", "")) == "":
		list.add_child(_Row.para(hood.t("Pick the goods or the work first.")))
		return
	var asks := String(_new["by"]) == "ask"
	var goods := String(_new["kind"]) == "goods"
	var row := _find(_list(_detail(), "stock"), "id", _new["item"])
	var what := "%d x %s" % [int(row.get("box", 1)) * int(_new["boxes"]), String(row.get("name", ""))] if goods else String(hood.t(String(_new["what"])))
	list.add_child(_Row.row(what, hood.t("We need") if asks else hood.t("We offer"), PLAIN, Callable(),
		String(_find(_list(_deals, "others"), "id", _new["to"]).get("name", ""))))
	if goods:
		list.add_child(_Row.row(hood.t("Boxes"), str(int(_new["boxes"])), PLAIN))
		_stepper(list, int(_new["boxes"]), 1, int(_deals.get("max_boxes", 1)), [1], _set_boxes.bind(int(row.get("cost", 1)) * int(row.get("box", 1))))
	list.add_child(_Row.row(hood.t("Price"), _money(int(_new["price"])), OWED if asks else GOOD))
	_stepper(list, int(_new["price"]), 1, _most_price(), [10, 100, 1000], func(to: int) -> void: _set_up("price", to))
	list.add_child(_Row.head(hood.t("Time to do it")))
	var times: Array = []
	for hours: int in _list(_deals, "hours"):
		times.append({"id": "Hours%d" % hours, "title": hood.t("%d h") % hours, "selected": int(_new["hours"]) == hours,
			"press": _set_up.bind("hours", hours)})
	list.add_child(_Row.grid(times, {"columns": 2}))
	if asks:
		list.add_child(_Row.para(hood.t("The money leaves the till now and waits.")))
	elif goods:
		list.add_child(_Row.para(hood.t("The goods are set aside now.")))
	_action(list, "Send", _asked("send", hood.t("Really send it?"), hood.t("Send")), _send, GOOD)


func _set_boxes(to: int, box_cost: int) -> void:
	_new["boxes"] = to
	_new["price"] = box_cost * to   # what the stock would cost: a start, and the price can still be changed
	_draw()


func _send() -> void:
	if not _sure("send"):
		return
	var ask := _new.duplicate()
	ask.erase("by")
	_contract(String(_new["by"]), ask)
	go("deals")
