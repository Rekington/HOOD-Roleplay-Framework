extends Node
## Stocks and Shares (legal): the window the bank clerk's SHOW THE MARKET opens (banker_run, views/banker.gd).
## MIT License, Copyright (c) 2026 Rekington. Server: hood_rp_server modules/stocks.gd (rules: data/stock_orders.gd).
## Docs: docs/stocks.md.
##
## Two pages (J63, Rekington 2026-12-14):
##   - The market: your account and what your positions are worth, then one row per company: its name (a tap opens
##     it), today's price, the move since yesterday (green up, red down) and your position (shares held or short).
##     The news below.
##   - A company: price, last days, floor, your position (shares and what they sell for, or a short: what covering
##     gives back now and where it is force covered), TRADE (a box for how many shares with 1, 10 and 100 beside it, what
##     it costs, BUY, SELL, SELL ALL, SHORT, COVER, COVER ALL) and ORDERS (a stop loss and a take profit price, SET
##     ORDERS, CLEAR).
##   - Confirm (as on the KASTEL stocks, views/darkweb.gd _fill_s_confirm): the shares, the price, the collateral, the fee
##     and the total; only CONFIRM sends. Then "Sent..." stands in place of the buttons until the server's answer, so one
##     trade is never sent twice.
## Shows what the server sends and asks only:
##   stocks_open {} -> stocks_state {ok, at_counter, day, fee, min_fee, cash, total, margin, companies, news}
##   stocks_trade {id, side: "buy" | "sell" | "short" | "cover", shares} (0 = all) -> stocks_result, stocks_state
##   stocks_orders {id, stop, take} (0 = none) -> stocks_result, stocks_state
## The costs shown are the server's own formulas worked out ahead; the server works them out again. It never sends
## the week ahead, so nothing here can show it.
##
## Hooks: Engine.get_meta(&"hood_rp_shares") is this node; ask_open() asks the server and opens on the answer.
## Tester: page() -> "" (the market) or the company id, open_company(id) ("" back to the market), drawn() ->
## {labels: [text], buttons: [text]} of what the window shows now; preview(state) draws a made up state and sends nothing
## ({} ends it), previewed() is what would have been sent.
## Game and loader pieces used: hood.ui.window / open / close / title / text / rule / button / toast,
## UIManager.find_window, GameState.format_money, UITheme fonts.

const WINDOW := &"hood_rp_shares"
const META := &"hood_rp_shares"
const ASK_WAIT := 3.0
const SENT_WAIT := 6.0    # seconds without an answer until the buttons come back
const PICKS := [1, 10, 100]
const _SHAKEN := "The market is shaken: buying costs more than selling pays until it calms down."
const UP := Color(0.45, 0.85, 0.45)
const DOWN := Color(0.95, 0.42, 0.38)
const DANGER := Color(1.0, 0.55, 0.2)
const DIGITS := 4

var hood
var net: Node
var _box: VBoxContainer
var _data := {}
var _asked_at := -1.0
var _last_text := ""
var _company := ""        # the company page shown, "" = the market
var _count_text := ""     # the TRADE box
var _stop_text := ""      # the ORDERS boxes
var _take_text := ""
var _order := {}          # the trade on the Confirm page: {side, count (0 = all)}
var _sent := false        # a trade or orders are on their way: no buttons until the answer
var _sent_no := 0
var _held := false        # the tester's made up state is on show: nothing is sent, the server's answers are left out
var _held_sent: Array = []
var _cost_label: Label
var _Row: GDScript
var _scroll: ScrollContainer
var _drawn_page := ""     # the page the window shows: its scroll and the box being typed in survive an update


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	hood.ui.window(WINDOW, "Stocks and Shares", _build, {"width": 600, "on_open": func(_w: Node) -> void: _refresh(),
		"on_close": _on_close})
	Engine.set_meta(META, self)
	net.on("stocks_state", _on_state)
	net.on("stocks_result", _on_result)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_data = {}
			_asked_at = -1.0
			_order = {}
			_sent = false
			hood.ui.close(WINDOW))


func _on_close(_w: Node) -> void:
	_last_text = ""
	_company = ""
	_order = {}


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


