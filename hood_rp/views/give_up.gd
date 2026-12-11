extends Node
## Give up while downed, client side (server: hood_rp_server modules/downed.gd `_on_give_up`; docs/downed.md).
## By Rekington. All rights reserved (private test build, see LICENSE). Shows and asks; the server decides.
##
## Down outside a heist (Player.is_session_downed) for `give_up_after` seconds (the server says how long with
## `downed_state` when you go down; 30 by default): the game's own toast says "Hold R to give up and respawn.". Holding
## the key HOLD_SECONDS sends `downed_give_up`; the server checks the time itself and ends the down with the game's own
## bleed-out, so the death screen and the respawn are the game's. The key is the InputMap action hood_rp_give_up
## (parts/binds.gd): change it in F3 > CONTROLS, or in user://hood_mods/hood_rp/binds.json: {"give_up": "T"}
## (a key name as Godot spells it).
##
## Game pieces used: UIManager.local_player and is_chat_composing (autoload/ui_manager.gd), Player.is_session_downed
## (player/player.gd), hood.ui.toast (loader api/ui.gd -> UIManager toasts).

const ACTION := &"hood_rp_give_up"   # R by default (parts/binds.gd); shares R with reload, only read while down
const HOLD_SECONDS := 2.0
const DEFAULT_AFTER := 30.0
const HINT_EVERY := 60.0       # the hint again this often while still down
const SEND_GAP_MS := 3000

var hood
var net: Node
var _after := DEFAULT_AFTER    # seconds down before giving up is allowed; < 0: not on this server
var _down_since := -1          # Time.get_ticks_msec() when we saw ourselves go down, -1 = not down
var _held := 0.0
var _hint_left := 0.0
var _sent_ms := -100000


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	net.on("downed_state", func(data: Variant) -> void:
		if data is Dictionary:
			_after = float((data as Dictionary).get("give_up_after", DEFAULT_AFTER)))
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_reset())


func _process(delta: float) -> void:
	if not net.active or not net.feature_on("downed"):
		_reset()
		return
	var held: Node = UIManager.local_player if UIManager != null else null
	var me: Player = held as Player if held != null and is_instance_valid(held) else null
	if me == null or not me.is_session_downed():
		_reset()
		return
	var now := Time.get_ticks_msec()
	if _down_since < 0:
		_down_since = now
		_hint_left = 0.0
	if _after < 0.0:
		return
	if float(now - _down_since) / 1000.0 < _after:
		return
	_hint_left -= delta
	if _hint_left <= 0.0:
		_hint_left = HINT_EVERY
		hood.ui.toast("Hold %s to give up and respawn." % _key_text(), 0)
	if not _key_down():
		_held = 0.0
		return
	_held += delta
	if _held >= HOLD_SECONDS and now - _sent_ms >= SEND_GAP_MS:
		_sent_ms = now
		_held = 0.0
		if net.request("downed_give_up", {}):
			hood.log_info("downed: give up sent", "hood_rp")


func _key_down() -> bool:
	if not InputMap.has_action(ACTION) or not Input.is_action_pressed(ACTION):
		return false
	if UIManager != null and UIManager.is_chat_composing():
		return false
	var keys = Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null
	return not (keys != null and keys.has_method(&"typing") and bool(keys.typing()))


func _reset() -> void:
	_down_since = -1
	_held = 0.0


## The give-up key as the game writes it (parts/binds.gd), R if that part is missing.
func _key_text() -> String:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	return String(binds.key_text("give_up")) if binds != null and binds.has_method(&"key_text") else "R"
