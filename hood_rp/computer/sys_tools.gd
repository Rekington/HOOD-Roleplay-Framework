extends VBoxContainer
## HOOD 2000: System Information, Task Manager and Disk Tools. What they show comes from one record (os.hardware()), the
## open windows and what the server sent; the rest is theatre and says so. MIT License, Copyright (c) 2026 Rekington.
## Design 3.15 to 3.17.

const NODES := [["summary", "System Summary"], ["memory", "Memory"], ["network", "Network"], ["drivers", "Drivers"], ["tasks", "Running Tasks"],
	["programs", "Loaded Programs"], ["services", "Services"], ["startup", "Startup Programs"]]
const SYSTEM_TASKS := [["hood.exe", 11240], ["spooler.exe", 3180], ["netd.exe", 4420], ["kbd.exe", 1060]]
const SAMPLES := 60
const MAP := Vector2i(40, 12)
const MAP_INKS := {"free": Color("ffffff"), "used": Color("4a7fbd"), "messy": Color("c2402f")}

var page := ""
var _os
var _tab := ""
var _body: Control
var _table
var _graphs := {}              # "cpu" or "mem" -> Graph
var _lines: Label
var _wait := 0.0
var _busy_until := 0           # a spike of the processor
var _load := 3.0
var _seen := 0                 # how many windows were open
var _map: Array = []           # kinds, MAP.x * MAP.y
var _map_view: Control
var _bar: ProgressBar
var _work := {}                # {left, long, done: Callable, text}
var _said := ""


## A green line on black, 60 samples.
class Graph extends Control:
	var samples: Array = []
	var ink := Color("6fc378")

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("0a0a0a"))
		for i: int in range(1, 12):
			draw_rect(Rect2(floorf(size.x * i / 12.0), 0, 1, size.y), Color("12401c"))
		for i: int in range(1, 6):
			draw_rect(Rect2(0, floorf(size.y * i / 6.0), size.x, 1), Color("12401c"))
		for i: int in range(1, samples.size()):
			draw_line(_at(i - 1), _at(i), ink, 1.0)

	func _at(i: int) -> Vector2:
		return Vector2(size.x * (SAMPLES - samples.size() + i) / float(SAMPLES - 1), size.y - 2.0 - (size.y - 4.0) * clampf(float(samples[i]) / 100.0, 0.0, 1.0))


class Cells extends Control:
	var page

	func _draw() -> void:
		var step := (size / Vector2(page.MAP)).floor()
		for i: int in page._map.size():
			draw_rect(Rect2(Vector2(i % page.MAP.x, i / page.MAP.x) * step, step - Vector2.ONE), page.MAP_INKS[page._map[i]])


## How full a disk is, as a pie.
class Pie extends Control:
	var part := 0.0
	var ink := Color.BLUE

	func _draw() -> void:
		var mid := size * 0.5
		var wide := minf(mid.x, mid.y) - 2.0
		draw_circle(mid + Vector2(2, 2), wide, Color(0, 0, 0, 0.3))
		draw_circle(mid, wide, Color("c44fa0"))
		if part > 0.0:
			var points := PackedVector2Array([mid])
			for i: int in 33:
				points.append(mid + Vector2.from_angle(-PI * 0.5 + TAU * minf(part, 0.999) * i / 32.0) * wide)
			draw_colored_polygon(points, ink)
		draw_arc(mid, wide, 0, TAU, 48, Color("1c1a18"), 1.0)


func setup(os, page_id: String) -> void:
	_os = os
	page = page_id
	add_theme_constant_override(&"separation", 4)
	if page == "sysinfo":
		var halves := HBoxContainer.new()
		halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
		add_child(halves)
		var tree: Control = os.tree(NODES.map(func(row: Array) -> Dictionary: return {"id": row[0], "text": row[1]}), func(id: String) -> void:
			_tab = id
			_show_info())
		tree.custom_minimum_size.x = 190.0 * (1.2 if os.large else 1.0)
		halves.add_child(tree)
		_table = os.table([{"title": "Item", "wide": 1.0}, {"title": "Value", "wide": 1.6}], false, "")
		_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		halves.add_child(_table)
		_tab = "summary"
		tree.call(&"pick", "summary")
		_show_info()
		return
	_body = VBoxContainer.new()
	_body.name = "Body"
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override(&"separation", 6)
	add_child(_body)
	if page == "taskman":
		_show_tasks("apps")
	else:
		_show_disk("drive")


