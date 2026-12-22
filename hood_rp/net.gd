extends Node
## Client side of the talk with hood_rp_server: the only place the client sends requests and keeps what the server
## sends. Screens in views/ read from here and call it; they never talk to the network themselves.
##
## RP counts as active only after the server answered our ping. A host without hood_rp_server, or with it switched
## off (not a dedicated server), never answers, so RP stays off there.
##
## Messages go to the receiving mod's id: client -> "hood_rp_server", server -> "hood_rp". See PROTOCOL.md in the repo root.

signal active_changed(on: bool)
signal shared_changed(key: String, value: Variant)

const MOD := "hood_rp"
const SERVER_MOD := "hood_rp_server"
const PROTOCOL := 1            # raise when a request or reply changes shape; both sides must match
const PING_EVERY := 2.0        # seconds; the loaders greet each other a little after the body arrives
const PING_TRIES := 15

var hood
var version := "?"
var active := false
var server_info := {}          # the server's pong: protocol, version, name
var me := {}                   # from the server's "whoami": account, holder ("" until the server says)

## The wire (as in hood_rp_server main.gd): the game's own mod channel (Net.send_mod_message, Net.mod_message,
## HOOD 0.14.38 and later) when the game has it, so a client on the game's built-in mod loader and a server on the
## community loader still hear each other; else the loader's hood.net.
var _wire_native := false
var _handlers := {}     # channel -> Array of Callable(from, data)
var _shared := {}       # key -> value the server shared

var _pinging := false
var _tries := 0
var _wait := 0.0


func setup(api, mod_version: String) -> void:
	hood = api
	version = mod_version
	Engine.set_meta(&"hood_rp_net", self)   # for our game patches (patches/), which run outside this mod
	_wire_native = Net.has_signal(&"mod_message") and Net.has_method(&"send_mod_message")
	if _wire_native:
		Net.mod_message.connect(_on_wire)
	else:
		hood.net.on_shared(MOD, func(key: String, value: Variant) -> void: shared_changed.emit(key, value))
	_listen("pong", _on_pong)
	_listen("toast", _on_toast)
	_listen("whoami", func(from: int, data: Variant) -> void:
		if from == 1 and data is Dictionary:
			me = data)
	hood.player_ready.connect(_on_player_ready)
	multiplayer.server_disconnected.connect(_reset)


# ------------------------------------------------------------------ for views

## The camera that shows the world. The game draws the world in a view of its own (boot.gd), so get_viewport() of a part or a
## screen of ours has none.
func camera() -> Camera3D:
	var world: Variant = WorldRuntime.current
	if world != null and is_instance_valid(world) and (world as Node).is_inside_tree():
		return (world as Node).get_viewport().get_camera_3d()
	return get_viewport().get_camera_3d()


## Is this RP feature switched on on the server (hood_rp_server main.gd FEATURES, shared as `features`)? Screens
## for a feature that is off stay hidden.
func feature_on(feature: String) -> bool:
	var features: Variant = shared("features", {})
	return active and features is Dictionary and bool((features as Dictionary).get(feature, false))


## Send a request to the server. Returns false when RP is not active (nothing is sent).
func request(channel: String, data: Variant = null) -> bool:
	return active and send_now(channel, data)


## Send to the server whether or not RP is active yet (the ping, the key check). False when it can't go.
func send_now(channel: String, data: Variant = null) -> bool:
	if _wire_native:
		return Net.is_online() and not Net.is_server() and Net.send_mod_message(1, SERVER_MOD, channel, data)
	return hood.net.send_to_host(SERVER_MOD, channel, data)


## Handle a reply or push from the server on `channel`. callback(data: Variant). Only the server is listened to.
func on(channel: String, callback: Callable) -> void:
	_listen(channel, func(from: int, data: Variant) -> void:
		if from == 1:
			callback.call(data))


## True if `holder` is the local player (later: or their gang). The client's copy of the server's is_mine.
func is_mine(holder: String) -> bool:
	return holder != "" and holder == String(me.get("holder", ""))


## A table the server shares with everyone (see PROTOCOL.md), or `fallback`.
## For our door patches and views: "locked", "unlocked" or "" (not a leased door), from the shared leases table.
func door_lock_state(door: Node) -> String:
	var pid := lease_of_door(door)
	if pid == "":
		return ""
	return "locked" if bool((shared("leases", {}) as Dictionary)[pid].get("locked", true)) else "unlocked"


