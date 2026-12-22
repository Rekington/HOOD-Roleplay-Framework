extends Node
## Knocking at a home and the talk at the door (switch `door_knocks`), and the bar and the map mark of a Local's job
## (switch `locals`). MIT, by Rekington. Docs: docs/door_knocks.md. Server: hood_rp_server modules/door_knocks.gd,
## modules/local_jobs.gd: they decide everything, this shows and asks.
##
## views/door_key.gd shows "[L]  Knock" under the door's prompt and sends the key here: can_knock(target_id), knock().
## Messages in: door_talk {on, who, line, options: [{id, label}], through}, door_step {on, seconds, label},
##   door_knock_sound {door}, local_job {on, at, name, text}. Out: door_knock {op, door | id}.
##
## Game parts used: the local player's interaction.focused (as views/door_key.gd), BuildingInterior (GROUP,
## apartment_count, apartment_doors, apartment_contains), swing_door.gd is_open, Sfx.play_at(&"door_hit"),
## MapWindow.set_marker; the loader's hood.ui.window / open / close / rule / text / add_hud / toast.

const WINDOW := &"hood_rp_door_talk"
const META := &"hood_rp_door_knock"
const FEATURE := "door_knocks"
const SOUND := &"door_hit"
const KNOCKS := 3
const KNOCK_EVERY := 0.22
const WIDTH := 400

var hood
var net: Node
var _talk := {}          # the last door_talk with on = true, {} for none
var _step := {}          # {label, seconds, from_ms}
var _box: VBoxContainer
var _homes := {}         # door instance id -> [BuildingInterior, flat] or [] (no home)
var _hud: Control
var _hud_label: Label
var _hud_back: ColorRect
var _hud_fill: ColorRect
var _closing := false    # the server closed it, not the player


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.window(WINDOW, "Door", _build, {"width": WIDTH, "on_open": func(_w: Node) -> void: _refresh(), "on_close": _on_close})
	hood.ui.add_hud(_make_hud, "hood_rp")
	net.on("door_talk", _on_talk)
	net.on("door_step", _on_step)
	net.on("door_knock_sound", _on_sound)
	net.on("local_job", _on_job)
	net.active_changed.connect(func(_on: bool) -> void:
		_homes = {}
		_on_step({})
		_on_talk({}))


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ the key

## Is the door under this prompt a home to knock at, and are we outside it?
func can_knock(target_id: int) -> bool:
	var focused := _focused()
	return focused != null and focused.get_instance_id() == target_id and _knock_door(focused) != null


func knock() -> bool:
	var focused := _focused()
	var door := _knock_door(focused) if focused != null else null
	return door != null and net.request("door_knock", {"op": "knock", "door": String(door.get_path())})


func _focused() -> Node:
	if net == null or not net.active or not net.feature_on(FEATURE):
		return null
	var player = UIManager.local_player
	if player == null or not is_instance_valid(player):
		return null
	var controller = player.get(&"interaction")
	var focused = controller.get(&"focused") if controller != null else null
	return focused as Node if focused != null and is_instance_valid(focused) else null


func _knock_door(focused: Node) -> Node3D:
	var door := focused
	while door != null and not door.has_method(&"_resolved_property_id"):
		door = door.get_parent()
	if not door is Node3D or bool(door.get(&"is_open")):
		return null
	var home := _home_of(door as Node3D)
	if home.is_empty() or not is_instance_valid(home[0]):
		return null
	var at: Vector3 = (UIManager.local_player as Node3D).global_position + Vector3.UP * 0.2
	return null if (home[0] as BuildingInterior).apartment_contains(int(home[1]), at) else door as Node3D


## The building and the flat a door leads into, [] for a door that is no home's. Looked up once per door.
func _home_of(door: Node3D) -> Array:
	var id := door.get_instance_id()
	if not _homes.has(id):
		var found: Array = []
		for node: Node in get_tree().get_nodes_in_group(BuildingInterior.GROUP):
			var b := node as BuildingInterior
			if b == null or b.apartment_count() == 0:
				continue
			for flat: int in b.apartment_count():
				if b.apartment_doors(flat).has(door):
					found = [b, flat]
		if found.is_empty():
			return []   # its building may still be loading
		_homes[id] = found
	return _homes[id]


# ------------------------------------------------------------------ what the server says

func _on_talk(data: Variant) -> void:
	var on: bool = data is Dictionary and bool((data as Dictionary).get("on", false)) and net.active
	_talk = data if on else {}
	if on:
		if _is_open():
			_refresh()
			return
		var phone: Object = UIManager.find_window(&"phone")
		if phone != null and bool(phone.get(&"is_open")):
			UIManager.close(&"phone")
		hood.ui.open(WINDOW)
	elif _is_open():
		_closing = true
		hood.ui.close(WINDOW)
		_closing = false


