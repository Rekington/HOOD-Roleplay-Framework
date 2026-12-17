extends Node
## Car Pimp's garage window (J44; server hood_rp_server/modules/car_garage.gd, docs/car_tunes.md "The garage"). All rights reserved, by
## Rekington. No NPC and no new key: near a Car Pimp bay the Quick menu ring (hold Z) has a GARAGE slice.
## - A player mechanic picks a row and a tier for the car beside them and sends the owner an offer.
## - The owner gets the offer on screen with its price: ACCEPT or NO. Closing the window is a no. While another window
##   is up (Car Pimp's own, say) the offer waits and a toast says so.
## - SHELF: what the garage has, and GIVE to sell it your materials.
## The long list drills down: rows, then one row's tiers, or the shelf. Shows and asks only: the server decides.
##
## It also writes the self service prices the server shares on the game's own Car Pimp list, so the game's window, its
## basket and its PURCHASE show what the server will charge, and takes them off again elsewhere.
##
## Messages: car_garage {op: open | give {item} | offer {car, slot, tier} | accept {id} | refuse {id}}; car_garage_state
## {ok, reason, level, car {key, name, mine}, rows [{id, label, tiers [{id, label, price, pay, parts, why}]}], shelf
## [{id, name, count, cap, give, pay}]}; car_garage_result {ok, op, text}; car_garage_offer {id, car, slot, tier,
## price, self, by} or {id, gone}. Shared `car_garage` {markup, prices}.
## Game and loader pieces used: hood.ui.window / open / close / title / text / rule / button / toast, UIManager
## (find_window, movement_has_focus), CustomizeBay.all, CarModCatalog (_cache, PERF, categories_for),
## GameState.format_money; views/interact.gd add_slice; parts/car_tunes.gd SLOTS.

const META := &"hood_rp_car_garage"
const WINDOW := &"hood_rp_car_garage"
const CAR_PIMP := &"car_customize"
const FEATURE := "car_garage"
const SHARED := "car_garage"
const SLICE := "car_garage"
const TUNES_META := &"hood_rp_car_tunes"
const PERFORMANCE := "performance"
const SHELF := "shelf"
const NEAR := 12.0          # metres from a bay: the slice shows (the server's own limit is a little wider)
const HINT_EVERY := 300.0   # seconds between two self service hints
const LOOK_EVERY := 0.5
const POLL := 2.0
const ASK_WAIT_MS := 4000

var hood
var net: Node
var _box: VBoxContainer
var _data := {}
var _offer := {}             # the offer waiting for our yes or no
var _page := ""              # "" the rows, a row's id, or SHELF
var _asked_at := -100000     # ticks msec of the ask that may open the window
var _preview := false        # tester: made-up state, nothing is sent
var _near := false
var _look_in := 0.0
var _poll_in := 0.0
var _hint_in := 0.0
var _pimp_open := false
var _told := 0               # the offer id the waiting toast was shown for
var _marked := false         # our prices are on the game's list


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Car Pimp garage", _build, {"width": 460, "on_open": _on_open, "on_close": _on_close})
	net.on("car_garage_state", on_state)
	net.on("car_garage_result", _on_result)
	net.on("car_garage_offer", _on_offer)
	net.active_changed.connect(_on_active)
	_add_slice.call_deferred()   # views/interact.gd loads after this file


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _on_active(on: bool) -> void:
	if not on:
		_near = false
		_offer = {}
		_shut()


func _add_slice() -> void:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu is Object and is_instance_valid(menu) and (menu as Object).has_method(&"add_slice"):
		(menu as Object).call(&"add_slice", SLICE, {"label": "GARAGE", "key": "", "order": 17, "feature": FEATURE,
			"show": is_near, "run": ask_open})


func _process(delta: float) -> void:
	_hint_in = maxf(_hint_in - delta, 0.0)
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_EVERY
		_look()
	if _preview or not _is_open() or not _offer.is_empty():
		return
	_poll_in -= delta
	if _poll_in <= 0.0:
		_poll_in = POLL
		net.request("car_garage", {"op": "open"})


## Is the player at a Car Pimp bay now? The slice shows only then.
func is_near() -> bool:
	return _near


