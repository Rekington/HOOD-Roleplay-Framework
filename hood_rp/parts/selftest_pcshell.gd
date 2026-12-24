extends Node
## Tester checks for HOOD 2000, the desktop behind the switch `pc_shell` (computer/os_shell.gd). Run by
## parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Same shape as parts/selftest_computers.gd, whose
## sample() and fits() it uses. It works on the shell itself, so it runs with the switch off too.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
##
## Checks (CHECKS):
##   pcshell_power     off, the power button, a start that nothing hurries and that counts the memory and names every part,
##                     then the Log On box; Shut Down and Restart tell the server.
##   pcshell_devices   Device Manager shows every part, the network card and the monitor, for the owner and for another; what
##                     moved into Settings, and that old names still find it.
##   pcshell_hardware  the open case: a part goes in and comes out, what is in use stays in, more room and more windows.
##   pcshell_servers   Server Manager: a service goes in and runs, a folder and its rights, a copy and what comes back.
##   pcshell_firewall  Server Manager's Users and Firewall tabs, one user's rights in a folder, the log by kind, joining a Log On
##                     Server in Users, the Rights of the Shared Folder and a server that does not answer.
##   pcshell_network   the Network drive: the gang's folder, a joined computer, a copy each way, delete, the three folders of Received.
##   pcshell_sums      the sums without a screen: fitting, sizing and sharing windows, where a menu goes, the grid, the
##                     names of keys; every program has its words, its folder and its picture, and every picture is drawn.
##   pcshell_start     the start screens, the log on box and "It is now safe" fit the screen and can be gone through.
##   pcshell_desktop   icons are picked and opened by two presses, by the keys and by letters; the taskbar and clock fit.
##   pcshell_windows   open, drag, size, put away, bring back, make big, the order, eight and more, Show Desktop, tiling.
##   pcshell_menus     STARTUP with its folders, by mouse and by keys; the window's menu; the right button on an icon.
##   pcshell_boxes     a box shuts out its window only, the system's box everything; Esc takes away one thing at a time.
##   pcshell_asks      an ask greys its button, waits for its own number, and gives up by itself.
##   pcshell_programs  every program of the four machines opens from the registry and fits, in every scheme and large.
##   pcshell_own       a program brought from outside: menus, keys, a title, a box before closing, the clipboard.

##   pcshell_logon     the first time at a computer, a stranger's Log On box, what a user and a Guest may open, Users, Shared.
##   pcshell_owner     the owner at the Log On box, a forgotten password from end to end, Log Off and Restart.
##   pcshell_ownername main's real computer with the server (hood_rp_server/modules/machines.gd, pclogon_selftest): a turned KASTEL
##                     terminal whose owner is "user", a name nobody chose. The owner sits down and gets the setup, chooses name and
##                     password, logs off, logs on with their own typed name; then Forgot Password, keeps or changes the name, logs on.
##   pcshell_recent    a deleted program or file leaves the recent ones for good, also out of what was saved before.
##   pcshell_crew      the Network Setup Wizard from end to end, and the gang's programs.
##   pcshell_web       HOOD.Net Online from the screen name to the welcome screen, and HOOD Browser: every kind of block,
##                     Back and Forward, favourites, a button that asks first, a form, the line that drops.
##   pcshell_hidden    the second slot from empty to the Link, a hidden page that is never kept, the Wallet program.
##   pcshell_mail      the inbox, a letter read, answered and sent, a draft that is kept, the tray and the welcome screen.
##   pcshell_remote    Ledgerline Remote: the five shop programs on a home computer, for one of two shops.
##   pcshell_netbasic  what a home and a shop need for a basic network (computer/net_wizard.gd): the ticks, what to do, the button to
##                     the Upgrade Wizard (computer/net_upgrade.gd) with its box, tool, port and setting and the ports as they are
##                     now; it opens by itself once, normal and large.
##   pcshell_targets   the Network Map's list by kind and the target (computer/netmap_view.gd, netmap_target.gd): rename, ping, trays
##                     that are only read, a coin, a machine's name, its VLAN; nothing of it when the server sends nothing.
##   pcshell_netbox    what a box told and set at the box, now on the Network Map: every port with what is in it, the devices
##                     online, the Home Hub's wireless switched with a box first, What is a VLAN; only for the holder.
##   pcshell_links     Place Links (computer/place_links.gd): a code, the bar, each state with its own buttons, the price is asked first.
##   pcshell_ownpages  every ready made look of an own page can be read and fits, and the forms that write one (computer/web_blocks.gd).
##   pcshell_print     the Print box from four programs, never for a hidden page, and the Printer Manager.
##   pcshell_sitelooks every look of a site reads and fits, normal and large, at 100 and 150 percent: masthead, the open tab, the menu
##                     at the left, breadcrumb, big figures, UP and DOWN, a page without a look as before (computer/site_looks.gd).
##   pcshell_herald    herald_online (row 16): the Herald's site in its look, guest and subscriber pages as the server sends them
##                     (hood_rp_server/modules/herald_online.gd): sections at the left, the boxes in the rail at the right, the lead's
##                     head in its banner size with its deck, the Small Ads as printed, all on the page at 100 and 150 percent; a
##                     story named by its headline, the nameplate in the server's words; an advert written, shown and then paid.

const CHECKS := ["pcshell_sums", "pcshell_start", "pcshell_desktop", "pcshell_windows", "pcshell_menus", "pcshell_boxes",
	"pcshell_asks", "pcshell_programs", "pcshell_own", "pcshell_files", "pcshell_tools", "pcshell_store", "pcshell_logon", "pcshell_crew", "pcshell_web", "pcshell_hidden", "pcshell_mail", "pcshell_print", "pcshell_remote", "pcshell_hardware", "pcshell_network", "pcshell_servers",
	"pcshell_owner", "pcshell_recent", "pcshell_power", "pcshell_devices",
	"pcshell_netbasic", "pcshell_targets", "pcshell_netbox",
	"pcshell_firewall",
	"pcshell_links", "pcshell_ownpages",
	"pcshell_sitelooks",
	"pcshell_herald",
	"pcshell_ownername"]
const SELFTEST_ARG := "--hood-rp-selftest="
const PART_META := &"hood_rp_computer_screen"

var hood
var net: Node
var _on := false
var _Other: GDScript
var _walk_heard: Array = []     # pclogon_selftest_result, for pcshell_ownername


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("pclogon_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_walk_heard.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _result("skip", "not a selftest run")
	var part: Object = Engine.get_meta(PART_META) if Engine.has_meta(PART_META) else null
	if part == null:
		return _result("fail", "the computers are not loaded")
	var os: Object = part.shell()
	if os.live or (part.os() != null and part.os().live):
		return _result("skip", "somebody sits at a computer")
	_Other = load((get_script() as Script).resource_path.get_base_dir().path_join("selftest_computers.gd"))
	var bad := ""
	os.instant = true
	if check == "pcshell_sums":
		bad = _sums(os)
	else:
		os.start("pressroom", _Other.sample())
		await _frames(2)
		bad = await call(StringName("_" + check.trim_prefix("pcshell_")), os)
		if os.live:
			os.stop()
	os.instant = false
	if bad.begins_with("skip: "):
		return _result("skip", bad.trim_prefix("skip: "))
	return _result("pass" if bad == "" else "fail", "as it should be" if bad == "" else bad)


# ------------------------------------------------------------------ without a screen

func _sums(os: Object) -> String:
	var Windows: GDScript = os.Windows
	var area := Rect2(0, 0, 800, 598)
	if Windows.fit(Rect2(700, 590, 600, 440), Vector2(320, 220), area) != Rect2(200, 158, 600, 440):
		return "a window past the edge goes to %s" % Windows.fit(Rect2(700, 590, 600, 440), Vector2(320, 220), area)
	var wider: Rect2 = Windows.resized(Rect2(100, 100, 400, 300), Vector2i(-1, 0), Vector2(200, 0), Vector2(320, 220), area)
	if wider != Rect2(180, 100, 320, 300):
		return "the left edge pushed past the least size gives %s" % wider
	for n: int in [1, 2, 3, 5, 8]:
		var parts: Array = Windows.shares(n, area, n % 2 == 0)
		var sum := 0.0
		for one: Rect2 in parts:
			sum += one.get_area()
			if not area.encloses(one):
				return "%d windows side by side leave the desktop" % n
		if parts.size() != n or absf(sum - area.get_area()) > 800.0 * n:
			return "%d windows side by side do not fill the desktop" % n
	var Desktop: GDScript = load(_file(os, "os_desktop.gd"))
	var grid := [{"id": "a", "cell": Vector2i(0, 0)}, {"id": "b", "cell": Vector2i(0, 1)}, {"id": "c", "cell": Vector2i(1, 0)}]
	for row: Array in [["a", Vector2i.DOWN, "b"], ["a", Vector2i.RIGHT, "c"], ["b", Vector2i.RIGHT, "c"], ["a", Vector2i.UP, ""], ["", Vector2i.UP, "a"]]:
		if Desktop.beside(grid, row[0], row[1]) != row[2]:
			return "from icon %s by %s it goes to %s" % [row[0], row[1], Desktop.beside(grid, row[0], row[1])]
	var Store: GDScript = load(_file(os, "os_store.gd"))
	var read: Dictionary = Store.checked({"gone": 3, "start": [{}, "log"], "names": {"log": 5, "queue": "Trays"}, "auto": true}, Store.MACHINE)
	if read["gone"] != [] or read["start"] != ["log"] or read["names"] != {"queue": "Trays"} or read["auto"] != true or read["cells"] != {}:
		return "odd values in the desktop's file are read as %s" % str(read)
	if Desktop.cells_for(["a", "b"], {"a": ["x", 2], "b": [1.0, 1.0]}, Vector2i(2, 2), false) != {"a": Vector2i(0, 0), "b": Vector2i(1, 1)}:
		return "icons with odd places lie wrong"
	var Menu: GDScript = load(_file(os, "os_menu.gd"))
	var at: Vector2 = Menu.place(Vector2(200, 300), Rect2(790, 590, 0, 0), "below", Rect2(0, 0, 800, 634))
	if not Rect2(0, 0, 800, 634).encloses(Rect2(at, Vector2(200, 300))):
		return "a menu at the corner leaves the screen: %s" % at
	var key := _key_event(KEY_S, true)
	if os.hands.key_name(key) != "Ctrl+S" or os.hands.key_name(_key_event(KEY_S)) != "" or os.hands.key_name(_key_event(KEY_DELETE)) != "Del":
		return "Ctrl+S is called %s" % os.hands.key_name(key)
	for id: String in os.registry.ids():
		var row: Dictionary = os.registry.row(id)
		if String(row["words"]) == "" or (not bool(row["system"]) and not os.registry.FOLDERS.has(String(row["path"]))):
			return "%s has no words or no folder" % id
		os.icon(String(row["icon"]), 16)
		os.icon(String(row["icon"]) + "+arrow", 32)
	for row: Array in os.registry.QUICK:
		if String(row[2]) == "" or os.registry.has(String(row[2])):
			os.icon(String(row[0]), 16)
	var missing: Array = (os._glyphs.missing as Dictionary).keys()
	return "" if missing.is_empty() else "no picture for %s" % str(missing)


func _file(os: Object, file: String) -> String:
	return (os.get_script() as Script).resource_path.get_base_dir().path_join(file)


# ------------------------------------------------------------------ start and end

func _start(os: Object) -> String:
	if os.booting():
		return "the instant start still shows a start screen"
	os.stop()
	os.instant = false
	os.start("pressroom", _Other.sample())
	await _frames(2)
	if not os.booting():
		return "there is no start screen"
	for stage: String in ["bios", "splash", "welcome", "logon"]:
		os.boot.call(&"_go", stage)
		await _frames(2)
		var bad := _fits(os)
		if bad != "":
			return "%s: %s" % [stage, bad]
	if not os.at_log_on():
		return "the log on box is not there"
	os.boot.call(&"_go", "bios")
	_press(os, KEY_ENTER)
	await _frames(2)
	if not os.at_log_on():
		return "Enter while it starts goes past the log on box"
	_press(os, KEY_ENTER)
	await _frames(2)
	if os.boot.stage != "welcome":
		return "Enter in the log on box goes to %s" % os.boot.stage
	_press(os, KEY_ENTER)
	await _frames(2)
	if os.booting():
		return "Enter in the log on box does not log on"
	var left := [false]
	var ear := func() -> void: left[0] = true
	os.leave_asked.connect(ear)
	os.shut_down()
	await _frames(2)
	if os.box_up() == null:
		return "Shut Down shows no box"
	(os.box_up().find_child("Answer0", true, false) as Button).pressed.emit()
	await _frames(2)
	if os.boot.stage != "safe" or _fits(os) != "":
		return "the end shows %s %s" % [os.boot.stage, _fits(os)]
	await get_tree().create_timer(1.0).timeout
	os.leave_asked.disconnect(ear)
	if not left[0]:
		return "shutting down does not let the player go"
	os.stop()
	os.start("pressroom", _Other.sample())
	await _frames(2)
	return "" if os.boot.stage == "welcome" else "somebody who was just here sees %s" % os.boot.stage


# ------------------------------------------------------------------ the desktop

func _desktop(os: Object) -> String:
	var bad := _fits(os)
	if bad != "":
		return bad
	for id: String in ["my_computer", "queue", "rigs", "log"]:
		if os.root.find_child("Shortcut_" + id, true, false) == null:
			return "there is no icon for %s" % id
	var on := os.root.find_child("Shortcut_queue", true, false) as Control
	_click(os, _middle(on))
	if os.desktop.picked != ["queue"] or os.program != "":
		return "one press picks %s and opens %s" % [os.desktop.picked, os.program]
	_click(os, _middle(on))
	if os.program != "queue":
		return "two presses open nothing"
	os.close_program()
	_press(os, KEY_HOME)
	for i: int in 4:
		_press(os, KEY_DOWN)
	if os.desktop.focused != "rigs":
		return "Home and four times Down stand on %s" % os.desktop.focused
	_press(os, KEY_O, false, false, "o")
	if os.desktop.focused != "log":
		return "the letter O goes to %s" % os.desktop.focused
	_press(os, KEY_ENTER)
	if os.program != "log":
		return "Enter opens %s" % os.program
	os.close_program()
	_press(os, KEY_A, true)
	if os.desktop.picked.size() != 6:
		return "Ctrl+A picks %d of 6" % os.desktop.picked.size()
	_click(os, Vector2(400, 560))
	if not os.desktop.picked.is_empty():
		return "a press on the bare desktop keeps the icons picked"
	for want: String in ["Startup", "Clock", "Sign_net"]:
		var node := os.bar.find_child(want, true, false) as Control
		if node == null or not node.is_visible_in_tree():
			return "the taskbar has no %s" % want
	if os.bar.size != Vector2(800, 36):
		return "the taskbar is %s" % os.bar.size
	var fewer: Dictionary = _Other.sample()
	fewer["programs"] = ["queue"]
	os.open_program("log")
	os.set_state(fewer)
	await _frames(2)
	if os.root.find_child("Shortcut_log", true, false) != null or os.program != "":
		return "a program that was switched off is still there"
	fewer = fewer.duplicate(true)
	fewer.erase("programs")
	fewer["net"] = {"online": false, "text": "Not on the network"}
	os.set_state(fewer)
	await _frames(2)
	bad = await _icons(os)
	if bad != "":
		return bad
	fewer = fewer.duplicate(true)
	fewer["programs"] = ["queue"]
	os.set_state(fewer)
	var tree: Object = load(_file(os, "os_start.gd")).new()
	var rows: Array = tree.folder(os, "print_room")
	if rows.size() != 1 or rows[0]["id"] != "queue":
		return "the Programs menu does not follow the switches: %d rows" % rows.size()
	return ""


## Dragging, the band, names, taking away and putting back, arranging.
func _icons(os: Object) -> String:
	var desk: Object = os.desktop
	if os.root.find_child("Shortcut_network", true, false) == null or os.root.find_child("Sign_netlost", true, false) == null:
		return "off the network: no Network icon, or the line looks well"
	var log_icon := os.root.find_child("Shortcut_log", true, false) as Control
	_drag(os, _middle(log_icon), Vector2(170, 10))
	await _frames(1)
	log_icon = os.root.find_child("Shortcut_log", true, false) as Control
	if desk._item("log")["cell"].x != 2 or desk._ghost != null:
		return "dragged to the right it lies in %s" % desk._item("log")["cell"]
	os.set_state(os.state.duplicate(true))
	desk.fill()
	if desk._item("log")["cell"].x != 2:
		return "it does not stay where it was put"
	var queue := os.root.find_child("Shortcut_queue", true, false) as Control
	_drag(os, _middle(queue), Vector2(2000, 0))
	if desk._item("queue")["cell"].x != 0:
		return "dropped off the screen it does not go back"
	_button(os, Vector2(130, 590), true)
	_motion(os, Vector2(2, 2), Vector2(-128, -588), MOUSE_BUTTON_MASK_LEFT)
	if desk._band == null or not desk.picked.has("queue") or desk.picked.has("log"):
		return "the band picks %s" % str(desk.picked)
	if not os.back() or desk._band != null or not desk.picked.is_empty():
		return "Esc does not end the band"
	_button(os, Vector2(2, 2), false)
	desk.pick("log")
	os.focus(desk._icons["log"])
	_press(os, KEY_F2)
	await _frames(1)
	if desk._field == null or _fits(os) != "":
		return "F2 gives no field: %s" % _fits(os)
	desk._field.text = "Old trays"
	_press(os, KEY_ENTER)
	await _frames(2)
	if String(desk._item("log")["title"]) != "Old trays":
		return "the new name is not there: %s" % desk._item("log")["title"]
	desk.pick("log")
	os.focus(desk._icons["log"])
	_press(os, KEY_DELETE)
	await _frames(1)
	if os.box_up() == null or _fits(os) != "":
		return "Delete asks nothing"
	_press(os, KEY_ENTER)
	await _frames(1)
	if not desk._item("log").is_empty() or not os.can_open("log"):
		return "a deleted shortcut is still there, or its program is gone"
	desk.put_back("log")
	if desk._item("log").is_empty():
		return "it does not come back"
	desk.pick("my_computer")
	desk.delete_picked()
	if os.box_up() == null or desk._item("my_computer").is_empty():
		return "My Computer can be taken away, or nothing says why not"
	os.back()
	desk.arrange("name")
	if desk._item("my_documents")["cell"] != Vector2i(0, 0) or desk._items.map(func(i: Dictionary) -> int: return i["cell"].x * 7 + i["cell"].y) != range(desk._items.size()):
		return "Arrange Icons leaves gaps"
	_put_names_back(os)
	desk.fill()
	return ""


func _put_names_back(os: Object) -> void:
	os.store.machine = os.store.MACHINE.duplicate(true)


# ------------------------------------------------------------------ windows

func _windows(os: Object) -> String:
	os.open_program("queue")
	os.open_program("log")
	await _frames(2)
	var queue: Control = os.open["queue"]
	var log_window: Control = os.open["log"]
	if os.front() != log_window or queue.position == log_window.position:
		return "the second window is not in front, or lies right on the first"
	var bad := _fits(os)
	if bad != "":
		return bad
	var from := log_window.get_rect()
	_drag(os, from.position + Vector2(160, 14), Vector2(24, 40))
	if log_window.position != from.position + Vector2(24, 40) or log_window.size != from.size:
		return "dragged from %s it is at %s" % [from, log_window.get_rect()]
	from = log_window.get_rect()
	_drag(os, from.end - Vector2(2, 2), Vector2(-40, -20))
	if log_window.get_rect() != Rect2(from.position, from.size - Vector2(40, 20)):
		return "sized from %s it is %s" % [from, log_window.get_rect()]
	_drag(os, log_window.position + Vector2(160, 14), Vector2(3000, 3000))
	if not os.work_area().encloses(log_window.get_rect()):
		return "a window leaves the desktop: %s" % log_window.get_rect()
	_click(os, queue.position + Vector2(160, 14))
	if os.program != "queue":
		return "a press on a window does not bring it to the front"
	var task := os.root.find_child("Task_queue", true, false) as Button
	_click(os, _middle(task))
	if queue.visible or os.program != "log":
		return "its button does not put the window away"
	_click(os, _middle(task))
	if not queue.visible or os.program != "queue":
		return "its button does not bring the window back"
	var small := queue.get_rect()
	os.toggle_big("queue")
	await _frames(2)
	if queue.get_rect() != os.work_area() or _fits(os) != "":
		return "made big it is at %s: %s" % [queue.get_rect(), _fits(os)]
	os.toggle_big("queue")
	if queue.get_rect() != small:
		return "made small again it is at %s" % queue.get_rect()
	_press(os, KEY_TAB, true)
	await _frames(2)
	if not os.switcher.visible or _fits(os) != "":
		return "Ctrl+Tab shows it: %s %s" % [os.switcher.visible, _fits(os)]
	_press(os, KEY_CTRL, false, false, "", false)
	if os.program != "log":
		return "Ctrl+Tab goes to %s" % os.program
	os.show_desktop()
	if os.program != "":
		return "Show Desktop leaves %s" % os.program
	os.show_desktop()
	if os.program != "log" or not queue.visible:
		return "Show Desktop does not bring them back"
	os.arrange("cascade")
	os.arrange("tile_v")
	os.system_menu("queue")
	os.hands.take("queue", false)
	var was := queue.position
	_press(os, KEY_RIGHT)
	os.back()
	if queue.position != was:
		return "Esc does not undo moving by the keys"
	os.close_window("queue")
	os.close_window("log")
	if not os.model.opened.is_empty() or os.root.find_child("Task_log", true, false) != null:
		return "closed windows are still on the taskbar"
	os.made["two.gd"] = Small
	os.registry.get(&"_added")["two"] = {"title": "Two", "icon": "doc_text", "script": "two.gd", "system": true, "instances": 12, "words": "two"}
	var ids: Array = []
	for i: int in 12:
		ids.append(os.open_program("two"))
	await _frames(2)
	bad = _fits(os)
	var group := os.root.find_child("TaskGroup", true, false) as Button
	if bad == "" and (ids.has("") or group == null or group.text != "5 windows"):
		bad = "twelve windows: %s, together: %s" % [ids, group.text if group != null else "none"]
	if bad == "" and (os.open_program("queue") != "" or os.box_up() == null):
		bad = "a thirteenth window opens, or nothing says why not"
	os.registry.get(&"_added").erase("two")
	os.made.erase("two.gd")
	return bad


# ------------------------------------------------------------------ menus

func _menus(os: Object) -> String:
	_click(os, _middle(os.bar.start))
	await _frames(2)
	if os.menu.named() != "Startup":
		return "STARTUP opens %s" % os.menu.named()
	var bad := _fits(os)
	if bad != "":
		return "STARTUP: " + bad
	var programs := os.root.find_child("Pick_programs", true, false) as Control
	_hover(os, _middle(programs))
	await get_tree().create_timer(0.5).timeout
	if os.menu.levels.size() != 2:
		return "Programs does not open under the pointer"
	var folder := os.root.find_child("Pick_print_room", true, false) as Control
	_click(os, _middle(folder))
	await _frames(2)
	bad = _fits(os)
	if os.menu.levels.size() != 3 or bad != "":
		return "the folder Print Room: %d levels, %s" % [os.menu.levels.size(), bad]
	_click(os, _middle(os.root.find_child("Pick_queue", true, false) as Control))
	if os.program != "queue" or os.menu.is_open():
		return "a press in the menu opens %s" % os.program
	_press(os, KEY_SPACE, true)
	await _frames(1)
	if os.menu.named() != "Startup":
		return "Ctrl+Space does not open STARTUP"
	_press(os, KEY_P, false, false, "p")
	_press(os, KEY_RIGHT)
	_press(os, KEY_LEFT)
	if os.menu.levels.size() != 1:
		return "Left does not shut the inner menu"
	os.back()
	if os.menu.is_open() or os.program != "queue":
		return "Esc does more than shut the menu"
	_click(os, _middle(os.bar.start))
	_click(os, _middle(os.bar.start))
	if os.menu.is_open():
		return "a second press on STARTUP does not shut it"
	bad = await _start_boxes(os)
	if bad != "":
		return bad
	os.right_click(os.open["queue"].position + Vector2(160, 14))
	await _frames(1)
	if not os.menu.texts().has("Maximise") or _fits(os) != "":
		return "the right button on a title shows %s" % str(os.menu.texts())
	if not os.menu.pick("minimise") or os.program != "":
		return "Minimise in its menu does nothing"
	os.right_click(_middle(os.root.find_child("Shortcut_rigs", true, false) as Control))
	if os.menu.texts().is_empty() or os.menu.texts()[0] != "Open" or not os.menu.pick("context_open") or os.program != "rigs":
		return "the right button on an icon does not open it"
	os.right_click(Vector2(790, 590))
	await _frames(1)
	bad = _fits(os)
	os.menu.shut()
	return "a menu in the corner: " + bad if bad != "" else ""


## Search, Run, the properties of the taskbar, the tray's menus and the balloons.
func _start_boxes(os: Object) -> String:
	var tree: Object = os.bar.get(&"_tree")
	tree.run(os)
	await _frames(2)
	var bad := _fits(os)
	if bad != "":
		return "Run: " + bad
	(os.box_up().find_child("RunField", true, false) as LineEdit).text = "nothing like it"
	_press(os, KEY_ENTER)
	await _frames(1)
	if os.box_up() == null or not (os.box_up().find_child("Bad", true, false) as Label).text.contains("nothing like it") or _fits(os) != "":
		return "Run does not say that it found nothing: %s" % _fits(os)
	(os.box_up().find_child("RunField", true, false) as LineEdit).text = "Output Log"
	_press(os, KEY_ENTER)
	await _frames(1)
	if os.box_up() != null or os.program != "log":
		return "Run opens %s" % os.program
	os.close_program()
	tree.run(os)
	await _frames(2)
	bad = _fits(os)
	if bad != "" or os.box_up().find_child("Before", true, false) == null:
		return "Run forgets what it opened: " + bad
	os.back()
	tree.search(os)
	await _frames(2)
	bad = _fits(os)
	if bad != "":
		return "Search: " + bad
	_press(os, KEY_H, false, false, "h")
	_press(os, KEY_I, false, false, "i")
	_press(os, KEY_S, false, false, "s")
	_press(os, KEY_ENTER)
	await _frames(1)
	if os.program != "log":
		return "Search for 'his' opens %s" % os.program
	os.close_program()
	os.bar.properties()
	await _frames(2)
	bad = _fits(os)
	if bad != "":
		return "the taskbar's properties: " + bad
	(os.box_up().find_child("Tick_hour24", true, false) as Button).pressed.emit()
	_press(os, KEY_ENTER)
	await _frames(2)
	var clock := os.bar.find_child("Clock", true, false) as Label
	if not clock.text.ends_with("M") or _fits(os) != "":
		return "the 12 hour clock says %s: %s" % [clock.text, _fits(os)]
	os.store.settings = os.store.SETTINGS.duplicate(true)
	os.bar.tray.arrange()
	var speaker := os.bar.find_child("Sign_speaker", true, false) as Button
	speaker.pressed.emit()
	await _frames(1)
	bad = _fits(os)
	if bad != "" or not os.menu.pick("mute") or not os.mute or os.bar.find_child("Sign_speaker_mute", true, false) == null:
		return "the speaker: " + bad
	os.mute = false
	os.bar.tray.fill()
	for row: Array in [["a", 6], ["b", 6], ["c", 5], ["d", 1]]:
		os.balloons.say({"title": row[0], "text": "Something happened here.", "icon": "net", "kind": row[0], "first": row[1]})
		os.balloons.tick(0.01)
	await _frames(1)
	var kinds: Array = os.balloons._shown.map(func(b: Control) -> String: return b.row["kind"])
	bad = _fits(os)
	if kinds.size() != 2 or not kinds.has("d") or bad != "":
		return "the balloons that show are %s: %s" % [str(kinds), bad]
	os.balloons.say({"title": "again", "text": "Twice.", "icon": "net", "kind": "d", "first": 1})
	if os.balloons._shown.size() != 2 or String(os.balloons.showing().row["title"]) != "again":
		return "the same news twice makes two balloons"
	os.balloons._queue = []
	for b: Control in os.balloons._shown.duplicate():
		os.balloons.shut(b)
	return ""


func _boxes(os: Object) -> String:
	os.open_program("queue")
	os.open_program("log")
	var said: Array = []
	os.message("error", "Test", "A refusal with quite a few words in it, as the server may well send one some day.",
		[["Yes", func() -> void: said.append("yes")], ["No", Callable()]])
	await _frames(2)
	var bad := _fits(os)
	if bad != "":
		return "a box: " + bad
	if os.close_window("log"):
		return "a window closes under its box"
	os.press_task("queue")
	if os.program != "queue" or os.box_up() != null:
		return "a box shuts out another window"
	os.press_task("log")
	_press(os, KEY_ENTER)
	if said != ["yes"] or os.box_up() != null:
		return "Enter does not press the first button: %s" % str(said)
	os.log_off()
	await _frames(1)
	if not os.system_box() or os.open_program("queue") != "" or _fits(os) != "":
		return "the box of Log Off does not shut the desktop out"
	_press(os, KEY_TAB)
	_press(os, KEY_TAB)
	if not os.box_up().is_ancestor_of(os.has_keys()):
		return "Tab leaves a box"
	if not os.back() or os.system_box() or not os.back() or os.program != "queue" or not os.back() or os.program != "" or os.back():
		return "Esc does not take away one thing at a time"
	os.set_lost(true)
	await _frames(2)
	bad = _fits(os)
	if not os.lost() or bad != "":
		return "no answer: " + bad
	os.set_state(_Other.sample())
	return "the line is back and the box is still there" if os.system_box() else ""


func _asks(os: Object) -> String:
	var heard: Array = []
	var ear := func(op: String, data: Dictionary) -> void: heard.append([op, data])
	os.asked.connect(ear)
	os.open_program("this")
	await _frames(1)
	var b: Button = os.button("Ask", Callable())
	os.open["this"].get(&"tools").add_child(b)
	var bad := ""
	if not os.ask_for(b, "coin", {"size": "small"}) or not b.disabled or os.ask_for(b, "coin", {}):
		bad = "the same thing can be asked twice"
	var rq := int((heard[0][1] as Dictionary).get("rq", 0)) if not heard.is_empty() else 0
	if bad == "" and (heard.size() != 1 or rq <= 0):
		bad = "it asked %s" % str(heard)
	os.result(rq + 50, true, "")
	if bad == "" and not b.disabled:
		bad = "somebody else's answer frees the button"
	os.result(rq, false, "Too far away")
	if bad == "" and (b.disabled or (os.open["this"].get(&"status") as Label).text != "Too far away"):
		bad = "the answer does not free the button, or is not shown"
	os.ask_for(b, "coin", {})
	var pending: Dictionary = os.asks.get(&"_pending")
	for row: Dictionary in pending.values():
		row["at"] = int(row["at"]) - 7000
	os.asks.tick()
	if bad == "" and not bool(os.model.win("this").hung):
		bad = "a window that waits for long does not say so"
	for row: Dictionary in pending.values():
		row["at"] = int(row["at"]) - 7000
	os.asks.tick()
	if bad == "" and (b.disabled or bool(os.model.win("this").hung)):
		bad = "it never gives up"
	os.asked.disconnect(ear)
	return bad


# ------------------------------------------------------------------ programs

func _programs(os: Object) -> String:
	var map := await _map(os)
	if map != "":
		return "the Network map: " + map
	for device: String in os.DEVICES:
		for large: bool in [false, true]:
			var state: Dictionary = _Other.sample()
			state["net"] = {"online": true, "text": ""}
			state["net_up"] = true
			state["home"] = "A home with a name that is far too long for any box, bar or menu it could stand in"
			os.start(device, state)
			os.set_look(String(os.registry.SCHEMES.keys()[posmod(hash(device), os.registry.SCHEMES.size())]) if large else
				String(os.DEVICES[device]["scheme"]), large)
			for id: String in os.all_programs():
				if os.open_program(id) != id:
					return "%s: %s does not open" % [device, id]
				await _frames(2)
				var bad := _fits(os)
				if bad != "":
					return "%s, %s%s: %s" % [device, id, ", large" if large else "", bad]
				os.toggle_big(id)
				await _frames(2)
				bad = _fits(os)
				if bad != "":
					return "%s, %s made big: %s" % [device, id, bad]
				os.close_program()
	os.large = false
	return ""


const NET := {"pid": "p", "open": false, "nid": "", "here": "pc1", "mine": true, "cables": 2,
	"line": {"on": true, "used": true, "price": 150},
	"nodes": [{"nid": "h1", "kind": "hub", "name": "A hub with a rather long name", "used": 2, "ports": 5, "state": "online", "linked": false, "reach": true, "wire": false, "wifi": true},
		{"nid": "s1", "kind": "switch", "name": "Switch", "used": 3, "ports": 8, "state": "online", "linked": false, "reach": true, "wire": false},
		{"nid": "r1", "kind": "rack", "name": "Rack 1", "used": 1, "ports": 1, "state": "online", "linked": true, "reach": true, "wire": false},
		{"nid": "r2", "kind": "rack", "name": "Rack 2", "used": 1, "ports": 1, "state": "dark", "linked": false, "reach": false, "wire": false},
		{"nid": "r3", "kind": "rack", "name": "Rack 3", "used": 0, "ports": 1, "state": "off", "linked": false, "reach": false, "wire": true},
		{"nid": "pc1", "kind": "pc", "name": "Computer", "used": 0, "ports": 1, "state": "online", "linked": false, "reach": true, "wire": false}],
	"edges": [["line:p", 0, "h1", 0, "wire", []], ["h1", 1, "s1", 0, "wire", []], ["s1", 1, "r1", 0, "wire", []], ["s1", 2, "r2", 0, "wire", []]]}


func _map(os: Object) -> String:
	var state: Dictionary = _Other.sample()
	state["net"] = {"online": true, "text": ""}
	os.set_state(state)
	if os.open_program("netmap") == "":
		return "it does not open"
	var page: Control = os.model.win("netmap").page
	page.net_seen(NET)
	await _frames(2)
	var bad := _fits(os)
	var at := {}
	for nid: String in ["line", "h1", "s1", "r1", "r3"]:
		at[nid] = page._box_of(nid).position.y if page._box_of(nid) != null else -1.0
	if bad != "" or not (at["line"] < at["h1"] and at["h1"] < at["s1"] and at["s1"] < at["r1"] and at["r1"] < at["r3"]):
		return "its rows are %s: %s" % [str(at), bad]
	if page.status_text() != "6 devices, 4 cables, broadband":
		return "its status says %s" % page.status_text()
	var switch: Control = page._box_of("s1")
	var was := switch.position
	_drag(os, _middle(switch), Vector2(40, 12))
	page.net_seen(NET)
	await _frames(1)
	if page._box_of("s1").position != was + Vector2(40, 12) or page._picked != "s1":
		return "a dragged box lies at %s, picked is %s" % [page._box_of("s1").position, page._picked]
	page._tidy()
	if page._box_of("s1").position != was:
		return "Line Up does not bring it back"
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data.get("nid"), data.get("name")])
	os.asked.connect(ear)
	page._rename()
	await _frames(2)
	bad = _fits(os)
	if os.box_up() == null or bad != "":
		return "its Rename: " + bad
	(os.box_up().find_child("NameField", true, false) as LineEdit).text = "Cellar"
	_press(os, KEY_ENTER)
	os.asked.disconnect(ear)
	if asks != [["net_name", "s1", "Cellar"]]:
		return "its Rename asks %s" % str(asks)
	os.asks.forget()
	page._pick("line")
	if page._may_rename():
		return "the Line socket can be renamed"
	_put_names_back(os)
	bad = await _map_steps(os, page)
	if bad == "":
		bad = await _map_settings(os, page)
	os.close_program()
	if bad == "":
		bad = await _upgrade(os, state)
	return bad if bad != "" else await _prompt(os, state)


