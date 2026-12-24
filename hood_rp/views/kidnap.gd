extends Node
## Kidnapping and escorts, client side (docs/kidnap.md; server: hood_rp_server modules/kidnap.gd, which decides
## everything). Copyright (c) 2026 Rekington. MIT licence. Shows and asks.
##
## - Z radial (views/interact.gd add()), aimed at a player: GRAB sends kidnap {op: "grab", target}. While you hold
##   someone the entry reads RELEASE (the same request lets go), and HUMAN SHIELD / SHIELD OFF (op "shield") and
##   PUT IN CAR (op "car") join the radial; they leave it when you let go. The server checks the distance, both
##   bodies and every rule, and answers with alerts.
## - The server shares `kidnap` {"<captive peer>": {by, shield}} and `kidnap_riding` {"<captive peer>": captor}.
##   * On every client: collision between a captor's and their captive's bodies is off (each body
##     add_collision_exception_with the other, as the game does for a carried ragdoll), and the captor's arms play
##     the game's own TP_Hold_Carry clip (the two-handed carry hold) unless they use the captive as a shield, when
##     the game's own gun hold shows. The captive keeps the hands_up pose (views/hands_up.gd: hands up or cuffed).
##   * Held (you are the captive): your body is put in front of your captor every physics frame (after the game
##     moved it: a child node with a late physics priority), and the game's gameplay keys in FROZEN are swallowed and
##     let go every frame, so you can't walk, jump, use items, weapons, E, the inventory or the phone (an open phone
##     or inventory closes). Looking around, text chat, voice and radio still work. Each press of the hands up key
##     (H) sends kidnap {op: "struggle"}: the server counts them once your captor is hurt or after its set time.
##   * Holding (you are the captor): walk only (sprint, jump, crouch swallowed). Without the shield the weapon and
##     item keys are swallowed too (both hands are busy); with it you draw and fire as usual.
##   * Riding (put in a car by your captor, while they sit in it): E (the game's exit key) is swallowed, and each press
##     of the hands up key (H) is a struggle, by the same rules as on foot: breaking free puts you out of the car.
##   The server holds both bodies in place itself (it puts a drifting captive back, a running captor back, and
##   holsters weapons), so a modified client gains little.
##
## Game pieces used: the "player" group, Player.peer_id, character, global_transform, is_in_vehicle, velocity,
## net_position (player/player.gd); PhysicsBody3D.add/remove_collision_exception_with; CharacterVisual _ctl,
## _tp_clip, _sync_overlay (characters/character_visual.gd); AnimGraph.is_built, set_upper_clip, arms_goal,
## torso_goal (characters/character_anim_tree.gd); UIManager.local_player / find_window / gameplay_has_focus /
## is_chat_composing (autoload/ui_manager.gd); JuicyWindow.is_open / close; Pad.sprint_latched; the input actions of
## autoload/game_config.gd.

const SHARE_KEY := "kidnap"
const RIDING_KEY := "kidnap_riding"
const STRUGGLE := &"hood_rp_hands_up"   # H by default (parts/binds.gd): mashed while held
const CARRY_CLIP := &"TP_Hold_Carry"
## Same numbers as hood_rp_server modules/kidnap.gd spot_for.
const HOLD_AHEAD := 0.9
const SHIELD_AHEAD := 0.85
const SHIELD_SIDE := 0.3
## The game's actions a held captive can't use (looking, the camera, chat and pause stay).
const FROZEN := [&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"sprint", &"crouch",
	&"interact", &"reload", &"toggle_inventory", &"toggle_phone", &"holster_weapon", &"drag_body",
	&"customize_store", &"car_radio", &"car_flip", &"car_unstuck", &"drop_item", &"toggle_build", &"build_rotate",
	&"build_destroy_mode", &"toggle_map", &"hotbar_1", &"hotbar_2", &"hotbar_3", &"hotbar_4", &"hotbar_5",
	&"hotbar_6", &"use_item", &"alt_use_item", &"skate_flip", &"ping", &"hotbar_next", &"hotbar_prev",
	&"car_radio_next", &"car_radio_prev", &"drive_gas", &"drive_brake",
	&"hood_rp_quick", &"hood_rp_lean_left", &"hood_rp_lean_right", &"hood_rp_id_card", &"hood_rp_door_lock", &"hood_rp_case_open",
	&"hood_rp_case_send",
	&"hood_rp_phone_search"]
