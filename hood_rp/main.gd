extends Node
## HOOD RP client mod. Shows and asks; never decides. All rules and data live in hood_rp_server on a dedicated server.
## net.gd talks to the server; views/ holds every screen. See PROTOCOL.md in the repo root.

const MOD := "hood_rp"
## Screens loaded first, in this order, if the file exists; then any other views/*.gd in name order (so a new screen
## needs no edit here). Each one: extends Node, func setup(hood, net) -> void. Files that are helpers, not screens
## (phone_row.gd, roadmap.gd), are listed in NOT_PIECES.
## They register their own windows (hood.ui.window) and keys. The HUD tag is separate (owned_tag.gd).
const VIEWS := ["character_create", "id_card", "lease_window", "phone_layout", "door_key", "vault_window", "bag_window"]
## Client logic that is not a screen, in parts/, loaded before the views. Same setup(hood, net); same rule for files
## not listed.
const PARTS := ["identity", "names", "alerts"]
## Helper scripts in views/ or parts/ that other files load; never loaded as pieces.
## voice_steam.gd: parts/voice.gd makes its own copy. The selftest_* parts stay pieces: parts/selftest.gd reaches
## them through `views`.
const NOT_PIECES := ["phone_row", "roadmap", "voice_steam", "kidnap_placer", "evidence_shapes"]

var hood
var net: Node
var tag: Label
var views := {}


func _mod_init(api, mod: Dictionary) -> void:
	hood = api
	# A modded game must never send Report a Bug / Feedback to the developer: with no endpoint nothing can be sent
	# (ui/bug_report.gd reads it on every send). The buttons are hidden too (mod.json). Players use /report instead.
	ProjectSettings.set_setting("hood/feedback/endpoint", "")
	ProjectSettings.set_setting("hood/feedback/key", "")
	if _is_dedicated():
		return  # the server itself runs hood_rp_server, not this
	var dir := String(mod["_dir"])
	# not tied to RP being active: the hang hits any join to a world where you have no character yet
	_add(dir, "join_fix.gd", "HoodRpJoinFix")
	net = _add(dir, "net.gd", "HoodRpNet")
	net.setup(hood, String(mod.get("version", "?")))
	net.active_changed.connect(_on_active_changed)
	var tag_script: Script = load(dir.path_join("views/owned_tag.gd"))
	hood.ui.add_hud(func() -> Control:
		tag = tag_script.new()
		tag.setup(hood, net)
		return tag, MOD)
	var hooks_before: Variant = (PhoneWindow as Script).get(&"built_hooks")
	var first_hook := (hooks_before as Array).size() if hooks_before is Array else -1
	for part_name: String in _piece_names(dir, "parts", PARTS):
		_load_piece(dir, "parts", part_name)
	for view_name: String in _piece_names(dir, "views", VIEWS):
		_load_piece(dir, "views", view_name)
	hood.log_info("client loaded, parts and views: %s" % ", ".join(PackedStringArray(views.keys())), MOD)
	# Are the script patches live? Older HOOD builds: the loader's phone patch makes PhoneWindow.APPS writable, so a
	# read-only APPS means the game runs its original scripts (v0.9-Arcane: docs/loader_arcane_itemdb_bug.md). HOOD
	# 0.14.38 ships APPS writable itself (docs/research/loader_patch_failures.md), so there this check can't tell and
	# never fires; the server's SELF-CHECK (every patch of ours, by name) is the real check. Reading a script's
	# source to tell instead is flagged by Mod Guard, so we don't.
	if PhoneWindow.APPS.is_read_only():
		hood.log_error("SCRIPT PATCHES ARE NOT LIVE: the game runs its original scripts (phone apps, phone key, doors "
			+ "won't follow RP). Check the HOOD Mod Loader version (docs/loader_arcane_itemdb_bug.md).", MOD)
	_hook_phone_build()
	_catch_up_phone.call_deferred(first_hook)   # queued after phone_layout's _add_placeholders: sorted and nested first


## HOOD's build of 2026-12-08 (still labelled 0.14.36) changed the phone's screen build, so the loader's "screen
## built hook" patch no longer finds its text and never fires: our apps got no pages and the nine-icon layout
## (views/phone_layout.gd and every `hood.phone.on_built`) never ran. That build has its own list of build hooks
## (PhoneWindow.built_hooks, run at the same point the loader's patch ran), so we hand the loader's phone_built to it.
## Older builds have no such list: the loader's own patch does it there.
func _hook_phone_build() -> void:
	var script: Script = PhoneWindow
	var hooks: Variant = script.get(&"built_hooks")
	if not hooks is Array:
		return
	(hooks as Array).append(_on_phone_screen_built)
	hood.log_info("phone build: using the game's PhoneWindow.built_hooks", MOD)


