extends Node
## Stand-ins for the community loader's dedicated server nodes, on a game that runs its own built-in mod loader.
##
## The dedicated server runs the community HOOD Mod Loader. Two of its nodes send RPCs to the same node path on every
## player's PC: /root/HoodModLoader/HoodDedicatedServer (server_mode.gd: `_rpc_dedicated_session_marker` on each
## join) and /root/HoodModLoader/HoodServerAdmin (server_admin.gd: `_rpc_announce` for the console's `announce`, and
## `_rpc_panel` / `_rpc_reply` for its F9 admin panel). A player on the game's built-in loader has no such nodes, so
## each of those RPCs logged "Node not found" errors and an announcement was never shown.
##
## This part adds a node of the same name at the same path, but only when the path is empty (so never on the
## community loader, which makes its own before any mod starts). Godot finds an RPC by node path and by its place in
## the node's sorted RPC list, so each stand-in carries every @rpc method of the real node with the same name,
## arguments and settings, even the ones only players send. They do nothing, except:
##   - the session marker is recorded (`dedicated_session`), since peer 1 is then the server's parked body
##     (hidden by parts/host_actor.gd);
##   - an announcement shows as the game's own toast, as the community loader does.
## The admin panel and voice chat are not ported.
##
## The newer dedicated server (docs/server_files.md) has the same two nodes under /root/HoodServer, and its admin node has one message more.
## So a second pair stands there, under a plain node of that name. Which server it is nobody has to know: only one of them ever speaks.
##
## Game parts used: hood.ui.toast (UIManager toasts). Removed again when hood_rp is turned off.

const LOADER := ^"/root/HoodModLoader"
const SERVER := &"HoodServer"
const MARKER_NAME := "HoodDedicatedServer"
const ADMIN_NAME := "HoodServerAdmin"
## UIManager.ToastKind.INFO and how long the community loader shows an announcement.
const TOAST_INFO := 0
const ANNOUNCE_SECONDS := 6.0
## Longest announcement shown; the server sends what its console typed.
const MAX_TEXT := 300

var hood
var net: Node
## True once this session's server said it is a dedicated server. Cleared when we leave it.
var dedicated_session := false
var _added: Array[Node] = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_install.call_deferred()   # the loader may still be adding its own children while mods start


func _install() -> void:
	var loader := get_node_or_null(LOADER)
	if loader == null:
		return
	if not multiplayer.server_disconnected.is_connected(_on_left):
		multiplayer.server_disconnected.connect(_on_left)
		multiplayer.connected_to_server.connect(_on_left)   # a new join starts unmarked
	if loader.get_node_or_null(MARKER_NAME) == null:
		var marker := MarkerStub.new()
		marker.name = MARKER_NAME
		marker.owner_part = self
		loader.add_child(marker)
		_added.append(marker)
	if loader.get_node_or_null(ADMIN_NAME) == null:
		var admin := AdminStub.new()
		admin.name = ADMIN_NAME
		admin.owner_part = self
		loader.add_child(admin)
		_added.append(admin)
	_install_newer()
	if not _added.is_empty():
		hood.log_info("added stand-ins for the community loader's server nodes: %s"
			% ", ".join(PackedStringArray(_added.map(func(n: Node) -> String: return String(n.name)))), "hood_rp")


## The pair of the newer server, under /root/HoodServer. Never on that server itself, which has its own there.
func _install_newer() -> void:
	var root := get_tree().root
	if Engine.has_meta(&"hood_server") or root.get_node_or_null(NodePath(SERVER)) != null:
		return
	var home := Node.new()
	home.name = SERVER
	var marker := MarkerStub.new()
	marker.name = MARKER_NAME
	marker.owner_part = self
	home.add_child(marker)
	var admin := NewerAdminStub.new()
	admin.name = ADMIN_NAME
	admin.owner_part = self
	home.add_child(admin)
	root.add_child(home)
	_added.append(home)


func _exit_tree() -> void:
	for node in _added:
		if is_instance_valid(node):
			node.queue_free()
	_added.clear()


func _on_left() -> void:
	dedicated_session = false


func _marked() -> void:
	if dedicated_session:
		return
	dedicated_session = true
	hood.log_info("this server is a dedicated server (session marker)", "hood_rp")


func _announce(text: String) -> void:
	var shown := text.strip_edges().substr(0, MAX_TEXT)
	if shown == "":
		return
	var message := "Admin: %s" % shown
	# Always logged, so a headless game (the tester) still records what the toast would say.
	hood.log_info("server announcement: %s" % message, "hood_rp")
	if DisplayServer.get_name() != "headless":
		hood.ui.toast(message, TOAST_INFO, ANNOUNCE_SECONDS)


## Same RPC as community loader server_mode.gd (one @rpc method).
class MarkerStub extends Node:
	var owner_part   # the dedicated_marker part; untyped so its own methods can be called

	@rpc("authority", "call_remote", "reliable")
	func _rpc_dedicated_session_marker() -> void:
		if multiplayer.is_server() or not is_instance_valid(owner_part):
			return
		owner_part._marked()


## Same RPCs as community loader server_admin.gd, in the same order (five @rpc methods).
class AdminStub extends Node:
	var owner_part   # the dedicated_marker part; untyped so its own methods can be called

	@rpc("authority", "call_local", "reliable")
	func _rpc_announce(text: String) -> void:
		if is_instance_valid(owner_part):
			owner_part._announce(text)

	@rpc("any_peer", "call_remote", "reliable")
	func _rpc_hello() -> void:
		pass   # sent by players to the server; never runs here

	@rpc("any_peer", "call_remote", "reliable")
	func _rpc_cmd(_line: String) -> void:
		pass   # sent by players to the server; never runs here

	@rpc("authority", "call_remote", "reliable")
	func _rpc_panel(_group: String, _players: Array) -> void:
		pass   # the F9 admin panel is not ported

	@rpc("authority", "call_remote", "reliable")
	func _rpc_reply(_text: String, _players: Array) -> void:
		pass   # the F9 admin panel is not ported


## Same RPCs as the newer server's server_admin.gd (six @rpc methods).
class NewerAdminStub extends Node:
	var owner_part   # the dedicated_marker part; untyped so its own methods can be called

	@rpc("authority", "call_local", "reliable")
	func _rpc_announce(text: String) -> void:
		if is_instance_valid(owner_part):
			owner_part._announce(text)

	@rpc("any_peer", "call_remote", "reliable")
	func _rpc_hello(_key: String) -> void:
		pass   # sent by players to the server; never runs here

	@rpc("any_peer", "call_remote", "reliable")
	func _rpc_cmd(_line: String) -> void:
		pass   # sent by players to the server; never runs here

	@rpc("authority", "call_remote", "reliable")
	func _rpc_panel(_group: String, _players: Array) -> void:
		pass   # the F9 admin panel is not ported

	@rpc("authority", "call_remote", "reliable")
	func _rpc_reply(_text: String, _players: Array) -> void:
		pass   # the F9 admin panel is not ported

	@rpc("authority", "call_remote", "reliable")
	func _rpc_key(_key: String) -> void:
		pass   # the panel's secret key: nothing of ours keeps it
