extends Node
## Tester checks for the Kastel network (server modules/kastel_network.gd, feature `kastel_network`), run by
## parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Design: docs/research/jobs_rework/6-npc-removal-kastel.md. Same shape as
## parts/selftest_calls.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Every check skips while the server has `kastel_network` off.
##
## Checks (CHECKS):
##   kastelnet_contacts_gone  (normal mode) no Kastel contact body (group gang_contact) is in our world within
##                            WAIT seconds (the server's sweep runs every 10 s, the patches stop them at once).
##   kastelnet_crew_gone      (normal mode) no Kastel faction gang NPC (GangNpc, faction kastel) is in our world
##                            within WAIT seconds.
##   kastelnet_lore           (normal and officer mode) the phone's device check speaks as the Kastel network
##                            (views/police.gd: the first step's line names the Kastel).
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["kastelnet_contacts_gone", "kastelnet_crew_gone", "kastelnet_lore"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "kastel_network"
const CONTACT_GROUP := &"gang_contact"   # ContactCatalog.GROUP
const NPC_GROUP := &"npc"                # Npc.GROUP
const WAIT := 15.0                       # seconds: longer than the server's sweep (SWEEP_EVERY 10 s)

var hood
var net: Node
var _on := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if not net.feature_on(FEATURE):
		return _skip("the server has %s off" % FEATURE)
	match check:
		"kastelnet_contacts_gone":
			return await _check_contacts()
		"kastelnet_crew_gone":
			return await _check_crew()
		"kastelnet_lore":
			return _check_lore()
	return _fail("no check named %s" % check)


func _check_contacts() -> Dictionary:
	var left: Array = await _wait_empty(_contacts)
	if not left.is_empty():
		return _fail("Kastel contacts still in the world after %d s" % int(WAIT), {"contacts": left})
	return _pass("no Kastel contact in the world")


func _check_crew() -> Dictionary:
	var left: Array = await _wait_empty(_crew)
	if not left.is_empty():
		return _fail("Kastel crew still in the world after %d s" % int(WAIT), {"crew": left})
	return _pass("no Kastel crew member in the world")


func _check_lore() -> Dictionary:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var police: Variant = (views as Dictionary).get("police") if views is Dictionary else null
	if not police is Object or not (police as Object).has_method(&"_check_steps"):
		return _fail("views/police.gd is not loaded or has no _check_steps")
	var steps: Variant = (police as Object).call(&"_check_steps", "cop")
	if not steps is Array or (steps as Array).is_empty():
		return _fail("the police device check has no steps")
	var first: Dictionary = (steps as Array)[0]
	var line: String = String(first.get("line", ""))
	var data := {"line": line, "big": String(first.get("big", ""))}
	if not line.contains("Kastel"):
		return _fail("the device check does not speak as the Kastel network", data)
	return _pass("the device check speaks as the Kastel network", data)


## Polls `list` (a Callable returning what is still there) until it is empty or WAIT seconds pass.
func _wait_empty(list: Callable) -> Array:
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	var left: Array = list.call()
	while not left.is_empty() and Time.get_ticks_msec() < until:
		await get_tree().create_timer(1.0).timeout
		left = list.call()
	return left


func _contacts() -> Array:
	var out: Array = []
	for node: Node in get_tree().get_nodes_in_group(CONTACT_GROUP):
		if not node.is_queued_for_deletion():
			out.append(String(node.get(&"contact")))
	return out


func _crew() -> Array:
	var out: Array = []
	for node: Node in get_tree().get_nodes_in_group(NPC_GROUP):
		if node.is_queued_for_deletion() or not node is GangNpc:
			continue
		if String(node.get(&"faction")) == "kastel":
			out.append(String(node.name))
	return out


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
