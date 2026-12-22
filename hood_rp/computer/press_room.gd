extends VBoxContainer
## J56: PressRoom, the printer control programs (views/computer_os.gd PROGRAMS): Print Queue (every printer and miner of
## the home with its tray and output), Rig Setup (which coin a miner mines, and which one it pushes down, J42) and
## Output Log (what came out and when). It only shows what hood_rp_server modules/computers.gd sent and asks it for
## changes. MIT License, Copyright (c) 2026 Rekington.

const STATES := {"run": "Running", "power": "No power", "full": "Tray full", "day": "Done today", "off": "Mining off"}
const COLUMNS := {
	"queue": [{"title": "Place", "wide": 1.1}, {"title": "Machine", "wide": 1.5}, {"title": "State", "wide": 1.1},
		{"title": "Tray", "wide": 1.8, "right": true}, {"title": "An hour", "wide": 1.3, "right": true}],
	"rigs": [{"title": "Place", "wide": 1.1}, {"title": "Miner", "wide": 1.0}, {"title": "Mines", "wide": 1.6},
		{"title": "Pushes down", "wide": 1.4}, {"title": "Tray", "wide": 1.4, "right": true}],
	"log": [{"title": "When", "wide": 1.4}, {"title": "What", "wide": 1.5}, {"title": "Amount", "wide": 1.4,
		"right": true}, {"title": "", "wide": 1.0}],
}
const EMPTY := {"queue": "No machines. The quiet life", "rigs": "No miners. Try a pickaxe", "log": "Nothing collected yet. Shake a tray"}
const KINDS := [["all", "All"], ["printer", "Printers"], ["miner", "Miners"]]

var page := ""
var _os
var _table
var _state := {}
var _kind := "all"         # Print Queue filter
var _shown: Array = []     # the state rows behind the table rows
var _picked := ""          # Rig Setup: "<rack>|<index>" of the picked miner
var _choices: VBoxContainer
var _field: PanelContainer   # Output Log: the graph
var _plot
var _under: Label


func setup(os, page_id: String) -> void:
	_os = os
	page = page_id
	add_theme_constant_override(&"separation", 8)
	var script: Script = load((get_script() as Script).resource_path.get_base_dir().path_join("table.gd"))
	_table = script.new()
	_table.name = "Table"
	_table.setup(os, COLUMNS[page], page == "rigs", String(EMPTY[page]))
	add_child(_table)
	if page == "rigs":
		_table.picked.connect(func(index: int) -> void:
			_picked = _key(_shown[index])
			_fill_choices())
		var frame: Control = _os.group("The picked miner")
		_choices = VBoxContainer.new()
		_choices.name = "Choices"
		_choices.custom_minimum_size = Vector2(0, 84)
		_choices.add_theme_constant_override(&"separation", 4)
		frame.add_child(_choices)
		add_child(frame)


func fill_toolbar(box: HBoxContainer) -> void:
	if page == "log":
		box.add_child(_os.tabs([["list", "List"], ["graph", "Cash by day"]], "list", _turn_to))
	if page != "queue":
		var what := "Pick a miner, then its coin" if page == "rigs" else "What came out, newest first"
		var line: Label = _os.label(what, 16, _os.TEXT)
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(line)
		return
	box.add_child(_os.tabs(KINDS, _kind, func(kind: String) -> void:
		_kind = kind
		refresh(_state)))


## The cash out of the trays by day, as a line like all our graphs. Out of the log's own rows: nothing more is asked for.
func _turn_to(tab: String) -> void:
	if _plot == null:
		_field = PanelContainer.new()
		_field.name = "Graph"
		_field.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_field.add_theme_stylebox_override(&"panel", _os.bevel(Color.BLACK, true))
		add_child(_field)
		var dir := (get_script() as Script).resource_path.get_base_dir().get_base_dir()
		_plot = (load(dir.path_join("views/phone_chart.gd")) as GDScript).Plot.new()
		_plot.name = "Plot"
		_plot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_plot.clip_contents = true
		_plot.dim = _os.look["bar_text"]
		_plot.font = _os.font("main")
		_field.add_child(_plot)
		_under = _os.label("", 16, _os.TEXT)
		_under.name = "Under"
		_under.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(_under)
	_field.visible = tab == "graph"
	_under.visible = tab == "graph"
	_table.visible = tab != "graph"
	_draw_days()


