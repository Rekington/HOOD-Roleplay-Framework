extends Node
## HOOD RP keys: one place for every key the mod listens to. By Rekington. All rights reserved (private test build, see LICENSE).
## Design: docs/research/voice_radio_admin.md part C section 2.
##
## At start each action in ACTIONS becomes a real InputMap action "hood_rp_<id>" (InputMap.add_action is allowed at
## run time; the game does the same for classic mods). Views ask `event.is_action_pressed(&"hood_rp_<id>")` (or
## Input.is_action_pressed for held keys) instead of reading key codes.
##
## Keys are read from user://hood_mods/hood_rp/binds.json, a flat object of action -> key name as Godot spells it
## (OS.get_keycode_string): {"hands_up": "J", "give_up": "T"}. "hood_rp_<id>" works as a name too. Anything not in
## the file keeps its default. Ids that are not in ACTIONS are ignored and kept in the file. The file is only
## written when the player changes a key in the KEYS window.
##
## Clashes: each key is checked against every game action (GameConfig.bind_conflicts, autoload/game_config.gd, which
## checks every bindable game action) and against our own actions. A key from the file that clashes logs one line and
## falls back to the default; a default that clashes (a player moved a game key onto it) is kept and shows red in
## the KEYS window. The check runs again each time the KEYS window opens (the game rechecks nothing when a player
## rebinds a game key onto ours). SHARES_GAME actions may share a game key: R to give up is only read while downed.
##
## The KEYS window (hood.ui.window, the game's own window, rows, text buttons and keycaps from
## InputHints.make_keycap): CHANGE waits for the next key (Esc cancels), RESET ALL goes back to the defaults. The
## same list is drawn in the CONTROLS tab of the HOOD RP menu (F3, views/main_menu.gd, through build_keys) with a line
## under each key saying what it does; the KEYS window stays for anything that opens it by id. Mods can't add rows to
## the game's own Controls tab (GameConfig.BINDABLE is a const), so this is our own small store.
##
## F3 is also the game's debug menu (the game action debug_menu), which only answers with Settings "Debug Tools" on
## (autoload/dev_tools.gd). main_menu may share it (SHARES_GAME_ACTION): views/main_menu.gd leaves F3 to the debug
## menu while Debug Tools are on.
##
## For views: Engine.get_meta(&"hood_rp_binds") is this node.
##   action(id) -> StringName      key_text(id) -> String ("F5", "H")
##   pressed(event, id) -> bool     held(id) -> bool
##   build_keys(box, about)         draw the key list into box (about: id -> what the key does, shown under it)
##   cancel_capture()               stop waiting for a new key
##   drawn: Array                   the ids drawn by the last build_keys or KEYS window (for the self-test)

const MOD := "hood_rp"
const FILE := "user://hood_mods/hood_rp/binds.json"
const PREFIX := "hood_rp_"
const WINDOW := &"hood_rp_keys"
## [id, default key, what the KEYS window calls it], in the order shown.
const ACTIONS := [
	["main_menu", KEY_F3, "HOOD RP menu"],
	["interact", KEY_F5, "HOOD RP menu: ME"],
	["quick", KEY_Z, "Quick menu (hold)"],
	["id_card", KEY_F7, "ID card"],
	["hands_up", KEY_H, "Hands up (tap) / surrender (hold) / struggle (mash)"],
	["door_lock", KEY_L, "Lock / unlock your door"],
	["give_up", KEY_R, "Give up while down (hold)"],
	["radio_menu", KEY_F2, "Radio menu"],
	["voice_ptt", KEY_V, "Voice: push to talk"],
	["radio_ptt", KEY_CAPSLOCK, "Radio: push to talk"],
	["report", KEY_F8, "Report a problem"],
	["admin", KEY_F9, "Admin menu (staff only)"],
	["case_open", KEY_O, "Open a cargo case"],
	["miner_coin", KEY_C, "Change the coin a crypto miner mines"],
	["kit", KEY_K, "Kit up / put your gear away"],
]
## May share a key with a game action (only read when the game's own use can't happen).
const SHARES_GAME := ["give_up"]
## May share a key with these game actions only (other game actions still clash). The debug menu only answers with
## Debug Tools on, and views/main_menu.gd then leaves the key to it.
const SHARES_GAME_ACTION := {"main_menu": ["debug_menu"]}

