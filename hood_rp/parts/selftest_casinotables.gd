extends Node
## Tester checks for poker and 8-ball for money (J59; server modules/casino_tables.gd, docs/casino_tables.md,
## views/casino_tables.gd), run by parts/selftest.gd. MIT, by Rekington. Same shape as parts/selftest_pawnbox.gd.
##
## Inert for players: it only listens and answers when the game was started with --hood-rp-selftest. Skips while
## `casino_tables` is off.
##
## Checks:
##   casino_engine           casino_tables_selftest: the server's checks on scratch tables all pass (hand ranking, side
##                           pots, all-in, the pool rules, held stakes after a drop and a restart, hidden cards, dirty
##                           cash: data/casino_checks.gd).
##   casino_away_refused     asking for a buy-in, a bet and a pool bet away from the tables changes no cash.
##   casino_poker_window     a made up hand: every seat, card, button and the credit is visible, has a size and is on
##                           screen; no other seat shows a card.
##   casino_poker_buy_window the buy-in row and a vote: the same.
##   casino_pool_window      a made up game: names, groups, pot, clock, note and the credit, the same.
##   casino_winnings_window  the winnings list opens and shows its rows.
##   casino_night_window     a made up poker night: plain chips, the blinds and when they rise, no buy-in, no cash out.
##   casino_night_seat_window the same table while it waits for the start: the time left.
##   casino_events_window    the standings page: the next night, the league table and the last winners.
##   casino_watch_window     the poker table for somebody who watches: seats, board, pot, "Watching", backs only, no buttons.
##   casino_watch_pool_window the 8-ball board for somebody who watches, and how the game ended.
##   casino_seat_height      a scratch casino chair and a scratch body in it: the hips are on the seat, not inside the chair.

const CHECKS := ["casino_engine", "casino_away_refused", "casino_poker_window", "casino_poker_buy_window",
	"casino_pool_window", "casino_winnings_window", "casino_night_window", "casino_night_seat_window", "casino_events_window",
	"casino_watch_window", "casino_watch_pool_window", "casino_seat_height"]
const ENGINE_CHECKS := ["casino_hand_ranking", "casino_side_pots", "casino_all_in", "casino_uncalled_bet", "casino_house_cut",
	"casino_chips_kept", "casino_hidden_cards", "casino_dirty_stays_dirty", "casino_held_after_drop",
	"casino_held_after_restart", "casino_guests_play", "casino_table_vote", "casino_pool_break", "casino_pool_fouls",
	"casino_pool_eight", "casino_pool_shots", "casino_pool_held", "casino_guest_scared", "casino_winnings_list", "casino_settings", "casino_room",
	"casino_event_prizes", "casino_event_timetable", "casino_night_played", "casino_night_refunds", "casino_night_chips",
	"casino_league_season", "casino_league_kept", "casino_event_settings", "casino_seat_kept", "casino_watch_hidden",
	"casino_watch_rules", "casino_watch_pool",
	"casino_pool_ahead", "casino_pool_thinks", "casino_guests_fair", "casino_guests_better"]