const UP := {"managed": false, "shop": false, "gains": [["Switches", 3, 6], ["Devices", 40, 80], ["Cables", 60, 120]],
	"steps": [{"id": "box", "ok": true, "text": "A Managed Home Hub is on the internet slot", "fix": ""}, {"id": "switch", "ok": false, "text": "A Managed Switch hangs on it",
		"fix": "Buy one at the hardware store, give it power and run a cable to the Home Hub."}]}


## The Network Upgrade Wizard: it opens after the first broadband, says what this home needs, and goes on only when a step holds.
func _upgrade(os: Object, state: Dictionary) -> String:
	os.set_state(state)
	if os.can_open("network_upgrade"):
		return "the Upgrade Wizard is there without its switch"
	os.set_state(state.merged({"net_up": true}))
	os.net_view = NET.merged({"up": UP}, true)
	os.open_program("netmap")
	os.model.win("netmap").page.answered(true, "net_broadband")
	await _frames(3)
	var bad := _fits(os)
	if not os.model.opened.has("network_upgrade") or bad != "":
		return "the Upgrade Wizard does not open after broadband: %s" % bad
	var page: Control = os.model.win("network_upgrade").page
	var next := func() -> Button: return page._w.next_button()
	if page.find_child("Need_box", true, false) == null or page.find_child("Need_switch", true, false) == null or next.call().text != "Upgrade" or next.call().disabled:
		return "the Upgrade Wizard does not say what this home needs"
	next.call().pressed.emit()
	await _frames(3)
	bad = _fits(os)
	if bad != "" or page._at != 1 or not next.call().disabled or page.find_child("Again", true, false) == null or page.find_child("Map", true, false) == null:
		return "a step that is missing: %s, on %d" % [bad, page._at]
	var done: Dictionary = UP.duplicate(true)
	done["steps"][1]["ok"] = true
	done["managed"] = true
	page.net_seen(NET.merged({"up": done}, true))
	await _frames(2)
	if next.call().disabled:
		return "a step that holds does not go on"
	next.call().pressed.emit()
	await _frames(2)
	bad = _fits(os)
	if bad != "" or next.call().text != "Finish":
		return "the end of the Upgrade Wizard: %s, %s" % [bad, next.call().text]
	os.close_window("network_upgrade", true)
	os.close_window("netmap", true)
	os.net_view = {}
	os.asks.forget()
	return ""


const STEPS := [{"id": "pc_power", "ok": true, "text": "This computer has power", "fix": ""}, {"id": "slot", "ok": false, "text": "The internet slot is cabled to the Home Hub",
	"fix": "Plug a Network Cable from the slot by the fuse box into its line port."}, {"id": "broadband", "ok": false, "text": "Broadband is active", "fix": "Activate it here once the rest is done."}]


## The check list: what is missing, and broadband only once the rest is done.
func _map_steps(os: Object, page: Control) -> String:
	var off := {"on": false, "used": false, "price": 150}
	page.net_seen(NET.merged({"line": off, "steps": STEPS, "ready": false}, true))
	page._show_check()
	await _frames(3)
	var pay := page.find_child("Activate", true, false) as Button
	if page.find_child("Step_slot", true, false) == null or not pay.visible or not pay.disabled or _fits(os) != "":
		return "the check list with a missing cable: pay %s %s. %s" % [pay.visible, pay.disabled, _fits(os)]
	var done: Array = STEPS.duplicate(true)
	done[1]["ok"] = true
	page.net_seen(NET.merged({"line": off, "steps": done, "ready": true}, true))
	var asks: Array = []
	var ear := func(op: String, _data: Dictionary) -> void: asks.append(op)
	os.asked.connect(ear)
	pay.pressed.emit()
	await _frames(2)
	if pay.disabled or os.box_up() == null or asks != []:
		os.asked.disconnect(ear)
		return "broadband is not asked about: %s %s" % [pay.disabled, asks]
	_press(os, KEY_ENTER)
	os.asked.disconnect(ear)
	if not asks.has("net_broadband"):
		return "broadband asks %s" % [asks]
	os.asks.forget()
	page._pick("h1")
	return "" if page._about.visible and not pay.visible else "a pressed box does not tell what it is"


## The Settings box: the ports of a Managed Switch, a fixed address, and what it will not send.
func _map_settings(os: Object, page: Control) -> String:
	var view: Dictionary = NET.duplicate(true)
	view["set"] = true
	var ports: Array = []
	for i: int in 8:
		ports.append(["auto", 0])
	ports[2] = ["trunk", [10, 50]]
	for row: Dictionary in view["nodes"]:
		if row["nid"] == "s1":
			row.merge({"managed": true, "set_ports": ports, "vlan": 10}, true)
		elif row["kind"] == "pc":
			row.merge({"net": {}, "vlan": 10, "ip": "192.168.10.13", "also": [[20, "192.168.20.13"]]}, true)
	page.net_seen(view)
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	page._pick("s1")
	page._settings()
	await _frames(3)
	var bad := _fits(os)
	var set_box: RefCounted = page._setting
	if set_box == null or os.box_up() == null or bad != "":
		os.asked.disconnect(ear)
		return "the Settings of a switch: " + bad
	set_box._ports[1][0] = "access"
	(set_box._ports[1][1] as LineEdit).text = "300"
	set_box._send()
	if not asks.is_empty() or set_box._bad.text == "":
		os.asked.disconnect(ear)
		return "VLAN 300 is sent: %s" % [asks]
	(set_box._ports[1][1] as LineEdit).text = "50"
	set_box._send()
	var sent: Array = asks.duplicate()
	asks.clear()
	os.asks.forget()
	page.answered(true, "net_set")
	await _frames(1)
	if sent.size() != 1 or sent[0][0] != "net_set" or sent[0][1].get("ports", []).slice(0, 4) != [["auto", 0], ["access", 50], ["trunk", [10, 50]], ["auto", 0]] or os.box_up() != null:
		os.asked.disconnect(ear)
		return "the ports are sent as %s, the box is still up: %s" % [sent, os.box_up() != null]
	var pc := ""
	for row: Dictionary in view["nodes"]:
		if row["kind"] == "pc":
			pc = row["nid"]
	page._pick(pc)
	page._settings()
	await _frames(3)
	bad = _fits(os)
	if bad == "" and not page._where.text.contains("192.168.20.13"):
		bad = "a computer on a trunk shows %s" % page._where.text
	set_box = page._setting
	if bad == "" and (set_box == null or os.box_up() == null or (set_box._fields["ip"] as LineEdit).editable):
		bad = "an automatic address can be typed over"
	if bad == "":
		set_box._fixed = true
		(set_box._fields["ip"] as LineEdit).text = "192.168.10.400"
		set_box._send()
		if not asks.is_empty():
			bad = "192.168.10.400 is sent"
		(set_box._fields["ip"] as LineEdit).text = "192.168.10.40"
		set_box._send()
		if asks.size() != 1 or asks[0][1].get("ip") != "192.168.10.40" or asks[0][1].get("gate") != "192.168.10.1" or asks[0][1].get("fixed") != true:
			bad = "the address is sent as %s" % [asks]
	os.asks.forget()
	page.answered(true, "net_set")
	await _frames(1)
	if bad == "":
		bad = await _map_box(os, page, view, asks)
	os.asked.disconnect(ear)
	os.asks.forget()
	return bad


## The Settings of a Managed Home Hub: the VLANs it serves.
func _map_box(os: Object, page: Control, view: Dictionary, asks: Array) -> String:
	asks.clear()
	for row: Dictionary in view["nodes"]:
		if row["nid"] == "h1":
			row.merge({"managed": true, "dhcp": true, "lans": [10]}, true)
	page.net_seen(view)
	page._pick("h1")
	page._settings()
	await _frames(3)
	var bad := _fits(os)
	var set_box: RefCounted = page._setting
	if bad != "" or set_box == null or set_box._lans == null or os.box_up() == null or not page._about.text.contains("Serves VLAN 10"):
		return "the Settings of a Managed Home Hub: %s, %s" % [bad, page._about.text]
	set_box._lans.text = "10, x"
	set_box._send()
	if not asks.is_empty():
		return "VLAN x is sent: %s" % [asks]
	set_box._lans.text = "10, 20"
	set_box._send()
	if asks.size() != 1 or asks[0][1].get("lans") != [10, 20] or asks[0][1].get("dhcp") != true:
		bad = "what it serves is sent as %s" % [asks]
	page.answered(true, "net_set")
	await _frames(1)
	return bad


## HOODCMD: ipconfig, ping and a word it does not know.
func _prompt(os: Object, state: Dictionary) -> String:
	os.set_state(state)
	if os.open_program("hoodcmd") == "":
		return "HOODCMD does not open"
	var page: Control = os.model.win("hoodcmd").page
	await _frames(2)
	page._enter("format c:")
	if not page._out.text.contains("not a word") or _fits(os) != "":
		return "HOODCMD: %s. %s" % [page._out.text, _fits(os)]
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data.get("to", "")])
	os.asked.connect(ear)
	page._enter("ipconfig /all")
	var ip := {"kind": "net_ip", "host": "computer", "cable": true, "lease": true, "ip": "192.168.10.13", "mask": "255.255.255.0", "gate": "192.168.10.1", "dns": "192.168.10.1",
		"card": "00-89-11-22-33-44", "online": true, "outside": "10.20.30.40", "box": "Home Hub"}
	page.data_seen(ip)
	os.asks.forget()
	for word: String in ["HOOD 2000 IP Configuration", "192.168.10.13", "00-89-11-22-33-44", "10.20.30.40"]:
		if not page._out.text.contains(word):
			os.asked.disconnect(ear)
			return "ipconfig /all does not say %s" % word
	page._enter("cls")
	page._enter("ipconfig")
	page.data_seen(ip.merged({"cable": false}, true))
	os.asks.forget()
	if not page._out.text.contains("Cable unplugged") or page._out.text.contains("192.168"):
		os.asked.disconnect(ear)
		return "ipconfig with no cable: %s" % page._out.text
	for row: Array in [[{"found": true, "ok": true, "why": ""}, "Lost = 0"], [{"found": true, "ok": false, "why": "Request timed out."}, "Lost = 4"], [{"found": false}, "could not find host"]]:
		page._enter("cls")
		page._enter("ping herald.bkh")
		page.data_seen({"kind": "net_ping", "to": "herald.bkh", "ip": "10.251.7.9", "ms": 20}.merged(row[0]))
		os.asks.forget()
		for i: int in 12:
			page._process(1.0)
		if not page._out.text.contains(row[1]) or page.busy():
			os.asked.disconnect(ear)
			return "ping does not say %s: %s" % [row[1], page._out.text]
	var more := {"ping": {}, "tracert herald.bkh": {"kind": "net_ping", "to": "herald.bkh", "ip": "10.251.7.9", "ms": 20, "found": true, "ok": true, "hops": [["", "192.168.10.1", 1], ["", "10.0.0.1", 9], ["herald.bkh", "10.251.7.9", 20]]},
		"nslookup herald.bkh": {"kind": "net_ping", "to": "herald.bkh", "ip": "10.251.7.9", "found": true, "ok": true, "named": true, "dns": "192.168.10.1"},
		"arp -a": ip.merged({"near": [["home-hub", "192.168.10.1", "00-89-AA-BB-CC-DD", "hub"]]}), "net view": ip.merged({"near": [["desk", "192.168.10.14", "00-89-AA-BB-CC-DE", "pc"]]})}
	var says := {"ping": "needs a name", "tracert herald.bkh": "Trace complete", "nslookup herald.bkh": "Name:    herald.bkh", "arp -a": "00-89-aa-bb-cc-dd", "net view": "DESK"}
	for word: String in more:
		page._enter("cls")
		page._enter(word)
		if not more[word].is_empty():
			page.data_seen(more[word])
			os.asks.forget()
		for i: int in 8:
			page._process(1.0)
		if not page._out.text.contains(says[word]) or page.busy():
			os.asked.disconnect(ear)
			return "%s says %s" % [word, page._out.text]
	page._enter("cls")
	page._enter("ping herald.bkh")
	page.data_seen({"kind": "net_ping", "to": "herald.bkh", "found": false})
	os.asks.forget()
	os.asked.disconnect(ear)
	if asks.slice(0, 1) != [["net_ip", ""]] or asks.back() != ["net_ping", "herald.bkh"]:
		return "HOODCMD asks %s" % [asks]
	await _frames(2)
	var bad := _fits(os)
	os.close_program()
	return bad


## The smallest program there can be, as docs/computer_kit.md shows it.
class Small extends VBoxContainer:
	var os
	var changed := true
	var did: Array = []

	func setup(os_in, _id: String, args: Dictionary) -> void:
		os = os_in
		did.append(args)
		var f: Control = os.field()
		f.name = "Name"
		add_child(f)

	func fill_toolbar(_box: HBoxContainer) -> void:
		pass

	func menus() -> Array:
		return [{"title": "File", "items": func() -> Array:
			return [os.word("save", func() -> void: did.append("save")), os.word("close", func() -> void: os.close_program())]},
			{"title": "Help", "items": [os.word("about", func() -> void: did.append("about"))]}]

	func refresh(_state: Dictionary) -> void:
		pass

	func status_text() -> String:
		return "Ready"

	func can_close() -> bool:
		if changed:
			os.dialog(self, {"title": "Small", "kind": "ask", "text": "Save the changes?", "buttons": [
				["Yes", func() -> void: os.close_window("small", true)], ["No", func() -> void: os.close_window("small", true)],
				["Cancel", Callable()]]})
		return not changed


func _own(os: Object) -> String:
	os.registry.get(&"_added")["small"] = {"title": "Small", "icon": "doc_text", "system": true, "words": "small", "script": "small.gd",
		"size": Vector2(400, 300), "toolbar": "none"}
	os.made["small.gd"] = Small
	var bad := await _small(os)
	os.made.erase("small.gd")
	os.registry.get(&"_added").erase("small")
	return bad


