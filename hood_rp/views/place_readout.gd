extends Node
## Who leases it, shown at the place (CYCLES.md). Reads the server's shared `place_info` table
## (hood_rp_server modules/place_info.gd) and the shared `leases` table; decides nothing.
## Copyright (c) 2026 Rekington. All rights reserved (private test build, see LICENSE).
##
## At the door: the game's own world prompt (world_prompt.gd `track`) has a detail line and a coloured status line,
## the ones the money printer readout fills through hud.gd `_readout_of`. For a door the HUD leaves both empty, so
## patches/place_readout_prompt.gd asks lines_for(target_id) and fills them:
##   your own place:   "Your place"            / "1d 4h left"    (green, yellow under 2 game hours)
##   someone else's:   "Leased by <name>"      / "1d 4h left"    (dim)
##   names hidden:     "Leased"                                  (server setting, see docs/place_readout.md)
##   free:             "Free to lease"         / "$500 a day"    (money green)
## The name is the holder's character name (the plate name), never the account.
##
## On the map: property pins (map_window.gd, CompassCatalog.property_mark) carry the tooltip body as the pin's
## "body" meta, vanilla "Garage  ·  <plate name>". While the map is open, every MAP_EVERY seconds each listed
## place's body becomes "Garage  ·  Leased by <name>, 1d 4h left" (or "Your place, ..." / "Leased"), and the open
## tooltip is redrawn with map_window.gd `_show_tip`, so it counts down too. The map only pins places the game counts
## as owned (CompassCatalog.owned_property_ids), so free places get a landmark instead (below).
##
## Place landmarks (2026-12-10; before, The Crib only): the game pins a place only while the household owns it, and on
## an RP server a place is owned only while someone leases it, so every free flat, garage and building (The Crib too)
## had no icon on the map. While RP is on, each listed place (the shared place_info table) that the game does not pin
## gets a Node3D at its entrance (RealEstate.entrance_position) in the group of its kind, a CompassCatalog.register
## source per kind (LANDMARKS: house, garage or block glyph), so map_window.gd and the compass pin it like a shop. Its
## title is the place's listing name and its tooltip the lease line. A place someone leases has the game's OWNED pin
## instead. Nothing changes who owns anything.
##
## The door's "not yours" line: swing_door.gd `@export var locked_property_message` ("Not yours. Buy it in the
## Mission Planner.") becomes "Not yours. Lease it in the Leases app on your phone." on doors of leasable places and
## "Not yours." on other property doors, while RP is active (the server does the same for the toast it sends). Set back
## to the vanilla text when RP turns off.
##
## Game parts used (decompiled scripts): player.gd `interaction` (InteractionController) and its `focused`
## Interactable; swing_door.gd `_resolved_property_id()`; real_estate.gd `property_building`, `row` ("apt") and
## building_interior.gd `apartment_doors` (flat doors carry no property id; same rule as net.gd `lease_of_door`);
## UIManager.find_window(&"map"), map_window.gd `pins_layer`, `_hover`, `_show_tip`; MapIcon `mark` {kind, id}.

