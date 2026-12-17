extends Node
## Tester checks for our in-world computers (J56): server modules/computers.gd, the desktop views/computer_os.gd, its
## PressRoom programs and the seat computer/computer_window.gd. Run by parts/selftest.gd. Copyright (c)
## 2026 Rekington. Same shape as parts/selftest_leasesetups.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
##
## Checks (CHECKS):
##   computer_engine      computer {op: "selftest"}: the server's own checks on scratch data all pass: one player per
##                        computer, freed on leaving and after a silence, who may use it, coin switches that wait for
##                        the tray, the output log, the item and where it is sold.
##   computer_refused     asking a computer we don't sit at for a change is answered with computer_closed.
##   computer_item        this client knows the item, and its scene has the monitor's screen and the E volume.
##   computer_fonts       the three fonts load from assets/fonts and their licences are beside them.
##   computer_shell       the desktop, taskbar and launcher: every control is visible, has a size and is on the 800 x 600
##                        screen; the search finds and misses; Back closes the launcher, then the program, then nothing.
##   computer_pressroom   the three programs on made up numbers: their rows, filters and buttons, all on the screen, and
##                        Rig Setup asks for exactly the miner and coin that were clicked.
##   computer_pointer     the pointer's math, the camera distance, looking away, and the keys that are never taken.
##   computer_seat        (feature on) a scratch computer near us: the camera comes in, the middle of the monitor is the
##                        middle of the screen, looking away shows the idle picture and takes no clicks, looking back
##                        brings the desktop back, and leaving gives the view back.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["computer_engine", "computer_refused", "computer_item", "computer_fonts", "computer_shell",
	"computer_pressroom", "computer_pointer", "computer_seat"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "computers"
const WAIT := 6.0
const ENGINE_CHECKS := ["computer_lock", "computer_freed", "computer_permission", "computer_rooms", "computer_coin",
	"computer_log", "computer_status", "computer_item", "computer_market"]
const COINS := [{"id": "kastelkoin", "name": "KastelKoin", "tag": "KKN"},
	{"id": "harbourium", "name": "Harbourium", "tag": "HBR"}, {"id": "chromecoin", "name": "ChromeCoin", "tag": "CHRM"}]