## {first: the first day, sums: cash of every day from then to the last one in the log}. Pure, for the tester.
static func by_day(log_rows: Array) -> Dictionary:
	var sums := {}
	for entry: Dictionary in log_rows:
		if String(entry.get("what", "")) == "cash":
			var day := int(entry.get("day", 0))
			sums[day] = int(sums.get(day, 0)) + int(entry.get("amount", 0))
	if sums.is_empty():
		return {"first": 0, "sums": []}
	var first := int(sums.keys().min())
	var out: Array = []
	for day: int in range(first, int(sums.keys().max()) + 1):
		out.append(int(sums.get(day, 0)))
	return {"first": first, "sums": out}


func _draw_days() -> void:
	if _plot == null:
		return
	var days := by_day(_state.get("log", []))
	var sums: Array = days["sums"]
	var line := PackedVector2Array()
	var most := 1
	for sum: int in sums:
		most = maxi(most, sum)
	if sums.size() >= 2:
		for i: int in sums.size():
			line.append(Vector2(float(i) / float(sums.size() - 1), float(int(sums[i])) / float(most)))
	_plot.set_line(line, _os.look["accent"], "No history yet" if line.is_empty() else "")
	_under.text = "" if line.is_empty() else "Day %d to %d. Best day: $%s" % [days["first"],
		int(days["first"]) + sums.size() - 1, commas(most)]
	if not line.is_empty() and bool(_cdate().on()):
		_under.text = "Since %s. Best day: $%s" % [_cdate().day(int(days["first"]), ""), commas(most)]


func refresh(state: Dictionary) -> void:
	_state = state
	_draw_days()
	_shown.clear()
	var rows: Array = []
	if page == "log":
		for entry: Dictionary in state.get("log", []):
			_shown.append(entry)
			rows.append(_log_cells(entry))
	else:
		for row: Dictionary in state.get("rows", []):
			if (page == "rigs" and String(row["kind"]) != "miner") \
					or (page == "queue" and _kind != "all" and String(row["kind"]) != _kind):
				continue
			_shown.append(row)
			rows.append(_rig_cells(row) if page == "rigs" else _queue_cells(row))
	if page != "log":
		(_table.get_node(^"Empty") as Label).text = empty_text(state, String(EMPTY[page]))
	_table.set_rows(rows)
	if page == "rigs":
		var at := -1
		for i: int in _shown.size():
			if _key(_shown[i]) == _picked:
				at = i
		if at < 0:
			_picked = ""
		_table.select(at)
		_fill_choices()


## ", no answer from 2 racks": the racks of this home that no cable joins to this computer through a Switch.
static func unread_text(state: Dictionary) -> String:
	var n := int(state.get("unread", 0))
	return "" if n <= 0 else ", no answer from %d rack%s" % [n, "" if n == 1 else "s"]


## The words of an empty list: what to do when there are racks the computer can't read.
static func empty_text(state: Dictionary, usual: String) -> String:
	return "No rack answers. Run a cable from it to the Switch" if int(state.get("unread", 0)) > 0 else usual


func status_text() -> String:
	if page == "log":
		return "%d collected" % _shown.size()
	if page == "rigs":
		return "%d miners" % _shown.size() + unread_text(_state) if bool(_state.get("mining", false)) else "Mining is off here"
	var running := 0
	var cash := 0.0
	for row: Dictionary in _shown:
		if String(row["status"]) == "run":
			running += 1
		if String(row["kind"]) == "printer":
			cash += floorf(float(row["tray"]))
	return "%d of %d running, $%s in trays" % [running, _shown.size(), commas(int(cash))] + unread_text(_state)


# ------------------------------------------------------------------ rows

static func _key(row: Dictionary) -> String:
	return "%s|%d" % [String(row.get("rack", "")), int(row.get("index", -1))]


func _place(row: Dictionary) -> String:
	return "Rack %d, %d" % [int(row["rack_no"]), int(row["shelf"])]


func _queue_cells(row: Dictionary) -> Array:
	var size := String(row["size"]).capitalize()
	var tray := ""
	var rate := ""
	if String(row["kind"]) == "miner":
		var tag := _coin(String(row["coin"]), "tag")
		tray = "%s of %s %s" % [coins(float(row["tray"])), coins(float(row["cap"])), tag]
		rate = "%s %s" % [coins(float(row["per_hour"])), tag]
	else:
		tray = "$%s of $%s" % [commas(int(floorf(float(row["tray"])))), commas(int(row["cap"]))]
		rate = "$%s" % commas(roundi(float(row["per_hour"])))
	return [_place(row), "%s %s" % [size, String(row["kind"])], _state_of(row), tray,
		rate]