func fill_toolbar(box: HBoxContainer) -> void:
	if page == "taskman":
		box.add_child(_os.tabs([["apps", "Applications"], ["processes", "Processes"], ["performance", "Performance"]], "apps", _show_tasks))
	elif page == "disktools":
		box.add_child(_os.tabs([["drive", "Drive"], ["cleanup", "Cleanup"], ["defrag", "Defragment"], ["check", "Check"]], "drive", _show_disk))


func refresh(_state: Dictionary) -> void:
	if page == "sysinfo":
		_show_info()


func status_text() -> String:
	var has: Dictionary = _os.hardware()
	if page == "taskman":
		return "Processes: %d    CPU: %d%%    Mem: %d MB of %d MB" % [_os.model.opened.size() + SYSTEM_TASKS.size(), int(_load), has["ram_used"], has["ram"]]
	return _said if page == "disktools" else "HOOD-586 at 233 MHz"


func _clear() -> void:
	_work = {}
	_bar = null
	_table = null
	_graphs = {}
	for old: Node in _body.get_children():
		_body.remove_child(old)
		old.queue_free()


func _row(parent: Control) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 8)
	parent.add_child(line)
	return line


# ------------------------------------------------------------------ System Information

func _show_info() -> void:
	_table.set_rows(info(_tab))


func info(what: String) -> Array:
	var has: Dictionary = _os.hardware()
	var net: Variant = _os.state.get("net")
	match what:
		"summary":
			var edition: Dictionary = _os.DEVICES[_os.device]
			return [["System", edition["os"]], ["Edition", edition["about"]], ["Version", "2.0 (build 2000)"], ["Place", String(_os.state.get("home", ""))],
				["Processor", "HOOD-586 at 233 MHz"], ["Memory", "%d MB" % has["ram"]], ["Free memory", "%d MB" % (has["ram"] - has["ram_used"])],
				["Disk C:", "%d MB, %d MB free" % [has["disk"], has["disk"] - has["disk_used"]]],
				["Disk D:", "%d MB, %d MB free" % [_os.files.disk_mb(), maxi(_os.files.disk_mb() - _os.files.used(), 0)]], ["Time zone", "Brookhatten (city time)"]]
		"memory":
			return _in_case() + [["Taken by the system", "%d MB" % _os.registry.SYSTEM_RAM],
				["Taken by programs", "%d MB" % (has["ram_used"] - _os.registry.SYSTEM_RAM)], ["Free", "%d MB" % (has["ram"] - has["ram_used"])]]
		"network":
			var second: Array = [["Expansion card 2", "Unknown device"]] if _os.state.has("slot2") else []
			if not net is Dictionary:
				return [["Network card", "Not fitted"]] + second
			return second + [["Network card", "HOOD Ethernet, one port"], ["State", "Online" if bool(net.get("online", false)) else "Offline"], ["Says", str(net.get("text", ""))]]
		"drivers":
			return [["HOODDISK", "Running"], ["HOODNET", "Running" if net is Dictionary else "Stopped"], ["HOODKBD", "Running"], ["HOODUSB", "Running"], ["PRINTSPL", "Running"]]
		"tasks":
			return _os.model.opened.map(func(id: String) -> Array:
				var w = _os.model.win(id)
				return [w.title, "%d KB, %s" % [int(_os.registry.row(w.program)["ram_mb"]) * 1024, "not responding" if w.hung else "running"]])
		"programs":
			return _os.all_programs().map(func(id: String) -> Array:
				var row: Dictionary = _os.registry.row(id)
				return [row["title"], "%d MB" % row["disk_mb"] if int(row["disk_mb"]) > 0 else "Part of the system"])
		"services":
			return [["Desktop", "Running, automatic"], ["Printer Spooler", "Running, automatic"], ["Network Monitor", "Running, automatic" if net is Dictionary else "Stopped, manual"], ["City Clock", "Running, automatic"]]
	var first: Array = (_os.store.machine["start"] as Array).filter(func(id: String) -> bool: return _os.registry.has(id))
	return first.map(func(id: String) -> Array: return [_os.registry.row(id)["title"], "Opens at log on"]) if not first.is_empty() else [["None", "Right click an icon: Open at Log On"]]


# ------------------------------------------------------------------ Task Manager

