extends Node
## Crypto: a coin window (since I3 the cashier only points to the KASTEL Network app, so nothing opens it). All rights reserved (private test build, see LICENSE).,
## Copyright (c) 2026 Rekington. Server: hood_rp_server modules/crypto.gd. Docs: docs/crypto.md.
##
## Shows what the server sends and asks only:
##   crypto_open {} -> crypto_state {ok, at_counter, day, fee, min_fee, cash, total, heat, coins, news} or {ok: false,
##       reason}. Each coin: today's price, the change since yesterday, the last days, its floor (and a warning near
##       it), which miners mine it, your wallet and what it would sell for now.
##   crypto_trade {id, side: "buy" | "sell", coins} (sell 0 = all) -> crypto_result {ok, text}, then crypto_state.
## Buttons: BUY 1, BUY 10, SELL 1, SELL ALL. Cash comes from and goes into your pockets; the server checks you are
## downstairs, the price and your cash. Each coin also shows its circulating supply, network and the exchange's push
## (G2); the KASTEL Network app (views/darkweb.gd) shows the same with a quote before every trade. The server never sends the week ahead, so nothing here can show it.
##
## Hooks: Engine.get_meta(&"hood_rp_crypto") is this node; ask_open() asks the server and opens on the answer.
## Game and loader pieces used: hood.ui.window / open / close / title / text / rule / button / toast,
## UIManager.find_window, GameState.format_money.

const WINDOW := &"hood_rp_crypto"
const META := &"hood_rp_crypto"
const ASK_WAIT := 3.0
const UNIT := 1000000
const UP := Color(0.45, 0.85, 0.45)
const DOWN := Color(0.95, 0.42, 0.38)
const DANGER := Color(1.0, 0.55, 0.2)
const HEAT_LINES := {
	"quiet": "The cashier says the city's money printers are quiet. Coins are cheap.",
	"steady": "The cashier says the city's money printers hum along. Coins hold.",
	"busy": "The cashier says the city's money printers are busy. Coins climb.",
	"roaring": "The cashier says every money printer in the city is roaring. Coins fly.",
}

var hood
var net: Node
var _box: VBoxContainer
var _data := {}
var _asked_at := -1.0
var _last_text := ""


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	hood.ui.window(WINDOW, "Crypto", _build, {"width": 560, "on_open": func(_w: Node) -> void: _refresh(),
		"on_close": func(_w: Node) -> void: _last_text = ""})
	Engine.set_meta(META, self)
	net.on("crypto_state", _on_state)
	net.on("crypto_result", _on_result)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_data = {}
			_asked_at = -1.0
			hood.ui.close(WINDOW))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


## Ask the server for the coins; the window opens on its answer.
func ask_open() -> void:
	if not net.active:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _asked_at >= 0.0 and now - _asked_at < ASK_WAIT:
		return
	_asked_at = now
	net.request("crypto_open", {})


func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var asked := _asked_at >= 0.0
	_asked_at = -1.0
	_data = data
	if not bool(_data.get("ok", false)):
		if asked:
			hood.ui.toast(String(_data.get("reason", "Nobody trades coins here.")))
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


func _trade(id: String, side: String, coins: int) -> void:
	net.request("crypto_trade", {"id": id, "side": side, "coins": coins})


# ------------------------------------------------------------------ drawing

