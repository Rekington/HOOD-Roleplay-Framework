extends Node
## Tester checks for investing in gangs (J32: server modules/gang_shares.gd, views/gang_shares.gd), run by parts/selftest.gd.
## MIT License, Copyright (c) 2026 Rekington. Docs: docs/gang_shares.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check(). The
## screens are drawn from made-up answers on a net that sends nothing, and put back after. No money moves.
##
## Checks (CHECKS, in game with RP on):
##   gshare_server    gang_shares_selftest: the server's checks on scratch gangs (SERVER_CHECKS), also with the switch off.
##                    gshare_money counts every dollar through 120 random steps, gshare_secret reads what an investor gets.
##   gshare_screens   every screen with the longest names and largest numbers: header, rows, nothing cut or off the screen, each
##                    control with a size; nothing is sent before Confirm, Back goes one at a time.
##   gshare_hidden    switch off: no Gangs on Stocks and no screen; a phone that turns police forgets all of it.
##   gshare_refused   the real server: no gang, no number and no money for the tester, who stands up top.
## Officer mode:
##   gshare_police    an officer is told "No signal" and nothing else, whatever is asked.

const CHECKS := ["gshare_server", "gshare_screens", "gshare_hidden", "gshare_refused", "gshare_police"]
const SERVER_CHECKS := ["gshare_open", "gshare_put", "gshare_use", "gshare_pay", "gshare_boss", "gshare_end", "gshare_money",
	"gshare_secret", "gshare_config"]
const SELFTEST_ARG := "--hood-rp-selftest="
const ANSWER_WAIT := 8.0
const NAME24 := "WWWWWWWWWWWWWWWWWWWWWWWW"
const BIG := 987654321
const VIEW := "gshares"


## Stands in for the RP net: requests written down and never sent, one switch to turn.
class FakeNet extends Node:
	var active := true
	var shares := true
	var sent: Array = []

	func feature_on(feature: String) -> bool:
		return shares or feature != "gang_shares"

	func request(channel: String, data: Variant = {}) -> bool:
		sent.append([channel, data])
		return true

	func ops() -> Array:
		return sent.filter(func(row: Array) -> bool: return row[0] == "gang_shares").map(
			func(row: Array) -> String: return String((row[1] as Dictionary).get("op", "")))


var hood
var net: Node
var _on := false
var _states: Array = []
var _results: Array = []
var _engine: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("gang_shares", func(d: Variant) -> void:
		if d is Dictionary:
			_states.append(d))
	net.on("gang_shares_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append(d))
	net.on("gang_shares_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	match check:
		"gshare_server":
			return await _check_server()
		"gshare_refused":
			return await _check_refused(false)
		"gshare_police":
			return await _check_refused(true)
	return await _check_drawn(check)


# ------------------------------------------------------------------ the server

func _check_server() -> Dictionary:
	var since := _engine.size()
	net.request("gang_shares_selftest", {})
	if not await _wait_for(_engine, since):
		return _fail("no gang_shares_selftest_result (old server?)")
	var got: Dictionary = _engine[since]
	var names: Array = []
	var bad: Array[String] = []
	for row: Variant in got.get("results", []):
		if row is Dictionary:
			names.append(String((row as Dictionary).get("name", "")))
			if not bool((row as Dictionary).get("ok", false)):
				bad.append("%s: %s" % [(row as Dictionary).get("name"), (row as Dictionary).get("detail")])
	for want: String in SERVER_CHECKS:
		if not names.has(want):
			bad.append("the server did not run %s" % want)
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad.slice(0, 12))), got)
	return _pass("all %d pass" % names.size(), got)


## Whatever is asked, only why not comes back: {ok: false, reason}.
func _check_refused(police: bool) -> Dictionary:
	var bad: Array[String] = []
	var done := _results.size()
	for ask: Dictionary in [{"op": "state"}, {"op": "put", "gang": "g1", "amount": 100}, {"op": "open", "sure": true},
			{"op": "back", "gang": "g1"}, {"op": "collect"}]:
		await _wait(0.6)
		var since := _states.size()
		net.request("gang_shares", ask)
		if not await _wait_for(_states, since):
			return _fail("no answer to %s (old server?)" % ask["op"])
		var got: Dictionary = _states[since]
		if bool(got.get("ok", true)) or got.size() != 2:
			bad.append("%s answers %s" % [ask["op"], str(got).left(200)])
		elif police and not String(got.get("reason", "")).begins_with("No signal"):
			bad.append("an officer reads '%s'" % got["reason"])
	if _results.size() > done:
		bad.append("something was done: %s" % _results[-1])
	return _fail("; ".join(PackedStringArray(bad))) if not bad.is_empty() else _pass("told nothing but why")


# ------------------------------------------------------------------ the screens

