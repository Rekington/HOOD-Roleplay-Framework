extends VBoxContainer
## J56: the programs of Ledgerline 2000, the computer of a shop a player runs (views/computer_os.gd PROGRAMS): Stock and
## Orders, Prices, Takings (with a graph), Staff and Wages, Contracts. It shows what hood_rp_server
## modules/business_computer.gd sent, which is only what this person's rights allow. MIT License, Copyright (c) 2026
## Rekington. See docs/business_computer.md.
##
## It decides nothing. Every button sends the message the phone sends (views/businesses.gd: `business` and
## `business_contract`, the same ops and fields), and asks twice exactly where the phone does. A button that can do
## nothing now is not there.
##
## A button's work is a deed: {text, ask, channel, op, more}. `ask` is the question of the first press, "" for none. The
## deeds are worked out again whenever something changes (_paint), so a question about an old amount never goes through.

const CONFIRM_SECONDS := 4.0   # as on the phone
const AFTER := 1.0             # no second press before the server has had this long to answer
const SOON := 0.3              # after its answer: fresh numbers
const VAN_BOXES := 32
const SIDE := 290              # width of the panel beside the goods
const STAFF_SIDE := 320
const RIGHTS := ["stock", "prices", "till", "hire"]
const RIGHT_NAMES := {"stock": "Stock", "prices": "Prices", "till": "Till", "hire": "Hire"}
const SPANS := [7, 30]
const FIGURES := {"money": "Money", "n": "Sales", "units": "Items", "cash": "Cash", "top": "Top cash"}
const FIGURE_WIDE := {"money": 76, "n": 70, "units": 70, "cash": 64, "top": 96}   # all five and a list of shops fit on the bar
const CASH_FIGURES := ["cash", "top"]   # only where the server sends them: how much was cash, and the biggest cash sale
const CASH_STEPS := [-1000, -100, -10, 10, 100, 1000]
const MOST_CASH := 1000000     # the phone's own limit of the amount
const STATES := {"open": "Waiting", "running": "Running", "done": "Work done", "dispute": "Disputed", "paid": "Paid",
	"refused": "Refused", "withdrawn": "Withdrawn", "unanswered": "No answer", "failed": "Out of time", "split": "Half each",
	"given back": "Money back"}
const CITY_ROW := "city"       # the id of the city's offer among the contracts
const WORK_KIND := "Work"
const COLUMNS := {
	"kinds": [{"title": "Kind", "wide": 1.6}, {"title": "Out", "wide": 0.6, "right": true}],
	"stock": [{"title": "Goods", "wide": 2.0}, {"title": "Left", "wide": 0.7, "right": true},
		{"title": "Boxes", "wide": 0.7, "right": true}],
	"prices": [{"title": "Goods", "wide": 1.7}, {"title": "Normal", "wide": 0.9, "right": true},
		{"title": "Yours", "wide": 0.9, "right": true}],
	"sales": [{"title": "Last sales", "wide": 1.8}, {"title": "", "wide": 1.0, "right": true}],
	"moves": [{"title": "Till", "wide": 1.8}, {"title": "", "wide": 1.0, "right": true}],
	"staff": [{"title": "Who works here", "wide": 1.4}, {"title": "May use", "wide": 1.8}],
	"near": [{"title": "Standing near you", "wide": 1.0}],
	"deals": [{"title": "Contract", "wide": 1.8}, {"title": "With", "wide": 1.5}, {"title": "State", "wide": 0.9},
		{"title": "Price", "wide": 0.8, "right": true}],
	"with": [{"title": "With", "wide": 1.0}],
	"what": [{"title": "What", "wide": 1.0}],
	"which": [{"title": "Which", "wide": 1.8}, {"title": "Left", "wide": 0.7, "right": true}],
}

var page := ""
var _os
var _dir := ""
var _press: GDScript         # press_room.gd: its number texts
var _state := {}
var _d: Dictionary = {}      # what is being made up, kept by the desktop until the player gets up
var _tables := {}            # name -> table.gd
var _buttons := {}           # name -> Button with a deed
var _deeds := {}             # name -> deed; no entry while there is nothing to do
var _texts := {}             # name -> Label
var _boxes := {}             # name -> a Control shown or hidden as a whole
var _steps := {}             # name -> [{button, by}]
var _toggles := {}           # name -> Button that only changes what is shown
var _rows := {}              # table name -> what its rows stand for
var _confirm := ""           # the deed the next press does, "" when it only asks
var _confirm_left := 0.0
var _again := 0.0            # until fresh numbers are asked for
var _plot
var _which: Button            # the list of shops, on a home computer


func setup(os, page_id: String) -> void:
	_os = os
	page = page_id
	_dir = (get_script() as Script).resource_path.get_base_dir()
	_press = load(_dir.path_join("press_room.gd"))
	_d = _os.drafts
	_d.merge({"group": "", "item": "", "basket": {}, "prices": {}, "figure": "money", "span": 7, "cash": 0, "wage": 0,
		"person": 0, "near": 0, "deal": "", "making": false, "new": {}})
	add_theme_constant_override(&"separation", 8)
	match page:
		"stock", "prices":
			_build_goods()
		"takings":
			_build_takings()
		"staff":
			_build_staff()
		_:
			_build_deals()


func fill_toolbar(box: HBoxContainer) -> void:
	var shops: Array = _list(_os.state["ledger"], "shops") if _os.state.get("ledger") is Dictionary else []
	if shops.size() > 1:   # Ledgerline Remote, on a home computer: which of their shops
		_which = _os.drop(shops.map(func(s: Dictionary) -> Array: return [str(s["id"]), str(s["name"])]), str(_os.state["ledger"].get("shop", {}).get("id", "")), _turn_to, 180)
		_which.name = "Which"
		box.add_child(_which)
	match page:
		"stock":
			_button(box, "Open", 170)
			_button(box, "Order", 180)
			_toggle(box, "Clear", "Empty the order", _empty_order, 160)
		"prices":
			_button(box, "Open", 170)
			_button(box, "SetPrice", 200)
		"takings":
			for figure: String in FIGURES:
				_toggle(box, "Figure_" + figure, String(FIGURES[figure]), _change.bind("figure", figure), int(FIGURE_WIDE[figure]))
			var spans: Array = []
			for span: int in SPANS:
				spans.append([str(span), "%d days" % span])
			var pick: Button = _os.drop(spans, str(int(_d["span"])), func(id: String) -> void: _change("span", int(id)), 110)
			pick.name = "Span"
			box.add_child(pick)
		"staff":
			_button(box, "Hire", 170)
		_:
			_toggle(box, "New", "New contract", _turn_page, 170)
			_button(box, "Send", 180)
	var hint := _label(box, "Hint", 1)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER


