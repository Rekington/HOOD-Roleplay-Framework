extends Node
## Hands up, client side (RELEASE.md R4; server: hood_rp_server modules/hands_up.gd; docs/robbery.md). Shows and
## asks; the server decides whose hands are up.
##
## - Key H sends hands {up}. (The old HANDS UP / HANDS DOWN row in F5 is gone: views/interact.gd refuses "hands_up"
##   in MOVED_OUT, so _register_menu adds nothing.) The key is the InputMap action hood_rp_hands_up
##   (parts/binds.gd): change it in the F5 menu's CONTROLS tab, or in
##   user://hood_mods/hood_rp/binds.json: {"hands_up": "J"} (a key name as Godot spells it).
## - The server shares `hands_up` {"<peer id>": true}. Every frame, for each of those players, this sets the game's
##   own `hands_up` clip (Npc.HANDS_UP_CLIP, the held-up shopkeeper's) on that body's arm layer only, so the legs
##   still stand, walk or crouch with the game's own locomotion. When the entry goes, the game's own overlay sync puts
##   the arms back (gun hold, smoking or nothing). Late joiners get the table like everyone else. No patch: the game's
##   CharacterVisual only resets the arm layer when something changes, and this runs after it every frame.
## - Hands up means you give up: you can only WALK (v0.2.104; moving, a car or the phone no longer lower the hands, they
##   stay up until you tap H again, go down or are cuffed). On your own game, while the server lists you in
##   `hands_up` (and not in `surrendered`, which freezes everything), the game's actions in WALK_ONLY are swallowed
##   and let go every frame: sprint, jump, crouch, weapons, items, the hotbar, the phone (an open phone closes). The
##   server holsters your weapon, refuses car seats and puts a run back (hood_rp_server modules/hands_up.gd).
## - Surrender (docs/robbery.md "Surrender"): a tap of H (shorter than HOLD_SECONDS) is hands up / down as above;
##   holding H for HOLD_SECONDS sends hands {surrender: true}, holding it again sends {surrender: false}. While the
##   server lists you in `surrendered`, your own game is frozen: the game's actions in FROZEN (moving, jumping,
##   crouching, E, items, weapons, the inventory, the hotbar, the phone, building, car keys) and our keys in
##   FROZEN_OURS are swallowed and released every frame, and an open phone or inventory closes. Looking around, the
##   camera, text chat, voice and radio still work. Your body crouches (Player.crouch_hold, the same crouch the
##   pickpocket window uses, so everyone sees it through the game's own movement state) with the hands_up arms: the
##   game has no kneel clip. A tap of H while surrendered is refused by the server ("hold H to stop"). The first
##   time, a hint says how to stop (remembered in HINT_FILE). The server holds you in place whatever this file does.
##
## Game pieces used: the "player" group, Player.peer_id and Player.character (player/player.gd); CharacterVisual
## _ctl, _ensure_clip(name), _sync_overlay() (characters/character_visual.gd); AnimGraph.is_built,
## set_upper_clip(clip, torso_too), arms_goal, torso_goal (characters/character_anim_tree.gd); Npc.HANDS_UP_CLIP
## (npc/npc.gd); UIManager.is_chat_composing / gameplay_has_focus / local_player / find_window
## (autoload/ui_manager.gd); Player.crouch_hold (player/player.gd); JuicyWindow.is_open / close (ui/juicy_window.gd);
## the input actions of autoload/game_config.gd DEFAULT_KEYS / DEFAULT_MOUSE / DEFAULT_PAD; Pad.sprint_latched
## (autoload/pad_input.gd).

