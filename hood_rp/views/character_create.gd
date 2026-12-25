extends Node
## Character creation window (cycle 3b). Opens when the RP server says this account has no character yet
## (char_result with need: true) and stays open until the server accepts one: no BACK button and Esc does nothing.
## Only shows and asks: every field is checked again on the server, which also picks the card number.
## With descriptions on (feature `intros`, docs/intros.md) the window also has the description builder
## (views/intros/desc_picker.gd, drop-downs and the word bank) and char_create carries `desc` {slot: word}.
##
## Game and loader pieces used:
## - hood.ui.window / hood.ui.open / hood.ui.close and the style kit (hood.ui.text, hood.ui.button, hood.ui.rule),
##   loader api/ui.gd. The window is the loader's ModWindow (api/mod_window.gd), a real JuicyWindow.
## - JuicyWindow.closable (ui/juicy_window.gd): UIManager._unhandled_input only closes the top window on Esc when
##   it is true.

const WINDOW := &"hood_rp_char_create"
const NAME_MAX := 20          # the server's limits, repeated only to size the inputs; the server decides
const HEIGHT_MIN := 140
const HEIGHT_MAX := 220
const AGE_MIN := 18
const AGE_MAX := 90
const REOPEN_AFTER := 0.5     # seconds, if something else closed the window while a character is still needed

var hood
var net: Node
var _need := false
var _waiting := false          # a char_create is on its way
var _reason := ""
var _nationalities: Array = []

var _first: LineEdit
var _last: LineEdit
var _day: SpinBox
var _month: SpinBox
var _year: SpinBox
var _nationality: OptionButton
var _height: SpinBox
var _message: Label
var _create: Button
var _desc_box: VBoxContainer
var _picker                    # intros/desc_picker.gd while descriptions are on
var _Picker: GDScript
var _Fit: GDScript               # intros/fit_scroll.gd: the form scrolls, the button below it always shows


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	hood.ui.window(WINDOW, "New character", _build, {
		"width": 560,
		"on_open": _on_open,
		"on_close": _on_close,
	})
	net.on("char_result", _on_result)
	net.active_changed.connect(_on_active_changed)
	net.shared_changed.connect(_on_shared_changed)
	_Picker = load((get_script() as Script).resource_path.get_base_dir().path_join("intros/desc_picker.gd"))
	_Fit = load((get_script() as Script).resource_path.get_base_dir().path_join("intros/fit_scroll.gd"))


# ------------------------------------------------------------------ server answers

func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	_waiting = false
	if bool(data.get("ok", false)):
		_need = false
		hood.log_info("character accepted, card %s" % (data.get("card", {}) as Dictionary).get("number", "?"), "hood_rp")
		hood.ui.close(WINDOW)
		return
	_reason = String(data.get("reason", ""))
	if bool(data.get("need", false)):
		_need = true
		if data.get("nationalities") is Array:
			_nationalities = data["nationalities"]
		hood.log_info("server asks for a character: %s" % _reason, "hood_rp")
		_open_if_needed()
	_show_state()


func _on_active_changed(on: bool) -> void:
	if not on:
		_need = false
		_waiting = false
		hood.ui.close(WINDOW)
	else:
		_open_if_needed()   # the server's ask can arrive just before its pong


func _open_if_needed() -> void:
	if not _need or not net.active:
		return
	var w = UIManager.find_window(WINDOW)
	if w == null or not w.is_open:
		hood.ui.open(WINDOW)


# ------------------------------------------------------------------ the window

func _build(outer: VBoxContainer, w: Node) -> void:
	var fit: ScrollContainer = _Fit.new()
	outer.add_child(fit)
	var box: VBoxContainer = fit.inner
	box.add_child(hood.ui.text("This is who you are in the city. Choose carefully: only an admin can change it later.", true))
	_first = _line_edit("First name")
	_last = _line_edit("Last name")
	box.add_child(_row("First name", _first))
	box.add_child(_row("Last name", _last))

	var date := HBoxContainer.new()
	date.add_theme_constant_override("separation", 6)
	var this_year := int(_cdate().today_dict(Time.get_date_dict_from_system())["year"])   # the city's year while city_date is on
	_day = _spin(1, 31, 1)
	_month = _spin(1, 12, 1)
	_year = _spin(this_year - AGE_MAX, this_year - AGE_MIN, this_year - 25)
	date.add_child(_day)
	date.add_child(hood.ui.text("/", true))
	date.add_child(_month)
	date.add_child(hood.ui.text("/", true))
	date.add_child(_year)
	box.add_child(_row("Born (day / month / year)", date))

	_nationality = OptionButton.new()
	_nationality.custom_minimum_size = Vector2(220, 0)
	box.add_child(_row("Nationality", _nationality))

	_height = _spin(HEIGHT_MIN, HEIGHT_MAX, 175)
	_height.suffix = "cm"
	box.add_child(_row("Height", _height))

	_desc_box = VBoxContainer.new()
	_desc_box.add_theme_constant_override("separation", 8)
	box.add_child(_desc_box)

	outer.add_child(hood.ui.rule())
	_message = hood.ui.text("")
	_message.add_theme_color_override("font_color", Color(0.95, 0.45, 0.35))
	outer.add_child(_message)
	_create = hood.ui.button("CREATE CHARACTER", _submit)
	outer.add_child(_create)
	fit.watch(w)


