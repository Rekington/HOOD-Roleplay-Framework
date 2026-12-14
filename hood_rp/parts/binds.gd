extends Node
## HOOD RP keys: one place for every key the mod listens to. By Rekington. All rights reserved (private test build, see LICENSE).
## Design: docs/keys.md (J81, FiveM roleplay conventions, first person); research: docs/research/keybinds_redesign.md
## and keybinds_spec.md; first design: docs/research/voice_radio_admin.md part C section 2.
##
## At start each action in ACTIONS becomes a real InputMap action "hood_rp_<id>" (InputMap.add_action is allowed at
## run time; the game does the same for classic mods). Views ask `pressed(event, id)` or
## `event.is_action_pressed(&"hood_rp_<id>")` (or held(id) / active(id) for held keys) instead of reading key codes.
##
## A bind is a key or a mouse button (Mouse 3, Mouse 4, Mouse 5; left, right and the wheel are the game's). In code a
## bind is an int: a physical key code, or MOUSE + the button index. Some actions also have an alternative bind
## (ALTS): Mouse 4 talks nearby and Mouse 5 talks on the radio, next to V and Caps Lock.
##
## Keys are read from user://hood_mods/hood_rp/binds.json, a flat object of action -> key name as Godot spells it
## (OS.get_keycode_string) or "Mouse 4": {"hands_up": "J", "voice_ptt_alt": "Mouse 4", "voice_ptt_mode": "toggle"}.
## "hood_rp_<id>" works as a name too. Only keys that differ from the default are written (CHANGE, RESET ALL), so a
## player's own key survives an update and a moved default reaches everyone else. OLD_DEFAULTS: an entry equal to the
## default of an earlier version (a file written before DEFAULTS_VERSION) counts as "the default". Ids that are not
## in ACTIONS are ignored and kept in the file.
##
## Hold or toggle (MODES, bind options, not client settings): push to talk, radio, aim and lean can be held or
## toggled; the mode is saved as "<id>_mode". active(id) says whether a toggled or held key is on now. Aim is the
## game's right mouse: patches/aim_toggle.gd asks aim_held() (Player._update_gun_aim).
##
## The game's own keys (GAME_MOVES, J81): interact E to F; drag body and customise store F to C (they may share a key,
## both were F); the phone stays on PHONE_KEY. Moved once per player at start, never by editing game files: a key is
## only moved while it still sits on the game's old default, the file then records "_game_keys", and the game's
## settings are saved (GameConfig.save_settings). A key the player sets in the game's Controls afterwards wins.
##
## Context priority (PRIORITY, CONTEXT): open UI, then combat, then interact, then character, then job. claims(event)
## names the one action of ours that owns a press; pressed(event, id) is only true for that one, and while a game
## window has focus only "ui" actions answer. Clashes between our own keys are refused besides.
##
## Clashes: each key is checked against every game action (GameConfig.bind_conflicts, autoload/game_config.gd, which
## checks every bindable game action) and against our own actions. A key from the file that clashes logs one line and
## falls back to the default; a default that clashes (a player moved a game key onto it) is kept and shows red in
## the KEYS window. The check runs again each time the KEYS window opens (the game rechecks nothing when a player
## rebinds a game key onto ours). SHARES_GAME actions may share a game key: R to give up is only read while downed.
##
## RESERVED: keys kept for systems that are not built (lean, the vehicle menu, car keys). Listed greyed out, never
## bound, no behaviour. Lean: the game has no lean (docs/keys.md says what building one would take); lean left takes
## Q only once PHONE_KEY is off Q.
##
## The KEYS window (hood.ui.window, the game's own window, rows, text buttons and keycaps from
## InputHints.make_keycap): CHANGE waits for the next key or mouse button (Esc cancels), HOLD / TOGGLE flips the mode,
## RESET ALL goes back to the defaults, KEY GUIDE opens the key guide. The same list is drawn in the CONTROLS tab of
## the HOOD RP menu (F5, views/main_menu.gd, through build_keys) with a line under each key saying what it does.
## Mods can't add rows to the game's own Controls tab (GameConfig.BINDABLE is a const), so this is our own small store.
##
## The key guide (window hood_rp_key_guide): hood_rp/keys.json, the one source of the key table for new players. The
## Discord bot posts the same file (discord_bot/hood_bot/modules/maintenance/keyguide.py). Rows name our binds
## ({"bind"}), the game's actions ({"game"}) or plain keys ({"text"}); the window shows the player's real keys.
##
## F3 is the game's debug menu (the game action debug_menu), which only answers with Settings "Debug Tools" on
## (autoload/dev_tools.gd). main_menu may share it (SHARES_GAME_ACTION) if a player moves it there.
##
## For views: Engine.get_meta(&"hood_rp_binds") is this node.
##   action(id) -> StringName      key_text(id) -> String ("F5", "H", "Mouse 4")   alt_text(id) -> String ("" = none)
##   pressed(event, id) -> bool     held(id) -> bool   active(id) -> bool (hold or toggle)   mode(id) -> String
##   claims(event) -> String        aim_held() -> bool   key_of(id) / alt_of(id) -> int   reserved_key(id) -> int
##   build_keys(box, about)         draw the key list into box (about: id -> what the key does, shown under it)
##   open_guide()                   the key guide window      guide() -> Dictionary   keys.json as read
##   cancel_capture()               stop waiting for a new key      clear_alt(id)   take the alternative bind away
##   drawn: Array                   the ids drawn by the last build_keys or KEYS window (for the self-test)

