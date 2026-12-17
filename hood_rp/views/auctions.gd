extends Node
## Auctions on the phone (J54; server hood_rp_server/modules/auctions.gd, docs/auctions.md). By Rekington. All rights reserved (private test build, see LICENSE). Its screens
## are drawn in the Economy app, from a button on the Market (views/bank_app.gd calls fill, back, key and button here), with
## the phone kit (docs/phone_kit.md). No icon of its own.
##
## Screens: "front" (Cars, Goods, Your lots, Put something up, and the city's lots for an officer on duty), "cars" and
## "goods" (what is up), "mine" (to fetch, where you lead, what you sell), "lot" (one lot: the bid, the time, its bids, and
## bidding), "put", "put_cars" and "put_goods" (what you have with you that can go up), "city", "terms" (how long and the
## reserve). Every step that does something asks for a second press.
## Amounts are typed (parts/phone_keys.gd) or stepped with - and +. Bids have no names: the server sends none.
##
## Messages: auctions {op ...} -> auctions_state (PROTOCOL.md); the server's own alert says what happened. Without its
## messages nothing here is shown.
## Game pieces used: GameState.format_money, PhoneWindow (FG, DIM, OUTLINE).

const META := &"hood_rp_auctions"
const FEATURE := "auctions"
const POLL := 2.0
const CONFIRM_SECONDS := 4.0
const SHOWN_MS := 1500          # drawn this lately: still on the screen
const BIDS_SHOWN := 6
const DIGITS := 8
const GOOD := Color(0.36, 0.86, 0.46)
const BAD := Color(0.93, 0.36, 0.30)
const WAIT := Color(0.98, 0.80, 0.16)
const PLAIN := Color(0.92, 0.92, 0.86)
const BACK_TO := {"cars": "front", "goods": "front", "mine": "front", "put": "front", "put_cars": "put", "put_goods": "put",
	"city": "front"}
const TITLES := {"front": "Auctions", "cars": "Cars", "goods": "Goods", "mine": "Your lots", "put": "Put something up",
	"put_cars": "Your cars here", "put_goods": "In your pockets", "city": "City lots"}

var hood
var net: Node
var _Row: GDScript
var _data := {}
var _data_ms := 0
var _screen := "front"
var _lot := ""                 # the lot on "lot"
var _from := "front"           # the list "lot" and "terms" go back to
var _what := {}                # on "terms": {op, data, name}
var _minutes := 0
var _amount := 0               # the bid or the reserve
var _typing := false
var _typed := ""
var _confirm := ""
var _confirm_left := 0.0
var _poll := 0.0
var _drawn_ms := -100000
var _held := false             # tester: made-up answers are on show
var _redraw := Callable()


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	net.on("auctions_state", _on_state)
	net.active_changed.connect(func(_on: bool) -> void:
		_data = {}
		_screen = "front")


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _process(delta: float) -> void:
	if _confirm != "":
		_confirm_left -= delta
		if _confirm_left <= 0.0:
			_confirm = ""
	if net == null or not net.active or _held or Time.get_ticks_msec() - _drawn_ms > SHOWN_MS:
		return
	_poll -= delta
	if _poll <= 0.0:
		_ask({"op": "state"})


func _ask(data: Dictionary) -> void:
	_poll = POLL
	if not _held and net.feature_on(FEATURE):
		net.request("auctions", data)


func _on_state(data: Variant) -> void:
	if data is Dictionary and not _held:
		_take(data)


func _take(d: Dictionary) -> void:
	_data = d.duplicate(true)
	_data_ms = Time.get_ticks_msec()


## Tester: made-up answers instead of the server's; {} ends it.
func preview(state: Dictionary) -> void:
	_held = not state.is_empty()
	_confirm = ""
	_screen = "front"
	_take(state)


# ------------------------------------------------------------------ for views/bank_app.gd

## The button on the Market, [] while auctions are off.
func button(press: Callable) -> Array:
	if not net.feature_on(FEATURE) and not _held:
		return []
	return [{"id": "Auctions", "title": hood.t("Auctions"), "press": press}]


func open() -> void:
	_screen = "front"
	_confirm = ""
	_ask({"op": "state"})


func screen_of() -> String:
	return "%s/%s" % [_screen, _lot if _screen == "lot" else ""]


