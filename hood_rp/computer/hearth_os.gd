extends VBoxContainer
## J56: the programs of Hearth 98, the home computer (views/computer_os.gd PROGRAMS): Lease (time left, rent, doors, who
## has access, renew), Storage (what is in the home's boxes), Production (what its printers and miners make, only to look
## at) and Bills (the same bills as the Economy app, paid the same way). It shows what hood_rp_server
## modules/home_computer.gd sent. MIT License, Copyright (c) 2026 Rekington. See docs/home_computer.md.
##
## Paying and renewing need two presses, as on the phone, and go out as the phone's own messages (computer_os.gd pay()).

const NO_MACHINES := "No machines. Only you work here"
const CONFIRM_SECONDS := 4.0   # "Pay $80?" waits this long for the second press
const AFTER_PAY := 1.0         # the module that took the money has answered by then: fresh numbers
const COLUMNS := {
	"lease": [{"title": "Lease", "wide": 1.0, "fixed": true}, {"title": "", "wide": 2.4}],
	"boxes": [{"title": "Storage", "wide": 1.5}, {"title": "Inside", "wide": 1.0, "right": true}],
	"things": [{"title": "Thing", "wide": 1.8}, {"title": "Count", "wide": 0.8, "right": true}],
	"production": [{"title": "Machine", "wide": 1.5}, {"title": "Running", "wide": 0.9},
		{"title": "In trays", "wide": 1.3, "right": true}, {"title": "An hour", "wide": 1.3, "right": true}],
	"bills": [{"title": "Bill", "wide": 1.6}, {"title": "About", "wide": 1.8}, {"title": "Owed", "wide": 0.7, "right": true}],
}

var page := ""
var _os
var _dir := ""
var _press: GDScript          # press_room.gd: its number texts
var _state := {}
var _table
var _hint: Label
var _pay: Button              # Lease: renew. Bills: pay
var _confirm := ""            # what the next press pays for, "" when it only asks
var _confirm_left := 0.0
var _again := 0.0             # until fresh numbers are asked for after a payment
# Storage
var _things
var _box := ""                # the picked box's id
# Bills
var _bills: Array = []
var _bill := ""               # the picked bill's key
var _detail: Label
var _frame: Control
var _graph: Control


func setup(os, page_id: String) -> void:
	_os = os
	page = page_id
	_dir = (get_script() as Script).resource_path.get_base_dir()
	_press = load(_dir.path_join("press_room.gd"))
	add_theme_constant_override(&"separation", 8)
	match page:
		"storage":
			_build_storage()
		"bills":
			_build_bills()
		"production":
			_table = _new_table("Table", "production", false, NO_MACHINES)
			add_child(_table)
		_:
			_table = _new_table("Table", "lease", false, "No lease here")
			add_child(_table)


func fill_toolbar(box: HBoxContainer) -> void:
	if page == "lease" or page == "bills":
		_pay = _os.button("Renew 1 day" if page == "lease" else "Pay", _press_pay, Vector2(180, 38))
		_pay.name = "Pay"
		box.add_child(_pay)
	_hint = _os.label("", 16, _os.TEXT)
	_hint.name = "Hint"
	_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(_hint)
	if page == "bills" and _os.net.feature_on("statistics"):
		box.add_child(_os.tabs([["list", "Bills"], ["graph", "Spending"]], "list", _turn_to))


func refresh(state: Dictionary) -> void:
	_state = state
	match page:
		"storage":
			_refresh_storage()
		"bills":
			_refresh_bills()
		"production":
			_refresh_production()
		_:
			_refresh_lease()


