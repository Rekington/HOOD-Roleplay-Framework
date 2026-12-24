extends Node
## Tester checks for our in-world computers (J56): server modules/computers.gd, the desktop views/computer_os.gd, its
## PressRoom programs and the seat computer/computer_window.gd. Run by parts/selftest.gd. MIT License, Copyright (c)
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
##   computer_fit         the picture lies inside the monitor's opening with the same thin black edge all round, has the
##                        desktop's shape, and the opening is the one the game's monitor model really has; on our own
##                        computers and on those in the shops that run Ledgerline.
##   computer_fonts       the three fonts load from assets/fonts and their licences are beside them.
##   computer_shell       the desktop, taskbar and launcher: every control is visible, has a size and is on the 800 x 634
##                        screen; the search finds and misses; Back closes the launcher, then the program, then nothing.
##   computer_windows     two programs at once: dragged and never off the desktop, put away and brought back, made big and
##                        small again, closed one by one; a list sorts up, down and back without changing what a row is;
##                        a message box and a menu close with Back; and a home with a very long name on all four systems.
##   computer_character   the cards of each system say what made up numbers say and nothing else, a card opens its program,
##                        the screensaver comes and one key ends it without doing more, the graphs open and fit.
##   computer_pressroom   the three programs on made up numbers: their rows, filters and buttons, all on the screen, and
##                        Rig Setup asks for exactly the miner and coin that were clicked.
##   computer_pointer     the pointer's math, the camera distance, looking away, and the keys that are never taken.
##   computer_seat        (feature on) a scratch computer near us: the camera comes in, the middle of the monitor is the
##                        middle of the screen, looking away shows the idle picture and takes no clicks, looking back
##                        brings the desktop back, and leaving gives the view back.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["computer_engine", "computer_refused", "computer_item", "computer_fit", "computer_fonts", "computer_shell",
	"computer_windows", "computer_character", "computer_pressroom", "computer_pointer", "computer_seat"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "computers"
const WAIT := 6.0
const ENGINE_CHECKS := ["computer_lock", "computer_freed", "computer_permission", "computer_rooms", "computer_coin",
	"computer_log", "computer_status", "computer_item", "computer_market", "computer_papers", "computer_dates", "computer_store", "computer_install", "computer_names", "computer_guesses", "computer_stranger", "computer_rights", "computer_owner", "computer_unnamed", "computer_crew", "web_line", "web_pages", "kastel_link", "web_hidden", "mail", "computer_power",
	"computer_case_key", "computer_case_blank", "computer_case_owner", "computer_one_kind", "computer_case_vault", "computer_case_state",
	"computer_parts", "computer_catalog", "computer_part_place", "computer_open_case",
	"net_card_gift", "net_cards", "computer_slow", "computer_disk",
	"computer_links", "web_own",
	"online_words", "online_advert"]   # the Herald's site (modules/herald_online.gd)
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
		"computer_fit":
			return _check_fit()
		"computer_character":
			return await _check_character()
		"computer_windows":
			return await _check_windows()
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


func _check_fit() -> Dictionary:
	var part := _part()
	var os := _os()
	if part == null or os == null:
		return _fail("the computers are not loaded")
	var Item: GDScript = part.Item
	var shape: float = Item.SCREEN_SIZE.x / Item.SCREEN_SIZE.y
	if absf(shape - float(os.SCREEN.x) / float(os.SCREEN.y)) > 0.002:
		return _fail("the picture is %.4f wide for its height, the desktop %.4f" % [shape, float(os.SCREEN.x) / float(os.SCREEN.y)])
	var bad := ""
	for device: String in Item.DEVICES:
		var node: Node = ItemDB.get_item(StringName(String(Item.DEVICES[device]["id"]))).placeable_scene.instantiate()
		if bad == "":
			bad = _glass(Item, node as Node3D, node.get_node(^"Monitor") as Node3D, false)
			bad = "%s: %s" % [device, bad] if bad != "" else ""
		node.free()
	var shops := 0
	for node: Node in get_tree().get_nodes_in_group(&"store_computer"):
		if bad == "" and part.runs(node) and node.get_node_or_null(^"Screen") != null:
			shops += 1
			bad = _glass(Item, node as Node3D, node.get_node(^"Visual/Monitor") as Node3D, true)
			bad = "%s: %s" % [node.get(&"business"), bad] if bad != "" else ""
	return _pass("the picture fits the opening of every monitor, %d in shops" % shops) if bad == "" else _fail(bad)


