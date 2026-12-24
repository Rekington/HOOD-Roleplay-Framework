extends Node
## Tester checks for the home network: server modules/netmap.gd and the items (hood_rp/net_item.gd). Run by
## parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Same shape as parts/selftest_hearth.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
##
## Checks (CHECKS):
##   homenet_engine   net_world {op: "selftest"}: the server's own checks on scratch data all pass (data/net_check.gd,
##                    data/net_rules.gd, data/net_racks.gd, data/net_move.gd, data/net_upgrade.gd, data/shop_net.gd).
##   homenet_items    this client knows the boxes and the cable, and the hardware store sells them exactly while
##                    home_network is on, the managed boxes and the cheap plain prices with managed_boxes, and the words of
##                    patches/net_managed_warn.gd.
##   homenet_ports    every port of a box lies on its front, apart from the others; a rack and a computer have one.
##   homenet_shop     shop_fit_selftest {}: what goes in a shop, its back rooms in the real city, who may build there; and
##                    this client opens no shop to somebody who runs none.
##   homenet_targets  net_targets_selftest {}: the target of the Network Map (modules/net_targets.gd) on scratch data: every refusal, what
##                    is told without PressRoom, the names of machines, and that its asks go on to the ways that were there.
##   homenet_ask      an ask about a home that is not mine: refused in plain words while it is on, no answer while off.