## Changes when the screen must be drawn again. Asking for it means the page is on the screen.
func key() -> Array:
	_drawn_ms = Time.get_ticks_msec()
	var times: Array = []
	for lot: Dictionary in _lots():
		times.append(_time(lot))
	var shown := _data.duplicate()
	shown["lots"] = _lots().map(func(l: Dictionary) -> Dictionary:
		var copy := l.duplicate()
		copy.erase("left")
		copy["bids"] = (l.get("bids", []) as Array).map(func(b: Dictionary) -> int: return int(b.get("amount", 0)))
		return copy)
	return [_screen, _lot, _from, _what, _minutes, _amount, _typing, _typed, _confirm, times, shown]


## One step back. False: this was the front.
func back() -> bool:
	_confirm = ""
	_stop_typing()
	if _screen == "front":
		return false
	_screen = _from if ["lot", "terms"].has(_screen) else String(BACK_TO.get(_screen, "front"))
	return true


func fill(entry: Dictionary, redraw: Callable) -> void:
	_redraw = redraw
	var list: VBoxContainer = entry["list"]
	_Row.set_header(entry["head"], hood.t(String(TITLES.get(_screen, "Auctions"))))
	if not net.feature_on(FEATURE) and not _held:
		list.add_child(_Row.para(hood.t("No auctions on this server yet.")))
		return
	if _data.is_empty():
		list.add_child(_Row.para(hood.t("Asking...")))
		return
	if not bool(_data.get("ok", false)):
		list.add_child(_Row.para(hood.t(String(_data.get("reason", "Not right now.")))))
		return
	match _screen:
		"cars", "goods":
			_fill_list(list, _open_lots(_screen), "Nothing up right now.")
		"mine":
			_fill_mine(list)
		"lot":
			_fill_lot(entry)
		"put":
			_fill_put(list)
		"put_cars":
			_fill_put_cars(list)
		"put_goods":
			_fill_put_goods(list)
		"city":
			_fill_city(list)
		"terms":
			_fill_terms(entry)
		_:
			_fill_front(list)


# ------------------------------------------------------------------ the screens

func _fill_front(list: VBoxContainer) -> void:
	var waiting := _lots().filter(func(l: Dictionary) -> bool: return String(l.get("state", "")) != "open").size()
	var mine := _mine().size()
	var buttons: Array = [_count_button("Cars", "Cars", "cars", _open_lots("cars").size()),
		_count_button("Goods", "Goods", "goods", _open_lots("goods").size()),
		{"id": "Mine", "title": hood.t("Your lots"), "press": _go.bind("mine"),
			"parts": [[hood.t("%d to fetch") % waiting if waiting > 0 else str(mine), GOOD if waiting > 0 else PLAIN]]},
		{"id": "Put", "title": hood.t("Put something up"), "press": _go.bind("put")}]
	if bool(_data.get("police", false)):
		buttons.append({"id": "City", "title": hood.t("City lots"), "press": _go.bind("city")})
	list.add_child(_Row.grid(buttons, {"columns": 2}))
	list.add_child(_Row.para(hood.t("Bids come out of your bank. Outbid, and it's back at once."), PhoneWindow.DIM))


func _count_button(id: String, title: String, screen: String, count: int) -> Dictionary:
	return {"id": id, "title": hood.t(title), "press": _go.bind(screen),
		"parts": [[hood.t("%d up") % count if count > 0 else hood.t("None"), PLAIN if count > 0 else PhoneWindow.DIM]]}


func _fill_list(list: VBoxContainer, lots: Array, none: String) -> void:
	for lot: Dictionary in lots:
		list.add_child(_lot_row(lot))
	if lots.is_empty():
		list.add_child(_Row.para(hood.t(none)))


func _lot_row(lot: Dictionary) -> Control:
	var bid := int(lot.get("bid", 0))
	var value: String = _money(bid) if bid > 0 else hood.t("No bids")
	var colour := PLAIN
	var detail: String = _time(lot)
	if String(lot.get("state", "")) != "open":
		value = hood.t("Fetch it")
		colour = GOOD
		detail = hood.t("You won it") if bool(lot.get("lead", false)) else hood.t("It didn't sell")
	elif bool(lot.get("lead", false)):
		colour = GOOD
		detail = hood.t("You lead. %s") % detail
	if bool(lot.get("city", false)):
		detail = hood.t("City lot. %s") % detail
	var row: Control = _Row.row(String(lot.get("name", "?")), value, colour, _open.bind(String(lot.get("id", ""))), detail)
	row.set_meta(&"rp_row", "lot")
	return row