## The picture against the monitor it lies on. `placed`: in the world, where a monitor may stand turned on its desk.
func _glass(Item: GDScript, node: Node3D, monitor: Node3D, placed: bool) -> String:
	var rects: Array = []
	for part_name: String in ["Screen", "Backing"]:
		var quad := node.get_node(NodePath(part_name)) as MeshInstance3D
		var at := monitor.transform.affine_inverse() * quad.transform
		if placed:
			at = monitor.global_transform.affine_inverse() * quad.global_transform
		if at.basis.z.dot(Vector3.BACK) < 0.9999 or at.basis.x.dot(Vector3.RIGHT) < 0.9999:
			return "%s is turned against the monitor" % part_name
		if at.origin.z < Item.GLASS_AT.z or at.origin.z > Item.GLASS_AT.z + 0.003:
			return "%s is %.1f mm off the glass" % [part_name, (at.origin.z - Item.GLASS_AT.z) * 1000.0]
		var size: Vector2 = (quad.mesh as QuadMesh).size * Vector2(at.basis.x.length(), at.basis.y.length())
		rects.append(Rect2(Vector2(at.origin.x, at.origin.y) - size * 0.5, size))
	var opening := _opening(monitor)
	if opening.size == Vector2.ZERO:   # a run without a picture keeps no model: what was measured
		opening = Rect2(Vector2(Item.GLASS_AT.x, Item.GLASS_AT.y) - Item.GLASS_SIZE * 0.5, Item.GLASS_SIZE)
	var picture: Rect2 = rects[0]
	var black: Rect2 = rects[1]
	if not black.is_equal_approx(opening) and (black.position.distance_to(opening.position) > 0.0006
			or black.end.distance_to(opening.end) > 0.0006):
		return "the black lies at %s, the opening is %s" % [black, opening]
	var edges := [picture.position.x - opening.position.x, opening.end.x - picture.end.x,
		picture.position.y - opening.position.y, opening.end.y - picture.end.y]
	for edge: float in edges:
		if edge < 0.001 or edge > 0.003:
			return "the black edge is %s, want 1 to 3 mm on every side" % str(edges)
	return ""


## The glass of a monitor, from its model: the four corners that lie deeper than the bezel's front.
static func _opening(monitor: Node3D) -> Rect2:
	var out := Rect2()
	var first := true
	for node: Node in monitor.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var arrays := mesh.surface_get_arrays(0)
		if arrays.size() <= Mesh.ARRAY_VERTEX or not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			continue
		for at: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			if at.z > 0.24 and at.z < 0.26:
				out = Rect2(Vector2(at.x, at.y), Vector2.ZERO) if first else out.expand(Vector2(at.x, at.y))
				first = false
	return out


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
	os._ask_log_on()
	await _frames(2)
	var log_on := fits(os.root)
	if log_on != "" or not os.booting() or not os.at_log_on():
		return "logging on: %s" % log_on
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
	for id: String in ["this", "help"]:
		os.open_program(id)
		await _frames(2)
		bad = fits(os.root)
		if bad != "" or os.program != id:
			return "%s: %s" % [id, bad]
		os.close_program()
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