func _small(os: Object) -> String:
	if os.open_program("small", {"a": 1}) != "small":
		return "it does not open"
	await _frames(2)
	var page: Control = os.model.win("small").page
	var bad := _fits(os)
	if bad != "" or page.did != [{"a": 1}]:
		return "%s, it got %s" % [bad, str(page.did)]
	var f := page.get_node(^"Name") as LineEdit
	if not os.typing():
		return "its field does not have the keys"
	_press(os, KEY_A, false, false, "a")
	_press(os, KEY_B, false, false, "b")
	_press(os, KEY_A, true)
	_press(os, KEY_C, true)
	_press(os, KEY_V, true)
	_press(os, KEY_V, true)
	if f.text != "abab":
		return "typed, copied and pasted the field says %s" % f.text
	_press(os, KEY_S, true)
	if page.did[-1] is Dictionary or page.did[-1] != "save":
		return "Ctrl+S does not reach its menu"
	os.open_menu_bar("small", 0)
	await _frames(1)
	if os.menu.texts() != ["Save", "Close"] or _fits(os) != "":
		return "its menu shows %s %s" % [str(os.menu.texts()), _fits(os)]
	_press(os, KEY_RIGHT)
	if not os.menu.pick("about") or page.did[-1] != "about":
		return "Right does not go to the next menu"
	os.set_title(page, "letter")
	if os.model.win("small").title != "Small: letter":
		return "its title is %s" % os.model.win("small").title
	var picked: Array = []
	var tree: Control = os.tree([], func(id: String) -> void: picked.append(id))
	page.add_child(tree)
	tree.call(&"set_rows", [{"id": "a", "text": "A", "icon": "folder", "rows": [{"id": "b", "text": "B"}]}])
	var rows := tree.get_node(^"Rows")
	os.focus(rows.get_child(0))
	_press(os, KEY_RIGHT)
	if rows.get_child_count() != 2:
		return "Right does not open a row of a tree"
	await _frames(2)   # the new row gets its place
	_press(os, KEY_DOWN)
	_press(os, KEY_ENTER)
	if picked != ["b"]:
		return "Down and Enter in a tree pick %s" % str(picked)
	os.close_program()
	await _frames(1)
	if os.box_up() == null or os.program != "small" or _fits(os) != "":
		return "it does not ask before closing"
	os.back()
	if os.program != "small" or os.box_up() != null:
		return "Cancel closes it"
	os.close_program()
	(os.box_up().find_child("Answer1", true, false) as Button).pressed.emit()
	return "" if os.program == "" else "No does not close it"


# ------------------------------------------------------------------ files

## The tree, FileFinder, the Recycle Bin, the notepad, the calculator, files on the desktop.
func _files(os: Object) -> String:
	var f: Object = os.files
	if f._path != "":
		return "the test would write real files"
	var a: String = f.make("folder", "Letters", "d")[0]
	var b: String = f.make("folder", "Old", a)[0]
	var note: String = f.make("note", "Rent", a, {"text": "x".repeat(1500)})[0]
	if f.path(note) != "D:%sLetters%sRent" % [char(92), char(92)] or f.at_path(f.path(note).to_lower()) != note or f.megabytes(a) != 2:
		return "a note lies at %s, %d MB" % [f.path(note), f.megabytes(a)]
	if f.make("note", "rent", a)[1] == "" or f.make("note", "bad/name", a)[1] == "" or f.make("note", "x", "c")[1] == "" or f.move(a, b) == "":
		return "a taken name, a bad name, C: or a folder inside itself is allowed"
	f.remove(a)
	if f.list("d") != ["desktop", "received"] or f.get_node("bin")["icon"] != "recycle_full" or f.restore(a) != "" or f.get_node(note)["in"] != a:
		return "a folder does not go to the bin and back whole"
	var odd: Dictionary = f.checked({"n1": {"name": "a", "kind": "folder", "in": "n2"}, "n2": {"name": "b", "kind": "folder", "in": "n1"}, "n3": 4, "x": {}})
	if odd.size() != 2 or not odd.values().any(func(row: Dictionary) -> bool: return row["in"] == "d"):
		return "folders inside each other in a damaged file stay that way"
	if os.open_program("filefinder", {"folder": a}) == "":
		return "FileFinder does not open"
	await _frames(2)
	var page: Control = os.model.win("filefinder").page
	for details: bool in [true, false]:
		page._set_details(details)
		await _frames(2)
		if _fits(os) != "" or page._box.get_child_count() != 2:
			return "FileFinder shows %d files: %s" % [page._box.get_child_count(), _fits(os)]
	_drag(os, _middle(page._button_of(note)), _middle(page._button_of(b)) - _middle(page._button_of(note)))
	await _frames(2)
	if f.get_node(note)["in"] != b:
		return "a note dragged on a folder does not go into it"
	page.go(b)
	await _frames(2)
	_click(os, _middle(page._button_of(note)))
	_click(os, _middle(page._button_of(note)))
	await _frames(2)
	if os.program != "word" or os.model.win("word").page.file != note or _fits(os) != "":
		return "two presses on a note open %s: %s" % [os.program, _fits(os)]
	var word: Control = os.model.win("word").page
	os.focus(word._text)
	_press(os, KEY_B, false, false, "b")
	await _frames(1)   # a text box tells of it a frame later
	if not word._changed or os.close_window("word"):
		return "a changed note closes without a word"
	await _frames(1)
	_press(os, KEY_ENTER)
	await _frames(2)
	if os.model.win("word") != null or not String(f.nodes[note]["text"]).contains("b"):
		return "Yes does not save and close it"
	os.open_program("word")
	word = os.model.win("word").page
	word._text.text = "hello there"
	word._typed()
	word._save()
	await _frames(1)
	if _fits(os) != "" or os.box_up() == null:
		return "Save As: %s" % _fits(os)
	(os.box_up().find_child("NameField", true, false) as LineEdit).text = "Hello"
	_press(os, KEY_ENTER)
	await _frames(2)
	if _named(f, "d", "hello") == "" or word._changed or os.box_up() != null:
		return "a new note is not saved under its name"
	os.close_program()
	page.go("d")
	os.close_window("filefinder", true)
	f.move(_named(f, "d", "hello"), "desktop")
	await _frames(1)
	var hello: String = _named(f, "desktop", "hello")
	if hello == "" or os.root.find_child("Shortcut_" + hello, true, false) == null or _fits(os) != "":
		return "a note on the desktop has no icon: %s" % _fits(os)
	var bin := os.root.find_child("Shortcut_recycle", true, false) as Control
	var from := _middle(os.root.find_child("Shortcut_" + hello, true, false) as Control)
	_drag(os, from, _middle(bin) - from)
	await _frames(1)
	if os.box_up() == null:
		return "a note dropped on the Recycle Bin asks nothing"
	_press(os, KEY_ENTER)
	await _frames(1)
	if f.get_node(hello)["in"] != "bin":
		return "it does not go into the bin"
	f.empty_bin()
	if not f.list("bin").is_empty():
		return "the bin does not empty"
	os.open_program("calculator")
	var sums: Control = os.model.win("calculator").page
	for row: Array in [["12+3*2=", "30"], ["1/0=", "Cannot divide by zero"], ["C0.1+0.2=", "0.3"], ["C5-8=", "-3"], ["C10/4=", "2.5"]]:
		for letter: String in row[0]:
			sums.press(letter)
		if sums._show.text != row[1]:
			return "%s gives %s" % [row[0], sums._show.text]
	f.nodes = {}
	_put_names_back(os)
	return ""


# ------------------------------------------------------------------ the small programs and the Control Panel

## The file of this name in a folder, "" for none.
func _named(f: Object, folder: String, wanted: String) -> String:
	for id: String in f.list(folder):
		if String(f.get_node(id)["name"]).to_lower() == wanted:
			return id
	return ""


func _open_fits(os: Object, id: String) -> Control:
	return os.model.win(id).page if os.open_program(id) != "" else null


func _tools(os: Object) -> String:
	for large: bool in [false, true]:
		os.set_look("blue" if large else "purple", large)
		for id: String in ["image_viewer", "document_viewer", "address_book", "calendar", "sysinfo", "taskman", "disktools", "control_panel", "add_remove"]:
			if _open_fits(os, id) == null:
				return "%s does not open" % id
			await _frames(2)
			var bad := _fits(os)
			if bad != "":
				return "%s%s: %s" % [id, ", Large Text" if large else "", bad]
			os.close_window(id, true)
	os.set_look("purple", false)
	var f: Object = os.files
	# a picture, its viewer, and as the wallpaper
	var image := Image.create(f.PICTURE_SIZE.x, f.PICTURE_SIZE.y, false, Image.FORMAT_RGB8)
	var shot: String = f.make_picture("Street", "d", image)[0]
	os.open_file(shot)
	await _frames(2)
	if os.program != "image_viewer" or os.model.win("image_viewer").page._shows.texture == null or _fits(os) != "":
		return "a picture does not open: %s" % _fits(os)
	os.set_wall(shot)
	if os.root.get_node("Wall").own == null:
		return "a picture does not become the wallpaper"
	os.set_wall("")
	os.close_program()
	f.remove(shot)
	f.empty_bin()
	if f.picture(shot) != null:
		return "a picture is still there after the bin was emptied"
	# a paper of the city: listed, asked for, shown, copied, never changed
	f.set_papers([{"id": 7, "kind": "receipt", "title": "Rent, Elm 4", "day": 3, "time": "09:00"}, {"id": 8, "kind": "nonsense", "title": "x"}, "odd"])
	if f.list("received") != ["receipts", "statements", "contracts"] or f.list("receipts") != ["r:7"] or f.remove("r:7") == "" or f.rename("r:7", "x") == "" or f.move("r:7", "d") == "" or f.make("note", "x", "received")[1] == "":
		return "the city's papers can be changed, or an odd one is listed"
	os.open_file("r:7")
	await _frames(1)
	var reader: Control = os.model.win("document_viewer").page
	reader.data_seen({"kind": "paper", "id": "7", "text": "RENT\n$450", "by": "the city's housing office"})
	reader._copy()
	if not reader._words.text.contains("$450") or _named(f, "d", "rent elm 4") == "" or _fits(os) != "":
		return "a paper does not show or copy"
	f.nodes = {}
	f.set_papers([])
	os.close_window("document_viewer", true)
	# people and days
	var book := _open_fits(os, "address_book")
	book.data_seen({"kind": "contacts", "rows": [["555-0101", "Milo"], ["555-0102", "Ada"], ["555-0101", "Milo again"], 4]})
	if book._rows.map(func(row: Dictionary) -> String: return row["name"]) != ["Ada", "Milo"] or book._rows.size() != 2:
		return "the names of the phone come in as %s" % str(book._rows)
	book._edit(0)
	await _frames(1)
	if _fits(os) != "":
		return "a card to fill in: %s" % _fits(os)
	os.back()
	os.close_program()
	var days := _open_fits(os, "calendar")
	days._own.append({"day": GameState.day, "hour": 9, "title": "Call Milo", "repeat": 7})
	days.data_seen({"kind": "dates", "rows": [{"day": GameState.day, "kind": "lease", "title": "Rent ends"}, {"day": 2, "kind": "odd"}]})
	if days.on_day(GameState.day).size() != 2 or days.on_day(GameState.day + 7).size() != 1 or days.first_of(28) != 1 or days.first_of(29) != 29:
		return "the calendar has %s today" % str(days.on_day(GameState.day))
	days._new()
	await _frames(1)
	if _fits(os) != "":
		return "a new entry: %s" % _fits(os)
	os.back()
	days._own.clear()
	os.close_program()
	# the machine's own numbers
	var before: Dictionary = os.hardware()
	var tasks := _open_fits(os, "taskman")
	if int(os.hardware()["ram_used"]) != int(before["ram_used"]) + 3:
		return "an open program takes no memory"
	for tab: String in ["processes", "performance", "apps"]:
		tasks._show_tasks(tab)
		await _frames(1)
		if _fits(os) != "":
			return "Task Manager, %s: %s" % [tab, _fits(os)]
	os.open_program("calculator")
	tasks._fill_tasks()
	tasks._table.select(os.model.opened.find("calculator"))
	tasks._end()
	if os.model.win("calculator") != null:
		return "End Task leaves the program open"
	os.close_window("taskman", true)
	for i: int in 4:
		os.open_program("word")
	for i: int in 4:
		os.open_program("filefinder")
	if int(os.hardware()["ram_used"]) > int(os.hardware()["ram"]):
		return "more memory is used than there is"
	for id: String in os.model.opened.duplicate():
		os.close_window(id, true)
	var disk := _open_fits(os, "disktools")
	for tab: String in ["cleanup", "defrag", "check", "drive"]:
		disk._show_disk(tab)
		await _frames(1)
		if _fits(os) != "":
			return "Disk Tools, %s: %s" % [tab, _fits(os)]
	disk._show_disk("defrag")
	disk._begin(1.0, "x", "done")
	disk._step(2.0)
	if disk._map.has("messy") or disk._said != "done":
		return "the disk is not in order after Defragment"
	os.close_program()
	# every box of the Control Panel
	var panel := _open_fits(os, "control_panel")
	for row: Array in panel.APPLETS.filter(panel.shows):
		if row[0] == "programs":
			continue
		panel.open(row[0])
		await _frames(2)
		if row[0] == "hardware":   # a program of its own
			if os.model.win("hardware") == null or _fits(os) != "":
				return "Control Panel, %s: %s" % [row[1], _fits(os)]
			os.close_window("hardware", true)
			await _frames(1)
			continue
		if os.box_up() == null or _fits(os) != "":
			return "Control Panel, %s: %s" % [row[1], _fits(os)]
		os.back()
		await _frames(1)
	var twice: int = os.store.settings["double"]
	panel.open("display")
	await _frames(1)
	_press(os, KEY_ENTER)
	await _frames(2)
	if os.scheme != "purple" or os.large or int(os.store.settings["double"]) != twice:
		return "OK without a change changes something"
	for id: String in os.model.opened.duplicate():
		os.close_window(id, true)
	return ""


## HOOD.Net Downloads: every state a row can have, its button, and a program that came down.
func _store(os: Object) -> String:
	var state: Dictionary = os.state.duplicate(true)
	state["store"] = {"free": 107, "rows": [{"id": "pressroom", "title": "PressRoom suite", "about": "Printers.", "size": 60, "price": 600, "state": "buy"}]}
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data.get("id")])
	os.asked.connect(ear)
	os.set_state(state)
	os.open_program("add_remove", {"tab": "net"})
	await _frames(2)
	var page: Control = os.model.win("add_remove").page
	page._table.select(0)
	var bad := ""
	for row: Array in [["buy", "Buy for $600", "hoodnet_buy"], ["get", "Download", "hoodnet_get"], ["here", "Remove", "hoodnet_remove"], ["space", "Download", ""]]:
		state = state.duplicate(true)
		state["store"]["rows"][0]["state"] = row[0]
		os.set_state(state)
		page._table.select(0)
		page._write()
		await _frames(1)
		if _fits(os) != "" or page._work.text != row[1] or page._work.disabled != (row[2] == ""):
			bad = "%s: the button says %s. %s" % [row[0], page._work.text, _fits(os)]
			break
		if row[2] == "":
			continue
		asks.clear()
		page._press()
		if os.box_up() != null:
			_press(os, KEY_ENTER)
			await _frames(1)
		if asks != [[row[2], "pressroom"]]:
			bad = "%s asks for %s" % [row[0], str(asks)]
			break
		os.asks.forget()
	state = state.duplicate(true)
	state["store"]["rows"][0]["state"] = "get"
	state["store"]["down"] = {"id": "pressroom", "left": 5.0, "long": 10.0}
	os.set_state(state)
	await _frames(2)
	if bad == "" and (page._work.text != "Stop" or not page._bar.visible or page._bar.value < 40.0 or _fits(os) != ""):
		bad = "a running download shows %s, %d %%" % [page._work.text, int(page._bar.value)]
	if bad == "":
		bad = await _store_more(os, page, asks, state)
	state = state.duplicate(true)
	state["store"].erase("down")
	state["extra"] = ["overclock", "writer", "rigwatch", "no_such_program"]
	if state.get("programs") is Array:
		state["programs"] = state["programs"] + ["overclock", "writer", "rigwatch"]
	os.set_state(state)
	if bad == "" and (not os.can_open("overclock") or os.programs_on().has("no_such_program")):
		bad = "a downloaded program does not open"
	state = state.duplicate(true)
	state.erase("extra")
	state.erase("store")
	os.set_state(state)
	os.asked.disconnect(ear)
	for id: String in os.model.opened.duplicate():
		os.close_window(id, true)
	return bad


## A slow download that waits and goes on beside other programs, and an install disk.
func _store_more(os: Object, page: Control, asks: Array, was: Dictionary) -> String:
	var state := was.duplicate(true)
	state["store"]["rows"].append({"id": "servers", "title": "Server Manager", "about": "Files, printing and backups for every computer on your network. It needs a Server Card in the computer.", "size": 40, "price": 300, "state": "buy"})
	state["store"]["down"] = {"id": "pressroom", "left": 240.0, "long": 480.0, "why": "No line"}
	os.set_state(state)
	page._table.select(0)
	page._write()
	await _frames(3)
	if page._work.text != "Stop" or not page._bar.visible or absf(page._bar.value - 50.0) > 0.5 or not page.status_text().contains("No line") or _fits(os) != "":
		return "a download without a line shows %s, %.1f %%, %s. %s" % [page._work.text, page._bar.value, page.status_text(), _fits(os)]
	page._table.select(1)
	page._write()
	await _frames(1)
	if page._work.text != "Buy for $300" or page._work.disabled or not page._bar.visible or _fits(os) != "":
		return "beside a slow download the next program says %s. %s" % [page._work.text, _fits(os)]
	state = state.duplicate(true)
	state["store"]["down"]["why"] = ""
	state["store"]["disks"] = {}
	os.set_state(state)
	await _frames(2)
	if page._end <= 0 or not page.status_text().contains("4 minutes"):
		return "a slow download says %s" % page.status_text()
	os.close_window("add_remove", true)
	os.open_program("add_remove", {"tab": "disk"})
	await _frames(5)
	var disks: Control = os.model.win("add_remove").page
	if _find(disks.get_parent(), "Tab_disk") == null and _find(os, "Tab_disk") == null:
		return "there is no tab for disks"
	if not disks._ids.is_empty() or _fits(os) != "":
		return "disks nobody has are shown. " + _fits(os)
	state = state.duplicate(true)
	state["store"]["disks"] = {"servers": 2}
	os.set_state(state)
	disks._table.select(0)
	disks._write()
	await _frames(1)
	if disks._ids != ["servers"] or disks._work.text != "Put the disk in" or disks._work.disabled or _fits(os) != "":
		return "a disk on them shows %s, %s. %s" % [disks._ids, disks._work.text, _fits(os)]
	asks.clear()
	disks._press()
	_press(os, KEY_ENTER)
	await _frames(1)
	if asks != [["disk_put", "servers"]]:
		return "a disk asks for %s" % str(asks)
	os.asks.forget()
	state = state.duplicate(true)
	state["store"]["disk"] = {"id": "servers", "left": 10.0, "long": 20.0}
	os.set_state(state)
	await _frames(2)
	asks.clear()
	if disks._work.text != "Stop" or disks._bar.value < 49.0 or _fits(os) != "":
		return "a disk that is read shows %s, %d %%" % [disks._work.text, int(disks._bar.value)]
	disks._press()
	if asks.is_empty() or asks[0][0] != "disk_stop":
		return "Stop asks for %s" % str(asks)
	os.asks.forget()
	return ""


# ------------------------------------------------------------------ users and gangs

func _access(kind: String, user := "", more := {}) -> Dictionary:
	var rights := {"lease_view": true, "storage_view": true, "prod_view": true, "prod_set": false, "shared": true, "tools": kind != "guest"}
	return {"kind": kind, "name": "WWWWWWWWWWWWWWWWWWWW", "user": user, "set": true, "guest": true, "rights": rights}.merged(more, true)


func _hear(os: Object, data: Dictionary) -> void:
	for id: String in os.model.opened:
		if os.model.win(id).page.has_method(&"data_seen"):
			os.model.win(id).page.data_seen(data)


func _find(from: Node, node_name: String) -> Control:
	return from.find_child(node_name, true, false) as Control


