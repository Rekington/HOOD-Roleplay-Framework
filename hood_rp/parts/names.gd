extends Node
## Character names on every player (asked 2026-12-07): on an RP server everyone is called by their character's full
## name, never the name they joined with. The server sends `names` {peer id: "First Last"} (hood_rp_server
## modules/characters.gd `_apply_name`) and also swaps the name in the game's own player list; this part puts the
## full name on every player body here, because the game cuts names at 24 characters and a body that spawns later
## would otherwise keep the old name until the server's next push.
##
## Descriptions and introductions (feature `intros`, docs/intros.md): while on, `names` holds what a stranger sees
## (the short description, or "???"), and the server sends this player alone `intro_known` {peer id: "First Last"}
## for the people they have met (themselves included). A known name wins over the stranger's face. Because the game
## reads the body's display_name for the name tag, chat sender names and the map, all of those follow.
## This player always knows themself, decided here and not by the server's list: their own peer id
## (multiplayer.get_unique_id()) resolves to the name on their own card (char_result {ok, card: {first, last}}),
## or, until that card arrives, to their intro_known entry, then their `names` entry. Everyone else stays a
## stranger unless the server lists them in intro_known.
##
## Other screens ask here too, so they show the same name: Engine.get_meta(&"hood_rp_names").name_of_peer(peer_id),
## and the signal `changed` when any of it changes.
##
## Game parts used: Player.display_name (player/player.gd; its setter refreshes the name tag over the head; read by
## UIManager._chat_name for chat and map_window.gd for the map) and the local player's name in the phone's top-left
## label (phone_window.gd `_refresh_status` reads display_name). Off RP servers this does nothing.
##
## Line of sight (fix, v0.2.103): the game's name tag (Player.name_tag, a Label3D) draws through walls, which is
## metagame. A few times a second this part casts a ray from the camera to each other player's tag and fades the
## tag out (modulate alpha 0) when anything solid is in between. The game keeps full control of `visible`; we only
## touch the alpha, and put it back when we leave an RP server. The same result per player is kept for the voice icons
## (views/voice_hud.gd): sees_peer(peer_id). A tag farther than TAG_FAR is hidden as well (2026-12-18): you see somebody
## from afar, you don't read who they are.

signal changed

const CHECK_EVERY := 1.0   # real seconds between checks for new player bodies
const SIGHT_EVERY := 0.2   # seconds between line of sight checks for name tags
const TAG_FAR := 10.0       # metres: a name tag farther away than this is hidden too
const UNKNOWN := "???"
const TAG_ALPHA_META := &"hood_rp_tag_alpha"   # [modulate.a, outline_modulate.a] before we hid the tag

var hood
var net: Node
var _left := 0.0
var _sight_left := 0.0
var _known := {}           # peer id (string) -> "First Last", from intro_known
var _own := ""             # this player's own "First Last", from char_result
var _seen := {}            # peer id -> true while nothing solid is between our camera and their head


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_names", self)
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "names" or key == "features":
			_apply()
			changed.emit())
	net.on("intro_known", _on_known)
	net.on("char_result", _on_char_result)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_known = {}
			_own = ""
			_seen = {}
			_show_all_tags())


## Asked by the map (mod.json, map_window.gd _rebuild_pins): on an RP server nobody sees where others are.
func on_rp_server() -> bool:
	return net != null and bool(net.active)


## The name this player should see for `peer_id`: the character name if known (or intros are off), else the
## stranger's face (short description or "???"). "" when the server has told us nothing about that peer.
## This player's own peer id always gets their own full name.
func name_of_peer(peer_id: int) -> String:
	var key := str(peer_id)
	if _is_self(peer_id):
		if _own != "":
			return _own
		if _known.has(key):
			return String(_known[key])
		var all: Variant = net.shared("names", {})
		return String((all as Dictionary).get(key, "")) if all is Dictionary else ""
	if net.feature_on("intros"):
		if _known.has(key):
			return String(_known[key])
		var faces: Variant = net.shared("names", {})
		var face := String((faces as Dictionary).get(key, "")) if faces is Dictionary else ""
		return face if face != "" else UNKNOWN
	var names: Variant = net.shared("names", {})
	return String((names as Dictionary).get(key, "")) if names is Dictionary else ""