func _check_windows() -> Dictionary:
	var os := _os()
	if os == null:
		return _fail("views/computer_os.gd is not loaded")
	if os.live:
		return _skip("somebody sits at a computer")
	os.start("pressroom", sample())
	os.skip_boot()
	var bad := await _windows(os)
	for device: String in os.DEVICES:
		if bad != "":
			break
		var state := sample()
		state["home"] = "A home with a name that is far too long for any box, bar or menu it could stand in"
		os.start(device, state)
		await _frames(2)
		os._ask_log_on()
		await _frames(2)
		bad = fits(os.root)
		os.toggle_launcher()
		await _frames(2)
		bad = fits(os.root) if bad == "" else bad
		os.open_program("this")
		await _frames(2)
		bad = fits(os.root) if bad == "" else bad
		bad = "%s with a long name: %s" % [device, bad] if bad != "" else ""
	os.stop()
	return _pass("windows stack, move, rest and come back; lists sort; long names fit") if bad == "" else _fail(bad)


func _windows(os: Object) -> String:
	os.open_program("queue")
	os.open_program("log")
	await _frames(3)
	var queue: Control = os.open["queue"]
	var log_window: Control = os.open["log"]
	if not queue.visible or not log_window.visible or os.front() != log_window:
		return "two programs are not open at once, the newer one in front"
	if queue.position == log_window.position:
		return "the second window hides the first one's title"
	var from := log_window.position
	var at: Vector2 = log_window.position + Vector2(120, 14)
	_mouse(os, at, true)
	_move(os, at, Vector2(20, 30))
	_mouse(os, at + Vector2(20, 30), false)
	if log_window.position.distance_to(from + Vector2(20, 30)) > 1.5:
		return "dragging by 20, 30 moves a window from %s to %s" % [from, log_window.position]
	log_window.place(Vector2(5000, 5000))
	if not Rect2(Vector2.ZERO, os.room()).encloses(log_window.get_rect()):
		return "a window leaves the desktop: %s" % log_window.get_rect()
	_mouse(os, queue.position + Vector2(120, 14), true)
	_mouse(os, queue.position + Vector2(120, 14), false)
	if os.program != "queue":
		return "a click on a window does not bring it to the front"
	os.minimise("queue")
	if queue.visible or os.program != "log" or os.root.find_child("Task_queue", true, false) == null:
		return "a window that is put away still shows, or is gone from the taskbar"
	(os.root.find_child("Task_queue", true, false) as Button).pressed.emit()
	if not queue.visible or os.program != "queue":
		return "the taskbar does not bring a window back"
	var small := queue.get_rect()
	queue.toggle_big()
	await _frames(2)
	var bad := fits(os.root)
	if queue.size != os.room() or bad != "":
		return "made big it is %s: %s" % [queue.size, bad]
	queue.toggle_big()
	if queue.get_rect() != small:
		return "made small again it is at %s, not %s" % [queue.get_rect(), small]
	var table: Object = queue.find_child("Table", true, false)
	table.select(1)
	table.sort_by(3)
	if table.order() != [2, 0, 1]:
		return "sorted by the tray the rows are %s" % str(table.order())
	table.sort_by(3)
	os.set_state(sample())
	if table.order() != [1, 0, 2] or table.selected != 1:
		return "new numbers lose the order (%s) or the picked row (%d)" % [table.order(), table.selected]
	table.sort_by(3)
	if table.order() != [0, 1, 2]:
		return "the third press does not give the first order back"
	if table.compare("$1,200", "$90") <= 0 or table.compare("1.5 of 40 KKN", "12 of 40 KKN") >= 0 or table.compare("b", "A") <= 0:
		return "numbers or words are sorted wrongly"
	os.message("error", "Test", "A refusal with quite a few words in it, as the server may well send one some day.")
	await _frames(2)
	bad = fits(os.root)
	if bad != "" or not os.back() or os.program != "queue":
		return "a message box: %s" % bad
	if not os.back() or os.program != "log" or not os.back() or os.program != "" or os.back():
		return "Back does not close one window after the other"
	return ""


func _check_character() -> Dictionary:
	var os := _os()
	if os == null:
		return _fail("views/computer_os.gd is not loaded")
	if os.live:
		return _skip("somebody sits at a computer")
	var bad := await _character(os)
	os.stop()
	return _pass("cards, screensaver and graphs of the four systems work") if bad == "" else _fail(bad)


