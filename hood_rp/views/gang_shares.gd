extends Node
## Gangs in the KASTEL Network's Stocks (J32, docs/gang_shares.md; server modules/gang_shares.gd, switch `gang_shares`): put
## money in a gang, collect what it pays, and for a boss open the gang to investors. By Rekington. All rights reserved (private test build, see LICENSE).
##
## views/darkweb.gd owns the page, the header and Back. It shows these screens as its view VIEW and asks stock_rows, fill,
## back and forget. With the switch off, on another server, up top or on a police phone nothing of it shows.
## The server decides everything; nothing is sent before a Confirm, except Collect and the look at the state.
##
## Messages: `gang_shares` {op: "state" | "open" | "close" | "put" | "back" | "collect", gang?, amount?, sure?}; server
## `gang_shares` (the whole state, or {ok: false, reason}) and `gang_shares_result` {ok, text}.

const META := &"hood_rp_gang_shares"
const APP := &"hood_rp_darkweb"
const KEYS := &"hood_rp_phone_keys"
const FEATURE := "gang_shares"
const VIEW := "gshares"
const GRADES := ["Quiet", "Steady", "Good", "Strong"]
const STATUS := {"open": "", "full": "Full for now", "closed": "Takes no money now"}
const DIGITS := 6
const LIST_MAX := 6        # more open gangs than this: by grade first
const GREY := Color(0.62, 0.62, 0.58)
const WHITE := Color(0.93, 0.92, 0.86)
const GOOD := Color(0.36, 0.86, 0.46)
const BAD := Color(0.94, 0.42, 0.38)
const COLOURS := [GREY, WHITE, WHITE, GOOD]

var hood
var net: Node
var _Row: GDScript
var _state := {}        # the last `gang_shares`
var _status := ""       # the last result's text
var _screen := "list"   # list, grade, gang, amount, confirm, back, own, open, close
var _gang := ""
var _grade := 0
var _text := ""         # the amount box
var _note := ""


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	net.on("gang_shares", func(data: Variant) -> void:
		if data is Dictionary:
			_state = data
			_redraw())
	net.on("gang_shares_result", func(data: Variant) -> void:
		if data is Dictionary:
			_status = String((data as Dictionary).get("text", ""))
			_redraw())
	net.active_changed.connect(func(_active: bool) -> void: forget())


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func is_on() -> bool:
	return net.active and net.feature_on(FEATURE) and net.feature_on("gangs") and net.feature_on("territory")


# ------------------------------------------------------------------ for darkweb.gd

## Nothing the server told stays here (another server, up top, a police phone).
func forget() -> void:
	_stop_typing()
	_state = {}
	_status = ""
	_screen = "list"
	_gang = ""
	_text = ""
	_note = ""


## The way in, on the Stocks screen.
func stock_rows(app: Object, entry: Dictionary) -> void:
	if not is_on():
		return
	app.call(&"_section", entry, hood.t("Gangs"))
	app.call(&"_line", entry, hood.t("Invest in a gang"), "", WHITE, open)


func open() -> void:
	_screen = "list"
	_status = ""
	var app := _app()
	if app == null or not is_on() or not bool(app.call(&"kastel")):
		return   # up top or on a police phone there is no such screen
	net.request("gang_shares", {"op": "state"})
	app.call(&"_go", VIEW)


## One screen back. False on the first one.
func back() -> bool:
	_stop_typing()
	_status = ""
	_note = ""
	match _screen:
		"confirm":
			_screen = "amount"
		"amount", "back":
			_screen = "gang"
		"open", "close":
			_screen = "own"
		"gang":
			_screen = "grade" if _grade > 0 else "list"
		"grade", "own":
			_screen = "list"
			_grade = 0
		_:
			return false
	return true


