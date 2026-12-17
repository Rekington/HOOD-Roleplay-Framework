extends Node
## Tester checks for roulette (J59; server modules/roulette.gd, docs/roulette.md, views/roulette.gd), run by
## parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as parts/selftest_casinotables.gd.
##
## Inert for players: it only listens and answers when the game was started with --hood-rp-selftest. Skips while
## `roulette` is off.
##
## Checks:
##   roulette_engine       roulette_selftest: the server's checks on made up seats all pass (the lines, the odds, the game's
##                         own table pays the same, limits, dirty money, a restart, the winnings list, the room).
##   roulette_felt         this client's table has the lines too: each can be clicked, has a name, pays and wins right.
##   roulette_refused      asking for chips without a seat changes no cash and lays nothing.
##   roulette_window       the betting window with made up bets: every part is visible, has a size and is on screen.
##   roulette_mine_window  "How am I doing?" opens and shows its rows.

const CHECKS := ["roulette_engine", "roulette_felt", "roulette_refused", "roulette_window", "roulette_mine_window"]
const ENGINE_CHECKS := ["roulette_lines", "roulette_odds", "roulette_game_agrees", "roulette_limits", "roulette_dirty_stays_dirty",
	"roulette_restart", "roulette_wins", "roulette_room"]
const FEATURE := "roulette"
const SELFTEST_ARG := "--hood-rp-selftest="
const VIEW := &"hood_rp_roulette"
const WINDOW := "hood_rp_roulette_mine"
const SCRIPT := "res://scripts/props/casino/roulette_table.gd"
const LINES := 108
const WAIT := 10.0