func _character(os: Object) -> String:
	var cards := func(device: String, state: Dictionary, programs: Array) -> Array: return os._decor.cards(device, state, programs)
	var job: Array = cards.call("pressroom", sample(), [])
	if job.size() != 1 or String(job[0]["lines"][0][1]) != "2 of 3" or String(job[0]["lines"][1][1]) != GameState.format_money(1275):
		return "the job card says %s" % str(job)
	var home := {"rows": [], "hearth": {"lease": {"left": 3600, "left_text": "1 h", "price": 80}, "bills": {"total": 120},
		"boxes": [{"name": "Fridge", "fresh": false, "more": 0, "things": [{"name": "Milk", "count": 1}]}]}}
	var heads := func(all: Array) -> Array: return all.map(func(row: Dictionary) -> String: return String(row["opens"]))
	if heads.call(cards.call("hearth", home, ["lease", "bills", "storage"])) != ["lease", "bills", "storage"]:
		return "the notes open %s" % str(heads.call(cards.call("hearth", home, ["lease", "bills", "storage"])))
	if not (cards.call("hearth", home, []) as Array).is_empty():
		return "a program that is off has a note"
	home["hearth"] = {"lease": {"left": 900000}, "bills": {"total": 0}, "boxes": [{"name": "Fridge", "fresh": true, "more": 0, "things": []}]}
	if not (cards.call("hearth", home, ["lease", "bills", "storage"]) as Array).is_empty():
		return "a home in order has notes: %s" % str(cards.call("hearth", home, ["lease", "bills", "storage"]))
	if not (cards.call("ledgerline", {"ledger": {"shop": {"today": 5}}}, []) as Array).is_empty():
		return "somebody without the till sees the takings"
	for device: String in os.DEVICES:
		os.start(device, sample())
		await _frames(2)
		os.skip_boot()
		await get_tree().create_timer(0.5).timeout
		var bad := fits(os.root)
		if bad != "":
			return "%s: %s" % [device, bad]
		for i: int in os._cards.get_child_count():
			(os._cards.get_child(i) as Button).pressed.emit()
			await _frames(2)
			if os.program == "":
				return "%s: card %d opens nothing" % [device, i]
	os.start("pressroom", sample())
	os.skip_boot()
	os.open_program("log")
	os._quiet = os.SAVER_AFTER
	await _frames(2)
	if not os.resting():
		return "there is no screensaver after a minute"
	if not os.back() or os.resting() or os.program != "log":
		return "the key that ends the screensaver does more than that"
	(os.on_top().find_child("Tab_graph", true, false) as Button).pressed.emit()
	await _frames(3)
	var days: Dictionary = os.on_top().page.by_day([{"what": "cash", "amount": 50, "day": 5}, {"what": "cash", "amount": 20, "day": 3},
		{"what": "kastelkoin", "amount": 2.0, "day": 9}, {"what": "cash", "amount": 5, "day": 5}])
	if days != {"first": 3, "sums": [20, 0, 55]}:
		return "the cash by day is %s" % str(days)
	var last := fits(os.root)
	if last != "":
		return "Output Log's graph: " + last
	os.start("nodeos", sample())
	os.skip_boot()
	os.open_program("rigwatch")
	await _frames(2)
	(os.on_top().find_child("Tab_prices", true, false) as Button).pressed.emit()
	await _frames(3)
	last = fits(os.root)
	return "" if last == "" else "Rig Watch's prices: " + last


func _mouse(os: Object, at: Vector2, down: bool) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = down
	press.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	press.position = at
	press.global_position = at
	os.view.push_input(press, true)