## Another shop: what was made up for the last one is dropped.
func _turn_to(id: String) -> void:
	_d.merge({"group": "", "item": "", "basket": {}, "prices": {}, "cash": 0, "wage": 0, "person": 0, "near": 0, "deal": "", "making": false, "new": {}}, true)
	_os.ask_for(_which, "ledger_shop", {"shop": id}, true)


func refresh(state: Dictionary) -> void:
	_state = state
	_show()


func status_text() -> String:
	var shop := _shop()
	if shop.is_empty():
		return ""
	var out := "%s, %s" % [shop["name"], "open" if bool(shop["open"]) else "closed"]
	if _may("till") or bool(shop.get("police", false)):
		out += "    Till %s" % _money(int(shop.get("till", 0)))
		if _ledger().has("live"):
			out += ", live" if bool(_ledger()["live"]) else ""
	if bool(shop.get("police", false)):   # an officer with a warrant (hood_rp_server data/shop_books.gd): nothing here can be pressed
		out += "    Search warrant: only to look at"
	if bool(shop.get("down", false)):
		out += "    The shop's network is down: only to look at"
	return out


func menus() -> Array:
	var items: Array = []
	if page == "takings":
		items.append(_os.word("print", _print_day, {"enabled": _os.can_print()}))
	elif page == "prices":
		items.append(_os.word("print", _print_prices, {"enabled": _os.can_print()}))
	return [{"title": "File", "items": items + [{"sep": true}, _os.word("close", func() -> void: _os.close_window(_os.window_of(self).id))]}] if not items.is_empty() else []


func _print_day() -> void:
	_os.print_text(self, "Day Sheet, %s" % str(_shop().get("name", "")), day_sheet(_shop(), _list(_ledger(), "days"), _money))


func _print_prices() -> void:
	_os.print_text(self, "Price list, %s" % str(_shop().get("name", "")), price_list(_list(_shop(), "stock"), _money))


## What a day's paper says. Pure. `days`: oldest first, today last.
static func day_sheet(shop: Dictionary, days: Array, money: Callable) -> String:
	var out := PackedStringArray([str(shop.get("name", "")).to_upper(), "Day Sheet", "", "Sales today: %s" % money.call(int(shop.get("today", 0))),
		"Last 7 days: %s" % money.call(int(shop.get("week", 0))), "In the till: %s" % money.call(int(shop.get("till", 0)))])
	var last: Array = days.slice(-7)
	if not last.is_empty():
		out.append_array(["", "Day by day:"])
	for i: int in last.size():
		var back := last.size() - 1 - i
		out.append("%s: %s, %d sold" % ["Today" if back == 0 else "%d day%s ago" % [back, "" if back == 1 else "s"], money.call(int(last[i].get("money", 0))), int(last[i].get("units", 0))])
	return "\n".join(out)


## A price list for the counter. Pure.
static func price_list(stock: Array, money: Callable) -> String:
	var out := PackedStringArray(["PRICE LIST"])
	var groups := {}
	for row: Dictionary in stock:
		if int(row.get("units", 0)) > 0:
			(groups.get_or_add(str(row.get("group", "")), []) as Array).append("%s  %s" % [row["name"], money.call(int(row["price"]))])
	for group: String in groups:
		out.append_array(["", group])
		out.append_array(groups[group])
	return "\n".join(out) if groups.size() > 0 else "PRICE LIST\n\nNothing in stock."


## The server answered one of the phone's messages (computer_os.gd answered). What is done is made up no more.
func answered(ok: bool, op: String) -> void:
	if ok:
		match op:
			"order":
				_d["basket"] = {}
			"price":
				(_d["prices"] as Dictionary).erase(_d["item"])
			"deposit", "withdraw":
				_d["cash"] = 0
			"wage":
				_d["wage"] = 0
			"ask", "offer":
				_d["new"] = {}
				_d["making"] = false
	_again = SOON
	_show()


func _process(delta: float) -> void:
	if _confirm != "":
		_confirm_left -= delta
		if _confirm_left <= 0.0:
			_confirm = ""
			_paint()
	if _again > 0.0:
		_again -= delta
		if _again <= 0.0:
			_os.ask("ping")
			_paint()


# ------------------------------------------------------------------ what is known

func _ledger() -> Dictionary:
	return _state.get("ledger", {}) if _state.get("ledger") is Dictionary else {}


func _shop() -> Dictionary:
	return _ledger().get("shop", {}) if _ledger().get("shop") is Dictionary else {}


func _deals() -> Dictionary:
	return _ledger().get("deals", {}) if _ledger().get("deals") is Dictionary else {}


static func _list(from: Dictionary, key: String) -> Array:
	var v: Variant = from.get(key)
	return v if v is Array else []


static func _find(rows: Array, key: String, value: Variant) -> Dictionary:
	for row: Variant in rows:
		if row is Dictionary and (row as Dictionary).get(key) == value:
			return row
	return {}


func _may(right: String) -> bool:
	return _list(_shop(), "rights").has(right)


func _inside() -> bool:
	return bool(_shop().get("in", false))


## In the shop, or at a home computer with Ledgerline Remote: everything but cash and hiring.
func _can_act() -> bool:
	return _inside() or bool(_shop().get("remote", false))


func _money(amount: int) -> String:
	return ("-$" if amount < 0 else "$") + String(_press.commas(absi(amount)))


static func time_text(minutes: int) -> String:
	if minutes < 60:
		return "%d min" % maxi(minutes, 1)
	return "%d h" % ceili(float(minutes) / 60.0)


# ------------------------------------------------------------------ the pieces

func _table(parent: Container, node_name: String, cols: String, can_pick: bool, empty: String, share := 1.0) -> void:
	var table = load(_dir.path_join("table.gd")).new()
	table.name = node_name
	table.setup(_os, COLUMNS[cols], can_pick, empty)
	table.size_flags_stretch_ratio = share
	parent.add_child(table)
	_tables[node_name] = table