func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	if _data.is_empty() or not bool(_data.get("ok", false)):
		_box.add_child(hood.ui.text("Asking the cashier for today's prices...", true))
		return
	var fee_pct := roundi(float(_data.get("fee", 0.0)) * 100.0)
	_box.add_child(hood.ui.text("Market day %d. Cash on you: %s. Your wallet would sell for %s now." % [
		int(_data.get("day", 0)), _money(float(_data.get("cash", 0))), _money(float(_data.get("total", 0)))]))
	_box.add_child(hood.ui.text(("Cash only, no bank. The cashier takes %d%% of every buy and every sell, at least %s. " +
		"Prices change once a day.") % [fee_pct, _money(float(_data.get("min_fee", 0)))], true))
	var heat := String(_data.get("heat", ""))
	if HEAT_LINES.has(heat):
		_box.add_child(hood.ui.text(String(HEAT_LINES[heat]), true))
	if not bool(_data.get("at_counter", false)):
		_box.add_child(_coloured("Come downstairs to the Lucky 14 to buy or sell.", DANGER))
	if _last_text != "":
		_box.add_child(hood.ui.text(_last_text, true))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	for c: Variant in _data.get("coins", []):
		if c is Dictionary:
			_coin(list, c)
	list.add_child(hood.ui.rule())
	list.add_child(hood.ui.title("Word downstairs"))
	var news: Array = _data.get("news", []) if _data.get("news") is Array else []
	if news.is_empty():
		list.add_child(hood.ui.text("Nothing yet.", true))
	for n: Variant in news:
		if n is Dictionary:
			var row: Dictionary = n
			var crash := bool(row.get("bailout", false))
			var mark := "CRASH" if crash else ("UP" if bool(row.get("up", false)) else "DOWN")
			var colour := DANGER if crash else (UP if bool(row.get("up", false)) else DOWN)
			list.add_child(_coloured("Day %d, %s: %s" % [int(row.get("day", 0)), mark, String(row.get("text", ""))],
				colour))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 460)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_box.add_child(scroll)
	_box.add_child(hood.ui.button("CLOSE", func() -> void: hood.ui.close(WINDOW)))


func _coin(list: VBoxContainer, c: Dictionary) -> void:
	list.add_child(hood.ui.rule())
	var id := String(c.get("id", ""))
	var price := float(c.get("price", 0.0))
	var change := float(c.get("change", 0.0)) * 100.0
	list.add_child(hood.ui.title("%s (%s)" % [String(c.get("name", id)), String(c.get("tag", ""))]))
	var head := "%s a coin, %s%.1f%% since yesterday" % [_money(price), "+" if change >= 0.0 else "", change]
	list.add_child(_coloured(head, UP if change >= 0.0 else DOWN))
	list.add_child(hood.ui.text(String(c.get("about", "")), true))
	var days: Array[String] = []
	for h: Variant in c.get("history", []):
		if h is Dictionary:
			days.append("%s%s" % [_money(float(h.get("price", 0.0))), " (relaunch)" if bool(h.get("bailout", false)) else ""])
	list.add_child(hood.ui.text("Last days: %s" % ", ".join(PackedStringArray(days)), true))
	var mined_by := String(c.get("mined_by", ""))
	list.add_child(hood.ui.text("Floor %s: at the floor it crashes and is relaunched at %s.%s" % [
		_money(float(c.get("floor", 0.0))), _money(float(c.get("base", 0.0))),
		(" Mined by %s miners." % mined_by) if mined_by != "" else ""], true))
	if c.has("supply"):
		var pressure := roundi(float(c.get("pressure", 0.0)) * 100.0)
		list.add_child(hood.ui.text("In wallets: %s %s. Network: %s rigs.%s Every trade moves the price for everyone." % [
			_coins(int(c.get("supply", 0))), String(c.get("tag", "")), str(snappedf(float(c.get("network", 0.0)), 0.1)),
			(" Sold off %d%% under where mining holds it." % -pressure) if pressure < 0 else
			((" Bought up %d%% over it." % pressure) if pressure > 0 else "")], true))
	if bool(c.get("danger", false)):
		list.add_child(_coloured("Close to its floor. If it crashes your wallet is swapped down. Sell while you can.",
			DANGER))
	var held := int(c.get("held", 0))
	if held > 0:
		list.add_child(hood.ui.text("Your wallet: %s %s. It would sell for %s now (you paid %s)." % [_coins(held),
			String(c.get("tag", "")), _money(float(c.get("value", 0))), _money(float(c.get("paid", 0)))]))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(hood.ui.button("BUY 1", _trade.bind(id, "buy", 1)))
	row.add_child(hood.ui.button("BUY 10", _trade.bind(id, "buy", 10)))
	if held > 0:
		row.add_child(hood.ui.button("SELL 1", _trade.bind(id, "sell", 1)))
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


## Millionths of a coin as text: "3", "0.104166".
func _coins(u: int) -> String:
	var whole := floori(float(u) / float(UNIT))
	var part := u - whole * UNIT
	if part == 0:
		return str(whole)
	return ("%d.%06d" % [whole, part]).rstrip("0")