## A captor walks.
const CAPTOR_WALK := [&"sprint", &"jump", &"crouch", &"drag_body", &"skate_flip", &"toggle_build"]
## A captor without the shield has both hands on the captive.
const CAPTOR_HANDS := [&"use_item", &"alt_use_item", &"reload", &"holster_weapon", &"drop_item", &"hotbar_1",
	&"hotbar_2", &"hotbar_3", &"hotbar_4", &"hotbar_5", &"hotbar_6", &"hotbar_next", &"hotbar_prev", &"toggle_phone",
	&"hood_rp_phone_search"]
const RIDING := [&"interact"]
const CLOSE_WINDOWS := [&"phone", &"inventory"]

var hood
var net: Node
var _table := {}               # "<captive peer>" -> {by, shield}
var _riding := {}              # "<captive peer>" -> captor peer
var _excepted := {}            # "<captive>:<captor>" -> [weakref(captive body), weakref(captor body)]
var _posed := {}               # character instance id -> weakref(CharacterVisual) we set the carry arms of
var _holding_label := ""       # the GRAB entry's label now
var _placer: Node


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_kidnap", self)   # parts/selftest_harm.gd
	process_priority = 101              # after views/hands_up.gd poses the arms (100)
	process_physics_priority = -1000    # the key freeze lets go before the player reads its input
	_placer = Node.new()
	_placer.set_script(_placer_script())
	_placer.name = "KidnapPlacer"
	_placer.process_physics_priority = 1000   # after the player moved its own body this frame
	_placer.set(&"owner_view", self)
	add_child(_placer)
	net.shared_changed.connect(func(key: String, value: Variant) -> void:
		if key == SHARE_KEY:
			_table = value if value is Dictionary else {}
			_update_menu()
		elif key == RIDING_KEY:
			_riding = value if value is Dictionary else {})
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_table = {}
			_riding = {}
			_update_menu()
			_sync_exceptions()
			_release_poses())
	_update_menu.call_deferred()   # views/interact.gd loads after this file


## The captor holding `peer`, or 0.
func captor_of(peer: int) -> int:
	if not net.active:
		return 0
	var row: Variant = _table.get(str(peer))
	return int((row as Dictionary).get("by", 0)) if row is Dictionary else 0


## The captive `peer` holds, or 0.
func captive_of(peer: int) -> int:
	if not net.active:
		return 0
	for key: String in _table:
		if int((_table[key] as Dictionary).get("by", 0)) == peer:
			return int(key)
	return 0


func _me() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 0


func _shield(captive: int) -> bool:
	var row: Variant = _table.get(str(captive))
	return row is Dictionary and bool((row as Dictionary).get("shield", false))


# ------------------------------------------------------------------ the radial

func _update_menu() -> void:
	var menu = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if menu == null or not menu.has_method(&"add"):
		return
	var captive := captive_of(_me())
	var label := "RELEASE" if captive != 0 else "GRAB"
	if label != _holding_label:
		_holding_label = label
		menu.add("grab", {"label": label, "who": "player", "order": 78, "run": _ask_grab})
	if captive != 0:
		menu.add("kidnap_shield", {"label": "SHIELD OFF" if _shield(captive) else "HUMAN SHIELD", "who": "player",
			"order": 79, "run": func(_peer: int) -> void: _ask({"op": "shield"})})
		menu.add("kidnap_car", {"label": "PUT IN CAR", "who": "player", "order": 80,
			"run": func(_peer: int) -> void: _ask({"op": "car"})})
	else:
		menu.remove("kidnap_shield")
		menu.remove("kidnap_car")