func _on() -> bool:
	return net != null and net.active and net.feature_on(FEATURE) and net.feature_on("car_tunes")


func _look() -> void:
	_price_all()
	_near = false
	if not _on():
		return
	var me: Variant = hood.player()
	if me is Node3D:
		for bay: Node3D in CustomizeBay.all(get_tree()):
			if (me as Node3D).global_position.distance_to(bay.global_position) <= NEAR:
				_near = true
	var w: Variant = UIManager.find_window(CAR_PIMP)
	var pimp: bool = w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))
	if pimp and not _pimp_open and _hint_in <= 0.0:
		_hint_in = HINT_EVERY
		hood.ui.toast(hood.t("Self service. A mechanic costs less."), 0)
	_pimp_open = pimp
	_show_offer()


# ------------------------------------------------------------------ prices on the game's list

## The server's self service prices, or the tiers' own where it shares none (feature off, your own game).
func _price_all() -> void:
	if WorldRuntime.current == null:
		return
	var table := {}
	var mine: bool = not Net.is_online() or Net.is_server()
	if not mine and _on():
		var shared: Variant = net.shared(SHARED, {})
		var prices: Variant = (shared as Dictionary).get("prices") if shared is Dictionary else null
		if prices is Dictionary:
			table = prices
	if table.is_empty() and not _marked:
		return   # never ours: the list is left to the game (and other mods)
	_marked = not table.is_empty()
	if not _marked:
		table = _own_prices()
	for key: Variant in CarModCatalog._cache.keys():
		write_prices(String(key), table)


func _own_prices() -> Dictionary:
	var rows: Array = []
	rows.append_array(CarModCatalog.PERF)
	var tunes: Variant = Engine.get_meta(TUNES_META) if Engine.has_meta(TUNES_META) else null
	var ours: Variant = (tunes as Object).get(&"SLOTS") if tunes is Object and is_instance_valid(tunes) else null
	if ours is Array:
		rows.append_array(ours)
	var out := {}
	for row: Dictionary in rows:
		var own := {}
		for tier: Dictionary in row["tiers"]:
			own[String(tier["id"])] = int(tier["price"])
		out[String(row["id"])] = own
	return out


## Same as hood_rp_server/modules/car_garage.gd. A tier's row may be the game's constant, so it is replaced by a copy.
static func write_prices(key: String, table: Dictionary) -> void:
	for category: Dictionary in CarModCatalog.categories_for(key):
		if String(category["id"]) != PERFORMANCE:
			continue
		for slot: Dictionary in category["slots"]:
			var own: Variant = table.get(String(slot["id"]))
			if not own is Dictionary:
				continue
			var options: Array = slot["options"]
			for i: int in options.size():
				var option: Dictionary = options[i]
				var want: Variant = (own as Dictionary).get(String(option["id"]))
				if want == null or int(option["price"]) == int(want):
					continue
				var copy: Dictionary = option.duplicate()
				copy["price"] = int(want)
				options[i] = copy


# ------------------------------------------------------------------ the server

## Asks the server; the window opens on its answer.
func ask_open() -> void:
	if not net.request("car_garage", {"op": "open"}):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)
		return
	_asked_at = Time.get_ticks_msec()


func on_state(data: Variant) -> void:
	if not data is Dictionary or _preview:
		return
	_take(data)


func _take(d: Dictionary) -> void:
	var asked: bool = Time.get_ticks_msec() - _asked_at < ASK_WAIT_MS
	if not bool(d.get("ok", false)):
		if asked or (_is_open() and _offer.is_empty()):
			hood.ui.toast(hood.t(String(d.get("reason", "Not now."))), 2)
		_asked_at = -100000
		if _offer.is_empty():
			_shut()
		return
	if _is_open():
		_asked_at = -100000
		if d != _data:
			if _car_key(d) != _car_key(_data) and _page != SHELF:
				_page = ""
			_data = d.duplicate(true)
			if _offer.is_empty():
				_refresh()
		return
	if asked:
		_asked_at = -100000
		_data = d.duplicate(true)
		hood.ui.open(WINDOW)


