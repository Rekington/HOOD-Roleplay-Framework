extends Node
## Dumpster window gate (feature `job_tools`, server modules/job_tools.gd, docs/job_tools.md "Bins"). MIT, by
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
## The look prompt (F1.2; docs/city_bins.md): with `city_bins` on, whoever may not open bins reads "Dispose" and DISPOSE_LINE
## under it (patches/bin_prompt.gd asks line_for). A Trash Collector the server lets in (`bins` of trash_shift_state) keeps
## the game's own prompt. E does the same as before for both: the server decides.
##
## Game parts used, guarded: props/dumpster.gd group "dumpster", StorageContainer `interactable`,
## Interactable `window_gate` (a Callable(player) -> bool, also used by cash_safe.gd and garbage_grinder.gd) and
## `prompt_provider` (a Callable(player) -> String), Loc.verb_object.

const FEATURES := ["job_tools", "job_levels"]   # the server's job_tools gates bins only with both on
const GROUP := &"dumpster"
const CHECK_EVERY := 2.0
const DISPOSE := "Dispose"
const DISPOSE_LINE := "Anything that is put in this dumpster is only collectable by a bin-man"

var hood
var net: Node
var _left := 0.0
var _gate: Callable
var _collector := false        # the server's last word: bins open for us (licence, on shift)


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_gate = _may_open_here
	Engine.set_meta(&"hood_rp_bin_gate", self)
	net.on("trash_shift_state", _on_shift)
	net.active_changed.connect(func(_on: bool) -> void: _collector = false)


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
		var prompt: Variant = (it as Object).get(&"prompt_provider")
		if prompt is Callable and not (prompt as Callable).is_valid():
			(it as Object).set(&"prompt_provider", _prompt.bind(it))
		n += 1
	return n


## Does the game's own instant window open here? Only while RP bins are not on: then the server opens it.
func _may_open_here(_player: Node) -> bool:
	return not active()


func _on_shift(d: Variant) -> void:
	if d is Dictionary and (d as Dictionary).get("bins") is Dictionary:
		_collector = bool(((d as Dictionary)["bins"] as Dictionary).get("ok", false))


## Does E throw away here instead of opening? For everybody the server doesn't open bins for.
func disposes() -> bool:
	return active() and net.feature_on("city_bins") and not _collector


## Interactable.prompt_provider of a dumpster: "Dispose", or what the game would say.
func _prompt(_player: Node, it: Object) -> String:
	if disposes():
		return hood.t(DISPOSE)
	return Loc.verb_object(String(it.get(&"verb")), String(it.get(&"display_name")), it.get(&"name_context"))


## patches/bin_prompt.gd: the line under the look prompt of a dumpster, "" for anything else.
func line_for(target_id: int) -> String:
	if not disposes():
		return ""
	var it: Object = instance_from_id(target_id)
	return hood.t(DISPOSE_LINE) if it != null and it.get(&"window_gate") == _gate else ""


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