const MOD := "hood_rp"
const META := &"hood_rp_place_readout"
const DAY := 86400
const WARN_UNDER := 7200          # game seconds: 2 game hours = 1 real minute
const MAP_EVERY := 0.5            # real seconds between map tooltip updates
const DOOR_PASS := 1.0            # real seconds between passes over newly added doors
const VANILLA_MESSAGE := "Not yours. Buy it in the Mission Planner."
const LEASE_MESSAGE := "Not yours. Lease it in the Leases app on your phone."
const NOT_YOURS := "Not yours."
const BODY0 := &"hood_rp_body0"   # the pin's vanilla tooltip body, kept to rebuild ours from
const SEP := "  ·  "             # map_window / compass_catalog.gd property_mark separator
## Landmark sources by listing kind: CompassCatalog source id (the pin's mark "kind") is also the group.
const LANDMARKS := {
	&"flat": {"id": &"hood_rp_place_flat", "glyph": &"house", "label": "Flat", "far": 25.0},
	&"garage": {"id": &"hood_rp_place_garage", "glyph": &"garage", "label": "Garage", "far": 40.0},
	&"building": {"id": &"hood_rp_place_building", "glyph": &"block", "label": "Building", "far": 40.0},
}
const PID_META := &"hood_rp_pid"
## The public parking (the Deck Street garage): where stored cars come out (hood_rp_server vehicles.gd
## public_parking), pinned while the vehicles feature is on. The pin stands at the middle of the game's roof-car quest
## sockets on that garage (PARKING_SOCKETS, the first id the map has, the same rule as the server), on the ground;
## PARKING_AT only until the world has them. Through v0.2.106 it was (31, 25), a rough heist map hint on another block.
const PARKING_ID := &"hood_rp_public_parking"
## The licensed Gun Dealer (2026-12-12; I4 playtest "no marker for the new legal gunstore"): hood_rp_server
## modules/gun_markets.gd shares GUN_KEY {on, name, at, post, door} with the street building's door; a pin there for
## everyone (legal, police too). The game's own "Gun shop" pin of the dealer NPC near it (gun_vendor within GUN_NEAR
## metres of the post) is hidden so the shop has one pin, not two.
## The black market dealer downstairs (blackmarket_vendor) keeps the game's own BLACK MARKET pin, as it always had
## (only while that NPC is in this client's world), except on a police phone (police phones show nothing illegal):
## there it is hidden. Hiding uses the meta the game's compass_catalog.gd `places` skips (`build_ghost`), set and
## cleared only by us (HIDE_META marks the ones we set).
const GUN_ID := &"hood_rp_gun_dealer"
const GUN_KEY := "gun_dealer"
const GUN_TITLE := "Gun Dealer"
const GUN_LABEL := "Licensed guns, legal. Each one gets a serial in your name."
const GUN_NEAR := 25.0
const GHOST_META := &"build_ghost"
const HIDE_META := &"hood_rp_pin_hidden"
const PARKING_AT := Vector3(-75.3, 0.0, 114.7)
const PARKING_SOCKETS: Array[StringName] = [&"downtown_bomb_car", &"bomb_car"]
const PARKING_TITLE := "Public parking"
## The parking attendant on the bottom floor brings your stored cars up (hood_rp_server modules/parking.gd).
const PARKING_LABEL := "Your cars come out on the lowest free floor. Ask the attendant on the ground floor."

var hood
var net: Node
var _target_id := 0       # the focused Interactable's instance id
var _pid := ""            # the listed place whose door it is, or ""
var _door_pids := {}      # door instance id -> pid ("" = not a listed place's door), cleared when the table changes
var _new_doors: Array = []
var _door_wait := 0.0
var _map_wait := 0.0
var _landmarks := {}      # pid -> Node3D at that free place's entrance
var _parking: Node3D = null
var _gun: Node3D = null       # the Gun Dealer pin (GUN_ID)
var _parking_spot := Vector3.INF   # from the quest sockets once found (_parking_at)


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)   # read by patches/place_readout_prompt.gd
	net.shared_changed.connect(_on_shared_changed)
	net.active_changed.connect(_on_active_changed)
	(Engine.get_main_loop() as SceneTree).node_added.connect(_on_node_added)
	_register_landmarks()


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ for the prompt patch

## [detail, status, status colour] for the world prompt of the Interactable `target_id`, or [] to leave it alone.
func lines_for(target_id: int) -> Array:
	if _pid == "" or target_id != _target_id or not _active():
		return []
	var info := _info(_pid)
	if info.is_empty():
		return []
	var lease := _lease(_pid)
	if not lease.is_empty() and net.is_mine(String(lease.get("holder", ""))):
		var left := _left(int(lease.get("ends_at", 0)))
		return [hood.t("Your place"), _left_text(left), UITheme.WARN if left < WARN_UNDER else UITheme.GOOD]
	if bool(info.get("leased", false)) or not lease.is_empty():
		var who := _who(info)
		if who == "":
			return [hood.t("Leased"), "", UITheme.TEXT_DIM]
		return [who, _left_text(_left(int(info.get("ends_at", 0)))), UITheme.TEXT_DIM]
	var price: String = GameState.format_money(int(info.get("price_per_day", 0)))
	return [hood.t("Free to lease"), price + " " + hood.t("a day"), UITheme.MONEY]


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	var was := _pid
	_pid = _looked_at_pid()
	if _pid != was and _pid != "":
		var lines := lines_for(_target_id)
		hood.log_info("place readout: looking at %s: %s" % [_pid, " / ".join(PackedStringArray(
			lines.slice(0, 2).map(func(v: Variant) -> String: return String(v))))], MOD)
	_door_wait -= delta
	if _door_wait <= 0.0:
		_door_wait = DOOR_PASS
		_door_pass()
	_map_wait -= delta
	if _map_wait <= 0.0:
		_map_wait = MAP_EVERY
		_sync_landmarks()
		_update_map()


## The listed place whose door the local player looks at, or "".
func _looked_at_pid() -> String:
	_target_id = 0
	if not _active():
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
	return _pid_of_door(door)


