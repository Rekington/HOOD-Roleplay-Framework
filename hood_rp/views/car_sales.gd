extends Node
## Selling a car to another player (J54; server hood_rp_server/modules/car_sales.gd, docs/car_sales.md). All rights reserved, by
## Rekington. No NPC and no new key: beside your own car the Quick menu ring (hold Z) has a CAR SALE slice; it is also
## there while you owe, or are owed, for a car.
## - The seller picks the car, who buys it and a price, at once or in payments, and sends the offer.
## - The buyer gets the offer on screen: what the server knows of the car, then CASH, BANK or NO. Closing the window is a
##   no. While another window is up the offer waits and a toast says so.
## - Then the papers: both stay at the car for a few seconds.
## - PAYMENTS: what you still owe on a car, or are owed: pay once, pay it all, or claim it when it is very late.
## Shows and asks only: the server decides. Without its messages (a server that isn't ours) nothing here ever shows.
##
## Messages: car_sale {op ...} -> car_sale_state, car_sale_result, car_sale_offer (PROTOCOL.md).
## Game and loader pieces used: hood.ui.window / open / close / title / text / rule / button / toast, UIManager
## (find_window, movement_has_focus), UITheme, Vehicle (GROUP, bought_by_local), GameState.format_money;
## views/interact.gd add_slice.

const META := &"hood_rp_car_sales"
const WINDOW := &"hood_rp_car_sales"
const FEATURE := "car_sales"
const SLICE := "car_sale"
const NEAR := 6.0
const LOOK_EVERY := 0.5
const POLL := 2.0
const ASK_WAIT_MS := 4000
const CONFIRM_SECONDS := 4.0
const STAGES := {"ok": "Next payment in %d min.", "due": "Pay within %d min.", "late": "Late. %d min left.",
	"take": "Very late: it can be claimed."}

var hood
var net: Node
var _box: VBoxContainer
var _price: LineEdit
var _data := {}
var _offer := {}             # the offer waiting for our answer, or {id, signing}
var _page := ""              # "" the front, "sell", "debts", "debt"
var _car := ""               # the car on "sell"
var _who := 0                # the buyer picked on "sell" (peer)
var _parts := false
var _price_text := ""
var _debt := ""
var _confirm := ""
var _confirm_left := 0.0
var _asked_at := -100000
var _preview := false        # tester: made-up state, nothing is sent
var _near := false
var _look_in := 0.0
var _poll_in := 0.0
var _told := 0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Car sale", _build, {"width": 460, "on_open": _on_open, "on_close": _on_close})
	net.on("car_sale_state", _on_state)
	net.on("car_sale_result", _on_result)
	net.on("car_sale_offer", _on_offer)
	net.active_changed.connect(_on_active)
	_add_slice.call_deferred()   # views/interact.gd loads after this file


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _on_active(on: bool) -> void:
	_offer = {}
	_data = {}
	_near = false
	if not on:
		_shut()
	elif net.feature_on(FEATURE):
		net.request("car_sale", {"op": "state"})   # what is owed, for the slice


func _add_slice() -> void:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu is Object and is_instance_valid(menu) and (menu as Object).has_method(&"add_slice"):
		(menu as Object).call(&"add_slice", SLICE, {"label": "CAR SALE", "key": "", "order": 18, "feature": FEATURE,
			"show": is_near, "run": ask_open})


## Beside a car of your own, or with a car still to be paid off.
func is_near() -> bool:
	return _near or not _list("debts").is_empty()


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_EVERY
		_look()
		_show_offer()
	if _confirm != "":
		_confirm_left -= delta
		if _confirm_left <= 0.0:
			_confirm = ""
			_refresh()
	if _preview or not _is_open() or not _offer.is_empty():
		return
	_poll_in -= delta
	if _poll_in <= 0.0:
		_poll_in = POLL
		net.request("car_sale", {"op": "state"})


func _look() -> void:
	_near = false
	if net == null or not net.active or not net.feature_on(FEATURE):
		return
	var me: Variant = hood.player()
	if not me is Node3D:
		return
	for car: Node in get_tree().get_nodes_in_group(Vehicle.GROUP):
		if car is Node3D and (car as Node3D).global_position.distance_to((me as Node3D).global_position) <= NEAR \
				and car.has_method(&"bought_by_local") and bool(car.call(&"bought_by_local")):
			_near = true
			return