func _line(parent: Container, gap := 8) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", gap)
	parent.add_child(line)
	return line


func _column(parent: Container, node_name: String) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = node_name
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", 8)
	parent.add_child(column)
	_boxes[node_name] = column
	return column


## The sunk panel beside a table.
func _side(parent: Container, wide: int) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.name = "Side"
	panel.custom_minimum_size = Vector2(wide, 0)
	panel.add_theme_stylebox_override(&"panel", _os.bevel(_os.CONTENT, true))
	parent.add_child(panel)
	_boxes["Side"] = panel
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 8)
	panel.add_child(column)
	return column


## A text of at most `lines` lines that cuts what is longer.
func _label(parent: Container, node_name: String, lines: int) -> Label:
	var l: Label = _os.label("", 16, _os.TEXT)
	l.name = node_name
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if lines > 1:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.max_lines_visible = lines
	else:
		l.clip_text = true
	parent.add_child(l)
	_texts[node_name] = l
	return l


func _write(node_name: String, text: String) -> void:
	var l: Label = _texts.get(node_name)
	if l != null:
		l.text = text
		l.visible = text != ""


## A button with a deed. `box`: a check box, ticked while its deed is "on".
func _button(parent: Container, node_name: String, wide := 0, box := false) -> void:
	var press := _press_deed.bind(node_name)
	var b: Button = _os.check("", press, Vector2(wide, 38)) if box else _os.button("", press, Vector2(wide, 38))
	b.name = node_name
	if wide == 0:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.visible = false
	parent.add_child(b)
	_buttons[node_name] = b


## A button that only changes what is shown here.
func _toggle(parent: Container, node_name: String, text: String, press: Callable, wide: int) -> void:
	var b: Button = _os.button(text, press, Vector2(wide, 38))
	b.name = node_name
	parent.add_child(b)
	_toggles[node_name] = b


## The picked one of a few stands pressed in.
func _mark(node_name: String, on: bool) -> void:
	var b: Button = _toggles.get(node_name)
	if b == null:
		return
	_os.light_tab(b, on)


## Buttons that change a number: those that take off, the number itself, those that add.
func _stepper(parent: Container, node_name: String, bys: Array, change: Callable) -> void:
	var line := _line(parent, 4)
	_boxes["Steps" + node_name] = line
	var made: Array = []
	var shown := false
	for by: int in bys:
		if by > 0 and not shown:
			shown = true
			var value := _label(line, node_name, 1)
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var entry := {"by": by}
		var wide := 62 if absi(by) >= 100 else (56 if absi(by) >= 10 else 42)
		var b: Button = _os.button("", func() -> void: change.call(int(entry["by"])), Vector2(wide, 38))
		b.name = "%s%d" % [node_name + ("Less" if by < 0 else "More"), made.size()]
		b.add_theme_font_size_override(&"font_size", 15 if _os.has_method(&"m") else 14)
		line.add_child(b)
		entry["button"] = b
		made.append(entry)
	_steps[node_name] = made


## `bys`: other steps than it was made with. One that changes nothing can't be pressed, one of 0 is not there.
func _paint_steps(node_name: String, value: int, low: int, high: int, text: String, bys: Array = []) -> void:
	var made: Array = _steps[node_name]
	for i: int in made.size():
		var entry: Dictionary = made[i]
		if i < bys.size():
			entry["by"] = int(bys[i])
		var by := int(entry["by"])
		var b: Button = entry["button"]
		b.visible = by != 0
		b.text = "%s%d" % ["+" if by > 0 else "-", absi(by)]
		b.disabled = clampi(value + by, low, high) == value
	_write(node_name, text)


func _change(key: String, value: Variant) -> void:
	_d[key] = value
	_show()


# ------------------------------------------------------------------ pressing

static func deed(text: String, ask: String, channel: String, op: String, more: Dictionary = {}) -> Dictionary:
	return {"text": text, "ask": ask, "channel": channel, "op": op, "more": more}


static func _key(node_name: String, work: Dictionary) -> String:
	return "%s|%s|%s|%s" % [node_name, work["op"], work["ask"], work["more"]]


func _press_deed(node_name: String) -> void:
	var work: Dictionary = _deeds.get(node_name, {})
	if work.is_empty() or _again > 0.0:
		return
	if String(work["ask"]) != "" and _confirm != _key(node_name, work):
		_confirm = _key(node_name, work)
		_confirm_left = CONFIRM_SECONDS
		_paint()
		return
	_confirm = ""
	_again = AFTER
	var message := {"op": String(work["op"]), "shop": String(_shop().get("id", ""))}
	message.merge(work["more"], true)
	_os.pay(String(work["channel"]), message)
	_paint()


func _show() -> void:
	match page:
		"stock", "prices":
			_show_goods()
		"takings":
			_show_takings()
		"staff":
			_show_staff()
		_:
			_show_deals()
	_paint()


## What every button does now, and its words.
func _paint() -> void:
	_deeds = {}
	if not _shop().is_empty():
		match page:
			"stock", "prices":
				_deeds_goods()
			"takings":
				_deeds_takings()
			"staff":
				_deeds_staff()
			_:
				_deeds_deals()
	var asking := false
	for node_name: String in _buttons:
		var b: Button = _buttons[node_name]
		var work: Dictionary = _deeds.get(node_name, {})
		b.visible = not work.is_empty()
		if work.is_empty():
			continue
		var sure: bool = _confirm != "" and _confirm == _key(node_name, work)
		if sure:
			asking = true
		b.text = String(work["ask"]) if sure else String(work["text"])
		b.disabled = _again > 0.0
	if not asking:
		_confirm = ""


# ------------------------------------------------------------------ Stock and Orders, Prices

func _build_goods() -> void:
	var line := _line(self, 12)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table(line, "Kinds", "kinds", true, "", 0.6)
	_table(line, "Goods", page, true, "Bare shelves. Very tidy")
	_tables["Kinds"].picked.connect(func(index: int) -> void: _change("group", String(_rows["Kinds"][index])))
	_tables["Goods"].picked.connect(func(index: int) -> void: _change("item", String(_rows["Goods"][index]["id"])))
	var side := _side(line, SIDE)
	_label(side, "Name", 2)
	_label(side, "About", 4)
	_label(side, "StepTitle", 1)
	if page == "stock":
		_stepper(side, "Boxes", [-1, 1], _step_boxes)
		_label(side, "Total", 3)
	else:
		_stepper(side, "Price", [-10, -1, 1, 10], _step_price)