const MOD := "hood_rp"
const FILE := "user://hood_mods/hood_rp/binds.json"
const PREFIX := "hood_rp_"
const WINDOW := &"hood_rp_keys"
const GUIDE_WINDOW := &"hood_rp_key_guide"
## A mouse button bind: MOUSE + MouseButton.
const MOUSE := 1 << 40
## Mouse buttons a bind may take (left, right and the wheel stay the game's).
const MOUSE_OK := {MOUSE_BUTTON_MIDDLE: "Mouse 3", MOUSE_BUTTON_XBUTTON1: "Mouse 4", MOUSE_BUTTON_XBUTTON2: "Mouse 5"}
## The game's phone key (its action toggle_phone). Stays Q until Rekington confirms its move (the research's pick: M,
## the map reached through the phone's Map app). Change it here only: the game key moves once (GAME_MOVES) and lean
## left takes Q as soon as this is off Q.
const PHONE_KEY := KEY_Q
## [id, default key, what the KEYS window calls it], in the order shown.
const ACTIONS := [
	["main_menu", KEY_F5, "HOOD RP menu (ME is its first page)"],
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
	["build_tilt", KEY_N, "Tilt what you build (hold, with the wheel)"],
]
## The alternative bind of an action (the second key cap on its row).
const ALTS := {"voice_ptt": MOUSE | MOUSE_BUTTON_XBUTTON1, "radio_ptt": MOUSE | MOUSE_BUTTON_XBUTTON2}
## Hold or toggle, per id (default "hold"). "aim" is the game's right mouse, "lean" both lean keys.
const MODES := ["voice_ptt", "radio_ptt", "aim", "lean"]
const MODE_LABELS := {"aim": "Aim a gun (the game's right mouse)", "lean": "Lean (Q and E, not built yet)"}
## Defaults bump: an entry equal to an old default is read as the default (it was written before only changed keys
## were saved). Version 2 (J81): the menu went F3 to F5; ME (F5), the miner coin key (C) and the kit key (K) went.
const DEFAULTS_VERSION := 2
const OLD_DEFAULTS := {"main_menu": ["F3"]}
## Context of each action; PRIORITY decides which one owns a press (first wins).
const PRIORITY := ["ui", "combat", "interact", "character", "job"]
const CONTEXT := {"main_menu": "ui", "quick": "ui", "id_card": "ui", "radio_menu": "ui", "report": "ui",
	"admin": "ui", "give_up": "combat", "case_open": "interact", "build_tilt": "character", "door_lock": "interact", "hands_up": "character",
	"voice_ptt": "character", "radio_ptt": "job"}
## The game's own keys we move once: [game action, its old default, ours]. PHONE_KEY == Q moves nothing.
const GAME_MOVES := [["interact", KEY_E, KEY_F], ["drag_body", KEY_F, KEY_C], ["customize_store", KEY_F, KEY_C],
	["toggle_phone", KEY_Q, PHONE_KEY]]