func _show_tasks(tab: String) -> void:
	_clear()
	_tab = tab
	if tab == "apps":
		_table = _os.table([{"title": "Task", "wide": 2.0}, {"title": "State", "wide": 1.0}], true, "No programs are open")
		_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_body.add_child(_table)
		var line := _row(_body)
		line.alignment = BoxContainer.ALIGNMENT_END
		for row: Array in [["End Task", _end], ["Switch To", _switch], ["New Task...", func() -> void: _os.bar.run_box()]]:
			var b: Button = _os.button(row[0], row[1], Vector2(100, 30))
			b.name = String(row[0]).replace(" ", "").replace(".", "")
			line.add_child(b)
	elif tab == "processes":
		_table = _os.table([{"title": "Image Name", "wide": 2.0}, {"title": "CPU", "wide": 0.6, "right": true}, {"title": "Mem Usage", "wide": 1.0, "right": true}], false, "")
		_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_body.add_child(_table)
	else:
		for row: Array in [["cpu", "CPU Usage"], ["mem", "Memory Usage"]]:
			var g: Control = _os.group(row[1])
			g.size_flags_vertical = Control.SIZE_EXPAND_FILL
			var graph := Graph.new()
			graph.custom_minimum_size.y = 80
			graph.samples = [_load if row[0] == "cpu" else _memory()]
			if row[0] == "mem":
				graph.ink = Color("f7d56a")
			_graphs[row[0]] = graph
			g.add_child(graph)
			_body.add_child(g)
		_lines = _os.label("", 15, _os.TEXT)
		_body.add_child(_lines)
	_fill_tasks()


func _memory() -> float:
	var has: Dictionary = _os.hardware()
	return 100.0 * has["ram_used"] / has["ram"]


func _fill_tasks() -> void:
	var has: Dictionary = _os.hardware()
	if _tab == "apps":
		_table.set_rows(_os.model.opened.map(func(id: String) -> Array:
			return [_os.model.win(id).title, "Not Responding" if _os.model.win(id).hung else "Running"]))
	elif _tab == "processes":
		var rows: Array = SYSTEM_TASKS.map(func(row: Array) -> Array: return [row[0], "00", "%s K" % row[1]])
		for id: String in _os.model.opened:
			var w = _os.model.win(id)
			rows.append([w.program.left(12) + ".exe", "%02d" % (5 if w == _os.front() else 0), "%d K" % (int(_os.registry.row(w.program)["ram_mb"]) * 1024)])
		rows.append(["Idle", "%02d" % int(100 - _load), "16 K"])
		_table.set_rows(rows)
	else:
		_lines.text = "Memory: %d MB, free: %d MB\nVirtual memory: Disabled" % [has["ram"], has["ram"] - has["ram_used"]]
	_os.write_status()


func _picked() -> String:
	var on: int = _table.selected
	return String(_os.model.opened[on]) if on >= 0 and on < _os.model.opened.size() else ""


func _end() -> void:
	var id := _picked()
	if id != "":
		_os.close_window(id)
		if is_inside_tree() and _os.model.win(id) == null:
			_fill_tasks()


func _switch() -> void:
	if _picked() != "":
		_os.show_window(_picked())


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if not _work.is_empty():
		_step(delta)
	if page != "taskman":
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 1.0
	if _os.model.opened.size() != _seen:
		_seen = _os.model.opened.size()
		_busy_until = Time.get_ticks_msec() + 2000
	_load = minf(3.0 + 5.0 * _seen + randf() * 4.0 + (20.0 if Time.get_ticks_msec() < _busy_until else 0.0), 100.0)
	for key: String in _graphs:
		_graphs[key].samples.append(_load if key == "cpu" else _memory())
		if _graphs[key].samples.size() > SAMPLES:
			_graphs[key].samples.pop_front()
		_graphs[key].queue_redraw()
	_fill_tasks()


## Every socket of the case, as hardware.gd has it.
func _in_case() -> Array:
	var parts: Variant = _os.state["hw"].get("parts") if _os.state.get("hw") is Dictionary else null
	if not parts is Dictionary:
		return [["Memory socket 1", "32 MB, in use"], ["Memory socket 2", "32 MB, in use"]]
	var Case: GDScript = load((get_script() as Script).resource_path.get_base_dir().path_join("hardware.gd"))
	var out: Array = []
	for kind: String in ["ram", "bay", "slot"]:
		for i: int in (parts.get(kind, []) as Array).size():
			var id := str(parts[kind][i])
			out.append([String(Case.SOCKETS[kind]) % Case.slot_number(kind, i), Case.PARTS[id][0] if Case.PARTS.has(id) else (ItemDB.display_name(StringName(id)) if id != "" else "Empty")])
	return out


# ------------------------------------------------------------------ Disk Tools

