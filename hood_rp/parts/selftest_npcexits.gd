extends Node
## Tester checks for the NPC edges (server modules/npc_exits.gd, J83), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE).
## Docs: docs/npc_exits.md. Same shape as parts/selftest_heistdoors.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check().
##
## Checks (CHECKS, normal mode; each skips while the `npc_exits` feature is off):
##   npcexits_edges     the shared table `npc_edges` came in with at least one edge. Default edges (no
##                      rp_admin/npc_edges.json): exactly two, both snapped (road or navmesh), one near the west map
##                      line and one near the east map line of this client's district grid (TurfCatalog columns(),
##                      within EDGE_SLACK m), and they are not the same point. Admin edges: listed, nothing more.
##   npcexits_on_road   each default edge stands on a road of this client's world: a city_builder road piece (group
##                      cb_piece, kind ROAD or DARK_ROAD) covers it or has a point within ROAD_NEAR m. Skips for admin
##                      edges, or when the world has no road pieces (the server then fell back to the navmesh).
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["npcexits_edges", "npcexits_on_road"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "npc_exits"
const TABLE := "npc_edges"
const EDGE_SLACK := 110.0     # server SNAP_RANGE (90) + NAV_SNAP (15) + a little
const ROAD_NEAR := 6.0
const ROAD_GROUP := &"cb_piece"
const ROAD_KINDS: Array[int] = [0, 1]
const WAIT := 8.0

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
	if not net.feature_on(FEATURE):
		return _skip("the npc_exits feature is off on this server")
	match check:
		"npcexits_edges":
			return await _check_edges()
		"npcexits_on_road":
			return await _check_on_road()
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ checks

func _check_edges() -> Dictionary:
	var table := await _table()
	if table.is_empty():
		return _fail("no shared table %s within %d s" % [TABLE, int(WAIT * 2.0)])
	var edges := _points(table)
	var data := {"source": table.get("source"), "edges": table.get("edges"), "how": table.get("how"),
		"snapped": table.get("snapped")}
	if edges.is_empty():
		return _fail("no NPC edge known", data)
	if String(table.get("source", "")) == "admin":
		return _pass("%d admin edge(s) from rp_admin/npc_edges.json" % edges.size(), data)
	if edges.size() != 2:
		return _fail("%d default edge(s), want 2 (west and east)" % edges.size(), data)
	if not bool(table.get("snapped", false)):
		return _fail("the default edges are not snapped to a road or the navmesh", data)
	var cols := TurfCatalog.columns()
	var west_x: float = cols[0]
	var east_x: float = cols[cols.size() - 1]
	data["map_lines_x"] = [west_x, east_x]
	var west := edges[0]
	var east := edges[1]
	if absf(west.x - west_x) > EDGE_SLACK:
		return _fail("west edge %s is %.0f m from the west map line x=%.1f" % [west, absf(west.x - west_x), west_x], data)
	if absf(east.x - east_x) > EDGE_SLACK:
		return _fail("east edge %s is %.0f m from the east map line x=%.1f" % [east, absf(east.x - east_x), east_x], data)
	if west.distance_to(east) < 50.0:
		return _fail("the two edges are %.0f m apart" % west.distance_to(east), data)
	return _pass("west %s, east %s" % [west, east], data)


func _check_on_road() -> Dictionary:
	var table := await _table()
	if table.is_empty():
		return _fail("no shared table %s" % TABLE)
	if String(table.get("source", "")) == "admin":
		return _skip("admin edges: placed by hand")
	var edges := _points(table)
	if edges.is_empty():
		return _fail("no NPC edge known")
	var roads: Array[Node3D] = []
	for node: Node in get_tree().get_nodes_in_group(ROAD_GROUP):
		var road := node as Node3D
		if road != null and road.is_inside_tree() and road.get(&"kind") is int \
				and ROAD_KINDS.has(int(road.get(&"kind"))) and road.get(&"points") is PackedVector3Array:
			roads.append(road)
	if roads.is_empty():
		return _skip("no road pieces in this world (the server used the navmesh)", {"edges": table.get("edges")})
	var off: Array = []
	for at: Vector3 in edges:
		var near := INF
		for road: Node3D in roads:
			if road.has_method(&"covers") and bool(road.call(&"covers", at, 2.0)):
				near = 0.0
				break
			var pts: PackedVector3Array = road.get(&"points")
			for p: Vector3 in pts:
				var w := road.global_transform * p
				near = minf(near, Vector2(w.x - at.x, w.z - at.z).length())
		if near > ROAD_NEAR:
			off.append("%s (%.1f m)" % [at, near])
	var data := {"edges": table.get("edges"), "roads": roads.size(), "off_road": off}
	if not off.is_empty():
		return _fail("edge(s) off the road: %s" % ", ".join(off), data)
	return _pass("%d edge(s) on a road (%d road pieces)" % [edges.size(), roads.size()], data)


# ------------------------------------------------------------------ helpers

## The shared table once it lists edges (the server may still be snapping: waits up to 2 x WAIT).
func _table() -> Dictionary:
	var waited := 0.0
	var last := {}
	while waited < WAIT * 2.0:
		var table: Variant = net.shared(TABLE, {})
		if table is Dictionary and not (table as Dictionary).is_empty():
			last = table as Dictionary
			if not _points(last).is_empty() and (String(last.get("source", "")) == "admin"
					or bool(last.get("snapped", false))):
				return last
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	return last


func _points(table: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var raw: Variant = table.get("edges", [])
	if raw is Array:
		for p: Variant in (raw as Array):
			if p is Array and (p as Array).size() == 3:
				out.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
	return out


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
