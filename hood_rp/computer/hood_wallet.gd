extends VBoxContainer
## HOOD 2000: Wallet: the coins a member of the KASTEL Network has, what they carry, and which wallet pays. Prices only come
## over the Link. It shows and picks; coins move at the Lucky 14 cashier. The server sends what is here
## (modules/kastel_link.gd purse). MIT License, Copyright (c) 2026 Rekington. Design 3.7.

const UNIT := 1000000
const COLUMNS := {
	"all": [{"title": "Coin", "wide": 1.4}, {"title": "Downstairs", "wide": 1.0, "right": true}, {"title": "On you", "wide": 1.0, "right": true}, {"title": "Worth downstairs", "wide": 1.1, "right": true}],
	"carried": [{"title": "Wallet", "wide": 1.4}, {"title": "Coins", "wide": 1.0, "right": true}, {"title": "Worth", "wide": 0.9, "right": true}, {"title": "", "wide": 0.9}],
	"prices": [{"title": "Coin", "wide": 1.6}, {"title": "Price", "wide": 1.0, "right": true}]}

var _os
var _tab := "all"
var _body: VBoxContainer
var _table
var _press: Button
var _graph: Control
var _coin := ""


func setup(os, _id: String) -> void:
	_os = os
	_body = VBoxContainer.new()
	_body.name = "Body"
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override(&"separation", 8)
	add_child(_body)
	_show(_tab)


func fill_toolbar(box: HBoxContainer) -> void:
	box.add_child(_os.tabs([["all", "Overview"], ["carried", "On you"], ["prices", "Prices"]], _tab, _show))


func refresh(_state: Dictionary) -> void:
	_fill()


func _purse() -> Dictionary:
	return _os.state["purse"] if _os.state.get("purse") is Dictionary else {}


func _rows(key: String) -> Array:
	var rows: Variant = _purse().get(key)
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _on() -> bool:
	return bool(_purse().get("on", false))


func status_text() -> String:
	return "Link: up" if _on() else "Link: none"


static func coins_text(u: int) -> String:
	var part := u % UNIT
	return str(u / UNIT) if part == 0 else ("%d.%06d" % [u / UNIT, part]).rstrip("0")


func _money(n: int) -> String:
	return GameState.format_money(n) if n >= 0 else "No signal"


func _tag(id: String) -> String:
	for c: Dictionary in _rows("coins"):
		if c["id"] == id:
			return String(c["tag"])
	return ""


func _show(tab: String) -> void:
	_tab = tab
	for old: Node in _body.get_children():
		_body.remove_child(old)
		old.queue_free()
	_graph = null
	_press = null
	_table = _os.table(COLUMNS[tab], tab != "all", "You carry no wallet. The cashier sells them" if tab == "carried" else "Nothing to show")
	_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(_table)
	var says: Label = _os.label("", 15, _os.TEXT)
	says.name = "Says"
	says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	says.custom_minimum_size.x = 300
	_body.add_child(says)
	if tab == "carried":
		_table.picked.connect(func(_i: int) -> void: _paint())
		_press = _os.button("Pay with this", _pay, Vector2(170, 34))
		_press.name = "Pay"
		_press.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_body.add_child(_press)
	elif tab == "prices":
		_table.picked.connect(func(i: int) -> void:
			if i >= 0 and i < _rows("coins").size():
				_draw_price(String(_rows("coins")[i]["id"])))
	_fill()


func _fill() -> void:
	if _table == null:
		return
	match _tab:
		"all":
			_table.set_rows(_rows("coins").map(func(c: Dictionary) -> Array:
				return ["%s (%s)" % [c["name"], c["tag"]], coins_text(int(c["banked"])), coins_text(int(c["carried"])), _money(int(c["worth"]))]))
		"carried":
			_table.set_rows(_rows("wallets").map(func(w: Dictionary) -> Array:
				return ["%s, no. %04d" % [_tag(String(w["coin"])), int(w["serial"]) % 10000], coins_text(int(w["u"])), _money(int(w["worth"])), "Pays" if bool(w.get("paying", false)) else ""]))
		"prices":
			_table.set_rows(_rows("coins").map(func(c: Dictionary) -> Array:
				return ["%s (%s)" % [c["name"], c["tag"]], "$%.2f" % float(c["price"])]) if _on() else [])
			if _on() and _graph == null and not _rows("coins").is_empty():
				_draw_price(String(_rows("coins")[0]["id"]))
			elif not _on() and _graph != null:
				_graph.queue_free()
				_graph = null
	_paint()


func _paint() -> void:
	var says := _body.find_child("Says", true, false) as Label
	var shut := str(_purse().get("shut", ""))
	if shut != "":
		says.text = shut
	elif _tab == "all":
		var sum := 0
		for c: Dictionary in _rows("coins"):
			sum += maxi(int(c["worth"]), 0)
		says.text = "All together %s. Coins move at the cashier." % GameState.format_money(sum) if _on() else "No signal. What your coins are worth comes over the Link."
	elif _tab == "prices":
		says.text = "" if _on() else "No signal. Open the Network Setup Wizard."
	elif _press != null:
		var w := _picked()
		_press.disabled = w.is_empty()
		_press.text = "Stop paying with it" if bool(w.get("paying", false)) else "Pay with this"
		says.text = "Shops take coins from the wallet that pays, until you stop it."
	_os.write_status()


func _picked() -> Dictionary:
	var i: int = _table.selected
	return _rows("wallets")[i] if i >= 0 and i < _rows("wallets").size() else {}


func _pay() -> void:
	var w := _picked()
	if w.is_empty():
		return
	_press.disabled = true
	_os.pay("wallet_pay", {"serial": int(w["serial"]), "on": not bool(w.get("paying", false))})
	get_tree().create_timer(0.6).timeout.connect(func() -> void:
		if is_inside_tree() and _os.live:
			_os.ask("ping"))


func _draw_price(id: String) -> void:
	if _graph != null and id == _coin:
		return
	_coin = id
	if _graph != null:
		_body.remove_child(_graph)
		_graph.queue_free()
	_graph = _os.graph("coin:" + id, {"title": _tag(id), "unit": "price"})
	_graph.custom_minimum_size.y = 170
	_body.add_child(_graph)


func menus() -> Array:
	return [{"title": "File", "items": func() -> Array:
			return [_os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]},
		{"title": "View", "items": func() -> Array:
			return [_os.word("refresh", func() -> void: _os.ask("ping"))]},
		{"title": "Network", "items": func() -> Array:
			return [_os.word("wizard", func() -> void: _os.open_program("network_wizard"), {"enabled": _os.can_open("network_wizard")})]}]
