extends Node
## Your guns and phones (feature `serial_papers`, docs/serial_papers.md): the screens under the weapon licences in Careers,
## on the phone. MIT, by Rekington. Everything with a serial in your name: report it stolen, take the report back, or
## sell a gun you carry to somebody beside you. The server (modules/serial_papers.gd) decides; this shows and asks.
##
## views/careers.gd owns the page: it calls open(), title(), fill(list, page), back() and mark(). Screens (`_screen`):
##   "list"    the offer or form in hand first, then the guns and the phones; tap one
##   "thing"   one of them: serial, registration, where it is, and what can be done now (or why not)
##   "report", "found"   ARE YOU SURE; YES starts the form, which takes seconds on the server
##   "buyer"   who stands beside you     "price"   type what you ask     "sure"   ARE YOU SURE, then the offer goes out
##   "offer"   the deal, seen by both: the buyer accepts or says no, the seller may call it off; then the signing counts down
## While they show, the server is asked every POLL seconds (people come and go); a changed answer draws them again.

const FEATURE := "serial_papers"
const KEYS := &"hood_rp_phone_keys"
const DIGITS := 7
const POLL := 2.0
const RED := Color(0.86, 0.33, 0.30)
const GREEN := Color(0.36, 0.86, 0.46)
const GOLD := Color(0.9, 0.7, 0.32)
const WHITE := Color(0.92, 0.92, 0.86)

var hood
var net: Node
var _Row: GDScript
var _state := {}
var _screen := "list"
var _kind := ""
var _serial := 0
var _to := 0            # the picked buyer (peer)
var _to_name := ""
var _text := ""         # the price box
var _note := ""         # one line over the screen: what the server said
var _poll := 0.0
var _until := 0         # ticks msec when the form or the signing ends
var _count: Label       # the seconds left, kept up to date in _process
var _offer_seen := 0    # the offer that already came up by itself


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(&"hood_rp_serial_papers", self)
	net.on("serial_papers_state", _on_state)
	net.on("serial_papers_result", _on_result)


func _exit_tree() -> void:
	_stop_typing()
	if Engine.has_meta(&"hood_rp_serial_papers") and Engine.get_meta(&"hood_rp_serial_papers") == self:
		Engine.remove_meta(&"hood_rp_serial_papers")


func _process(delta: float) -> void:
	if not is_on() or not _shown():
		return
	if _count != null and is_instance_valid(_count):
		_count.text = _left_text()
	_poll -= delta
	if _poll <= 0.0:
		_poll = POLL
		net.request("serial_papers", {"op": "state"})


# ------------------------------------------------------------------ for views/careers.gd

func is_on() -> bool:
	return net != null and bool(net.active) and net.feature_on(FEATURE) and net.feature_on("gun_markets")


## The row in Careers: [value, colour, detail].
func mark() -> Array:
	if not _offer().is_empty():
		return [hood.t("Offer"), GOLD, hood.t("Tap to answer") if not bool(_offer().get("mine", false)) else ""]
	return ["", WHITE, ""]


func open() -> void:
	_go("list")
	_note = ""
	_poll = 0.0
	_offer_seen = 0
	net.request("serial_papers", {"op": "state"})


## One screen back; false on the first one.
func back() -> bool:
	_note = ""
	match _screen:
		"list":
			return false
		"report", "found", "buyer":
			_go("thing")
		"price":
			_go("buyer")
		"sure":
			_go("price")
		_:
			_go("list")
	return true


func title() -> String:
	match _screen:
		"thing", "report", "found":
			return hood.t(String(_thing().get("name", "")))
		"buyer":
			return hood.t("Who buys it?")
		"price":
			return hood.t("Your price")
		"sure", "offer":
			return hood.t("Gun sale")
	return hood.t("Your guns and phones")