func _move(os: Object, from: Vector2, by: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = from + by
	motion.global_position = from + by
	motion.relative = by
	os.view.push_input(motion, true)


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
		var table: Object = os.on_top().find_child("Table", true, false)
		if table == null or table.row_count() != int(row[1]):
			return "%s shows %d rows, want %d" % [row[0], table.row_count() if table != null else -1, row[1]]
		var bad := fits(os.root)
		if bad == "" and row[0] == "queue":
			bad = cut_cell(table)
		if bad != "":
			return "%s: %s" % [row[0], bad]
	os.open_program("queue")
	await _frames(2)
	(os.on_top().find_child("Tab_miner", true, false) as Button).pressed.emit()
	await _frames(2)
	if os.on_top().find_child("Table", true, false).row_count() != 1:
		return "the Miners filter does not filter"
	os.open_program("rigs")
	await _frames(2)
	os.on_top().find_child("Table", true, false).row_button(0).pressed.emit()
	await _frames(3)
	var bad_rigs := fits(os.root)
	if bad_rigs != "":
		return "Rig Setup with a miner picked: " + bad_rigs
	if os.on_top().find_child("devalue_kastelkoin", true, false) != null:
		return "a miner can push down the coin it mines"
	asked.clear()
	(os.on_top().find_child("coin_chromecoin", true, false) as Button).pressed.emit()
	(os.on_top().find_child("devalue_harbourium", true, false) as Button).pressed.emit()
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
	var button := os.on_top().find_child("coin_chromecoin", true, false) as Button
	if button == null or not button.button_pressed:
		return "a waiting switch is not shown"
	os.set_state({"rows": [], "log": [], "coins": COINS, "mining": true})
	await _frames(2)
	if not (os.on_top().find_child("Empty", true, false) as Control).is_visible_in_tree():
		return "an empty home shows no line"
	os.set_state({"rows": [], "log": [], "coins": COINS, "mining": true, "unread": 2})
	await _frames(2)
	if not (os.on_top().find_child("Empty", true, false) as Label).text.contains("cable"):
		return "racks without a cable are not told"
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


## "" when every button, text field and label that shows has a size, lies on the 800 x 634 screen and inside its window,
## and every button is wide enough for its words. Rows inside a scrolling list may lie below its edge; the list itself
## may not.
static func fits(root: Control) -> String:
	var screen := Rect2(0, 0, 800, 634).grow(0.5)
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
		var window := _window_of(c, root)
		if window != null and not _in_scroll(c, root) and not window.get_global_rect().grow(0.5).encloses(c.get_global_rect()):
			return "%s sticks out of %s (%s)" % [c.name, window.name, c.get_global_rect()]
		var b := c as Button
		if b != null and b.text != "" and b.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING:
			var need := b.get_theme_font(&"font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				b.get_theme_font_size(&"font_size")).x + b.get_theme_stylebox(&"normal").get_minimum_size().x
			if b.icon != null:
				need += b.icon.get_width() + b.get_theme_constant(&"h_separation")
			if need > b.size.x + 1.0:
				return "\"%s\" needs %d, %s is %d wide" % [b.text, ceili(need), b.name, floori(b.size.x)]
	return ""


## "" when every cell of a list shows all its words, else the first one that is cut.
static func cut_cell(table: Object) -> String:
	for i: int in table.row_count():
		for node: Node in (table.row_button(i) as Button).find_children("*", "Label", true, false):
			var cell := node as Label
			var wide := cell.get_theme_font(&"font").get_string_size(cell.text, HORIZONTAL_ALIGNMENT_LEFT, -1, cell.get_theme_font_size(&"font_size")).x
			if wide > cell.size.x + 0.5:
				return "'%s' needs %d and has %d" % [cell.text, ceili(wide), floori(cell.size.x)]
	return ""


static func _window_of(c: Control, root: Control) -> Control:
	var at := c.get_parent()
	while at != null and at != root:
		if String(at.name).begins_with("Window_"):
			return at as Control
		at = at.get_parent()
	return null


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
	var size: Vector2 = _part().Item.SCREEN_SIZE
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
	var hud: Node = UIManager.hud_node()
	var cross: CanvasItem = hud.get(&"crosshair") as CanvasItem if hud != null else null
	if bad == "" and cross != null and cross.modulate.a < 0.5:
		bad = "the game's crosshair does not come back"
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
	var hud: Node = UIManager.hud_node()
	var cross: CanvasItem = hud.get(&"crosshair") as CanvasItem if hud != null else null
	if cross != null and cross.modulate.a > 0.01:
		return "the game's crosshair shows over the desktop"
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