func _logon(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _first_time(os, asks)
		if bad == "":
			bad = await _stranger(os, asks)
		if bad != "" and large:
			bad = "large: " + bad
	os.large = false
	if bad == "":
		bad = await _users(os, asks)
	os.asked.disconnect(ear)
	return bad


func _first_time(os: Object, asks: Array) -> String:
	var state: Dictionary = _Other.sample()
	state["access"] = _access("owner", "user", {"set": false})
	asks.clear()
	os.start("hearth", state)
	await _frames(2)
	if not os.booting() or os.boot._gate == null or os.open_program("calculator") != "":
		return "a new computer lets its owner past the setup"
	var w: Control = _find(os.boot, "Wizard")
	var typed := {"name": "Den", "user": "boss", "pass": "blue42", "again": "blue43", "hint": "a colour"}
	for page: int in 4:
		await _frames(2)
		if _fits(os) != "":
			return "page %d of the setup: %s" % [page, _fits(os)]
		for id: String in typed:
			var f := _find(w, "Field_" + id) as LineEdit
			if f != null:
				f.text = typed[id]
		w.next_button().pressed.emit()
		if page == 2:
			if w._bad.text == "" or _find(w, "Field_again") == null:
				return "two passwords that are not the same are taken"
			(_find(w, "Field_again") as LineEdit).text = "blue42"
			(_find(w, "Field_pass") as LineEdit).text = "blue42"
			w.next_button().pressed.emit()
	if asks.is_empty() or asks[-1][0] != "setup" or asks[-1][1] != {"name": "Den", "user": "boss", "pass": "blue42", "hint": "a colour", "visitors": true, "guest": false}:
		return "the setup sends %s" % str(asks.map(func(a: Array) -> String: return a[0]))
	os.result(0, false, "That name is taken")
	if w._bad.text == "" or w.next_button().disabled:
		return "a refusal of the setup is not told"
	state = state.duplicate(true)
	state["access"]["set"] = true
	os.set_state(state)
	await _frames(2)
	return "" if not os.booting() and os.can_open("pc_users") else "a computer that was set up does not open its desktop"


func _stranger(os: Object, asks: Array) -> String:
	os.start("hearth", {"home": "Den", "programs": [], "news": "", "access": {"kind": "visitor", "name": "WWWWWWWWWWWWWWWWWWWW", "set": true, "guest": true}})
	await _frames(2)
	var gate: Control = os.boot._gate
	if gate == null or _fits(os) != "":
		return "a stranger gets no Log On box. " + _fits(os)
	os.boot.skip()
	if not os.booting() or os.can_open("lease"):
		return "a stranger gets past the Log On box"
	for id: String in ["Hint", "OK", "Guest", "Down"]:
		if _find(gate, id) == null:
			return "the Log On box has no %s" % id
	if not (_find(gate, "Hint") as Button).disabled or not (_find(gate, "Pass") as LineEdit).secret or (_find(gate, "User") as LineEdit).text != "":
		return "the Log On box starts wrong"
	(_find(gate, "User") as LineEdit).text = "user"
	(_find(gate, "Pass") as LineEdit).text = "guess"
	asks.clear()
	(_find(gate, "OK") as Button).pressed.emit()
	(_find(gate, "Guest") as Button).pressed.emit()
	if asks != [["logon", {"user": "user", "pass": "guess"}]] or not gate._bar.visible:
		return "one press asks %s" % str(asks.size())
	os.boot.heard({"kind": "logon", "ok": false, "text": "The user name or password is incorrect.", "wait": 0, "hint": true})
	await _frames(2)
	if (_find(gate, "Hint") as Button).disabled or gate._bar.visible or (_find(gate, "Pass") as LineEdit).text != "" or _fits(os) != "":
		return "after a wrong one the box is wrong. " + _fits(os)
	(_find(gate, "OK") as Button).pressed.emit()
	os.boot.heard({"kind": "logon", "ok": false, "text": "Too many tries. Try again in 2:40.", "wait": 160})
	if not (_find(gate, "OK") as Button).disabled:
		return "somebody who is locked out can try again"
	var at: Control = os.has_keys()
	_press(os, KEY_TAB)
	await _frames(1)
	if os.has_keys() == at:
		return "Tab does not walk through the Log On box"
	var state := {"home": "Den", "programs": ["lease", "storage"], "news": "", "hearth": {"boxes": []}, "access": _access("user", "bob")}
	os.set_state(state)
	await _frames(2)
	if os.booting() or not os.can_open("lease") or os.can_open("production") or not os.can_open("shared") or not os.can_open("filefinder") or os.can_open("add_remove") \
			or os.can_open("crew_board") or os.can_open("network_wizard"):
		return "a user has the programs %s" % str(os.all_programs())
	for id: String in ["lease", "storage", "this", "control_panel", "shared", "pc_users", "calendar"]:
		if os.open_program(id) != id:
			return "a user cannot open %s" % id
		await _frames(2)
		if _fits(os) != "":
			return "for a user, %s: %s" % [id, _fits(os)]
		os.close_program()
	asks.clear()
	os.boot.log_on.call_deferred()
	os.call(&"_leave_user")
	if not asks.any(func(a: Array) -> bool: return a[0] == "logoff"):
		return "logging off is not told to the server"
	state = state.duplicate(true)
	state["programs"] = []
	state["access"] = _access("guest", "guest")
	os.set_state(state)
	await _frames(2)
	var open: Array = os.all_programs()
	open.sort()
	return "" if open == ["calculator", "help", "pc_users", "shared", "word"] else "a Guest may open %s" % str(open)


# computer/os_gate.gd, os_boot.gd with the server's hood_rp_server/modules/machines.gd (pclogon_selftest)
## Main's real computer: a turned KASTEL Crypto Terminal whose owner is "user", a name the player never chose nor knows. Every
## box here is pressed as a player presses it; each ask goes to the server's walk, and each answer and state comes back from it.
func _ownername(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad: String = await _walk_owner(os, asks)
	os.asked.disconnect(ear)
	await _walk_to("end", {})
	return bad


func _walk_owner(os: Object, asks: Array) -> String:
	var got: Dictionary = await _walk_to("seat", {})
	if got.is_empty():
		return "the server does not answer pclogon_selftest"
	if not bool(got.get("on", false)):
		return "skip: pc_logon is off on the server"
	var state: Dictionary = got["state"]
	os.start("hearth", state)
	await _frames(2)
	var gate: Control = os.boot._gate
	if not os.booting() or gate == null or gate._wizard == null or _find(gate, "Pass") != null or os.open_program("calculator") != "":
		return "the owner of a computer with a name they never chose gets no setup: %s" % str(state.get("access"))
	var w: Control = gate._wizard
	for page: int in 3:
		await _frames(2)
		if _fits(os) != "":
			return "page %d of choosing a name: %s" % [page, _fits(os)]
		if _find(w, "Field_user") != null and (_find(w, "Field_user") as LineEdit).text != "":
			return "the user name box starts with %s" % (_find(w, "Field_user") as LineEdit).text
		for row: Array in [["name", "Den"], ["user", "Rek"], ["pass", "blue42"], ["again", "blue42"], ["hint", "a colour"]]:
			var f := _find(w, "Field_" + String(row[0])) as LineEdit
			if f != null:
				f.text = row[1]
		asks.clear()
		w.next_button().pressed.emit()
	if asks.size() != 1 or asks[0][0] != "setup" or asks[0][1]["user"] != "Rek":
		return "choosing a name sends %s" % str(asks.map(func(a: Array) -> String: return a[0]))
	got = await _walk_to("ask", {"op": "setup", "data": asks[0][1]})
	if got.get("who") != "owner" or got.get("user") != "Rek" or not bool((got.get("out", {}) as Dictionary).get("ok", false)):
		return "the server takes the setup as %s" % str(got.get("out"))
	os.set_state(_Other.sample().merged({"access": got["state"]["access"]}, true))
	await _frames(2)
	if os.booting() or os.open_program("calculator") == "":
		return "after choosing a name the desktop does not open"
	os.close_program()
	asks.clear()
	os.call(&"_leave_user")
	if asks.size() != 1 or asks[0][0] != "logoff":
		return "Log Off asks %s" % str(asks)
	got = await _walk_to("ask", {"op": "logoff", "data": {}})
	os.set_state(got["state"])
	await _frames(2)
	gate = os.boot._gate
	if not os.at_log_on() or gate == null or _find(gate, "Pass") == null or gate._wizard != null:
		return "after Log Off there is no Log On box: %s" % str(got["state"].get("access"))
	var bad: String = await _type_logon(os, gate, asks, "rek", "blue42")
	if bad != "":
		return "with the name they chose: " + bad
	asks.clear()
	os.call(&"_leave_user")
	got = await _walk_to("ask", {"op": "logoff", "data": {}})
	os.set_state(got["state"])
	await _frames(2)
	gate = os.boot._gate
	if gate == null or _find(gate, "Forgot") == null:
		return "the owner's Log On box has no Forgot Password"
	asks.clear()
	(_find(gate, "Forgot") as Button).pressed.emit()
	await _frames(2)
	gate._wizard.next_button().pressed.emit()
	if asks.size() != 1 or asks[0][0] != "recover":
		return "Forgot Password asks %s" % str(asks)
	got = await _walk_to("ask", {"op": "recover", "data": {}})
	var heard: Array = got.get("heard", [])
	if heard.size() != 2 or heard[0].get("recover") != "run" or heard[1].get("recover") != "done" or heard[1].get("user") != "Rek":
		return "the recovery is told %s" % str(heard)
	for one: Dictionary in heard:
		os.boot.heard(one)
		await _frames(2)
	var name_box := _find(gate, "Field_user") as LineEdit
	if name_box == null or name_box.text != "Rek" or _fits(os) != "":
		return "after the recovery the user name is not there to keep: %s" % _fits(os)
	name_box.text = "Rekk"
	(_find(gate, "Field_pass") as LineEdit).text = "green42"
	(_find(gate, "Field_again") as LineEdit).text = "green42"
	asks.clear()
	gate._wizard.next_button().pressed.emit()
	if asks.size() != 1 or asks[0][0] != "recover_set" or asks[0][1].get("user") != "Rekk":
		return "the end of the recovery sends %s" % str(asks)
	got = await _walk_to("ask", {"op": "recover_set", "data": asks[0][1]})
	heard = got.get("heard", [])
	if heard.size() != 1 or heard[0].get("recover") != "set" or heard[0].get("user") != "Rekk":
		return "a finished recovery is told %s %s" % [str(heard), str(got.get("out"))]
	os.boot.heard(heard[0])
	await _frames(2)
	if _find(gate, "User") == null or (_find(gate, "User") as LineEdit).text != "Rekk":
		return "after the recovery the Log On box does not hold the name"
	return await _type_logon(os, gate, asks, "", "green42")


## The Log On box as a player fills it (name "" when it is written in already), OK, the server's answer, the desktop.
func _type_logon(os: Object, gate: Control, asks: Array, name_of: String, word: String) -> String:
	if name_of != "":
		(_find(gate, "User") as LineEdit).text = name_of
	(_find(gate, "Pass") as LineEdit).text = word
	asks.clear()
	(_find(gate, "OK") as Button).pressed.emit()
	if asks.size() != 1 or asks[0][0] != "logon":
		return "OK asks %s" % str(asks)
	var got: Dictionary = await _walk_to("ask", {"op": "logon", "data": asks[0][1]})
	for one: Dictionary in got.get("heard", []):
		os.boot.heard(one)
	if got.get("who") != "owner":
		return "the server says %s" % str(got.get("heard"))
	os.set_state(_Other.sample().merged({"access": got["state"]["access"]}, true))
	await _frames(2)
	return "" if not os.booting() and os.open_program("calculator") != "" else "the right name and password do not open the desktop"


## One step of the server's walk; {} when it does not answer.
func _walk_to(step: String, more: Dictionary) -> Dictionary:
	var since := _walk_heard.size()
	net.request("pclogon_selftest", more.merged({"step": step}, true))
	var until := Time.get_ticks_msec() + 6000
	while _walk_heard.size() == since and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	return _walk_heard[since] if _walk_heard.size() > since else {}


# computer/os_gate.gd, os_boot.gd, os_front.gd
func _owner(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _at_home(os, asks)
		if bad != "" and large:
			bad = "large: " + bad
	os.large = false
	if bad == "":
		bad = _restart(os, asks)
	os.instant = true
	os.asked.disconnect(ear)
	return bad


func _shut_out(more := {}) -> Dictionary:
	return {"home": "Den", "programs": [], "news": "", "access": {"kind": "visitor", "name": "WWWWWWWWWWWWWWWWWWWW", "set": true, "guest": true, "home": true, "recover": true}.merged(more, true)}


func _at_home(os: Object, asks: Array) -> String:
	os.start("hearth", _shut_out({"home": false, "recover": false}))
	if _find(os.boot, "Forgot") != null:
		return "a stranger may recover a password"
	os.stop()
	os.start("hearth", _shut_out())
	await _frames(2)
	var gate: Control = os.boot._gate
	if gate == null or _fits(os) != "" or _find(gate, "Forgot") == null or not (_find(gate, "Note") as Label).text.contains("made up"):
		return "the owner's Log On box is wrong. " + _fits(os)
	os.boot.skip()
	if not os.booting() or os.open_program("calculator") != "":
		return "the owner gets past the Log On box"
	asks.clear()
	(_find(gate, "Forgot") as Button).pressed.emit()
	await _frames(2)
	if _fits(os) != "" or not asks.is_empty():
		return "Forgot Password: %s %s" % [_fits(os), asks]
	gate._wizard.next_button().pressed.emit()
	if asks != [["recover", {}]]:
		return "the recovery asks %s" % str(asks)
	os.boot.refused("Not now")
	if gate._wizard._bad.text == "" or gate._wizard.next_button().disabled:
		return "a refused recovery is not told"
	os.boot.heard({"kind": "logon", "ok": true, "text": "", "recover": "run", "long": 120.0})
	await _frames(2)
	os.boot.tick(60.0)
	if gate._work == null or not gate._work.is_visible_in_tree() or gate._work.value < 60.0 or not gate._wizard.next_button().disabled or _fits(os) != "":
		return "the recovery does not show. " + _fits(os)
	asks.clear()
	(_find(gate, "Back") as Button).pressed.emit()
	await _frames(2)
	if asks != [["recover_stop", {}]] or _find(gate, "Pass") == null:
		return "Back does not stop the recovery"
	os.boot.heard({"kind": "logon", "ok": true, "text": "", "recover": "done", "user": "boss"})
	await _frames(2)
	if _fits(os) != "" or _find(gate, "Field_pass") == null:
		return "a new password: " + _fits(os)
	asks.clear()
	for row: Array in [["green42", "green43", false], ["boss", "boss", false], ["green42", "green42", true]]:
		(_find(gate, "Field_pass") as LineEdit).text = row[0]
		(_find(gate, "Field_again") as LineEdit).text = row[1]
		gate._wizard.next_button().pressed.emit()
		if asks.is_empty() == row[2]:
			return "the new password %s and %s is %s" % [row[0], row[1], "not sent" if row[2] else "sent"]
	if asks != [["recover_set", {"user": "boss", "pass": "green42", "hint": ""}]]:
		return "the new password is sent as %s" % str(asks.map(func(a: Array) -> String: return a[0]))
	os.boot.heard({"kind": "logon", "ok": true, "text": "The password is changed. Log on with it.", "recover": "set"})
	await _frames(2)
	if _find(gate, "Pass") == null or not (_find(gate, "Text") as Label).text.contains("changed") or _fits(os) != "" or not os.booting():
		return "after the recovery there is no Log On box. " + _fits(os)
	asks.clear()
	(_find(gate, "User") as LineEdit).text = "boss"
	(_find(gate, "Pass") as LineEdit).text = "green42"
	(_find(gate, "OK") as Button).pressed.emit()
	if asks != [["logon", {"user": "boss", "pass": "green42"}]]:
		return "the owner's log on asks %s" % str(asks.size())
	var state: Dictionary = _Other.sample()
	state["access"] = _access("owner", "boss", {"home": true, "recover": true})
	os.set_state(state)
	await _frames(2)
	if os.booting() or os.open_program("calculator") == "":
		return "the right password does not open the desktop"
	asks.clear()
	os.call(&"_leave_user")
	if not asks.any(func(a: Array) -> bool: return a[0] == "logoff"):
		return "the owner's Log Off is not told to the server"
	os.set_state(_shut_out())
	await _frames(2)
	return "" if os.at_log_on() and os.boot._gate != null and os.model.opened.is_empty() and os.open_program("calculator") == "" else "after logging off the owner is still in"


## Restart: off at the server first, then the start screens, then the Log On box.
func _restart(os: Object, asks: Array) -> String:
	var state: Dictionary = _Other.sample()
	state["access"] = _access("owner", "boss", {"home": true})
	os.start("hearth", state)
	os.instant = false
	asks.clear()
	os.call(&"_power", "again")
	if not asks.any(func(a: Array) -> bool: return a[0] == "logoff"):
		return "Restart does not log the owner off"
	os.set_state(_shut_out())
	if os.boot.stage != "bios":
		return "Restart shows %s first" % os.boot.stage
	os.boot.tick(5.0)
	os.boot.tick(5.0)
	return "" if os.at_log_on() and os.boot._gate != null else "Restart ends at %s" % os.boot.stage


# computer/os_start.gd, os_bar.gd, os_files.gd
func _recent(os: Object) -> String:
	var state: Dictionary = _Other.sample()
	state["programs"] = ["lease", "overclock"]
	state["extra"] = ["overclock"]
	os.start("hearth", state)
	await _frames(1)
	os.recent = ["overclock", "lease"]
	os.store.put("recent", ["overclock", "lease"])
	var less := state.duplicate(true)
	less["programs"] = ["lease"]
	less["extra"] = []
	os.set_state(less)
	if os.recent != ["lease"] or os.store.machine["recent"] != ["lease"]:
		return "a removed program stays in %s" % str(os.store.machine["recent"])
	os.set_state(state)
	os.bar.open_start()
	await _frames(1)
	if not os.can_open("overclock") or os.recent != ["lease"]:
		return "a program that comes back counts as used"
	os.menu.shut()
	var tree: Object = os.bar.get(&"_tree")
	var f: Object = os.files
	var a: String = f.make("note", "One", "d", {"text": "x"})[0]
	var b: String = f.make("note", "Two", "d", {"text": "x"})[0]
	os.remember_file(a)
	os.remember_file(b)
	f.remove(a)
	if os.store.machine["files"] != [b] or tree.call(&"_documents", os).any(func(row: Dictionary) -> bool: return row.get("id") == "doc_" + a):
		return "a deleted file stays in Recent Items"
	f.restore(a)
	if os.store.machine["files"] != [b]:
		return "a file from the Recycle Bin is back in Recent Items"
	os.store.put("files", ["n9999", a, "w:m1/Rules", b])   # as an older version left it
	os.clean_recent()
	if os.store.machine["files"] != [a, b]:
		return "what was saved before keeps %s" % str(os.store.machine["files"])
	f.remove(a)
	f.remove(b)
	f.empty_bin()
	var none: bool = (os.store.machine["files"] as Array).is_empty() and tree.call(&"_documents", os).size() == 1
	f.nodes = {}
	return "" if none else "files deleted for good stay in Recent Items"


func _users(os: Object, asks: Array) -> String:
	var state: Dictionary = _Other.sample()
	state["access"] = _access("owner", "boss", {"missed": 5})
	os.start("hearth", state)
	await _frames(2)
	if os.open_program("pc_users") != "pc_users":
		return "Users does not open"
	var page: Control = os.model.win("pc_users").page
	_hear(os, {"kind": "users", "own": true, "me": "boss", "name": "Den", "others": 1, "visitors": true, "guest": {"on": false, "rights": {"shared": false}},
		"log": [{"t": "Day 412, 23:59", "k": "lock", "who": "(odd name)"}, {"t": "Day 1, 10:00", "k": "new", "who": "x"}],
		"rows": [{"name": "boss", "owner": true, "last": "Day 1, 10:00", "rights": {}}, {"name": "WWWWWWWWWWWW", "owner": false, "last": "", "rights": {"lease_view": true, "tools": true}}]})
	await _frames(2)
	if _fits(os) != "" or not page._tools["Rights"].disabled:
		return "Users: " + _fits(os)
	page._table.select(1)
	page._paint()
	if page._tools["Rights"].disabled or page._tools["Remove"].disabled:
		return "a picked user cannot be changed"
	asks.clear()
	page._add()
	await _frames(2)
	if _fits(os) != "":
		return "New User: " + _fits(os)
	var box: Control = os.box_up()
	for row: Array in [["user", "bob"], ["pass", "bob"], ["again", "bob"]]:
		(_find(box, "Field_" + row[0]) as LineEdit).text = row[1]
	(_find(box, "Answer0") as Button).pressed.emit()
	if os.box_up() == null or (_find(box, "Bad") as Label).text == "" or not asks.is_empty():
		return "a bad password is sent"
	for row: Array in [["pass", "blue42"], ["again", "blue42"]]:
		(_find(box, "Field_" + row[0]) as LineEdit).text = row[1]
	(_find(box, "Right_prod_set") as Button).pressed.emit()
	(_find(box, "Answer0") as Button).pressed.emit()
	if asks.size() != 1 or asks[0][0] != "user_add" or asks[0][1]["pass"] != "blue42" or asks[0][1]["rights"]["prod_set"] != true:
		return "New User sends %d asks" % asks.size()
	os.asks.forget()
	os.close_window("pc_users", true)
	if os.open_program("shared") != "shared":
		return "the Shared folder does not open"
	page = os.model.win("shared").page
	var list := {"kind": "shared_list", "put": true, "drop": false, "wipe": true, "most": 12, "long": 4096,
		"rows": [{"at": "m1", "name": "Codes", "by": "boss", "t": "", "size": 4, "on": "", "del": true}, {"at": "m2", "name": "WWWWWWWWWWWWWWWWWWWW", "by": "crew:WWWWWWWWWW", "t": "", "size": 4, "on": "Cellar", "del": false}]}
	_hear(os, list)
	page._table.select(0)
	page._open(0)
	_hear(os, {"kind": "shared_get", "at": "m1", "name": "Codes", "text": "1234", "by": "boss"})
	await _frames(2)
	if page._text.text != "1234" or page._changed or page._tools["Delete"].disabled or _fits(os) != "":
		return "a shared file does not open. " + _fits(os)
	page._text.grab_focus()
	page._text.insert_text_at_caret("5")
	await _frames(2)
	asks.clear()
	page._save()
	if asks.size() != 1 or asks[0][0] != "shared_put" or asks[0][1]["text"] != "51234" or asks[0][1]["name"] != "Codes" or asks[0][1]["at"] != "m1":
		return "a shared file is saved as %s" % str(asks)
	os.result(int(asks[0][1]["rq"]), true, "Saved")
	if page._changed:
		return "a saved file counts as changed"
	list = list.merged({"drop": true, "rows": []}, true)
	_hear(os, list)
	await _frames(2)
	if page._table.visible or _fits(os) != "":
		return "the Drop Box shows a list"
	os.close_window("shared", true)
	return ""


func _crew(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _crew_at(os, asks)
	os.large = false
	os.asked.disconnect(ear)
	return bad


func _crew_at(os: Object, asks: Array) -> String:
	var state: Dictionary = _Other.sample()
	state["access"] = _access("owner", "boss")
	os.start("hearth", state)
	await _frames(1)
	if os.can_open("network_wizard") or os.can_open("crew_board"):
		return "the gang's programs show without a gang"
	state = state.duplicate(true)
	state["links"] = true
	state["crew"] = {"name": "WWWWWWWWWWWWWWWW", "may": true}
	os.set_state(state)
	if os.open_program("network_wizard") != "network_wizard":
		return "the wizard does not open"
	var page: Control = os.model.win("network_wizard").page
	var w: Control = page._w
	var gang := {"name": "WWWWWWWWWWWWWWWW", "on": false, "why": "", "shares": {}}
	_hear(os, {"kind": "links", "name": "Den", "gang": gang, "pals": [{"at": "m2", "name": "WWWWWWWWWWWWWWWWWWWW", "on": false}]})
	w.next_button().pressed.emit()
	await _frames(2)
	if _fits(os) != "" or not w.next_button().disabled:
		return "what to connect: " + _fits(os)
	(_find(w, "Pick_gang") as Button).pressed.emit()
	w.next_button().pressed.emit()
	page._process(2.0)
	for step: String in ["name", "who", "check"]:
		await _frames(2)
		if page._step != step or _fits(os) != "":
			return "the wizard is at %s, not %s. %s" % [page._step, step, _fits(os)]
		if step == "who":
			(_find(w, "Tick_output") as Button).pressed.emit()
		w.next_button().pressed.emit()
	asks.clear()
	page._process(4.0)
	if asks.size() != 1 or asks[0][0] != "link_make" or asks[0][1]["name"] != "Den" or asks[0][1]["shares"] != {"output": true}:
		return "the wizard sends %s" % str(asks)
	os.result(int(asks[0][1]["rq"]), true, "It is joined")
	await _frames(2)
	if page._step != "done" or _fits(os) != "":
		return "the wizard ends at %s. %s" % [page._step, _fits(os)]
	gang["on"] = true
	gang["shares"] = {"output": true}
	_hear(os, {"kind": "links", "name": "Den", "gang": gang, "pals": []})
	page._pick()
	(_find(w, "Pick_gang") as Button).pressed.emit()
	page._found()
	await _frames(2)
	if page._step != "joined" or _find(w, "End") == null or _fits(os) != "":
		return "a link that is there shows %s. %s" % [page._step, _fits(os)]
	os.close_window("network_wizard", true)
	for row: Array in [["crew_board", {"may": true, "most": 160, "rows": [{"id": 1, "by": "WWWWWWWWWWWWWWWWWWWW", "t": "Day 412, 23:59", "text": "W".repeat(160), "del": true}]}],
			["crew_shelf", {}], ["crew_output", {"rows": [{"name": "Den", "machines": 4, "running": 3, "per_hour": 123456.0, "tray": 900.5}]}],
			["crew_roster", {"name": "WWWWWWWWWWWWWWWW", "may": true, "members": [{"name": "WWWWWWWWWWWWWWWWWWWW", "rank": "WWWWWWWWWWWWWWWW", "on": true}],
				"terminals": [{"at": "m1", "name": "Den", "by": "Boss", "mine": false}]}]]:
		if os.open_program(row[0]) != row[0]:
			return "%s does not open" % row[0]
		page = os.model.win(row[0]).page
		_hear(os, {"kind": row[0]}.merged(row[1]) if row[0] != "crew_shelf" else {"kind": "crew_list", "put": true, "most": 24, "long": 4096, "rows": [{"at": "", "name": "Rules", "by": "Boss", "del": true}]})
		await _frames(2)
		if _fits(os) != "":
			return "%s: %s" % [row[0], _fits(os)]
		if row[0] == "crew_board":
			page._table.select(0)
			page._paint()
			await _frames(2)
			if page._tools["TakeDown"].disabled or _fits(os) != "":
				return "a long note: " + _fits(os)
		elif row[0] == "crew_roster":
			page._tab = "pcs"
			page._more.select(0)
			page._paint()
			await _frames(2)
			if page._tools["EndLink"].disabled or _fits(os) != "":
				return "Terminals: " + _fits(os)
		os.close_window(row[0], true)
	os.open_program("crew_board")
	state = state.duplicate(true)
	state.erase("crew")
	os.set_state(state)
	return "" if os.model.win("crew_board") == null else "the Crew Board stays open when the link is gone"


# ------------------------------------------------------------------ HOOD.Net

const LONG := "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW"
const BLOCKS := [{"b": "head", "text": LONG}, {"b": "text", "text": LONG, "dim": true}, {"b": "note", "text": LONG},
	{"b": "tiles", "rows": [{"text": "One", "go": "one.bkh"}, {"text": LONG, "go": "two.bkh"}, {"text": LONG, "go": "two.bkh"}]},
	{"b": "row", "text": LONG, "sub": LONG, "right": "$123,456,789", "good": -1, "go": "bank.bkh/bills", "do": [
		{"text": "Pay", "ask": "Pay $5?", "channel": "vehicles", "data": {"op": "release", "node": "Car1"}}, {"text": "Buy", "op": "web_buy", "data": {"id": "markets"}}]},
	{"b": "chart", "key": "vault", "title": "In the bank", "unit": "money"}, {"b": "soon"}, {"b": "nobody knows"}, "junk", {"b": "row"},
	{"b": "form", "fields": [{"id": "side", "label": "", "pick": [["buy", "Buy"], ["sell", "Sell"]]}, {"id": "shares", "label": "Shares"}],
		"do": {"text": "Place", "ask": "", "op": "web_trade", "data": {"id": "brrt"}}},
	{"b": "article", "label": LONG, "head": LONG, "body": [LONG, LONG], "by": LONG, "big": true}]


func _web(os: Object) -> String:
	var asks: Array = []
	var paid: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	var till := func(channel: String, data: Dictionary) -> void: paid.append([channel, data])
	os.asked.connect(ear)
	os.paying.connect(till)
	var held: bool = os.held
	os.held = true
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _on_line(os, asks)
		if bad == "":
			bad = await _pages(os, asks, paid)
	os.large = false
	os.held = held
	os.asked.disconnect(ear)
	os.paying.disconnect(till)
	return bad


func _web_state(line: Dictionary) -> Dictionary:
	var state: Dictionary = _Other.sample()
	state["line"] = {"on": false, "via": "", "dial": false, "hub": true, "guest": false, "since": 0, "handle": "wwwwwwwwwwwwwwww"}.merged(line, true)
	return state


func _last(asks: Array, op: String) -> Dictionary:
	for i: int in range(asks.size() - 1, -1, -1):
		if asks[i][0] == op:
			return asks[i][1]
	return {}


func _on_line(os: Object, asks: Array) -> String:
	os.start("pressroom", _Other.sample())
	if os.can_open("browser") or os.can_open("online"):
		return "HOOD Browser is there without HOOD.Net"
	os.start("pressroom", _web_state({"handle": ""}))
	if os.open_program("online") != "online":
		return "HOOD.Net Online does not open"
	await _frames(2)
	var page: Control = os.model.win("online").page
	if _find(page, "Name") == null or _fits(os) != "":
		return "nobody is asked for a screen name. " + _fits(os)
	(_find(page, "Name") as LineEdit).text = " Dee_K "
	(_find(page, "TakeName") as Button).pressed.emit()
	if _last(asks, "net_handle").get("name") != "dee_k":
		return "the screen name goes out as %s" % _last(asks, "net_handle")
	os.result(int(_last(asks, "net_handle")["rq"]), true, "")
	os.set_state(_web_state({}))
	await _frames(2)
	if _find(page, "SignOn") == null or _fits(os) != "":
		return "no Sign On window. " + _fits(os)
	os.set_state(_web_state({"hub": false, "modem": false, "why": "No: the Home Hub has power. Run a power wire to its back."}))
	await _frames(2)
	if _find(page, "SignOn") != null or _find(page, "Why") == null or _fits(os) != "":
		return "a network that is not whole still offers SIGN ON. " + _fits(os)
	os.set_state(_web_state({"modem": false}))
	await _frames(2)
	(_find(page, "SignOn") as Button).pressed.emit()
	if _last(asks, "signon").get("via") != "hub":
		return "with a Home Hub it signs on by %s" % _last(asks, "signon")
	os.result(int(_last(asks, "signon")["rq"]), false, "(busy signal) The line is in use.")
	if (_find(page, "SignOn") as Button).disabled:
		return "after a busy signal nobody can try again"
	(_find(page, "SignOn") as Button).pressed.emit()
	os.result(int(_last(asks, "signon")["rq"]), true, "")
	page._process(2.0)
	await _frames(2)
	if page._says.text == " " or _fits(os) != "":
		return "nothing is said while it dials. " + _fits(os)
	os.set_state(_web_state({"on": true, "via": "modem", "since": 620}))
	await _frames(3)
	if _find(page, "SignOff") == null or _last(asks, "web").get("win") != "today":
		return "there is no welcome screen"
	_hear(os, {"kind": "web", "win": "today", "addr": "start.bkh", "ok": true, "title": "Start", "blocks": BLOCKS})
	os.result(int(_last(asks, "web")["rq"]), true, "")
	await _frames(3)
	if _fits(os) != "" or not page._clock.text.contains("10 min"):
		return "the welcome screen: %s %s" % [_fits(os), page._clock.text]
	if os.bar.tray._line()["opens"] != "online":
		return "the tray does not know the line"
	os.close_window("online", true)
	os.set_state(_web_state({}))
	os.open_program("browser")
	await _frames(3)
	if os.model.win("online") == null or not os.model.win("browser").page.status_text().contains("Not signed on"):
		return "HOOD Browser without the line does not bring the Sign On window"
	if _fits(os) != "":
		return "offline: " + _fits(os)
	os.set_state(_web_state({"on": true, "via": "hub"}))
	await _frames(3)
	if os.model.win("online") != null or _last(asks, "web").get("addr") != "start.bkh":
		return "signed on, HOOD Browser asks for %s" % _last(asks, "web")
	return ""


## The server's answer to the last page that was asked for.
func _serve(os: Object, asks: Array, page: Control, blocks: Array, ok := true) -> void:
	page._asked_at = -10.0
	await _frames(2)
	var ask := _last(asks, "web")
	_hear(os, {"kind": "web", "win": "0", "addr": "wrong", "ok": true, "title": "An old page", "blocks": []})
	_hear(os, {"kind": "web", "win": ask["win"], "addr": ask["addr"], "ok": ok, "title": "Page of " + String(ask["addr"]), "blocks": blocks})
	os.result(int(ask["rq"]), true, "")
	await _frames(3)


func _pages(os: Object, asks: Array, paid: Array) -> String:
	var page: Control = os.model.win("browser").page
	await _serve(os, asks, page, BLOCKS)
	if page._addr != "start.bkh" or page._want != "" or _fits(os) != "":
		return "the first page is %s. %s" % [page._addr, _fits(os)]
	for zoom: float in [1.5, 1.0]:
		page._set_zoom(zoom)
		await _frames(2)
		if page._scroll.get_child(0).size.x > page._scroll.size.x + 1.0:
			return "a page at %s is wider than its window: %s" % [zoom, page._scroll.get_child(0).size]
	page._bar.text = " HTTP:Herald.BKH "
	(_find(page, "GoTo") as Button).pressed.emit()
	await _serve(os, asks, page, BLOCKS)
	if page._addr != "herald.bkh" or page._back != ["start.bkh"]:
		return "an address that was typed opens %s" % page._addr
	page.back()
	await _serve(os, asks, page, BLOCKS)
	if page._addr != "start.bkh" or page._ahead != ["herald.bkh"] or not page._back.is_empty():
		return "Back goes to %s, %s, %s" % [page._addr, page._back, page._ahead]
	page.forward()
	await _serve(os, asks, page, BLOCKS)
	if page._addr != "herald.bkh" or page._back != ["start.bkh"] or not page._ahead.is_empty():
		return "Forward goes to %s, %s, %s" % [page._addr, page._back, page._ahead]
	var acts: Array = page._scroll.find_children("*Act*", "Button", true, false)
	paid.clear()
	acts[0].pressed.emit()
	await _frames(2)
	if not paid.is_empty() or os.box_up() == null or _fits(os) != "":
		return "a button that costs money does not ask first. " + _fits(os)
	(_find(os.box_up(), "Answer0") as Button).pressed.emit()
	await _frames(2)
	if paid != [["vehicles", {"op": "release", "node": "Car1"}]]:
		return "Pay sends %s" % [paid]
	page.paid()
	page._process(0.5)
	if page._want != "herald.bkh":
		return "after a payment the page is not asked for again"
	await _serve(os, asks, page, BLOCKS)
	(page._scroll.find_child("F_shares", true, false) as LineEdit).text = "12"
	acts = page._scroll.find_children("*Act*", "Button", true, false)
	acts.back().pressed.emit()
	var order := _last(asks, "web_trade")
	if order.get("id") != "brrt" or order.get("side") != "buy" or order.get("shares") != "12":
		return "the form sends %s" % order
	os.result(int(order["rq"]), true, "It waits")
	page.add_favourite()
	await _frames(2)
	(_find(os.box_up(), "Answer0") as Button).pressed.emit()
	page._open_side("favourites")
	await _frames(2)
	if os.store.read_list("favourites").size() != 1 or _find(page._panel, "Off") == null or _fits(os) != "":
		return "a favourite is not kept. " + _fits(os)
	page._forget(0)
	page._open_side("history")
	await _frames(2)
	if not os.store.read_list("favourites").is_empty() or os.store.read_list("history").size() != 2 or _fits(os) != "":
		return "History holds %s. %s" % [os.store.read_list("history"), _fits(os)]
	page._open_side("history")
	page.go("nowhere.bkh")
	await _serve(os, asks, page, [{"b": "head", "text": "Sorry"}], false)
	if page.seen("nowhere.bkh"):
		return "a page that is not there is in History"
	page._reload_in = -1.0
	page.go("bank.bkh")
	os.set_state(_web_state({}))
	await _frames(2)
	if page._addr != "nowhere.bkh" or page.status_text() != "Not signed on":
		return "the line drops: %s, %s" % [page._addr, page.status_text()]
	os.set_state(_web_state({"on": true, "via": "hub"}))
	await _serve(os, asks, page, BLOCKS)
	return "" if page._addr == "bank.bkh" else "the line is back, the page is %s" % page._addr


func _hidden(os: Object) -> String:
	var asks: Array = []
	var paid: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	var till := func(channel: String, data: Dictionary) -> void: paid.append([channel, data])
	os.asked.connect(ear)
	os.paying.connect(till)
	var held: bool = os.held
	os.held = true
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _slot_two(os, asks)
		if bad == "":
			bad = await _purse(os, paid)
	os.large = false
	os.held = held
	os.asked.disconnect(ear)
	os.paying.disconnect(till)
	return bad


func _kst_state(kst: Variant) -> Dictionary:
	var state := _web_state({"on": true, "via": "hub"})
	state["links"] = {"gang": "", "pals": 0}
	if kst is Dictionary:
		state["kst"] = {"owner": true, "card": false, "on": false, "has": true, "job": 0.0, "shut": "", "links": []}.merged(kst, true)
	return state


func _slot_two(os: Object, asks: Array) -> String:
	var stranger := _kst_state(null)
	stranger["slot2"] = true
	os.start("hearth", stranger)
	os.open_program("network_wizard")
	await _frames(2)
	var page: Control = os.model.win("network_wizard").page
	page._pick()
	await _frames(2)
	if str(page._w._page.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text)).contains("KASTEL"):
		return "the wizard tells a stranger of the network"
	os.open_program("sysinfo")
	if not str(os.model.win("sysinfo").page.info("network")).contains("Unknown device"):
		return "System Information does not list the card"
	os.start("hearth", _kst_state({}))
	os.open_program("network_wizard")
	await _frames(2)
	page = os.model.win("network_wizard").page
	page._pick()
	page._what = "card"
	page._slot()
	await _frames(2)
	if _fits(os) != "":
		return "the empty slot: " + _fits(os)
	page._w.next_button().pressed.emit()
	if _last(asks, "tunnel_fit").is_empty() or page._step != "fitting":
		return "Fit it asks for nothing, at %s" % page._step
	os.result(int(_last(asks, "tunnel_fit")["rq"]), true, "")
	os.set_state(_kst_state({"card": true, "has": false, "by_hand": true}))
	await _frames(2)
	page._slot()
	await _frames(1)
	if _find(page, "TakeOut") != null or _fits(os) != "":
		return "the wizard takes out a card that is fitted by hand. " + _fits(os)
	os.set_state(_kst_state({"by_hand": true}))
	page._slot()
	await _frames(1)
	if not page._w.next_button().disabled or _fits(os) != "":
		return "the wizard fits a card that is fitted by hand. " + _fits(os)
	os.set_state(_kst_state({"card": true, "has": false}))
	page._slot()
	await _frames(2)
	if page._step != "slot" or _find(page, "TakeOut") == null or _fits(os) != "":
		return "the card is in, the wizard is at %s. %s" % [page._step, _fits(os)]
	page._w.next_button().pressed.emit()
	page._process(5.0)
	if _last(asks, "tunnel_link").get("on") != true:
		return "Switch on asks for %s" % _last(asks, "tunnel_link")
	os.result(int(_last(asks, "tunnel_link")["rq"]), true, "Link up")
	var up := _kst_state({"card": true, "on": true, "has": false, "links": [["Board", "board.kst"], ["Ledger", "ledger.kst"]]})
	os.set_state(up)
	await _frames(2)
	if page._step != "slot" or not os.signs().any(func(row: Dictionary) -> bool: return row["icon"] == "link"):
		return "the Link is up and nothing says so, the wizard at %s" % page._step
	os.close_window("network_wizard", true)
	os.store.keep_list("history", [])
	os.open_program("browser")
	await _frames(2)
	var web: Control = os.model.win("browser").page
	await _serve(os, asks, web, BLOCKS)
	if _find(web, "KstBoard") == null or _find(web, "KstLedger") == null:
		return "HOOD Browser has no buttons for the two sites"
	(_find(web, "KstBoard") as Button).pressed.emit()
	web._asked_at = -10.0
	await _frames(2)
	var ask := _last(asks, "web")
	_hear(os, {"kind": "web", "win": ask["win"], "addr": ask["addr"], "ok": true, "private": true, "title": "The Board",
		"blocks": [{"b": "mast", "text": "The Board", "red": false}] + BLOCKS})
	os.result(int(ask["rq"]), true, "")
	await _frames(3)
	if web._addr != "board.kst" or _fits(os) != "":
		return "a hidden page is %s. %s" % [web._addr, _fits(os)]
	web.add_favourite()
	if str(os.store.read_list("history")).contains("kst") or os.box_up() != null or String(os.model.win("browser").title).contains("Board") or os.capture() == "":
		return "a hidden page is kept: %s, %s" % [os.store.read_list("history"), os.model.win("browser").title]
	os.set_state(_kst_state({"card": true, "has": false}))
	await _frames(2)
	if _find(web, "KstBoard") != null:
		return "the Link is down and the buttons stay"
	web.go("bank.bkh")
	await _serve(os, asks, web, BLOCKS)
	return "" if not os.model.win("browser").private and str(os.store.read_list("history")).contains("bank.bkh") else "after a hidden page the open ones are not kept"


func _purse(os: Object, paid: Array) -> String:
	var state := _kst_state({"card": true, "on": true})
	state["extra"] = ["wallet"]
	state["programs"] = ["lease", "wallet"]
	var coins: Array = [["kastelkoin", "KastelKoin", "KKN"], ["harbourium", "Harbourium", "HBR"], ["chromecoin", "ChromeCoin", "CHRM"]].map(func(c: Array) -> Dictionary:
		return {"id": c[0], "name": c[1], "tag": c[2], "banked": 1234567890, "carried": 1500000, "price": 251.37, "worth": 310000})
	state["purse"] = {"coins": coins, "on": true, "shut": "", "wallets": [{"serial": 10000001, "coin": "kastelkoin", "u": 1500000, "worth": 377, "paying": false},
		{"serial": 10000002, "coin": "harbourium", "u": 0, "worth": 0, "paying": true}]}
	os.start("hearth", state)
	if os.open_program("wallet") != "wallet":
		return "the Wallet does not open"
	await _frames(2)
	var page: Control = os.model.win("wallet").page
	for tab: String in ["all", "prices", "carried"]:
		page._show(tab)
		await _frames(2)
		if _fits(os) != "" or page._table.row_count() != (2 if tab == "carried" else 3):
			return "the Wallet, %s: %d rows. %s" % [tab, page._table.row_count(), _fits(os)]
	if not (_find(page, "Pay") as Button).disabled:
		return "there is something to pay with and nothing picked"
	paid.clear()
	page._table.row_button(0).pressed.emit()
	(_find(page, "Pay") as Button).pressed.emit()
	page._table.row_button(1).pressed.emit()
	if paid != [["wallet_pay", {"serial": 10000001, "on": true}]] or not (_find(page, "Pay") as Button).text.contains("Stop"):
		return "Pay with this sends %s" % [paid]
	state["purse"] = {"coins": coins.map(func(c: Dictionary) -> Dictionary: return c.merged({"price": -1.0, "worth": -1}, true)), "on": false, "shut": "", "wallets": []}
	os.set_state(state.duplicate())
	page._show("prices")
	await _frames(2)
	return "" if page._table.row_count() == 0 and page._graph == null and _fits(os) == "" else "without the Link there are prices. " + _fits(os)


func _remote(os: Object) -> String:
	var sample: Dictionary = load(String((get_script() as Script).resource_path).get_base_dir().path_join("selftest_ledgerline.gd")).sample()
	var state := _web_state({"on": true, "via": "hub"})
	state["ledger"] = sample["ledger"].duplicate(true)
	state["ledger"]["shops"] = [{"id": state["ledger"]["shop"]["id"], "name": "W".repeat(24), "own": true}, {"id": "other", "name": "Other shop", "own": false}]
	state["ledger"]["shop"]["in"] = false
	state["ledger"]["shop"]["remote"] = true
	state["programs"] = ["lease"] + sample["programs"]
	state["extra"] = sample["programs"]
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var held: bool = os.held
	os.held = true
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		os.start("hearth", state)
		for id: String in sample["programs"]:
			if bad != "":
				break
			if os.open_program(id) != id:
				bad = "%s does not open on a home computer" % id
				break
			await _frames(3)
			var page: Control = os.model.win(id).page
			if id == "takings" and page._boxes["Cash"].visible:
				bad = "cash comes out of the till from home"
			elif _fits(os) != "" or not is_instance_valid(page._which) or page.status_text() == "":
				bad = "%s: %s" % [id, _fits(os)]
			os.close_window(id, true)
	os.large = false
	if bad == "":
		os.open_program("stock")
		await _frames(2)
		var page: Control = os.model.win("stock").page
		if not (page._deeds as Dictionary).has("Open") or page._inside():
			bad = "the shop cannot be opened or closed from home"
		page._d["basket"] = {"apple": 1}
		page._turn_to("other")
		if _last(asks, "ledger_shop").get("shop") != "other" or not page._d["basket"].is_empty():
			bad = "another shop: %s, the order %s" % [_last(asks, "ledger_shop"), page._d["basket"]]
		os.result(int(_last(asks, "ledger_shop").get("rq", 0)), true, "Connected")
		state = state.duplicate()
		state["programs"] = ["lease"]
		state.erase("ledger")
		os.set_state(state)
		await _frames(2)
		if bad == "" and os.can_open("stock"):
			bad = "without a shop the programs stay"
	os.held = held
	os.asked.disconnect(ear)
	return bad


func _print_state(printers: Array, jobs: Array) -> Dictionary:
	var out := _web_state({"on": true, "via": "hub"})
	out["mail"] = {"new": 0}
	out["print"] = {"printers": printers, "jobs": jobs}
	return out


func _print(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var held: bool = os.held
	os.held = true
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _printing(os, asks)
	os.large = false
	os.held = held
	os.asked.disconnect(ear)
	return bad


func _word_in(page: Object, word: String) -> Dictionary:
	for row: Dictionary in page.menus()[0]["items"].call():
		if row.get("id") == word:
			return row
	return {}


func _printing(os: Object, asks: Array) -> String:
	os.start("hearth", _print_state([], []))
	os.open_program("word")
	await _frames(2)
	var page: Control = os.model.win("word").page
	page._text.text = "Meet me at nine."
	if _word_in(page, "print").get("enabled", true):
		return "there is no printer and Print can be chosen"
	var rows: Array = [{"nid": "p:4", "name": "W".repeat(24), "state": "Ready", "paper": 50, "ink": 40, "tray": 2},
		{"nid": "p:9", "name": "Desk Printer 2", "state": "Paper out", "paper": 0, "ink": 3, "tray": 0}]
	os.set_state(_print_state(rows, [{"id": 3, "to": "Desk Printer 2", "title": "W".repeat(40), "done": 1, "of": 3, "state": "Waiting", "mine": true},
		{"id": 4, "to": "Desk Printer 2", "title": "A document", "done": 0, "of": 1, "state": "Waiting", "mine": false}]))
	var item := _word_in(page, "print")
	if not item.get("enabled", false):
		return "there is a printer and Print is grey"
	(item["do"] as Callable).call()
	await _frames(2)
	var box: Control = os.box_up()
	if box == null or _fits(os) != "":
		return "the Print box: " + _fits(os)
	(box.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "Print")[0] as Button).pressed.emit()
	var sent := _last(asks, "print")
	if sent.get("to") != "p:4" or sent.get("text") != "Meet me at nine." or sent.get("copies") != 1 or sent.get("draft") != false:
		return "Print sends %s" % sent
	os.result(int(sent["rq"]), true, "Sent to the printer")
	await _frames(2)
	os.close_window("word", true)
	os.open_program("printers")
	await _frames(2)
	page = os.model.win("printers").page
	page._table.row_button(1).pressed.emit()
	if page._table.row_count() != 2 or not page._cancel.disabled or _fits(os) != "":
		return "the job of somebody else can be cancelled. " + _fits(os)
	page._table.row_button(0).pressed.emit()
	page._cancel.pressed.emit()
	if _last(asks, "print_cancel").get("id") != 3:
		return "Cancel Job sends %s" % _last(asks, "print_cancel")
	os.result(int(_last(asks, "print_cancel")["rq"]), true, "Cancelled")
	page._show("printers")
	await _frames(2)
	page._table.row_button(1).pressed.emit()
	page._test.pressed.emit()
	if _last(asks, "print").get("to") != "p:9" or page.status_text() != "2 sheets wait in the tray" or _fits(os) != "":
		return "the printers: %s. %s" % [page.status_text(), _fits(os)]
	os.result(int(_last(asks, "print")["rq"]), true, "")
	os.close_window("printers", true)
	os.open_program("browser")
	await _frames(2)
	var web: Control = os.model.win("browser").page
	await _serve(os, asks, web, BLOCKS)
	if not _word_in(web, "print").get("enabled", false):
		return "a page cannot be printed"
	web._private = true
	if _word_in(web, "print").get("enabled", true):
		return "a hidden page can be printed"
	web._private = false
	return ""


func _mail(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var held: bool = os.held
	os.held = true
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _letters(os, asks)
	os.large = false
	os.held = held
	os.asked.disconnect(ear)
	os.store.keep_list("mail_drafts", [])
	return bad


func _letters(os: Object, asks: Array) -> String:
	os.store.keep_list("mail_drafts", [])
	var off := _web_state({})
	off["mail"] = {"new": 0}
	os.start("hearth", off)
	os.open_program("mail")
	await _frames(2)
	var page: Control = os.model.win("mail").page
	if _fits(os) != "" or page.status_text() != "Not signed on" or not _last(asks, "mail_list").is_empty() and asks.back()[0] == "mail_list":
		return "without the line: %s. %s" % [page.status_text(), _fits(os)]
	var on := _web_state({"on": true, "via": "hub"})
	on["mail"] = {"new": 1}
	os.set_state(on)
	await _frames(2)
	if _last(asks, "mail_list").is_empty() or not os.signs().any(func(row: Dictionary) -> bool: return row["icon"] == "mail_new"):
		return "the line is up and no mail is fetched"
	var rows: Array = [{"id": 7, "box": "in", "from": "WWWWWWWWWWWWWWWW", "to": "dee", "subj": "W".repeat(40), "day": 200, "time": "14:02", "new": true, "desk": false},
		{"id": 6, "box": "in", "from": "Housing Office", "to": "dee", "subj": "Rent due", "day": 199, "time": "09:00", "new": false, "desk": true},
		{"id": 5, "box": "out", "from": "dee", "to": "tone", "subj": "Hi", "day": 199, "time": "09:00", "new": false, "desk": false}]
	_hear(os, {"kind": "mail_list", "rows": rows, "blocked": []})
	os.result(int(_last(asks, "mail_list")["rq"]), true, "")
	await _frames(2)
	if page._table.row_count() != 2 or not page._tools["Reply"].disabled:
		return "the inbox shows %d letters" % page._table.row_count()
	for row: Dictionary in rows:   # a day of two digits and a short name: only the day has to show whole
		row["from"] = "tess_o"
		row["subj"] = "Late shift"
	var CD: GDScript = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
	var dates: Dictionary = CD.settings()
	CD.use({"on": true, "start": Time.get_unix_time_from_system() - 3600.0, "year": 1989, "month": 12, "day": 24, "marks": [[1, 0]]})
	_hear(os, {"kind": "mail_list", "rows": rows, "blocked": []})
	await _frames(2)
	var cut: String = _Other.cut_cell(page._table)
	CD.use(dates)
	if cut != "":
		return "the inbox cuts off " + cut
	rows[0]["from"] = "WWWWWWWWWWWWWWWW"
	rows[0]["subj"] = "W".repeat(40)
	_hear(os, {"kind": "mail_list", "rows": rows, "blocked": []})
	await _frames(2)
	page._table.row_button(1).pressed.emit()
	if _last(asks, "mail_open").get("id") != 6 or not page._tools["Reply"].disabled or not page._tools["Block"].disabled:
		return "a letter of a desk can be answered"
	_hear(os, {"kind": "mail", "id": 6, "text": "Pay.", "opens": "lease", "desk": true})
	os.result(int(_last(asks, "mail_open")["rq"]), true, "")
	page._table.row_button(0).pressed.emit()
	_hear(os, {"kind": "mail", "id": 7, "text": "W".repeat(1800), "opens": "", "desk": false})
	os.result(int(_last(asks, "mail_open")["rq"]), true, "")
	await _frames(3)
	if page._paper.text.length() != 1800 or _fits(os) != "":
		return "a long letter is cut or too wide. " + _fits(os)
	page._tools["Reply"].pressed.emit()
	await _frames(2)
	if page._pen["to"].text != "WWWWWWWWWWWWWWWW" or not page._pen["subj"].text.begins_with("Re: ") or _fits(os) != "":
		return "an answer goes to %s. %s" % [page._pen["to"].text, _fits(os)]
	page._pen["text"].text = "Yes."
	(_find(page, "Later") as Button).pressed.emit()
	if os.store.read_list("mail_drafts").size() != 1 or not page._pen.is_empty():
		return "a draft is not kept"
	page._box = "drafts"
	page._list_page()
	page._table.row_button(0).pressed.emit()
	(_find(page, "Send") as Button).pressed.emit()
	var sent := _last(asks, "mail_send")
	if sent.get("text") != "Yes." or sent.get("to") != "WWWWWWWWWWWWWWWW":
		return "Send sends %s" % sent
	os.result(int(sent["rq"]), true, "Sent")
	await _frames(2)
	if not os.store.read_list("mail_drafts").is_empty() or page._box != "out" or page._table.row_count() != 1:
		return "a letter that went stays in Drafts"
	os.close_window("mail", true)
	os.open_program("mail", {"text": "From a note", "subj": "Note"})
	await _frames(2)
	page = os.model.win("mail").page
	if page._pen.is_empty() or page._pen["text"].text != "From a note":
		return "a note does not go into a letter"
	os.close_window("mail")
	os.open_program("online")
	await _frames(2)
	return "" if _find(os.model.win("online").page, "ReadMail") != null and _fits(os) == "" else "the welcome screen says nothing of the mail. " + _fits(os)


# ------------------------------------------------------------------ helpers

func _hardware(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _case(os, asks)
	os.large = false
	os.asked.disconnect(ear)
	return bad


func _hw_state(more: Dictionary, parts := {}) -> Dictionary:
	var state: Dictionary = _Other.sample()
	state["access"] = _access("owner", "boss")
	state["hw"] = {"ram": 64, "disk": 320, "docs": 64, "parts": {"ram": ["hood_rp_ram32", "hood_rp_ram32", "", ""], "bay": ["", ""], "slot": [""]}.merged(parts, true), "have": {}}.merged(more, true)
	return state


func _case(os: Object, asks: Array) -> String:
	os.start("hearth", _Other.sample())
	if os.can_open("pc_case") or os.hardware()["ram"] != 64:
		return "the case opens while the server sends no parts"
	os.start("hearth", _hw_state({}))
	if os.open_program("hardware") != "hardware":
		return "Device Manager does not open"
	(_find(os.model.win("hardware").page, "Case") as Button).pressed.emit()
	await _frames(2)
	if os.model.win("pc_case") == null:
		return "the case does not open from Device Manager"
	os.close_window("hardware", true)
	var page: Control = os.model.win("pc_case").page
	for socket: String in ["ram0", "ram3", "bay1", "slot0", "second"]:
		(_find(page, "Socket_" + socket) as Button).pressed.emit()
		await _frames(2)
		if _fits(os) != "" or (_find(page, "Work") != null) != (socket == "ram0"):
			return "socket %s: %s" % [socket, _fits(os)]
	os.set_state(_hw_state({"have": {"hood_rp_ram32": 4, "hood_rp_ram128": 2, "hood_rp_drive2g": 1}}))
	(_find(page, "Socket_ram2") as Button).pressed.emit()
	await _frames(2)
	(_find(page, "Pick_hood_rp_ram128") as Button).pressed.emit()
	await _frames(2)
	if _fits(os) != "":
		return "parts to pick: " + _fits(os)
	(_find(page, "Work") as Button).pressed.emit()
	var ask := _last(asks, "hw_fit")
	if ask.get("part") != "hood_rp_ram128" or ask.get("at") != 2 or ask.get("kind") != "ram":
		return "Fit it asks for %s" % ask
	os.result(int(ask["rq"]), true, "")
	os.set_state(_hw_state({"job": {"kind": "ram", "at": 2, "long": 4.0, "left": 4.0}}))
	await _frames(2)
	if page._bar == null or (_find(page, "Work") as Button).text != "Stop" or _fits(os) != "":
		return "there is no bar while the hands work. " + _fits(os)
	var full := {"ram": ["hood_rp_ram32", "hood_rp_ram32", "hood_rp_ram128", ""], "bay": ["hood_rp_drive2g", ""], "slot": ["hood_rp_watchdog"]}
	os.set_state(_hw_state({"ram": 192, "disk": 2368, "docs": 320}, full))
	await _frames(2)
	if page._bar != null or os.hardware()["ram"] != 192 or os.hardware()["disk"] != 2368 or os.files.disk_mb() != 320:
		return "fitted, and the computer counts %s" % os.hardware()
	for i: int in 5:   # two times 64 MB would not hold these
		os.files.make("note", "Long %d" % i, "d", {"text": "x"})
	os.files.nodes["n1"]["text"] = "x".repeat(8000)
	(_find(page, "Socket_bay0") as Button).pressed.emit()
	await _frames(2)
	(_find(page, "Work") as Button).pressed.emit()
	if _last(asks, "hw_out").get("kind") != "bay":
		return "Take it out asks for %s" % _last(asks, "hw_out")
	os.result(int(_last(asks, "hw_out")["rq"]), false, "Remove programs first")
	os.shut_box(os.box_up())
	asks.clear()
	for i: int in 12:   # 144 MB of pictures: more than 64, so the drive stays in
		os.files.make("picture", "Shot %d" % i, "d")
	await _frames(1)
	(_find(page, "Work") as Button).pressed.emit()
	if not _last(asks, "hw_out").is_empty() or os.box_up() == null:
		return "a drive full of documents comes out"
	os.shut_box(os.box_up())
	os.files.nodes = {}
	for id: String in ["filefinder", "browser", "mail", "image_viewer", "control_panel", "calendar", "address_book", "document_viewer", "word", "sysinfo"]:
		os.open_program(id)
	if os.model.win("sysinfo") == null or not str(os.model.win("sysinfo").page.info("memory")).contains("RAM Stick 128 MB"):
		return "System Information does not know what is in the case"
	os.show_window("pc_case")
	(_find(page, "Socket_ram2") as Button).pressed.emit()
	await _frames(2)
	if int(os.hardware()["ram_used"]) > 64:
		(_find(page, "Work") as Button).pressed.emit()
		if not _last(asks, "hw_out").is_empty() or os.box_up() == null:
			return "memory in use comes out"
		os.shut_box(os.box_up())
	os.set_state(_hw_state({"have": {"hood_rp_server_card": 1}}, {"slot": ["hood_rp_watchdog", ""]}))
	(_find(page, "Socket_slot1") as Button).pressed.emit()
	await _frames(2)
	if not str(page._side.get_children().map(func(one: Node) -> String: return one.text if one is Label else "")).contains("Slot 3") or _fits(os) != "":
		return "the socket of the Server Card is not Slot 3. " + _fits(os)
	asks.clear()
	(_find(page, "Work") as Button).pressed.emit()
	if _last(asks, "hw_fit").get("part") != "hood_rp_server_card" or _last(asks, "hw_fit").get("at") != 1:
		return "Fit it asks for %s" % _last(asks, "hw_fit")
	os.result(int(_last(asks, "hw_fit")["rq"]), true, "")
	var other := _hw_state({})
	other["access"] = _access("user", "bob")
	os.start("hearth", other)
	if os.can_open("pc_case") or not os.can_open("hardware"):
		return "somebody else opens the case, or sees no Device Manager"
	os.start("hearth", _hw_state({"by_hand": true}))
	return "the case still opens although parts are fitted by hand" if os.can_open("pc_case") else ""


# computer/os_boot.gd, pc_devices.gd, os_shell.gd; hood_rp_server modules/pc_power.gd
func _power(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _power_round(os, asks)
			if bad != "" and large:
				bad = "large: " + bad
	os.large = false
	os.instant = true
	os.asked.disconnect(ear)
	return bad


func _power_round(os: Object, asks: Array) -> String:
	os.instant = false
	for device: String in ["hearth", "ledgerline"]:   # a shop's computer has no state of its own then either
		os.start(device, {"power": "off", "home": "", "programs": [], "news": ""})
		await _frames(2)
		if os.boot.stage != "off" or _fits(os) != "" or _find(os.boot, "Power") == null:
			return "%s, off, shows %s. %s" % [device, os.boot.stage, _fits(os)]
	os.boot.skip()
	if not os.booting() or os.open_program("calculator") != "":
		return "a computer that is off opens its desktop"
	asks.clear()
	_press(os, KEY_ENTER)
	_press(os, KEY_ENTER)
	if asks != [["power_on", {}]]:
		return "the power button asks %s" % str(asks)
	os.start("hearth", {"power": "off", "home": "", "programs": [], "news": ""})
	var parts := {"ram": ["hood_rp_ram32", "hood_rp_ram32", "hood_rp_ram128", "hood_rp_ram128"], "bay": ["hood_rp_drive2g", "hood_rp_drive512"], "slot": ["hood_rp_watchdog"]}
	os.set_state({"power": "boot", "left": 8.0, "long": 8.0, "home": "", "programs": [], "news": "", "bios": {"ram": 320, "disk": 2880, "net": true, "parts": parts}})
	await _frames(1)
	if os.boot.stage != "bios":
		return "switched on it shows %s" % os.boot.stage
	_press(os, KEY_ENTER)
	os.skip_boot()
	if os.boot.stage != "bios":
		return "the start can be hurried"
	var early: int = os.boot._screen.text.length()
	os.boot.tick(maxf(3.0 - os.boot._gone, 0.0))
	if os.boot._screen.text.length() <= early or os.boot._screen.text.contains("Watchdog"):
		return "the BIOS does not go line by line"
	os.boot.tick(5.95 - os.boot._gone)
	for want: String in ["327680 KB OK", "RAM Stick 128 MB", "Hard Drive 2 GB", "Watchdog Card", "HOOD Ethernet", "Colour monitor"]:
		if not os.boot._screen.text.contains(want):
			return "the BIOS does not name %s" % want
	await _frames(1)
	if os.boot.stage == "bios" and _fits(os) != "":
		return "the BIOS: " + _fits(os)
	os.boot.tick(6.5 - os.boot._gone)
	os.boot.tick(9.0)
	os.boot.tick(9.0)
	if os.boot.stage != "splash":
		return "it goes on to %s before the server says that it runs" % os.boot.stage
	var out := _shut_out()
	out["power"] = "on"
	os.set_state(out)
	await _frames(2)
	if not os.at_log_on() or os.boot._gate == null or _fits(os) != "":
		return "started, it shows %s. %s" % [os.boot.stage, _fits(os)]
	var state: Dictionary = _Other.sample()
	state["access"] = _access("owner", "boss", {"home": true})
	state["power"] = "on"
	os.set_state(state)
	os.skip_boot()
	if os.booting():
		return "logged on, the desktop does not come"
	asks.clear()
	os.call(&"_power", "again")
	if asks != [["power_restart", {}]]:
		return "Restart asks %s" % str(asks)
	os.set_state({"power": "boot", "left": 1.0, "long": 8.0, "home": "", "programs": [], "news": "", "bios": {}})
	if os.boot.stage != "splash":
		return "somebody who sits down near the end of the start sees %s" % os.boot.stage
	os.set_state(state)
	os.skip_boot()
	asks.clear()
	os.call(&"_power", "down")
	os.set_state({"power": "off", "home": "", "programs": [], "news": ""})
	if asks != [["power_off", {}]] or os.boot.stage != "safe":
		return "Shut Down asks %s and shows %s" % [str(asks), os.boot.stage]
	os.stop()
	return ""


# computer/device_manager.gd, pc_devices.gd, os_start.gd, registry.gd
func _devices(os: Object) -> String:
	for large: bool in [false, true]:
		os.large = large
		var state := _hw_state({}, {"slot": ["hood_rp_watchdog"], "odd_kind": ["no_such_item"]})
		state["net"] = {"online": false, "text": "Not connected. Run a Network Cable to the Home Hub"}
		state["slot2"] = true
		os.start("hearth", state)
		if os.open_program("hardware") != "hardware":
			os.large = false
			return "Device Manager does not open"
		var page: Control = os.model.win("hardware").page
		for group: String in ["processor", "memory", "disk", "display", "monitor", "network", "card", "keyboard", "mouse", "system"]:
			if _find(page, "Row_group_" + group) == null:
				os.large = false
				return "Device Manager has no %s" % group
			page._tree.set_open("group_" + group, true)
		for row: Dictionary in page._all:
			page._pick(row["id"])
			await _frames(1)
			if _fits(os) != "" or (_find(page, "Status") as Label).text == "":
				os.large = false
				return "%s: %s" % [row["name"], _fits(os)]
		os.large = false
		if not page.status_text().contains("1 without a driver"):
			return "the odd card is not noticed: %s" % page.status_text()
	var tree: Object = load(_file(os, "os_start.gd")).new()
	var named := func(rows: Array) -> Array: return rows.map(func(row: Dictionary) -> String: return String(row.get("id", "")))
	var settings: Array = named.call(tree.call(&"_settings", os))
	for id: String in ["control_panel", "system_tools", "hardware", "netmap", "add_remove"]:
		if not settings.has(id):
			return "Settings has no %s: %s" % [id, settings]
	if named.call(tree.call(&"items", os)).has("downloads") or named.call(tree.call(&"folder", os, "accessories")).has("system_tools") or named.call(tree.call(&"folder", os, "")).has("settings"):
		return "a moved entry is still where it was"
	for id: String in ["hardware", "netmap", "sysinfo", "taskman", "disktools"]:
		if tree.meant(os, id) != id:
			return "Run does not find %s" % id
	if tree.meant(os, "device manager") != "hardware" or not os.registry.matches(os.all_programs(), "network map", []).has("netmap"):
		return "Search or Run lost a moved program"
	return ""


func _network(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad := await _drive_n(os, asks)
	os.asked.disconnect(ear)
	return bad


func _drive_n(os: Object, asks: Array) -> String:
	var f: Object = os.files
	os.start("hearth", _Other.sample())
	if f.list("computer") != ["c", "d", "bin"]:
		return "there is a Network drive with nothing on it"
	var state: Dictionary = _Other.sample()
	state["access"] = _access("owner", "boss")
	state["crew"] = {"name": "WWWWWWWWWWWWWWWW", "may": true}
	os.start("hearth", state)
	if f.list("net") != ["w:crew", "w:here"]:
		return "the drive has %s" % str(f.list("net"))
	os.open_program("filefinder", {"folder": "net"})
	await _frames(2)
	var page: Control = os.model.win("filefinder").page
	if _last(asks, "shared_list").is_empty() and not asks.any(func(row: Array) -> bool: return row[0] == "shared_list"):
		return "the drive does not ask what is on it"
	var rows := [{"at": "m1", "name": "Rules", "by": "boss", "t": "Day 4, 12:00", "size": 5, "on": "", "del": true}, {"at": "m2", "name": "Odd", "by": "bob", "t": "Day 5, 01:00", "size": 5, "on": "Attic", "del": false}, 4]
	_hear(os, {"kind": "shared_list", "rows": rows, "places": [{"at": "m1", "name": "Den"}, {"at": "m2", "name": "Attic"}], "put": true, "drop": false, "most": 12, "long": 4096})
	f.network.heard({"kind": "shared_list", "rows": rows, "places": [{"at": "m1", "name": "Den"}, {"at": "m2", "name": "Attic"}], "put": true, "drop": false, "most": 12, "long": 4096})
	f.network.heard({"kind": "crew_list", "put": true, "most": 24, "long": 4096, "rows": [{"at": "", "name": "Plan B", "by": "Boss", "t": "Day 9, 10:00", "del": true}]})
	await _frames(2)
	if f.list("net") != ["w:crew", "w:m1", "w:m2"] or f.list("w:m2") != ["w:m2/Odd"] or f.path("w:crew/Plan B") != "N:%sWWWWWWWWWWWWWWWW%sPlan B" % [char(92), char(92)] or f.get_node("w:m1/Rules")["day"] != 4:
		return "the drive has %s, %s, %s" % [f.list("net"), f.list("w:m2"), f.path("w:crew/Plan B")]
	for details: bool in [true, false]:
		page._set_details(details)
		for at: String in ["net", "w:crew", "w:m2", "computer"]:
			page.go(at)
			await _frames(2)
			if _fits(os) != "" or page.folder != at:
				return "FileFinder at %s: %s" % [at, _fits(os)]
	page.go("w:crew")
	if page._changes() or not page._takes() or f.make("note", "x", "w:crew")[1] == "" or f.remove("w:crew/Plan B") == "":
		return "the gang's folder is treated as one's own"
	# from there to us
	asks.clear()
	if f.copy("w:crew/Plan B", "d") != "" or _last(asks, "crew_get").get("name") != "Plan B" or f.copy("w:crew/Plan B", "d") == "":
		return "a copy asks for %s" % str(asks)
	f.network.heard({"kind": "crew_get", "at": "", "name": "Plan B", "text": "at nine", "by": "Boss"})
	os.result(int(_last(asks, "crew_get")["rq"]), true, "")
	var mine := _named(f, "d", "plan b")
	if mine == "" or f.nodes[mine]["text"] != "at nine":
		return "the copy does not arrive"
	# and back, never over the one that is there
	if f.move(mine, "w:crew") != "" or _last(asks, "crew_put").get("name") != "Plan B 2" or _last(asks, "crew_put").get("text") != "at nine" or not f.has(mine):
		return "ours goes there as %s" % _last(asks, "crew_put")
	os.result(int(_last(asks, "crew_put")["rq"]), true, "Saved")
	if f.copy(f.make("folder", "Box", "d")[0], "w:m1") == "" or f.copy(f.make("note", "ab", "d")[0], "w:m1") == "" or f.copy(f.make("note", "Too long", "d", {"text": "x".repeat(5000)})[0], "w:m1") == "":
		return "a folder, a short name or a long text goes over the network"
	if page._send_rows(mine).size() != 3:
		return "Send To has %d places" % page._send_rows(mine).size()
	page._pick(["w:crew/Plan B"])
	page._delete()
	if os.box_up() == null:
		return "a file of the gang goes without a question"
	os.shut_box(os.box_up())
	f.network.delete("w:crew/Plan B")
	if _last(asks, "crew_del").get("name") != "Plan B":
		return "delete asks for %s" % _last(asks, "crew_del")
	os.result(int(_last(asks, "crew_del")["rq"]), true, "Deleted")
	os.open_file("w:m2/Odd")
	await _frames(1)
	var shared: Control = os.model.win("shared").page
	shared.data_seen({"kind": "shared_list", "rows": rows, "put": true, "most": 12, "long": 4096})
	if _last(asks, "shared_get").get("at") != "m2" or shared._name != "Odd":
		return "a file opens with %s" % _last(asks, "shared_get")
	os.close_window("shared", true)
	# a paper of the bank, in its own folder
	f.set_papers([{"id": 1, "kind": "statement", "title": "Statement, day 4", "day": 5, "time": "00:00"}, {"id": 2, "kind": "letter", "title": "Odd one", "day": 5, "time": "00:00"}])
	page.go("statements")
	await _frames(2)
	if f.list("statements") != ["r:1"] or f.list("received") != ["receipts", "statements", "contracts", "r:2"] or _fits(os) != "":
		return "Received has %s. %s" % [f.list("received"), _fits(os)]
	f.nodes = {}
	f.set_papers([])
	state = state.duplicate(true)
	state.erase("crew")
	page.go("w:crew")
	os.set_state(state)
	return "" if page.folder == "d" and f.list("net") == ["w:m1", "w:m2"] else "out of the gang, and its folder stays"


func _fits(os: Object) -> String:
	return _Other.fits(os.root)


func _middle(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _key_event(code: Key, ctrl := false, shift := false, letter := "", down := true) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.pressed = down
	event.unicode = letter.unicode_at(0) if letter != "" else 0
	return event


## As the seat sends a key: first the shell, then what has the keys.
func _press(os: Object, code: Key, ctrl := false, shift := false, letter := "", down := true) -> void:
	var event := _key_event(code, ctrl, shift, letter, down)
	if not os.shortcut(event):
		os.view.push_input(event, true)
	if down and not ctrl:
		_press(os, code, ctrl, shift, letter, false)


func _hover(os: Object, at: Vector2) -> void:
	_motion(os, at, Vector2(1, 1), 0)


func _click(os: Object, at: Vector2) -> void:
	_button(os, at, true)
	_button(os, at, false)


func _drag(os: Object, at: Vector2, by: Vector2) -> void:
	_button(os, at, true)
	_motion(os, at + by, by, MOUSE_BUTTON_MASK_LEFT)
	_button(os, at + by, false)


func _button(os: Object, at: Vector2, down: bool) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = down
	press.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	press.position = at
	press.global_position = at
	os.view.push_input(press, true)


func _motion(os: Object, at: Vector2, by: Vector2, mask: int) -> void:
	var motion := InputEventMouseMotion.new()
	motion.button_mask = mask
	motion.position = at
	motion.global_position = at
	motion.relative = by
	os.view.push_input(motion, true)


func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame


func _result(status: String, detail: String) -> Dictionary:
	return {"status": status, "detail": detail, "data": {}}


# ------------------------------------------------------------------ the Network Setup Wizard's basic page, and the target

## Every row of a list of needs as "id" when it holds and "-id" when it does not.
func _held(rows: Array) -> Array:
	return rows.map(func(row: Dictionary) -> String: return ("" if row["ok"] else "-") + str(row["id"]))


func _netbasic(os: Object) -> String:
	var Wizard: GDScript = load(_file(os, "net_wizard.gd"))
	var off := {"on": false, "used": false, "price": 150}
	var bare := {"pid": "bare", "here": "pc1", "mine": true, "line": off, "edges": [], "nodes": [NET["nodes"][5].merged({"state": "off"}, true)]}
	if _held(Wizard.needs(bare)) != ["-box", "-switch", "-pc", "-racks", "-broadband"] or not str(Wizard.needs(bare)[0]["text"]).begins_with("Home Hub"):
		return "an empty home needs %s" % str(Wizard.needs(bare))
	if _held(Wizard.needs(NET)) != ["box", "switch", "pc", "-racks", "broadband"] or not str(Wizard.needs(NET)[3]["text"]).contains("1 of 3"):
		return "a home with a rack off its cable needs %s" % str(Wizard.needs(NET))
	var dark: Dictionary = NET.duplicate(true)
	dark["nodes"][0]["state"] = "dark"
	if not str(Wizard.needs(dark)[0]["fix"]).contains("power wire"):
		return "a dark Home Hub says %s" % Wizard.needs(dark)[0]["fix"]
	var shop := {"pid": "shop:1", "here": "pc1", "mine": true, "line": off, "edges": [["line:shop:1", 0, "ro", 0, "wire", []]],
		"nodes": [{"nid": "ro", "kind": "router", "name": "Router", "state": "network"}, {"nid": "pc1", "kind": "pc", "name": "Office", "state": "network"}, {"nid": "t1", "kind": "till", "name": "Till", "state": "off"}]}
	if _held(Wizard.needs(shop)) != ["box", "-switch", "pc", "-till", "-broadband"] or not str(Wizard.needs(shop)[0]["text"]).begins_with("Router"):
		return "a shop needs %s" % str(Wizard.needs(shop))
	var Upgrade: GDScript = load(_file(os, "net_upgrade.gd"))
	var ports: Array = [["auto", 0], ["access", 20], ["trunk", [10, 20]]]
	var set_up: Dictionary = NET.duplicate(true)
	set_up["nodes"][1].merge({"managed": true, "set_ports": ports}, true)
	set_up["edges"].append(["pc1", 0, "s1", 2, "wire", []])
	set_up["edges"][3][1] = 0
	if Upgrade.now_lines(set_up, "trunk") != ["Computer: port 3 of Switch, Trunk 10, 20"] or not str(Upgrade.now_lines(set_up, "racks")).contains("Rack 1: port 2 of Switch, Access 20") \
			or not str(Upgrade.now_lines({}, "trunk")).contains("no Managed Switch"):
		return "the ports are told as %s and %s" % [Upgrade.now_lines(set_up, "trunk"), Upgrade.now_lines(set_up, "racks")]
	for large: bool in [false, true]:
		var bad := await _netbasic_at(os, bare, shop, set_up, large)
		os.net_view = {}
		if bad != "":
			os.large = false
			return bad + (", large" if large else "")
	os.large = false
	return ""


func _netbasic_at(os: Object, bare: Dictionary, shop: Dictionary, set_up: Dictionary, large: bool) -> String:
	var state: Dictionary = _Other.sample()
	state["net"] = {"online": false, "text": ""}
	state["net_up"] = true
	os.net_view = {}
	os.start("hearth", state)
	os.set_look(String(os.DEVICES["hearth"]["scheme"]), large)
	if os.open_program("netmap") == "":
		return "the Network Map does not open"
	var map: Control = os.model.win("netmap").page
	map._told.erase("bare")
	map.net_seen(bare)
	await _frames(3)
	var bad := _fits(os)
	if not os.model.opened.has("network_wizard") or bad != "":
		return "the wizard does not open by itself in a home with nothing: %s" % bad
	var page: Control = os.model.win("network_wizard").page
	page.net_seen(bare)
	await _frames(2)
	bad = _fits(os)
	if bad != "" or page._step != "basic" or _find(page, "Need_box") == null or _find(page, "Upgrade") == null or page._w.next_button().text != "Next":
		return "what a home needs, on page %s, box %s, upgrade %s, button %s: %s" % [page._step, _find(page, "Need_box"), _find(page, "Upgrade"), page._w.next_button().text, bad]
	page._w.next_button().pressed.emit()
	await _frames(2)
	bad = _fits(os)
	if bad != "" or page._step != "job" or not page._w.next_button().disabled or _find(page, "Again") == null:
		return "the first thing that is missing: %s, on %s" % [bad, page._step]
	var plugged := bare.duplicate(true)
	plugged["nodes"].append({"nid": "h1", "kind": "hub", "name": "Home Hub", "state": "network"})
	plugged["nodes"][0]["state"] = "network"
	plugged["nodes"][0]["air"] = ""
	plugged["edges"] = [["line:bare", 0, "h1", 0, "wire", []]]
	page.net_seen(plugged)
	await _frames(2)
	if page._w.next_button().disabled:
		return "a thing that is there does not go on"
	page._w.next_button().pressed.emit()
	await _frames(2)
	bad = _fits(os)
	if bad != "" or page._w.next_button().text != "Activate" or page._w.next_button().disabled:
		return "the last step sells no broadband: %s, %s" % [bad, page._w.next_button().text]
	page._needs()
	await _frames(2)
	bad = _fits(os)
	if bad != "" or _find(page, "Need_wifi") == null:
		return "the check list with a Wireless Card to buy: %s" % bad
	page.net_seen(shop)
	await _frames(2)
	bad = _fits(os)
	if bad != "" or _find(page, "Need_till") == null or _find(page, "Need_racks") != null:
		return "what a shop needs: %s" % bad
	page.net_seen(NET)
	await _frames(2)
	if page._w.next_button().text != "Next":
		return "racks without a cable are not in the way: %s" % page._w.next_button().text
	var whole: Dictionary = NET.duplicate(true)
	for row: Dictionary in whole["nodes"]:
		row["state"] = "online"
	page.net_seen(whole)
	await _frames(2)
	bad = _fits(os)
	if bad != "" or page._w.next_button().text != "Finish":
		return "a home that has it all: %s, %s" % [bad, page._w.next_button().text]
	os.net_view = set_up.merged({"up": {"managed": false, "shop": false, "gains": [], "steps": [{"id": "trunk", "ok": false, "text": "This computer is on a Trunk port", "fix": "Set it.",
		"needs": [["Box", "Managed Switch"], ["Tool", "Networking Tools"], ["Port", "The one this computer hangs on"], ["Setting", "Trunk 10, 20"]]}]}}, true)
	os.focus(_find(page, "Upgrade"))
	_press(os, KEY_ENTER)
	await _frames(3)
	if not os.model.opened.has("network_upgrade"):
		return "the button to the Upgrade Wizard does nothing"
	var up: Control = os.model.win("network_upgrade").page
	up._go(0)
	await _frames(3)
	bad = _fits(os)
	for part: String in ["Need_Box", "Need_Tool", "Need_Port", "Need_Setting", "NowSet"]:
		if _find(up, part) == null:
			bad += " no " + part
	if bad != "" or not up._w.next_button().disabled:
		return "a step of the Upgrade Wizard: %s" % bad
	for id: String in ["network_upgrade", "network_wizard"]:
		os.close_window(id, true)
	map.net_seen(bare)
	await _frames(2)
	if os.model.opened.has("network_wizard"):
		return "the wizard opens by itself a second time"
	os.close_window("netmap", true)
	os.asks.forget()
	return ""


const INSIDE := [{"slot": 0, "kind": "miner", "name": "Large miner", "vlan": 20, "address": "192.168.20.11"}, {"slot": 1, "kind": "printer", "name": "Small printer", "vlan": 50, "address": "192.168.50.12"}]
const TARGET := {"kind": "net_target", "nid": "r1", "ok": true, "why": "", "mining": true,
	"coins": [{"id": "hoodcoin", "name": "Hoodcoin", "tag": "HC"}, {"id": "other", "name": "A long coin name", "tag": "OTH"}, {"id": "third", "name": "Third", "tag": "TH"}],
	"rows": [{"index": 0, "shelf": 1, "kind": "miner", "size": "large", "name": "WWWWWWWWWWWWWWWWWWWWWWWW", "vlan": 20, "address": "192.168.20.11", "tray": 5.0, "cap": 10.0, "coin": "hoodcoin", "pending": "", "status": "run"},
		{"index": 1, "shelf": 2, "kind": "printer", "size": "small", "name": "", "vlan": 50, "address": "192.168.50.12", "status": "vlan"},
		{"index": 2, "shelf": 3, "kind": "printer", "size": "small", "name": "", "vlan": 0, "address": "", "tray": 1200.0, "cap": 1200, "status": "full"}]}


## A box has no page any more (Rekington, 2026-12-22: "it must be managed from the terminal"). What the Home Hub, a Switch and the
## internet slot told and set at the box is on the Network Map (computer/netmap_view.gd), on a net_view shaped as the server's
## view_for() sends it: every port with what is in it, the devices online, the Home Hub's wireless switched from here with a box
## first, What is a VLAN; nothing of it for a computer that is not the holder's.
func _netbox(os: Object) -> String:
	var state: Dictionary = _Other.sample()
	state["net"] = {"online": true, "text": ""}
	os.set_state(state)
	if os.open_program("netmap") == "":
		return "the Network Map does not open"
	var page: Control = os.model.win("netmap").page
	page.net_seen(NET)
	await _frames(2)
	page._pick("h1")
	await _frames(1)
	var told := String(page._about.text)
	for want: String in ["Line port: Internet slot", "Port 1: Switch, online", "Port 2: free", "4 of 6 devices online", "Wireless on"]:
		if not told.contains(want):
			return "the Home Hub does not tell '%s': %s" % [want, told]
	if not _wireless_item(page).get("enabled", false):
		return "the holder can not switch the Home Hub's wireless"
	page._pick("s1")
	await _frames(1)
	told = String(page._about.text)
	for want: String in ["Port 1: A hub with a rather long name, online", "Port 2: Rack 1, online", "Port 3: Rack 2, no power", "Port 8: free"]:
		if not told.contains(want):
			return "the Switch does not tell '%s': %s" % [want, told]
	if _wireless_item(page).get("enabled", false) or _fits(os) != "":
		return "a Switch has wireless, or the side does not fit: %s" % _fits(os)
	page._pick("h1")
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	page._wifi()
	await _frames(2)
	var bad := _fits(os)
	if os.box_up() == null or bad != "" or not asks.is_empty():
		os.asked.disconnect(ear)
		return "the wireless is not asked about first: %s %s" % [bad, asks]
	_press(os, KEY_ENTER)
	os.asked.disconnect(ear)
	if asks.size() != 1 or asks[0][0] != "net_wifi" or str(asks[0][1].get("nid")) != "h1" or not asks[0][1].get("wifi") is bool or bool(asks[0][1]["wifi"]):
		return "the wireless asks %s" % [asks]
	os.asks.forget()
	page._vlan_help()
	await _frames(2)
	bad = _fits(os)
	if os.box_up() == null or bad != "":
		return "What is a VLAN does not show: %s" % bad
	_press(os, KEY_ENTER)
	await _frames(1)
	page.net_seen(NET.merged({"mine": false}, true))
	page._pick("h1")
	if _wireless_item(page).get("enabled", false):
		return "somebody else's Home Hub can be switched"
	os.close_window("netmap", true)
	os.net_view = {}
	os.asks.forget()
	return ""


func _wireless_item(page: Control) -> Dictionary:
	for menu: Dictionary in page.menus():
		var items: Variant = menu["items"].call() if menu["items"] is Callable else menu["items"]
		for item: Variant in items:
			if item is Dictionary and str((item as Dictionary).get("id", "")) == "wireless":
				return item
	return {}


func _targets(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad := ""
	for large: bool in [false, true]:
		if bad == "":
			bad = await _targets_at(os, asks, large)
			if bad != "" and large:
				bad += ", large"
	os.large = false
	os.net_view = {}
	os.asked.disconnect(ear)
	return bad


func _targets_at(os: Object, asks: Array, large: bool) -> String:
	var state: Dictionary = _Other.sample()
	state["net"] = {"online": true, "text": ""}
	os.net_view = {}
	os.start("hearth", state)
	os.set_look(String(os.DEVICES["hearth"]["scheme"]), large)
	os.open_program("netmap")
	var page: Control = os.model.win("netmap").page
	var bar: Control = page._list_button.get_parent()
	page.net_seen(NET)
	await _frames(2)
	if page._list_button.visible or page._target_button.visible or not page._rename_button.visible or not page._tidy_button.visible:
		return "without the switch the map has new buttons"
	var view: Dictionary = NET.duplicate(true)
	view["nodes"][2]["inside"] = INSIDE
	page.net_seen(view)
	page._pick("r1")
	await _frames(2)
	if not page._list_button.visible or page._target_button.visible or not page._about.text.contains("192.168.50.12, VLAN 50") or _fits(os) != "":
		return "the machines of a managed rack: %s %s" % [page._about.text, _fits(os)]
	view["act"] = {"machines": true}
	view["set"] = true
	page.net_seen(view)
	os.focus(page._list_button)
	_press(os, KEY_ENTER)
	await _frames(2)
	var tree: Control = page._tree
	if page._mode != "list" or tree == null or _find(tree, "Row_kind|rack") == null or _find(tree, "Row_dev|r1") == null or _fits(os) != "":
		return "the list by keys: %s, %s" % [page._mode, _fits(os)]
	tree.set_open("dev|r1", true)
	page._pick_row("slot|r1|0")
	if page._where.text != "192.168.20.11\nVLAN 20" or page._name.text != "Large miner":
		return "a machine in the list says %s, %s" % [page._name.text, page._where.text]
	asks.clear()
	page._target_button.pressed.emit()
	await _frames(2)
	if page._mode != "target" or _last(asks, "target_view").get("nid") != "r1":
		return "the target asks %s" % str(asks)
	var panel: Control = page._target
	_hear(os, TARGET.duplicate(true))
	await _frames(3)
	var bad := _fits(os)
	var tray := _find(panel, "Tray") as Label
	if bad != "" or panel._slot != 0 or tray == null or not tray.text.contains("Running") or _find(panel, "Coin_other") == null or _find(panel, "ByHand") == null:
		return "a miner as the target: %s, %s" % [bad, tray.text if tray != null else "no tray"]
	if bar.get_combined_minimum_size().x > (page as Control).size.x + 8.0:
		return "the toolbar is wider than the window"
	os.asks.forget()
	asks.clear()
	os.focus(_find(panel, "Coin_other"))
	_press(os, KEY_SPACE)
	var sent := _last(asks, "target_coin")
	if sent.get("nid") != "r1" or sent.get("index") != 0 or sent.get("size") != "large" or sent.get("coin") != "other":
		return "a coin by keys asks %s" % str(asks)
	os.asks.forget()
	var waits: Dictionary = TARGET.duplicate(true)
	waits["rows"][0]["pending"] = "other"
	_hear(os, waits)
	await _frames(2)
	if not (_find(panel, "Mines") as Label).text.contains("once you collect the tray") or not (_find(panel, "Coin_other") as Button).button_pressed:
		return "a coin that waits says %s" % (_find(panel, "Mines") as Label).text
	panel._name_it()
	await _frames(2)
	bad = _fits(os)
	if os.box_up() == null or bad != "":
		return "the name of a machine: " + bad
	(os.box_up().find_child("NameField", true, false) as LineEdit).text = "Bertha"
	_press(os, KEY_ENTER)
	if _last(asks, "target_name").get("name") != "Bertha" or _last(asks, "target_name").get("index") != 0:
		return "its name asks %s" % str(asks)
	os.asks.forget()
	panel._pick("slot_1")
	await _frames(2)
	if _find(panel, "NoAnswer") == null or _find(panel, "Tray") != null:
		return "a machine in another VLAN is read"
	panel._pick("slot_2")
	await _frames(2)
	if not (_find(panel, "Tray") as Label).text.contains("Tray full") or _find(panel, "Coins") != null or _fits(os) != "":
		return "a full printer: %s" % _fits(os)
	_hear(os, {"kind": "net_target", "nid": "r1", "ok": false, "why": "PressRoom is not on this computer.", "rows": [], "coins": []})
	await _frames(2)
	if panel._tree.visible or panel._one.visible or not panel._why.text.contains("PressRoom"):
		return "a rack that does not answer still shows its machines"
	view["nodes"][1]["ip"] = "192.168.10.2"
	page.net_seen(view)
	page._pick("s1")
	page._aim()
	asks.clear()
	(_find(panel, "DoPing") as Button).pressed.emit()
	_hear(os, {"kind": "net_ping", "to": "192.168.10.2", "ip": "192.168.10.2", "ok": true, "found": true, "ms": 1})
	await _frames(2)
	if _last(asks, "net_ping").get("to") != "192.168.10.2" or not panel._says.text.begins_with("Reply from 192.168.10.2") or _last(asks, "target_view") != {} or _fits(os) != "":
		return "ping asks %s and says %s. %s" % [str(asks), panel._says.text, _fits(os)]
	view.erase("act")
	page.net_seen(view)
	if page._mode != "map" or not page._rename_button.visible:
		return "the target stays when the server takes it away"
	os.close_window("netmap", true)
	os.asks.forget()
	return ""


# ------------------------------------------------------------------ Server Manager

func _servers(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _serving(os, asks)
	os.large = false
	os.asked.disconnect(ear)
	return bad


## What modules/pc_servers.gd view() sends, with the longest names there can be.
static func srv_view(have: bool, more := {}) -> Dictionary:
	var one := func(id: String, title: String, load: int, why: String) -> Dictionary:
		return {"id": id, "title": title, "load": load, "have": have, "on": have and why == "", "why": why if have else "Not installed"}
	var out := {"kind": "srv", "name": "Den", "most": 4, "load": 3 if have else 0, "room": 60, "used": 27 if have else 0, "folders_most": 6, "files_most": 24,
		"services": [one.call("file", "File Server", 2, ""), one.call("print", "Print Server", 1, ""), one.call("backup", "Backup Server", 2, "Not enough memory")],
		"folders": [], "log": [], "backup": {}}
	if have:
		out["folders"] = [{"id": "f1", "name": "Public", "user": 2, "crew": 1, "n": 24}, {"id": "f2", "name": "W".repeat(20), "user": 0, "crew": 2, "n": 3}]
		out["log"] = [{"t": "Day 1139, 23:59", "who": "W".repeat(28), "text": "Wrote %s in %s" % ["W".repeat(20), "W".repeat(20)]}]
		out["backup"] = {"every": 6, "pcs": [{"at": "m2", "name": "W".repeat(16), "on": true, "ok": false}, {"at": "m3", "name": "Desk", "on": false, "ok": true}],
			"copies": [{"from": "m2", "name": "W".repeat(16), "id": 4, "t": "Day 1139, 23:59", "n": 2}]}
	return out.merged(more, true)


func _serving(os: Object, asks: Array) -> String:
	var state: Dictionary = _Other.sample()
	state["access"] = _access("owner", "boss")
	state["programs"] = ["servers"]
	os.start("hearth", state)
	if os.open_program("servers") != "servers":
		return "Server Manager does not open"
	var win: Object = os.model.win("servers")
	var page: Control = win.page
	await _frames(2)
	page.data_seen(srv_view(false))
	page._tables["services"].select(0)
	page._paint()
	await _frames(2)
	if _fits(os) != "" or page._tools["Install"].disabled or not page._tools["Start"].disabled or not page._tools["New"].disabled:
		return "nothing is installed: " + _fits(os)
	page._tools["Install"].pressed.emit()
	var ask := _last(asks, "srv_install")
	if ask.get("role") != "file":
		return "Install asks for %s" % ask
	os.result(int(ask["rq"]), true, "")
	page.data_seen(srv_view(false, {"job": {"op": "srv_install", "long": 40.0, "left": 40.0}}))
	await _frames(2)
	if not page._work.visible or not page._tools["Install"].disabled or _fits(os) != "":
		return "there is no bar while it installs. " + _fits(os)
	page._halt.pressed.emit()
	ask = _last(asks, "srv_halt")
	if ask.is_empty():
		return "Stop does not stop it"
	os.result(int(ask["rq"]), true, "")
	page.data_seen(srv_view(true))
	for tab: String in ["services", "folders", "backup", "log"]:
		page._tab = tab
		page._paint()
		await _frames(2)
		if _fits(os) != "" or page.status_text() != "3 of 4 memory in use    27 of 60 files on the drive":
			return "%s: %s %s" % [tab, _fits(os), page.status_text()]
	page._tab = "folders"
	page._tables["folders"].select(1)
	page._paint()
	page._tools["Change"].pressed.emit()
	await _frames(2)
	var box: Control = os.box_up()
	if box == null or _fits(os) != "":
		return "the folder's box: " + _fits(os)
	(_find(box, "NameField") as LineEdit).text = "Records"
	(box.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == "OK")[0] as Button).pressed.emit()
	ask = _last(asks, "srv_folder")
	if ask.get("id") != "f2" or ask.get("name") != "Records" or ask.get("user") != 0 or ask.get("crew") != 2:
		return "the folder is sent as %s" % ask
	os.result(int(ask["rq"]), true, "Saved")
	page._tab = "backup"
	page._tables["backup"].select(0)
	page._pick_copy(0)
	page.data_seen({"kind": "srv_files", "from": "m2", "id": 4, "rows": [{"key": "s/One", "name": "One", "folder": "Shared Folder"}, {"key": "f1/Two", "name": "Two", "folder": "Records"}]})
	page._files.select(1)
	page._paint()
	await _frames(2)
	if not page._files.visible or page._tools["CopyHere"].disabled or _fits(os) != "":
		return "the files of a copy: " + _fits(os)
	page._tools["CopyHere"].pressed.emit()
	ask = _last(asks, "srv_restore")
	if ask.get("from") != "m2" or ask.get("id") != 4 or ask.get("file") != "f1/Two" or ask.get("here") != true:
		return "Copy Here asks for %s" % ask
	os.result(int(ask["rq"]), true, "1 file restored")
	page.data_seen({"kind": "srv", "services": "x", "folders": [3], "backup": {"copies": [1], "pcs": 4}, "log": null})   # rubbish does no harm
	await _frames(2)
	return "" if page._list("folders").is_empty() else "it takes anything for a folder"


# ------------------------------------------------------------------ the Log On Server and the firewall

func _firewall(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _firewall_at(os, asks)
		if bad == "":
			bad = await _joining(os, asks)
	os.large = false
	os.asked.disconnect(ear)
	return bad


func _firewall_at(os: Object, asks: Array) -> String:
	var state: Dictionary = _Other.sample()
	state["access"] = _access("owner", "boss")
	state["programs"] = ["servers"]
	os.start("hearth", state)
	if os.open_program("servers") != "servers":
		return "Server Manager does not open"
	var page: Control = os.model.win("servers").page
	page.data_seen(srv_view(true))
	if _find(page, "Tab_users").visible or _find(page, "Tab_fire").visible or page._filter.visible:
		return "Users and Firewall show while both are off"
	var list: Array = [{"from": 30, "to": 40, "service": "files", "allow": false}, {"from": 0, "to": 254, "service": "logon", "allow": true}]
	var more := {"users": [{"name": "WWWWWWWWWWWW", "last": "Day 1139, 23:59", "rights": {"shared": true}}], "users_most": 12, "joined": ["W".repeat(16), "Desk"], "names": ["bob", "WWWWWWWWWWWW"],
		"fire": {"why": "", "name": "W".repeat(16), "own": true, "list": list, "rest": false, "most": 16},
		"log": [{"t": "Day 1, 10:00", "who": "Desk", "text": "Rule 1: files from VLAN 30 to 40 blocked", "k": "block"}, {"t": "Day 1, 10:00", "who": "bob", "text": "Logged on at Desk", "k": "logon"}]}
	page.data_seen(srv_view(true, more))
	for tab: String in ["users", "fire", "log", "services"]:
		(_find(page, "Tab_" + tab) as Button).pressed.emit()
		await _frames(2)
		if page._tab != tab or _fits(os) != "":
			return "%s: %s" % [tab, _fits(os)]
	page._only = "block"
	page._show_log()
	if page._tables["log"]._rows.size() != 1:
		return "the log shows every kind"
	(_find(page, "Tab_users") as Button).pressed.emit()
	asks.clear()
	page._tools["UserAdd"].pressed.emit()
	await _frames(2)
	var box: Control = os.box_up()
	if box == null or _fits(os) != "":
		return "New User: " + _fits(os)
	for row: Array in [["user", "eve"], ["pass", "blue42"], ["again", "blue42"]]:
		(_find(box, "Field_" + row[0]) as LineEdit).text = row[1]
	(_find(box, "Answer0") as Button).pressed.emit()
	var ask := _last(asks, "srv_user_add")
	if ask.get("user") != "eve" or ask.get("pass") != "blue42" or not ask.get("rights") is Dictionary:
		return "a user of the server is sent as %s" % [ask.keys()]
	os.result(int(ask["rq"]), true, "Added")
	(_find(page, "Tab_fire") as Button).pressed.emit()
	page._tables["fire"].select(1)
	page._paint()
	if page._tools["RuleUp"].disabled or not page._tools["RuleDown"].disabled:
		return "the last rule cannot go up"
	page._tools["RuleUp"].pressed.emit()
	ask = _last(asks, "srv_fire")
	if ask.is_empty() or ask["rules"]["list"][0]["to"] != 254 or ask["rules"]["list"][1]["to"] != 40 or ask["rules"]["rest"] != false:
		return "Up sends %s" % ask
	os.result(int(ask["rq"]), true, "Saved")
	page._tools["RuleAdd"].pressed.emit()
	await _frames(2)
	box = os.box_up()
	if box == null or _fits(os) != "":
		return "New Rule: " + _fits(os)
	asks.clear()
	(_find(box, "Vlan_from") as LineEdit).text = "20"
	(_find(box, "Vlan_to") as LineEdit).text = "999"
	(_find(box, "Answer0") as Button).pressed.emit()
	if os.box_up() == null or not asks.is_empty():
		return "VLAN 999 is sent"
	(_find(box, "Vlan_to") as LineEdit).text = ""
	(_find(box, "Answer0") as Button).pressed.emit()
	ask = _last(asks, "srv_fire")
	if ask.is_empty() or ask["rules"]["list"].size() != 3 or ask["rules"]["list"][0] != {"from": 20, "to": 0, "service": "files", "allow": true}:
		return "a new rule is sent as %s" % ask
	os.result(int(ask["rq"]), true, "Saved")
	page._rest.pressed.emit()
	ask = _last(asks, "srv_fire")
	if ask.is_empty() or ask["rules"]["rest"] != true or ask["rules"]["list"].size() != 2:
		return "what no rule names is sent as %s" % ask
	os.result(int(ask["rq"]), true, "Saved")
	(_find(page, "Tab_folders") as Button).pressed.emit()
	page._tables["folders"].select(0)
	page._folder(page._picked())
	await _frames(2)
	box = os.box_up()
	if box == null or _find(box, "One") == null or _find(box, "MayOne") == null or _fits(os) != "":
		return "the rights of one user: " + _fits(os)
	os.shut_box(box)
	page.data_seen({"kind": "srv", "users": 4, "joined": "x", "names": 1, "fire": {"list": [1, "x"], "why": ""}, "log": [2]})   # rubbish does no harm
	for tab: String in ["users", "fire", "log"]:
		(_find(page, "Tab_" + tab) as Button).pressed.emit()
	await _frames(2)
	os.close_window("servers", true)
	return ""


func _joining(os: Object, asks: Array) -> String:
	if os.open_program("pc_users") != "pc_users":
		return "Users does not open"
	var page: Control = os.model.win("pc_users").page
	var said := {"kind": "users", "own": true, "me": "boss", "name": "Den", "others": 1, "visitors": true, "guest": {"on": false, "rights": {}}, "log": [],
		"rows": [{"name": "boss", "owner": true, "last": "", "rights": {}}]}
	_hear(os, said)
	if page._server.visible:
		return "a log on server shows where there is none"
	_hear(os, said.merged({"servers": [{"at": "m2", "name": "W".repeat(16)}], "joined": {"at": "m2", "name": "W".repeat(16), "why": "Not enough memory"}}))
	await _frames(2)
	if not page._server.visible or not page._server_why.visible or _fits(os) != "":
		return "the joined log on server: " + _fits(os)
	os.close_window("pc_users", true)
	if os.open_program("shared") != "shared":
		return "the Shared folder does not open"
	page = os.model.win("shared").page
	_hear(os, {"kind": "shared_list", "put": true, "drop": false, "wipe": true, "most": 12, "long": 4096, "rows": [], "down": [{"name": "W".repeat(16), "why": "The firewall blocks it"}],
		"rights": {"user": 2, "crew": 1, "users": {"bob": 0}}, "names": ["bob", "eve"]})
	await _frames(2)
	if not page._down.visible or not page._rights_button.visible or _fits(os) != "":
		return "a silent server in the Shared folder: " + _fits(os)
	page._rights_button.pressed.emit()
	await _frames(2)
	var box: Control = os.box_up()
	if box == null or _fits(os) != "":
		return "the rights of the Shared folder: " + _fits(os)
	asks.clear()
	(_find(box, "Answer0") as Button).pressed.emit()
	var ask := _last(asks, "shared_rights")
	if ask.get("user") != 2 or ask.get("crew") != 1 or ask.get("users") != {"bob": 0}:
		return "the rights are sent as %s" % ask
	os.result(int(ask["rq"]), true, "Saved")
	os.close_window("shared", true)
	return ""


# ------------------------------------------------------------------ links between places (computer/place_links.gd, modules/net_link.gd)

func _links(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _linking(os, asks)
	os.large = false
	os.asked.disconnect(ear)
	return bad


## What modules/net_link.gd view() sends, with the longest names there can be.
static func link_view(state: String, asked: bool, more := {}, row := {}) -> Dictionary:
	var rows: Array = [{"id": "k1", "state": state, "asked": asked, "down": "", "user": "", "name": "W".repeat(24)}.merged(row, true)] if state != "" else []
	return {"kind": "links", "place": "W".repeat(24), "code": "482 913", "price": 400, "most": 3, "rows": rows, "users": ["wwwwwwwwwwww", "ann"], "here": ""}.merged(more, true)


func _linking(os: Object, asks: Array) -> String:
	var state: Dictionary = _Other.sample()
	os.start("hearth", state)
	if os.can_open("place_links"):
		return "Place Links is there without the server's part"
	state["vpn"] = {"asks": 1}
	os.start("hearth", state)
	if os.open_program("place_links") != "place_links":
		return "Place Links does not open"
	var page: Control = os.model.win("place_links").page
	await _frames(2)
	page.data_seen(link_view("", false))
	await _frames(2)
	if _fits(os) != "" or not page._code.text.contains("482 913") or page._tools["Link"].disabled or page._tools["Accept"].visible or page._tools["End"].visible:
		return "without a link: " + _fits(os)
	page._tools["Link"].pressed.emit()
	await _frames(2)
	for typed: String in ["12", "482 914"]:
		(_find(os.box_up(), "NameField") as LineEdit).text = typed
		(_find(os.box_up(), "NameField") as LineEdit).text_submitted.emit(typed)
		if (_last(asks, "link_ask").is_empty()) != (typed == "12"):
			return "the code '%s' is taken wrong" % typed
	var ask := _last(asks, "link_ask")
	if ask.get("code") != "482914":
		return "the code is sent as %s" % ask
	os.result(int(ask["rq"]), true, "")
	page.data_seen(link_view("", false, {"job": {"op": "link_ask", "long": 5.0, "left": 5.0}}))
	await _frames(2)
	if not page._work.visible or not page._tools["Link"].disabled or _fits(os) != "":
		return "there is no bar while it asks. " + _fits(os)
	page._halt.pressed.emit()
	if _last(asks, "link_halt").is_empty():
		return "Stop does not stop it"
	os.result(int(_last(asks, "link_halt")["rq"]), true, "")
	for one: Array in [["asked", true, ["End"]], ["asked", false, ["Accept", "Refuse"]], ["agreed", true, ["SetUp", "ComeInAs", "End"]], ["agreed", false, ["ComeInAs", "End"]], ["on", true, ["ComeInAs", "Racks", "End"]]]:
		page.data_seen(link_view(one[0], one[1]))
		page._table.select(0)
		page._paint()
		await _frames(2)
		var seen: Array = page._tools.keys().filter(func(id: String) -> bool: return page._tools[id].visible and not ["Link", "NewCode"].has(id)).map(func(id: Variant) -> String: return str(id))
		seen.sort()
		var want: Array = (one[2] as Array).duplicate()
		want.sort()
		if seen != want or _fits(os) != "":
			return "%s shows %s. %s" % [one, seen, _fits(os)]
		if one[0] == "agreed" and bool(one[1]):
			page._tools["SetUp"].pressed.emit()
			await _frames(2)
			if not _last(asks, "link_open").is_empty() or os.box_up() == null or _fits(os) != "":
				return "Set Up does not ask before it is paid. " + _fits(os)
			(_find(os.box_up(), "Answer0") as Button).pressed.emit()
			if _last(asks, "link_open").get("id") != "k1":
				return "Set Up sends %s" % _last(asks, "link_open")
			os.result(int(_last(asks, "link_open")["rq"]), true, "")
	page._tools["ComeInAs"].pressed.emit()
	await _frames(2)
	if os.box_up() == null or _find(os.box_up(), "User") == null or _fits(os) != "":
		return "the user they come in as: " + _fits(os)
	(_find(os.box_up(), "Answer0") as Button).pressed.emit()
	if _last(asks, "link_user").get("user") != "":
		return "nobody is sent as %s" % _last(asks, "link_user")
	os.result(int(_last(asks, "link_user")["rq"]), true, "Saved")
	page._table.select(0)
	page._show_racks()
	if _last(asks, "link_racks").get("id") != "k1":
		return "the racks are not asked for"
	page.data_seen({"kind": "link_racks", "id": "k1", "rows": [{"no": 12, "shelf": 6, "what": "Medium printer", "state": "day", "tray": "$123,456,789"}]})
	await _frames(2)
	if not page._racks.visible or _fits(os) != "":
		return "the racks: " + _fits(os)
	page.data_seen(link_view("on", true, {}, {"down": "%s: the Home Hub has no power" % "W".repeat(24)}))
	await _frames(2)
	if not page._tools["Racks"].disabled or _fits(os) != "":
		return "a link that is down: " + _fits(os)
	os.close_window("place_links", true)
	asks.clear()
	return ""


# ------------------------------------------------------------------ own pages (computer/web_blocks.gd LOOKS, modules/own_pages.gd)

func _ownpages(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _own_look(os, asks)
	os.large = false
	os.asked.disconnect(ear)
	return bad


static func _reads(on: Color, ink: Color) -> bool:
	var a := on.srgb_to_linear().get_luminance()
	var b := ink.srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05) >= 4.5


func _own_look(os: Object, asks: Array) -> String:
	os.start("pressroom", _web_state({"on": true, "via": "hub"}))
	os.open_program("browser")
	await _frames(3)
	var page: Control = os.model.win("browser").page
	var looks: Dictionary = page._drawer.LOOKS
	for id: String in looks:
		var look: Dictionary = looks[id]
		if not _reads(look["band"], look["title"]) or not ["ink", "dim", "link", "seen"].all(func(key: String) -> bool: return _reads(look["paper"], look[key])):
			return "the look %s cannot be read" % id
		var rows: Array = [{"b": "head", "text": LONG}, {"b": "text", "text": LONG}, {"b": "row", "text": LONG, "go": "help.bkh"},
			{"b": "row", "text": LONG, "sub": LONG, "do": [{"text": "Delete", "ask": "Delete this answer?", "op": "web_own_unpost", "data": {"host": "x", "thread": 1, "post": 3}}]},
			{"b": "form", "fields": [{"id": "title", "label": "Title", "most": 30}, {"id": "text", "label": "Text", "most": 300, "long": true}], "do": {"text": "Post", "ask": "", "op": "web_own_post", "data": {"host": "x", "thread": 0}}}]
		await _serve(os, asks, page, [{"b": "look", "look": id, "title": LONG, "by": "A gang in Brookhatten", "rows": rows}])
		if _find(page._scroll, "Page") == null or _fits(os) != "" or page._scroll.get_child(0).size.x > page._scroll.size.x + 1.0:
			return "a page in the look %s: %s, %s wide" % [id, _fits(os), page._scroll.get_child(0).size.x]
		page.reload()
	await _serve(os, asks, page, [{"b": "form", "fields": [{"id": "host", "label": "Address (.bkh)", "value": "joes", "most": 16}, {"id": "look", "label": "Look", "pick": [["plain", "Plain"], ["night", "Night"]], "value": "night"},
		{"id": "text", "label": "", "value": "Hello", "most": 6, "long": true}], "do": {"text": "Save", "ask": "", "op": "web_own_set", "data": {"at": "m1.page"}}}])
	var much := page._scroll.find_child("F_text", true, false) as TextEdit
	if much == null or much.text != "Hello" or (page._scroll.find_child("F_host", true, false) as LineEdit).max_length != 16:
		return "a form does not show what is there"
	much.text = "Hello there"
	much.text_changed.emit()
	if not (page._scroll.find_child("Count_text", true, false) as Label).text.contains("too long"):
		return "nobody says that a text is too long"
	page._scroll.find_children("*Act*", "Button", true, false)[0].pressed.emit()
	var ask := _last(asks, "web_own_set")
	if ask.get("at") != "m1.page" or ask.get("host") != "joes" or ask.get("look") != "night" or ask.get("text") != "Hello there":
		return "the form sends %s" % ask
	os.result(int(ask["rq"]), true, "Saved")
	page._process(1.0)
	if page._want == "":
		return "after Save the page is not asked for again"
	os.close_window("browser", true)
	asks.clear()
	return ""


# ------------------------------------------------------------------ F2.8 wave 2: the look of the sites (computer/site_looks.gd)

func _sitelooks(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _site_pages(os, asks)
	os.large = false
	os.asked.disconnect(ear)
	return bad


func _serve_look(os: Object, asks: Array, page: Control, blocks: Array, look: String) -> void:
	page._asked_at = -10.0
	await _frames(2)
	var ask := _last(asks, "web")
	_hear(os, {"kind": "web", "win": ask["win"], "addr": ask["addr"], "ok": true, "title": "Page of a site", "blocks": blocks, "site": look})
	os.result(int(ask["rq"]), true, "")
	await _frames(3)


func _site_pages(os: Object, asks: Array) -> String:
	var Looks: GDScript = load(_file(os, "site_looks.gd"))
	for id: String in Looks.LOOKS:
		var look: Dictionary = Looks.inks(id)
		for key: String in ["ink", "dim", "link", "seen", "good", "bad"]:
			if not _reads(look["page"], look[key]) or not _reads(look["stripe"], look[key]):
				return "in the look %s the %s words cannot be read" % [id, key]
		if not _reads(look["second"], look["ink"]) or (String(look["name"]) != "" and not _reads(look["mast"], look["head"])):
			return "in the look %s a tab, a heading or the masthead cannot be read" % id
	if Looks.open_one([{"go": "bank.bkh"}, {"go": "bank.bkh/bills"}], "bank.bkh/bills/x") != 1 or Looks.open_one([{"go": "bank.bkh"}], "bank.bkhx") != -1:
		return "the wrong tab is open"
	os.start("pressroom", _web_state({"on": true, "via": "hub"}))
	os.open_program("browser")
	await _frames(3)
	var page: Control = os.model.win("browser").page
	await _serve(os, asks, page, BLOCKS)
	if _find(page._scroll, "Site") != null or page._look != "":
		return "a page the server sent no look for is drawn in one"
	var menu_rows := {"b": "tiles", "rows": [{"text": "Overview", "go": "x.bkh"}, {"text": LONG, "go": "x.bkh/bills"}, {"text": "Vault", "go": "x.bkh/vault"}]}
	var rows: Array = [menu_rows, {"b": "head", "text": LONG}, {"b": "row", "text": "Second", "sub": "The second line", "right": "$1,234,567", "big": true},
		{"b": "row", "text": "Moved", "right": "$1.00  +2.0%", "good": 1}, {"b": "form", "fields": [{"id": "find", "label": "Search HOOD.Net"}], "do": {"text": "Search", "find": "find.bkh/search/"}}] + BLOCKS
	for id: String in Looks.LOOKS:
		for zoom: float in [1.0, 1.5]:
			page._drawer.zoom = zoom
			page.go("x.bkh/bills/" + LONG.left(20))
			if page.status_text() != "Contacting x.bkh..." and page._looked:
				return "while a page comes the status bar says %s" % page.status_text()
			await _serve_look(os, asks, page, rows, id)
			var site := _find(page._scroll, "Site")
			if site == null or page._look != id or _fits(os) != "" or page._scroll.get_child(0).size.x > page._scroll.size.x + 1.0:
				return "the look %s at %s: %s, %s wide" % [id, zoom, _fits(os), page._scroll.get_child(0).size.x]
			if (_find(site, "Mast") != null) != (String(Looks.LOOKS[id]["name"]) != ""):
				return "the look %s has the wrong masthead" % id
			var menu := String(Looks.LOOKS[id]["menu"])
			var tabs := _find(site, "Tabs")
			if menu == "tabs" and (tabs == null or tabs.get_children().filter(func(t: Node) -> bool: return bool(t.get_meta(&"open", false))).size() != 1):
				return "in the look %s not one tab is open" % id
			var left := _find(site, "LeftMenu")
			if menu == "left" and (left == null or _find(left, "Open") == null):
				return "the look %s has no menu at the left that shows the open page" % id
			if (id != "dark") != (_find(site, "Crumbs") != null):
				return "the look %s has the wrong breadcrumb" % id
			var labels: Array = site.find_children("*", "Label", true, false)
			for want: Array in [["The second line", 15], ["$1,234,567", 22]]:
				var hit: Array = labels.filter(func(l: Node) -> bool: return (l as Label).text == want[0])
				if hit.is_empty() or (hit[0] as Label).get_theme_font_size(&"font_size") < os.fs(int(want[1])):
					return "in the look %s '%s' is not %d or more" % [id, want[0], want[1]]
			if id == "exchange" and labels.filter(func(l: Node) -> bool: return (l as Label).text.ends_with("  UP")).is_empty():
				return "on the Exchange a rise is told by colour alone"
	page._drawer.zoom = 1.0
	page.go("y.bkh")
	await _serve(os, asks, page, BLOCKS)
	if _find(page._scroll, "Site") != null or page._look != "" or not (page._scroll.get_parent() as Control).has_meta(&"looked"):
		return "after a page with a look, one without is not drawn as before"
	os.close_window("browser", true)
	asks.clear()
	return ""


# ------------------------------------------------------------------ herald_online (row 16): the Herald's site

const HERALD_FILES := ["computer/site_looks.gd", "computer/web_blocks.gd", "computer/browser.gd", "hood_rp_server/modules/herald_online.gd"]
const HERALD_NAV := {"b": "tiles", "rows": [{"text": "Front Page", "go": "herald.bkh"}, {"text": "Police beat", "go": "herald.bkh/section/police"},
	{"text": "Small Ads", "go": "herald.bkh/smallads"}, {"text": "Archive", "go": "herald.bkh/archive"}, {"text": "Place an advert", "go": "herald.bkh/advert"},
	{"text": "Subscribe", "go": "herald.bkh/subscribe"}]}
const HERALD_RAIL := {"b": "rail", "rows": [{"b": "head", "text": "Weather"}, {"b": "text", "text": "Wet again.", "dim": false},
	{"b": "head", "text": "Share prices"}, {"b": "row", "text": "BRRT", "sub": "$4.20 (+1.5%)", "right": "", "go": "", "do": [], "good": 0}]}


func _herald(os: Object) -> String:
	var asks: Array = []
	var ear := func(op: String, data: Dictionary) -> void: asks.append([op, data])
	os.asked.connect(ear)
	var bad := ""
	for large: bool in [false, true]:
		os.large = large
		if bad == "":
			bad = await _herald_pages(os, asks)
		if bad == "":
			bad = await _herald_advert(os, asks)
	os.large = false
	os.asked.disconnect(ear)
	return bad


## The page Place an advert as the server sends it (modules/herald_online.gd _advert_page): the form with what was written, the
## advert as it prints, the button that pays. And where a story's page says you are, and the nameplate's own words.
func _herald_advert(os: Object, asks: Array) -> String:
	os.start("pressroom", _web_state({"on": true, "via": "hub"}))
	os.open_program("browser")
	await _frames(3)
	var page: Control = os.model.win("browser").page
	await _serve(os, asks, page, BLOCKS)
	var write: Array = [HERALD_NAV.merged({"here": "Place an advert"}), {"b": "head", "text": "Place an advert"},
		{"b": "text", "text": "A paid advert costs $100. You see it as it prints before you pay."},
		{"b": "form", "fields": [{"id": "title", "label": "Title", "value": "Bicycles mended", "most": 40}, {"id": "text", "label": "Text", "value": LONG.left(80), "most": 160, "long": true},
			{"id": "sign", "label": "Signed", "pick": [["none", "No name"], ["name", "My name"], ["pen", "Pen name"]], "value": "pen"},
			{"id": "pen", "label": "Pen name, if you sign with one", "value": "Night Owl", "most": 24}],
			"do": {"text": "Place it, $100", "op": "web_advert", "data": {"step": "see"}}},
		{"b": "head", "text": "Your adverts at the Herald"}, {"b": "row", "text": "Rooms to let", "sub": "Paid for by Night Owl", "right": "Waits for room", "go": "", "do": [], "good": 0}]
	var shown: Array = [HERALD_NAV.merged({"here": "Place an advert"}), {"b": "head", "text": "This is how it prints"},
		{"b": "article", "label": "PAID ADVERT", "head": "Bicycles mended", "by": "Paid for by Night Owl", "big": false, "size": 20, "body": [LONG.left(80)]},
		{"b": "row", "text": "Nothing is paid yet.", "sub": "Paid from your pocket, or with the wallet you have switched on.", "right": "", "go": "", "good": 0, "do": [
			{"text": "Pay $100", "op": "web_advert", "data": {"step": "pay"}}, {"text": "Change it", "op": "web_advert", "data": {"step": "change"}}]}]
	for zoom: float in [1.5, 1.0]:
		page._drawer.zoom = zoom
		for blocks: Array in [write, shown]:
			page.go("herald.bkh/advert")
			await _serve_look(os, asks, page, blocks, "herald")
			if _fits(os) != "" or page._scroll.get_child(0).size.x > page._scroll.size.x + 1.0:
				return "Place an advert at %s: %s, %s wide" % [zoom, _fits(os), page._scroll.get_child(0).size.x]
	page.go("herald.bkh/advert")
	await _serve_look(os, asks, page, write, "herald")
	for field: String in ["F_title", "F_text", "P_sign", "F_pen"]:
		if _find(page._scroll, field) == null:
			return "the advert's form has no %s" % field
	asks.clear()
	var place := _button_of(page, "Place it, $100")
	if place == null:
		return "no button says what an advert costs"
	place.pressed.emit()
	var ask := _last(asks, "web_advert")
	if ask.get("step") != "see" or ask.get("title") != "Bicycles mended" or ask.get("sign") != "pen" or ask.get("pen") != "Night Owl" or str(ask.get("text", "")) == "":
		return "the advert's form sends %s" % ask
	os.result(int(ask["rq"]), true, "Nothing is paid yet.")
	page._process(1.0)
	if page._want != "herald.bkh/advert":
		return "after writing, the advert is not shown as it prints"
	await _serve_look(os, asks, page, shown, "herald")
	var pay := _button_of(page, "Pay $100")
	if pay == null or _button_of(page, "Change it") == null or _find(page._scroll, "Form") != null:
		return "the advert as it prints has no button to pay or to change it"
	pay.pressed.emit()
	pay.pressed.emit()
	var sent := asks.filter(func(one: Array) -> bool: return one[0] == "web_advert" and (one[1] as Dictionary).get("step") == "pay")
	if sent.size() != 1:
		return "two presses on Pay sent %d payments" % sent.size()
	os.result(int(sent[0][1]["rq"]), true, "The editor reads it first.")
	page._process(1.0)
	await _serve_look(os, asks, page, write, "herald")
	# a story says its headline, not its number; the nameplate says what the server said, and its own words without
	page.go("herald.bkh/story/d41.1")
	page._asked_at = -10.0
	await _frames(2)
	var story := _last(asks, "web")
	_hear(os, {"kind": "web", "win": story["win"], "addr": story["addr"], "ok": true, "title": "The Brookhatten Herald", "site": "herald",
		"banner": {"line": "Brookhatten's weekly paper", "foot": "A new one every city week."}, "blocks": [HERALD_NAV.merged({"here": "Save-Rite robbed again"}), {"b": "text", "text": "Police beat", "dim": true}]})
	os.result(int(story["rq"]), true, "")
	await _frames(3)
	var labels: Array = page._scroll.find_children("*", "Label", true, false).map(func(l: Node) -> String: return (l as Label).text)
	if not labels.has("Save-Rite robbed again") or labels.has("Story") or not labels.has("Brookhatten's weekly paper") or not labels.has("A new one every city week."):
		return "a story's page says it is %s" % str(labels.slice(0, 12))
	page.go("herald.bkh/archive")
	await _serve_look(os, asks, page, [HERALD_NAV], "herald")
	labels = page._scroll.find_children("*", "Label", true, false).map(func(l: Node) -> String: return (l as Label).text)
	if labels.has("Brookhatten's weekly paper") or not labels.has("Brookhatten's own paper"):
		return "the last page's nameplate stays on the next"
	os.close_window("browser", true)
	asks.clear()
	return ""


func _button_of(page: Control, words: String) -> Button:
	for b: Node in page._scroll.find_children("*", "Button", true, false):
		if (b as Button).text == words:
			return b as Button
	return null


func _herald_pages(os: Object, asks: Array) -> String:
	os.start("pressroom", _web_state({"on": true, "via": "hub"}))
	os.open_program("browser")
	await _frames(3)
	var page: Control = os.model.win("browser").page
	# The browser asks for its start page as it opens, and one window has one page ask at a time (os_asks.gd begin): answer
	# it first, or the Herald's ask is never sent and the start page's ask is answered in its place.
	await _serve(os, asks, page, BLOCKS)
	if page._addr != "start.bkh" or page._want != "":
		return "the start page did not open before the Herald: %s" % page._addr
	var lead := {"b": "article", "label": "Front page", "kicker": "", "head": LONG.left(40), "deck": "A short deck under the head", "by": "By the Herald's count",
		"big": true, "size": 30, "body": ["Robbers took the till."]}
	var front: Array = [HERALD_NAV, {"b": "text", "text": "No. 214   2026-12-17   Price $2", "dim": true}, {"b": "mast", "text": "EXTRA", "red": true}, lead,
		{"b": "row", "text": "Read more", "sub": "", "right": "", "go": "herald.bkh/story/d214.1", "do": [], "good": 0}, {"b": "head", "text": "More headlines"},
		{"b": "row", "text": LONG.left(50), "sub": "Police beat, " + LONG.left(30), "right": "", "go": "herald.bkh/story/d214.2", "do": [], "good": 0},
		{"b": "note", "text": "The rest of this article is for Herald Online readers."}, HERALD_RAIL]
	var ads: Array = [HERALD_NAV, {"b": "head", "text": "Small Ads"}, {"b": "note", "text": "Box replies are made at any Herald counter. There is no reply form here."},
		{"b": "article", "label": "", "head": "FOR SALE", "by": "", "big": false, "size": 15, "body": ["Blue bicycle, fair price. Box 14."]}]
	var sub: Array = [HERALD_NAV, {"b": "head", "text": "Subscribe"}, {"b": "row", "text": "Herald Online", "sub": "$20 a week", "right": "Not ticked", "go": "",
		"do": [{"text": "Subscribe for a week", "ask": "Pay $20 for a week of Herald Online?", "op": "web_buy", "data": {"id": "herald_online"}}], "good": 0}]
	for zoom: float in [1.0, 1.5]:
		page._drawer.zoom = zoom
		page.go("herald.bkh")
		await _serve_look(os, asks, page, front, "herald")
		var site := _find(page._scroll, "Site")
		if page._addr != "herald.bkh" or site == null or page._look != "herald" or _fits(os) != "" or page._scroll.get_child_count() == 0 \
				or page._scroll.get_child(0).size.x > page._scroll.size.x + 1.0:
			return "the Herald's front at %s (%s open): %s, %s wide" % [zoom, page._addr, _fits(os),
				page._scroll.get_child(0).size.x if page._scroll.get_child_count() > 0 else -1.0]
		var left := _find(site, "LeftMenu")
		if left == null or _find(left, "Open") == null or (_find(left, "Open") as Label).text != "Front Page":
			return "the Herald's sections are not at the left with Front Page open"
		var rail := _find(site, "Rail")
		var centre := _find(site, "WithRail")
		if rail == null or centre == null or rail.get_global_rect().position.x < centre.get_child(0).get_global_rect().end.x - 1.0 \
				or rail.find_children("*", "Label", true, false).filter(func(l: Node) -> bool: return (l as Label).text == "Wet again.").is_empty():
			return "the weather and the prices are not in a rail at the right"
		var head := _find(site, "ArticleHead") as Label
		if head == null or head.get_theme_font_size(&"font_size") < os.fs(int(30 * zoom)) or _find(site, "Deck") == null:
			return "the lead is not in its banner size with its deck"
		if _find(site, "Mast") == null or _find(site, "Foot") == null:
			return "the Herald has no nameplate or no footer"
	page._drawer.zoom = 1.0
	for one: Array in [["herald.bkh/smallads", ads, "FOR SALE"], ["herald.bkh/subscribe", sub, "Not ticked"]]:
		page.go(one[0])
		await _serve_look(os, asks, page, one[1], "herald")
		var labels: Array = page._scroll.find_children("*", "Label", true, false).map(func(l: Node) -> String: return (l as Label).text)
		if not labels.has(one[2]) or _find(page._scroll, "Rail") != null or _fits(os) != "":
			return "the page %s is not drawn as sent: %s" % [one[0], _fits(os)]
	if page._scroll.find_children("Act", "Button", true, false).is_empty():
		return "the subscribe page has no button"
	page.go("y.bkh")
	await _serve(os, asks, page, [HERALD_RAIL])
	if _find(page._scroll, "Site") != null or _find(page._scroll, "Rail") != null \
			or page._scroll.find_children("*", "Label", true, false).filter(func(l: Node) -> bool: return (l as Label).text == "Wet again.").is_empty():
		return "a rail without the look is not drawn in the page"
	os.close_window("browser", true)
	asks.clear()
	return ""