func _item() -> Dictionary:
	return _find(_list(_shop(), "stock"), "id", _d["item"])


func _groups() -> Array:
	var out: Array = []
	for row: Dictionary in _list(_shop(), "stock"):
		if not out.has(row["group"]):
			out.append(row["group"])
	out.sort()
	return out


## {boxes, cost, basket} of the order being made up, at the prices of now and of what the shop still sells.
func _order() -> Dictionary:
	var boxes := 0
	var cost := 0
	var basket := {}
	for id: String in _d["basket"]:
		var row := _find(_list(_shop(), "stock"), "id", id)
		if row.is_empty():
			continue
		var n := int(_d["basket"][id])
		basket[id] = n
		boxes += n
		cost += n * int(row["cost"]) * int(row["box"])
	return {"boxes": boxes, "cost": cost, "basket": basket}


func _can_order() -> bool:
	return _may("stock") and _can_act() and (_shop().get("order", {}) as Dictionary).is_empty()


func _show_goods() -> void:
	var stock := _list(_shop(), "stock")
	var groups := _groups()
	if not groups.has(_d["group"]):
		_d["group"] = String(groups[0]) if not groups.is_empty() else ""
	var kinds: Array = []
	for group: String in groups:
		var out := 0
		for row: Dictionary in stock:
			if String(row["group"]) == group and int(row["units"]) <= 0:
				out += 1
		kinds.append([group, str(out) if out > 0 else ""])
	_rows["Kinds"] = groups
	_tables["Kinds"].set_rows(kinds)
	_tables["Kinds"].select(groups.find(_d["group"]))
	_tables["Kinds"].visible = groups.size() > 1
	var goods: Array = stock.filter(func(r: Dictionary) -> bool: return String(r["group"]) == String(_d["group"]))
	if _find(goods, "id", _d["item"]).is_empty():
		_d["item"] = String(goods[0]["id"]) if not goods.is_empty() else ""
	var rows: Array = []
	var at := -1
	for i: int in goods.size():
		var row: Dictionary = goods[i]
		if String(row["id"]) == String(_d["item"]):
			at = i
		if page == "stock":
			var units := int(row["units"])
			var boxes := int((_d["basket"] as Dictionary).get(row["id"], 0))
			rows.append([String(row["name"]), str(units) if units > 0 else "Out", str(boxes) if boxes > 0 else ""])
		else:
			rows.append([String(row["name"]), _money(int(row["normal"])), _money(int(row["price"]))])
	_rows["Goods"] = goods
	_tables["Goods"].set_rows(rows)
	_tables["Goods"].select(at)
	_show_item()


func _show_item() -> void:
	var row := _item()
	_boxes["Side"].visible = not row.is_empty()
	var hint := ""
	if page == "stock":
		var some: bool = int(_order()["boxes"]) > 0
		hint = _van_text()
		var room: Variant = _shop().get("room")
		if hint == "" and room is Array and (room as Array).size() == 2:
			hint = "Stock room: %d of %d boxes" % [int(room[0]), int(room[1])]
		if hint == "" and _can_order() and not some:
			hint = "Pick goods, then boxes"
		if _toggles.has("Clear"):
			_toggles["Clear"].visible = some and _can_order()
	_write("Hint", hint)
	if row.is_empty():
		return
	_write("Name", String(row["name"]))
	if page == "stock":
		_show_boxes(row)
	else:
		_show_price(row)


func _van_text() -> String:
	var van: Dictionary = _shop().get("order", {})
	if van.is_empty():
		return ""
	if bool(van.get("arrived", false)):
		return "Van: %d boxes out back" % int(van.get("left", 0))
	return "Van: on its way"


func _show_boxes(row: Dictionary) -> void:
	var about := "%d left" % int(row["units"])
	var sells: bool = _may("stock") and int(row["cost"]) > 0
	if sells:
		about += "\n%d in a box\n%s a box" % [int(row["box"]), _money(int(row["cost"]) * int(row["box"]))]
	_write("About", about)
	var order := _order()
	var on: bool = sells and _can_order()
	_boxes["StepsBoxes"].visible = on
	_write("StepTitle", "Boxes to order" if on else "")
	var total := ""
	if _can_order() and int(order["boxes"]) > 0:
		total = "The order: %d of %d boxes, %s from the till" % [int(order["boxes"]), VAN_BOXES, _money(int(order["cost"]))]
	_write("Total", total)
	if on:
		var now := int((_d["basket"] as Dictionary).get(row["id"], 0))
		_paint_steps("Boxes", now, 0, now + maxi(VAN_BOXES - int(order["boxes"]), 0), str(now))


func _empty_order() -> void:
	_d["basket"] = {}   # a new one each time: the steps write into it
	_show()


func _step_boxes(by: int) -> void:
	var basket: Dictionary = _d["basket"]
	var now := int(basket.get(_d["item"], 0))
	var to := clampi(now + by, 0, now + maxi(VAN_BOXES - int(_order()["boxes"]), 0))
	if to <= 0:
		basket.erase(_d["item"])
	else:
		basket[_d["item"]] = to
	_show()


## The price being set for a thing: the one it has until a step is pressed.
func _want_price(row: Dictionary) -> int:
	return clampi(int((_d["prices"] as Dictionary).get(row["id"], row["price"])), int(row["low"]), int(row["high"]))


func _show_price(row: Dictionary) -> void:
	var about := "Normally %s\nFrom %s to %s" % [_money(int(row["normal"])), _money(int(row["low"])), _money(int(row["high"]))]
	if _may("stock") and int(row["cost"]) > 0:
		about += "\nCosts you %s" % _money(int(row["cost"]))
	_write("About", about)
	var on: bool = _may("prices") and _can_act() and int(row["high"]) > int(row["low"])
	_boxes["StepsPrice"].visible = on
	_write("StepTitle", "Your price" if on else "")
	if on:
		var big := maxi(floori(float(int(row["normal"])) / 10.0), 1)
		var want := _want_price(row)
		var bys: Array = [-big, -1, 1, big] if big > 1 else [0, -1, 1, 0]
		_paint_steps("Price", want, int(row["low"]), int(row["high"]), _money(want), bys)