const GAME_KEYS_VERSION := 1
## Kept for systems that are not built: [id, key, what it will do]. Never bound; no behaviour.
const RESERVED := [
	["lean_left", KEY_Q, "Lean left (once the phone leaves Q)"],
	["lean_right", KEY_E, "Lean right"],
	["vehicle_menu", KEY_K, "Vehicle menu"],
	["engine", KEY_Y, "Engine on / off"],
	["seatbelt", KEY_B, "Seatbelt (in a car; B builds on foot)"],
	["cruise", KEY_G, "Cruise control (in a car; G drops on foot)"],
	["indicator_left", KEY_LEFT, "Indicator left"],
	["indicator_right", KEY_RIGHT, "Indicator right"],
	["horn", KEY_H, "Horn (in a car; today the left mouse)"],
	["siren", KEY_J, "Siren (today the right mouse in a car)"],
]
## May share a key with a game action (only read when the game's own use can't happen).
const SHARES_GAME := ["give_up"]
## May share a key with these game actions only (other game actions still clash). The debug menu only answers with
## Debug Tools on, and views/main_menu.gd then leaves the key to it.
const SHARES_GAME_ACTION := {"main_menu": ["debug_menu"]}
## Never a default: Steam overlay and screenshot, and keys Windows keeps (checked by the keys_table self-test).
const NEVER := [KEY_F12, KEY_META, KEY_TAB]

var hood
var net: Node
var _keys := {}               # id -> int bind now (key code or MOUSE + button)
var _alts := {}               # id -> int alternative bind (0 = none)
var _modes := {}              # id -> "hold" | "toggle"
var _latched := {}            # id -> bool, a toggled key that is on
var _aim_on := false          # the aim toggle is on
var _clash := {}              # id -> PackedStringArray of action names it clashes with
var file_clashes: Array = []  # [{id, key, with}] keys from binds.json refused at the last load (for the self-test)
var game_moved: Array = []    # game actions moved at this start (for the self-test)
var _box: VBoxContainer
var _window_box: VBoxContainer
var _guide_box: VBoxContainer
var _guide := {}
var _about := {}              # id -> what the key does, for the list being drawn ({} in the KEYS window)
var drawn: Array = []         # ids drawn in the last list
var _capturing := ""          # id (or id + "_alt") waiting for its new key in the KEYS window


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_binds", self)
	_move_game_keys()
	load_binds()
	_guide = _read_guide()
	hood.ui.window(WINDOW, "Keys", _build, {"width": 520, "on_open": _on_open,
		"on_close": func(_w: Node) -> void: _capturing = ""})
	hood.ui.window(GUIDE_WINDOW, "Key guide", _build_guide, {"width": 560, "on_open": _on_guide_open})


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_binds") and Engine.get_meta(&"hood_rp_binds") == self:
		Engine.remove_meta(&"hood_rp_binds")


# ------------------------------------------------------------------ for views

func action(id: String) -> StringName:
	return StringName(PREFIX + id)


## True when this event is a fresh press (not an echo) of the action, and the action owns the press (claims).
func pressed(event: InputEvent, id: String) -> bool:
	var a := action(id)
	if not InputMap.has_action(a) or not event.is_action_pressed(a) or event.is_echo():
		return false
	return claims(event) == id


## The one action of ours that owns this press by PRIORITY (then ACTIONS order); "" if none. While a game window
## has focus only "ui" actions may own it.
func claims(event: InputEvent) -> String:
	var ui_open := UIManager != null and not UIManager.gameplay_has_focus()
	var best := ""
	var best_rank := PRIORITY.size()
	for row: Array in ACTIONS:
		var id: String = row[0]
		var a := action(id)
		if not InputMap.has_action(a) or not event.is_action_pressed(a):
			continue
		var ctx := String(CONTEXT.get(id, "job"))
		if ui_open and ctx != "ui":
			continue
		var rank := PRIORITY.find(ctx)
		if rank < best_rank:
			best = id
			best_rank = rank
	return best