var hood
var net: Node
var _on := false
var _engine: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("roulette_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on(FEATURE):
		return _skip("roulette is off on the server")
	if check == "roulette_engine":
		return await _check_engine()
	if check == "roulette_refused":
		return await _check_refused()
	if not Engine.has_meta(VIEW):
		return _fail("views/roulette.gd is not loaded")
	var view: Node = Engine.get_meta(VIEW)
	match check:
		"roulette_felt":
			return await _check_felt(view)
		"roulette_window":
			return await _check_window(view)
		"roulette_mine_window":
			return await _check_mine(view)
	return _fail("no roulette check named " + check)


func _check_engine() -> Dictionary:
	_engine.clear()
	if not net.request("roulette_selftest", {}):
		return _fail("could not ask roulette_selftest (RP not active)")
	var waited := 0.0
	while _engine.is_empty() and waited < WAIT:
		await _seconds(0.2)
		waited += 0.2
	if _engine.is_empty():
		return _fail("no roulette_selftest_result within %d s (server without modules/roulette.gd?)" % int(WAIT))
	var d: Dictionary = _engine.pop_back()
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
	return _pass("the server's %d roulette checks all pass" % seen.size(), d)


func _check_felt(view: Node) -> Dictionary:
	var waited := 0.0
	while int(view.call(&"line_count")) == 0 and waited < WAIT:
		await _seconds(0.2)
		waited += 0.2
	if int(view.call(&"line_count")) != LINES:
		return _fail("%d line bets on this client's felt instead of %d" % [int(view.call(&"line_count")), LINES])
	var table := load(SCRIPT) as GDScript
	var bad: Array = []
	for row: Array in (net.shared("casino_roulette", {}) as Dictionary).get("lines", []):
		var id := int(row[0])
		var middle := Vector2(float(row[4]) + float(row[6]) * 0.5, float(row[5]) + float(row[7]) * 0.5)
		if int(table.call(&"zone_at_local", middle)) != id:
			bad.append("%s can't be clicked" % row[1])
		if String(table.call(&"zone_name", id)) != String(row[1]) or int(table.call(&"zone_pays", id)) != int(row[3]):
			bad.append("%s has another name or odds" % row[1])
		for n in 37:
			if bool(table.call(&"zone_wins", id, n)) != (row[2] as Array).has(n):
				bad.append("%s is wrong on %d" % [row[1], n])
	return _done(bad.slice(0, 6), "every line bet can be clicked, is named and wins on its own numbers: the felt")


func _check_refused() -> Dictionary:
	var player = hood.player()
	if player == null or player.get(&"inventory") == null:
		return _skip("no local inventory")
	var tables := get_tree().get_nodes_in_group(&"casino_roulette")
	if tables.is_empty():
		return _skip("no roulette table is loaded here")
	var table: Node = tables[0]
	if int(table.call(&"local_seat")) >= 0:
		return _skip("the tester sits at the wheel")
	var before: int = GameState.cash_count(player)
	for zone: int in [17, 40, 100, 5000]:
		table.call(&"_send", &"request_place", [zone, 500])
	table.call(&"_send", &"request_set_ready", [])
	await _seconds(1.5)
	var after: int = GameState.cash_count(player)
	if after != before or int(table.call(&"my_stake")) != 0:
		return _fail("cash went from $%d to $%d without a seat" % [before, after])
	return _pass("no chips without a seat, $%d stays $%d" % [before, after])


func _check_window(view: Node) -> Dictionary:
	var bets: Array = []
	for k in 9:   # more than fit: the list scrolls and the window stays on screen
		bets.append([100 + k, "Six line %d to %d" % [k * 3 + 1, k * 3 + 6], 5, 100])
	view.call(&"preview", {"bets": bets, "down": 900, "best": 1200, "can_take": true, "player": 1000, "table": 3000, "all": 2400,
		"last": [0, 17, 32, 5, 26, 11, 36, 8, 2, 19]})
	await _seconds(0.5)
	var ui: Dictionary = view.call(&"controls")
	var bad := _bad(ui, ["title", "credit", "scroll", "down", "best", "limits", "last"])
	if bad.is_empty():
		var first := (ui["list"] as Node).get_child(0)
		for part: Node in first.get_children():
			if _why(part as Control) != "":
				bad.append("a part of the first bet %s" % _why(part as Control))
		if (first.get_child(first.get_child_count() - 1) as Button).disabled:
			bad.append("a chip can't be taken back while betting")
		if not (ui["credit"] as Label).text.contains("SirWiseKnight"):
			bad.append("the credit is missing")
		if (ui["hint"] as Control).visible:
			bad.append("the hint for an empty felt shows with bets down")
	view.call(&"preview", {"bets": [], "down": 0, "best": 0, "can_take": true, "player": 1000, "table": 3000, "all": 0, "last": []})
	await _seconds(0.4)
	bad.append_array(_bad(view.call(&"controls"), ["title", "hint", "down", "limits"]))
	view.call(&"preview", {})
	return _done(bad, "the betting window: bets, limits, last numbers and the credit")


func _check_mine(view: Node) -> Dictionary:
	var was: Variant = view.get(&"_mine")
	view.set(&"_mine", {"net": 240, "spins": 12, "best": 350, "recent": [[17, 350], [0, -10]]})
	hood.ui.open(WINDOW)
	await _seconds(0.5)
	var bad: Array = []
	var lines: Array = []
	var w: Variant = UIManager.find_window(WINDOW)
	if w == null or not w.is_open:
		bad.append("the window did not open")
	else:
		for node: Node in (view.get(&"_mine_box") as Node).get_children():
			if node is Label:
				lines.append((node as Label).text)
				if _why(node as Control) != "":
					bad.append("%s %s" % [(node as Label).text, _why(node as Control)])
		if lines.size() < 4:
			bad.append("only %d lines" % lines.size())
	hood.ui.close(WINDOW)
	view.set(&"_mine", was)
	return _done(bad, "how am I doing: %s" % "; ".join(PackedStringArray(lines)))


func _bad(ui: Dictionary, names: Array) -> Array:
	var out: Array = []
	for key: String in names:
		var why := _why(ui.get(key) as Control)
		if why != "":
			out.append("%s %s" % [key, why])
	return out


func _why(c: Control) -> String:
	if c == null or not is_instance_valid(c):
		return "is missing"
	if not c.is_visible_in_tree():
		return "is hidden"
	var rect := c.get_global_rect()
	if rect.size.x < 4.0 or rect.size.y < 3.0:
		return "has no size (%s)" % rect
	if not c.get_viewport().get_visible_rect().encloses(rect):
		return "is off screen (%s)" % rect
	return ""


func _done(bad: Array, what: String) -> Dictionary:
	if bad.is_empty():
		return _pass(what + " is all there")
	return _fail("; ".join(PackedStringArray(bad)))


func _seconds(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