func _on_open(w) -> void:   # the ModWindow (a JuicyWindow)
	w.closable = false
	_hide_back_button(w)
	_fill_nationalities()
	_fill_description()
	_show_state()
	if is_instance_valid(_first) and _first.text == "":
		_first.grab_focus.call_deferred()


func _on_close(_w: Node) -> void:
	if _need and net.active:
		get_tree().create_timer(REOPEN_AFTER).timeout.connect(_open_if_needed)


## ModWindow (loader api/mod_window.gd) always adds a BACK button after the content; it calls close() directly,
## which would skip `closable`.
func _hide_back_button(w: Node) -> void:
	var content: Node = w.get("content")
	if content == null or content.get_parent() == null:
		return
	var col := content.get_parent()
	var last := col.get_child(col.get_child_count() - 1)
	if last is Button:
		last.visible = false


func _fill_nationalities() -> void:
	if not is_instance_valid(_nationality):
		return
	var picked := _nationality.get_item_text(_nationality.selected) if _nationality.selected >= 0 else ""
	_nationality.clear()
	_nationality.add_item(hood.t("Choose..."))
	for n: Variant in _nationalities:
		_nationality.add_item(String(n))
		if String(n) == picked:
			_nationality.select(_nationality.item_count - 1)
	if _nationality.selected < 0:
		_nationality.select(0)


## The word bank or the switches can arrive after the window opened: build the picker then.
func _on_shared_changed(key: String, _value: Variant) -> void:
	if key == "desc_words" or key == "features":
		_fill_description()


## The description builder, once, when the server has descriptions on and has sent its word bank.
func _fill_description() -> void:
	if not is_instance_valid(_desc_box) or _picker != null or _Picker == null:
		return
	var words: Variant = net.shared("desc_words", {})
	if not net.feature_on("intros") or not words is Dictionary or not (words as Dictionary).get("slots") is Array:
		return
	_desc_box.add_child(hood.ui.rule())
	_desc_box.add_child(hood.ui.text("How you look: strangers see this instead of your name until you shake hands or show your ID card.", true))
	_picker = _Picker.new(hood, (words as Dictionary)["slots"], {})
	_picker.build(_desc_box)


func _show_state() -> void:
	if is_instance_valid(_message):
		_message.text = hood.t(_reason) if _reason != "" else ""
	if is_instance_valid(_create):
		_create.disabled = _waiting


func _submit() -> void:
	if _waiting:
		return
	if _nationality.selected <= 0:
		_reason = "Pick a nationality from the list."
		_show_state()
		return
	var data := {
		"first": _first.text.strip_edges(),
		"last": _last.text.strip_edges(),
		"born": "%04d-%02d-%02d" % [int(_year.value), int(_month.value), int(_day.value)],
		"nationality": _nationality.get_item_text(_nationality.selected),
		"height": int(_height.value),
	}
	if _picker != null:
		var missing: String = _picker.missing()
		if missing != "":
			_reason = hood.t("Describe how you look: pick a word for %s.") % missing.to_lower()
			_show_state()
			return
		data["desc"] = _picker.value()
	if not net.request("char_create", data):
		_reason = "Not connected to the RP server."
		_show_state()
		return
	_waiting = true
	_reason = ""
	_show_state()
	hood.log_info("char_create sent: %s %s" % [data["first"], data["last"]], "hood_rp")


# ------------------------------------------------------------------ small controls

func _row(label: String, control: Control) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l: Label = hood.ui.text(label, true)
	l.custom_minimum_size = Vector2(170, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


func _line_edit(placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.max_length = NAME_MAX
	e.placeholder_text = hood.t(placeholder)
	return e


func _spin(lo: int, hi: int, value: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 1
	s.rounded = true
	s.value = value
	return s


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