func _step_price(by: int) -> void:
	var row := _item()
	if not row.is_empty():
		_d["prices"][row["id"]] = clampi(_want_price(row) + by, int(row["low"]), int(row["high"]))
		_show()


func _deeds_goods() -> void:
	if _can_act() and (_may("stock") or _may("prices")):
		var on := bool(_shop()["open"])
		_deeds["Open"] = deed("Close the shop" if on else "Open the shop", "", "business", "open", {"on": not on})
	if page == "stock":
		var order := _order()
		if _can_order() and int(order["cost"]) > 0:
			_deeds["Order"] = deed("Order the van", "Pay %s?" % _money(int(order["cost"])), "business", "order",
				{"basket": order["basket"], "cost": int(order["cost"])})
		return
	var row := _item()
	if not row.is_empty() and _may("prices") and _can_act() and _want_price(row) != int(row["price"]):
		_deeds["SetPrice"] = deed("Sell it for %s" % _money(_want_price(row)), "", "business", "price",
			{"item": String(row["id"]), "price": _want_price(row)})


# ------------------------------------------------------------------ Takings

func _build_takings() -> void:
	var top := _line(self, 12)
	_label(top, "Today", 1)
	_label(top, "Week", 1)
	var graph := PanelContainer.new()
	graph.name = "Graph"
	graph.add_theme_stylebox_override(&"panel", _os.bevel(Color.BLACK, true))
	add_child(graph)
	var charts: GDScript = load(_dir.get_base_dir().path_join("views/phone_chart.gd"))
	_plot = charts.Plot.new()   # the line all our graphs have
	_plot.name = "Plot"
	_plot.custom_minimum_size = Vector2(120, 150)
	_plot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plot.clip_contents = true
	_plot.dim = _os.look["bar_text"]
	_plot.font = _os.font("main")
	graph.add_child(_plot)
	var under := _line(self, 12)
	_label(under, "From", 1)
	var best := _label(under, "Best", 1)
	best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sum := _label(under, "Sum", 1)
	sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var line := _line(self, 12)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table(line, "Sales", "sales", false, "No sales yet. Smile more")
	_table(line, "Moves", "moves", false, "No moves yet")
	var cash := _line(self, 8)
	_boxes["Cash"] = cash
	_stepper(cash, "Amount", CASH_STEPS, func(by: int) -> void:
		_change("cash", clampi(int(_d["cash"]) + by, 0, MOST_CASH)))
	_boxes["StepsAmount"].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(cash, "PutIn", 110)
	_button(cash, "TakeOut", 110)