func fill(list: VBoxContainer, page: Control) -> void:
	_count = null
	if _note != "":
		list.add_child(_Row.para(hood.t(_note), RED, true))
	if not is_on() or not bool(_state.get("ok", false)):
		list.add_child(_Row.para(hood.t(String(_state.get("reason", "Asking the licence office..."))), PhoneWindow.DIM))
		return
	if _screen in ["thing", "report", "found", "buyer", "price", "sure"] and _thing().is_empty():
		_go("list")   # gone from their name meanwhile
	if _screen == "offer" and _offer().is_empty():
		_go("list")
	match _screen:
		"thing":
			_fill_thing(list)
		"report":
			_Row.question(list, _words(), [hood.t("It becomes illegal for anyone to carry."),
				hood.t("If the police seize it, a gun comes back to you.") if _kind == "gun" else hood.t("Its serial then says stolen.")],
				_send_form.bind("report"), _show.bind("thing"))
		"found":
			_Row.question(list, _words(), [hood.t("The report is taken back.")], _send_form.bind("found"), _show.bind("thing"))
		"buyer":
			_fill_buyer(list)
		"price":
			_fill_price(list, page)
		"sure":
			_Row.question(list, _words(), [hood.t("Sell to %s?") % _to_name, _money(price()),
				hood.t("The gun and its serial go over.")], _send_offer, _show.bind("price"))
		"offer":
			_fill_offer(list)
		_:
			_fill_list(list)


# ------------------------------------------------------------------ the screens

func _fill_list(list: VBoxContainer) -> void:
	var work: Dictionary = _work()
	if not work.is_empty():
		list.add_child(_Row.head(hood.t("Filling in a form")))
		_counter(list, String(work.get("name", "")))
		list.add_child(_Row.action(hood.t("Stop"), _ask.bind({"op": "stop"}), RED))
	if not _offer().is_empty():
		list.add_child(_Row.row(hood.t("Gun offer"), _money(int(_offer().get("price", 0))), GOLD, _show.bind("offer"),
			hood.t(String(_offer().get("name", "")))))
	var all := _things()
	if all.is_empty():
		list.add_child(_Row.para(hood.t("Nothing in your name yet."), PhoneWindow.DIM))
		return
	for kind: String in ["gun", "phone"]:
		var rows := all.filter(func(t: Dictionary) -> bool: return String(t.get("kind", "")) == kind)
		if rows.is_empty():
			continue
		list.add_child(_Row.head(hood.t("Guns") if kind == "gun" else hood.t("Phones")))
		for t: Dictionary in rows:
			var state := _state_text(t)
			list.add_child(_Row.row(hood.t(String(t.get("name", ""))), state[0], state[1], _open_thing.bind(kind, int(t.get("serial", 0))),
				hood.t("Serial %d") % int(t.get("serial", 0))))


func _fill_thing(list: VBoxContainer) -> void:
	var t := _thing()
	var state := _state_text(t)
	var here := bool(t.get("here", false))
	list.add_child(_Row.row(hood.t("Serial"), str(_serial)))
	list.add_child(_Row.row(hood.t("Registration"), state[0], state[1]))
	list.add_child(_Row.row(hood.t("On you"), hood.t("Yes") if here else hood.t("No")))
	if not _work().is_empty() or not _offer().is_empty():
		list.add_child(_Row.para(hood.t("Finish what you started first."), PhoneWindow.DIM))
		return
	match String(t.get("state", "")):
		"registered":
			if not here:
				list.add_child(_Row.action(hood.t("Report stolen"), _show.bind("report"), RED))
			elif _kind == "gun":
				list.add_child(_Row.action(hood.t("Sell it on"), _show.bind("buyer")))
			else:
				list.add_child(_Row.para(hood.t("You can only report it when it's gone."), PhoneWindow.DIM))
		"reported stolen":
			if here:
				list.add_child(_Row.action(hood.t("I have it back"), _show.bind("found")))
			else:
				list.add_child(_Row.para(hood.t("Found it? Put it in your pockets first."), PhoneWindow.DIM))
		_:
			list.add_child(_Row.para(hood.t("Nothing you can do here."), PhoneWindow.DIM))


func _fill_buyer(list: VBoxContainer) -> void:
	var people: Array = _state.get("people", []) if _state.get("people") is Array else []
	if people.is_empty():
		list.add_child(_Row.para(hood.t("Nobody close by."), PhoneWindow.DIM))
	for p: Variant in people:
		if p is Dictionary:
			var who := String((p as Dictionary).get("name", ""))
			list.add_child(_Row.row(who, "", WHITE, _pick.bind(int((p as Dictionary).get("peer", 0)), who)))


func _fill_price(list: VBoxContainer, page: Control) -> void:
	list.add_child(_Row.row(hood.t("Buyer"), _to_name))
	list.add_child(_price_field(page))
	list.add_child(_Row.para(hood.t("Cash, %s to %s") % [_money(int(_state.get("price_min", 1))),
		_money(int(_state.get("price_max", 0)))], PhoneWindow.DIM))
	list.add_child(_Row.action(hood.t("Next"), _submit))


