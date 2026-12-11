extends Node
## Hides the dedicated server's own player body (peer 1, the "host actor") on this PC.
##
## A dedicated HOOD server still spawns a body for itself. The server parks it out of the world (the community
## loader's server_mode.gd `_park_host_actor`: invisible, no collision, out of group "player"), but only on the
## server. The community loader also hid it on every player's PC; the game's built-in mod loader (HOOD 0.14.38) does
## not, so players saw a second copy of a body standing at the spawn, named "???" by parts/names.gd.
##
## Only hood_rp_server answers our ping, and it only runs on a dedicated server, so while RP is active peer 1 is
## always that host actor. Checked every half second, so a body that respawns or streams in again is caught too.
## Game parts used: WorldRuntime.current.players_root (world/world_runtime.gd), whose children are named by peer id.

const CHECK_EVERY := 0.5
const HOST_PEER := "1"

var hood
var net: Node
var _left := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in


func _process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	_left = CHECK_EVERY
	if not net.active or WorldRuntime.current == null or not is_instance_valid(WorldRuntime.current):
		return
	var root: Node = WorldRuntime.current.players_root
	if root == null:
		return
	var body := root.get_node_or_null(HOST_PEER) as Node3D
	if body == null or (not body.visible and not body.is_in_group(&"player")):
		return
	body.visible = false
	body.remove_from_group(&"player")   # keeps it out of names, interact and hands_up, which walk that group
	if body is CollisionObject3D:
		(body as CollisionObject3D).collision_layer = 0
		(body as CollisionObject3D).collision_mask = 0