func held(id: String) -> bool:
	var a := action(id)
	return InputMap.has_action(a) and Input.is_action_pressed(a)


## A hold-or-toggle key is on: held (hold mode) or toggled on (toggle mode).
func active(id: String) -> bool:
	if mode(id) == "toggle":
		return bool(_latched.get(id, false))
	return held(id)


## The game's aim (right mouse with a gun drawn), held or toggled (patches/aim_toggle.gd).
func aim_held() -> bool:
	if mode("aim") == "toggle":
		return _aim_on
	return Input.is_action_pressed(&"alt_use_item")


func mode(id: String) -> String:
	return String(_modes.get(id, "hold"))


func set_mode(id: String, value: String) -> void:
	if not MODES.has(id) or not value in ["hold", "toggle"]:
		return
	_modes[id] = value
	_latched[id] = false
	if id == "aim":
		_aim_on = false
	_save()


## The key as the game writes it ("F5", "H", "Caps Lock", "Mouse 4").
func key_text(id: String) -> String:
	return _text_of(int(_keys.get(id, 0)))


func alt_text(id: String) -> String:
	var code := int(_alts.get(id, 0))
	return _text_of(code) if code != 0 else ""


func key_of(id: String) -> int:
	return int(_keys.get(id, KEY_NONE))


func alt_of(id: String) -> int:
	return int(_alts.get(id, 0))


## A RESERVED key (KEY_NONE for an unknown id, and for lean left while the phone is on Q).
func reserved_key(id: String) -> int:
	for row: Array in RESERVED:
		if row[0] == id:
			if id == "lean_left" and PHONE_KEY == KEY_Q:
				return KEY_NONE
			return int(row[1])
	return KEY_NONE


func clashes() -> Dictionary:
	return _clash.duplicate()


## keys.json as read at start ({} if missing or broken).
func guide() -> Dictionary:
	return _guide.duplicate(true)


func open_guide() -> void:
	hood.ui.open(GUIDE_WINDOW)


# ------------------------------------------------------------------ loading, checking, saving

## (Re)reads binds.json and binds every action.
func load_binds() -> void:
	var wanted := _read_file()
	var old_file := int(wanted.get("_defaults", 1)) < DEFAULTS_VERSION
	_keys.clear()
	_alts.clear()
	_clash.clear()
	file_clashes.clear()
	for id: String in MODES:
		var m := String(wanted.get(id + "_mode", "hold"))
		_modes[id] = m if m in ["hold", "toggle"] else "hold"
	for row: Array in ACTIONS:
		var id: String = row[0]
		_ensure(id)
		var code := _wanted_code(wanted, id, int(row[1]), old_file)
		var alt := _wanted_code(wanted, id + "_alt", int(ALTS.get(id, 0)), old_file) if ALTS.has(id) else 0
		_bind(id, code, alt)
	# clashes once every action is bound: a refused file key falls back to its default
	for row: Array in ACTIONS:
		var id: String = row[0]
		for slot: String in ["key", "alt"]:
			var code := int(_keys[id]) if slot == "key" else int(_alts.get(id, 0))
			var fallback := int(row[1]) if slot == "key" else int(ALTS.get(id, 0))
			if code == 0:
				continue
			var clash_with := conflicts(id, code)
			if code != fallback and not clash_with.is_empty():
				hood.log_info("binds.json: %s on %s clashes with %s, keeping %s" % [id, _name_of(code),
					", ".join(clash_with), _name_of(fallback)], MOD)
				file_clashes.append({"id": id, "key": _name_of(code), "with": Array(clash_with)})
				if slot == "key":
					_bind(id, fallback, int(_alts.get(id, 0)))
				else:
					_bind(id, int(_keys[id]), fallback)
	recheck()


func _wanted_code(wanted: Dictionary, name: String, fallback: int, old_file: bool) -> int:
	var key_name := String(wanted.get(name, wanted.get(PREFIX + name, "")))
	if key_name == "":
		return fallback
	if key_name.to_lower() == "none" and name.ends_with("_alt"):
		return 0   # the player cleared this alternative bind
	if old_file and (OLD_DEFAULTS.get(name, []) as Array).has(key_name):
		return fallback
	var code := code_from_name(key_name)
	if code == 0:
		hood.log_info("binds.json: unknown key '%s' for %s, using %s" % [key_name, name, _name_of(fallback)], MOD)
		return fallback
	return code