func _pid_of_door(door: Node) -> String:
	var key := door.get_instance_id()
	if _door_pids.has(key):
		return String(_door_pids[key])
	var table := _table()
	var found := ""
	var own := String(door.call(&"_resolved_property_id"))
	if own != "" and table.has(own):
		found = own
	else:
		for pid: String in table:
			var id := StringName(pid)
			if RealEstate.kind_of(id) != &"flat":
				continue
			var b = RealEstate.property_building(id)
			if b != null and b.apartment_doors(int(RealEstate.row(id).get("apt", 0))).has(door):
				found = pid
				break
	_door_pids[key] = found
	return found


# ------------------------------------------------------------------ map tooltip

func _update_map() -> void:
	if not _active():
		return
	var map = UIManager.find_window(&"map")
	if map == null or not is_instance_valid(map) or not bool(map.get(&"is_open")):
		return
	var layer = map.get(&"pins_layer")
	if layer == null or not is_instance_valid(layer):
		return
	var hovered = map.get(&"_hover")
	var table := _table()
	for pin: Node in (layer as Node).get_children():
		var mark: Variant = pin.get(&"mark")
		if not mark is Dictionary:
			continue
		var kind := String((mark as Dictionary).get("kind", ""))
		var pid := ""
		if kind == "property":
			pid = String((mark as Dictionary).get("id", ""))
		elif kind.begins_with("hood_rp_place_"):
			var node: Variant = (mark as Dictionary).get("node")
			if node is Node and is_instance_valid(node):
				pid = String((node as Node).get_meta(PID_META, ""))
				var title := String(RealEstate.row(StringName(pid)).get("name", ""))
				if title != "" and String(pin.get_meta(&"title", "")) != title:
					pin.set_meta(&"title", title)
		if pid == "" or not table.has(pid):
			continue
		if not pin.has_meta(BODY0):
			pin.set_meta(BODY0, String(pin.get_meta(&"body", "")))
		var role := String(pin.get_meta(BODY0)).get_slice(SEP, 0)
		var line := _map_line(pid)
		var body := role + SEP + line if role != "" and line != "" else (line if line != "" else String(pin.get_meta(BODY0)))
		if String(pin.get_meta(&"body", "")) == body:
			continue
		pin.set_meta(&"body", body)
		if hovered == pin and map.has_method(&"_show_tip"):
			map.call(&"_show_tip", pin)


## Is the game's own pin of this NPC hidden by us (a gun_vendor at our Gun Dealer pin, or the black market dealer on a
## police phone)? For the tester.
func pin_hidden(npc: Node) -> bool:
	return npc != null and is_instance_valid(npc) and npc.has_meta(HIDE_META)


## The landmark sources, each only once (CompassCatalog keeps registered sources in a static list; checked again
## on every map sync).
func _register_landmarks() -> void:
	var have := {}
	for src: Dictionary in CompassCatalog.all_sources():
		have[StringName(src.get("id", &""))] = true
	for kind: StringName in LANDMARKS:
		var look: Dictionary = LANDMARKS[kind]
		if have.has(look["id"]):
			continue
		CompassCatalog.register({"id": look["id"], "group": look["id"], "color": CompassCatalog.FLAT_COLOR,
			"glyph": look["glyph"], "title": look["label"], "label": look["label"], "far": look["far"]})
	if not have.has(GUN_ID):
		CompassCatalog.register({"id": GUN_ID, "group": GUN_ID, "color": Color(0.86, 0.28, 0.24), "glyph": &"gun",
			"title": GUN_TITLE, "label": GUN_LABEL, "far": 60.0})
	if not have.has(PARKING_ID):
		CompassCatalog.register({"id": PARKING_ID, "group": PARKING_ID, "color": Color(0.36, 0.62, 0.95),
			"glyph": &"car", "title": PARKING_TITLE, "label": PARKING_LABEL, "far": 60.0})