var hood
var net: Node
var _keys := {}               # id -> Key now bound
var _clash := {}              # id -> PackedStringArray of action names it clashes with
var file_clashes: Array = []  # [{id, key, with}] keys from binds.json refused at the last load (for the self-test)
var _box: VBoxContainer
var _window_box: VBoxContainer
var _about := {}              # id -> what the key does, for the list being drawn ({} in the KEYS window)
var drawn: Array = []         # ids drawn in the last list
var _capturing := ""          # id waiting for its new key in the KEYS window


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_binds", self)
	load_binds()
	hood.ui.window(WINDOW, "Keys", _build, {"width": 480, "on_open": _on_open,
		"on_close": func(_w: Node) -> void: _capturing = ""})


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_binds") and Engine.get_meta(&"hood_rp_binds") == self:
		Engine.remove_meta(&"hood_rp_binds")


# ------------------------------------------------------------------ for views

func action(id: String) -> StringName:
	return StringName(PREFIX + id)


## True when this event is a fresh press (not an echo) of the action.
func pressed(event: InputEvent, id: String) -> bool:
	var a := action(id)
	return InputMap.has_action(a) and event.is_action_pressed(a)


func held(id: String) -> bool:
	var a := action(id)
	return InputMap.has_action(a) and Input.is_action_pressed(a)


## The key as the game writes it ("F5", "H", "Caps Lock").
func key_text(id: String) -> String:
	var key: Key = _keys.get(id, KEY_NONE)
	if key == KEY_NONE:
		return "?"
	if GameConfig != null and GameConfig.has_method(&"format_event"):
		return String(GameConfig.format_event(_event(key)))
	return OS.get_keycode_string(key)


func key_of(id: String) -> Key:
	return _keys.get(id, KEY_NONE)


func clashes() -> Dictionary:
	return _clash.duplicate()


# ------------------------------------------------------------------ loading, checking, saving

## (Re)reads binds.json and binds every action.
func load_binds() -> void:
	var wanted := _read_file()
	_keys.clear()
	_clash.clear()
	file_clashes.clear()
	for row: Array in ACTIONS:
		var id: String = row[0]
		var fallback: Key = row[1]
		_ensure(id)
		var key := fallback
		var key_name := String(wanted.get(id, wanted.get(PREFIX + id, "")))
		if key_name != "":
			var code := OS.find_keycode_from_string(key_name)
			if code == KEY_NONE:
				hood.log_info("binds.json: unknown key '%s' for %s, using %s" % [key_name, id, OS.get_keycode_string(fallback)], MOD)
			else:
				key = code
		var clash_with := conflicts(id, key)
		if key != fallback and not clash_with.is_empty():
			hood.log_info("binds.json: %s on %s clashes with %s, keeping %s" % [id, OS.get_keycode_string(key),
				", ".join(clash_with), OS.get_keycode_string(fallback)], MOD)
			file_clashes.append({"id": id, "key": OS.get_keycode_string(key), "with": Array(clash_with)})
			key = fallback
			clash_with = conflicts(id, key)
		_bind(id, key)
		if not clash_with.is_empty():
			_clash[id] = clash_with
			hood.log_info("keys: %s on %s clashes with %s (change it in F3 > CONTROLS)" % [id,
				OS.get_keycode_string(key), ", ".join(clash_with)], MOD)


## Game actions and our own actions other than `id` already on `key`.
func conflicts(id: String, key: Key) -> PackedStringArray:
	var out := PackedStringArray()
	if key == KEY_NONE:
		return out
	if not SHARES_GAME.has(id) and GameConfig != null and GameConfig.has_method(&"bind_conflicts"):
		var shared: Array = SHARES_GAME_ACTION.get(id, [])
		for game_action: String in GameConfig.bind_conflicts(String(action(id)), _event(key)):
			if not shared.has(game_action):
				out.append(game_action)
	for other: String in _keys:
		if other != id and _keys[other] == key:
			out.append(String(action(other)))
	return out


## Every clash again (a game key may have moved onto ours). Logs each new one.
func recheck() -> void:
	var before := _clash.duplicate()
	_clash.clear()
	for id: String in _keys:
		var clash_with := conflicts(id, _keys[id])
		if clash_with.is_empty():
			continue
		_clash[id] = clash_with
		if not before.has(id) or before[id] != clash_with:
			hood.log_info("keys: %s on %s clashes with %s" % [id, OS.get_keycode_string(_keys[id]), ", ".join(clash_with)], MOD)


## Bind `id` to `key` and save, unless it clashes: then nothing changes and the clashing actions are returned.
func set_key(id: String, key: Key) -> PackedStringArray:
	if not _keys.has(id) or key == KEY_NONE:
		return PackedStringArray(["unknown"])
	var clash_with := conflicts(id, key)
	if not clash_with.is_empty():
		return clash_with
	_bind(id, key)
	_save()
	recheck()
	return clash_with


func reset_all() -> void:
	for row: Array in ACTIONS:
		_bind(row[0], row[1])
	_save()
	recheck()


func _ensure(id: String) -> void:
	var a := action(id)
	if not InputMap.has_action(a):
		InputMap.add_action(a)