## Ask the server for the market; the window opens on its answer.
func ask_open() -> void:
	if not net.active:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _asked_at >= 0.0 and now - _asked_at < ASK_WAIT:
		return
	_asked_at = now
	net.request("stocks_open", {})


func page() -> String:
	return _company


func open_company(id: String) -> void:
	_company = id
	_count_text = ""
	_stop_text = ""
	_take_text = ""
	_order = {}
	_last_text = "Sent..." if _sent else ""
	_refresh()


## Tester: a made up state instead of the server's, {} ends it.
func preview(state: Dictionary) -> void:
	_held = not state.is_empty()
	_held_sent = []
	_data = state
	_sent = false
	open_company("")


func previewed() -> Array:
	return _held_sent


## What the window shows now (tester): every label's and every button's text.
func drawn() -> Dictionary:
	var labels: Array = []
	var buttons: Array = []
	if is_instance_valid(_box):
		for n: Node in _box.find_children("*", "Label", true, false):
			labels.append((n as Label).text)
		for n: Node in _box.find_children("*", "Button", true, false):
			buttons.append((n as Button).text)
	return {"labels": labels, "buttons": buttons}


func _on_state(data: Variant) -> void:
	if _held or not data is Dictionary:
		return
	var asked := _asked_at >= 0.0
	_asked_at = -1.0
	_data = data
	if not bool(_data.get("ok", false)):
		if asked:
			hood.ui.toast(String(_data.get("reason", "Stocks and Shares is closed.")))
		hood.ui.close(WINDOW)
		return
	if _is_open():
		_refresh()
	elif asked:
		_company = ""
		hood.ui.open(WINDOW)


func _on_result(data: Variant) -> void:
	if data is Dictionary and not _held:
		_heard(String((data as Dictionary).get("text", "")))


## The server's answer to a trade or to orders: what it said, and the buttons again.
func _heard(text: String) -> void:
	_last_text = text
	_sent = false
	if _held or _is_open():
		_refresh()


func _is_open() -> bool:
	var w = UIManager.find_window(WINDOW)
	return w != null and w.is_open


func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


## BUY, SELL and the rest: the Confirm page. Nothing is sent yet.
func _trade(side: String, all: bool) -> void:
	if _sent:
		return   # "Sent..." stays until the answer
	var n := 0 if all else _count()
	_last_text = "Type how many shares first." if n < 0 else ""
	if n >= 0:
		_order = {"side": side, "count": n}
	_refresh()


func _drop_order() -> void:
	_order = {}
	_refresh()


func _confirm_order() -> void:
	if _order.is_empty():
		return
	var ask := {"id": _company, "side": _order["side"], "shares": _order["count"]}
	_order = {}
	_count_text = ""
	_send("stocks_trade", ask)


func _pick(n: int) -> void:
	_count_text = str(n)
	_refresh()


## One at a time: until the server answers, the window shows "Sent..." and has no button that sends.
func _send(channel: String, ask: Dictionary) -> void:
	if _sent:
		return
	if _held:
		_held_sent.append([channel, ask])
	elif not net.request(channel, ask):
		_last_text = "Information unavailable."
		_refresh()
		return
	_sent = true
	_sent_no += 1
	_last_text = "Sent..."
	_refresh()
	_give_up(_sent_no)


func _give_up(no: int) -> void:
	await get_tree().create_timer(SENT_WAIT).timeout
	if _sent and no == _sent_no:
		_sent = false
		_last_text = "No answer. Check your position before you try again."
		_refresh()


func _send_orders(clear: bool) -> void:
	var stop := 0.0 if clear else _price_in(_stop_text)
	var take := 0.0 if clear else _price_in(_take_text)
	if stop < 0.0 or take < 0.0:
		_last_text = "Prices are numbers, like 42 or 41.50. Leave a box empty for none."
		_refresh()
		return
	if clear:
		_stop_text = ""
		_take_text = ""
	_send("stocks_orders", {"id": _company, "stop": stop, "take": take})


# ------------------------------------------------------------------ the market page