var hood
var net: Node
var _on := false
var _engine: Array = []
var _closed: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("computers_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))
	net.on("computer_closed", func(d: Variant) -> void:
		if d is Dictionary:
			_closed.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	match check:
		"computer_engine":
			return await _check_engine()
		"computer_refused":
			return await _check_refused()
		"computer_item":
			return _check_item()
		"computer_fonts":
			return _check_fonts()
		"computer_shell":
			return await _check_shell()
		"computer_pressroom":
			return await _check_pressroom()
		"computer_pointer":
			return _check_pointer()
		"computer_seat":
			return await _check_seat()
	return _fail("no computer check named " + check)


# ------------------------------------------------------------------ the server

func _check_engine() -> Dictionary:
	await get_tree().create_timer(0.6).timeout
	var since := _engine.size()
	net.request("computer", {"op": "selftest"})
	if not await _wait(func() -> bool: return _engine.size() > since):
		return _fail("no computers_selftest_result within %.0f s" % WAIT)
	var d: Dictionary = _engine[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			return _fail("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")], d)
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_refused() -> Dictionary:
	await get_tree().create_timer(0.6).timeout
	var since := _closed.size()
	net.request("computer", {"op": "coin", "path": "/root/NoSuchComputer", "rack": "/root", "index": 0, "size": "small",
		"coin": "kastelkoin"})
	if not await _wait(func() -> bool: return _closed.size() > since):
		return _fail("no computer_closed within %.0f s" % WAIT)
	return _pass("refused: %s" % String((_closed[since] as Dictionary).get("why", "")))


# ------------------------------------------------------------------ the item and the fonts

func _check_item() -> Dictionary:
	var part := _part()
	if part == null:
		return _fail("parts/computer_screen.gd is not loaded")
	for device: String in part.Item.DEVICES:
		var id := StringName(String(part.Item.DEVICES[device]["id"]))
		var item := ItemDB.get_item(id)
		if item == null or item.placeable_scene == null:
			return _fail("%s is not a placeable item here" % id)
		if part.os() == null or not part.os().DEVICES.has(device):
			return _fail("the desktop does not know the device %s" % device)
		var node: Node = item.placeable_scene.instantiate()
		var missing := PackedStringArray()
		for want: String in ["Model", "Monitor", "Keyboard", "Tower", "Screen", "Interactable/Shape"]:
			if node.get_node_or_null(NodePath(want)) == null:
				missing.append(want)
		var own: bool = node is Desk and (node as Desk).item_id == id
		node.free()
		if not missing.is_empty() or not own:
			return _fail("%s: missing %s, its own item id %s" % [id, ", ".join(missing), own])
	return _pass("every device has its item, model, screen and E volume")


func _check_fonts() -> Dictionary:
	var os := _os()
	if os == null:
		return _fail("views/computer_os.gd is not loaded")
	var dir := (os.get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("assets/fonts")
	var names := PackedStringArray()
	for which: String in os.FONTS:
		var got: Font = os.font(which)
		if got == null or got == UITheme.font_body():
			return _fail("the %s font (%s) did not load, the game's is shown" % [which, os.FONTS[which]])
		names.append(got.get_font_name())
		var licence := String(os.FONTS[which]).get_basename().trim_suffix("-Regular") + "-OFL.txt"
		if not FileAccess.file_exists(dir.path_join(licence)):
			return _fail("no licence file %s" % licence)
	return _pass("loaded %s, each with its licence" % ", ".join(names))


# ------------------------------------------------------------------ the desktop

func _check_shell() -> Dictionary:
	var os := _os()
	if os == null:
		return _fail("views/computer_os.gd is not loaded")
	if os.live:
		return _skip("somebody sits at a computer")
	os.start("pressroom", sample())
	var bad := await _shell(os)
	os.stop()
	if bad == "" and os.view.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		bad = "the screen is still being drawn after leaving"
	return _pass("desktop, taskbar and launcher fit the screen, search and Back work") if bad == "" else _fail(bad)


func _shell(os: Object) -> String:
	await _frames(3)
	if not os.booting():
		return "there is no boot screen"
	os.skip_boot()
	await _frames(2)
	if os.booting():
		return "the boot screen can not be skipped"
	var bad := fits(os.root)
	if bad != "":
		return "desktop: " + bad
	for id: String in os.DEVICES["pressroom"]["programs"]:
		if os.root.find_child("Shortcut_" + id, true, false) == null:
			return "no shortcut for %s" % id
	for want: String in ["Launcher", "Clock", "Leave"]:
		var node := os.root.find_child(want, true, false) as Control
		if node == null or not node.is_visible_in_tree():
			return "the taskbar has no %s" % want
	os.toggle_launcher()
	await _frames(3)
	bad = fits(os.root)
	if bad != "":
		return "launcher: " + bad
	if not os.typing():
		return "the search does not take the keys when the launcher opens"
	if os.matches("pressroom", "coin", []) != ["rigs", "log"] or not os.matches("pressroom", "zzz", []).is_empty():
		return "the search finds %s for coin" % str(os.matches("pressroom", "coin", []))
	if String(os.matches("pressroom", "", ["log"])[0]) != "log":
		return "the last used program is not first"
	os.open_program("queue")
	os.show_launcher(true)
	if not os.back() or os.program != "queue":
		return "Back did not close the launcher first"
	if not os.back() or os.program != "":
		return "Back did not close the program"
	if os.back():
		return "Back on the desktop did not hand over to leaving"
	return ""


func _check_pressroom() -> Dictionary:
	var os := _os()
	if os == null:
		return _fail("views/computer_os.gd is not loaded")
	if os.live:
		return _skip("somebody sits at a computer")
	var asked: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asked.append([op, data])
	os.asked.connect(ear)
	os.start("pressroom", sample())
	var bad := await _pressroom(os, asked)
	os.stop()
	os.asked.disconnect(ear)
	return _pass("Print Queue, Rig Setup and Output Log show the numbers and ask for the right miner") if bad == "" \
		else _fail(bad)


func _pressroom(os: Object, asked: Array) -> String:
	for row: Array in [["queue", 3], ["rigs", 1], ["log", 2]]:
		os.open_program(String(row[0]))
		await _frames(3)
		var table: Object = os.root.find_child("Table", true, false)
		if table == null or table.row_count() != int(row[1]):
			return "%s shows %d rows, want %d" % [row[0], table.row_count() if table != null else -1, row[1]]
		var bad := fits(os.root)
		if bad != "":
			return "%s: %s" % [row[0], bad]
	os.open_program("queue")
	await _frames(2)
	(os.root.find_child("Filter_Miners", true, false) as Button).pressed.emit()
	await _frames(2)
	if os.root.find_child("Table", true, false).row_count() != 1:
		return "the Miners filter does not filter"
	os.open_program("rigs")
	await _frames(2)
	os.root.find_child("Table", true, false).row_button(0).pressed.emit()
	await _frames(3)
	var bad_rigs := fits(os.root)
	if bad_rigs != "":
		return "Rig Setup with a miner picked: " + bad_rigs
	if os.root.find_child("devalue_kastelkoin", true, false) != null:
		return "a miner can push down the coin it mines"
	asked.clear()
	(os.root.find_child("coin_chromecoin", true, false) as Button).pressed.emit()
	(os.root.find_child("devalue_harbourium", true, false) as Button).pressed.emit()
	if asked.size() != 2 or String(asked[0][0]) != "coin" or String(asked[1][0]) != "devalue":
		return "two clicks asked for %s" % str(asked)
	var first: Dictionary = asked[0][1]
	if String(first["rack"]) != "/r1" or int(first["index"]) != 2 or String(first["coin"]) != "chromecoin" \
			or String(first["size"]) != "large":
		return "the coin button asked for %s" % str(first)
	var fresh := sample()
	(fresh["rows"][2] as Dictionary)["pending"] = "chromecoin"
	os.set_state(fresh)
	await _frames(2)
	var button := os.root.find_child("coin_chromecoin", true, false) as Button
	if button == null or not button.button_pressed:
		return "a waiting switch is not shown"
	os.set_state({"rows": [], "log": [], "coins": COINS, "mining": true})
	await _frames(2)
	if not (os.root.find_child("Empty", true, false) as Control).is_visible_in_tree():
		return "an empty home shows no line"
	os.set_lost(true)
	await _frames(1)
	return fits(os.root)


## A made up home: two printers, a miner, two collects.
static func sample() -> Dictionary:
	return {"home": "Test home", "racks": 1, "mining": true, "coins": COINS.duplicate(true), "rows": [
		{"rack": "/r1", "rack_no": 1, "shelf": 1, "index": 0, "kind": "printer", "size": "small", "status": "run",
			"tray": 41.5, "cap": 400.0, "per_hour": 2000.0, "coin": "", "down": "", "pending": ""},
		{"rack": "/r1", "rack_no": 1, "shelf": 2, "index": 1, "kind": "printer", "size": "medium", "status": "power",
			"tray": 1234.0, "cap": 1234.0, "per_hour": 6000.0, "coin": "", "down": "", "pending": ""},
		{"rack": "/r1", "rack_no": 1, "shelf": 3, "index": 2, "kind": "miner", "size": "large", "status": "run",
			"tray": 1.25, "cap": 40.0, "per_hour": 3.2, "coin": "kastelkoin", "down": "", "pending": ""}],
		"log": [{"what": "kastelkoin", "amount": 1.5, "day": 4, "time": "13:05", "seized": true},
			{"what": "cash", "amount": 1250, "day": 3, "time": "09:40", "seized": false}]}


## "" when every button, text field and label that shows has a size and lies on the 800 x 600 screen. Rows inside a
## scrolling list may lie below its edge; the list itself may not.
static func fits(root: Control) -> String:
	var screen := Rect2(0, 0, 800, 600).grow(0.5)
	for node: Node in root.find_children("*", "Control", true, false):
		var c := node as Control
		if not c.is_visible_in_tree() or not (c is BaseButton or c is LineEdit or c is Label or c is ScrollContainer):
			continue
		if c is Label and (c as Label).text == "":
			continue
		if c.size.x < 2.0 or c.size.y < 2.0:
			return "%s has no size (%s)" % [c.name, c.size]
		if not _in_scroll(c, root) and not screen.encloses(c.get_global_rect()):
			return "%s is off the screen (%s)" % [c.name, c.get_global_rect()]
	return ""


static func _in_scroll(c: Control, root: Control) -> bool:
	var at := c.get_parent()
	while at != null and at != root:
		if at is ScrollContainer:
			return true
		at = at.get_parent()
	return false


# ------------------------------------------------------------------ the seat

func _check_pointer() -> Dictionary:
	var seat: Variant = _seat_script()
	var at := Transform3D(Basis(Vector3.UP, 0.7), Vector3(3, 1, -2))
	var size := Vector2(0.478, 0.3585)
	var eye := at * Vector3(0.0, 0.0, 0.4)
	for uv: Vector2 in [Vector2(0.5, 0.5), Vector2(0.02, 0.02), Vector2(0.98, 0.3), Vector2(0.1, 0.97)]:
		var point := at * Vector3((uv.x - 0.5) * size.x, (0.5 - uv.y) * size.y, 0.0)
		var got: Vector2 = seat.hit(at, size, eye, (point - eye).normalized())
		if got.distance_to(uv) > 0.001:
			return _fail("a click at %s lands on %s" % [uv, got])
	if (seat.hit(at, size, eye, at.basis.x) as Vector2).x >= 0.0 \
			or (seat.hit(at, size, at * Vector3(0, 0, -0.4), at.basis.z) as Vector2).x >= 0.0 \
			or (seat.hit(at, size, eye, (at * Vector3(0.3, 0, 0) - eye).normalized()) as Vector2).x >= 0.0:
		return _fail("a click beside or behind the monitor lands on its screen")
	var far: float = seat.distance_for(size, 75.0, 16.0 / 9.0)
	var share := size.y / (2.0 * far * tan(deg_to_rad(37.5)))
	if share < 0.55 or share > 0.65:
		return _fail("the screen fills %.2f of the view, want 0.55 to 0.65" % share)
	if seat.looks_away(Vector2(10, 5)) or not seat.looks_away(Vector2(40, 0)) or not seat.looks_away(Vector2(0, -30)):
		return _fail("looking away starts at the wrong angle")
	var key := InputEventKey.new()
	key.keycode = KEY_F1
	if not seat.is_function_key(key):
		return _fail("F1 is taken")
	key.keycode = KEY_F4
	key.alt_pressed = true
	if not seat.is_function_key(key):
		return _fail("Alt+F4 is taken")
	key.alt_pressed = false
	key.keycode = KEY_M
	if seat.is_screen_key(key) or seat.is_function_key(key):
		return _fail("M does not reach the game")
	return _pass("clicks land where they point, the screen fills %.0f %% of the view, F1 and Alt+F4 are left alone"
		% (share * 100.0))


func _check_seat() -> Dictionary:
	if not net.feature_on(FEATURE):
		return _skip("feature %s is off" % FEATURE)
	var part := _part()
	var os := _os()
	var player := UIManager.local_player as Player
	if part == null or os == null or player == null:
		return _fail("no computer part, no desktop or no player")
	if os.live or not UIManager.open_stack.is_empty():
		return _skip("a window is open")
	if player.is_dead() or player.is_in_vehicle() or player.is_sitting():
		return _skip("the player can't sit down at a computer now")
	if not part._ensure_window(os):
		return _fail("the seat's window could not be made")
	var id := StringName(String(part.Item.DEVICES["pressroom"]["id"]))
	var node := ItemDB.get_item(id).placeable_scene.instantiate() as Node3D
	node.name = "HoodRpScratchComputer"
	player.get_parent().add_child(node)
	node.global_position = player.global_position + Vector3(0.0, 30.0, 0.0)   # in the open air, in nobody's way
	var seat: Object = part.window
	seat.sit(node, "pressroom", sample())
	var bad := await _seat(part, os, seat, player)
	if seat.is_open:
		seat.get_up()
	await get_tree().create_timer(0.9).timeout
	if bad == "" and (player.is_inventory_view() or UIManager.open_stack.has(seat)):
		bad = "leaving did not give the view back"
	if bad == "" and os.live:
		bad = "the desktop still runs after leaving"
	node.queue_free()
	return _pass("the camera comes in, clicks land, looking away rests the screen, leaving works") if bad == "" \
		else _fail(bad)


func _seat(_part_in: Object, os: Object, seat: Object, player: Player) -> String:
	await get_tree().create_timer(0.9).timeout   # the camera is there after 0.42 s
	if not seat.is_open:
		return "the seat closed by itself"
	if not player.is_inventory_view():
		return "the game's camera did not come in"
	var cam := player.camera
	var host := cam.get_viewport().get_parent() as SubViewportContainer
	var seen := cam.unproject_position(seat.quad.global_position)
	var scale := Vector2.ONE
	var at := seen
	if host != null:
		scale = host.size / cam.get_viewport().get_visible_rect().size
		at = host.get_global_transform_with_canvas() * (seen * scale)
	var uv: Vector2 = seat.pick(at)
	if uv.distance_to(Vector2(0.5, 0.5)) > 0.02:
		return "the middle of the monitor is %s on its screen" % str(uv)
	seat.turn(Vector2(50, 0))
	if not seat.away or os.view.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		return "looking away does not rest the screen"
	if not seat.pad_nav_roots().is_empty():
		return "the controller still reaches the screen while looking away"
	var picture: Texture2D = (seat.quad.material_override as StandardMaterial3D).albedo_texture
	if picture == null or picture == os.view.get_texture():
		return "looking away shows no idle picture"
	seat.turn(Vector2(-50, 0))
	if seat.away or os.view.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		return "looking back does not bring the desktop back"
	return ""


# ------------------------------------------------------------------ helpers

func _part() -> Object:
	return Engine.get_meta(&"hood_rp_computer_screen") if Engine.has_meta(&"hood_rp_computer_screen") else null


func _os() -> Object:
	return Engine.get_meta(&"hood_rp_computer_os") if Engine.has_meta(&"hood_rp_computer_os") else null


func _seat_script() -> Script:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir()
		.path_join("computer/computer_window.gd"))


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