## The line of these numbers, from nothing at the bottom to the highest at the top. Pure.
static func graph_line(values: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	if values.size() < 2:
		return out
	var most := 1
	for v: int in values:
		most = maxi(most, v)
	for i: int in values.size():
		out.append(Vector2(float(i) / float(values.size() - 1), float(int(values[i])) / float(most)))
	return out


func _show_takings() -> void:
	var shop := _shop()
	var days: Array = _list(_ledger(), "days").slice(-int(_d["span"]))
	var with_cash: bool = not days.is_empty() and (days.back() as Dictionary).has("cash")
	var figure := String(_d["figure"])
	if CASH_FIGURES.has(figure) and not with_cash:
		figure = "money"
	for id: String in CASH_FIGURES:
		if _toggles.has("Figure_" + id):
			(_toggles["Figure_" + id] as Button).visible = with_cash
	var values: Array = []
	var best := 0
	var sum := 0
	for day: Dictionary in days:
		var v := int(day.get(figure, 0))
		values.append(v)
		best = maxi(best, v)
		sum += v
	for id: String in FIGURES:
		_mark("Figure_" + id, id == figure)
	_write("Today", "Sales today: %s%s" % [_money(int(shop.get("today", 0))), "" if not _ledger().has("live") else (" (till: live)" if bool(_ledger()["live"]) else " (till: not online)")])
	_write("Week", "Last 7 days: %s" % _money(int(shop.get("week", 0))))
	_plot.set_line(graph_line(values), _os.look["accent"], "No history yet" if values.size() < 2 else "")
	var back := values.size() - 1
	_write("From", " " if back < 1 else "%d day%s ago" % [back, "" if back == 1 else "s"])
	_write("Best", " " if back < 1 else "Best day: %s" % _figure_text(best))
	_write("Sum", " " if back < 1 or figure == "top" else "Together: %s" % _figure_text(sum))
	var sales: Array = []
	for sale: Array in _list(shop, "sales"):
		sales.append([String(sale[3]) if int(sale[2]) <= 1 else "%d items" % int(sale[2]), _money(int(sale[1]))])
	_tables["Sales"].set_rows(sales)
	var moves: Array = []
	for move: Array in _list(shop, "moves"):
		var who := String(move[3]) if move.size() > 3 else ""
		moves.append([String(move[2]).capitalize() + (", " + who if who != "" else ""), _money(int(move[1]))])
	_tables["Moves"].set_rows(moves)
	_boxes["Cash"].visible = _may("till") and _inside()
	_paint_steps("Amount", int(_d["cash"]), 0, MOST_CASH, _money(int(_d["cash"])))
	_write("Hint", "")


func _figure_text(value: int) -> String:
	return _money(value) if String(_d["figure"]) in ["money", "cash", "top"] else String(_press.commas(value))


func _deeds_takings() -> void:
	var cash := int(_d["cash"])
	if cash <= 0 or not _may("till") or not _inside():
		return
	_deeds["PutIn"] = deed("Put in", "", "business", "deposit", {"amount": cash})
	if cash <= int(_shop().get("till", 0)):
		_deeds["TakeOut"] = deed("Take out", "", "business", "withdraw", {"amount": cash})


# ------------------------------------------------------------------ Staff and Wages

func _build_staff() -> void:
	var line := _line(self, 12)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := _column(line, "Left")
	_table(left, "People", "staff", true, "Nobody works here. You do", 1.6)
	_table(left, "Near", "near", true, "Nobody near")
	_tables["People"].picked.connect(func(index: int) -> void:
		_d["wage"] = 0
		_change("person", int(_rows["People"][index]["n"])))
	_tables["Near"].picked.connect(func(index: int) -> void: _change("near", int(_rows["Near"][index]["peer"])))
	var side := _side(line, STAFF_SIDE)
	_label(side, "Name", 1)
	_label(side, "About", 1)
	for pair: Array in [["stock", "prices"], ["till", "hire"]]:
		var two := _line(side)
		for right: String in pair:
			_button(two, "Right_" + right, 0, true)
	_label(side, "StepTitle", 1)
	_label(side, "Wage", 1)
	var change := func(by: int) -> void: _change("wage", clampi(int(_d["wage"]) + by, 0, int(_shop().get("till", 0))))
	_stepper(side, "WageLess", [-1000, -100, -10], change)
	_stepper(side, "WageMore", [1000, 100, 10], change)
	_button(side, "Pay")
	_button(side, "Fire")


func _person() -> Dictionary:
	return _find(_list(_shop(), "staff"), "n", _d["person"])


func _show_staff() -> void:
	var staff := _list(_shop(), "staff")
	var rows: Array = []
	var at := -1
	for i: int in staff.size():
		var one: Dictionary = staff[i]
		var rights := PackedStringArray()
		for right: String in one["rights"]:
			rights.append(String(RIGHT_NAMES.get(right, right)))
		rows.append([String(one["name"]) + (" (you)" if bool(one["me"]) else ""), ", ".join(rights)])
		if int(one["n"]) == int(_d["person"]):
			at = i
	_rows["People"] = staff
	_tables["People"].set_rows(rows)
	_tables["People"].select(at)
	var near := _list(_shop(), "near")
	var names: Array = []
	var beside := -1
	for i: int in near.size():
		names.append([String(near[i]["name"])])
		if int(near[i]["peer"]) == int(_d["near"]):
			beside = i
	_rows["Near"] = near
	_tables["Near"].visible = _may("hire") and _inside()
	_tables["Near"].set_rows(names)
	_tables["Near"].select(beside)
	_write("Hint", "Pick somebody" if at < 0 and not staff.is_empty() else "")
	var row := _person()
	_boxes["Side"].visible = not row.is_empty()
	if row.is_empty():
		return
	_write("Name", String(row["name"]))
	_write("About", "They may use" if bool(row["can"]) and _can_act() else "")
	var pays := _pays(row)
	_write("StepTitle", "Wage from the till" if pays else "")
	_write("Wage", _money(int(_d["wage"])) if pays else "")
	for steps: String in ["WageLess", "WageMore"]:
		_boxes["Steps" + steps].visible = pays
		_paint_steps(steps, int(_d["wage"]), 0, int(_shop().get("till", 0)), "")


func _pays(row: Dictionary) -> bool:
	return _may("till") and _can_act() and not bool(row["me"])


func _deeds_staff() -> void:
	if not _can_act():
		return
	var other := _find(_list(_shop(), "near"), "peer", _d["near"])
	if _may("hire") and not other.is_empty():
		_deeds["Hire"] = deed("Offer a job", "", "business", "hire", {"peer": int(other["peer"])})
	var row := _person()
	if row.is_empty():
		return
	var who := int(row["n"])
	if bool(row["can"]):
		for right: String in RIGHTS:
			if _may(right) and (right != "hire" or bool(_shop().get("mine", false))):
				var on: bool = (row["rights"] as Array).has(right)
				_deeds["Right_" + right] = deed(String(RIGHT_NAMES[right]), "", "business", "rights",
					{"who": who, "right": right, "on": not on})
				_os.tick(_buttons["Right_" + right], on)
		_deeds["Fire"] = deed("Let them go", "Really let them go?", "business", "fire", {"who": who})
	var wage := int(_d["wage"])
	if _pays(row) and wage > 0 and wage <= int(_shop().get("till", 0)):
		_deeds["Pay"] = deed("Pay them", "Pay %s?" % _money(wage), "business", "wage", {"who": who, "amount": wage})


# ------------------------------------------------------------------ Contracts

func _build_deals() -> void:
	var all := _column(self, "List")
	_table(all, "Deals", "deals", true, "No contracts. No small print")
	_tables["Deals"].picked.connect(func(index: int) -> void: _change("deal", String(_rows["Deals"][index])))
	var detail := _label(all, "Detail", 4)
	detail.custom_minimum_size = Vector2(0, 88)
	var acts := _line(all)
	for i: int in 2:
		_button(acts, "Act%d" % i, 240)
	_build_new()


func _turn_page() -> void:
	_d["making"] = not bool(_d["making"])
	if bool(_d["making"]) and (_d["new"] as Dictionary).is_empty():
		_d["new"] = {"by": "ask" if _may("till") else "offer", "to": "", "group": "", "kind": "", "item": "", "what": "",
			"boxes": 1, "price": 0, "hours": 24}
	_show()


## May this person start one, and is there anybody to start it with?
func _can_start() -> bool:
	return (_may("till") or _may("prices")) and not _list(_deals(), "others").is_empty()


func _city() -> Dictionary:
	return _deals().get("city", {}) if _may("prices") and _deals().get("city") is Dictionary else {}


func _show_deals() -> void:
	if not _can_start():
		_d["making"] = false
	var making := bool(_d["making"])
	_boxes["List"].visible = not making
	_boxes["Making"].visible = making
	if _toggles.has("New"):
		_toggles["New"].visible = _can_start()
		_toggles["New"].text = "Back to the list" if making else "New contract"
	var alone: bool = (_may("till") or _may("prices")) and not _can_start()
	_write("Hint", "No other business to deal with yet" if alone else "")
	if making:
		_show_new()
		return
	var ids: Array = []
	var rows: Array = []
	var city := _city()
	if not city.is_empty():
		ids.append(CITY_ROW)
		rows.append([String(city["title"]), "The city", "Wanted", _money(int(city["price"]))])
	for c: Dictionary in _list(_deals(), "rows"):
		ids.append(String(c["id"]))
		rows.append([String(c["title"]), String(c["with"]), String(STATES.get(String(c["state"]), c["state"])),
			_money(int(c["price"]))])
	if not ids.has(_d["deal"]):
		_d["deal"] = ""
	_rows["Deals"] = ids
	_tables["Deals"].set_rows(rows)
	_tables["Deals"].select(ids.find(_d["deal"]))
	(_texts["Detail"] as Label).text = _deal_text()


func _deal() -> Dictionary:
	return _find(_list(_deals(), "rows"), "id", _d["deal"])


func _deal_text() -> String:
	if String(_d["deal"]) == CITY_ROW:
		var city := _city()
		return "%s for %s.\nBring it to %s within %d h. From your own stock, one a day." % [city["title"],
			_money(int(city["price"])), city["at"], int(city["hours"])]
	var c := _deal()
	if bool(_shop().get("police", false)):
		return "" if c.is_empty() else read_text(c, String(_shop().get("name", "")))
	return "" if c.is_empty() else deal_text(c, _inside())


## A contract as somebody reads it who is on neither side. Pure.
static func read_text(c: Dictionary, shop: String) -> String:
	var ours := String(c["side"]) == "seller"
	var text := "%s. %s delivers, %s pays." % [c["title"], shop if ours else String(c["with"]), String(c["with"]) if ours else shop]
	return text + ("\nDelivered %d of %d, to %s." % [int(c["delivered"]), int(c["units"]), c["at"]] if String(c["kind"]) == "goods" else "")


## What there is to say about a contract, in the phone's words. Pure.
static func deal_text(c: Dictionary, inside: bool) -> String:
	var seller := String(c["side"]) == "seller"
	var goods := String(c["kind"]) == "goods"
	var state := String(c["state"])
	var lines := PackedStringArray()
	lines.append("%s. %s" % [c["title"], "You deliver, they pay." if seller else "They deliver, you pay."])
	var facts := PackedStringArray()
	if goods:
		facts.append("Goes to %s." % c["at"])
	if bool(c["live"]):
		facts.append("Time left %s." % time_text(int(c["minutes"])))
	if goods and state == "running":
		facts.append("Delivered %d of %d." % [int(c["delivered"]), int(c["units"])])
	if not facts.is_empty():
		lines.append(" ".join(facts))
	match state:
		"open":
			if bool(c["may"]) and not bool(c["mine"]):
				if not seller:
					lines.append("The money leaves the till when you say yes.")
				elif goods:
					lines.append("The goods are set aside when you say yes.")
				else:
					lines.append("They are paid when it is done.")
		"running":
			if seller and goods and bool(c["stock"]):
				lines.append("Throw each box at a shelf over there." if inside else "Get the boxes at your shop.")
		"done":
			if seller:
				lines.append("They pay, or it pays itself.")
			elif not bool(c["may"]):
				lines.append("Somebody with the till pays.")
		"dispute":
			lines.append("You said half each." if bool(c["half"]) else "No answer in time: half each.")
	return "\n".join(lines)


## What this person may do with a contract now, exactly what the phone offers: two things at most. Pure: [deed].
static func deal_deeds(c: Dictionary, inside: bool, price: String) -> Array:
	var out: Array = []
	var channel := "business_contract"
	var id := String(c["id"])
	var seller := String(c["side"]) == "seller"
	var may := bool(c["may"])
	match String(c["state"]):
		"open":
			if may and bool(c["mine"]):
				out.append(deed("Take it back", "Really take it back?", channel, "cancel", {"id": id}))
			elif may:
				out.append(deed("Agree", "Really agree?", channel, "answer", {"id": id, "yes": true}))
				out.append(deed("Refuse", "", channel, "answer", {"id": id, "yes": false}))
		"running":
			if seller and bool(c["stock"]):
				if String(c["kind"]) != "goods":
					out.append(deed("The work is done", "Really done?", channel, "done", {"id": id}))
				elif inside and int(c["units"]) - int(c["delivered"]) - int(c["out"]) > 0:
					out.append(deed("Take out a box", "", channel, "load", {"id": id}))
		"done":
			if may and not seller:
				out.append(deed("Pay", "Pay %s?" % price, channel, "pay", {"id": id}))
				out.append(deed("Not done right", "Really dispute it?", channel, "dispute", {"id": id}))
		"dispute":
			if may:
				if seller:
					out.append(deed("Give it back", "Give it all back?", channel, "settle", {"id": id, "how": "back"}))
				else:
					out.append(deed("Pay it all", "Pay %s?" % price, channel, "settle", {"id": id, "how": "pay"}))
				if not bool(c["half"]):
					out.append(deed("They want half each" if bool(c["asked"]) else "Half each", "Really half each?", channel,
						"settle", {"id": id, "how": "half"}))
	return out


func _deeds_deals() -> void:
	if bool(_d["making"]):
		_deed_send()
		return
	var todo: Array = []
	if String(_d["deal"]) == CITY_ROW:
		if not _city().is_empty():
			todo.append(deed("Take it", "Set the goods aside?", "business_contract", "city"))
	elif not _deal().is_empty():
		todo = deal_deeds(_deal(), _inside(), _money(int(_deal()["price"])))
	for i: int in todo.size():
		_deeds["Act%d" % i] = todo[i]


# ------------------------------------------------------------------ a new contract

func _build_new() -> void:
	var all := _column(self, "Making")
	var ways := _line(all)
	_toggle(ways, "By_ask", "We need", _set_up.bind("by", "ask"), 150)
	_toggle(ways, "By_offer", "We offer", _set_up.bind("by", "offer"), 150)
	var terms := _label(ways, "Terms", 1)
	terms.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var line := _line(all, 12)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_table(line, "With", "with", true, "")
	_table(line, "What", "what", true, "Pick a business", 0.8)
	_table(line, "Which", "which", true, "Pick what it is about", 1.2)
	_tables["With"].picked.connect(func(index: int) -> void: _pick_other(String(_rows["With"][index]["id"])))
	_tables["What"].picked.connect(func(index: int) -> void: _pick_kind(String(_rows["What"][index])))
	_tables["Which"].picked.connect(_pick_which)
	var time := _line(all)
	_boxes["Time"] = time
	_stepper(time, "NewBoxes", [-1, 1], _step_new_boxes)
	_boxes["StepsNewBoxes"].custom_minimum_size = Vector2(250, 0)
	for hours: int in _list(_deals_at_start(), "hours"):
		_toggle(time, "Hours%d" % hours, "%d h" % hours, _set_up.bind("hours", hours), 80)
	_stepper(all, "NewPrice", CASH_STEPS, func(by: int) -> void:
		_set_up("price", clampi(int(_d["new"]["price"]) + by, 1, _most_price())))


## The page is built before its numbers are handed to it: what the desktop has.
func _deals_at_start() -> Dictionary:
	var ledger: Variant = _os.state.get("ledger")
	var deals: Variant = (ledger as Dictionary).get("deals") if ledger is Dictionary else null
	return deals if deals is Dictionary else {}


func _set_up(key: String, value: Variant) -> void:
	_d["new"][key] = value
	_show()


func _pick_other(id: String) -> void:
	(_d["new"] as Dictionary).merge({"to": id, "group": "", "kind": "", "item": "", "what": ""}, true)
	_show()


func _pick_kind(group: String) -> void:
	(_d["new"] as Dictionary).merge({"group": group, "kind": "", "item": "", "what": ""}, true)
	_show()


func _pick_which(index: int) -> void:
	var row: Dictionary = _rows["Which"][index]
	if row.has("work"):
		(_d["new"] as Dictionary).merge({"kind": "work", "what": String(row["work"]), "item": "", "price": 100}, true)
	else:   # what the stock would cost: a start, and the price can still be changed
		(_d["new"] as Dictionary).merge({"kind": "goods", "what": "", "item": String(row["id"]), "boxes": 1,
			"price": maxi(int(row["cost"]) * int(row["box"]), 1)}, true)
	_show()


## The goods this shop and the other one both sell.
func _both() -> Array:
	var theirs := _list(_find(_list(_deals(), "others"), "id", _d["new"]["to"]), "goods")
	return _list(_shop(), "stock").filter(func(row: Dictionary) -> bool: return theirs.has(row["id"]))


func _new_item() -> Dictionary:
	return _find(_list(_shop(), "stock"), "id", _d["new"]["item"])


func _step_new_boxes(by: int) -> void:
	var made: Dictionary = _d["new"]
	var row := _new_item()
	made["boxes"] = clampi(int(made["boxes"]) + by, 1, maxi(int(_deals().get("max_boxes", 1)), 1))
	made["price"] = maxi(int(row.get("cost", 1)) * int(row.get("box", 1)) * int(made["boxes"]), 1)
	_show()


func _most_price() -> int:
	var made: Dictionary = _d["new"]
	if String(made["kind"]) == "work":
		return maxi(int(_deals().get("work_most", 1)), 1)
	var row := _new_item()
	var normal := int(row.get("normal", 1)) * int(row.get("box", 1)) * int(made["boxes"])
	return maxi(floori(float(normal) * float(_deals().get("goods_most", 1.0))), 1)


func _show_new() -> void:
	var made: Dictionary = _d["new"]
	if String(made["by"]) == "ask" and not _may("till"):
		made["by"] = "offer"
	elif String(made["by"]) == "offer" and not _may("prices"):
		made["by"] = "ask"
	for way: Array in [["ask", "till"], ["offer", "prices"]]:
		_toggles["By_" + String(way[0])].visible = _may(String(way[1]))
		_mark("By_" + String(way[0]), String(made["by"]) == String(way[0]))
	var others := _list(_deals(), "others")
	var names: Array = []
	var at := -1
	for i: int in others.size():
		names.append([String(others[i]["name"])])
		if String(others[i]["id"]) == String(made["to"]):
			at = i
	if at < 0:
		made["to"] = ""
	_rows["With"] = others
	_tables["With"].set_rows(names)
	_tables["With"].select(at)
	_show_which(at >= 0)
	_show_terms()


func _show_which(picked: bool) -> void:
	var made: Dictionary = _d["new"]
	var group := String(made["group"])
	var kinds: Array = []
	var which: Array = []
	if picked:
		kinds.append(WORK_KIND)
		for row: Dictionary in _both():
			if not kinds.has(String(row["group"])):
				kinds.append(String(row["group"]))
		if group == WORK_KIND:
			for what: String in _list(_deals(), "works"):
				which.append({"id": what, "work": what})
		else:
			which = _both().filter(func(row: Dictionary) -> bool: return String(row["group"]) == group)
	var kind_rows: Array = []
	for kind: String in kinds:
		kind_rows.append([kind])
	_rows["What"] = kinds
	_tables["What"].set_rows(kind_rows)
	_tables["What"].select(kinds.find(group))
	var want := String(made["what"]) if String(made["kind"]) == "work" else String(made["item"])
	var rows: Array = []
	var at := -1
	for i: int in which.size():
		var row: Dictionary = which[i]
		rows.append([String(row["work"]), ""] if row.has("work") else [String(row["name"]), str(int(row["units"]))])
		if want != "" and String(row["id"]) == want:
			at = i
	if at < 0:
		made["kind"] = ""   # nothing picked, or what it was about is sold no more
	_rows["Which"] = which
	_tables["Which"].set_rows(rows)
	_tables["Which"].select(at)


func _show_terms() -> void:
	var made: Dictionary = _d["new"]
	var ready := String(made["kind"]) != ""
	var goods := String(made["kind"]) == "goods"
	_boxes["Time"].visible = ready
	_boxes["StepsNewPrice"].visible = ready
	_boxes["StepsNewBoxes"].visible = goods
	if not ready:
		_write("Terms", "Pick with whom, and what it is about")
		return
	for hours: int in _list(_deals(), "hours"):
		_mark("Hours%d" % hours, int(made["hours"]) == hours)
	made["price"] = clampi(int(made["price"]), 1, _most_price())
	var boxes := int(made["boxes"])
	_paint_steps("NewBoxes", boxes, 1, maxi(int(_deals().get("max_boxes", 1)), 1), "%d box%s" % [boxes, "" if boxes == 1 else "es"])
	_paint_steps("NewPrice", int(made["price"]), 1, _most_price(), _money(int(made["price"])))
	if String(made["by"]) == "ask":
		_write("Terms", "The money leaves the till now and waits.")
	else:
		_write("Terms", "The goods are set aside now." if goods else "They are paid when it is done.")


func _deed_send() -> void:
	var made: Dictionary = _d["new"]
	if made.is_empty() or String(made["kind"]) == "" or String(made["to"]) == "":
		return
	var more := {}
	for key: String in ["to", "kind", "item", "what", "boxes", "price", "hours"]:
		more[key] = made[key]
	_deeds["Send"] = deed("Send", "Really send it?", "business_contract", String(made["by"]), more)