func _on_step(data: Variant) -> void:
	var on: bool = data is Dictionary and bool((data as Dictionary).get("on", false))
	_step = {"label": String(data.get("label", "")), "seconds": maxf(float(data.get("seconds", 1.0)), 0.1),
		"from_ms": Time.get_ticks_msec()} if on else {}
	if is_instance_valid(_hud):
		_hud.visible = on


func _on_sound(data: Variant) -> void:
	if not data is Dictionary:
		return
	var path := String((data as Dictionary).get("door", ""))
	var door := get_node_or_null(NodePath(path)) as Node3D if path.begins_with("/root/") else null
	for i in KNOCKS:
		if door == null or not is_instance_valid(door) or not door.is_inside_tree():
			return
		Sfx.play_at(SOUND, door, -14.0, randf_range(1.5, 1.65), 22.0, 4.0)
		await get_tree().create_timer(KNOCK_EVERY).timeout


func _on_job(data: Variant) -> void:
	if not data is Dictionary or not bool((data as Dictionary).get("on", false)):
		return
	var at: Variant = (data as Dictionary).get("at")
	if not at is Array or (at as Array).size() != 3:
		return
	MapWindow.set_marker(Vector3(float(at[0]), float(at[1]), float(at[2])))
	hood.ui.toast(String((data as Dictionary).get("text", "")) + " " + String(hood.t("It's marked on your map.")), 1)


# ------------------------------------------------------------------ the window

func _is_open() -> bool:
	var w: Object = UIManager.find_window(WINDOW)
	return w != null and bool(w.get(&"is_open"))


func _on_close(_w: Node = null) -> void:
	if not _closing and not _talk.is_empty():
		_talk = {}
		net.request("door_knock", {"op": "leave"})


func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	if _talk.is_empty():
		return
	var who := String(_talk.get("who", ""))
	var through := bool(_talk.get("through", true))
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", 0)
	head.add_child(_label(String(hood.t("Through the door" if through else "At the door")).to_upper(), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	head.add_child(_label(who if who != "" else String(hood.t("Somebody")), UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true))
	_box.add_child(head)
	var line := _label(String(hood.t(String(_talk.get("line", "")))), UITheme.FONT_MD, UITheme.TEXT)
	line.name = "Line"
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size = Vector2(WIDTH - 40, 0)
	_box.add_child(line)
	_box.add_child(hood.ui.rule())
	for option: Variant in _talk.get("options", []):
		if option is Dictionary:
			var button := _button(String(hood.t(String((option as Dictionary).get("label", "")))))
			button.pressed.connect(_say.bind(String((option as Dictionary).get("id", ""))))
			_box.add_child(button)


func _say(id: String) -> void:
	if id == "leave":
		hood.ui.close(WINDOW)   # _on_close tells the server
		return
	for child: Node in _box.get_children():
		if child is Button:
			(child as Button).disabled = true   # until they answer
	net.request("door_knock", {"op": "say", "id": id})


## As views/banker.gd.
func _button(text: String) -> Button:
	var b := JuicyButton.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 38)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.apply_item_button(b)
	b.add_theme_font_override("font", UITheme.font_title())
	b.add_theme_font_size_override("font_size", UITheme.FONT_MD)
	b.add_theme_color_override("font_disabled_color", UITheme.TEXT_MUTED)
	return b


func _label(text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ------------------------------------------------------------------ the bar, as views/territory.gd's

func _process(_delta: float) -> void:
	if _step.is_empty() or not is_instance_valid(_hud):
		return
	var done := clampf((Time.get_ticks_msec() - int(_step["from_ms"])) / (float(_step["seconds"]) * 1000.0), 0.0, 1.0)
	_hud_label.text = "%s   (%s)" % [String(hood.t(String(_step["label"]))).to_upper(), hood.t("walk off to stop")]
	_hud_fill.size = Vector2(_hud_back.size.x * done, _hud_back.size.y)


func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpDoorHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -200.0
	box.offset_right = 200.0
	box.offset_top = -190.0
	box.offset_bottom = -150.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_hud_label = hood.ui.text("", false)
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_hud_label)
	_hud_back = ColorRect.new()
	_hud_back.color = UITheme.PANEL_LIGHT
	_hud_back.custom_minimum_size = Vector2(320, 8)
	_hud_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_hud_back)
	_hud_fill = ColorRect.new()
	_hud_fill.color = UITheme.ACCENT
	_hud_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_fill.size = Vector2(0, 8)
	_hud_back.add_child(_hud_fill)
	root.visible = not _step.is_empty()
	_hud = root
	return root