## Game actions and our own actions other than `id` already on `code`.
func conflicts(id: String, code: int) -> PackedStringArray:
	var out := PackedStringArray()
	if code == 0:
		return out
	if not SHARES_GAME.has(id) and GameConfig != null and GameConfig.has_method(&"bind_conflicts"):
		var shared: Array = SHARES_GAME_ACTION.get(id, [])
		for game_action: String in GameConfig.bind_conflicts(String(action(id)), _event(code)):
			if not shared.has(game_action):
				out.append(game_action)
	for other: String in _keys:
		if other == id:
			continue
		if int(_keys[other]) == code or int(_alts.get(other, 0)) == code:
			out.append(String(action(other)))
	return out


## Every clash again (a game key may have moved onto ours). Logs each new one.
func recheck() -> void:
	var before := _clash.duplicate()
	_clash.clear()
	for id: String in _keys:
		var clash_with := conflicts(id, int(_keys[id]))
		for other: String in conflicts(id, int(_alts.get(id, 0))):
			if not clash_with.has(other):
				clash_with.append(other)
		if clash_with.is_empty():
			continue
		_clash[id] = clash_with
		if not before.has(id) or before[id] != clash_with:
			hood.log_info("keys: %s on %s clashes with %s (change it in the HOOD RP menu, CONTROLS)" % [id,
				key_text(id), ", ".join(clash_with)], MOD)


## Bind `id` (its alternative when `alt`) to `code` and save, unless it clashes: then nothing changes and the
## clashing actions are returned.
func set_key(id: String, code: int, alt := false) -> PackedStringArray:
	if not _keys.has(id) or code == 0 or (alt and not ALTS.has(id)):
		return PackedStringArray(["unknown"])
	var clash_with := conflicts(id, code)
	if alt and int(_keys[id]) == code:
		clash_with.append(String(action(id)))
	elif not alt and int(_alts.get(id, 0)) == code:
		clash_with.append(String(action(id)))
	if not clash_with.is_empty():
		return clash_with
	if alt:
		_bind(id, int(_keys[id]), code)
	else:
		_bind(id, code, int(_alts.get(id, 0)))
	_save()
	recheck()
	return clash_with


## Takes the alternative bind of `id` away (CHANGE on it, then Backspace or Delete).
func clear_alt(id: String) -> void:
	if not ALTS.has(id) or not _keys.has(id):
		return
	_bind(id, int(_keys[id]), 0)
	_save()
	recheck()


func reset_all() -> void:
	for row: Array in ACTIONS:
		_bind(row[0], int(row[1]), int(ALTS.get(row[0], 0)))
	for id: String in MODES:
		_modes[id] = "hold"
	_latched.clear()
	_aim_on = false
	_save()
	recheck()


func _ensure(id: String) -> void:
	var a := action(id)
	if not InputMap.has_action(a):
		InputMap.add_action(a)


func _bind(id: String, code: int, alt: int) -> void:
	_ensure(id)
	var a := action(id)
	InputMap.action_erase_events(a)
	InputMap.action_add_event(a, _event(code))
	if alt != 0:
		InputMap.action_add_event(a, _event(alt))
	_keys[id] = code
	_alts[id] = alt


func _event(code: int) -> InputEvent:
	if code >= MOUSE:
		var m := InputEventMouseButton.new()
		m.button_index = (code - MOUSE) as MouseButton
		return m
	var e := InputEventKey.new()
	e.physical_keycode = code as Key
	return e


## "Mouse 4" or a key name as Godot spells it, as written to binds.json.
func _name_of(code: int) -> String:
	if code >= MOUSE:
		return String(MOUSE_OK.get(code - MOUSE, "Mouse %d" % (code - MOUSE)))
	return OS.get_keycode_string(code as Key)