func _fill_offer(list: VBoxContainer) -> void:
	var o := _offer()
	var mine := bool(o.get("mine", false))
	list.add_child(_Row.row(hood.t("Gun"), hood.t(String(o.get("name", "")))))
	list.add_child(_Row.row(hood.t("Serial"), str(int(o.get("serial", 0)))))
	list.add_child(_Row.row(hood.t("Buyer") if mine else hood.t("Seller"), String(o.get("by", ""))))
	list.add_child(_Row.row(hood.t("Price"), _money(int(o.get("price", 0))), GOLD))
	var id := int(o.get("id", 0))
	if bool(o.get("signing", false)):
		_counter(list, hood.t("Signing. Stay close."))
		list.add_child(_Row.action(hood.t("Call it off"), _ask.bind({"op": "drop", "id": id}), RED))
	elif mine:
		_counter(list, hood.t("Waiting for an answer"))
		list.add_child(_Row.action(hood.t("Call it off"), _ask.bind({"op": "drop", "id": id}), RED))
	else:
		list.add_child(_Row.grid([{"id": "Yes", "title": hood.t("Buy it"), "press": _ask.bind({"op": "accept", "id": id}), "colour": GREEN},
			{"id": "No", "title": hood.t("No"), "press": _ask.bind({"op": "refuse", "id": id}), "colour": RED}], {"columns": 2}))


## What is going on, with its seconds.
func _counter(list: VBoxContainer, what: String) -> void:
	var line: Control = _Row.row(what, _left_text(), GOLD)
	list.add_child(line)
	_count = line.find_child("Value", true, false) as Label


func _left_text() -> String:
	return "%d s" % maxi(ceili((_until - Time.get_ticks_msec()) / 1000.0), 0)


func _words() -> Dictionary:
	return {"ask": hood.t("ARE YOU SURE?"), "yes": hood.t("YES"), "no": hood.t("NO")}


## A thing's registration: [text, colour].
func _state_text(t: Dictionary) -> Array:
	match String(t.get("state", "")):
		"registered":
			return [hood.t("Registered"), GREEN]
		"reported stolen":
			return [hood.t("Reported stolen"), RED]
		"seized":
			return [hood.t("Seized"), RED]
		"pawned":
			return [hood.t("Pawned"), PhoneWindow.DIM]
		"scratched":
			return [hood.t("Scratched"), RED]
	return [hood.t("Unknown"), PhoneWindow.DIM]


# ------------------------------------------------------------------ taps

func _go(screen: String) -> void:
	if _screen == "price" and screen != "price":
		_screen = screen   # first: ending the typing draws again
		_stop_typing()
	_screen = screen


func _show(screen: String) -> void:
	_note = ""
	_go(screen)
	_redraw()


func _open_thing(kind: String, serial: int) -> void:
	_kind = kind
	_serial = serial
	_text = ""
	_show("thing")


func _pick(peer: int, who: String) -> void:
	_to = peer
	_to_name = who
	_show("price")


func _submit() -> void:
	if price() < int(_state.get("price_min", 1)) or price() > int(_state.get("price_max", 0)):
		_note = hood.t("Ask %s to %s.") % [_money(int(_state.get("price_min", 1))), _money(int(_state.get("price_max", 0)))]
		_redraw()
		return
	_show("sure")


func _send_form(op: String) -> void:
	_ask({"op": op, "kind": _kind, "serial": _serial})
	_show("list")


func _send_offer() -> void:
	_ask({"op": "offer", "serial": _serial, "to": _to, "price": price()})
	_show("list")


func _ask(what: Dictionary) -> void:
	net.request("serial_papers", what)


# ------------------------------------------------------------------ what the server says

func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var next: Dictionary = (data as Dictionary).duplicate(true)
	var same := _still(_state) == _still(next)
	_state = next
	var running := _work() if not _work().is_empty() else _offer()
	_until = Time.get_ticks_msec() + int(running.get("left", 0)) * 1000
	var id := int(_offer().get("id", 0))
	if id != 0 and id != _offer_seen and _shown():
		_offer_seen = id   # it comes up by itself once
		_go("offer")
		same = false
	if not same:
		var careers := _meta(&"hood_rp_careers_view")
		if careers != null:
			careers.call(&"papers_changed")   # also the row in Careers itself: an offer shows there