# ------------------------------------------------------------------ the server

func ask_open() -> void:
	if not net.request("car_sale", {"op": "state"}):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)
		return
	_asked_at = Time.get_ticks_msec()


func _on_state(data: Variant) -> void:
	if not data is Dictionary or _preview:
		return
	var d: Dictionary = data
	var asked: bool = Time.get_ticks_msec() - _asked_at < ASK_WAIT_MS
	_asked_at = -100000
	if not bool(d.get("ok", false)):
		if asked:
			hood.ui.toast(hood.t(String(d.get("reason", "Not now."))), 2)
		return
	var changed: bool = d != _data
	_data = d.duplicate(true)
	if _is_open():
		if changed and _offer.is_empty():
			_refresh()
	elif asked:
		hood.ui.open(WINDOW)


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	if ["pay", "all", "claim"].has(String(d.get("op", ""))):
		return   # the server's own alert says it
	if String(d.get("text", "")) != "":
		hood.ui.toast(hood.t(String(d["text"])), 1 if bool(d.get("ok", false)) else 2)


func _on_offer(data: Variant) -> void:
	if not data is Dictionary or _preview:
		return
	var d: Dictionary = data
	var id := int(d.get("id", 0))
	if bool(d.get("gone", false)):
		if String(d.get("text", "")) != "":
			hood.ui.toast(hood.t(String(d["text"])), 2)
		if int(_offer.get("id", 0)) == id:
			_offer = {}
		_data["offer"] = 0
		_page = ""
		_shut()
		return
	_offer = d.duplicate(true)
	if _is_open():
		_refresh()
	else:
		_show_offer()


## Puts a waiting offer on screen as soon as no other window is in the way.
func _show_offer() -> void:
	if _offer.is_empty() or _offer.has("signing") or _preview or _is_open():
		return
	if UIManager.movement_has_focus():
		hood.ui.open(WINDOW)
	elif _told != int(_offer.get("id", 0)):
		_told = int(_offer.get("id", 0))
		hood.ui.toast(hood.t("A car offer: close this window."), 0)


## Tester: shows a made-up state or offer without asking the server; {} and {} close it again.
func preview(state: Dictionary, offer: Dictionary = {}, page := "", pick := "") -> void:
	_confirm = ""
	if state.is_empty() and offer.is_empty():
		_offer = {}
		_shut()
		_data = {}
		_preview = false
		return
	_preview = true
	_data = state.duplicate(true)
	_offer = offer.duplicate(true)
	_page = page
	_car = pick
	_debt = pick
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


## Closing the window on an offer is a no. Once the papers are being signed it is only closed.
func _on_close(_w: Node) -> void:
	if not _offer.is_empty() and not _offer.has("signing"):
		_send({"op": "refuse", "id": int(_offer.get("id", 0))})
		_offer = {}
	_page = ""
	_confirm = ""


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
	_price = null
	if _offer.has("signing"):
		_draw_wait("Signing the papers", "Both stay at the car.", "refuse")
	elif not _offer.is_empty():
		_draw_offer()
	elif int(_data.get("offer", 0)) > 0:
		_draw_wait("Offer sent", "Waiting for an answer.", "drop")
	elif _page == "sell" and not _find("cars", "node", _car).is_empty():
		_draw_sell(_find("cars", "node", _car))
	elif _page == "debt" and not _find("debts", "id", _debt).is_empty():
		_draw_debt(_find("debts", "id", _debt))
	elif _page == "debts":
		_draw_debts()
	else:
		_draw_front()


func _draw_front() -> void:
	_add("Title", hood.ui.title(hood.t("Sell which car?")))
	for car: Dictionary in _list("cars"):
		var node := String(car.get("node", ""))
		var button: Control = _add("Car_" + node, hood.ui.button("%s  %s" % [car.get("name", "Car"), car.get("plate", "")],
			_go.bind("sell", node)))
		if String(car.get("why", "")) != "":
			_grey(button)
			_add("Why_" + node, _line(hood.t(String(car["why"]))))
	if _list("cars").is_empty():
		_add("None", _line(hood.t("Stand at your own car.")))
	_box.add_child(hood.ui.rule())
	if not _list("debts").is_empty():
		_add("Debts", hood.ui.button(hood.t("PAYMENTS"), _go.bind("debts", "")))
	_add("Close", hood.ui.button(hood.t("CLOSE"), _shut))