const FEATURE := "casino_tables"
const SELFTEST_ARG := "--hood-rp-selftest="
const VIEW := &"hood_rp_casino_tables"
const WINDOW := "hood_rp_casino_winnings"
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
	net.on("casino_tables_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on(FEATURE):
		return _skip("casino_tables is off on the server")
	if check == "casino_engine":
		return await _check_engine()
	if check == "casino_away_refused":
		return await _check_away()
	if not Engine.has_meta(VIEW):
		return _fail("views/casino_tables.gd is not loaded")
	var view: Node = Engine.get_meta(VIEW)
	var out := {}
	match check:
		"casino_poker_window":
			out = await _check_poker(view)
		"casino_poker_buy_window":
			out = await _check_buy(view)
		"casino_pool_window":
			out = await _check_pool(view)
		"casino_night_window":
			out = await _check_night(view)
		"casino_night_seat_window":
			out = await _check_night_seat(view)
		"casino_watch_window":
			out = await _check_watch(view)
		"casino_watch_pool_window":
			out = await _check_watch_pool(view)
		"casino_seat_height":
			return await _check_seat_height(view)
		"casino_winnings_window":
			return await _check_winnings(view)
		"casino_events_window":
			return await _check_events(view)
		_:
			return _fail("no casino check named " + check)
	view.call(&"preview", {}, {})
	return out


func _check_engine() -> Dictionary:
	if not net.request("casino_tables_selftest", {}):
		return _fail("could not ask casino_tables_selftest (RP not active)")
	var waited := 0.0
	while _engine.is_empty() and waited < WAIT:
		await _seconds(0.2)
		waited += 0.2
	if _engine.is_empty():
		return _fail("no casino_tables_selftest_result within %d s (server without modules/casino_tables.gd?)" % int(WAIT))
	var d: Dictionary = _engine.pop_back()
	_engine.clear()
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
	return _pass("the server's %d table checks all pass" % seen.size(), d)


func _check_away() -> Dictionary:
	var player = hood.player()
	if player == null or player.get(&"inventory") == null:
		return _skip("no local inventory")
	if player.is_sitting() or player.is_playing_billiards():
		return _skip("the tester is at a table")
	var before: int = GameState.cash_count(player)
	net.request("casino_poker_buy", {"amount": 200})
	net.request("casino_poker_act", {"what": 2, "amount": 100000})
	net.request("casino_pool_offer", {"to": 0, "stake": 50})
	await _seconds(1.5)
	var after: int = GameState.cash_count(player)
	if after != before:
		return _fail("cash went from $%d to $%d with nobody at a table" % [before, after])
	return _pass("no buy-in and no bet away from the tables, $%d stays $%d" % [before, after])


func _poker(you: int) -> Dictionary:
	var seats: Array = []
	for i in 6:
		seats.append({"kind": 1, "stack": 900, "bet": 20, "in": true, "dealt": 2, "last": "Call", "out": false, "cards": []})
	if you < 0:
		seats[5] = {}
	return {"seats": seats, "board": [0, 14, 28, 42, 51], "pot": 1250, "turn": you, "button": 1, "playing": you >= 0,
		"highest": 40, "min_raise": 20, "results": [], "small": 5, "big": 10,
		"names": ["Stranger", "Guest", "Guest", "Dana Reyes", "Guest", "You" if you >= 0 else ""], "you": you,
		"sitting": true, "mine": [12, 25] if you >= 0 else [], "to_call": 20, "hand": "Pair of Aces" if you >= 0 else "",
		"left": 20.0, "turn_time": 25.0, "mode": "cash", "starts": 0, "need": 3, "buy": [200, 1000]}


func _check_poker(view: Node) -> Dictionary:
	view.call(&"preview", _poker(5), {})
	await _seconds(0.5)
	var ui: Dictionary = view.call(&"controls")
	var names := ["blinds", "status", "credit", "clock", "pot", "hand", "fold", "call", "less", "raise", "more", "allin",
		"say0", "say1", "say2", "cash_out", "look", "seat0", "seat1", "seat2", "seat3", "seat4", "seat5"]
	var bad := _bad(ui, names)
	for card: Control in view.call(&"card_controls"):
		var why := _why(card)
		if why != "":
			bad.append("a card %s" % why)
	for key: String in ["fold", "call", "raise", "allin"]:
		if (ui[key] as Button).disabled:
			bad.append("%s can't be pressed on your turn" % key)
	if (ui["call"] as Button).text != "CALL $20":
		bad.append("the call button says %s" % (ui["call"] as Button).text)
	if not (ui["credit"] as Label).text.contains("SirWiseKnight"):
		bad.append("the credit is missing")
	if (ui["buy_row"] as Control).visible or (ui["vote_row"] as Control).visible:
		bad.append("the buy-in or the vote shows in the middle of a hand")
	return _done(bad, "the poker table: seats, cards, buttons and the credit")


func _check_buy(view: Node) -> Dictionary:
	view.call(&"preview", _poker(-1), {})
	await _seconds(0.4)
	var ui: Dictionary = view.call(&"controls")
	var bad := _bad(ui, ["status", "buy_less", "buy", "buy_more", "cash_out"])
	if (ui["acts"] as Control).visible:
		bad.append("FOLD, CHECK and BET show before the buy-in")
	var d := _poker(5)
	d["vote"] = {"what": "signup", "yes": 1, "need": 2, "voted": false}
	view.call(&"preview", d, {})
	await _seconds(0.3)
	bad.append_array(_bad(ui, ["vote", "yes", "no"]))
	return _done(bad, "the buy-in and the vote")


func _check_pool(view: Node) -> Dictionary:
	view.call(&"preview", {}, {"table": "", "stakes": [50, 100], "guest_max": 250, "rivals": [],
		"game": {"names": ["Dana Reyes", "Stranger"], "you": 0, "turn": 0, "groups": [1, 2], "hand": 0, "breaking": false,
			"stake": 100, "away": [0, 12], "rolling": false, "clock": 45.0, "note": "Stranger scratched."}})
	await _seconds(0.4)
	var ui: Dictionary = view.call(&"controls")
	var bad := _bad(ui, ["pool_row", "pool_pot", "pool_clock", "pool_note", "pool_credit"])
	if (ui["pool_pot"] as Label).text != GameState.format_money(200):
		bad.append("the pot says %s" % (ui["pool_pot"] as Label).text)
	if not (ui["pool_credit"] as Label).text.contains("SirWiseKnight"):
		bad.append("the credit is missing")
	return _done(bad, "the 8-ball board")


func _check_watch(view: Node) -> Dictionary:
	var d := _poker(5)
	d["you"] = -1
	d["turn"] = 2
	d["mine"] = []
	d["hand"] = ""
	d["sitting"] = false
	d["watching"] = true
	view.call(&"preview", d, {})
	await _seconds(0.5)
	var ui: Dictionary = view.call(&"controls")
	var bad := _bad(ui, ["blinds", "status", "credit", "clock", "pot", "watch", "seat0", "seat1", "seat2", "seat3", "seat4", "seat5"])
	for key: String in ["acts", "buy_row", "vote_row", "say0", "say1", "say2", "cash_out", "look"]:
		if (ui[key] as Control).is_visible_in_tree():
			bad.append("%s shows to somebody who only watches" % key)
	for seat: Dictionary in view.get(&"_seats"):
		for card: Control in seat["cards"]:
			if int(card.get(&"card")) >= 0:
				bad.append("a hidden card is face up")
	if (view.get(&"_root") as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
		bad.append("watching takes the mouse")
	return _done(bad, "the table for somebody who watches")


func _check_watch_pool(view: Node) -> Dictionary:
	var d := {"table": "", "stakes": [], "guest_max": 250, "rivals": [], "watching": true,
		"game": {"names": ["Dana Reyes", "Stranger"], "you": -1, "turn": 1, "groups": [1, 2], "hand": 0, "breaking": false,
			"stake": 100, "away": [0, 0], "rolling": false, "clock": 45.0, "note": "Stranger shoots."}}
	view.call(&"preview", {}, d)
	await _seconds(0.4)
	var ui: Dictionary = view.call(&"controls")
	var bad := _bad(ui, ["pool_row", "pool_pot", "pool_clock", "pool_note", "pool_watch", "pool_credit"])
	d = d.duplicate()
	d.erase("game")
	d["over"] = "Stranger left the table. Dana Reyes won $190."
	view.call(&"preview", {}, d)
	await _seconds(0.3)
	bad.append_array(_bad(ui, ["pool_note", "pool_watch"]))
	if (ui["pool_note"] as Label).text != d["over"]:
		bad.append("the result says %s" % (ui["pool_note"] as Label).text)
	return _done(bad, "8-ball for somebody who watches")


## The game's chair with our lift, and the game's own body sitting on its marker, far under the map.
func _check_seat_height(view: Node) -> Dictionary:
	var player: Node3D = hood.player()
	var chair_scene := load("res://scenes/props/casino_chair.tscn") as PackedScene
	var body_scene := load("res://scenes/characters/base_character.tscn") as PackedScene
	if player == null or chair_scene == null or body_scene == null:
		return _skip("no player, chair or body to try it with")
	var chair := chair_scene.instantiate() as Couch
	player.get_parent().add_child(chair)
	chair.remove_from_group(&"placed_prop")
	chair.global_position = player.global_position + Vector3(0.0, -60.0, 0.0)
	var old := chair.sit_transform(0).origin.y - chair.global_position.y
	view.call(&"lift_seat", chair)
	var sit := chair.sit_transform(0)
	var top := _seat_top(chair, sit.origin)
	var body := body_scene.instantiate() as CharacterVisual
	player.get_parent().add_child(body)
	body.global_transform = sit
	body.set_seated(true)
	await _seconds(1.0)
	var hips := body.hips_world_position().y - chair.global_position.y
	var seated := body.is_seated()
	body.queue_free()
	chair.queue_free()
	var numbers := {"seat_top": top, "marker_before": old, "marker": sit.origin.y - chair.global_position.y, "hips": hips}
	if not seated:
		return _skip("the scratch body has no sitting pose here", numbers)
	if top < 0.0:
		return _skip("the chair's mesh can't be read here", numbers)
	if absf(hips - top) > 0.08:
		return _fail("hips %.2f m up, the seat is at %.2f (the game's marker: %.2f)" % [hips, top, old], numbers)
	return _pass("hips %.2f m up on a seat at %.2f (the game's marker: %.2f)" % [hips, top, old], numbers)


## The top of the seat under `at`, over the chair's foot: the highest face there below the backrest. -1: no mesh to read.
func _seat_top(chair: Node3D, at: Vector3) -> float:
	var best := -1.0
	var from := chair.to_local(at)
	from.y = 1.0
	for node: Node in chair.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		var to_chair := chair.global_transform.affine_inverse() * mesh.global_transform
		var faces := mesh.mesh.get_faces()
		for k in range(0, faces.size() - 2, 3):
			var hit: Variant = Geometry3D.segment_intersects_triangle(from, from + Vector3.DOWN, to_chair * faces[k],
				to_chair * faces[k + 1], to_chair * faces[k + 2])
			if hit is Vector3:
				best = maxf(best, (hit as Vector3).y)
	return best


func _check_night(view: Node) -> Dictionary:
	var d := _poker(5)
	d["mode"] = "night"
	d["buy"] = [0, 0]
	d["night"] = {"playing": true, "starts": 0, "left": 4, "names": 6, "next": 125, "stand": false}
	view.call(&"preview", d, {})
	await _seconds(0.4)
	var ui: Dictionary = view.call(&"controls")
	var bad := _bad(ui, ["blinds", "status", "credit", "pot", "fold", "call", "raise", "allin", "cash_out", "seat0", "seat5"])
	for key: String in ["pot", "call", "raise"]:
		if String((ui[key] as Control).get(&"text")).contains("$"):
			bad.append("%s shows dollars: %s" % [key, (ui[key] as Control).get(&"text")])
	if not (ui["blinds"] as Label).text.contains("up in 2:0"):
		bad.append("the blinds say %s" % (ui["blinds"] as Label).text)
	if (ui["cash_out"] as Button).text != "STAND UP":
		bad.append("a poker night offers %s" % (ui["cash_out"] as Button).text)
	if (ui["buy_row"] as Control).visible:
		bad.append("the buy-in shows in a poker night")
	return _done(bad, "a poker night: chips, blinds and buttons")


func _check_night_seat(view: Node) -> Dictionary:
	var d := _poker(-1)
	d["mode"] = "night"
	d["buy"] = [0, 0]
	d["board"] = []
	d["night"] = {"playing": false, "starts": 90, "left": 0, "names": 4, "next": 0, "stand": false}
	view.call(&"preview", d, {})
	await _seconds(0.4)
	var ui: Dictionary = view.call(&"controls")
	var bad := _bad(ui, ["blinds", "status", "cash_out"])
	if not (ui["status"] as Label).text.begins_with("Starts in 1:"):
		bad.append("it says %s" % (ui["status"] as Label).text)
	if (ui["buy_row"] as Control).visible:
		bad.append("the buy-in shows before a poker night")
	return _done(bad, "the wait for a poker night")


func _check_events(view: Node) -> Dictionary:
	var was: Variant = view.get(&"_winnings")
	view.set(&"_winnings", {"show": "events", "events": {
		"night": {"when": "in 3 h", "playing": false, "fee": 250, "names": 4, "you": true},
		"league": {"ends": "in 2 d", "names": 6, "pot": 540, "you": true, "rows": [[1, "Dana Reyes", 9, 3, 0], [2, "You", 4, 1, 1]]},
		"last_night": [[1, "Stranger", 630], [2, "You", 270]]}})
	hood.ui.open(WINDOW)
	await _seconds(0.5)
	var bad: Array = []
	var lines := _window_lines(view, bad)
	var all := "\n".join(PackedStringArray(lines))
	for want: String in ["Poker night in 3 h, $250", "4 on the list, you too", "Pool league ends in 2 d", "1. Dana Reyes  9 points", "2. You"]:
		if not all.contains(want):
			bad.append("'%s' is missing" % want)
	hood.ui.close(WINDOW)
	view.set(&"_winnings", was)
	return _done(bad, "the standings: %s" % "; ".join(PackedStringArray(lines)))


## The texts of the open window, and into `bad` what is wrong with them.
func _window_lines(view: Node, bad: Array) -> Array:
	var lines: Array = []
	var w: Variant = UIManager.find_window(WINDOW)
	if w == null or not w.is_open:
		bad.append("the window did not open")
		return lines
	for node: Node in (view.get(&"_win_box") as Node).get_children():
		if node is Label:
			lines.append((node as Label).text)
			if _why(node as Control) != "":
				bad.append("%s %s" % [(node as Label).text, _why(node as Control)])
	return lines


func _check_winnings(view: Node) -> Dictionary:
	var was: Variant = view.get(&"_winnings")
	view.set(&"_winnings", {"poker": 320, "pool": -100, "played": 3, "best": 320, "recent": [["poker", 320, 0], ["pool", -100, 0]]})
	hood.ui.open(WINDOW)
	await _seconds(0.5)
	var w: Variant = UIManager.find_window(WINDOW)
	var lines: Array = []
	var bad: Array = []
	if w == null or not w.is_open:
		bad.append("the window did not open")
	else:
		for node: Node in (view.get(&"_win_box") as Node).get_children():
			if node is Label:
				lines.append((node as Label).text)
				if _why(node as Control) != "":
					bad.append("%s %s" % [(node as Label).text, _why(node as Control)])
		if lines.size() < 4:
			bad.append("only %d lines" % lines.size())
	hood.ui.close(WINDOW)
	view.set(&"_winnings", was)
	return _done(bad, "the winnings list: %s" % "; ".join(PackedStringArray(lines)))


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
		return _pass(what + " is all on screen")
	return _fail("; ".join(PackedStringArray(bad)))


func _seconds(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