func _on_result(data: Variant) -> void:
	if data is Dictionary and String(data.get("text", "")) != "":
		hood.ui.toast(hood.t(String(data["text"])), 1 if bool(data.get("ok", false)) else 2)


func _on_offer(data: Variant) -> void:
	if not data is Dictionary or _preview:
		return
	var d: Dictionary = data
	if bool(d.get("gone", false)):
		if int(_offer.get("id", 0)) == int(d.get("id", 0)):
			_offer = {}
			_shut()
		return
	_offer = d.duplicate(true)
	if _is_open():
		_refresh()
	else:
		_show_offer()


## Puts a waiting offer on screen as soon as no other window is in the way.
func _show_offer() -> void:
	if _offer.is_empty() or _preview or _is_open():
		return
	if UIManager.movement_has_focus():
		hood.ui.open(WINDOW)
	elif _told != int(_offer.get("id", 0)):
		_told = int(_offer.get("id", 0))
		hood.ui.toast(hood.t("Mechanic's offer: close this window."), 0)


## Tester: shows a made-up state or offer without asking the server; {} and {} close it again.
func preview(state: Dictionary, offer: Dictionary = {}) -> void:
	if state.is_empty() and offer.is_empty():
		_offer = {}
		_shut()
		_preview = false
		return
	_preview = true
	_data = state.duplicate(true)
	_offer = offer.duplicate(true)
	_page = ""
	if _is_open():
		_refresh()
	else:
		hood.ui.open(WINDOW)


# ------------------------------------------------------------------ the window

func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_poll_in = POLL
	_refresh()


## Closing the window on an offer is a no.
func _on_close(_w: Node) -> void:
	if not _offer.is_empty():
		_answer("refuse")
	_data = {}
	_page = ""


func _is_open() -> bool:
	var w: Variant = UIManager.find_window(WINDOW)
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


func _shut() -> void:
	if _is_open():
		hood.ui.close(WINDOW)


func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	if not _offer.is_empty():
		_draw_offer()
		return
	if _page == SHELF:
		_draw_shelf()
	elif _page != "" and not _row(_page).is_empty():
		_draw_tiers(_row(_page))
	else:
		_draw_rows()


func _draw_offer() -> void:
	_box.add_child(_named("OfferTitle", hood.ui.title("%s %s" % [String(_offer.get("tier", "")),
		String(_offer.get("slot", ""))])))
	var by := String(_offer.get("by", ""))
	var car := String(_offer.get("car", "Car"))
	_box.add_child(_named("OfferCar", _line(hood.t("%s, fitted by %s") % [car, by] if by != ""
		else hood.t("%s, fitted by you") % car)))
	_box.add_child(_named("OfferPrice", _line(hood.t("%s. Self service: %s") % [
		GameState.format_money(int(_offer.get("price", 0))), GameState.format_money(int(_offer.get("self", 0)))])))
	_box.add_child(_named("Accept", hood.ui.button(hood.t("ACCEPT %s") % GameState.format_money(int(_offer.get("price", 0))),
		_accept)))
	_box.add_child(_named("Refuse", hood.ui.button("NO", _shut)))


func _draw_rows() -> void:
	var car: Dictionary = _part("car")
	if car.is_empty():
		_box.add_child(_named("Car", hood.ui.title(hood.t("No car here"))))
		_box.add_child(_named("CarLine", _line(hood.t(String(_data.get("reason", "Stand beside a car in the bay."))))))
	else:
		_box.add_child(_named("Car", hood.ui.title(String(car.get("name", "Car")))))
		_box.add_child(_named("CarLine", _line(hood.t("Pick a part to fit"))))
		for row: Variant in _list("rows"):
			if row is Dictionary:
				_box.add_child(_named("Row_" + String(row.get("id", "")), hood.ui.button(String(row.get("label", "?")),
					_go.bind(String(row.get("id", ""))))))
	_box.add_child(hood.ui.rule())
	_box.add_child(_named("Shelf", hood.ui.button("SHELF", _go.bind(SHELF))))
	_box.add_child(_named("Close", hood.ui.button("CLOSE", _shut)))