func status_text() -> String:
	match page:
		"storage":
			var all: Variant = _hearth().get("total")
			if all is Dictionary:
				return "Storage places: %d. Slots in use: %d of %d" % [int(all["places"]), int(all["used"]), int(all["slots"])]
			return "Storage places: %d" % _boxes().size()
		"bills":
			var total := int(_bill_state().get("total", 0))
			return "%s to pay" % _money(total) if total > 0 else "Nothing to pay"
		"production":
			var rows: Array = _state.get("rows", [])
			var running := rows.filter(func(row: Dictionary) -> bool: return String(row["status"]) == "run").size()
			return "%d of %d running" % [running, rows.size()] + _press.unread_text(_state)
	return String(_lease().get("name", ""))


func _process(delta: float) -> void:
	if _confirm != "":
		_confirm_left -= delta
		if _confirm_left <= 0.0:
			_confirm = ""
			_paint_pay()
	if _again > 0.0:
		_again -= delta
		if _again <= 0.0:
			_os.ask("ping")
			_paint_pay()


func _hearth() -> Dictionary:
	return _state.get("hearth", {}) if _state.get("hearth") is Dictionary else {}


func _lease() -> Dictionary:
	return _hearth().get("lease", {}) if _hearth().get("lease") is Dictionary else {}


func _money(amount: int) -> String:
	return "$" + String(_press.commas(amount))


func _new_table(node_name: String, cols: String, can_pick: bool, empty: String) -> Variant:
	var table = load(_dir.path_join("table.gd")).new()
	table.name = node_name
	table.setup(_os, COLUMNS[cols], can_pick, empty)
	return table


# ------------------------------------------------------------------ paying (Lease and Bills)

## What the button pays for now: {key, owed, channel, data}, {} when there is nothing to pay.
func _due() -> Dictionary:
	if page == "lease":
		var lease := _lease()
		if not bool(lease.get("can_renew", false)):
			return {}
		return {"key": "renew", "owed": int(lease.get("price", 0)), "channel": "renew",
			"data": {"property_id": String(_hearth().get("pid", "")), "days": 1}}
	var bill := _picked_bill()
	var pay: Dictionary = bill.get("pay", {}) if bill.get("pay") is Dictionary else {}
	if pay.is_empty() or not pay.get("data") is Dictionary or not _channels().has(String(pay.get("channel", ""))):
		return {}
	return {"key": _bill_key(bill), "owed": int(bill.get("owed", 0)), "channel": String(pay["channel"]), "data": pay["data"]}


## The messages a bill may be paid with: the phone's own list (views/bank_app.gd).
func _channels() -> Array:
	var bank: GDScript = load(_dir.get_base_dir().path_join("views/bank_app.gd"))
	return bank.PAY_CHANNELS


## First press: "Pay $80?". The second one, within CONFIRM_SECONDS and for the same amount, pays.
func _press_pay() -> void:
	var due := _due()
	if due.is_empty() or _again > 0.0:
		return
	var key := "%s|%d" % [due["key"], due["owed"]]
	if _confirm != key:
		_confirm = key
		_confirm_left = CONFIRM_SECONDS
	else:
		_confirm = ""
		_again = AFTER_PAY
		_os.pay(String(due["channel"]), due["data"])
	_paint_pay()


func _paint_pay() -> void:
	if _pay == null:
		return
	var due := _due()
	if _confirm != "" and (due.is_empty() or _confirm != "%s|%d" % [due["key"], due["owed"]]):
		_confirm = ""
	_pay.disabled = due.is_empty() or _again > 0.0
	if _confirm != "":
		_pay.text = "Pay %s?" % _money(int(due["owed"]))
	else:
		_pay.text = "Renew 1 day" if page == "lease" else "Pay"


# ------------------------------------------------------------------ Lease