const SHARE_KEY := "hands_up"
const SURRENDER_KEY := "surrendered"   # {"<peer id>": true}: held in place by the server (hold H)
const CUFFED_KEY := "cuffed"   # cuffed players keep the same pose (docs/cuffs.md)
const ACTION := &"hood_rp_hands_up"   # H by default (parts/binds.gd)
const HOLD_SECONDS := 1.0      # holding H this long surrenders (or stops surrendering); shorter is a tap
const HINT_FILE := "user://hood_mods/hood_rp/hints.json"
## The game's actions a surrendered player can't use (autoload/game_config.gd). Looking (mouse, look_* on a pad),
## ui_pause, toggle_camera, toggle_chat, toggle_hud and debug_menu stay.
const FROZEN := [&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"sprint", &"crouch",
	&"interact", &"reload", &"toggle_inventory", &"toggle_phone", &"holster_weapon", &"drag_body",
	&"customize_store", &"car_radio", &"car_flip", &"car_unstuck", &"drop_item", &"toggle_build", &"build_rotate",
	&"build_destroy_mode", &"toggle_map", &"hotbar_1", &"hotbar_2", &"hotbar_3", &"hotbar_4", &"hotbar_5",
	&"hotbar_6", &"use_item", &"alt_use_item", &"skate_flip", &"ping", &"hotbar_next", &"hotbar_prev",
	&"car_radio_next", &"car_radio_prev", &"drive_gas", &"drive_brake"]
## Our own keys (parts/binds.gd) that go quiet too, the Z ring and lean with them (J98). Voice, radio, hands up, the
## F5 menu, report and admin stay.
const FROZEN_OURS := [&"hood_rp_quick", &"hood_rp_lean_left", &"hood_rp_lean_right", &"hood_rp_id_card", &"hood_rp_door_lock",
	&"hood_rp_case_open", &"hood_rp_case_send", &"hood_rp_phone_search"]
## The game's actions that go quiet while your hands are up (walk only, no weapons, items or phone). Moving, looking,
## E (doors; the server refuses car seats) and the camera stay.
const WALK_ONLY := [&"sprint", &"jump", &"crouch", &"reload", &"toggle_phone", &"hood_rp_phone_search", &"holster_weapon", &"drag_body",
	&"use_item", &"alt_use_item", &"drop_item", &"toggle_build", &"build_rotate", &"build_destroy_mode", &"hotbar_1",
	&"hotbar_2", &"hotbar_3", &"hotbar_4", &"hotbar_5", &"hotbar_6", &"hotbar_next", &"hotbar_prev", &"skate_flip"]
const CLOSE_WINDOWS := [&"phone", &"inventory"]

var hood
var net: Node
var _table := {}               # "<peer id>" -> true, from the server
var _cuffed := {}              # "<peer id>" -> true: cuffed players (hood_rp_server modules/cuffs.gd), posed the same way
var _posed := {}               # character instance id -> weakref(CharacterVisual) we set the arms of
var _clips := {}               # character instance id -> the clip name _ensure_clip gave it
var _menu_up := false          # what the old F5 entry said (interact.gd refuses it now)
var _surrendered := {}         # "<peer id>" -> true, from the server
var _hold := -1.0              # seconds H has been held, -1 = not held
var _hold_fired := false       # this press already sent a surrender request (no tap on release)
var _crouched: WeakRef = null  # the body we set crouch_hold on
var _hinted := false           # the "hold H again" hint was shown (HINT_FILE)
var _frozen: Array = FROZEN + FROZEN_OURS


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	process_priority = 100     # after the players and their bodies have done their own animation for the frame
	process_physics_priority = -1000   # the freeze lets go of held actions before the player reads them
	_hinted = _read_hinted()
	net.shared_changed.connect(func(key: String, value: Variant) -> void:
		if key == SHARE_KEY:
			_table = value if value is Dictionary else {}
			_update_menu()
		elif key == SURRENDER_KEY:
			var was := is_surrendered(multiplayer.get_unique_id())
			_surrendered = value if value is Dictionary else {}
			_on_surrender_table(was)
		elif key == CUFFED_KEY:
			_cuffed = value if value is Dictionary else {})
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_table = {}
			_cuffed = {}
			_surrendered = {}
			_hold = -1.0
			_uncrouch()
			_release_all())
	_register_menu.call_deferred()   # views/interact.gd loads after this file


## Are this player's hands up (as the server last shared)?
func is_up(peer: int) -> bool:
	return net.active and _table.has(str(peer))


## Has this player surrendered (as the server last shared)?
func is_surrendered(peer: int) -> bool:
	return net.active and _surrendered.has(str(peer))


