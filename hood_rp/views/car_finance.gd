extends Node
## Finance at the car dealer (J53; server hood_rp_server/modules/car_finance.gd, docs/car_finance.md). By Rekington. All rights reserved (private test build, see LICENSE).
## The game's own dealer window gets a FINANCE button between LEAVE and BUY. It shows the terms for the car on show where
## its photo is: price, deposit, payments, how often and the total, with AGREE under them. Nothing is patched and BUY is
## left as it is. Not on one of our servers, or with `car_finance` off: no button.
## Shows and asks only: the server looks for the salesman, works out the terms itself and runs the dealer's own sale. The
## payments after that are in the Economy app (views/bank_app.gd).
##
## Messages: car_finance {op: state | buy {car, deposit, per, total}}; car_finance_state {ok, offers [{id, name, price,
## deposit, owed, per, count, total}], why, every, deals}; car_finance_result {ok, op, text}.
## Game pieces used: UIManager.find_window; CarDealerWindow (&"car_dealer": is_open, picked_id, _buy, _picture);
## StoreBuildPanel.panel_button, text_label, rule; UITheme.slot_box and colours; Juicy; GameState.money, format_money.

const META := &"hood_rp_car_finance"
const WINDOW := &"car_dealer"
const FEATURE := "car_finance"
const LOOK_EVERY := 0.2
const ASK_EVERY := 5.0
const WAIT_SECONDS := 3.0      # AGREE waits this long for the answer

var hood
var net: Node
var _state := {}
var _button: Button            # FINANCE
var _terms: PanelContainer     # over the photo
var _list: VBoxContainer
var _note: Label
var _agree: Button
var _shown: Array = []         # what the terms were last drawn for
var _look_in := 0.0
var _ask_in := 0.0
var _wait := 0.0
var _preview := false          # tester: made-up terms, nothing is sent


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	net.on("car_finance_state", _on_state)
	net.on("car_finance_result", _on_result)
	net.active_changed.connect(func(_active: bool) -> void:
		_state = {})


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _on_state(data: Variant) -> void:
	if _preview or not data is Dictionary:
		return
	_state = data


func _on_result(data: Variant) -> void:
	if _preview or not data is Dictionary or str((data as Dictionary).get("op", "")) != "buy":
		return
	_wait = 0.0
	if bool((data as Dictionary).get("ok", false)):
		_show_terms(false)
	elif is_instance_valid(_agree):
		Juicy.shake(_agree, 8.0, 0.3)


func _on() -> bool:
	return _preview or (net != null and net.active and net.feature_on(FEATURE))


func _process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	_ask_in -= delta
	_look_in -= delta
	if _look_in > 0.0:
		return
	_look_in = LOOK_EVERY
	_look()


## Once the dealer's window is up: our button, and the terms of the car on show.
func _look() -> void:
	var w: Variant = UIManager.find_window(WINDOW)
	var open: bool = w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))
	if not open or not _on():
		_ask_in = 0.0
		_show_terms(false)
		if is_instance_valid(_button):
			_button.visible = false
		return
	if not is_instance_valid(_button) and not _add_to(w):
		return
	if _ask_in <= 0.0 and not _preview:
		_ask_in = ASK_EVERY
		net.request("car_finance", {"op": "state"})
	var offer := _offer(String((w as Object).call(&"picked_id")))
	_button.visible = not offer.is_empty()
	if offer.is_empty():
		_show_terms(false)
	elif _terms.visible:
		_draw_terms(offer)


## The server's terms for this car, {} when it has none.
func _offer(car_id: String) -> Dictionary:
	if not bool(_state.get("ok", false)) or not _state.get("offers") is Array:
		return {}
	for offer: Variant in _state["offers"]:
		if offer is Dictionary and str((offer as Dictionary).get("id", "")) == car_id:
			return offer
	return {}


