extends Node
## Cuffs, client side (docs/cuffs.md; server: hood_rp_server modules/cuffs.gd, which decides everything). Copyright
## (c) 2026 Rekington. All rights reserved (private test build, see LICENSE). Follows the server's `police` feature switch.
##
## - Z radial (views/interact.gd), aimed at a player: CUFF / UNCUFF sends cuff {target}. The server checks that you are
##   an officer on duty, that they have their hands up or are down, the distance, and answers with an alert.
## - The server shares `cuffed` {"<peer id>": true}. views/hands_up.gd poses every cuffed body with the game's own
##   hands_up clip (no new animation). On your own game while you are cuffed: no running (your body's sprint speed is
##   its walk speed), and the game's actions for weapons, items, the inventory, the hotbar, building, dragging and
##   the phone are swallowed; an open phone or inventory closes. The server holsters whatever your hands hold and
##   keeps you out of a driver's seat, so a modified client gains little.
##
## Game pieces used: UIManager.local_player / find_window (autoload/ui_manager.gd); Player.walk_speed, sprint_speed,
## peer_id (player/player.gd); JuicyWindow.is_open / close (ui/juicy_window.gd); the input actions of
## autoload/game_config.gd DEFAULT_KEYS / DEFAULT_MOUSE.

const FEATURE := "police"
const SHARE_KEY := "cuffed"
## Input actions a cuffed player can't use (autoload/game_config.gd). R is also car_radio and F customize_store, so
## those go quiet too while cuffed.
const BLOCKED := [&"sprint", &"use_item", &"alt_use_item", &"reload", &"toggle_phone", &"toggle_inventory",
	&"holster_weapon", &"drop_item", &"toggle_build", &"build_rotate", &"drag_body", &"hotbar_next", &"hotbar_prev",
	&"hotbar_1", &"hotbar_2", &"hotbar_3", &"hotbar_4", &"hotbar_5", &"hotbar_6",
	&"hood_rp_quick", &"hood_rp_phone_search", &"hood_rp_lean_left", &"hood_rp_lean_right"]   # J98: no Z ring in cuffs, and no leaning
## Windows that close while cuffed (UIManager window ids).
const CLOSE_WINDOWS := [&"phone", &"inventory"]

var hood
var net: Node
var _table := {}               # "<peer id>" -> true, from the server
var _slowed: WeakRef = null    # the body whose sprint speed we lowered
var _saved_sprint := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	process_priority = -1000            # before the player reads its input this frame
	process_physics_priority = -1000
	net.shared_changed.connect(func(key: String, value: Variant) -> void:
		if key == SHARE_KEY:
			_table = value if value is Dictionary else {}
		elif key == "features":
			_register_menu())
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_table = {}
			_unslow())
	_register_menu.call_deferred()   # views/interact.gd loads after this file


## Is this player cuffed (as the server last shared)?
func is_cuffed(peer: int) -> bool:
	return net.active and _table.has(str(peer))


func _me_cuffed() -> bool:
	return is_cuffed(multiplayer.get_unique_id()) if multiplayer.has_multiplayer_peer() else false


func _register_menu() -> void:
	var menu = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu == null or not menu.has_method(&"add"):
		return
	menu.add("cuff", {"label": "CUFF / UNCUFF", "who": "player", "order": 75, "feature": FEATURE, "run": _ask_cuff})


func _ask_cuff(peer: int) -> void:
	if net.request("cuff", {"target": peer}):
		hood.log_info("cuff sent for peer %d" % peer, "hood_rp")


# ------------------------------------------------------------------ while cuffed

func _input(event: InputEvent) -> void:
	if not _me_cuffed() or not event.is_pressed():
		return
	for action: StringName in BLOCKED:
		if InputMap.has_action(action) and event.is_action(action):
			get_viewport().set_input_as_handled()
			return


func _physics_process(_delta: float) -> void:
	if _me_cuffed():
		_release_actions()


func _process(_delta: float) -> void:
	if not _me_cuffed():
		_unslow()
		return
	_release_actions()
	_slow()
	for id: StringName in CLOSE_WINDOWS:
		var w: Object = UIManager.find_window(id)
		if w != null and bool(w.get(&"is_open")):
			w.call(&"close")


## Held keys stay "pressed" in Input after a press we let through earlier: let them go every frame.
func _release_actions() -> void:
	for action: StringName in BLOCKED:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			Input.action_release(action)


## No running: the body's sprint speed becomes its walk speed until the cuffs come off.
func _slow() -> void:
	var me: Object = UIManager.local_player
	if me == null or not is_instance_valid(me) or not me is Player:
		return
	var body: Player = me as Player
	var current: Object = _slowed.get_ref() if _slowed != null else null
	if current == body:
		return
	_unslow()
	_saved_sprint = body.sprint_speed
	body.sprint_speed = body.walk_speed
	_slowed = weakref(body)


func _unslow() -> void:
	if _slowed == null:
		return
	var current: Object = _slowed.get_ref()
	_slowed = null
	if current != null and is_instance_valid(current) and current is Player:
		(current as Player).sprint_speed = _saved_sprint