func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	var keep := _place()
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_cost_label = null
	if _data.is_empty() or not bool(_data.get("ok", false)):
		_box.add_child(hood.ui.text("Asking the bank for today's prices...", true))
		return
	var c := _row(_company)
	if _company != "" and c.is_empty():
		_company = ""
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _company == "":
		_market(list)
	elif not _numbers(c).is_empty():
		_confirm_page(list, c, _numbers(c))
	else:
		_order = {}
		_company_page(list, c)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 480)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_box.add_child(scroll)
	_box.add_child(hood.ui.button("CLOSE", func() -> void: hood.ui.close(WINDOW)))
	_scroll = scroll
	_drawn_page = _company + ("/confirm" if not _order.is_empty() else "")
	_put_back(keep, scroll)


## Where the player is in the window: the page, how far it is scrolled, and the box being typed in with its caret.
func _place() -> Dictionary:
	var out := {"page": _drawn_page, "scroll": 0, "field": "", "caret": 0}
	if is_instance_valid(_scroll):
		out["scroll"] = _scroll.scroll_vertical
	for n: Node in _box.find_children("*", "LineEdit", true, false):
		if (n as LineEdit).has_focus():
			out["field"] = (n as LineEdit).placeholder_text
			out["caret"] = (n as LineEdit).caret_column
	return out


## The same place again after the window was drawn anew. Another page starts at its top.
func _put_back(keep: Dictionary, scroll: ScrollContainer) -> void:
	if String(keep["page"]) != _drawn_page:
		return
	if String(keep["field"]) != "":
		for n: Node in scroll.find_children("*", "LineEdit", true, false):
			if (n as LineEdit).placeholder_text == String(keep["field"]):
				(n as LineEdit).grab_focus()
				if (n as LineEdit).has_method(&"edit"):
					(n as LineEdit).edit()
				(n as LineEdit).caret_column = int(keep["caret"])
	if int(keep["scroll"]) > 0:
		await get_tree().process_frame   # the new list has no height before that
		await get_tree().process_frame
		if is_instance_valid(scroll):
			scroll.scroll_vertical = int(keep["scroll"])


func _market(list: VBoxContainer) -> void:
	list.add_child(hood.ui.text(_cdate().today("Market day %d" % int(_data.get("day", 0))) + (". Your account: %s. Your positions would close for %s now." % [
		_money(float(_data.get("cash", 0))), _money(float(_data.get("total", 0)))])))
	list.add_child(hood.ui.text("Prices step once a market day, and every trade pushes them a little. Fee: %d%% of every trade, at least %s." % [
		roundi(float(_data.get("fee", 0.0)) * 100.0), _money(float(_data.get("min_fee", 0)))], true))
	if _last_text != "":
		list.add_child(hood.ui.text(_last_text, true))
	list.add_child(hood.ui.rule())
	list.add_child(hood.ui.title("Companies"))
	list.add_child(hood.ui.text("Tap a company to trade it or set orders.", true))
	for v: Variant in _data.get("companies", []):
		if v is Dictionary:
			list.add_child(_company_line(v))
	list.add_child(hood.ui.rule())
	list.add_child(hood.ui.title("The news"))
	var news: Array = _data.get("news", []) if _data.get("news") is Array else []
	if news.is_empty():
		list.add_child(hood.ui.text("No news yet.", true))
	for n: Variant in news:
		if n is Dictionary:
			var row: Dictionary = n
			var bail := bool(row.get("bailout", false))
			var up := bool(row.get("up", false))
			list.add_child(_coloured("%s, %s: %s" % [_cdate().day(int(row.get("day", 0)) + 1, "Day %d" % int(row.get("day", 0))), "BAILOUT" if bail else ("UP" if up else
				"DOWN"), String(row.get("text", ""))], DANGER if bail else (UP if up else DOWN)))


## One company on the market page: the name opens it; price, move and your position beside it.
func _company_line(c: Dictionary) -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	var open: Button = hood.ui.button("%s (%s)" % [String(c.get("name", "")), String(c.get("tag", ""))],
		open_company.bind(String(c.get("id", ""))))
	open.custom_minimum_size = Vector2(200, 0)
	line.add_child(open)
	var change := float(c.get("change", 0.0)) * 100.0
	var price := _coloured("%s  %s%.1f%%" % [_money(float(c.get("price", 0.0))), "+" if change >= 0.0 else "", change],
		UP if change >= 0.0 else DOWN)
	price.autowrap_mode = TextServer.AUTOWRAP_OFF
	price.custom_minimum_size = Vector2(130, 0)
	line.add_child(price)
	var mine: Label = hood.ui.text(_position_short(c), true)
	mine.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(mine)
	return line