## Puts the button and the terms in the game's window. False when the window isn't the one we know.
func _add_to(w: Object) -> bool:
	var buy: Variant = w.get(&"_buy")
	var picture: Variant = w.get(&"_picture")
	if not buy is Button or not picture is Control or not w.has_method(&"picked_id"):
		return false
	var row: Node = (buy as Button).get_parent()
	var frame: Node = (picture as Control).get_parent()
	if row == null or not frame is Container:
		return false
	_button = StoreBuildPanel.panel_button(hood.t("FINANCE"), false)
	_button.name = "RpFinance"
	_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button.pressed.connect(_on_button)
	Juicy.attach(_button)
	row.add_child(_button)
	row.move_child(_button, (buy as Button).get_index())
	_terms = PanelContainer.new()
	_terms.name = "RpFinanceTerms"
	_terms.visible = false
	var fill: Color = UITheme.PANEL
	fill.a = 1.0
	var box: StyleBox = UITheme.slot_box(fill, UITheme.BORDER, UITheme.BRACKET, 9.0)
	box.set_content_margin_all(14)
	_terms.add_theme_stylebox_override("panel", box)
	frame.add_child(_terms)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_terms.add_child(col)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	col.add_child(_list)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(gap)
	_note = StoreBuildPanel.text_label("", UITheme.FONT_SM, UITheme.TEXT_DIM, false, true)
	_note.name = "Note"
	col.add_child(_note)
	_agree = StoreBuildPanel.panel_button("", true)
	_agree.name = "Agree"
	_agree.custom_minimum_size.y = 36
	_agree.pressed.connect(_on_agree)
	Juicy.attach(_agree)
	col.add_child(_agree)
	return true


func _on_button() -> void:
	_show_terms(not _terms.visible)
	Sfx.play_ui(&"ui_click", -14.0)


func _show_terms(on: bool) -> void:
	if not is_instance_valid(_terms) or not is_instance_valid(_button) or _terms.visible == on:
		return
	_terms.visible = on
	_button.text = hood.t("HIDE TERMS") if on else hood.t("FINANCE")
	_shown = []
	if on:
		_look()


func _draw_terms(offer: Dictionary) -> void:
	var deposit := int(offer.get("deposit", 0))
	var why := str(_state.get("why", ""))
	if why == "" and not _preview and int(GameState.money) < deposit:
		why = "You need %s in cash." % _money(deposit)
	var key: Array = [offer, why, _wait > 0.0, _state.get("every")]
	if key == _shown:
		return
	_shown = key.duplicate(true)
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_line("Price", _money(int(offer.get("price", 0))), UITheme.TEXT)
	_line("Deposit now", _money(deposit), UITheme.MONEY)
	_line("%d payments of" % int(offer.get("count", 0)), _money(int(offer.get("per", 0))), UITheme.MONEY)
	_line("One every", "%d min" % int(_state.get("every", 0)), UITheme.TEXT)
	_list.add_child(StoreBuildPanel.rule())
	_line("You pay in all", _money(int(offer.get("total", 0))), UITheme.MONEY)
	_note.text = hood.t(why) if why != "" else hood.t("Pay in Economy. Miss one and the bank takes the car.")
	_note.add_theme_color_override("font_color", UITheme.ERROR if why != "" else UITheme.TEXT_DIM)
	_agree.text = hood.t("AGREE, PAY %s") % _money(deposit)
	_agree.disabled = why != "" or _wait > 0.0


func _line(caption: String, value: String, colour: Color) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left: Label = StoreBuildPanel.text_label(hood.t(caption), UITheme.FONT_SM, UITheme.TEXT_DIM, true)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	row.add_child(StoreBuildPanel.text_label(value, UITheme.FONT_MD, colour, true))
	_list.add_child(row)


## The terms on screen are sent back with the yes: if the server's are others by now, it says so and nothing is sold.
func _on_agree() -> void:
	var w: Variant = UIManager.find_window(WINDOW)
	if _wait > 0.0 or not w is Object:
		return
	var offer := _offer(String((w as Object).call(&"picked_id")))
	if offer.is_empty() or _shown.is_empty() or _shown[0] != offer:
		_look()   # another car was picked a moment ago: show its terms first
		return
	_wait = WAIT_SECONDS
	if not _preview:
		net.request("car_finance", {"op": "buy", "car": str(offer["id"]), "deposit": int(offer["deposit"]),
			"per": int(offer["per"]), "total": int(offer["total"])})
	_look()


func _money(amount: int) -> String:
	return GameState.format_money(amount)


# ------------------------------------------------------------------ the tester (parts/selftest_carfinance.gd)

## Made-up terms ({} ends it). The dealer's window must be open already; nothing is sent.
func preview(state: Dictionary) -> void:
	_show_terms(false)
	_preview = not state.is_empty()
	_wait = 0.0
	_state = state.duplicate(true)
	_look()


## {button, terms, agree, note}: the controls in the dealer's window, null when they are not there.
func controls() -> Dictionary:
	return {"button": _button if is_instance_valid(_button) else null, "terms": _terms if is_instance_valid(_terms) else null,
		"agree": _agree if is_instance_valid(_agree) else null, "note": _note if is_instance_valid(_note) else null}