func _ask_grab(peer: int) -> void:
	if captive_of(_me()) != 0:
		_ask({"op": "release"})
	else:
		_ask({"op": "grab", "target": peer})


func _ask(data: Dictionary) -> void:
	if net.request("kidnap", data):
		hood.log_info("kidnap sent: %s" % String(data.get("op", "")), "hood_rp")


# ------------------------------------------------------------------ keys on our own game

## What our own game may not do right now.
func _blocked() -> Array:
	var me := _me()
	if me == 0 or not net.active:
		return []
	if captor_of(me) != 0:
		return FROZEN
	var captive := captive_of(me)
	if captive != 0:
		return CAPTOR_WALK if _shield(captive) else CAPTOR_WALK + CAPTOR_HANDS
	return RIDING if _rides(me, _in_car()) else []


## Held on foot, or riding in our captor's car: the hands up key is a struggle.
func _struggling(me: int) -> bool:
	return me != 0 and (captor_of(me) != 0 or _rides(me, _in_car()))


## Put in a car by our captor, and still in it.
func _rides(me: int, in_car: bool) -> bool:
	return net.active and in_car and _riding.has(str(me))


func _in_car() -> bool:
	var body: Object = UIManager.local_player
	return body is Player and (body as Player).is_in_vehicle()


## Tester only: "" when a made-up ride makes our hands up key a struggle and nothing else does.
func key_check() -> String:
	var was := _riding
	_riding = {"77": 78}
	var said := ""
	if not _rides(77, true) or _rides(77, false) or _rides(78, true):
		said = "the hands up key is no struggle in the captor's car, or is one elsewhere"
	elif not InputMap.has_action(STRUGGLE) or RIDING.has(STRUGGLE):
		said = "the hands up key is not there, or is blocked in the car"
	_riding = was
	return said


func _input(event: InputEvent) -> void:
	if not event.is_pressed():
		return
	var me := _me()
	if _struggling(me) and InputMap.has_action(STRUGGLE) and event.is_action(STRUGGLE):
		get_viewport().set_input_as_handled()   # not a hands up tap: a struggle
		if not event.is_echo() and not UIManager.is_chat_composing():
			net.request("kidnap", {"op": "struggle"})
		return
	for action: StringName in _blocked():
		if InputMap.has_action(action) and event.is_action(action):
			get_viewport().set_input_as_handled()
			return


func _physics_process(_delta: float) -> void:
	_release(_blocked())


func _process(_delta: float) -> void:
	var blocked := _blocked()
	_release(blocked)
	if blocked == FROZEN or blocked.has(&"toggle_phone"):
		for id: StringName in CLOSE_WINDOWS:
			if id == &"inventory" and blocked != FROZEN:
				continue
			var w: Object = UIManager.find_window(id)
			if w != null and bool(w.get(&"is_open")):
				w.call(&"close")
	_sync_exceptions()
	_pose_captors()


func _release(actions: Array) -> void:
	for action: StringName in actions:
		if InputMap.has_action(action) and Input.is_action_pressed(action):
			Input.action_release(action)
	if actions.has(&"sprint"):
		var pad: Object = get_node_or_null(^"/root/Pad")
		if pad != null and bool(pad.get(&"sprint_latched")):
			pad.set(&"sprint_latched", false)


# ------------------------------------------------------------------ the captive's own body

## Called by the placer child every physics frame, after the game moved our body: in front of our captor.
func place() -> void:
	var me := _me()
	var captor_peer := captor_of(me)
	if captor_peer == 0:
		return
	var body := UIManager.local_player as Player
	var captor := _body_of(captor_peer)
	if body == null or captor == null or not is_instance_valid(body) or body.is_in_vehicle() or captor.is_in_vehicle():
		return
	var spot := spot_for(captor, _shield(me))
	body.global_position = spot
	body.velocity = Vector3.ZERO
	body.set(&"net_position", spot)


