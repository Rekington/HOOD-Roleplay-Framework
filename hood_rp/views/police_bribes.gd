extends Node
## Offering cash to an officer on duty, on the client (F10.5, switch `police_bribes`). MIT, by Rekington. Server:
## hood_rp_server/modules/police_bribes.gd (message shapes there). Docs: docs/police_bribes.md. Shows and asks only: the
## server checks duty, the reach, the cash and every step.
##
## - Z on a person: INTERACT, OFFER CASH opens a small window: the amount and HOLD OUT. police_bribes {op: "offer", to, amount}.
##   The bar of every step is views/territory.gd's (`territory_step`); walking off stops it.
## - The one who offers then sees "Waiting for them." and PUT IT AWAY (op cancel). The officer sees "They hold out $500."
##   with TAKE, REFUSE and REPORT IT ({op, id}); closing the window without a choice is op close.
## - Nothing on this screen, the bar or a toast names it a bribe; nobody else sees any of it.
## Engine.get_meta(&"hood_rp_police_bribes"): offer_to(peer).
##
## Game pieces used: hood.ui window / open / close / text / title / button / toast; UIManager.find_window; LineEdit.

const META := &"hood_rp_police_bribes"
const WINDOW := &"hood_rp_police_bribes"
const FEATURE := "police_bribes"
const WIDTH := 380
const TEXT_WIDTH := 340.0

var hood
var net: Node
var _box: VBoxContainer
var _view := {}       # {view: "offer", to} | the server's {view: "waiting" | "asked", id, amount, to | from}
var _field: LineEdit


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Cash", func(b: VBoxContainer, _w: Node) -> void: _box = b,
		{"width": WIDTH, "on_open": func(_w: Node) -> void: _draw(), "on_close": _on_close})
	net.on("police_bribes", _on_message)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_view = {}
			hood.ui.close(WINDOW))
	_register_menu.call_deferred()   # views/interact.gd sets itself up first, but deferred is safe either way


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _register_menu() -> void:
	var menu = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu == null or not menu.has_method(&"add"):
		return
	menu.add("offer_cash", {"label": "OFFER CASH", "who": "player", "order": 52, "feature": FEATURE, "run": offer_to})


## INTERACT, OFFER CASH on the player `peer`. The server says no when they are no officer on duty.
func offer_to(peer: int) -> void:
	_show({"view": "offer", "to": peer})


func _on_message(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	match String(d.get("view", "")):
		"waiting", "asked":
			_show(d.duplicate())
		"closed":
			if String(_view.get("id", "")) == String(d.get("id", "")) or String(_view.get("view", "")) == "offer":
				_view = {}
				hood.ui.close(WINDOW)
			if String(d.get("text", "")) != "":
				hood.ui.toast(String(d["text"]), 1)


func _show(view: Dictionary) -> void:
	_view = view
	var w = UIManager.find_window(WINDOW)
	if w != null and w.is_open:
		_draw()
	else:
		hood.ui.open(WINDOW)


func _on_close(_w: Node) -> void:
	var id := String(_view.get("id", ""))
	match String(_view.get("view", "")):
		"offer", "waiting":   # "offer": the bar of holding it out may be running
			net.request("police_bribes", {"op": "cancel"})
		"asked":
			net.request("police_bribes", {"op": "close", "id": id})
	_view = {}


func _draw() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var amount := int(_view.get("amount", 0))
	match String(_view.get("view", "")):
		"offer":
			_box.add_child(hood.ui.title("Offer cash"))
			_say("Cash from your pockets. Stay close while you hold it out.")
			_field = _entry("Amount in dollars", 6)
			var to := int(_view.get("to", 0))
			_box.add_child(hood.ui.button("HOLD OUT", func() -> void:
				var want: int = int(_field.text) if _field.text.is_valid_int() else 0
				net.request("police_bribes", {"op": "offer", "to": to, "amount": want})))
		"waiting":
			_box.add_child(hood.ui.title(hood.t("$%d") % amount))
			_say(hood.t("You hold it out to %s. Waiting for them.") % String(_view.get("to", "?")))
			_box.add_child(hood.ui.button("PUT IT AWAY", func() -> void: hood.ui.close(WINDOW)))
		"asked":
			_box.add_child(hood.ui.title(hood.t("$%d") % amount))
			_say(hood.t("%s holds out $%d in cash.") % [String(_view.get("from", "Somebody")), amount])
			var row := HBoxContainer.new()
			row.add_child(_op_button("TAKE", "take"))
			row.add_child(_op_button("REFUSE", "refuse"))
			row.add_child(_op_button("REPORT IT", "report"))
			_box.add_child(row)


## A button that asks the server {op, id of the offer on screen}. The window stays: the bar shows the step.
func _op_button(label: String, op: String) -> Button:
	var id := String(_view.get("id", ""))
	return hood.ui.button(label, func() -> void: net.request("police_bribes", {"op": op, "id": id}))


func _say(text: String) -> void:
	var line: Label = hood.ui.text(text, true)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = TEXT_WIDTH
	_box.add_child(line)


func _entry(hint: String, digits: int) -> LineEdit:
	var f := LineEdit.new()
	f.placeholder_text = hood.t(hint)
	f.max_length = digits
	f.keep_editing_on_text_submit = true
	f.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_box.add_child(f)
	f.grab_focus.call_deferred()
	return f