func _draw_tiers(row: Dictionary) -> void:
	_box.add_child(_named("RowTitle", hood.ui.title(String(row.get("label", "?")))))
	var tiers: Variant = row.get("tiers", [])
	if tiers is Array:
		for tier: Variant in tiers:
			if tier is Dictionary:
				_tier(String(row.get("id", "")), tier)
	_box.add_child(hood.ui.rule())
	_box.add_child(_named("Back", hood.ui.button("BACK", _go.bind(""))))


## One tier: its button, and under it what you earn and what it takes, or why it can't be fitted now (then greyed).
func _tier(slot: String, tier: Dictionary) -> void:
	var id := "Tier_" + String(tier.get("id", ""))
	var why := String(tier.get("why", ""))
	var button: Control = _named(id, hood.ui.button("%s  %s" % [hood.t(String(tier.get("label", "?"))),
		GameState.format_money(int(tier.get("price", 0)))], _send_offer.bind(slot, String(tier.get("id", "")))))
	if why != "":
		_grey(button)
	_box.add_child(button)
	var takes: String = hood.t("Takes %s") % _parts(tier.get("parts", []))
	if why != "":
		takes = hood.t(why) + " " + takes
	elif int(tier.get("pay", 0)) > 0:
		takes = hood.t("You earn %s.") % GameState.format_money(int(tier["pay"])) + " " + takes
	_box.add_child(_named(id + "Line", _line(takes)))


func _draw_shelf() -> void:
	_box.add_child(_named("ShelfTitle", hood.ui.title(hood.t("Shelf"))))
	for row: Variant in _list("shelf"):
		if not row is Dictionary:
			continue
		var id := String(row.get("id", ""))
		var give := int(row.get("give", 0))
		var text: String = "%s  %d / %d" % [String(row.get("name", id)), int(row.get("count", 0)), int(row.get("cap", 0))]
		if give > 0:
			text += "   " + hood.t("GIVE %d, get %s") % [give, GameState.format_money(int(row.get("pay", 0)))]
		var button: Control = _named("Give_" + id, hood.ui.button(text, _give.bind(id)))
		if give <= 0:
			_grey(button)
		_box.add_child(button)
	_box.add_child(hood.ui.rule())
	_box.add_child(_named("Back", hood.ui.button("BACK", _go.bind(""))))


func _grey(button: Control) -> void:
	if button is BaseButton:
		(button as BaseButton).disabled = true
	button.modulate.a = 0.45


func _line(text: String) -> Label:
	var label: Label = hood.ui.text(text, true)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _named(id: String, c: Control) -> Control:
	c.name = id
	return c


func _part(key: String) -> Dictionary:
	var v: Variant = _data.get(key)
	return v if v is Dictionary else {}


func _list(key: String) -> Array:
	var v: Variant = _data.get(key)
	return v if v is Array else []


func _row(id: String) -> Dictionary:
	for row: Variant in _list("rows"):
		if row is Dictionary and String(row.get("id", "")) == id:
			return row
	return {}


func _car_key(d: Dictionary) -> String:
	var car: Variant = d.get("car")
	return String((car as Dictionary).get("key", "")) if car is Dictionary else ""


## [{name, count}] -> "2 Gear, 4 Metal Scrap".
func _parts(rows: Variant) -> String:
	var out := PackedStringArray()
	if rows is Array:
		for row: Variant in rows:
			if row is Dictionary:
				out.append("%d %s" % [int(row.get("count", 0)), String(row.get("name", "?"))])
	return ", ".join(out)


func _go(page: String) -> void:
	_page = page
	_refresh()


func _send_offer(slot: String, tier: String) -> void:
	_send({"op": "offer", "car": _car_key(_data), "slot": slot, "tier": tier})


func _give(id: String) -> void:
	_send({"op": "give", "item": id})


func _send(ask: Dictionary) -> void:
	if _preview:
		return
	_poll_in = POLL
	if not net.request("car_garage", ask):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)


func _accept() -> void:
	_answer("accept")
	_shut()


## Yes or no to the offer on screen, once.
func _answer(op: String) -> void:
	var id := int(_offer.get("id", 0))
	_offer = {}
	if not _preview and id > 0:
		net.request("car_garage", {"op": op, "id": id})
