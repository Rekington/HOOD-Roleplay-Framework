extends Label
## HUD tag: OWNED in green if the place you stand in is yours, red if someone else's, nothing if it is free.
## Every 0.25 s it finds the leased property the local player stands in (real_estate.gd `holds(id, at)`), looks up its
## holder in the server's shared "leases" table and asks `net.is_mine`. It only reads; the server decides who owns what.

const GREEN := Color(0.35, 0.9, 0.45)
const RED := Color(0.95, 0.3, 0.3)
const EVERY := 0.25

var hood
var net: Node
var _wait := 0.0
var _shown := "-"   # holder currently shown, so the label is only touched when it changes


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	name = "HoodRpOwnedTag"
	text = ""
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	position.y = 24


## holder "" = free. mine = the holder is the local player (or, later, their gang).
func show_holder(holder: String, mine: bool) -> void:
	if holder.is_empty():
		text = ""
		return
	text = hood.t("OWNED")
	add_theme_color_override("font_color", GREEN if mine else RED)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = EVERY
	var holder := _holder_here() if net != null and net.active else ""
	var key := holder + ("|me" if holder != "" and net.is_mine(holder) else "")
	if key == _shown:
		return
	_shown = key
	show_holder(holder, holder != "" and net.is_mine(holder))


## Holder of the leased property the local player stands in, or "".
func _holder_here() -> String:
	var player = hood.player()
	if not is_instance_valid(player) or not player is Node3D:
		return ""
	var leases: Variant = net.shared("leases", {})
	if not leases is Dictionary:
		return ""
	var at := (player as Node3D).global_position + Vector3.UP * 0.5
	for pid: Variant in leases:
		var entry: Variant = leases[pid]
		if entry is Dictionary and RealEstate.holds(StringName(str(pid)), at):
			return String((entry as Dictionary).get("holder", ""))
	return ""