func _position_short(c: Dictionary) -> String:
	var held := int(c.get("held", 0))
	var short := int(c.get("short", 0))
	var orders := " · orders set" if float(c.get("stop", 0.0)) > 0.0 or float(c.get("take", 0.0)) > 0.0 else ""
	if held > 0:
		return "You: %s shares, %s%s" % [_shares(held), _money(float(c.get("value", 0))), orders]
	if short > 0:
		return "You: short %s, %s back%s" % [_shares(short), _money(float(c.get("short_back", 0))), orders]
	if bool(c.get("danger", false)):
		return "Close to its floor"
	return "You: none"


# ------------------------------------------------------------------ the Confirm page

## The order on the Confirm page in numbers, {} without one or when there is nothing (left) to sell or cover. The KASTEL
## stocks' Confirm has the same ones; the server works them out again.
func _numbers(c: Dictionary) -> Dictionary:
	if _order.is_empty() or c.is_empty() or not bool(_data.get("at_counter", false)):
		return {}
	var side := String(_order["side"])
	var out: bool = side == "buy" or side == "short"   # money leaves the account
	var price := float(c.get("buy_at" if side in ["buy", "cover"] else "sell_at", c.get("price", 0.0)))
	var held := int(c.get("short" if side == "cover" else "held", 0))
	var milli := int(_order["count"]) * 1000 if int(_order["count"]) > 0 else held
	if not out:
		milli = mini(milli, held)
	if milli <= 0:
		return {}
	var value := price * float(milli) / 1000.0
	var fee := _fee_of(value)
	var collateral := ceili(value * float(_data.get("margin", 0.5)) - 0.0001) if side == "short" else 0
	var total := 0
	match side:
		"buy":
			total = ceili(value - 0.0001) + fee
		"sell":
			total = maxi(0, floori(value + 0.0001) - fee)
		"short":
			total = collateral + fee
		_:
			var part := float(milli) / float(maxi(1, held))
			var back := float(c.get("short_col", 0)) * part + float(c.get("short_sold", 0.0)) * part
			total = maxi(0, floori(back - value + 0.0001) - fee)
	return {"side": side, "milli": milli, "price": price, "collateral": collateral, "fee": fee, "total": total, "out": out}


func _confirm_page(list: VBoxContainer, c: Dictionary, n: Dictionary) -> void:
	list.add_child(hood.ui.title("Confirm"))
	list.add_child(hood.ui.text("%s %s %s: %s %s" % [String(n["side"]).capitalize(), _shares(int(n["milli"])),
		String(c.get("tag", "")), "pay" if bool(n["out"]) else "get", _money(float(n["total"]))]))
	list.add_child(hood.ui.text("Price a share: %s" % _money(float(n["price"]))))
	if int(n["collateral"]) > 0:
		list.add_child(hood.ui.text("Collateral, held: %s" % _money(float(n["collateral"]))))
	list.add_child(hood.ui.text("Fee: %s" % _money(float(n["fee"]))))
	list.add_child(hood.ui.text("Your account: %s" % _money(float(_data.get("cash", 0)))))
	if bool(n["out"]) and int(n["total"]) > int(_data.get("cash", 0)):
		list.add_child(_coloured("Not enough in your account.", DANGER))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(hood.ui.button("CONFIRM", _confirm_order))
	row.add_child(hood.ui.button("CANCEL", _drop_order))
	list.add_child(row)
	list.add_child(hood.ui.text("Your trade pushes the price a little: it fills about here.", true))
	if c.has("buy_at"):
		list.add_child(hood.ui.text(_SHAKEN, true))


# ------------------------------------------------------------------ a company page

