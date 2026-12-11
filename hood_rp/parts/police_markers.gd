extends Node
## Police dispatch markers (2026-12-08, docs/store_robbery.md and docs/police.md "Dispatch"). The server sends officers
## on duty `police_markers` {markers: [{id, label, at: [x, y, z]}]}, the whole list each time (every 2 s while any
## exist, and an empty list when they end or the officer goes off duty). This puts each one on the game's own map and
## compass as a player marker pin, the pin the game draws for another player's map mark, so it looks like the game.
##
## Each marker gets a made-up peer id that no player has (KEY_BASE upwards, in steps of KEY_STEP so every one gets the
## same red pin colour from PingMarker.color_for). The pin's label is the player name of that id; patches/
## police_marker_name.gd makes UIManager.player_name answer with our label (Engine meta `hood_rp_marker_names`).
## Only this client sees them: nothing is sent to the game's own marker sync.
##
## Game parts used: MapWindow.set_peer_marker(peer, at) (ui/map_window.gd; Vector3.ZERO removes it; also read by the
## compass and the world markers, ui/compass_catalog.gd and ui/quest_world_markers.gd), UIManager.player_name(peer)
## (autoload/ui_manager.gd).

const KEY_BASE := 1900000005   # hue (0.13 + key * 0.37) mod 1 is about 0.98: red
const KEY_STEP := 100          # 0.37 * 100 is a whole number, so every key keeps that hue
const NAMES_META := &"hood_rp_marker_names"

var hood
var net: Node
var _keys := {}    # marker id -> made-up peer id
var _names := {}   # made-up peer id -> label (also in Engine meta NAMES_META)


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(NAMES_META, _names)
	net.on("police_markers", _on_markers)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_show([]))


func _exit_tree() -> void:
	_show([])
	if Engine.has_meta(NAMES_META):
		Engine.remove_meta(NAMES_META)


func _on_markers(data: Variant) -> void:
	if data is Dictionary and (data as Dictionary).get("markers") is Array:
		_show((data as Dictionary)["markers"])


func _show(rows: Array) -> void:
	var live := {}
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var id := String((row as Dictionary).get("id", ""))
		var at_v: Variant = (row as Dictionary).get("at")
		if id == "" or not at_v is Array or (at_v as Array).size() < 3:
			continue
		var at := Vector3(float((at_v as Array)[0]), float((at_v as Array)[1]), float((at_v as Array)[2]))
		if not _keys.has(id):
			_keys[id] = _free_key()
		var key := int(_keys[id])
		_names[key] = String((row as Dictionary).get("label", "Dispatch"))
		live[id] = true
		MapWindow.set_peer_marker(key, at)
	for id: String in _keys.keys():
		if live.has(id):
			continue
		var key := int(_keys[id])
		MapWindow.set_peer_marker(key, Vector3.ZERO)
		_names.erase(key)
		_keys.erase(id)
		hood.log_info("police marker %s cleared" % id, "hood_rp")


func _free_key() -> int:
	var key := KEY_BASE
	while _names.has(key) or _keys.values().has(key):
		key += KEY_STEP
	return key