## A name from binds.json ("F5", "Mouse 4", "Middle Mouse") to a bind; 0 if unknown.
static func code_from_name(key_name: String) -> int:
	var lower := key_name.strip_edges().to_lower()
	for button: int in MOUSE_OK:
		if lower == String(MOUSE_OK[button]).to_lower():
			return MOUSE | button
	if lower == "middle mouse":
		return MOUSE | MOUSE_BUTTON_MIDDLE
	return int(OS.find_keycode_from_string(key_name))


## As the game writes it (GameConfig.format_event: "Caps Lock", "Mouse 4").
func _text_of(code: int) -> String:
	if code == 0:
		return "?"
	if GameConfig != null and GameConfig.has_method(&"format_event"):
		return String(GameConfig.format_event(_event(code)))
	return _name_of(code)


func _read_file() -> Dictionary:
	if not FileAccess.file_exists(FILE):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if not parsed is Dictionary:
		hood.log_info("binds.json is not a JSON object: default keys", MOD)
		return {}
	return parsed


## Our keys into binds.json: only those that differ from the default; other entries in the file are kept.
func _save() -> void:
	var data := _read_file()
	for row: Array in ACTIONS:
		var id: String = row[0]
		for name: String in [id, id + "_alt"]:
			data.erase(PREFIX + name)
			data.erase(name)
		if int(_keys[id]) != int(row[1]):
			data[id] = _name_of(int(_keys[id]))
		if ALTS.has(id) and int(_alts.get(id, 0)) != int(ALTS[id]):
			var alt := int(_alts.get(id, 0))
			data[id + "_alt"] = _name_of(alt) if alt != 0 else "None"
	for id: String in MODES:
		data.erase(id + "_mode")
		if mode(id) != "hold":
			data[id + "_mode"] = mode(id)
	data["_defaults"] = DEFAULTS_VERSION
	_write_file(data)