func _draw_sell(car: Dictionary) -> void:
	_add("Title", hood.ui.title("%s  %s" % [car.get("name", "Car"), car.get("plate", "")]))
	var people := _list("people")
	if people.size() == 1:
		_who = int((people[0] as Dictionary).get("peer", 0))
	_add("Ask", _line(hood.t("Who buys it?") if not people.is_empty() else hood.t("Nobody is beside you.")))
	for p: Dictionary in people:
		var peer := int(p.get("peer", 0))
		_add("Who_%d" % peer, hood.ui.button(("> %s" if peer == _who else "%s") % String(p.get("name", "?")), _pick.bind(peer)))
	_price = LineEdit.new()
	_price.max_length = 8
	_price.placeholder_text = hood.t("Price in dollars")
	_price.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_price.add_theme_font_override("font", UITheme.font_title())
	_price.add_theme_font_size_override("font_size", UITheme.FONT_LG)
	_price.text = _price_text
	_price.text_changed.connect(_typed)
	_add("Price", _price)
	if bool(_data.get("parts", false)):
		_add("Parts", hood.ui.button(hood.t("IN PAYMENTS: YES") if _parts else hood.t("IN PAYMENTS: NO"), _toggle))
		_add("Terms", _line(_terms_text()))
	_add("Send", hood.ui.button(hood.t("SEND OFFER"), _send_offer))
	_add("Back", hood.ui.button(hood.t("BACK"), _go.bind("", "")))


## The same sum the server makes (car_finance.gd terms): only to show what the price means.
func _terms_text() -> String:
	var price := int(_price_text)
	if not _parts or price <= 0:
		return hood.t("The whole price at once.")
	var first := clampi(ceili(float(price) * float(_data.get("deposit_share", 0.25)) - 0.001), 1, price)
	var count := maxi(int(_data.get("payments", 1)), 1)
	return hood.t("%s now, then %d payments, one every %d min in the city.") % [_money(first), count, int(_data.get("minutes", 0))]


func _typed(text: String) -> void:
	var digits := ""
	for ch: String in text:
		if ch >= "0" and ch <= "9":
			digits += ch
	_price_text = digits
	if digits != text:
		var at := _price.caret_column
		_price.text = digits
		_price.caret_column = mini(at, digits.length())
	var terms: Node = _box.get_node_or_null(^"Terms")
	if terms is Label:
		(terms as Label).text = _terms_text()


func _draw_offer() -> void:
	var price := int(_offer.get("price", 0))
	var parts := bool(_offer.get("parts", false))
	_add("OfferTitle", hood.ui.title("%s  %s" % [_offer.get("car", "Car"), _offer.get("plate", "")]))
	_add("OfferBy", _line(hood.t("%s sells it for %s.") % [String(_offer.get("by", "?")), _money(price)]))
	var ups: Variant = _offer.get("upgrades", [])
	_add("OfferUps", _line(", ".join(PackedStringArray(ups)) if ups is Array and not (ups as Array).is_empty()
		else hood.t("No upgrades.")))
	_add("OfferFuel", _line(hood.t("Fuel %d%%. In the trunk: %d.") % [int(_offer.get("fuel", 0)), int(_offer.get("trunk", 0))]))
	_add("OfferOwed", _line(hood.t("Nothing is owed on it. Old keys stop working.")))
	var now := price
	if parts:
		now = int(_offer.get("deposit", 0))
		_add("OfferParts", _line(hood.t("%s now, then %d payments of %s from your bank, one every %d min in the city.") % [
			_money(now), int(_offer.get("count", 0)), _money(int(_offer.get("per", 0))), int(_offer.get("minutes", 0))]))
	_box.add_child(hood.ui.rule())
	_add("Cash", hood.ui.button(hood.t("PAY %s CASH") % _money(now), _answer.bind("cash")))
	_add("Bank", hood.ui.button(hood.t("PAY %s BY BANK") % _money(now), _answer.bind("bank")))
	_add("Refuse", hood.ui.button(hood.t("NO"), _shut))


func _draw_wait(title: String, text: String, op: String) -> void:
	_add("WaitTitle", hood.ui.title(hood.t(title)))
	_add("WaitLine", _line(hood.t(text)))
	_add("Stop", hood.ui.button(hood.t("CALL IT OFF"), _stop.bind(op)))