## A state without its counting seconds, to see whether anything really changed.
static func _still(state: Dictionary) -> Dictionary:
	var out := state.duplicate(true)
	for key: String in ["work", "offer"]:
		if out.get(key) is Dictionary:
			(out[key] as Dictionary).erase("left")
	return out


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	_note = String((data as Dictionary).get("text", ""))
	_redraw()


# ------------------------------------------------------------------ the price box

func price() -> int:
	return _text.to_int() if _text.is_valid_int() else 0


func _price_field(page: Control) -> Control:
	var field := LineEdit.new()
	field.name = "Price"
	field.editable = false
	field.focus_mode = Control.FOCUS_NONE
	field.selecting_enabled = false
	field.context_menu_enabled = false
	field.placeholder_text = hood.t("Tap and type")
	field.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size = Vector2(0, _Row.BUTTON_H)
	field.add_theme_font_override("font", _Row.font())
	field.add_theme_font_size_override("font_size", _Row.BUTTON)
	field.add_theme_color_override("font_uneditable_color", PhoneWindow.FG)
	field.add_theme_color_override("font_placeholder_color", PhoneWindow.DIM)
	var keys := _keys()
	var typing: bool = keys != null and bool(keys.call(&"typing_for", self))
	var sb: StyleBoxFlat = _Row.frame_box(PhoneWindow.BG, PhoneWindow.FG if typing else PhoneWindow.OUTLINE,
		_Row.BORDER_KEY if typing else _Row.BORDER)
	for state: String in ["normal", "focus", "read_only"]:
		field.add_theme_stylebox_override(state, sb)
	field.text = ("$" + _text if _text != "" else "") + ("_" if typing else "")
	field.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			field.accept_event()
			_start_typing(page))
	return field


func _start_typing(page: Control) -> void:
	var keys := _keys()
	if keys == null:
		return
	if not keys.is_connected(&"stopped", _on_keys_stopped):
		keys.connect(&"stopped", _on_keys_stopped)
	keys.call(&"begin", self, _on_key, page)
	_redraw()


func _stop_typing() -> void:
	var keys := _keys()
	if keys != null:
		keys.call(&"end", self)   # nothing if another screen is typing


func _on_keys_stopped(who: Object) -> void:
	if who == self:
		_redraw.call_deferred()   # may come while a page is being drawn


func _on_key(event: InputEventKey) -> void:
	var keys := _keys()
	if keys == null or _screen != "price" or not _shown():
		_stop_typing()   # these screens are gone: the keys are the game's again
		return
	match event.keycode:
		KEY_ESCAPE:
			_stop_typing()
			return
		KEY_ENTER, KEY_KP_ENTER:
			_submit()
			return
	type_price(String(keys.call(&"edit", _text, event, DIGITS)))


## What was typed, digits only (also the tester's hook).
func type_price(typed: String) -> String:
	var digits := ""
	for ch: String in typed:
		if ch >= "0" and ch <= "9" and digits.length() < DIGITS:
			digits += ch
	digits = digits.lstrip("0")
	if digits != _text:
		_text = digits
		_note = ""
		_redraw()
	return digits


# ------------------------------------------------------------------ helpers

func _things() -> Array:
	var rows: Variant = _state.get("things")
	return (rows as Array).filter(func(row: Variant) -> bool: return row is Dictionary) if rows is Array else []


func _thing() -> Dictionary:
	for t: Dictionary in _things():
		if String(t.get("kind", "")) == _kind and int(t.get("serial", 0)) == _serial:
			return t
	return {}


func _offer() -> Dictionary:
	var o: Variant = _state.get("offer")
	return o if o is Dictionary else {}


func _work() -> Dictionary:
	var w: Variant = _state.get("work")
	return w if w is Dictionary else {}


func _money(dollars: int) -> String:
	return GameState.format_money(dollars)


func _meta(key: StringName) -> Object:
	var found: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return found as Object if found is Object and is_instance_valid(found) else null


func _keys() -> Object:
	return _meta(KEYS)


## The phone is open on these screens.
func _shown() -> bool:
	var careers := _meta(&"hood_rp_careers_view")
	return careers != null and bool(careers.call(&"papers_shown"))


func _redraw() -> void:
	var careers := _meta(&"hood_rp_careers_view")
	if careers != null and bool(careers.call(&"papers_shown")):
		careers.call(&"papers_changed")