func _company_page(list: VBoxContainer, c: Dictionary) -> void:
	list.add_child(hood.ui.button("BACK TO THE MARKET", open_company.bind("")))
	list.add_child(hood.ui.title("%s (%s)" % [String(c.get("name", "")), String(c.get("tag", ""))]))
	if _last_text != "":
		list.add_child(hood.ui.text(_last_text, true))
	var price := float(c.get("price", 0.0))
	var change := float(c.get("change", 0.0)) * 100.0
	list.add_child(_coloured("%s a share, %s%.1f%% since yesterday" % [_money(price), "+" if change >= 0.0 else "",
		change], UP if change >= 0.0 else DOWN))
	list.add_child(hood.ui.text(String(c.get("about", "")), true))
	list.add_child(_Row.chart("co:" + _company, {"unit": "price", "value": price}))
	list.add_child(hood.ui.text(("Base value %s. Floor %s: at the floor it goes bankrupt, holders are diluted and " +
		"shorts are covered at the low.") % [_money(float(c.get("base", 0.0))), _money(float(c.get("floor", 0.0)))],
		true))
	if bool(c.get("danger", false)):
		list.add_child(_coloured("Close to its floor. If it goes bankrupt your shares are diluted. Get out while you can.",
			DANGER))
	list.add_child(hood.ui.rule())
	list.add_child(hood.ui.title("Your position"))
	var held := int(c.get("held", 0))
	var short := int(c.get("short", 0))
	if held > 0:
		list.add_child(hood.ui.text("You hold %s shares. They would sell for %s now (you paid %s)." % [_shares(held),
			_money(float(c.get("value", 0))), _money(float(c.get("paid", 0)))]))
	elif short > 0:
		list.add_child(hood.ui.text(("You are short %s shares, sold at %s. Covering now gives back %s (collateral %s " +
			"held). If the price reaches %s it is force covered: you lose the collateral, never more.") % [
			_shares(short), _money(float(c.get("short_at", 0.0))), _money(float(c.get("short_back", 0))),
			_money(float(c.get("short_col", 0))), _money(float(c.get("forced", 0.0)))]))
	else:
		list.add_child(hood.ui.text("None. Buy if you think it goes up, short if you think it goes down.", true))
	list.add_child(hood.ui.rule())
	list.add_child(hood.ui.title("Trade"))
	if not bool(_data.get("at_counter", false)):
		list.add_child(_coloured("Come up to the clerk's counter to trade or set orders.", DANGER))
		_orders_info(list, c, held, short)
		return
	if _sent:   # no button that sends until the server has answered
		_orders_info(list, c, held, short)
		return
	list.add_child(_field(_count_text, "How many shares", func(t: String) -> void:
		_count_text = _digits(t)
		_update_cost()))
	var picks := HBoxContainer.new()
	picks.add_theme_constant_override("separation", 6)
	for n: int in PICKS:
		picks.add_child(hood.ui.button(str(n), _pick.bind(n)))
	list.add_child(picks)
	_cost_label = hood.ui.text("", true)
	list.add_child(_cost_label)
	_update_cost()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	if short <= 0:
		row.add_child(hood.ui.button("BUY", _trade.bind("buy", false)))
	if held > 0:
		row.add_child(hood.ui.button("SELL", _trade.bind("sell", false)))
		row.add_child(hood.ui.button("SELL ALL", _trade.bind("sell", true)))
	else:
		row.add_child(hood.ui.button("SHORT", _trade.bind("short", false)))
	if short > 0:
		row.add_child(hood.ui.button("COVER", _trade.bind("cover", false)))
		row.add_child(hood.ui.button("COVER ALL", _trade.bind("cover", true)))
	list.add_child(row)
	list.add_child(hood.ui.text(("Short: you sell shares you borrow and buy them back later. Half the value is held " +
		"from your account as collateral; if the price climbs until that is gone, the bank covers it for you."), true))
	_orders_info(list, c, held, short)
	if held <= 0 and short <= 0:
		return
	list.add_child(_field(_stop_text, "Stop loss price (empty: none)", func(t: String) -> void: _stop_text = t.left(9)))
	list.add_child(_field(_take_text, "Take profit price (empty: none)", func(t: String) -> void: _take_text = t.left(9)))
	var orow := HBoxContainer.new()
	orow.add_theme_constant_override("separation", 6)
	orow.add_child(hood.ui.button("SET ORDERS", _send_orders.bind(false)))
	orow.add_child(hood.ui.button("CLEAR ORDERS", _send_orders.bind(true)))
	list.add_child(orow)


