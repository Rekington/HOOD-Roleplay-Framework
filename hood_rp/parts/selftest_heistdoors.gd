extends Node
## Tester checks for the freed heist doors (server modules/heist_doors.gd, client parts/heist_doors.gd), run by
## parts/selftest.gd. MIT, by Rekington. Docs: docs/research/heist_doors.md. Same shape as parts/selftest_parking.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check().
##
## Checks (CHECKS, normal mode; each skips while the `heist_doors` feature is off):
##   heistdoors_table   the shared table `heist_doors` came in: midtown_bank (the RP bank) is kept, never freed;
##                      sewer_stash and harbour_depot (the heists HOOD RP selected) are not freed; no id is both
##                      kept and freed (sewer_stash and harbour_depot are kept even with `heists` off: they are
##                      HOOD RP's selected heists); at least one site is freed (on 0.14.38: harbour_yard, industrial_warehouse,
##                      harbour_tenement, harbour_den).
##   heistdoors_sealed  in this client's world no door still answers a freed site from heist_site(); every door the
##                      client part sealed has no lockpick, no DrillSocket and no heist tie, and its prompt is not the
##                      game's "Plan this job in the Mission Planner"; a sealed door the server has synced is locked
##                      and shut. Hand checks HDOOR-01 to HDOOR-05 walk up to them.
##   heistdoors_no_printers  no printer rack the map placed (no placed_by meta) inside any heist site, kept or freed,
##                      shows a mounted printer in this client's world (J61: the server empties them every pass).
##                      Runs whatever the `heist_doors` switch says: J61 is always on.
##   heistdoors_picks   the server's own check of who may pick which door (modules/job_tools.gd pick_why): the Sewer Stash
##                      Room at level 1 with any lockpick, the other heist doors at level 2 with an advanced one, always
##                      kitted (patches/careers_car_lockpick.gd, atm_cracking.gd and cases.gd ask the same), and the
##                      doors of your own Locksmith job in plain clothes.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["heistdoors_table", "heistdoors_sealed", "heistdoors_no_printers", "heistdoors_picks"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "heist_doors"
const TABLE := "heist_doors"
const SEALED_META := &"rp_heist_freed"
## With firm_hqs on, the front door of these two stands open to everybody (hood_rp_server modules/firm_hqs.gd HQS), one door each.
const FIRM_SITES := ["industrial_warehouse", "harbour_yard"]
const HEIST_LOCKED_MESSAGE := "Plan this job in the Mission Planner"   # swing_door.gd
const BANK := "midtown_bank"
const OFFERED_SITES := ["sewer_stash", "harbour_depot"]   # modules/heists.gd OFFERED, their sites
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _picks: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("job_tools_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_picks.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if check == "heistdoors_no_printers":
		return await _check_no_printers()
	if check == "heistdoors_picks":
		return await _check_picks()
	if not net.feature_on(FEATURE):
		return _skip("the heist_doors feature is off on this server")
	match check:
		"heistdoors_table":
			return await _check_table()
		"heistdoors_sealed":
			return await _check_sealed()
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ checks

func _check_table() -> Dictionary:
	var table := await _table()
	if table.is_empty():
		return _fail("no shared table heist_doors within %d s" % int(WAIT))
	var freed: Dictionary = table.get("freed", {}) if table.get("freed") is Dictionary else {}
	var kept: Dictionary = table.get("kept", {}) if table.get("kept") is Dictionary else {}
	var data := {"freed": freed.keys(), "kept": kept, "missing": table.get("missing", [])}
	if freed.has(BANK):
		return _fail("the bank site %s is freed: the RP bank needs it" % BANK, data)
	if not kept.has(BANK):
		return _fail("the bank site %s is not listed as kept" % BANK, data)
	for id: Variant in freed:
		if kept.has(id):
			return _fail("%s is both kept and freed" % id, data)
	for id: String in OFFERED_SITES:
		if freed.has(id):
			return _fail("%s is freed: a heist HOOD RP selected uses it" % id, data)
	if freed.is_empty():
		return _fail("no heist site is freed", data)
	return _pass("%d site(s) freed (%s), %d kept" % [freed.size(), ", ".join(freed.keys()), kept.size()], data)


func _check_sealed() -> Dictionary:
	var table := await _table()
	var freed: Array = (table.get("freed", {}) as Dictionary).keys() if table.get("freed") is Dictionary else []
	if freed.is_empty():
		return _skip("no freed site in the shared table")
	var part: Variant = Engine.get_meta(&"hood_rp_heist_doors") if Engine.has_meta(&"hood_rp_heist_doors") else null
	if part == null:
		return _fail("parts/heist_doors.gd is not loaded")
	part.call(&"seal_all")
	var me := _local_player()
	var sealed := 0
	var shut := 0
	var firm_open := {}   # site id -> the front door its firm opened
	var open_names: Array = []
	var bad: Array = []
	for node: Node in get_tree().get_nodes_in_group(&"swing_door"):
		if not node.has_method(&"heist_site") or not (node as Node3D).is_inside_tree():
			continue
		var site := String(node.call(&"heist_site"))
		if not node.has_meta(SEALED_META):
			if freed.has(site):
				bad.append("%s still tied to %s" % [node.name, site])
			continue
		if node.has_method(&"_resolved_property_id") and String(node.call(&"_resolved_property_id")) != "":
			continue   # a listing's door, left to leases
		if site != "":
			bad.append("%s sealed but still tied to %s" % [node.name, site])
		if not bool(node.get(&"start_locked")):
			continue   # an ordinary door inside the site: only the tie is gone
		sealed += 1
		if bool(node.get(&"lockpick_only")):
			bad.append("%s still takes a lockpick" % node.name)
		if node.has_method(&"_uses_drill") and bool(node.call(&"_uses_drill")):
			bad.append("%s still takes a drill" % node.name)
		if me != null and node.has_method(&"get_prompt") and String(node.call(&"get_prompt", me)) == HEIST_LOCKED_MESSAGE:
			bad.append("%s still says %s" % [node.name, HEIST_LOCKED_MESSAGE])
		var home := String(node.get_meta(SEALED_META, ""))
		if bool(node.get(&"locked")) and not bool(node.get(&"is_open")):
			shut += 1
		elif net.feature_on("firm_hqs") and FIRM_SITES.has(home) and not firm_open.has(home):
			firm_open[home] = String(node.name)
			shut += 1
		else:
			open_names.append("%s of %s" % [node.name, home])
	var data := {"sealed": sealed, "locked_and_shut": shut, "firm_doors": firm_open, "open": open_names, "problems": bad}
	if not bad.is_empty():
		return _fail("%d problem(s): %s" % [bad.size(), "; ".join(bad.slice(0, 4))], data)
	if sealed == 0:
		return _skip("no door of a freed site in this world yet", data)
	if shut < sealed:
		return _fail("%d of %d sealed door(s) are open or unlocked: %s" % [sealed - shut, sealed, ", ".join(open_names)], data)
	return _pass("%d door(s) of freed sites are plain locked doors" % sealed, data)


func _check_picks() -> Dictionary:
	var since := _picks.size()
	if not net.request("job_tools_selftest", {}):
		return _fail("could not ask job_tools_selftest (RP not active)")
	var waited := 0.0
	while _picks.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _picks.size() <= since:
		return _fail("no job_tools_selftest_result within %d s" % int(WAIT))
	var d: Dictionary = _picks[since]
	var rows: Array = d.get("results", [])
	if rows.is_empty():
		return _fail("the server checked nothing", d)
	var detail := "; ".join(PackedStringArray(rows.map(func(r: Dictionary) -> String: return String(r.get("detail", "")))))
	return _pass(detail, d) if bool(d.get("ok", false)) else _fail(detail, d)


func _check_no_printers() -> Dictionary:
	var sites: Array = get_tree().get_nodes_in_group(&"heist_site")
	if sites.is_empty():
		return _skip("no heist site in this world yet")
	var waited := 0.0
	var data := {}
	while true:
		var racks := 0
		var full: Array = []
		for node: Node in get_tree().get_nodes_in_group(&"money_printer_rack"):
			var rack := node as Node3D
			if rack == null or not rack.is_inside_tree() or rack.has_meta(&"placed_by"):
				continue
			var site := ""
			for s: Node in sites:
				if s.has_method(&"contains_point") and bool(s.call(&"contains_point", rack.global_position)):
					site = String(s.get(&"site_id"))
					break
			if site == "":
				continue
			racks += 1
			if rack.has_method(&"mounted_count") and int(rack.call(&"mounted_count")) > 0:
				full.append("%s in %s (%d)" % [rack.name, site, int(rack.call(&"mounted_count"))])
		data = {"heist_racks": racks, "with_printers": full}
		if full.is_empty():
			if racks == 0:
				return _skip("no map printer rack inside a heist site in this world", data)
			return _pass("%d map rack(s) inside heist sites, none holds a printer" % racks, data)
		if waited >= WAIT * 2.0:   # the server pass runs every 5 s
			break
		await get_tree().create_timer(1.0).timeout
		waited += 1.0
	return _fail("%d heist rack(s) still hold printers: %s" % [data["with_printers"].size(),
		"; ".join((data["with_printers"] as Array).slice(0, 4))], data)


# ------------------------------------------------------------------ helpers

func _table() -> Dictionary:
	var waited := 0.0
	while waited < WAIT:
		var table: Variant = net.shared(TABLE, {})
		if table is Dictionary and not (table as Dictionary).is_empty():
			return table as Dictionary
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	return {}


func _local_player() -> Node:
	var world := WorldRuntime.current
	if world == null or world.get(&"players_root") == null:
		return null
	for child: Node in (world.get(&"players_root") as Node).get_children():
		if child.get(&"is_local") == true:
			return child
	return null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
