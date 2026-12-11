extends Node
## Dumpster window gate (feature `job_tools`, server modules/job_tools.gd, docs/job_tools.md "Bins"). All rights reserved, by
## Rekington. It only shows less; the server decides.
##
## E on a dumpster: the game opens the loot window on this client at once (gameplay/interactable.gd `activate_local`,
## `opens_window` "inventory"), before the server has a say, and the server opens it again for remote players
## (props/storage_container.gd `_on_interacted` -> `_open_ui` RPC). On an RP server the bins are for Trash Collectors
## (the trash_1 licence, on shift): the server refuses everyone else's E with a short line and never sends that RPC,
## but the instant local window still came up (empty, as the server masks the slots). So while RP is active and
## `job_tools` is on, every dumpster's Interactable gets a `window_gate` that says no: only the server's `_open_ui`
## opens the window, and only for a player it allowed. RP off or the switch off: the gate says yes, vanilla.
## A modified client gains nothing by skipping this: the slots it gets are masked and every move is refused on the
## server.
##
## Game parts used, guarded: props/dumpster.gd group "dumpster", StorageContainer `interactable`,
## Interactable `window_gate` (a Callable(player) -> bool, also used by cash_safe.gd and garbage_grinder.gd).

const FEATURES := ["job_tools", "job_levels"]   # the server's job_tools gates bins only with both on
const GROUP := &"dumpster"
const CHECK_EVERY := 2.0

var hood
var net: Node
var _left := 0.0
var _gate: Callable


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_gate = _may_open_here
	Engine.set_meta(&"hood_rp_bin_gate", self)


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_bin_gate") and Engine.get_meta(&"hood_rp_bin_gate") == self:
		Engine.remove_meta(&"hood_rp_bin_gate")


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = CHECK_EVERY
	gate_all()


## Puts our gate on every dumpster that has none yet. How many dumpsters carry it now.
func gate_all() -> int:
	if not is_inside_tree():
		return 0
	var n := 0
	for bin: Node in get_tree().get_nodes_in_group(GROUP):
		var it: Variant = bin.get(&"interactable")
		if not it is Object or not is_instance_valid(it):
			continue
		var current: Variant = (it as Object).get(&"window_gate")
		if not current is Callable:
			continue   # an Interactable without window_gate: leave it vanilla
		if (current as Callable).is_valid() and current != _gate:
			continue   # someone else's gate: theirs stays
		if current != _gate:
			(it as Object).set(&"window_gate", _gate)
		n += 1
	return n


## Does the game's own instant window open here? Only while RP bins are not on: then the server opens it.
func _may_open_here(_player: Node) -> bool:
	return not active()


## Are bins server-gated now (RP active and job_tools with job_levels on)?
func active() -> bool:
	if net == null or not net.active:
		return false
	for feature: String in FEATURES:
		if not net.feature_on(feature):
			return false
	return true


## For the tester: does this dumpster carry our gate?
func gated(bin: Node) -> bool:
	var it: Variant = bin.get(&"interactable") if bin != null else null
	if not it is Object or not is_instance_valid(it):
		return false
	return (it as Object).get(&"window_gate") == _gate