func _draw_debts() -> void:
	_add("Title", hood.ui.title(hood.t("Payments")))
	for d: Dictionary in _list("debts"):
		_add("Debt_" + String(d.get("id", "")), hood.ui.button("%s  %s" % [d.get("name", "Car"),
			(hood.t("you owe %s") if bool(d.get("mine", false)) else hood.t("owed to you %s")) % _money(int(d.get("owed", 0)))],
			_go.bind("debt", String(d.get("id", "")))))
	if _list("debts").is_empty():
		_add("None", _line(hood.t("Nothing to pay.")))
	_add("Back", hood.ui.button(hood.t("BACK"), _go.bind("", "")))


func _draw_debt(d: Dictionary) -> void:
	var mine := bool(d.get("mine", false))
	var stage := String(d.get("stage", "ok"))
	_add("Title", hood.ui.title(String(d.get("name", "Car"))))
	_add("Owed", _line(hood.t("%s left, in %d payments.") % [_money(int(d.get("owed", 0))), int(d.get("payments", 0))]))
	var line: String = hood.t(String(STAGES.get(stage, "")))
	_add("Stage", _line(line % int(d.get("minutes", 0)) if line.contains("%d") else line))
	if mine:
		if int(d.get("payments", 0)) > 1:
			_money_button("pay", "PAY %s", int(d.get("next", 0)), d)
		_money_button("all", "PAY ALL %s", int(d.get("owed", 0)), d)
	elif stage == "take":
		_money_button("claim", "CLAIM %s", int(d.get("owed", 0)), d)
	_add("Back", hood.ui.button(hood.t("BACK"), _go.bind("debts", "")))


## One press asks, the second one does it.
func _money_button(op: String, text: String, amount: int, d: Dictionary) -> void:
	var shown: String = hood.t(text) % _money(amount)
	_add("Do_" + op, hood.ui.button(shown + "?" if _confirm == op else shown, _press_money.bind(op, String(d.get("id", "")), amount)))


func _press_money(op: String, id: String, amount: int) -> void:
	if _confirm != op:
		_confirm = op
		_confirm_left = CONFIRM_SECONDS
	else:
		_confirm = ""
		_send({"op": op, "id": id, "amount": amount})
	_refresh()


# ------------------------------------------------------------------ pressing

func _go(page: String, pick: String) -> void:
	_page = page
	_confirm = ""
	if page == "sell":
		_car = pick
	elif page == "debt":
		_debt = pick
	_refresh()


func _pick(peer: int) -> void:
	_who = peer
	_refresh()


func _toggle() -> void:
	_parts = not _parts
	_refresh()


func _send_offer() -> void:
	if int(_price_text) <= 0:
		hood.ui.toast(hood.t("Type a price."), 2)
		return
	if _who <= 0:
		hood.ui.toast(hood.t("Pick who buys it."), 2)
		return
	_send({"op": "offer", "car": _car, "to": _who, "price": int(_price_text), "parts": _parts})


func _answer(pay: String) -> void:
	_send({"op": "accept", "id": int(_offer.get("id", 0)), "pay": pay})   # a refusal leaves the offer on the screen


func _stop(op: String) -> void:
	_send({"op": op, "id": int(_offer.get("id", 0)) if _offer.has("id") else int(_data.get("offer", 0))})


func _send(ask: Dictionary) -> void:
	if _preview:
		return
	_poll_in = POLL
	if not net.request("car_sale", ask):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)


# ------------------------------------------------------------------ helpers

func _add(id: String, c: Control) -> Control:
	c.name = id
	_box.add_child(c)
	return c


func _grey(button: Control) -> void:
	if button is BaseButton:
		(button as BaseButton).disabled = true
	button.modulate.a = 0.45


func _line(text: String) -> Label:
	var label: Label = hood.ui.text(text, true)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _list(key: String) -> Array:
	var v: Variant = _data.get(key)
	return (v as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if v is Array else []


func _find(list: String, key: String, id: String) -> Dictionary:
	for row: Dictionary in _list(list):
		if String(row.get(key, "")) == id:
			return row
	return {}


func _money(amount: int) -> String:
	return GameState.format_money(amount)