func _write_file(data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(FILE.get_base_dir())
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f == null:
		hood.ui.toast("Could not save your keys.", 2)
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


## GAME_MOVES once per player: a game action still on its old default moves to ours (pad binds stay), then the game
## saves its settings and binds.json records "_game_keys". Later changes in the game's Controls win.
func _move_game_keys() -> void:
	game_moved.clear()
	var data := _read_file()
	if int(data.get("_game_keys", 0)) >= GAME_KEYS_VERSION:
		return
	for move: Array in GAME_MOVES:
		var game_action := StringName(move[0])
		var from := int(move[1])
		var to := int(move[2])
		if from == to or not InputMap.has_action(game_action):
			continue
		var keys: Array = []
		for e: InputEvent in InputMap.action_get_events(game_action):
			if e is InputEventKey or e is InputEventMouseButton:
				keys.append(e)
		if keys.size() != 1 or not keys[0] is InputEventKey:
			continue
		var k := keys[0] as InputEventKey
		var code := int(k.physical_keycode) if k.physical_keycode != KEY_NONE else int(k.keycode)
		if code != from:
			continue   # the player's own key: leave it
		InputMap.action_erase_event(game_action, k)
		var e := InputEventKey.new()
		e.physical_keycode = to as Key
		InputMap.action_add_event(game_action, e)
		game_moved.append(String(game_action))
	if not game_moved.is_empty():
		hood.log_info("keys: moved the game's %s to their HOOD RP defaults (interact F, drag body and customise C)"
			% ", ".join(PackedStringArray(game_moved)), MOD)
		if GameConfig != null and GameConfig.has_method(&"save_settings"):
			GameConfig.save_settings()
	data["_game_keys"] = GAME_KEYS_VERSION
	_write_file(data)


func _label_of(action_name: String) -> String:
	if action_name.begins_with(PREFIX):
		for row: Array in ACTIONS:
			if PREFIX + String(row[0]) == action_name:
				return hood.t(String(row[2]))
	if GameConfig != null and GameConfig.has_method(&"bind_label"):
		return String(GameConfig.bind_label(action_name))
	return action_name


# ------------------------------------------------------------------ hold or toggle

func _input(event: InputEvent) -> void:
	if _capturing != "":
		_capture(event)
		return
	if not event.is_pressed() or event.is_echo():
		return
	for id: String in ["voice_ptt", "radio_ptt"]:
		if mode(id) == "toggle" and InputMap.has_action(action(id)) and event.is_action_pressed(action(id)) \
				and _typing_free():
			_latched[id] = not bool(_latched.get(id, false))
	if mode("aim") == "toggle" and InputMap.has_action(&"alt_use_item") and event.is_action_pressed(&"alt_use_item"):
		_aim_on = not _aim_on and _gun_drawn()


func _process(_delta: float) -> void:
	if _aim_on and not _gun_drawn():
		_aim_on = false


func _gun_drawn() -> bool:
	if UIManager == null or not UIManager.gameplay_has_focus():
		return false
	var me: Variant = UIManager.local_player
	if not me is Player or not is_instance_valid(me):
		return false
	var p := me as Player
	if p.is_in_vehicle():
		return false
	var item: ItemData = p.drawn_weapon()
	return item != null and item.is_gun()


func _typing_free() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return false
	if UIManager != null and UIManager.is_chat_composing():
		return false
	var keys = Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null
	return not (keys != null and keys.has_method(&"typing") and bool(keys.typing()))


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
	var intro := _label(hood.t("Press CHANGE, then the new key or mouse button (Mouse 3, 4 or 5). Esc cancels; Backspace takes a second key away. Red: the key is also used by something else."),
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
	rows.add_child(_mode_row("aim", "alt_use_item"))
	_box.add_child(hood.ui.rule())
	_box.add_child(_label(hood.t("NOT BUILT YET: KEYS KEPT FOR LATER"), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	var later := VBoxContainer.new()
	later.add_theme_constant_override("separation", 4)
	_box.add_child(later)
	later.add_child(_mode_row("lean", ""))
	for row: Array in RESERVED:
		later.add_child(_reserved_row(row))
	_box.add_child(hood.ui.rule())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	foot.add_child(_text_button(hood.t("RESET ALL"), func() -> void:
		_capturing = ""
		reset_all()
		_refresh()))
	foot.add_child(_text_button(hood.t("KEY GUIDE"), open_guide))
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
	_slot(h, id, false)
	if ALTS.has(id):
		_slot(h, id, true)
	if MODES.has(id):
		h.add_child(_mode_button(id))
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


## A key cap and its CHANGE (the alternative bind when `alt`).
func _slot(h: HBoxContainer, id: String, alt: bool) -> void:
	var wait_id := id + ("_alt" if alt else "")
	if _capturing == wait_id:
		var wait := _label(hood.t("PRESS A KEY"), UITheme.FONT_MD, UITheme.ACCENT_BRIGHT, true)
		wait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(wait)
		return
	var cap_text := (alt_text(id) if alt_text(id) != "" else "-") if alt else String(action(id))
	var cap: Control = InputHints.make_keycap(cap_text, UITheme.FONT_MD)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(cap)
	h.add_child(_text_button(hood.t("CHANGE"), func() -> void:
		_capturing = wait_id
		_refresh()))


## A mode only row: aim on the game's right mouse, lean (not built).
func _mode_row(id: String, game_action: String) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var name_label := _label(hood.t(String(MODE_LABELS.get(id, id))), UITheme.FONT_MD,
		UITheme.TEXT if game_action != "" else UITheme.TEXT_DIM, true)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(name_label)
	if game_action != "":
		var cap: Control = InputHints.make_keycap(game_action, UITheme.FONT_MD)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(cap)
	h.add_child(_mode_button(id))
	return h


func _mode_button(id: String) -> Button:
	return _text_button(hood.t("TOGGLE") if mode(id) == "toggle" else hood.t("HOLD"), func() -> void:
		set_mode(id, "hold" if mode(id) == "toggle" else "toggle")
		_refresh())


func _reserved_row(row: Array) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var name_label := _label(hood.t(String(row[2])), UITheme.FONT_SM, UITheme.TEXT_DIM)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(name_label)
	var code := reserved_key(String(row[0]))
	var cap: Control = InputHints.make_keycap(_text_of(code) if code != KEY_NONE else "-", UITheme.FONT_SM)
	cap.modulate.a = 0.5
	h.add_child(cap)
	return h


func _capture(event: InputEvent) -> void:
	var code := 0
	var key := event as InputEventKey
	var mouse := event as InputEventMouseButton
	if key != null:
		if not key.pressed or key.echo:
			return
		if key.physical_keycode == KEY_ESCAPE or key.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_capturing = ""
			_refresh()
			return
		code = int(key.physical_keycode) if key.physical_keycode != KEY_NONE else int(key.keycode)
		if _capturing.ends_with("_alt") and code in [KEY_BACKSPACE, KEY_DELETE]:
			get_viewport().set_input_as_handled()
			var cleared := _capturing.trim_suffix("_alt")
			_capturing = ""
			clear_alt(cleared)
			hood.log_info("keys: %s_alt cleared" % cleared, MOD)
			_refresh()
			return
	elif mouse != null:
		if not mouse.pressed or not MOUSE_OK.has(int(mouse.button_index)):
			return   # left, right and the wheel stay the game's (and the CHANGE click itself)
		code = MOUSE | int(mouse.button_index)
	else:
		return
	get_viewport().set_input_as_handled()
	var wait_id := _capturing
	_capturing = ""
	var alt := wait_id.ends_with("_alt") and ALTS.has(wait_id.trim_suffix("_alt"))
	var id := wait_id.trim_suffix("_alt") if alt else wait_id
	var clash_with := set_key(id, code, alt)
	if not clash_with.is_empty():
		var names := PackedStringArray()
		for other: String in clash_with:
			names.append(_label_of(other))
		hood.ui.toast(hood.t("%s is already used by %s.") % [_text_of(code), ", ".join(names)], 2)
	else:
		hood.log_info("keys: %s now on %s" % [wait_id, _name_of(code)], MOD)
	_refresh()


# ------------------------------------------------------------------ the key guide (hood_rp/keys.json)

func _build_guide(box: VBoxContainer, _w: Node) -> void:
	_guide_box = box


func _on_guide_open(_w: Node) -> void:
	_draw_guide()


func _guide_path() -> String:
	return (get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("keys.json")


func _read_guide() -> Dictionary:
	var path := _guide_path()
	if not FileAccess.file_exists(path):
		hood.log_info("keys.json is missing: no key guide", MOD)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## The key a guide row shows now: our bind's or the game action's real key, else the row's own text.
func guide_key(row: Dictionary) -> String:
	if row.has("bind"):
		var id := String(row["bind"])
		if _keys.has(id):
			var alt := alt_text(id)
			return key_text(id) + (" / " + alt if alt != "" else "")
	if row.has("game") and GameConfig != null and GameConfig.has_method(&"action_event"):
		var e: Variant = GameConfig.action_event(String(row["game"]))
		if e != null:
			return String(GameConfig.format_event(e))
	return String(row.get("key", "?"))


func _draw_guide() -> void:
	if not is_instance_valid(_guide_box):
		return
	for child in _guide_box.get_children():
		_guide_box.remove_child(child)
		child.queue_free()
	if _guide.is_empty():
		_guide_box.add_child(_label(hood.t("The key guide is not loaded."), UITheme.FONT_MD, UITheme.ERROR))
		return
	var intro := _label(hood.t(String(_guide.get("intro", ""))), UITheme.FONT_SM, UITheme.TEXT_DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.custom_minimum_size = Vector2(500, 0)
	_guide_box.add_child(intro)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_guide_box.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for section: Variant in _guide.get("sections", []):
		if not section is Dictionary:
			continue
		list.add_child(_label(hood.t(String(section.get("title", ""))).to_upper(), UITheme.FONT_MD,
			UITheme.ACCENT_BRIGHT, true))
		for row: Variant in section.get("rows", []):
			if not row is Dictionary:
				continue
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 12)
			var cap: Control = InputHints.make_keycap(guide_key(row), UITheme.FONT_SM)
			cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if row.has("reserved"):
				cap.modulate.a = 0.5
			h.add_child(cap)
			var what := _label(hood.t(String(row.get("what", ""))), UITheme.FONT_SM, UITheme.TEXT)
			what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(what)
			list.add_child(h)
	_guide_box.add_child(hood.ui.rule())
	_guide_box.add_child(_label(hood.t("Change your keys in the HOOD RP menu, CONTROLS. Esc closes"), UITheme.FONT_SM,
		UITheme.TEXT_MUTED))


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