## One landmark per listed place the game doesn't pin (not owned, so free to lease), at its entrance, while RP is on.
## Places leased since, or gone from the table, lose theirs.
func _sync_landmarks() -> void:
	_register_landmarks()   # G7: again each pass, so the Public parking pin source is never missing from the list
	var want := {}
	if _active() and RealEstate != null and GameState != null:
		for pid: String in _table():
			var id := StringName(pid)
			if GameState.owns_property(id) or not LANDMARKS.has(RealEstate.kind_of(id)):
				continue
			var at := RealEstate.entrance_position(id)
			if at != Vector3.ZERO:
				want[pid] = at
	for pid: String in _landmarks.keys():
		if not want.has(pid) or not is_instance_valid(_landmarks[pid]):
			if is_instance_valid(_landmarks[pid]):
				(_landmarks[pid] as Node).queue_free()
			_landmarks.erase(pid)
	var parking: bool = _active() and net.feature_on("vehicles")
	if parking and (_parking == null or not is_instance_valid(_parking)):
		_parking = Node3D.new()
		_parking.name = "HoodRpPublicParking"
		_parking.add_to_group(PARKING_ID)
		add_child(_parking)
	if parking and _parking.global_position != _parking_at():
		_parking.global_position = _parking_at()
	elif not parking and _parking != null:
		if is_instance_valid(_parking):
			_parking.queue_free()
		_parking = null
	_sync_gun_pin()
	var added := 0
	for pid: String in want:
		var node: Node3D = _landmarks.get(pid)
		if node == null:
			node = Node3D.new()
			node.name = "HoodRpPlace_" + pid.validate_node_name()
			node.set_meta(PID_META, pid)
			node.add_to_group(StringName(LANDMARKS[RealEstate.kind_of(StringName(pid))]["id"]))
			add_child(node)
			_landmarks[pid] = node
			added += 1
		if node.global_position != want[pid]:
			node.global_position = want[pid]
	if added > 0:
		hood.log_info("place readout: %d free places pinned on the map (%d in all)" % [added, _landmarks.size()], MOD)


## The Gun Dealer pin from the server's GUN_KEY, and which of the game's own vendor pins are hidden (see GUN_ID).
func _sync_gun_pin() -> void:
	var info: Variant = net.shared(GUN_KEY, {}) if _active() else {}
	var at := Vector3.INF
	if info is Dictionary and bool((info as Dictionary).get("on", false)) and (info as Dictionary).get("at") is Array \
			and ((info as Dictionary)["at"] as Array).size() == 3:
		var a: Array = (info as Dictionary)["at"]
		at = Vector3(float(a[0]), float(a[1]), float(a[2]))
	if at != Vector3.INF:
		if _gun == null or not is_instance_valid(_gun):
			_gun = Node3D.new()
			_gun.name = "HoodRpGunDealer"
			_gun.add_to_group(GUN_ID)
			add_child(_gun)
			hood.log_info("place readout: Gun Dealer pinned at (%.1f, %.1f, %.1f)" % [at.x, at.y, at.z], MOD)
		if _gun.global_position != at:
			_gun.global_position = at
	elif _gun != null:
		if is_instance_valid(_gun):
			_gun.queue_free()
		_gun = null
	var post := at
	if info is Dictionary and (info as Dictionary).get("post") is Array and ((info as Dictionary)["post"] as Array).size() == 3:
		var p: Array = (info as Dictionary)["post"]
		post = Vector3(float(p[0]), float(p[1]), float(p[2]))
	var police := _police_phone()
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		var npc := node as Npc
		if npc == null or not is_instance_valid(npc):
			continue
		var hidden_pin := false
		if npc.archetype == &"gun_vendor":
			hidden_pin = post != Vector3.INF and npc.global_position.distance_to(post) <= GUN_NEAR
		elif npc.archetype == &"blackmarket_vendor":
			hidden_pin = police
		if hidden_pin and not npc.has_meta(GHOST_META):
			npc.set_meta(GHOST_META, true)
			npc.set_meta(HIDE_META, true)
		elif not hidden_pin and npc.has_meta(HIDE_META):
			npc.remove_meta(GHOST_META)
			npc.remove_meta(HIDE_META)


## Is this a police phone (views/phone_layout.gd police_phone: police phones show nothing illegal)?
func _police_phone() -> bool:
	var phone = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return phone != null and phone.has_method(&"police_phone") and bool(phone.police_phone())


## Where the public parking pin stands: the middle of the first PARKING_SOCKETS id the map has, on the ground (kept
## once found), else PARKING_AT.
func _parking_at() -> Vector3:
	if _parking_spot != Vector3.INF:
		return _parking_spot
	if not is_inside_tree():
		return PARKING_AT
	for id: StringName in PARKING_SOCKETS:
		var nodes: Array = QuestSocket.all_of(id, get_tree())
		if nodes.is_empty():
			continue
		var sum := Vector3.ZERO
		for node: Variant in nodes:
			sum += (node as Node3D).global_position
		sum /= float(nodes.size())
		_parking_spot = Vector3(sum.x, 0.0, sum.z)
		hood.log_info("place readout: public parking pin at (%.1f, %.1f) from %d %s socket(s)" % [_parking_spot.x,
			_parking_spot.z, nodes.size(), id], MOD)
		return _parking_spot
	return PARKING_AT