## Ask the server to raise or lower your hands.
func toggle() -> void:
	var up := not is_up(multiplayer.get_unique_id())
	if net.request("hands", {"up": up}):
		hood.log_info("hands sent: %s" % ("up" if up else "down"), "hood_rp")


## Ask the server to surrender (on) or to stop surrendering (off). What holding H sends.
func surrender(on: bool) -> void:
	if net.request("hands", {"surrender": on}):
		hood.log_info("surrender sent: %s" % ("on" if on else "off"), "hood_rp")


# ------------------------------------------------------------------ the key and the menu

## A press starts the hold; a release before HOLD_SECONDS is a tap (hands up / down); _process fires the hold.
func _unhandled_input(event: InputEvent) -> void:
	if not net.active or not InputMap.has_action(ACTION) or not event.is_action(ACTION) or event.is_echo():
		return
	if event.is_pressed():
		if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus() or _phone_typing():
			return
		get_viewport().set_input_as_handled()
		_hold = 0.0
		_hold_fired = false
		return
	if _hold < 0.0:
		return
	get_viewport().set_input_as_handled()
	var tap := not _hold_fired
	_hold = -1.0
	_hold_fired = false
	if tap:
		toggle()


func _tick_hold(delta: float) -> void:
	if _hold < 0.0 or _hold_fired:
		return
	if not Input.is_action_pressed(ACTION) or UIManager.is_chat_composing() or not UIManager.gameplay_has_focus():
		_hold = -1.0   # let go somewhere we did not see the release (chat, a window): neither tap nor hold
		return
	_hold += delta
	if _hold >= HOLD_SECONDS:
		_hold_fired = true
		surrender(not is_surrendered(multiplayer.get_unique_id()))


func _phone_typing() -> bool:
	var keys = Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null
	return keys != null and keys.has_method(&"typing") and bool(keys.typing())


func _register_menu() -> void:
	var menu = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu == null or not menu.has_method(&"add"):
		return
	_menu_up = net.active and is_up(multiplayer.get_unique_id())
	menu.add("hands_up", {"label": "HANDS DOWN" if _menu_up else "HANDS UP", "who": "self", "order": 60,
		"run": func(_peer: int) -> void: toggle()})


func _update_menu() -> void:
	if not net.active:
		return
	if is_up(multiplayer.get_unique_id()) != _menu_up:
		_register_menu()


# ------------------------------------------------------------------ the pose on every body

func _process(delta: float) -> void:
	_tick_hold(delta)
	_tick_freeze()
	if _table.is_empty() and _cuffed.is_empty() and _posed.is_empty():
		return
	var seen := {}
	if net.active:
		for node: Node in get_tree().get_nodes_in_group(&"player"):
			var body := node as Player
			if body == null or not (_table.has(str(body.peer_id)) or _cuffed.has(str(body.peer_id))):
				continue
			var character: Node = body.get(&"character")
			if character == null or not is_instance_valid(character):
				continue
			if body.is_dead() or body.is_ragdolling():
				continue
			if _pose(character):
				seen[character.get_instance_id()] = true
	for id: int in _posed.keys():
		if seen.has(id):
			continue
		var ref: WeakRef = _posed[id]
		_posed.erase(id)
		_clips.erase(id)
		_restore(ref.get_ref())


## The game's hands_up clip on this body's arms, every frame. True when it is set.
func _pose(character: Node) -> bool:
	var ctl: Variant = character.get(&"_ctl")
	if ctl == null or not (ctl as Object).has_method(&"is_built") or not bool(ctl.is_built()):
		return false
	var id := character.get_instance_id()
	var clip: StringName = _clips.get(id, &"")
	if clip == &"":
		clip = StringName(character.call(&"_ensure_clip", Npc.HANDS_UP_CLIP))
		if clip == &"":
			return false
		_clips[id] = clip
	ctl.set_upper_clip(clip, false)
	ctl.set(&"arms_goal", 1.0)
	ctl.set(&"torso_goal", 0.0)
	_posed[id] = weakref(character)
	return true