func _refresh_lease() -> void:
	var lease := _lease()
	var rows: Array = []
	if not lease.is_empty():
		rows.append(["Home", String(lease["name"])])
		rows.append(["Time left", String(lease["left_text"])])
		rows.append(["Rent", "%s a day" % _money(int(lease["price"]))])
		rows.append(["Doors", doors_text(bool(lease["locked"]), bool(lease.get("open", false)))])
		if String(lease["holder"]) != "":   # a stranger is not told
			rows.append(["Leased by", String(lease["holder"])])
		var people: Array = lease.get("people", [])
		for i: int in people.size():
			rows.append(["Who has access" if i == 0 else "", String(people[i])])
		if not bool(lease.get("gang", false)):
			rows.append(["Who has access", "Only the leaseholder"])
	_table.set_rows(rows)
	if _hint != null:
		_hint.text = ""
		if not lease.is_empty():
			_hint.text = "%s in cash" % _money(int(lease["price"])) if bool(lease["can_renew"]) else "Paid as far as it goes"
	_paint_pay()


static func doors_text(locked: bool, open: bool) -> String:
	if not locked:
		return "Unlocked, anyone can walk in"
	return "Open, locks when it shuts" if open else "Locked"


# ------------------------------------------------------------------ Storage

func _build_storage() -> void:
	var line := HBoxContainer.new()
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	line.add_theme_constant_override(&"separation", 12)
	add_child(line)
	_table = _new_table("Boxes", "boxes", true, "No storage. Travel light")
	_things = _new_table("Things", "things", false, "")
	line.add_child(_table)
	line.add_child(_things)
	_table.picked.connect(func(index: int) -> void:
		_box = String(_boxes()[index]["id"])
		_fill_things())


func _boxes() -> Array:
	var boxes: Array = _hearth().get("boxes", []) if _hearth().get("boxes") is Array else []
	var all: Variant = _hearth().get("total")   # everything in the home, first in the list
	return [all] + boxes if all is Dictionary and not boxes.is_empty() else boxes


func _refresh_storage() -> void:
	var boxes := _boxes()
	var rows: Array = []
	var at := -1
	for i: int in boxes.size():
		var box: Dictionary = boxes[i]
		var kinds := (box["things"] as Array).size() + int(box["more"])
		var inside := "%d kind%s" % [kinds, "" if kinds == 1 else "s"]
		if kinds == 0:
			inside = "Not opened" if bool(box["fresh"]) else "Empty"
		rows.append([String(box["name"]), inside])
		if String(box["id"]) == _box:
			at = i
	if at < 0 and not boxes.is_empty():
		at = 0
	_box = String(boxes[at]["id"]) if at >= 0 else ""
	_table.set_rows(rows)
	_table.select(at)
	if _hint != null:
		_hint.text = "Pick one to see inside" if not boxes.is_empty() else ""
	_fill_things()


func _fill_things() -> void:
	var rows: Array = []
	var empty := ""
	for box: Dictionary in _boxes():
		if String(box["id"]) != _box:
			continue
		for thing: Dictionary in box["things"]:
			rows.append([String(thing["name"]), _money(int(thing["count"])) if bool(thing["cash"]) else str(int(thing["count"]))])
		if int(box["more"]) > 0:
			rows.append(["and more", str(int(box["more"]))])
		empty = "Nobody opened it yet" if bool(box["fresh"]) else "Nothing in it but air"
	(_things.get_node(^"Empty") as Label).text = empty
	_things.set_rows(rows)


# ------------------------------------------------------------------ Production

## The machines of a home by kind: [{kind, size, coin, count, running, tray, per_hour}]. `per_hour` is only what runs now,
## miners with their boost.
static func summary(rows: Array, boost: float) -> Array:
	var out: Array = []
	var at := {}
	for row: Dictionary in rows:
		var key := "%s|%s|%s" % [row["kind"], row["size"], row["coin"]]
		if not at.has(key):
			at[key] = out.size()
			out.append({"kind": String(row["kind"]), "size": String(row["size"]), "coin": String(row["coin"]), "count": 0,
				"running": 0, "tray": 0.0, "per_hour": 0.0})
		var sum: Dictionary = out[int(at[key])]
		sum["count"] = int(sum["count"]) + 1
		sum["tray"] = float(sum["tray"]) + float(row["tray"])
		if String(row["status"]) == "run":
			sum["running"] = int(sum["running"]) + 1
			var more := 1.0 + boost / 100.0 if String(row["kind"]) == "miner" else 1.0
			sum["per_hour"] = float(sum["per_hour"]) + float(row["per_hour"]) * more
	return out


