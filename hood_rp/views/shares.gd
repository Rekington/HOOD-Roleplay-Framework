extends Node
## Stocks and Shares (legal): the window the bank clerk's banker list opens (views/banker.gd "STOCKS AND SHARES").
## MIT License, Copyright (c) 2026 Rekington. Server: hood_rp_server modules/stocks.gd. Docs: docs/stocks.md.
##
## Shows what the server sends and asks only:
##   stocks_open {} -> stocks_state {ok, at_counter, day, fee, min_fee, cash, total, companies, news} or {ok: false,
##       reason}. Each company: today's price, the change since yesterday, the last days, its floor (and a warning
##       near it), your shares and what they would sell for now.
##   stocks_trade {id, side: "buy" | "sell", shares} (sell 0 = all) -> stocks_result {ok, text}, then stocks_state.
## Buttons: BUY 1, BUY 10, SELL 1, SELL 10, SELL ALL; the server checks the counter, the price and your account.
## The server never sends the week ahead, so nothing here can show it.
##
## Hooks: Engine.get_meta(&"hood_rp_shares") is this node; ask_open() asks the server and opens on the answer.
## Game and loader pieces used: hood.ui.window / open / close / title / text / rule / button, UIManager.find_window,
## GameState.format_money, UITheme colours.

const WINDOW := &"hood_rp_shares"
const META := &"hood_rp_shares"
const ASK_WAIT := 3.0
const UP := Color(0.45, 0.85, 0.45)
const DOWN := Color(0.95, 0.42, 0.38)
const DANGER := Color(1.0, 0.55, 0.2)

var hood
var net: Node
var _box: VBoxContainer
var _data := {}
var _asked_at := -1.0
var _last_text := ""


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	hood.ui.window(WINDOW, "Stocks and Shares", _build, {"width": 560, "on_open": func(_w: Node) -> void: _refresh(),
		"on_close": func(_w: Node) -> void: _last_text = ""})
	Engine.set_meta(META, self)
	net.on("stocks_state", _on_state)
	net.on("stocks_result", _on_result)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_data = {}
			_asked_at = -1.0
			hood.ui.close(WINDOW))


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


func _on_state(data: Variant) -> void:
	if not data is Dictionary:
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
		hood.ui.open(WINDOW)


func _on_result(data: Variant) -> void:
	if data is Dictionary:
		_last_text = String((data as Dictionary).get("text", ""))


func _is_open() -> bool:
	var w = UIManager.find_window(WINDOW)
	return w != null and w.is_open


func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _trade(id: String, side: String, shares: int) -> void:
	net.request("stocks_trade", {"id": id, "side": side, "shares": shares})


# ------------------------------------------------------------------ drawing

func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	if _data.is_empty() or not bool(_data.get("ok", false)):
		_box.add_child(hood.ui.text("Asking the bank for today's prices...", true))
		return
	var fee_pct := roundi(float(_data.get("fee", 0.0)) * 100.0)
	_box.add_child(hood.ui.text("Market day %d. Your account: %s. Your shares would sell for %s now." % [
		int(_data.get("day", 0)), _money(float(_data.get("cash", 0))), _money(float(_data.get("total", 0)))]))
	_box.add_child(hood.ui.text("Fee: %d%% of every buy and every sell, at least %s. Prices change once a day." % [
		fee_pct, _money(float(_data.get("min_fee", 0)))], true))
	if not bool(_data.get("at_counter", false)):
		_box.add_child(_coloured("Come up to the clerk's counter to buy or sell.", DANGER))
	if _last_text != "":
		_box.add_child(hood.ui.text(_last_text, true))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	for c: Variant in _data.get("companies", []):
		if c is Dictionary:
			_company(list, c)
	list.add_child(hood.ui.rule())
	list.add_child(hood.ui.title("The news"))
	var news: Array = _data.get("news", []) if _data.get("news") is Array else []
	if news.is_empty():
		list.add_child(hood.ui.text("No news yet.", true))
	for n: Variant in news:
		if n is Dictionary:
			var row: Dictionary = n
			var mark := "BAILOUT" if bool(row.get("bailout", false)) else ("UP" if bool(row.get("up", false)) else "DOWN")
			var colour := DANGER if bool(row.get("bailout", false)) else (UP if bool(row.get("up", false)) else DOWN)
			var line := _coloured("Day %d, %s: %s" % [int(row.get("day", 0)), mark, String(row.get("text", ""))], colour)
			list.add_child(line)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 460)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_box.add_child(scroll)
	var close = hood.ui.button("CLOSE", func() -> void: hood.ui.close(WINDOW))
	_box.add_child(close)


func _company(list: VBoxContainer, c: Dictionary) -> void:
	list.add_child(hood.ui.rule())
	var id := String(c.get("id", ""))
	var price := float(c.get("price", 0.0))
	var change := float(c.get("change", 0.0)) * 100.0
	list.add_child(hood.ui.title("%s (%s)" % [String(c.get("name", id)), String(c.get("tag", ""))]))
	var head := "%s a share, %s%.1f%% since yesterday" % [_money(price), "+" if change >= 0.0 else "", change]
	list.add_child(_coloured(head, UP if change >= 0.0 else DOWN))
	list.add_child(hood.ui.text(String(c.get("about", "")), true))
	var days: Array[String] = []
	for h: Variant in c.get("history", []):
		if h is Dictionary:
			days.append("%s%s" % [_money(float(h.get("price", 0.0))), " (bailout)" if bool(h.get("bailout", false)) else ""])
	list.add_child(hood.ui.text("Last days: %s" % ", ".join(PackedStringArray(days)), true))
	list.add_child(hood.ui.text("Base value %s. Floor %s: at the floor it goes bankrupt." % [
		_money(float(c.get("base", 0.0))), _money(float(c.get("floor", 0.0)))], true))
	if bool(c.get("danger", false)):
		list.add_child(_coloured("Close to its floor. If it goes bankrupt your shares are diluted. Get out while you can.",
			DANGER))
	var held := int(c.get("held", 0))
	if held > 0:
		list.add_child(hood.ui.text("You hold %s shares. They would sell for %s now (you paid %s)." % [_shares(held),
			_money(float(c.get("value", 0))), _money(float(c.get("paid", 0)))]))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(hood.ui.button("BUY 1", _trade.bind(id, "buy", 1)))
	row.add_child(hood.ui.button("BUY 10", _trade.bind(id, "buy", 10)))
	if held > 0:
		row.add_child(hood.ui.button("SELL 1", _trade.bind(id, "sell", 1)))
		row.add_child(hood.ui.button("SELL 10", _trade.bind(id, "sell", 10)))
		row.add_child(hood.ui.button("SELL ALL", _trade.bind(id, "sell", 0)))
	list.add_child(row)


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