func fill(app: Object, entry: Dictionary) -> void:
	app.call(&"_title", entry, hood.t("Gangs"))
	if not is_on():
		app.call(&"_para", entry, hood.t("Gang shares are off on this server."))
		return
	if _state.is_empty():
		app.call(&"_para", entry, hood.t("Asking the network..."))
		return
	if not bool(_state.get("ok", false)):
		app.call(&"_para", entry, hood.t(String(_state.get("reason", "Not here."))))
		return
	if _screen in ["gang", "amount", "confirm", "back"] and _row().is_empty():
		_screen = "list"   # the gang is gone
	if _screen in ["own", "open", "close"] and _own().is_empty():
		_screen = "list"
	match _screen:
		"grade":
			_fill_grade(app, entry)
		"gang":
			_fill_gang(app, entry)
		"amount":
			_fill_amount(app, entry)
		"confirm":
			_fill_confirm(app, entry)
		"back":
			_fill_back(app, entry)
		"own":
			_fill_own(app, entry)
		"open":
			_fill_open(app, entry)
		"close":
			_fill_close(app, entry)
		_:
			_fill_list(app, entry)
	if _status != "":
		app.call(&"_say", entry, hood.t(_status))
	if _note != "":
		app.call(&"_say", entry, hood.t(_note))


# ------------------------------------------------------------------ the screens

func _fill_list(app: Object, entry: Dictionary) -> void:
	_grade = 0
	var waiting := int(_state.get("waiting", 0))
	if waiting > 0:
		app.call(&"_line", entry, hood.t("Waiting for you"), _money(waiting), GOOD)
		app.call(&"_action", entry, hood.t("Collect it"), _ask.bind({"op": "collect"}))
	var held: Array = []
	var others: Array = []
	for row: Dictionary in _gangs():
		if row.has("mine"):
			held.append(row)
		else:
			others.append(row)
	if not held.is_empty():
		app.call(&"_section", entry, hood.t("Your money"))
		for row: Dictionary in held:
			app.call(&"_line", entry, String(row.get("name", "")), _money(int((row["mine"] as Dictionary).get("put", 0))), WHITE,
				_open_gang.bind(String(row.get("id", ""))), hood.t("Paid back %s") % _money(int((row["mine"] as Dictionary).get("paid", 0))))
	app.call(&"_section", entry, hood.t("Open to investors"))
	if others.is_empty():
		app.call(&"_line", entry, hood.t("None now"))
	elif others.size() <= LIST_MAX:
		for row: Dictionary in others:
			_gang_line(app, entry, row)
	else:
		for grade: int in [3, 2, 1]:
			var count := others.filter(func(row: Dictionary) -> bool: return int(row.get("grade", 0)) == grade).size()
			if count > 0:
				app.call(&"_line", entry, hood.t(GRADES[grade]), str(count), COLOURS[grade], _open_grade.bind(grade))
	if not _own().is_empty():
		app.call(&"_section", entry, hood.t("Your gang"))
		app.call(&"_line", entry, String(_own().get("name", "")), hood.t("Open") if bool(_own().get("open", false)) else hood.t("Closed"),
			WHITE, _show.bind("own"))


func _fill_grade(app: Object, entry: Dictionary) -> void:
	app.call(&"_title", entry, hood.t(GRADES[_grade]))
	var any := false
	for row: Dictionary in _gangs():
		if int(row.get("grade", 0)) == _grade and not row.has("mine"):
			any = true
			_gang_line(app, entry, row)
	if not any:
		app.call(&"_line", entry, hood.t("None now"))


func _gang_line(app: Object, entry: Dictionary, row: Dictionary) -> void:
	var grade := _grade_of(row)
	var status := String(STATUS.get(String(row.get("status", "")), ""))
	app.call(&"_line", entry, String(row.get("name", "")), hood.t(GRADES[grade]), COLOURS[grade],
		_open_gang.bind(String(row.get("id", ""))), hood.t(status) if status != "" else "")