## True when this door belongs to a place the local player leases (or shares, later).
func door_is_mine(door: Node) -> bool:
	var pid := lease_of_door(door)
	if pid == "":
		return false
	var lease: Variant = (shared("leases", {}) as Dictionary).get(pid)
	return lease is Dictionary and is_mine(String((lease as Dictionary).get("holder", "")))


## The leased property this door belongs to, or "". Same rule as the server's leases.gd `_doors_of`: a flat's doors
## are its building's apartment doors (real_estate.gd `property_building`, row "apt", building_interior.gd
## `apartment_doors`), because generated flat doors carry no property id; garage doors name themselves.
func lease_of_door(door: Node) -> String:
	var leases: Variant = shared("leases", {})
	if not active or door == null or not leases is Dictionary:
		return ""
	var own := String(door.call(&"_resolved_property_id")) if door.has_method(&"_resolved_property_id") else ""
	if own != "" and (leases as Dictionary).has(own):
		return own
	for pid: String in leases:
		var id := StringName(pid)
		if RealEstate.kind_of(id) != &"flat":
			continue
		var b = RealEstate.property_building(id)
		if b != null and b.apartment_doors(int(RealEstate.row(id).get("apt", 0))).has(door):
			return pid
	return ""


func shared(key: String, fallback: Variant = null) -> Variant:
	if _wire_native:
		return _shared.get(key, fallback)
	return hood.net.shared(MOD, key, fallback)


# ------------------------------------------------------------------ internals

func _listen(channel: String, callback: Callable) -> void:
	var first := not _handlers.has(channel)
	if first:
		_handlers[channel] = []
	(_handlers[channel] as Array).append(callback)
	# The game's own hood.net.on keeps one callback per channel, so a second listener would replace the first.
	# Register one dispatcher per channel there instead; it hands every message to every listener.
	if not _wire_native and first:
		hood.net.on(MOD, channel, func(from: int, data: Variant) -> void:
			if _wire_native:
				return   # the native wire took over and delivers through _on_wire
			for cb: Callable in _handlers.get(channel, []):
				cb.call(from, data))


func _on_wire(from: int, mod_id: String, channel: String, data: Variant) -> void:
	if mod_id != MOD or from != 1 or Net.is_server():
		return
	if channel == "_share":
		if data is Dictionary and (data as Dictionary).has("key"):
			var key := String(data["key"])
			_shared[key] = data.get("value")
			shared_changed.emit(key, _shared[key])
		return
	for callback: Callable in _handlers.get(channel, []):
		callback.call(from, data)


func _on_player_ready(_player: Node) -> void:
	_reset()
	if Net.is_online() and not Net.is_server():
		_pinging = true


func _process(delta: float) -> void:
	if not _pinging:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = PING_EVERY
	if _tries >= PING_TRIES:
		_pinging = false
		hood.log_info("no RP server answered: RP stays off on this server", MOD)
		return
	_tries += 1
	send_now("ping", {"protocol": PROTOCOL, "version": version})


func _on_pong(from: int, data: Variant) -> void:
	if from != 1 or not data is Dictionary or not _pinging:
		return
	_pinging = false
	server_info = data
	var protocol := int(data.get("protocol", 0))
	if protocol != PROTOCOL:
		hood.log_info("RP server speaks protocol %d, this client %d: update the mod. RP stays off" % [protocol, PROTOCOL], MOD)
		return
	hood.log_info("pong from RP server '%s' v%s (protocol %d) after %d ping(s)" % [
		data.get("name", "?"), data.get("version", "?"), protocol, _tries], MOD)
	_set_active(true)


func _on_toast(from: int, data: Variant) -> void:
	if from != 1 or not data is Dictionary:
		return
	var kinds := {"info": 0, "good": 1, "warn": 2}   # UIManager.ToastKind: INFO, GOOD, WARN, ERROR
	var kind: int = int(kinds.get(String(data.get("kind", "info")), 0))
	hood.ui.toast(String(data.get("text", "")), kind)
	var notes: Object = Engine.get_meta(&"hood_rp_alerts") if Engine.has_meta(&"hood_rp_alerts") else null
	if notes != null and is_instance_valid(notes):
		notes.call(&"chat_line", String(data.get("text", "")), kind)   # J10: also a line in this player's chat


func _reset() -> void:
	_pinging = false
	_tries = 0
	_wait = 0.0
	server_info = {}
	me = {}
	_shared.clear()
	_set_active(false)


func _set_active(on: bool) -> void:
	if active == on:
		return
	active = on
	active_changed.emit(on)
