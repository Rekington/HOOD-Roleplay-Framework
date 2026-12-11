extends Node
## At the door (cycle 9c): when the holder of a leased place looks at one of its doors, the game's own door prompt
## gets a line under it, "[L]  Lock door" or "[L]  Unlock door" (patches/door_prompt_hint.gd), so it sits on the door
## and moves with it. L sends the same `door_lock` {property_id, locked} as the Leases app. The key is the InputMap
## action hood_rp_door_lock (parts/binds.gd: L unless the player changed it in F3 > CONTROLS).
## The server checks it's really their lease and answers `lease_result`, which the Leases app turns into a toast.
##
## Game parts used (decompiled scripts): player.gd `interaction` (InteractionController) and its `focused`
## Interactable; swing_door.gd `_make_interactable` puts that Interactable under the door, and the door's
## `_resolved_property_id()` names the property. UIManager.gameplay_has_focus / is_chat_composing gate the key.

const ACTION := &"hood_rp_door_lock"   # L by default (parts/binds.gd)

var hood
var net: Node
var _pid := ""
var _locked := false
var _target_id := 0      # the Interactable the hint belongs to


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	# read by patches/door_prompt_hint.gd, which puts the hint under the game's own door prompt
	Engine.set_meta(&"hood_rp_door_key", self)


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_door_key") and Engine.get_meta(&"hood_rp_door_key") == self:
		Engine.remove_meta(&"hood_rp_door_key")


func _process(_delta: float) -> void:
	_pid = _looked_at_pid()


## The line shown under the door prompt (world_prompt.gd `track`, its `extra` line), or "" for any other target.
func hint_for(target_id: int) -> String:
	if _pid == "" or target_id != _target_id:
		return ""
	return "[%s]  " % _key_text() + (hood.t("Unlock door") if _locked else hood.t("Lock door"))


## The lock key as the game writes it (parts/binds.gd), L if that part is missing.
func _key_text() -> String:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	return String(binds.key_text("door_lock")) if binds != null and binds.has_method(&"key_text") else "L"


func _unhandled_input(event: InputEvent) -> void:
	if _pid == "" or not InputMap.has_action(ACTION) or not event.is_action_pressed(ACTION):
		return
	if UIManager.is_chat_composing() or not UIManager.gameplay_has_focus():
		return
	get_viewport().set_input_as_handled()
	net.request("door_lock", {"property_id": _pid, "locked": not _locked})


## The property id of the leased door the local player looks at, if the lease is theirs; else "".
func _looked_at_pid() -> String:
	if net == null or not net.active:
		return ""
	var player = UIManager.local_player
	if player == null or not is_instance_valid(player):
		return ""
	var controller = player.get(&"interaction")
	if controller == null:
		return ""
	var focused = controller.get(&"focused")
	if focused == null or not is_instance_valid(focused):
		return ""
	_target_id = focused.get_instance_id()
	var door: Node = focused
	while door != null and not door.has_method(&"_resolved_property_id"):
		door = door.get_parent()
	if door == null:
		return ""
	var pid: String = net.lease_of_door(door)
	if pid == "":
		return ""
	var lease: Variant = (net.shared("leases", {}) as Dictionary).get(pid)
	if not lease is Dictionary or not net.is_mine(String((lease as Dictionary).get("holder", ""))):
		return ""
	_locked = bool((lease as Dictionary).get("locked", true))
	return pid