func _fill_gang(app: Object, entry: Dictionary) -> void:
	var row := _row()
	var grade := _grade_of(row)
	app.call(&"_title", entry, String(row.get("name", "")))
	app.call(&"_line", entry, hood.t("How they do"), hood.t(GRADES[grade]), COLOURS[grade])
	var mine: Dictionary = row.get("mine", {})
	var unused := int(mine.get("unused", 0))
	if not mine.is_empty():
		app.call(&"_section", entry, hood.t("Your money"))
		app.call(&"_line", entry, hood.t("You put in"), _money(int(mine.get("put", 0))))
		app.call(&"_line", entry, hood.t("Not used yet"), _money(unused))
		app.call(&"_line", entry, hood.t("Paid back"), _money(int(mine.get("paid", 0))), GOOD)
		app.call(&"_line", entry, hood.t("Back at most"), _money(int(mine.get("most", 0))))
	var status := String(STATUS.get(String(row.get("status", "")), ""))
	if int(row.get("add", 0)) >= _rule("least"):
		app.call(&"_action", entry, hood.t("Put money in"), _open_amount)
	else:
		app.call(&"_para", entry, hood.t(status) if status != "" else hood.t("No more from you now."), GREY)
	if unused > 0:
		app.call(&"_action", entry, hood.t("Take back what's unused"), _show.bind("back"))
	_terms(app, entry)


## What both sides agree to, in the server's numbers.
func _terms(app: Object, entry: Dictionary) -> void:
	app.call(&"_para", entry, hood.t("%d%% of what they collect goes to their investors, until each has %d%% back of what the gang used.") % [
		_rule("share"), _rule("back")], GREY)
	app.call(&"_para", entry, hood.t("They earn nothing, you get nothing. Only what's unused is safe."), GREY)


func _fill_amount(app: Object, entry: Dictionary) -> void:
	var row := _row()
	app.call(&"_title", entry, hood.t("Put money in"))
	app.call(&"_line", entry, String(row.get("name", "")))
	app.call(&"_line", entry, hood.t("Pocket cash"), _money(GameState.cash_count()))
	app.call(&"_line", entry, hood.t("You may add"), _money(int(row.get("add", 0))))
	app.call(&"_section", entry, hood.t("How much"))
	app.call(&"_put", entry, _amount_field(entry))
	var buttons: Array = []
	for pick: int in [100, 500, 1000, 2500, 5000]:
		if pick >= _rule("least") and pick <= int(row.get("add", 0)):
			buttons.append({"id": "Pick%d" % pick, "title": _money(pick), "press": _pick.bind(pick)})
	app.call(&"_buttons", entry, buttons, 3)
	app.call(&"_action", entry, hood.t("Look it over"), _submit)


func _fill_confirm(app: Object, entry: Dictionary) -> void:
	var row := _row()
	var pay := amount()
	var fee := ceili(pay * _rule("fee") / 100.0)
	app.call(&"_title", entry, hood.t("Confirm"))
	app.call(&"_line", entry, String(row.get("name", "")), hood.t("Pay %s") % _money(pay))
	app.call(&"_line", entry, hood.t("Fee, gone"), _money(fee))
	app.call(&"_line", entry, hood.t("The gang gets"), _money(pay - fee))
	app.call(&"_line", entry, hood.t("Back at most"), _money(floori((pay - fee) * _rule("back") / 100.0)))
	app.call(&"_line", entry, hood.t("Pocket cash"), _money(GameState.cash_count()))
	if pay > GameState.cash_count():
		app.call(&"_para", entry, hood.t("Not enough cash on you."), BAD)
	app.call(&"_confirm_buttons", entry, _confirm_put, _show.bind("gang"))
	app.call(&"_para", entry, hood.t("They use %d%% of it a day. What they don't use you can take back.") % _rule("release"), GREY)
	_terms(app, entry)


