extends Node
## Coming back to the server: the window that asks where you want to stand (docs/crib_spawn.md "Coming back"). MIT, by
## Rekington. Server: hood_rp_server modules/spawn_choice.gd, which decides, moves and asks only once per visit.
##
## It opens when the city is on the screen (LoadTrace.flow is "" then), before you can move, and has no BACK and no Esc.
## Mouse: click a place. Keys: 1 to 4, or up and down (W and S) and Enter or Space. No answer in time: Last location.
##
## Messages in: spawn_ask {options: [{id, label, detail}], seconds}, spawn_done {ok, id, yaw?, why}. Out: spawn_pick {id}.
## Game parts used: LoadTrace.flow (core/load_trace.gd), JuicyWindow.closable and is_open, JuicyButton, UITheme,
## UIManager find_window and local_player; the loader's hood.ui.window / open / close / rule / toast.

const WINDOW := &"hood_rp_spawn_choice"
const WIDTH := 420
const DONE_WAIT := 5.0         # seconds for the server's word before the window goes anyway
const REOPEN_AFTER := 0.5

var hood
var net: Node
var _ask := {}                 # the server's spawn_ask, {} when there is nothing to ask
var _picked := 0               # the row that is lit
var _left := 0.0               # seconds to choose, from when the window is up
var _sent := false
var _since_sent := 0.0
var _box: VBoxContainer
var _buttons: Array[Button] = []
var _clock: Label


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	hood.ui.window(WINDOW, "Welcome back", _build,
		{"width": WIDTH, "on_open": _on_open, "on_close": _on_close})
	net.on("spawn_ask", _on_ask)
	net.on("spawn_done", _on_done)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_end())
	set_process(false)


func _build(box: VBoxContainer, _w: Node = null) -> void:
	_box = box


func is_open() -> bool:
	var w: Object = UIManager.find_window(WINDOW)
	return w != null and bool(w.get(&"is_open"))


# ------------------------------------------------------------------ what the server says

func _on_ask(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("options") is Array \
			or ((data as Dictionary)["options"] as Array).is_empty():
		return
	_ask = data
	_left = clampf(float(_ask.get("seconds", 30)), 5.0, 90.0)
	_sent = false
	_since_sent = 0.0
	_picked = maxi(_index_of("last"), 0)
	set_process(true)


func _on_done(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	var player: Variant = UIManager.local_player
	if d.has("yaw") and is_instance_valid(player):
		(player as Node3D).rotation.y = float(d["yaw"])   # look away from the wall; the server already moved us
	if String(d.get("why", "")) != "":
		hood.ui.toast(hood.t(String(d["why"])), 2)
	_end()


func _end() -> void:
	_ask = {}
	_sent = false
	set_process(false)
	if is_open():
		hood.ui.close(WINDOW)


func _process(delta: float) -> void:
	if _ask.is_empty():
		set_process(false)
		return
	if _sent:
		_since_sent += delta
		if _since_sent > DONE_WAIT:
			_end()
		return
	if not net.active or LoadTrace.flow != "":
		return   # still loading: nobody can read it yet
	if not is_open():
		hood.ui.open(WINDOW)
		return
	_left -= delta
	if is_instance_valid(_clock):
		_clock.text = String(hood.t("Last location in %d s")) % maxi(ceili(_left), 0)
	if _left <= 0.0:
		choose("last")


# ------------------------------------------------------------------ choosing

func choose(id: String) -> void:
	if _ask.is_empty() or _sent:
		return
	_sent = true
	_since_sent = 0.0
	for b: Button in _buttons:
		b.disabled = true
	if not net.request("spawn_pick", {"id": id}):
		_end()


func _input(event: InputEvent) -> void:
	if _ask.is_empty() or _sent or not is_open() or not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.keycode == KEY_ESCAPE or (key.keycode >= KEY_F1 and key.keycode <= KEY_F12):
		return   # Esc stays the pause menu
	var number := int(key.physical_keycode) - int(KEY_1)
	if number >= 0 and number < _buttons.size():
		if not key.echo:
			_choose_row(number)
	elif key.keycode == KEY_UP or key.physical_keycode == KEY_W:
		_light(_picked - 1)
	elif key.keycode == KEY_DOWN or key.physical_keycode == KEY_S:
		_light(_picked + 1)
	elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER or key.keycode == KEY_SPACE:
		if not key.echo:
			_choose_row(_picked)
	get_viewport().set_input_as_handled()   # the map and phone keys wait for the answer


func _choose_row(row: int) -> void:
	var options: Array = _ask.get("options", [])
	if row >= 0 and row < options.size():
		_light(row)
		choose(String((options[row] as Dictionary).get("id", "last")))


func _index_of(id: String) -> int:
	var options: Array = _ask.get("options", [])
	for i in options.size():
		if options[i] is Dictionary and String((options[i] as Dictionary).get("id", "")) == id:
			return i
	return -1


## The row the keys are on looks as if the mouse were over it.
func _light(row: int) -> void:
	if _buttons.is_empty():
		return
	_picked = posmod(row, _buttons.size())
	for i in _buttons.size():
		var b := _buttons[i]
		UITheme.apply_item_button(b)
		_font(b)
		if i == _picked:
			b.add_theme_stylebox_override("normal", b.get_theme_stylebox("hover"))


# ------------------------------------------------------------------ the window

func _on_open(w) -> void:
	w.closable = false
	var content: Node = w.get("content")   # no BACK button, as views/character_create.gd
	if content != null and content.get_parent() != null:
		var last := content.get_parent().get_child(content.get_parent().get_child_count() - 1)
		if last is Button:
			(last as Button).visible = false
	_fill()


func _on_close(_w: Node = null) -> void:
	if not _ask.is_empty() and not _sent:
		set_process(false)   # something else closed it: back in a moment, the clock goes on from there
		get_tree().create_timer(REOPEN_AFTER).timeout.connect(func() -> void: set_process(not _ask.is_empty()))


func _fill() -> void:
	if not is_instance_valid(_box):
		return
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_box.add_child(_label(String(hood.t("Where do you want to start?")), UITheme.FONT_MD, UITheme.TEXT))
	var options: Array = _ask.get("options", [])
	for i in options.size():
		var option: Dictionary = options[i]
		var b := JuicyButton.new()
		b.text = "%d   %s" % [i + 1, hood.t(String(option.get("label", "")))]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_choose_row.bind(i))
		b.mouse_entered.connect(_light.bind(i))
		_box.add_child(b)
		_buttons.append(b)
		_box.add_child(_label(String(hood.t(String(option.get("detail", "")))), UITheme.FONT_SM, UITheme.TEXT_MUTED))
	_box.add_child(hood.ui.rule())
	_clock = _label("", UITheme.FONT_SM, UITheme.TEXT_MUTED)
	_box.add_child(_clock)
	_light(_picked)


func _font(b: Button) -> void:
	b.add_theme_font_override("font", UITheme.font_title())
	b.add_theme_font_size_override("font_size", UITheme.FONT_MD)


func _label(text: String, size: int, color: Color) -> Label:
	var l := UITheme.make_label(text, size, color, false)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(WIDTH - 40, 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