func _check_drawn(check: String) -> Dictionary:
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	var app := _meta(&"hood_rp_darkweb")
	var view := _meta(&"hood_rp_gang_shares")
	var layout := _meta(&"hood_rp_phone")
	if phone == null or app == null or view == null or layout == null:
		return _fail("no phone window, or views/darkweb.gd, gang_shares.gd or phone_layout.gd is not running")
	if not net.feature_on("darkweb"):
		return _skip("darkweb is off")
	if bool(layout.call(&"police_phone")):
		return _skip("a police phone has no Dark web")
	var was_open := bool(phone.get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(phone.get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var fake := FakeNet.new()
	add_child(fake)
	# parts/selftest_phone_darkweb.gd has the made-up KASTEL data and the look at a screen; its own copy, never set up
	var kit: Node = (load((get_script() as Script).resource_path.get_base_dir().path_join("selftest_phone_darkweb.gd")) as GDScript).new()
	add_child(kit)
	kit.set(&"hood", hood)
	var kept := {}
	for key: StringName in (kit.get_script() as Script).get_script_constant_map()["KEPT"]:
		kept[key] = app.get(key)
	app.set(&"net", fake)
	view.set(&"net", fake)
	kit.call(&"_feed", true, false)
	await kit.call(&"_open_app")
	var bad: Array = kit.get(&"_bad")
	var detail := ""
	if check == "gshare_screens":
		detail = await _walk(app, view, kit, fake, bad)
	else:
		detail = await _hidden(app, view, layout, kit, fake, bad)
	phone.call(&"show_page", &"menu")
	app.set(&"net", net)
	view.set(&"net", net)
	layout.call(&"set_police_phone", false)
	app.set(&"_inside", kept[&"_inside"])
	app.set(&"_unlocked", kept[&"_unlocked"])
	app.call(&"_check_kastel")
	app.call(&"_forget")
	for key: StringName in kept:
		app.set(key, kept[key])
	app.call(&"_refresh")
	fake.queue_free()
	kit.queue_free()
	await _frames(2)
	if not was_open:
		UIManager.close(&"phone")
	return _fail("; ".join(PackedStringArray(bad.slice(0, 12)))) if not bad.is_empty() else _pass(detail)


func _walk(app: Object, view: Object, kit: Node, fake: FakeNet, bad: Array) -> String:
	app.call(&"_go", "stocks")
	await kit.call(&"_look", "stocks", "Stocks")
	_has(kit, ["GANGS", "Invest in a gang"], "Stocks", bad)
	view.call(&"open")
	await kit.call(&"_look", VIEW, "Gangs")
	if fake.ops() != ["state"]:
		bad.append("opening it asks %s" % str(fake.ops()))
	# nobody, a few, so many that they go by grade
	view.set(&"_state", _made_up(0))
	await _again(app, kit, "Gangs")
	_has(kit, ["None now"], "an empty list", bad)
	view.set(&"_state", _made_up(3))
	await _again(app, kit, "Gangs")
	_has(kit, ["Waiting for you", "Collect it", "YOUR MONEY", "YOUR GANG", NAME24], "the list", bad)
	view.set(&"_state", _made_up(12))
	await _again(app, kit, "Gangs")
	_has(kit, ["Strong", "Good", "Steady"], "a long list", bad)
	view.call(&"_open_grade", 3)
	await _again(app, kit, "Strong")
	view.call(&"_open_gang", "g11")
	await _again(app, kit, NAME24)
	for title: String in ["Strong", "Gangs"]:
		await kit.call(&"_back")
		await kit.call(&"_look", VIEW, title)
	# a gang with my money in it: take it back, put more in
	view.call(&"_open_gang", "g1")
	await _again(app, kit, NAME24)
	_has(kit, ["You put in", "Not used yet", "Paid back", "Back at most", "Put money in", "Take back what's unused"], "a gang", bad)
	view.call(&"_show", "back")
	await _again(app, kit, "Take it back")
	await kit.call(&"_press", "Confirm")
	view.call(&"_open_amount")
	await _again(app, kit, "Put money in")
	if view.call(&"type_amount", "12a3") != "123" or view.call(&"type_amount", "0") != "":
		bad.append("the box keeps more than digits")
	view.call(&"_submit")
	await _again(app, kit, "Put money in")
	await kit.call(&"_press", "Pick1000")
	view.call(&"_submit")
	await _again(app, kit, "Confirm")
	_has(kit, ["Fee, gone", "The gang gets", "Back at most"], "Confirm", bad)
	if fake.ops() != ["state", "back"]:
		bad.append("sent before Confirm: %s" % str(fake.ops()))
	await kit.call(&"_back")
	await kit.call(&"_look", VIEW, "Put money in")
	view.call(&"_submit")
	await _frames(3)
	await kit.call(&"_press", "Confirm")
	await kit.call(&"_look", VIEW, NAME24)
	if fake.ops() != ["state", "back", "put"] or int((fake.sent[-1][1] as Dictionary).get("amount", 0)) != 1000:
		bad.append("Confirm sent %s" % str(fake.sent[-1]))
	# the boss: open, close; a member has no button
	view.call(&"_show", "own")
	await _again(app, kit, NAME24)
	_has(kit, ["Open to investors", "Ready to take", "Still to pay back"], "my gang", bad)
	view.call(&"_show", "open")
	await _again(app, kit, "Open to investors")
	if fake.ops().has("open"):
		bad.append("the gang opens without Confirm")
	await kit.call(&"_press", "Confirm")
	if fake.ops()[-1] != "open" or (fake.sent[-1][1] as Dictionary).get("sure") != true:
		bad.append("Confirm did not open the gang")
	((view.get(&"_state") as Dictionary)["own"] as Dictionary)["open"] = true
	view.call(&"_show", "close")
	await _again(app, kit, "Close to new money")
	((view.get(&"_state") as Dictionary)["own"] as Dictionary)["boss"] = false
	view.call(&"_show", "own")
	await _again(app, kit, NAME24)
	if int(kit.call(&"_place", "Close to new money")) >= 0 or int(kit.call(&"_place", "Open to investors")) >= 0:
		bad.append("a member can open or close the gang")
	await kit.call(&"_back")
	await kit.call(&"_look", VIEW, "Gangs")
	await kit.call(&"_back")
	await kit.call(&"_look", "stocks", "Stocks")
	# refused, and a gang that went away while its screen was open
	view.call(&"open")
	view.set(&"_state", {"ok": false, "reason": "These shares trade downstairs at the Lucky 14, on the KASTEL Network app."})
	await _again(app, kit, "Gangs")
	view.call(&"_open_gang", "gone")
	view.set(&"_state", _made_up(1))
	await _again(app, kit, "Gangs")
	return "every screen whole, nothing sent before Confirm, Back goes one at a time"


func _hidden(app: Object, view: Object, layout: Object, kit: Node, fake: FakeNet, bad: Array) -> String:
	fake.shares = false
	app.call(&"_go", "stocks")
	await kit.call(&"_look", "stocks", "Stocks")
	for word: String in ["GANGS", "Invest in a gang"]:
		if int(kit.call(&"_place", word)) >= 0:
			bad.append("switched off, Stocks shows '%s'" % word)
	view.set(&"_state", _made_up(3))
	app.call(&"_go", VIEW)
	await _frames(4)
	if (kit.call(&"_texts") as Array).has(NAME24):
		bad.append("switched off, the screen shows a gang")
	fake.shares = true
	view.call(&"open")
	view.set(&"_state", _made_up(3))
	await _again(app, kit, "Gangs")
	var entry: Dictionary = kit.call(&"_entry")
	layout.call(&"set_police_phone", true)
	await _frames(6)
	if not (view.get(&"_state") as Dictionary).is_empty():
		bad.append("a phone that turned police still holds the gangs")
	if not entry.is_empty():
		kit.call(&"_nothing_on", entry, "turned police")
	view.call(&"open")
	await _frames(4)
	if not entry.is_empty():
		kit.call(&"_nothing_on", entry, "asked on a police phone")
	layout.call(&"set_police_phone", false)
	await _frames(4)
	return "nothing of it with the switch off or on a police phone"


func _again(app: Object, kit: Node, title: String) -> void:
	app.call(&"_refresh")
	await kit.call(&"_look", VIEW, title)


func _has(kit: Node, wanted: Array, where: String, bad: Array) -> void:
	for want: String in wanted:
		if int(kit.call(&"_place", want)) < 0:
			bad.append("%s has no '%s'" % [where, want])


## `count` gangs: the first has my money in it, the others are open, full or closed, of every grade.
func _made_up(count: int) -> Dictionary:
	var rows: Array = []
	for i in count:
		var row := {"id": "g%d" % (i + 1), "name": NAME24, "grade": 3 if i == count - 1 else i % 3 + 1,
			"status": ["open", "full", "closed"][i % 3], "add": BIG if i % 3 == 0 else 0}
		if i == 0:
			row["mine"] = {"put": BIG, "unused": BIG, "paid": BIG, "most": BIG}
		rows.append(row)
	return {"ok": true, "cash": BIG, "waiting": BIG if count > 0 else 0, "gangs": rows,
		"own": {"name": NAME24, "open": false, "grade": 2, "boss": true, "why": "", "investors": 12, "unused": BIG, "ready": BIG,
			"owed": BIG} if count > 0 else {},
		"rules": {"share": 20, "back": 150, "fee": 3, "least": 100, "release": 10}}


# ------------------------------------------------------------------ helpers

func _wait_for(list: Array, since: int) -> bool:
	var left := ANSWER_WAIT
	while list.size() <= since and left > 0.0:
		await _wait(0.1)
		left -= 0.1
	return list.size() > since


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _meta(key: StringName) -> Object:
	var found: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return found as Object if found is Object and is_instance_valid(found) else null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