func _fill_back(app: Object, entry: Dictionary) -> void:
	app.call(&"_title", entry, hood.t("Take it back"))
	app.call(&"_line", entry, String(_row().get("name", "")), hood.t("Get %s") % _money(int((_row().get("mine", {}) as Dictionary).get("unused", 0))))
	app.call(&"_confirm_buttons", entry, _confirm.bind({"op": "back", "gang": _gang}, "gang"), _show.bind("gang"))
	app.call(&"_para", entry, hood.t("What they used stays in and pays you as before. The fee doesn't come back."), GREY)


## The player's own gang: every member sees it, the boss decides.
func _fill_own(app: Object, entry: Dictionary) -> void:
	var own := _own()
	var open_now := bool(own.get("open", false))
	var grade := _grade_of(own)
	app.call(&"_title", entry, String(own.get("name", "")))
	app.call(&"_line", entry, hood.t("Investors"), hood.t("Open") if open_now else hood.t("Closed"))
	app.call(&"_line", entry, hood.t("How you do"), hood.t(GRADES[grade]), COLOURS[grade])
	if int(own.get("investors", 0)) > 0 or int(own.get("ready", 0)) > 0:
		app.call(&"_line", entry, hood.t("People in it"), str(int(own.get("investors", 0))))
		app.call(&"_line", entry, hood.t("Not used yet"), _money(int(own.get("unused", 0))))
		app.call(&"_line", entry, hood.t("Ready to take"), _money(int(own.get("ready", 0))), GOOD)
		app.call(&"_line", entry, hood.t("Still to pay back"), _money(int(own.get("owed", 0))))
		app.call(&"_para", entry, hood.t("The boss takes it at your headquarters: Contacts, Your Gang, Territory."), GREY)
	if not bool(own.get("boss", false)):
		app.call(&"_para", entry, hood.t("Only the boss opens or closes it."), GREY)
	elif open_now:
		app.call(&"_action", entry, hood.t("Close to new money"), _show.bind("close"))
	elif String(own.get("why", "")) != "":
		app.call(&"_para", entry, hood.t(String(own["why"])), GREY)
	else:
		app.call(&"_action", entry, hood.t("Open to investors"), _show.bind("open"))


func _fill_open(app: Object, entry: Dictionary) -> void:
	app.call(&"_title", entry, hood.t("Open to investors"))
	app.call(&"_line", entry, hood.t("From every collection"), "%d%%" % _rule("share"))
	app.call(&"_line", entry, hood.t("Until they have back"), "%d%%" % _rule("back"))
	app.call(&"_line", entry, hood.t("You can use"), hood.t("%d%% a day") % _rule("release"))
	app.call(&"_confirm_buttons", entry, _confirm.bind({"op": "open", "sure": true}, "own"), _show.bind("own"))
	app.call(&"_para", entry, hood.t("Investors see your gang's name and a rough grade. Never a place, never a member."), GREY)
	app.call(&"_para", entry, hood.t("Disband while you owe them and you open no gang for a long time."), GREY)


func _fill_close(app: Object, entry: Dictionary) -> void:
	app.call(&"_title", entry, hood.t("Close to new money"))
	app.call(&"_line", entry, hood.t("Still to pay back"), _money(int(_own().get("owed", 0))))
	app.call(&"_confirm_buttons", entry, _confirm.bind({"op": "close"}, "own"), _show.bind("own"))
	app.call(&"_para", entry, hood.t("Nobody new gets in. Who is in stays in and is paid as before."), GREY)


# ------------------------------------------------------------------ taps

func _show(screen: String) -> void:
	_stop_typing()
	_screen = screen
	_status = ""
	_note = ""
	_redraw()


func _open_gang(gang: String) -> void:
	_gang = gang
	_show("gang")


func _open_grade(grade: int) -> void:
	_grade = grade
	_show("grade")


func _open_amount() -> void:
	_text = ""
	_show("amount")


func _pick(pick: int) -> void:
	_text = str(pick)
	_note = ""
	_redraw()