## "Leased by Cornilius Reddington, 1d 4h left", "Your place, 1d 4h left", "Leased", "Free to lease, $500 a day".
func _map_line(pid: String) -> String:
	var info := _info(pid)
	var lease := _lease(pid)
	if not lease.is_empty() and net.is_mine(String(lease.get("holder", ""))):
		return "%s, %s" % [hood.t("Your place"), _left_text(_left(int(lease.get("ends_at", 0))))]
	if bool(info.get("leased", false)) or not lease.is_empty():
		var who := _who(info)
		if who == "":
			return hood.t("Leased")
		return "%s, %s" % [who, _left_text(_left(int(info.get("ends_at", 0))))]
	return "%s, %s %s" % [hood.t("Free to lease"), GameState.format_money(int(info.get("price_per_day", 0))),
		hood.t("a day")]


# ------------------------------------------------------------------ door message

func _on_node_added(node: Node) -> void:
	if node is Node3D and node.has_method(&"_resolved_property_id"):
		_new_doors.append(node)


func _door_pass() -> void:
	if _new_doors.is_empty():
		return
	if not _active():
		_new_doors.clear()   # not an RP server: the vanilla text stays
		return
	var doors := _new_doors
	_new_doors = []
	for door: Variant in doors:
		if is_instance_valid(door) and (door as Node).is_inside_tree():
			_fix_door(door, true)


## Every door in the world: when RP turns on or off, and when the listed places change.
func _sweep_doors(rp_on: bool) -> void:
	var world := WorldRuntime.current
	if world == null or not world.is_inside_tree():
		return
	for door: Node in world.find_children("*", "Node3D", true, false):
		if door.has_method(&"_resolved_property_id"):
			_fix_door(door, rp_on)


func _fix_door(door: Node, rp_on: bool) -> void:
	var current: Variant = door.get(&"locked_property_message")
	if current == null or not (String(current) == VANILLA_MESSAGE or String(current) == LEASE_MESSAGE
			or String(current) == NOT_YOURS):
		return   # not a swing door, or another mod's wording
	var want := VANILLA_MESSAGE
	if rp_on:
		var pid := String(door.call(&"_resolved_property_id"))
		if pid == "":
			return   # no property: the game never shows the line
		want = LEASE_MESSAGE if _table().has(pid) else NOT_YOURS
	if String(current) != want:
		door.set(&"locked_property_message", want)


# ------------------------------------------------------------------ events

func _on_shared_changed(key: String, value: Variant) -> void:
	if key != "place_info":
		return
	_door_pids.clear()
	if value is Dictionary:
		hood.log_info("place readout: %d places from the server" % (value as Dictionary).size(), MOD)
	if _active():
		_sweep_doors(true)


func _on_active_changed(on: bool) -> void:
	_door_pids.clear()
	_new_doors.clear()
	_sweep_doors(on)


# ------------------------------------------------------------------ helpers

func _active() -> bool:
	return net != null and net.active


func _table() -> Dictionary:
	var table: Variant = net.shared("place_info", {})
	return table if table is Dictionary else {}


func _info(pid: String) -> Dictionary:
	var row: Variant = _table().get(pid)
	return row if row is Dictionary else {}


func _lease(pid: String) -> Dictionary:
	var leases: Variant = net.shared("leases", {})
	var row: Variant = (leases as Dictionary).get(pid) if leases is Dictionary else null
	return row if row is Dictionary else {}


## "Leased by <name>" (and the gang it is shared with), or "" when the server hides names.
func _who(info: Dictionary) -> String:
	var holder := String(info.get("holder_name", ""))
	if holder == "":
		return ""
	var gang := String(info.get("shared_gang_name", ""))
	if gang != "" and gang != holder:
		return "%s %s (%s %s)" % [hood.t("Leased by"), holder, hood.t("shared with"), gang]
	return "%s %s" % [hood.t("Leased by"), holder]


## Game seconds left until `ends_at` on the clock the server syncs (game_state.gd `clock()`).
func _left(ends_at: int) -> int:
	return maxi(ends_at - int(GameState.clock() * float(DAY)), 0)


## "1d 4h left", "5h 12m left" (same short form as the Leases app's chip).
func _left_text(seconds: int) -> String:
	var text := ""
	if seconds >= DAY:
		text = "%dd %dh" % [seconds / DAY, (seconds % DAY) / 3600]
	else:
		text = "%dh %dm" % [seconds / 3600, (seconds % 3600) / 60]
	return "%s %s" % [text, hood.t("left")]