func _fill_mine(list: VBoxContainer) -> void:
	var groups := {"Fetch it": [], "You lead": [], "You sell": []}
	for lot: Dictionary in _mine():
		var group := "You sell"
		if String(lot.get("state", "")) != "open":
			group = "Fetch it"
		elif bool(lot.get("lead", false)):
			group = "You lead"
		(groups[group] as Array).append(lot)
	for group: String in groups:
		if not (groups[group] as Array).is_empty():
			list.add_child(_Row.head(hood.t(group)))
			_fill_list(list, groups[group], "")
	if _mine().is_empty():
		list.add_child(_Row.para(hood.t("Nothing of yours here.")))


func _fill_lot(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	var lot := _lot_of(_lot)
	if lot.is_empty():
		list.add_child(_Row.para(hood.t("That auction is over.")))
		return
	_Row.set_header(entry["head"], String(lot.get("name", "?")))
	var up: bool = String(lot.get("state", "")) == "open"
	var bid := int(lot.get("bid", 0))
	var lead := bool(lot.get("lead", false))
	list.add_child(_Row.row(hood.t("Highest bid"), _money(bid) if bid > 0 else hood.t("None"), GOOD if lead else PLAIN,
		Callable(), hood.t("That's you") if lead else ""))
	if up:
		list.add_child(_Row.row(hood.t("Time left"), _time(lot)))
		list.add_child(_Row.row(hood.t("Reserve"), hood.t("Met") if bool(lot.get("met", false)) else hood.t("Not met"),
			GOOD if bool(lot.get("met", false)) else WAIT))
	if int(lot.get("reserve", -1)) >= 0:
		list.add_child(_Row.row(hood.t("The reserve"), _money(int(lot["reserve"]))))
	if bool(lot.get("city", false)):
		list.add_child(_Row.para(hood.t("Sold by the city.")))
	var lines: Variant = lot.get("lines", [])
	if String(lot.get("kind", "")) == "car":
		list.add_child(_Row.para(", ".join(PackedStringArray(lines)) if lines is Array and not (lines as Array).is_empty()
			else hood.t("No upgrades.")))
	if not up:
		_fill_fetch(list, lot)
	elif bool(lot.get("mine", false)):
		if bid <= 0 and not (bool(lot.get("city", false)) and String(lot.get("kind", "")) == "goods"):
			_do(list, "Withdraw", hood.t("Take it down"), hood.t("Take it down?"), {"op": "withdraw", "id": _lot})
	elif not lead:
		var least := int(lot.get("next", 0))
		if _amount < least and not _typing:
			_amount = least
		list.add_child(_Row.head(hood.t("Your bid, %s or more") % _money(least)))
		_amount_line(list, entry, maxi(roundi(float(least) * 0.05), 1))
		_do(list, "Bid", hood.t("Bid %s") % _money(_amount), hood.t("Bid %s?") % _money(_amount),
			{"op": "bid", "id": _lot, "amount": _amount})
		list.add_child(_Row.para(hood.t("In your bank: %s") % _money(int(_data.get("bank", 0))), PhoneWindow.DIM))
	var bids: Variant = lot.get("bids", [])
	if bids is Array and not (bids as Array).is_empty():
		list.add_child(_Row.head(hood.t("Bids")))
		for b: Variant in (bids as Array).slice(0, BIDS_SHOWN):
			if b is Dictionary:
				var mine := bool((b as Dictionary).get("mine", false))
				list.add_child(_Row.row(_money(int((b as Dictionary).get("amount", 0))), hood.t("You") if mine else "", GOOD))


func _fill_fetch(list: VBoxContainer, lot: Dictionary) -> void:
	if not bool(_data.get("near", false)):
		list.add_child(_Row.para(_where()))
		return
	_do(list, "Fetch", hood.t("Fetch it"), hood.t("Fetch it now?"), {"op": "collect", "id": String(lot.get("id", ""))})


func _where() -> String:
	return hood.t("Go to the parking attendant on Deck Street.")


func _fill_put(list: VBoxContainer) -> void:
	if not bool(_data.get("near", false)):
		list.add_child(_Row.para(_where()))
		return
	list.add_child(_Row.grid([_count_button("PutCars", "A car", "put_cars", _part("sell", "cars").size()),
		_count_button("PutGoods", "Goods", "put_goods", _part("sell", "goods").size())], {"columns": 2}))


func _fill_put_cars(list: VBoxContainer) -> void:
	for car: Dictionary in _part("sell", "cars"):
		var why := String(car.get("why", ""))
		list.add_child(_Row.row(String(car.get("name", "Car")), "", PLAIN, _terms.bind({"op": "put_car", "data": {"car": car.get("node", "")},
			"name": car.get("name", "Car")}) if why == "" else Callable(), hood.t(why)))
	if _part("sell", "cars").is_empty():
		list.add_child(_Row.para(hood.t("Bring your car to the attendant.")))


func _fill_put_goods(list: VBoxContainer) -> void:
	for g: Dictionary in _part("sell", "goods"):
		list.add_child(_Row.row(String(g.get("name", "?")), "", PLAIN, _terms.bind({"op": "put_goods",
			"data": {"slot": g.get("slot", -1), "item": g.get("item", "")}, "name": g.get("name", "?")})))
	if _part("sell", "goods").is_empty():
		list.add_child(_Row.para(hood.t("You carry nothing they take. Legal goods only.")))


func _fill_city(list: VBoxContainer) -> void:
	if not bool(_data.get("near", false)):
		list.add_child(_Row.para(_where()))
		return
	var cars := _part("city", "cars")
	var goods := _part("city", "goods")
	if not cars.is_empty():
		list.add_child(_Row.head(hood.t("Left at the pound")))
	for car: Dictionary in cars:
		list.add_child(_Row.row(String(car.get("name", "Car")), "", PLAIN, _terms.bind({"op": "city_car",
			"data": {"car": car.get("node", "")}, "name": car.get("name", "Car")})))
	if not goods.is_empty():
		list.add_child(_Row.head(hood.t("What you seized")))
	for g: Dictionary in goods:
		list.add_child(_Row.row(String(g.get("name", "?")), "", PLAIN, _terms.bind({"op": "city_goods",
			"data": {"slot": g.get("slot", -1)}, "name": g.get("name", "?")})))
	if cars.is_empty() and goods.is_empty():
		list.add_child(_Row.para(hood.t("Nothing to sell for the city.")))


func _fill_terms(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	var city := String(_what.get("op", "")).begins_with("city")
	_Row.set_header(entry["head"], String(_what.get("name", "?")))
	list.add_child(_Row.head(hood.t("How long")))
	var lengths: Array = []
	for m: Variant in _data.get("lengths", []):
		if _minutes <= 0:
			_minutes = int(m)
		lengths.append({"id": "Min_%d" % int(m), "title": _length(int(m)), "press": _pick_minutes.bind(int(m)),
			"selected": int(m) == _minutes})
	list.add_child(_Row.grid(lengths, {"columns": 3}))
	if not city:
		list.add_child(_Row.head(hood.t("Reserve: not sold for less")))
		_amount_line(list, entry, 50)
	var data: Dictionary = (_what.get("data", {}) as Dictionary).duplicate()
	data.merge({"op": _what.get("op", ""), "minutes": _minutes, "reserve": 0 if city else _amount})
	_do(list, "PutUp", hood.t("Put it up"), hood.t("Put it up now?"), data)
	list.add_child(_Row.para(hood.t("The city gets the money.") if city
		else hood.t("It stays with them until it's sold or the time is up."), PhoneWindow.DIM))


## - amount +, the amount between them can be tapped and typed.
func _amount_line(list: VBoxContainer, entry: Dictionary, step: int) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", _Row.GAP)
	var less: Button = _Row.action("-", _step.bind(-step))
	less.name = "Less"
	line.add_child(less)
	var page: Variant = entry.get("page")
	var box: Button = _Row.action("$%s_" % _typed if _typing else _money(_amount), _start_typing.bind(page), PhoneWindow.FG, _typing)
	box.name = "Amount"
	line.add_child(box)
	var more: Button = _Row.action("+", _step.bind(step))
	more.name = "More"
	line.add_child(more)
	for b: Button in [less, box, more]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_stretch_ratio = 2.0
	list.add_child(line)


## One press asks, the second within CONFIRM_SECONDS does it.
func _do(list: VBoxContainer, id: String, text: String, ask: String, data: Dictionary) -> void:
	var mark := id + JSON.stringify(data)
	var btn: Button = _Row.action(ask if _confirm == mark else text, _press.bind(mark, data), GOOD if _confirm == mark else PLAIN)
	btn.name = id
	list.add_child(btn)


func _press(mark: String, data: Dictionary) -> void:
	_stop_typing()
	if _confirm != mark:
		_confirm = mark
		_confirm_left = CONFIRM_SECONDS
	else:
		_confirm = ""
		_ask(data)
		if String(data["op"]) != "bid" and not _held:   # the thing has left this screen; the server says how it went
			_screen = "mine" if not String(data["op"]).begins_with("city") else "city"
	_again()


# ------------------------------------------------------------------ going

func _go(screen: String) -> void:
	_screen = screen
	_confirm = ""
	_ask({"op": "state"})
	_again()


func _open(id: String) -> void:
	_from = _screen
	_lot = id
	_amount = 0
	_go("lot")


func _terms(what: Dictionary) -> void:
	_from = _screen
	_what = what
	_amount = 0
	_minutes = 0
	_go("terms")


func _pick_minutes(minutes: int) -> void:
	_minutes = minutes
	_again()


func _again() -> void:
	if _redraw.is_valid():
		_redraw.call()


func _step(by: int) -> void:
	_stop_typing()
	_amount = clampi(_amount + by, 0, 99999999)
	_again()


# ------------------------------------------------------------------ typing an amount

func _keys() -> Variant:
	var keys: Variant = Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null
	return keys if keys is Object and is_instance_valid(keys) else null


func _start_typing(page: Variant) -> void:
	var keys: Variant = _keys()
	if keys == null:
		return
	if not keys.stopped.is_connected(_on_keys_stopped):
		keys.stopped.connect(_on_keys_stopped)
	_typing = true
	_typed = ""
	keys.begin(self, _key, page if page is Control and is_instance_valid(page) else null)
	_again()


func _stop_typing() -> void:
	var keys: Variant = _keys()
	if _typing and keys != null:
		keys.end(self)


func _on_keys_stopped(who: Object) -> void:
	if who == self and _typing:
		_typing = false
		_typed = ""
		_again()


func _key(event: InputEventKey) -> void:
	if [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER].has(event.keycode):
		_stop_typing()
		return
	var digits := ""
	for ch: String in String(_keys().edit(_typed, event, DIGITS)):
		if ch >= "0" and ch <= "9":
			digits += ch
	_typed = digits
	_amount = int(digits)
	_again()


# ------------------------------------------------------------------ helpers

func _lots() -> Array:
	var v: Variant = _data.get("lots")
	return (v as Array).filter(func(l: Variant) -> bool: return l is Dictionary) if v is Array else []


func _open_lots(screen: String) -> Array:
	var kind := "car" if screen == "cars" else "goods"
	return _lots().filter(func(l: Dictionary) -> bool: return String(l.get("kind", "")) == kind and String(l.get("state", "")) == "open")


## What waits for you, where you lead and what you sell.
func _mine() -> Array:
	return _lots().filter(func(l: Dictionary) -> bool:
		return String(l.get("state", "")) != "open" or bool(l.get("lead", false)) or bool(l.get("mine", false)))


func _lot_of(id: String) -> Dictionary:
	for lot: Dictionary in _lots():
		if String(lot.get("id", "")) == id:
			return lot
	return {}


func _part(side: String, key: String) -> Array:
	var part: Variant = _data.get(side)
	var v: Variant = (part as Dictionary).get(key) if part is Dictionary else null
	return (v as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if v is Array else []


## What is left of it, counted on since the server's last word. Seconds only in the last two minutes.
func _time(lot: Dictionary) -> String:
	var left := int(lot.get("left", 0))
	if not _held:
		left = maxi(left - int((Time.get_ticks_msec() - _data_ms) / 1000.0), 0)
	if left < 120:
		return hood.t("%d s left") % left
	return hood.t("%s left") % _length(ceili(left / 60.0))


func _length(minutes: int) -> String:
	if minutes >= 60 and minutes % 60 == 0:
		return hood.t("%d h") % int(minutes / 60.0)
	if minutes > 120:
		return hood.t("%d h %d min") % [int(minutes / 60.0), minutes % 60]
	return hood.t("%d min") % minutes


func _money(amount: int) -> String:
	return GameState.format_money(amount)