## Nothing solid is between our camera and `peer_id`'s head (the name tag check, every SIGHT_EVERY s). False for a
## player not checked yet or not streamed in.
func sees_peer(peer_id: int) -> bool:
	return bool(_seen.get(peer_id, false))


## Does this player know `peer_id`'s character name? Always true while intros are off, and for themself.
func knows_peer(peer_id: int) -> bool:
	return not net.feature_on("intros") or _is_self(peer_id) or _known.has(str(peer_id))


func _is_self(peer_id: int) -> bool:
	return multiplayer.has_multiplayer_peer() and peer_id == multiplayer.get_unique_id()


func _on_char_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var own := ""
	if bool(data.get("ok", false)) and data.get("card") is Dictionary:
		var card: Dictionary = data["card"]
		own = ("%s %s" % [String(card.get("first", "")), String(card.get("last", ""))]).strip_edges()
	elif not bool(data.get("need", false)):
		return   # a refused change: keep the card we have
	if own == _own:
		return
	_own = own
	_apply()
	changed.emit()


func _on_known(data: Variant) -> void:
	if not data is Dictionary:
		return
	_known = data
	hood.log_info("intro_known: %d name(s) known" % _known.size(), "hood_rp")
	_apply()
	changed.emit()


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = CHECK_EVERY
	_apply()


func _physics_process(delta: float) -> void:
	_sight_left -= delta
	if _sight_left > 0.0:
		return
	_sight_left = SIGHT_EVERY
	if net.active:
		_check_sight()


## Fade each other player's name tag out while a wall (anything solid) is between the camera and their head.
func _check_sight() -> void:
	var cam := net.camera() as Camera3D
	if cam == null:
		return
	var space := cam.get_world_3d().direct_space_state
	var from := cam.global_position
	var seen := {}
	var own_skip: Array[RID] = []
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var me := node as Player
		if me != null and me.is_local:
			own_skip = _rids_of(me)
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var body := node as Player
		if body == null or body.is_local or body.name_tag == null or not body.is_inside_tree():
			continue
		var to := body.name_tag.global_position - Vector3(0.0, 0.15, 0.0)
		var query := PhysicsRayQueryParameters3D.create(from, to)
		var skip := own_skip.duplicate()
		skip.append_array(_rids_of(body))
		query.exclude = skip
		var clear := space.intersect_ray(query).is_empty()
		_set_tag_seen(body.name_tag, clear and from.distance_to(to) <= TAG_FAR)
		if clear:
			seen[body.peer_id] = true
	_seen = seen


## The physics bodies a ray should pass through for this player: the player itself and the vehicle they sit in.
func _rids_of(body: Player) -> Array[RID]:
	var out: Array[RID] = [body.get_rid()]
	var car: Variant = body.get(&"_vehicle")
	if is_instance_valid(car) and car is CollisionObject3D:
		out.append((car as CollisionObject3D).get_rid())
	return out


func _set_tag_seen(tag: Label3D, seen: bool) -> void:
	if seen:
		if tag.has_meta(TAG_ALPHA_META):
			var was: Array = tag.get_meta(TAG_ALPHA_META)
			tag.modulate.a = float(was[0])
			tag.outline_modulate.a = float(was[1])
			tag.remove_meta(TAG_ALPHA_META)
	elif not tag.has_meta(TAG_ALPHA_META):
		tag.set_meta(TAG_ALPHA_META, [tag.modulate.a, tag.outline_modulate.a])
		tag.modulate.a = 0.0
		tag.outline_modulate.a = 0.0


func _show_all_tags() -> void:
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var body := node as Player
		if body != null and body.name_tag != null:
			_set_tag_seen(body.name_tag, true)


func _apply() -> void:
	if not net.active:
		return
	var names: Variant = net.shared("names", {})
	if not names is Dictionary or (names as Dictionary).is_empty():
		return
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var body := node as Player
		if body == null:
			continue
		var shown := name_of_peer(body.peer_id)
		if shown != "" and body.display_name != shown:
			body.display_name = shown