const CHECKS := ["homenet_engine", "homenet_items", "homenet_ports", "homenet_shop", "homenet_ask", "homenet_targets"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0
const ENGINE := ["net_items", "net_walk", "net_computers", "net_mixed", "net_ports", "net_caps", "net_wire_all",
	"net_lookup", "net_printers", "net_miners", "net_gone", "net_setup", "net_wallet", "net_hidden", "net_shop", "net_steps", "net_rules", "net_settings", "net_rules_2", "net_managed", "net_racks", "net_rack_step", "net_crash_plug",
	"net_crash_unplug", "net_crash_no_room", "net_crash_line", "net_crash_gone", "net_crash_setup", "net_crash_lease",
	"net_crash_many", "net_crash_drop"]
const SOLD := ["hood_rp_net_hub", "hood_rp_net_switch", "hood_rp_net_cable", "hood_rp_tack"]

var hood
var net: Node
var NetItem: GDScript
var _on := false
var _engine: Array = []
var _answers: Array = []
var _shops: Array = []
var _aims: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	NetItem = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("net_item.gd"))
	net.on("netmap_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))
	net.on("shop_fit_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_shops.append((d as Dictionary).duplicate(true)))
	net.on("net_targets_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_aims.append((d as Dictionary).duplicate(true)))
	net.on("net_world_result", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	match check:
		"homenet_engine":
			return await _check_engine()
		"homenet_items":
			return _check_items()
		"homenet_ports":
			return _check_ports()
		"homenet_shop":
			return await _check_shop()
		"homenet_ask":
			return await _check_ask()
		"homenet_targets":
			return await _check_targets()
	return _fail("no home network check named " + check)


func _check_engine() -> Dictionary:
	await get_tree().create_timer(0.6).timeout
	var since := _engine.size()
	net.request("net_world", {"op": "selftest"})
	if not await _wait(func() -> bool: return _engine.size() > since):
		return _fail("no netmap_selftest_result within %.0f s" % WAIT)
	var d: Dictionary = _engine[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			return _fail("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")], d)
	for want: String in ENGINE:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_targets() -> Dictionary:
	await get_tree().create_timer(0.6).timeout
	var since := _aims.size()
	net.request("net_targets_selftest", {})
	if not await _wait(func() -> bool: return _aims.size() > since):
		return _fail("no net_targets_selftest_result within %.0f s" % WAIT)
	var d: Dictionary = _aims[since]
	var seen: Array = []
	for r: Dictionary in d.get("results", []):
		seen.append(String(r["name"]))
		if not bool(r["ok"]):
			return _fail("%s: %s" % [r["name"], r["detail"]], d)
	for want: String in ["targets_refusals", "targets_inside", "targets_names", "targets_wired"]:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_items() -> Dictionary:
	for id: String in SOLD + ["hood_rp_wifi", "hood_rp_net_mswitch", "hood_rp_net_mhub", "hood_rp_net_mrouter", "hood_rp_net_rackswitch"]:
		var item := ItemDB.get_item(StringName(id))
		if item == null or item.illegal:
			return _fail("this client does not know %s as a legal item" % id)
		if item.icon == null or item.icon.get_size() != Vector2(32, 32):
			return _fail("%s has no picture" % id)
		if (item.placeable_scene != null) != NetItem.BOXES.has(id):
			return _fail("%s can be placed: %s" % [id, item.placeable_scene != null])
	var on: bool = net.feature_on("home_network")
	var listed: Variant = net.shared("hardware_stock" if net.feature_on("hardware_store") else "furniture_stock", [])
	var seller := Npc.new()   # never in the world: only its shelf is read
	seller.archetype = &"hardware_vendor" if net.feature_on("hardware_store") else &"furniture_vendor"
	var shelf: Array = seller.shop_stock()
	seller.free()
	if shelf.has(&"hood_rp_net_mswitch") != (on and net.feature_on("managed_networks")):
		return _fail("the store sells Managed Switches: %s, with managed_networks: %s" % [shelf.has(&"hood_rp_net_mswitch"), net.feature_on("managed_networks")])
	var up: bool = on and net.feature_on("managed_networks") and net.feature_on("managed_boxes")
	var shops: bool = net.feature_on("shop_fit") and net.feature_on("businesses")
	if shelf.has(&"hood_rp_net_mhub") != up or shelf.has(&"hood_rp_net_mrouter") != (up and shops):
		return _fail("the store sells Managed Home Hubs: %s, Managed Routers: %s, with managed_boxes: %s" % [shelf.has(&"hood_rp_net_mhub"), shelf.has(&"hood_rp_net_mrouter"), up])
	if shelf.has(&"hood_rp_net_rackswitch") != (up and net.feature_on("rack_vlans")):
		return _fail("the store sells Managed Rack Switches: %s, with rack_vlans: %s" % [shelf.has(&"hood_rp_net_rackswitch"), net.feature_on("rack_vlans")])
	for id: String in NetItem.RACKS:
		var rack := ItemDB.get_item(StringName(id))
		if rack == null or rack.placeable_scene == null or not ItemDB.is_contraband(StringName(id)) or rack.icon == null:
			return _fail("this client does not know %s as a rack" % id)
	var plain: int = Npc.shop_price(ItemDB.get_item(&"hood_rp_net_hub"))
	if plain != (60 if up else 180):
		return _fail("a Home Hub costs $%d on this client, with managed_boxes: %s" % [plain, up])
	var part: Object = Engine.get_meta(&"hood_rp_net_items") if Engine.has_meta(&"hood_rp_net_items") else null
	if part == null or (String(part.warning_for(&"hood_rp_net_mhub")) != "") != up or String(part.warning_for(&"hood_rp_net_hub")) != "":
		return _fail("the warning about setting up a managed box does not follow the switch")
	for id: String in SOLD:
		if not listed is Array or (listed as Array).has(id) != on or shelf.has(StringName(id)) != on:
			return _fail("home_network on: %s, but the hardware store and %s do not follow it" % [on, id])
	if shelf.has(&"hood_rp_net_router") != (on and net.feature_on("shop_fit") and net.feature_on("businesses")):
		return _fail("the store sells Routers: %s, with shops to fit out: %s" % [shelf.has(&"hood_rp_net_router"), net.feature_on("shop_fit")])
	if shelf.has(&"hood_rp_wifi") != (on and net.feature_on("wifi_backup") and net.feature_on("net_cards") and net.feature_on("pc_parts")):
		return _fail("the store sells the Wireless Card: %s, with Wi-Fi switched: %s" % [shelf.has(&"hood_rp_wifi"), net.feature_on("wifi_backup")])
	return _pass("nine legal items, %s" % ("the four a home uses in the hardware store, with their pictures" if on else "none sold while it is off"))


func _check_ports() -> Dictionary:
	for id: String in NetItem.BOXES:
		var count := int(NetItem.ports(NetItem.kind_of(id)))
		if count != int(NetItem.BOXES[id]["ports"]):
			return _fail("%s has %d ports and draws %d" % [id, count, int(NetItem.BOXES[id]["ports"])])
		var size: Vector3 = NetItem.BOXES[id]["size"]
		for a: int in count:
			var at: Vector3 = NetItem.port_local(id, a)
			if absf(at.x) > size.x * 0.5 or at.y < 0.0 or at.y > size.y or not is_equal_approx(at.z, size.z * 0.5):
				return _fail("port %d of %s is at %s" % [a, id, at])
			for b: int in a:
				if at.distance_to(NetItem.port_local(id, b)) < 0.03:
					return _fail("ports %d and %d of %s lie on each other" % [b, a, id])
	for id: String in NetItem.OTHERS:
		if int(NetItem.ports(NetItem.kind_of(id))) != 1:
			return _fail("%s has no single port" % id)
	return _pass("every port has its own place")


func _check_shop() -> Dictionary:
	await get_tree().create_timer(0.6).timeout
	var since := _shops.size()
	net.request("shop_fit_selftest", {})
	if not await _wait(func() -> bool: return _shops.size() > since):
		return _fail("no shop_fit_selftest_result within %.0f s" % WAIT)
	for r: Variant in _shops[since].get("results", []):
		if not r is Dictionary or not bool((r as Dictionary).get("ok", false)):
			return _fail("%s" % [r], _shops[since])
	var open: Array = Engine.get_meta(&"hood_rp_shop_fit", []) if Engine.has_meta(&"hood_rp_shop_fit") else []
	for node: Node in get_tree().get_nodes_in_group(ApartmentZone.GROUP):
		var zone := node as ApartmentZone
		if zone != null and zone.business_id != &"" and zone.allows_player(UIManager.local_player) != open.has(String(zone.business_id)):
			return _fail("build mode in %s does not follow the server" % zone.business_id)
	return _pass("the server's checks all pass, and shops are closed to who runs none")


func _check_ask() -> Dictionary:
	await get_tree().create_timer(1.1).timeout
	var since := _answers.size()
	net.request("net_world", {"op": "line", "pid": "no such home"})
	if not net.feature_on("home_network"):
		await get_tree().create_timer(1.5).timeout
		return _pass("switched off: no answer") if _answers.size() == since \
			else _fail("switched off, but it answers %s" % [_answers[since]])
	if not await _wait(func() -> bool: return _answers.size() > since):
		return _fail("no net_world_result within %.0f s" % WAIT)
	var got: Dictionary = _answers[since]
	if bool(got.get("ok", true)) or String(got.get("text", "")) != "Not your network.":
		return _fail("a home that is not mine answers %s" % [got])
	return _pass("refused: Not your network.")


func _wait(done: Callable) -> bool:
	var waited := 0.0
	while waited < WAIT and not bool(done.call()):
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	return bool(done.call())


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