func _bind(id: String, key: Key) -> void:
	_ensure(id)
	var a := action(id)
	InputMap.action_erase_events(a)
	InputMap.action_add_event(a, _event(key))
	_keys[id] = key


func _event(key: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = key
	return e


func _read_file() -> Dictionary:
	if not FileAccess.file_exists(FILE):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if not parsed is Dictionary:
		hood.log_info("binds.json is not a JSON object: default keys", MOD)
		return {}
	return parsed


## Our keys into binds.json; other entries in the file are kept.
func _save() -> void:
	var data := _read_file()
	for row: Array in ACTIONS:
		var id: String = row[0]
		data.erase(PREFIX + id)
		data[id] = OS.get_keycode_string(_keys[id])
	DirAccess.make_dir_recursive_absolute(FILE.get_base_dir())
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f == null:
		hood.ui.toast("Could not save your keys.", 2)
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


func _label_of(action_name: String) -> String:
	if action_name.begins_with(PREFIX):
		for row: Array in ACTIONS:
			if PREFIX + String(row[0]) == action_name:
				return hood.t(String(row[2]))
	if GameConfig != null and GameConfig.has_method(&"bind_label"):
		return String(GameConfig.bind_label(action_name))
	return action_name


# ------------------------------------------------------------------ the KEYS window

## Draws the key list into `box` (the HOOD RP menu's CONTROLS tab). `about`: id -> what the key does.
func build_keys(box: VBoxContainer, about: Dictionary = {}) -> void:
	_box = box
	_about = about
	_capturing = ""
	recheck()
	_refresh()


func cancel_capture() -> void:
	_capturing = ""


func _build(box: VBoxContainer, _w: Node) -> void:
	_window_box = box


func _on_open(_w: Node) -> void:
	build_keys(_window_box)


func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	var intro := _label(hood.t("Press CHANGE, then the new key. Esc cancels. Red: the key is also used by something else."),
		UITheme.FONT_SM, UITheme.TEXT_DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(420, 0)
	_box.add_child(intro)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	_box.add_child(rows)
	drawn.clear()
	for row: Array in ACTIONS:
		rows.add_child(_row(row))
		drawn.append(String(row[0]))
	_box.add_child(hood.ui.rule())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	foot.add_child(_text_button(hood.t("RESET ALL"), func() -> void:
		_capturing = ""
		reset_all()
		_refresh()))
	var hint := _label(hood.t("Esc closes"), UITheme.FONT_SM, UITheme.TEXT_MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	foot.add_child(hint)
	_box.add_child(foot)


func _row(row: Array) -> Control:
	var id: String = row[0]
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var red := _clash.has(id)
	var name_label := _label(hood.t(String(row[2])), UITheme.FONT_MD, UITheme.ERROR if red else UITheme.TEXT, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(name_label)
	if _capturing == id:
		var wait := _label(hood.t("PRESS A KEY"), UITheme.FONT_MD, UITheme.ACCENT_BRIGHT, true)
		wait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(wait)
	else:
		var cap: Control = InputHints.make_keycap(String(action(id)), UITheme.FONT_MD)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(cap)
		h.add_child(_text_button(hood.t("CHANGE"), func() -> void:
			_capturing = id
			_refresh()))
	v.add_child(h)
	if _about.has(id):
		var about := _label(hood.t(String(_about[id])), UITheme.FONT_SM, UITheme.TEXT_DIM)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.custom_minimum_size = Vector2(420, 0)
		v.add_child(about)
	if red:
		var names := PackedStringArray()
		for other: String in _clash[id]:
			names.append(_label_of(other))
		var also: String = hood.t("Also used by: %s") % ", ".join(names)
		v.add_child(_label(also, UITheme.FONT_SM, UITheme.ERROR))
	return v


func _input(event: InputEvent) -> void:
	if _capturing == "":
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	get_viewport().set_input_as_handled()
	var id := _capturing
	_capturing = ""
	if key.physical_keycode == KEY_ESCAPE or key.keycode == KEY_ESCAPE:
		_refresh()
		return
	var code: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	var clash_with := set_key(id, code)
	if not clash_with.is_empty():
		var names := PackedStringArray()
		for other: String in clash_with:
			names.append(_label_of(other))
		hood.ui.toast(hood.t("%s is already used by %s.") % [OS.get_keycode_string(code), ", ".join(names)], 2)
	else:
		hood.log_info("keys: %s now on %s" % [id, OS.get_keycode_string(code)], MOD)
	_refresh()


func _text_button(text: String, on_press: Callable) -> Button:
	var b := JuicyButton.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UITheme.apply_text_button(b, UITheme.FONT_MD)
	b.add_theme_stylebox_override("focus", UITheme.empty())
	b.pressed.connect(on_press)
	return b


func _label(text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