func _orders_info(list: VBoxContainer, c: Dictionary, held: int, short: int) -> void:
	list.add_child(hood.ui.rule())
	list.add_child(hood.ui.title("Orders"))
	if held <= 0 and short <= 0:
		list.add_child(hood.ui.text("Orders go on a position: buy or short first.", true))
		return
	var stop := float(c.get("stop", 0.0))
	var take := float(c.get("take", 0.0))
	list.add_child(hood.ui.text("Stop loss: %s. Take profit: %s." % [_money(stop) if stop > 0.0 else "none",
		_money(take) if take > 0.0 else "none"]))
	if held > 0:
		list.add_child(hood.ui.text(("A stop loss under today's price sells all your shares if the price falls to it; " +
			"a take profit over it sells them when it rises to it. The market checks them every market day and fills " +
			"them at that day's price, even while you are away."), true))
	else:
		list.add_child(hood.ui.text(("On a short the stop loss goes over today's price (cover if it climbs to it), " +
			"the take profit under it (cover when it falls to it). Checked every market day, filled at that day's " +
			"price, even while you are away."), true))


## The cost line under the TRADE box: the server's formulas, worked out ahead.
func _update_cost() -> void:
	if _cost_label == null or not is_instance_valid(_cost_label):
		return
	var c := _row(_company)
	var n := _count()
	if c.is_empty() or n < 1:
		_cost_label.text = "Type how many shares to see what it costs."
		return
	var price := float(c.get("price", 0.0))
	var value := float(c.get("buy_at", price)) * float(n)
	var gets := float(c.get("sell_at", price)) * float(n)   # J41: the two are apart while the market is shaken
	var fee := _fee_of(value)
	var held := ceili(gets * float(_data.get("margin", 0.5)) - 0.0001)
	_cost_label.text = "%d shares at %s: buying costs about %s with the fee; selling gets about %s; shorting holds about %s (collateral %s and the fee). Your trade moves the price a little. Your account: %s." % [
		n, _money(price), _money(ceili(value - 0.0001) + fee), _money(maxi(0, floori(gets + 0.0001) - _fee_of(gets))),
		_money(held + _fee_of(gets)), _money(held), _money(float(_data.get("cash", 0)))]
	if c.has("buy_at"):
		_cost_label.text += " " + _SHAKEN


func _fee_of(value: float) -> int:
	return maxi(int(_data.get("min_fee", 1)), ceili(value * float(_data.get("fee", 0.02)) - 0.0001))


# ------------------------------------------------------------------ helpers

func _row(id: String) -> Dictionary:
	for v: Variant in _data.get("companies", []):
		if v is Dictionary and String((v as Dictionary).get("id", "")) == id:
			return v
	return {}


func _field(text: String, hint: String, changed: Callable) -> LineEdit:
	var f := LineEdit.new()
	f.text = text
	f.placeholder_text = hint
	f.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f.add_theme_font_override("font", UITheme.font_title())
	f.add_theme_font_size_override("font_size", UITheme.FONT_MD)
	f.text_changed.connect(changed)
	return f


func _digits(text: String) -> String:
	var out := ""
	for ch: String in text:
		if ch >= "0" and ch <= "9" and out.length() < DIGITS:
			out += ch
	return out.lstrip("0")


## The TRADE box as a count, -1 if empty.
func _count() -> int:
	return _count_text.to_int() if _count_text.is_valid_int() and _count_text.to_int() >= 1 else -1


## A price box: 0 when empty, -1 when not a number.
func _price_in(text: String) -> float:
	var t := text.strip_edges().replace("$", "").replace(",", "")
	if t == "":
		return 0.0
	if not t.is_valid_float():
		return -1.0
	return maxf(-1.0, t.to_float())


func _coloured(text: String, colour: Color) -> Label:
	var l: Label = hood.ui.text(text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", colour)
	return l


func _money(amount: float) -> String:
	if is_equal_approx(amount, floorf(amount)):
		return GameState.format_money(int(amount))
	return "$%.2f" % amount


func _shares(milli: int) -> String:
	if milli % 1000 == 0:
		return str(int(milli / 1000.0))
	return String.num(float(milli) / 1000.0, 3)


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