## The game's built-in mod loader (HOOD 0.14.38) starts mods after the main scene is ready, and the phone window is
## part of that scene: its screen is already built, so none of our `hood.phone.on_built` hooks ran on it (no layout,
## no nesting, no Economy or Contacts pages). The community loader started mods before the scene, so the hooks ran
## (there the phone is either not built yet at this point or already seen by our layout: nothing to do).
## Here, once every part and view has loaded, and one frame later (every mod's `hood.phone.add_app` is in, and the
## icons those calls rebuilt and queued for deletion are gone): if the phone is built and our layout has not seen it,
## rebuild its grid and pages once from the (now sorted) app list, with every view set up, and run our hooks on it, as
## its own build would have. The current icons are taken out of the grid first, so the new ones get their own
## "App_<id>" names instead of generated ones (views/phone_layout.gd copes with generated names too).
func _catch_up_phone(first_hook: int) -> void:
	if _phone_to_catch_up() == null or not is_inside_tree():
		return
	await get_tree().process_frame
	var phone: Object = _phone_to_catch_up()
	if phone == null:
		return
	var root: Variant = phone.get(&"_screen_fx")
	if not root is Control:
		return
	if phone.has_method(&"rebuild_app_grid"):
		var grid: Variant = phone.get(&"_apps_box")
		var old: Variant = phone.get(&"_app_buttons")
		if grid is Node and old is Array:
			for btn: Variant in (old as Array).duplicate():
				if is_instance_valid(btn) and btn is Node and (btn as Node).get_parent() == grid:
					(grid as Node).remove_child(btn as Node)   # rebuild_app_grid still frees it
		phone.call(&"rebuild_app_grid")
	var hooks: Variant = (PhoneWindow as Script).get(&"built_hooks")
	if not hooks is Array or first_hook < 0:
		return
	for i in range(first_hook, (hooks as Array).size()):
		var hook: Callable = (hooks as Array)[i]
		if hook.is_valid():
			hook.call(phone, root)
	hood.log_info("phone: our layout and pages put on the phone built before the mods started", MOD)


## The phone window if it is built and our layout has not seen it yet, else null.
func _phone_to_catch_up() -> Object:
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	if phone == null or phone.get(&"_apps_box") == null:
		return null   # not built yet: its own build runs the hooks
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout != null and (layout.get(&"_phones") as Array).has(phone):
		return null   # our hooks already ran on it
	return phone


## Runs the loader's phone build once per screen: skipped when its pages are already there (a loader that fires it
## itself again).
func _on_phone_screen_built(phone: Object, root: Control) -> void:
	for child: Node in root.get_children():
		if String(child.name).begins_with("ModApp_hood_rp"):
			return
	var loader: Node = get_node_or_null(^"/root/HoodModLoader")
	if loader != null and loader.has_method(&"phone_built"):
		loader.call(&"phone_built", phone, root)


func _on_active_changed(on: bool) -> void:
	hood.log_info("RP %s" % ("active" if on else "off"), MOD)
	if not on and is_instance_valid(tag):
		tag.show_holder("", false)


## `first` in its order, then every other <folder>/*.gd in name order, minus NOT_PIECES.
func _piece_names(dir: String, folder: String, first: Array) -> Array[String]:
	var names: Array[String] = []
	names.assign(first)
	var extra: Array[String] = []
	for file: String in DirAccess.get_files_at(dir.path_join(folder)):
		var base := file.get_basename()
		if file.ends_with(".gd") and not names.has(base) and not NOT_PIECES.has(base):
			extra.append(base)
	extra.sort()
	names.append_array(extra)
	return names


func _load_piece(dir: String, folder: String, piece: String) -> void:
	var file := "%s/%s.gd" % [folder, piece]
	if not FileAccess.file_exists(dir.path_join(file)):
		return
	var node := _add(dir, file, "%s_%s" % [folder.capitalize(), piece])
	node.setup(hood, net)
	views[piece] = node


func _add(dir: String, file: String, node_name: String) -> Node:
	var node: Node = load(dir.path_join(file)).new()
	node.name = node_name
	add_child(node)
	return node


## True when this HOOD was started as a loader dedicated server (--hood-server). Reads only the launch options,
## so it is already right inside _mod_init.
func _is_dedicated() -> bool:
	var server_mode = hood.loader.get("server_mode")
	if server_mode == null and Engine.has_meta(&"hood_server"):   # the new server files (docs/server_files.md)
		server_mode = Engine.get_meta(&"hood_server").get("server_mode")
	return server_mode != null and server_mode.has_method(&"launch_requested") and server_mode.launch_requested()