func _submit() -> void:
	if amount() < _rule("least"):
		_note = hood.t("At least %s.") % _money(_rule("least"))
		_redraw()
		return
	if amount() > int(_row().get("add", 0)):
		_note = hood.t("You may add %s.") % _money(int(_row().get("add", 0)))
		_redraw()
		return
	_show("confirm")


func _confirm_put() -> void:
	var pay := amount()
	_text = ""
	_confirm({"op": "put", "gang": _gang, "amount": pay}, "gang")


func _confirm(ask: Dictionary, then: String) -> void:
	_screen = then
	_ask(ask)


func _ask(ask: Dictionary) -> void:
	_note = ""
	_status = "Sent to the network..." if net.request("gang_shares", ask) else "Not connected to an RP server."
	_redraw()


# ------------------------------------------------------------------ the amount box (as views/darkweb.gd's)

func amount() -> int:
	return _text.to_int() if _text.is_valid_int() else 0


func _amount_field(entry: Dictionary) -> Control:
	var field := LineEdit.new()
	field.name = "Amount"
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
	field.add_theme_color_override("font_color", PhoneWindow.FG)
	field.add_theme_color_override("font_uneditable_color", PhoneWindow.FG)
	field.add_theme_color_override("font_placeholder_color", PhoneWindow.DIM)
	var keys := _keys()
	var typing: bool = keys != null and bool(keys.call(&"typing_for", self))
	var sb: StyleBoxFlat = _Row.frame_box(PhoneWindow.BG, PhoneWindow.FG if typing else PhoneWindow.OUTLINE,
		_Row.BORDER_KEY if typing else _Row.BORDER)
	for state: String in ["normal", "focus", "read_only"]:
		field.add_theme_stylebox_override(state, sb)
	field.text = ("$" + _text if _text != "" else "") + ("_" if typing else "")
	var page: Control = entry["page"]
	field.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			field.accept_event()
			_start_typing(page))
	return field


func _start_typing(page: Control) -> void:
	var keys := _keys()
	if keys == null:
		_note = "Pick an amount below."
		_redraw()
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
		_redraw()


func _on_key(event: InputEventKey) -> void:
	var keys := _keys()
	if keys == null or _screen != "amount" or _app() == null or String(_app().call(&"view")) != VIEW:
		_stop_typing()   # these screens are gone: the keys are the game's again
		return
	match event.keycode:
		KEY_ESCAPE:
			_stop_typing()
			return
		KEY_ENTER, KEY_KP_ENTER:
			_submit()
			return
	type_amount(String(keys.call(&"edit", _text, event, DIGITS)))


## What was typed, digits only (also the tester's hook).
func type_amount(typed: String) -> String:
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

func _gangs() -> Array:
	var rows: Variant = _state.get("gangs")
	return (rows as Array).filter(func(row: Variant) -> bool: return row is Dictionary) if rows is Array else []


func _row() -> Dictionary:
	for row: Dictionary in _gangs():
		if String(row.get("id", "")) == _gang:
			return row
	return {}


func _own() -> Dictionary:
	var own: Variant = _state.get("own")
	return own if own is Dictionary else {}


func _grade_of(row: Dictionary) -> int:
	return clampi(int(row.get("grade", 0)), 0, GRADES.size() - 1)


func _rule(key: String) -> int:
	return int((_state.get("rules", {}) as Dictionary).get(key, 0))


func _money(dollars: int) -> String:
	return GameState.format_money(dollars)


func _meta(key: StringName) -> Object:
	var found: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return found as Object if found is Object and is_instance_valid(found) else null


func _app() -> Object:
	return _meta(APP)


func _keys() -> Object:
	return _meta(KEYS)


## Draws the app again, only while these screens are the ones it shows.
func _redraw() -> void:
	var app := _app()
	if app != null and String(app.call(&"view")) == VIEW:
		app.call(&"_refresh")