func _show_disk(tab: String) -> void:
	_clear()
	_tab = tab
	var has: Dictionary = _os.hardware()
	var d: int = maxi(_os.files.disk_mb(), _os.files.used())   # more may lie there than this computer has room for
	_said = "C: %d MB free    D: %d MB free" % [has["disk"] - has["disk_used"], d - _os.files.used()]
	match tab:
		"drive":
			for row: Array in [["HOOD (C:)", has["disk"], has["disk_used"], "Programs"], ["My Documents (D:)", d, _os.files.used(), "Your files, the Recycle Bin too"]]:
				var g: Control = _os.group(row[0])
				_body.add_child(g)
				var line := _row(g)
				var pie := Pie.new()
				pie.custom_minimum_size = Vector2(104, 104)
				pie.part = float(row[2]) / row[1]
				pie.ink = _os.look["select"]
				line.add_child(pie)
				line.add_child(_os.label("Capacity: %d MB\nUsed: %d MB\nFree: %d MB\nFile system: HFS\n%s" % [row[1], row[2], row[1] - row[2], row[3]], 15, _os.TEXT))
		"cleanup":
			var old := {"bin": _os.files.megabytes("bin")}
			_body.add_child(_os.label("These files can go:", 15, _os.TEXT))
			var tick: Button = _os.check("Recycle Bin, %d MB" % old["bin"], Callable(), Vector2(300, 24))
			tick.name = "Bin"
			_os.tick(tick, true)
			tick.pressed.connect(func() -> void: _os.tick(tick, not bool(tick.get(&"on"))))
			_body.add_child(tick)
			_body.add_child(_button("Clean Up", func() -> void:
				if bool(tick.get(&"on")):
					_os.ask_empty_bin()))
		"defrag":
			_map = scattered(_os.hardware()["disk_used"], _os.files.nodes.size())
			_map_view = Cells.new()
			_map_view.name = "Map"
			_map_view.page = self
			_map_view.custom_minimum_size = Vector2(0, 150)
			_map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_body.add_child(_map_view)
			_body.add_child(_os.label("Blue: in order. Red: in pieces. White: free.", 15, _os.TEXT))
			_progress()
			_body.add_child(_button("Defragment", func() -> void: _begin(20.0, "Putting the pieces together", "The disk is in order")))
		"check":
			_body.add_child(_os.label("Looks for damaged places on both disks.", 15, _os.TEXT))
			_progress()
			_body.add_child(_button("Scan for errors", func() -> void: _begin(6.0, "Scanning", "No errors found")))
	_os.write_status()


func _button(text: String, work: Callable) -> Button:
	var b: Button = _os.button(text, work, Vector2(150, 32))
	b.name = "Work"
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return b


func _progress() -> void:
	_bar = _os.progress(Vector2(300, 20))
	_bar.max_value = 100.0
	_body.add_child(_bar)


## The map of the disk: full cells in pieces, as scattered as there were files made. The same for the same numbers. Pure.
static func scattered(used: int, files: int) -> Array:
	var dice := RandomNumberGenerator.new()
	dice.seed = used * 1000 + files
	var full := clampi(int(MAP.x * MAP.y * used / 320.0), 0, MAP.x * MAP.y)
	var out: Array = []
	out.resize(MAP.x * MAP.y)
	out.fill("free")
	var loose := clampi(20 + files * 2, 20, full / 2)
	for i: int in full - loose:
		out[i] = "used"
	for i: int in loose:
		out[dice.randi_range(0, out.size() - 1)] = "messy"
	return out


func _begin(long: float, text: String, after: String) -> void:
	if _work.is_empty():
		_work = {"left": long, "long": long, "text": text, "after": after}


func _step(delta: float) -> void:
	_work["left"] = float(_work["left"]) - delta
	var part := clampf(1.0 - float(_work["left"]) / float(_work["long"]), 0.0, 1.0)
	_bar.value = part * 100.0
	_said = "%s, %d%%" % [_work["text"], int(part * 100.0)]
	if _tab == "defrag":
		_tidy(part)
	if part >= 1.0:
		_said = String(_work["after"])
		_work = {}
	_os.write_status()


## One after the other the pieces go to the front.
func _tidy(part: float) -> void:
	var messy: Array = range(_map.size()).filter(func(i: int) -> bool: return _map[i] == "messy")
	if not _work.has("all"):
		_work["all"] = messy.size()
	while messy.size() > int(_work["all"] * (1.0 - part)):
		var from: int = messy.pop_back()
		var to := _map.find("free")
		_map[from] = "free"
		_map[to if to >= 0 and to < from else from] = "used"
	_map_view.queue_redraw()
