extends Node
## Tester checks for the crypto terminal, KASTEL NodeOS (J43, J48): server modules/terminal.gd and usb_wallets.gd, and
## the three programs of computer/node_os.gd. Run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington.
## Same shape as parts/selftest_computers.gd, whose fits() it uses.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
##
## Checks (CHECKS):
##   terminal_engine      terminal_selftest {}: the server's own checks on scratch data pass: every grid can be done,
##                        picks are judged right, no way through is sent, 4/9/15 % and the wait, a restart, the output,
##                        the price, the switches.
##   terminal_usb_engine  usb_selftest {}: a stick's id stays with it, its coins come off once, seizure, the sale, the
##                        market.
##   terminal_item        this client knows the USB wallet and the terminal.
##   terminal_programs    the desktop shows only the programs that are switched on, also when that changes.
##   terminal_overclock   Overclock on made up numbers: every phase fits the screen, only the open line can be clicked,
##                        and a click asks for that code of that round.
##   terminal_writer      Wallet Writer: the buttons follow what is picked, and ask for exactly that; the writing bar.
##   terminal_rigwatch    Rig Watch: the miners only, with the boost in their output, and nothing to press.

const CHECKS := ["terminal_engine", "terminal_usb_engine", "terminal_item", "terminal_programs", "terminal_overclock",
	"terminal_writer", "terminal_rigwatch"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0
const ENGINE := ["terminal_solvable", "terminal_judge", "terminal_secret", "terminal_wait", "terminal_restart",
	"terminal_output", "terminal_price", "terminal_switches"]
const USB_ENGINE := ["usb_item", "usb_key", "usb_once", "usb_seized", "usb_sale", "usb_market"]

var hood
var net: Node
var _on := false
var _results := {"terminal_selftest": [], "usb_selftest": []}


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	for ask: String in _results:
		net.on(ask + "_result", func(d: Variant) -> void:
			if d is Dictionary:
				(_results[ask] as Array).append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	match check:
		"terminal_engine":
			return await _check_engine("terminal_selftest", ENGINE)
		"terminal_usb_engine":
			return await _check_engine("usb_selftest", USB_ENGINE)
		"terminal_item":
			return _check_item()
		"terminal_programs":
			return await _check_window(_programs, "only what is switched on is shown")
		"terminal_overclock":
			return await _check_window(_overclock, "every phase fits, only the open line can be picked")
		"terminal_writer":
			return await _check_window(_writer, "the buttons follow what is picked and ask for exactly that")
		"terminal_rigwatch":
			return await _check_window(_rigwatch, "the miners with their boosted output, nothing to press")
	return _fail("no terminal check named " + check)


func _check_engine(ask: String, wanted: Array) -> Dictionary:
	await get_tree().create_timer(0.6).timeout
	var got: Array = _results[ask]
	var since := got.size()
	net.request(ask, {})
	if not await _wait(func() -> bool: return got.size() > since):
		return _fail("no %s_result within %.0f s" % [ask, WAIT])
	var d: Dictionary = got[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			return _fail("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")], d)
	for want: String in wanted:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_item() -> Dictionary:
	for id: StringName in [&"hood_rp_usb_wallet", &"hood_rp_pc_nodeos"]:
		if ItemDB.get_item(id) == null:
			return _fail("this client does not know %s" % id)
	var usb := ItemDB.get_item(&"hood_rp_usb_wallet")
	if usb.max_stack != 1 or not usb.illegal:
		return _fail("the USB wallet stacks to %d, illegal %s" % [usb.max_stack, usb.illegal])
	return _pass("the USB wallet and the terminal are items here")


# ------------------------------------------------------------------ the windows

func _check_window(body: Callable, good: String) -> Dictionary:
	var os: Object = Engine.get_meta(&"hood_rp_computer_os") if Engine.has_meta(&"hood_rp_computer_os") else null
	if os == null:
		return _fail("views/computer_os.gd is not loaded")
	if os.live:
		return _skip("somebody sits at a computer")
	var asked: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asked.append([op, data])
	os.asked.connect(ear)
	os.start("nodeos", sample())
	os.skip_boot()
	await _frames(2)
	var bad: String = await body.call(os, asked)
	os.stop()
	os.asked.disconnect(ear)
	return _pass(good) if bad == "" else _fail(bad)


func _fits(os: Object) -> String:
	var other: GDScript = load((get_script() as Script).resource_path.get_base_dir().path_join("selftest_computers.gd"))
	return other.fits(os.root)


func _programs(os: Object, _asked: Array) -> String:
	var bad := _fits(os)
	if bad != "":
		return "desktop: " + bad
	for id: String in ["overclock", "writer", "rigwatch"]:
		if os.root.find_child("Shortcut_" + id, true, false) == null:
			return "no shortcut for %s" % id
	os.open_program("writer")
	await _frames(2)
	var less := sample()
	less["programs"] = ["overclock", "rigwatch"]
	os.set_state(less)
	await _frames(2)
	if os.program != "" or os.root.find_child("Shortcut_writer", true, false) != null:
		return "Wallet Writer stays when it is switched off"
	os.show_launcher(true)
	await _frames(2)
	if os.root.find_child("Row_writer", true, false) != null or os.root.find_child("Row_overclock", true, false) == null:
		return "the launcher does not follow the switches"
	os.open_program("writer")
	return "a program that is off opens" if os.program != "" else ""


func _overclock(os: Object, asked: Array) -> String:
	os.open_program("overclock")
	await _frames(3)
	var start := os.on_top().find_child("Start", true, false) as Button
	if start == null or not start.is_visible_in_tree() or start.disabled:
		return "there is no Start"
	start.pressed.emit()
	if asked.size() != 1 or String(asked[0][0]) != "oc_start":
		return "Start asked for %s" % str(asked)
	asked.clear()
	for phase: String in ["ready", "wait", "busy", "pause", "play"]:
		var state := sample()
		(state["terminal"] as Dictionary)["phase"] = phase
		if phase == "play" or phase == "pause":
			state["terminal"]["game"] = game()
		os.set_state(state)
		await _frames(3)
		var bad := _fits(os)
		if bad != "":
			return "%s: %s" % [phase, bad]
		if start.is_visible_in_tree() != (phase == "ready" or phase == "wait") or (phase != "ready" and not start.disabled):
			return "Start is wrong while it is \"%s\"" % phase
	# the open line is column 1 and cell 6 is taken: 1, 11, 16 and 21 are left
	var open: Array = []
	for i: int in 25:
		var b := os.on_top().find_child("Cell%d" % i, true, false) as Button
		if b == null or not b.is_visible_in_tree():
			return "cell %d is missing" % i
		if not b.disabled:
			open.append(i)
	if open != [1, 11, 16, 21]:
		return "the cells %s can be picked" % str(open)
	(os.on_top().find_child("Cell16", true, false) as Button).pressed.emit()
	if asked.size() != 1 or String(asked[0][0]) != "oc_pick" or asked[0][1] != {"round": 1, "cell": 16}:
		return "a click on cell 16 asked for %s" % str(asked)
	if os.on_top().find_child("Code2", true, false) == null:
		return "the codes to find are not shown"
	var none := sample()
	none["terminal"]["miners"] = 0
	os.set_state(none)
	await _frames(2)
	return "" if start.disabled else "Start works in a home with no miners"


func _writer(os: Object, asked: Array) -> String:
	os.open_program("writer")
	await _frames(3)
	var bad := _fits(os)
	if bad != "":
		return bad
	var sticks: Object = os.on_top().find_child("Sticks", true, false)
	var holds: Object = os.on_top().find_child("Holds", true, false)
	var half := os.on_top().find_child("Load50", true, false) as Button
	var unload := os.on_top().find_child("Unload", true, false) as Button
	if sticks == null or holds == null or sticks.row_count() != 2 or holds.row_count() != 2:
		return "the USB wallets or the coins are not listed"
	if not half.disabled or not unload.disabled:
		return "there is something to press with nothing picked"
	sticks.row_button(1).pressed.emit()   # holds KKN
	holds.row_button(1).pressed.emit()    # HBR
	if not half.disabled or unload.disabled:
		return "another coin can go on a full USB wallet, or it can't be unloaded"
	holds.row_button(0).pressed.emit()    # KKN
	if half.disabled:
		return "more of the same coin can't be loaded"
	half.pressed.emit()
	unload.pressed.emit()
	if asked != [["usb_load", {"slot": 7, "from": "bank", "coin": "kastelkoin", "share": 50}], ["usb_unload", {"slot": 7}]]:
		return "the buttons asked for %s" % str(asked)
	var busy := sample()
	busy["usb"]["job"] = {"op": "load", "coin": "kastelkoin", "u": 500000, "left": 5.0, "seconds": 8.0}
	os.set_state(busy)
	await _frames(3)
	bad = _fits(os)
	if bad != "":
		return "writing: " + bad
	var stop := os.on_top().find_child("Stop", true, false) as Button
	if half.is_visible_in_tree() or stop == null or not stop.is_visible_in_tree():
		return "while it writes there is no Stop, or the other buttons stay"
	var bar := os.on_top().find_child("Bar", true, false) as ProgressBar
	if bar == null or not bar.is_visible_in_tree() or bar.value < 2.9:
		return "the writing bar does not show how far it is"
	asked.clear()
	stop.pressed.emit()
	return "" if asked.size() == 1 and String(asked[0][0]) == "usb_stop" else "Stop asked for %s" % str(asked)


func _rigwatch(os: Object, asked: Array) -> String:
	var all := sample()   # as on a home computer with KASTEL on it: the printers are sent too
	(all["rows"] as Array).append({"rack": "/r1", "rack_no": 1, "shelf": 1, "index": 0, "kind": "printer", "size": "small", "status": "run",
		"tray": 41.5, "cap": 400.0, "per_hour": 2000.0, "coin": "", "down": "", "pending": ""})
	os.set_state(all)
	os.open_program("rigwatch")
	await _frames(3)
	var bad := _fits(os)
	if bad != "":
		return bad
	var table: Object = os.on_top().find_child("Table", true, false)
	if table == null or table.row_count() != 1:
		return "not the miner alone is listed"
	var Other: GDScript = load((get_script() as Script).resource_path.get_base_dir().path_join("selftest_computers.gd"))
	bad = Other.cut_cell(table)
	if bad != "":
		return "cut off: " + bad
	var row: Button = table.row_button(0)
	var found := false
	for node: Node in row.find_children("*", "Label", true, false):
		found = found or (node as Label).text.begins_with("2.1800")   # 2 an hour and 9 %
	if not found:
		return "an hour's output does not show the boost"
	return "" if row.disabled and asked.is_empty() else "something can be pressed"


## A made up home: one miner, a boost of 9 %, two USB wallets (one blank), banked KKN and HBR.
static func sample() -> Dictionary:
	return {"home": "Test home", "racks": 1, "mining": true, "programs": ["overclock", "rigwatch", "writer"],
		"coins": [{"id": "kastelkoin", "name": "KastelKoin", "tag": "KKN"},
			{"id": "harbourium", "name": "Harbourium", "tag": "HBR"}],
		"rows": [{"rack": "/r1", "rack_no": 1, "shelf": 3, "index": 2, "kind": "miner", "size": "large", "status": "run",
			"tray": 1.25, "cap": 40.0, "per_hour": 2.0, "coin": "kastelkoin", "down": "", "pending": ""}],
		"terminal": {"phase": "ready", "boost": 9.0, "boost_left": 1500, "wait_left": 6900, "miners": 1,
			"levels": [4.0, 9.0, 15.0], "minutes": 45.0, "done": 1},
		"usb": {"sticks": [{"slot": 2, "coin": "", "u": 0}, {"slot": 7, "coin": "kastelkoin", "u": 1500000}],
			"holds": [{"from": "bank", "coin": "kastelkoin", "u": 3000000}, {"from": "bank", "coin": "harbourium", "u": 10}],
			"job": {}, "unit": 1000000}}


## Round 2 with one code found (cell 6): column 1 is open.
static func game() -> Dictionary:
	var grid: Array = []
	for i: int in 25:
		grid.append(["1C", "55", "7A", "BD", "E9"][i % 5])
	return {"round": 1, "rounds": 3, "size": 5, "grid": grid, "target": ["55", "55", "BD"], "got": [6], "axis": "column",
		"line": 1, "left": 31.0, "seconds": 40.0}


# ------------------------------------------------------------------ helpers

func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame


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