## Lets the game choose the arm layer again (its gun hold, smoking, or nothing).
func _restore(character: Variant) -> void:
	if character is Node and is_instance_valid(character) and (character as Node).has_method(&"_sync_overlay"):
		(character as Node).call(&"_sync_overlay")


func _release_all() -> void:
	for id: int in _posed.keys():
		var ref: WeakRef = _posed[id]
		_restore(ref.get_ref())
	_posed.clear()
	_clips.clear()


# ------------------------------------------------------------------ surrendered: frozen on our own game

func _me_surrendered() -> bool:
	return multiplayer.has_multiplayer_peer() and is_surrendered(multiplayer.get_unique_id())


func _on_surrender_table(was: bool) -> void:
	var now := _me_surrendered()
	if now == was:
		return
	if now:
		_freeze_release()
		if not _hinted:
			_hinted = true
			_save_hinted()
			hood.ui.toast("You surrendered. Hold %s again to stop surrendering." % _key_text(), 0)
	else:
		_uncrouch()


## Hands up but not surrendered: walk only on our own game.
func _me_walk_only() -> bool:
	return multiplayer.has_multiplayer_peer() and is_up(multiplayer.get_unique_id()) and not _me_surrendered()


func _input(event: InputEvent) -> void:
	if not event.is_pressed():
		return
	var list: Array = _frozen if _me_surrendered() else (WALK_ONLY if _me_walk_only() else [])
	for action: StringName in list:
		if InputMap.has_action(action) and event.is_action(action):
			get_viewport().set_input_as_handled()
			return


func _physics_process(_delta: float) -> void:
	if _me_surrendered():
		_freeze_release()
	elif _me_walk_only():
		_release(WALK_ONLY)


func _tick_freeze() -> void:
	if not _me_surrendered():
		if _crouched != null:
			_uncrouch()
		if _me_walk_only():
			_release(WALK_ONLY)
			var phone: Object = UIManager.find_window(&"phone")
			if phone != null and bool(phone.get(&"is_open")):
				phone.call(&"close")
		return
	_freeze_release()
	_crouch()
	for id: StringName in CLOSE_WINDOWS:
		var w: Object = UIManager.find_window(id)
		if w != null and bool(w.get(&"is_open")):
			w.call(&"close")


## Held keys stay "pressed" in Input after a press let through earlier: let them go every frame.
func _freeze_release() -> void:
	_release(_frozen)


func _release(actions: Array) -> void:
	for action: StringName in actions:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			Input.action_release(action)
	if actions.has(&"sprint"):
		var pad: Object = get_node_or_null(^"/root/Pad")
		if pad != null and bool(pad.get(&"sprint_latched")):
			pad.set(&"sprint_latched", false)   # a pad's latched sprint (autoload/pad_input.gd)


## The surrender pose: crouched (the game's own crouch, seen by everyone) with the hands_up arms.
func _crouch() -> void:
	var me: Object = UIManager.local_player
	if me == null or not is_instance_valid(me) or not me is Player:
		return
	var current: Object = _crouched.get_ref() if _crouched != null else null
	if current == me and bool(me.get(&"crouch_hold")):
		return
	if current != me:
		_uncrouch()
	me.set(&"crouch_hold", true)
	_crouched = weakref(me)


func _uncrouch() -> void:
	if _crouched == null:
		return
	var current: Object = _crouched.get_ref()
	_crouched = null
	if current != null and is_instance_valid(current) and current is Player:
		current.set(&"crouch_hold", false)


func _key_text() -> String:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds != null and binds.has_method(&"key_text"):
		return String(binds.key_text("hands_up"))
	return "H"


func _read_hinted() -> bool:
	if not FileAccess.file_exists(HINT_FILE):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HINT_FILE))
	return parsed is Dictionary and bool((parsed as Dictionary).get("surrender", false))


func _save_hinted() -> void:
	var data := {}
	if FileAccess.file_exists(HINT_FILE):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(HINT_FILE))
		if parsed is Dictionary:
			data = parsed
	data["surrender"] = true
	DirAccess.make_dir_recursive_absolute(HINT_FILE.get_base_dir())
	var f := FileAccess.open(HINT_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