## A running machine that earns less than it could says why (modules/rigs.gd).
static func _state_of(row: Dictionary) -> String:
	if String(row["status"]) == "run" and String(row.get("why", "")) != "":
		return String(row["why"])
	return String(STATES.get(String(row["status"]), ""))


func _rig_cells(row: Dictionary) -> Array:
	var mines := _coin(String(row["coin"]), "name")
	if String(row["pending"]) != "":
		mines = "%s, then %s" % [_coin(String(row["coin"]), "tag"), _coin(String(row["pending"]), "tag")]
	return [_place(row), String(row["size"]).capitalize(), mines,
		_coin(String(row["down"]), "name") if String(row["down"]) != "" else "Off",
		"%s %s" % [coins(float(row["tray"])), _coin(String(row["coin"]), "tag")]]


func _log_cells(entry: Dictionary) -> Array:
	var what := String(entry.get("what", ""))
	var amount := "$%s" % commas(int(entry.get("amount", 0))) if what == "cash" \
		else "%s %s" % [coins(float(entry.get("amount", 0.0))), _coin(what, "tag")]
	return [_cdate().stamp(int(entry.get("day", 0)), String(entry.get("time", "")), "Day %d, %s" % [int(entry.get("day", 0)), String(entry.get("time", ""))]),
		"Cash" if what == "cash" else _coin(what, "name"), amount, "Seized" if bool(entry.get("seized", false)) else ""]


func _coin(id: String, field: String) -> String:
	for coin: Dictionary in _state.get("coins", []):
		if String(coin["id"]) == id:
			return String(coin[field])
	return id


static func coins(amount: float) -> String:
	return ("%.2f" if amount >= 100.0 else "%.4f") % amount


static func commas(amount: int) -> String:
	var text := str(absi(amount))
	var out := ""
	while text.length() > 3:
		out = "," + text.right(3) + out
		text = text.left(text.length() - 3)
	return ("-" if amount < 0 else "") + text + out


# ------------------------------------------------------------------ Rig Setup's choices

func _picked_row() -> Dictionary:
	for row: Dictionary in _shown:
		if _picked != "" and _key(row) == _picked:
			return row
	return {}


## Two rows of buttons for the picked miner. Built again only when the choice changed, so the focus stays.
func _fill_choices() -> void:
	var row := _picked_row()
	var shows := "%s|%s|%s|%s|%s" % [_picked, row.get("coin", ""), row.get("pending", ""), row.get("down", ""),
		_state.get("mining", false)]
	if _choices.has_meta(&"shown") and String(_choices.get_meta(&"shown")) == shows:
		return
	_choices.set_meta(&"shown", shows)
	var had := ""
	for node: Node in _choices.find_children("*", "Button", true, false):
		if (node as Button).has_focus():
			had = String(node.name)
	for child: Node in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	if row.is_empty():
		return
	var want := String(row["pending"]) if String(row["pending"]) != "" else String(row["coin"])
	var mine: Array = []
	var down: Array = [["", "Off"]]
	for coin: Dictionary in _state.get("coins", []):
		mine.append([String(coin["id"]), String(coin["name"])])
		if String(coin["id"]) != String(row["coin"]):
			down.append([String(coin["id"]), String(coin["name"])])
	_choice_line("coin", "Mine", mine, want, had)
	_choice_line("devalue", "Push down", down, String(row["down"]), had)


func _choice_line(op: String, title: String, options: Array, now: String, had: String) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 8)
	_choices.add_child(line)
	var head: Label = _os.label(title, 16, _os.TEXT)
	head.custom_minimum_size = Vector2(110, 0)
	head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(head)
	for option: Array in options:
		var id := String(option[0])
		var b: Button = _os.button(String(option[1]), _choose.bind(op, id), Vector2(140, 38))
		b.name = "%s_%s" % [op, id if id != "" else "off"]
		b.toggle_mode = true
		b.set_pressed_no_signal(id == now)
		b.disabled = not bool(_state.get("mining", false))
		if id == now:
			b.add_theme_stylebox_override(&"pressed", _os.bevel(_os.look["accent"], true))
			b.add_theme_stylebox_override(&"hover_pressed", _os.bevel(_os.look["accent"], true))
		line.add_child(b)
		if String(b.name) == had:
			b.grab_focus()


func _choose(op: String, coin: String) -> void:
	var row := _picked_row()
	_choices.remove_meta(&"shown")   # the server's answer draws the buttons as they really are
	if not row.is_empty():
		_os.ask(op, {"rack": String(row["rack"]), "index": int(row["index"]), "size": String(row["size"]), "coin": coin})


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