func _refresh_production() -> void:
	var boost := float(_hearth().get("boost", 0.0))
	var rows: Array = []
	for sum: Dictionary in summary(_state.get("rows", []), boost):
		var tag := ""
		for coin: Dictionary in _state.get("coins", []):
			if String(coin["id"]) == String(sum["coin"]):
				tag = String(coin["tag"])
		var miner: bool = String(sum["kind"]) == "miner"
		var what := "%s %s" % [String(sum["size"]).capitalize(), String(sum["kind"])]
		rows.append([what + (", " + tag if miner else ""), "%d of %d" % [int(sum["running"]), int(sum["count"])],
			_made(float(sum["tray"]), miner, tag), _made(float(sum["per_hour"]), miner, tag)])
	(_table.get_node(^"Empty") as Label).text = _press.empty_text(_state, NO_MACHINES)
	_table.set_rows(rows)
	if _hint != null:
		_hint.text = "Change it on PressRoom or NodeOS"
		if boost > 0.0:
			_hint.text += "    Boost +%d%%" % roundi(boost)


func _made(amount: float, miner: bool, tag: String) -> String:
	return "%s %s" % [_press.coins(amount), tag] if miner else _money(floori(amount))


# ------------------------------------------------------------------ Bills

func _build_bills() -> void:
	_table = _new_table("Table", "bills", true, "Nothing to pay. Frame this moment")
	add_child(_table)
	_table.picked.connect(func(index: int) -> void:
		_bill = _bill_key(_bills[index])
		_show_bill())
	_detail = _os.label("", 16, _os.TEXT)
	_detail.name = "Detail"
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size = Vector2(0, 64)
	_detail.max_lines_visible = 3
	_frame = _os.group("The picked bill")
	_frame.add_child(_detail)
	add_child(_frame)


## Spending: the phone's own graph of it, larger (views/phone_chart.gd asks the server and knows when to).
func _turn_to(tab: String) -> void:
	if tab == "graph" and _graph == null:
		_graph = _os.graph("stat:money_spent", {"title": "Money spent", "unit": "money", "neutral": true, "height": 170})
		add_child(_graph)
	if _graph != null:
		_graph.visible = tab == "graph"
	_table.visible = tab != "graph"
	_frame.visible = tab != "graph"


func _bill_state() -> Dictionary:
	return _hearth().get("bills", {}) if _hearth().get("bills") is Dictionary else {}


static func _bill_key(bill: Dictionary) -> String:
	return "%s:%s" % [String(bill.get("kind", "")), String(bill.get("id", ""))]


func _picked_bill() -> Dictionary:
	for bill: Dictionary in _bills:
		if _bill != "" and _bill_key(bill) == _bill:
			return bill
	return {}


func _refresh_bills() -> void:
	_bills = _bill_state().get("rows", [])
	var rows: Array = []
	var at := -1
	for i: int in _bills.size():
		var bill: Dictionary = _bills[i]
		var owed := int(bill.get("owed", 0))
		rows.append([String(bill.get("title", "")), String(bill.get("sub", "")), _money(owed) if owed > 0 else ""])
		if _bill_key(bill) == _bill:
			at = i
	if at < 0:
		_bill = ""
	_table.set_rows(rows)
	_table.select(at)
	if _hint != null:
		_hint.text = "Pick a bill, then pay it" if not _bills.is_empty() else ""
	_show_bill()


func _show_bill() -> void:
	var bill := _picked_bill()
	_detail.text = ""
	if not bill.is_empty():
		_detail.text = "%s\n%s" % [String(bill.get("title", "")), String(bill.get("sub", ""))]
	_paint_pay()
