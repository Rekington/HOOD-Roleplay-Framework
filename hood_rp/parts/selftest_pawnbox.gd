extends Node
## Tester checks for the pawn box (J8; server modules/pawn_box.gd, docs/pawn_box.md, views/pawn_box.gd), run by
## parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as parts/selftest_clothing.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Skips while `pawn_box` is off.
##
## Checks:
##   pawnbox_engine      pawn_box_selftest: the server's engine checks on scratch rows all pass (price 10, 15 or 20%
##                       of the value new (damaged, plain, rare) and never over the game's sell value, stolen goods, cash, phone, guns,
##                       unpaid and filled rows refused, a legal item accepted, 9 slots, sale batches, the cash
##                       waits at the shop and is paid once).
##   pawnbox_away        pawn_box_open away from the pawnbroker is refused: pawn_box_contents {closed, away}. Skips
##                       when a pawnbroker is loaded within 8 m of the tester.
##   pawnbox_put_away    pawn_box_put of pocket slot 0 with no box open is refused ({closed, away}) and slot 0 still
##                       holds what it held. Skips near a pawnbroker or with an empty slot 0.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["pawnbox_engine", "pawnbox_away", "pawnbox_put_away"]
const ENGINE_CHECKS := ["pawnbox_price_band", "pawnbox_price_wear", "pawnbox_refusals", "pawnbox_stolen", "pawnbox_accepts_legal",
	"pawnbox_slots", "pawnbox_batch", "pawnbox_payout_source", "pawnbox_owed"]
const FEATURE := "pawn_box"
const SELFTEST_ARG := "--hood-rp-selftest="
const VENDOR := &"pawn_vendor"
const NEAR := 8.0
const WAIT := 6.0

var hood
var net: Node
var _on := false
var _engine: Array = []
var _contents: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("pawn_box_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))
	net.on("pawn_box_contents", func(d: Variant) -> void:
		if d is Dictionary:
			_contents.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on(FEATURE):
		return _skip("pawn_box is off on the server")
	match check:
		"pawnbox_engine":
			return await _check_engine()
		"pawnbox_away":
			return await _check_away()
		"pawnbox_put_away":
			return await _check_put_away()
	return _fail("no pawn box check named " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("pawn_box_selftest", {}):
		return _fail("could not ask pawn_box_selftest (RP not active)")
	if not await _wait_for(_engine, since):
		return _fail("no pawn_box_selftest_result within %.0f s (server without modules/pawn_box.gd?)" % WAIT)
	var d: Dictionary = _engine[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String(r.get("name", "")))
		if not bool(r.get("ok", false)):
			return _fail("%s: %s" % [r.get("name", "?"), r.get("detail", "")], d)
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's pawn box checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_away() -> Dictionary:
	if _pawnbroker_near():
		return _skip("a pawnbroker is loaded within %d m of the tester" % int(NEAR))
	var since := _contents.size()
	if not net.request("pawn_box_open", {}):
		return _fail("could not send pawn_box_open (RP not active)")
	if not await _wait_for(_contents, since):
		return _fail("no pawn_box_contents within %.0f s" % WAIT)
	var d: Dictionary = _contents[since]
	if not bool(d.get("closed", false)) or not bool(d.get("away", false)):
		return _fail("pawn_box_open away from the pawnbroker was not refused", d)
	return _pass("opening the pawn box away from the pawnbroker is refused", d)


func _check_put_away() -> Dictionary:
	if _pawnbroker_near():
		return _skip("a pawnbroker is loaded within %d m of the tester" % int(NEAR))
	var player = hood.player()
	if player == null or player.get(&"inventory") == null or (player.inventory.slots as Array).is_empty():
		return _skip("no local inventory")
	var before: Dictionary = (player.inventory.slots[0] as Dictionary).duplicate(true)
	var id := String(before.get("id", ""))
	if id == "" or int(before.get("count", 0)) <= 0:
		return _skip("pocket slot 0 is empty")
	var since := _contents.size()
	if not net.request("pawn_box_put", {"slot": 0, "id": id, "count": 0}):
		return _fail("could not send pawn_box_put (RP not active)")
	if not await _wait_for(_contents, since):
		return _fail("no pawn_box_contents within %.0f s" % WAIT)
	var d: Dictionary = _contents[since]
	await get_tree().create_timer(0.5, true, false, true).timeout
	var after: Dictionary = player.inventory.slots[0]
	if not bool(d.get("closed", false)) or String(after.get("id", "")) != id \
			or int(after.get("count", 0)) != int(before.get("count", 0)):
		return _fail("a put with no box open: answer %s, slot 0 was %s x%d, is %s x%d" % [d, id,
			int(before.get("count", 0)), after.get("id", ""), int(after.get("count", 0))])
	return _pass("a put with no box open is refused and %s x%d stays in the pockets" % [id, int(before.get("count", 0))])


func _pawnbroker_near() -> bool:
	var player = hood.player()
	if player == null:
		return false
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		var npc := node as Npc
		if npc != null and is_instance_valid(npc) and npc.archetype == VENDOR \
				and npc.global_position.distance_to(player.global_position) <= NEAR:
			return true
	return false


func _wait_for(list: Array, since: int) -> bool:
	var waited := 0.0
	while list.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	return list.size() > since


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