static func spot_for(captor: Node3D, shield: bool) -> Vector3:
	var fwd := -captor.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3.FORWARD
	var left := Vector3(fwd.z, 0.0, -fwd.x)
	if shield:
		return captor.global_position + fwd * SHIELD_AHEAD + left * SHIELD_SIDE
	return captor.global_position + fwd * HOLD_AHEAD


func _body_of(peer: int) -> Player:
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var body := node as Player
		if body != null and body.peer_id == peer:
			return body
	return null


## The placer (views/kidnap_placer.gd): a child that runs after the player in the physics frame.
func _placer_script() -> Script:
	return load((get_script() as Script).resource_path.get_base_dir().path_join("kidnap_placer.gd"))


# ------------------------------------------------------------------ every client: no collision, the carry arms

func _sync_exceptions() -> void:
	var want := {}
	if net.active:
		for key: String in _table:
			var captor_peer := int((_table[key] as Dictionary).get("by", 0))
			var a := _body_of(int(key))
			var b := _body_of(captor_peer)
			if a == null or b == null:
				continue
			var pair := "%s:%d" % [key, captor_peer]
			want[pair] = true
			if not _excepted.has(pair):
				a.add_collision_exception_with(b)
				b.add_collision_exception_with(a)
				_excepted[pair] = [weakref(a), weakref(b)]
	for pair: String in _excepted.keys():
		if want.has(pair):
			continue
		var refs: Array = _excepted[pair]
		_excepted.erase(pair)
		var a: Object = (refs[0] as WeakRef).get_ref()
		var b: Object = (refs[1] as WeakRef).get_ref()
		if a is PhysicsBody3D and b is PhysicsBody3D and is_instance_valid(a) and is_instance_valid(b):
			(a as PhysicsBody3D).remove_collision_exception_with(b)
			(b as PhysicsBody3D).remove_collision_exception_with(a)


## The captor's arms: the game's two-handed carry hold, unless they use the captive as a shield.
func _pose_captors() -> void:
	var seen := {}
	if net.active:
		for key: String in _table:
			var row: Dictionary = _table[key]
			if bool(row.get("shield", false)):
				continue
			var body := _body_of(int(row.get("by", 0)))
			if body == null or body.is_dead() or body.is_ragdolling() or body.is_in_vehicle():
				continue
			var character: Node = body.get(&"character")
			if character == null or not is_instance_valid(character):
				continue
			if _pose(character):
				seen[character.get_instance_id()] = true
	for id: int in _posed.keys():
		if seen.has(id):
			continue
		var ref: WeakRef = _posed[id]
		_posed.erase(id)
		var c: Object = ref.get_ref()
		if c is Node and is_instance_valid(c) and (c as Node).has_method(&"_sync_overlay"):
			(c as Node).call(&"_sync_overlay")


func _pose(character: Node) -> bool:
	var ctl: Variant = character.get(&"_ctl")
	if ctl == null or not (ctl as Object).has_method(&"is_built") or not bool(ctl.is_built()):
		return false
	if not character.has_method(&"_tp_clip"):
		return false
	var clip: StringName = StringName(character.call(&"_tp_clip", CARRY_CLIP))
	if clip == &"":
		return false   # the game's hold clips are not built on this body yet: no pose rather than a wrong one
	ctl.set_upper_clip(clip, false)
	ctl.set(&"arms_goal", 1.0)
	ctl.set(&"torso_goal", 0.0)
	_posed[character.get_instance_id()] = weakref(character)
	return true


func _release_poses() -> void:
	for id: int in _posed.keys():
		var c: Object = (_posed[id] as WeakRef).get_ref()
		if c is Node and is_instance_valid(c) and (c as Node).has_method(&"_sync_overlay"):
			(c as Node).call(&"_sync_overlay")
	_posed.clear()
