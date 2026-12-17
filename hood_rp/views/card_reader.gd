extends Node
## Chip and pin on the client (J22 follow-up). By Rekington. All rights reserved (private test build, see LICENSE). Server: hood_rp_server/modules/card_reader.gd
## (message shapes there). Design: docs/cases.md "Chip and pin". Shows and asks only: the server checks the reach,
## the facing, the PIN and the money.
##
## - Z on a person: CHIP AND PIN (views/interact.gd) opens the reader: an amount (left empty when they owe you a
##   delivery fee: the server fills it in) and HOLD OUT. card_reader {op: "hold", to, amount}.
## - The presenter's window then waits for the PIN (PUT AWAY cancels). The payer's window shows the amount, who is
##   paid and what for, and takes the 4 digit PIN: PAY or DECLINE.
## - Cash in hand (J100, a courier's fee): the payer's window has OFFER CASH; the presenter's then shows ACCEPT CASH and
##   CARD ONLY. A no leaves the PIN. card_reader {op: "offer_cash" | "cash_yes" | "cash_no", id}.
## - The bank clerk's SET CARD PIN opens the PIN window (server view "set_pin"): four digits, SET PIN.
## Engine.get_meta(&"hood_rp_card_reader"): hold_out(peer).
##
## Game pieces used: hood.ui window / open / close / text / title / rule / button; LineEdit (secret for the PIN).

const META := &"hood_rp_card_reader"
const WINDOW := &"hood_rp_card_reader"

var hood
var net: Node
var _box: VBoxContainer
var _view := {}       # what the window shows: {view: "hold", to} | the server's {view: "pay" | "held" | "set_pin"}
var _field: LineEdit


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Card reader", func(b: VBoxContainer, _w: Node) -> void: _box = b,
		{"width": 400, "on_open": func(_w: Node) -> void: _draw(), "on_close": _on_close})
	net.on("card_reader", _on_reader)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_view = {}
			hood.ui.close(WINDOW))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


## INTERACT, CHIP AND PIN on the player `peer`.
func hold_out(peer: int) -> void:
	_show({"view": "hold", "to": peer})


func _on_reader(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	match String(d.get("view", "")):
		"pay", "held", "set_pin":
			_show(d.duplicate())
		"closed":
			if String(_view.get("id", "")) == String(d.get("id", "")):
				_view = {}
				hood.ui.close(WINDOW)


func _show(view: Dictionary) -> void:
	_view = view
	var w = UIManager.find_window(WINDOW)
	if w != null and w.is_open:
		_draw()
	else:
		hood.ui.open(WINDOW)


func _on_close(_w: Node) -> void:
	var v := String(_view.get("view", ""))
	if v == "held":
		net.request("card_reader", {"op": "cancel"})
	elif v == "pay":
		net.request("card_reader", {"op": "decline", "id": String(_view.get("id", ""))})
	_view = {}


func _draw() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	match String(_view.get("view", "")):
		"hold":
			_box.add_child(hood.ui.title("Chip and pin"))
			_say("Type the amount, or leave it empty if they owe you for a delivery. Face them and stay close.")
			_field = _entry("Amount in dollars", 6, false)
			var to: int = int(_view.get("to", 0))
			_box.add_child(hood.ui.button("HOLD OUT", func() -> void:
				var amount: int = int(_field.text) if _field.text.is_valid_int() else 0
				net.request("card_reader", {"op": "hold", "to": to, "amount": amount})))
		"held":
			_box.add_child(hood.ui.title("Chip and pin"))
			_say(hood.t("$%d. Waiting for %s to type their PIN.") % [int(_view.get("amount", 0)),
				String(_view.get("to", "?"))])
			if String(_view.get("reason", "")) != "":
				_say(String(_view["reason"]))
			if String(_view.get("cash", "")) == "asked":
				_say(hood.t("They offer $%d cash in hand. Up to you.") % int(_view.get("amount", 0)))
				var answers := HBoxContainer.new()
				answers.add_child(_op_button("ACCEPT CASH", "cash_yes"))
				answers.add_child(_op_button("CARD ONLY", "cash_no"))
				_box.add_child(answers)
			_box.add_child(hood.ui.button("PUT AWAY", func() -> void: hood.ui.close(WINDOW)))
		"pay":
			_box.add_child(hood.ui.title(hood.t("$%d") % int(_view.get("amount", 0))))
			_say(hood.t("To %s") % String(_view.get("payee", "?")))
			if String(_view.get("reason", "")) != "":
				_say(String(_view["reason"]))
			var card_why := String(_view.get("card_why", ""))
			var id := String(_view.get("id", ""))
			var row := HBoxContainer.new()
			if card_why == "":
				_say("Paid from your bank account. Enter your PIN.")
				_field = _entry("PIN", 4, true)
				row.add_child(hood.ui.button("PAY", func() -> void:
					net.request("card_reader", {"op": "pay", "id": id, "pin": _field.text})
					_field.text = ""))
			else:
				_say(card_why)
			match String(_view.get("cash", "")):
				"may":
					row.add_child(_op_button("OFFER CASH", "offer_cash"))
				"asked":
					_say("Cash offered. Waiting for their answer.")
				"no":
					_say("They don't take cash.")
			row.add_child(hood.ui.button("DECLINE", func() -> void: hood.ui.close(WINDOW)))
			_box.add_child(row)
		"set_pin":
			_box.add_child(hood.ui.title("Set card PIN"))
			_say("Four digits. Keep them to yourself." if not bool(_view.get("has_pin", false))
				else "Four new digits replace your old PIN.")
			_field = _entry("PIN", 4, true)
			_box.add_child(hood.ui.button("SET PIN", func() -> void:
				net.request("card_reader", {"op": "set_pin", "pin": _field.text})
				_view = {}
				hood.ui.close(WINDOW)))


## A button that asks the server {op, id of the reader on screen}.
func _op_button(label: String, op: String) -> Button:
	var id := String(_view.get("id", ""))
	return hood.ui.button(label, func() -> void: net.request("card_reader", {"op": op, "id": id}))


func _say(text: String) -> void:
	var line: Label = hood.ui.text(text, true)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(line)


func _entry(hint: String, digits: int, secret: bool) -> LineEdit:
	var f := LineEdit.new()
	f.placeholder_text = hood.t(hint)
	f.max_length = digits
	f.secret = secret
	f.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_box.add_child(f)
	f.grab_focus.call_deferred()
	return f
