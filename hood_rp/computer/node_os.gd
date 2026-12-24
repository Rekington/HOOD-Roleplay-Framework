extends VBoxContainer
## J43, J48: the programs of KASTEL NodeOS, the crypto terminal (views/computer_os.gd PROGRAMS): Overclock (the code
## grid that makes a home's miners faster for a while), Wallet Writer (coins on and off USB wallets) and Rig Watch (the
## miners and the boost, only to look at). It shows what hood_rp_server modules/terminal.gd and usb_wallets.gd sent and
## asks them for things; the way through a grid is never sent. MIT License, Copyright (c) 2026 Rekington.

const NO_MINERS := "No miners. KASTEL is disappointed"
const CELL := Vector2(64, 52)
const COLUMNS := {
	"sticks": [{"title": "USB wallet", "wide": 1.0}, {"title": "Holds", "wide": 1.4, "right": true}],
	"holds": [{"title": "Your coins", "wide": 1.0}, {"title": "", "wide": 1.4, "right": true}],
	"rigwatch": [{"title": "Place", "wide": 1.0}, {"title": "Miner", "wide": 0.8}, {"title": "State", "wide": 1.0},
		{"title": "Tray", "wide": 2.4, "right": true}, {"title": "An hour", "wide": 1.4, "right": true}],
}

var page := ""
var _os
var _dir := ""
var _press: GDScript          # press_room.gd: its number texts and state words
var _state := {}
var _clock := 0.0           # seconds left of a round or a write, counted down here between two answers
# Overclock
var _grid: GridContainer
var _cells: Array = []
var _say: Label
var _codes: HBoxContainer
var _bar: ProgressBar
var _time: Label
var _side: VBoxContainer
var _frame: Control         # round the side
var _levels: Label
var _start: Button
var _built := ""            # the round the grid was drawn for
# Wallet Writer
var _sticks
var _holds
var _hold_rows: Array = []
var _stick_rows: Array = []
var _actions: HBoxContainer
var _job: HBoxContainer
# Rig Watch
var _table
var _boost: Label
var _prices: VBoxContainer


func setup(os, page_id: String) -> void:
	_os = os
	page = page_id
	_dir = (get_script() as Script).resource_path.get_base_dir()
	_press = load(_dir.path_join("press_room.gd"))
	add_theme_constant_override(&"separation", 8)
	match page:
		"overclock":
			_build_overclock()
		"writer":
			_build_writer()
		_:
			_table = _new_table("Table", "rigwatch", false, NO_MINERS)
			add_child(_table)


func fill_toolbar(box: HBoxContainer) -> void:
	if page == "overclock":
		_start = _os.button("Start", func() -> void: _os.ask("oc_start"), Vector2(140, 38))
		_start.name = "Start"
		box.add_child(_start)
	var line: Label = _os.label("", 16, _os.TEXT)
	line.name = "Hint"
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(line)
	_boost = line
	if page == "writer":
		line.text = "Pick a USB wallet, then your coins"
	elif page == "rigwatch":
		box.add_child(_os.tabs([["rigs", "Rigs"], ["prices", "Prices"]], "rigs", _turn_to))
		box.move_child(line, -1)


func refresh(state: Dictionary) -> void:
	_state = state
	match page:
		"overclock":
			_refresh_overclock()
		"writer":
			_refresh_writer()
		_:
			_refresh_rigs()


func status_text() -> String:
	if page == "writer":
		return "Stay here while it writes" if _clock > 0.0 else "%d USB wallets on you" % _stick_rows.size()
	var t := _terminal()
	if float(t.get("boost", 0.0)) > 0.0:
		return "%s, %s left" % [_boost_text(t), span(int(t.get("boost_left", 0)))]
	return "%d miners, no boost" % int(t.get("miners", 0)) + _press.unread_text(_state)


func _process(delta: float) -> void:
	if _clock <= 0.0:
		return
	_clock = maxf(0.0, _clock - delta)
	if _bar != null:
		_bar.value = _clock if page == "overclock" else _bar.max_value - _clock
	if _time != null:
		_time.text = "%d s" % ceili(_clock)


func _terminal() -> Dictionary:
	return _state.get("terminal", {}) if _state.get("terminal") is Dictionary else {}


static func _boost_text(t: Dictionary) -> String:
	return "Boost +%d%%" % roundi(float(t.get("boost", 0.0)))


## "1 h 05 min", "12 min", "under a minute".
static func span(seconds: int) -> String:
	var minutes := floori(seconds / 60.0)
	if minutes < 1:
		return "under a minute"
	if minutes < 60:
		return "%d min" % minutes
	return "%d h %02d min" % [floori(minutes / 60.0), minutes % 60]


func _new_table(node_name: String, cols: String, can_pick: bool, empty: String) -> Variant:
	var table = load(_dir.path_join("table.gd")).new()
	table.name = node_name
	table.setup(_os, COLUMNS[cols], can_pick, empty)
	return table


static func _empty_out(box: Node) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


# ------------------------------------------------------------------ Overclock

func _build_overclock() -> void:
	_say = _os.label("", 18, _os.TEXT)
	_say.name = "Say"
	_say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_say.custom_minimum_size = Vector2(0, 48)
	_say.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_say)
	var line := HBoxContainer.new()
	line.add_theme_constant_override(&"separation", 24)
	add_child(line)
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.add_theme_constant_override(&"h_separation", 6)
	_grid.add_theme_constant_override(&"v_separation", 6)
	line.add_child(_grid)
	_side = VBoxContainer.new()
	_side.name = "Side"
	_side.add_theme_constant_override(&"separation", 12)
	_frame = _os.group("Find in order")
	_frame.name = "Find"
	_frame.add_child(_side)
	line.add_child(_frame)
	_codes = HBoxContainer.new()
	_codes.name = "Codes"
	_codes.add_theme_constant_override(&"separation", 8)
	_side.add_child(_codes)
	_bar = _os.progress()
	_side.add_child(_bar)
	_time = _os.label("", 22, _os.TEXT)
	_time.name = "Time"
	_time.add_theme_font_override(&"font", _os.font("table"))
	_side.add_child(_time)
	_levels = _os.label("", 16, _os.TEXT)
	_levels.name = "Levels"
	_side.add_child(_levels)


func _refresh_overclock() -> void:
	var t := _terminal()
	var phase := String(t.get("phase", "ready"))
	var game: Dictionary = t.get("game", {}) if t.get("game") is Dictionary else {}
	var playing: bool = phase == "play" and not game.is_empty()
	var miners := int(t.get("miners", 0))
	if _start != null:
		_start.visible = phase == "ready" or phase == "wait"
		_start.disabled = phase != "ready" or miners == 0
	_grid.visible = not game.is_empty()
	_frame.visible = not game.is_empty()
	_say.text = _words(phase, t, game, miners)
	_clock = float(game.get("left", 0.0)) if playing else 0.0
	if game.is_empty():
		_built = ""
		_empty_out(_grid)
		_cells.clear()
		return
	_bar.max_value = maxf(1.0, float(game["seconds"]))
	_bar.value = _clock
	_time.text = "%d s" % ceili(_clock)
	var lines := PackedStringArray(["Round %d of %d" % [int(game["round"]) + 1, int(game["rounds"])]])
	var levels: Array = t.get("levels", [])
	for i: int in levels.size():
		lines.append("%s %d done: +%d%%" % ["x" if int(t.get("done", 0)) > i else " ", i + 1, roundi(float(levels[i]))])
	_levels.text = "\n".join(lines)
	_draw_codes(game)
	_draw_grid(game, playing)


func _words(phase: String, t: Dictionary, game: Dictionary, miners: int) -> String:
	match phase:
		"play":
			return "Pick from row %d" % (int(game["line"]) + 1) if String(game.get("axis", "")) == "row" \
				else "Pick from column %d" % (int(game.get("line", 0)) + 1)
		"pause":
			return "Round done, the next one is coming"
		"busy":
			return "Somebody is at it"
		"wait":
			var on: String = "%s, %s left. " % [_boost_text(t), span(int(t.get("boost_left", 0)))] \
				if float(t.get("boost", 0.0)) > 0.0 else ""
			return on + "Next try in %s" % span(int(t.get("wait_left", 0)))
	if miners == 0:
		return _press.empty_text(_state, "No miners in this home")
	return "Pick the codes in order: from the marked row, then its column, then its row again. " \
		+ "One try, %d minutes of boost." % roundi(float(t.get("minutes", 0.0)))


func _draw_codes(game: Dictionary) -> void:
	_empty_out(_codes)
	var target: Array = game["target"]
	var got := (game["got"] as Array).size()
	for i: int in target.size():
		var code: Label = _os.label(String(target[i]), 22, _os.TEXT if i >= got else _os.GOOD)
		code.name = "Code%d" % i
		code.add_theme_font_override(&"font", _os.font("table"))
		code.custom_minimum_size = Vector2(48, 36)
		code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		code.add_theme_stylebox_override(&"normal", _os.bevel(_os.look["accent"] if i == got else _os.CONTENT, i < got))
		_codes.add_child(code)


func _draw_grid(game: Dictionary, playing: bool) -> void:
	var size_now := int(game["size"])
	var key := "%d|%s" % [int(game["round"]), "".join(PackedStringArray(game["grid"]))]
	if key != _built:
		_built = key
		_empty_out(_grid)
		_cells.clear()
		_grid.columns = size_now
		for i: int in size_now * size_now:
			var b: Button = _os.button(String(game["grid"][i]), _pick.bind(i), CELL)
			b.name = "Cell%d" % i
			b.add_theme_font_override(&"font", _os.font("table"))
			b.add_theme_font_size_override(&"font_size", 22)
			b.add_theme_color_override(&"font_disabled_color", _os.TEXT)
			_grid.add_child(b)
			_cells.append(b)
	var got: Array = game["got"]
	var first: Button = null
	for i: int in _cells.size():
		var b: Button = _cells[i]
		var taken: bool = got.any(func(cell: Variant) -> bool: return int(cell) == i)
		var in_line: bool = (floori(float(i) / size_now) if String(game["axis"]) == "row" else i % size_now) == int(game["line"])
		var open: bool = playing and in_line and not taken
		b.disabled = not open
		b.focus_mode = Control.FOCUS_ALL if open else Control.FOCUS_NONE
		var face: Color = _os.look["accent"] if open else (_os.CONTENT if taken else _os.PANEL)
		b.add_theme_stylebox_override(&"normal", _os.bevel(face, false))
		b.add_theme_stylebox_override(&"disabled", _os.bevel(face, taken))
		if open:
			if first == null:
				first = b
	if first != null and get_viewport().gui_get_focus_owner() == null:   # never out of the launcher's search
		first.grab_focus()


func _pick(cell: int) -> void:
	var game: Dictionary = _terminal().get("game", {})
	if not game.is_empty():
		_os.ask("oc_pick", {"round": int(game["round"]), "cell": cell})


# ------------------------------------------------------------------ Wallet Writer

func _build_writer() -> void:
	var line := HBoxContainer.new()
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	line.add_theme_constant_override(&"separation", 12)
	add_child(line)
	_sticks = _new_table("Sticks", "sticks", true, "No USB wallet in your pockets")
	_holds = _new_table("Holds", "holds", true, "No coins. Yet")
	line.add_child(_sticks)
	line.add_child(_holds)
	_sticks.picked.connect(func(_index: int) -> void: _write_actions())
	_holds.picked.connect(func(_index: int) -> void: _write_actions())
	_actions = HBoxContainer.new()
	_actions.name = "Actions"
	_actions.custom_minimum_size = Vector2(0, 40)
	_actions.add_theme_constant_override(&"separation", 8)
	add_child(_actions)
	for row: Array in [["Load25", "Load a quarter", 25], ["Load50", "Load half", 50], ["Load100", "Load all", 100]]:
		var b: Button = _os.button(String(row[1]), _load.bind(int(row[2])), Vector2(150, 38))
		b.name = String(row[0])
		_actions.add_child(b)
	var out: Button = _os.button("Unload", _unload, Vector2(150, 38))
	out.name = "Unload"
	_actions.add_child(out)
	_job = HBoxContainer.new()
	_job.name = "Job"
	_job.custom_minimum_size = Vector2(0, 40)
	_job.add_theme_constant_override(&"separation", 12)
	_job.visible = false
	add_child(_job)
	var what: Label = _os.label("", 16, _os.TEXT)
	what.name = "What"
	what.custom_minimum_size = Vector2(300, 0)
	what.clip_text = true
	what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_job.add_child(what)
	_bar = _os.progress()
	_job.add_child(_bar)
	var stop: Button = _os.button("Stop", func() -> void: _os.ask("usb_stop"))
	stop.name = "Stop"
	_job.add_child(stop)


func _refresh_writer() -> void:
	var usb: Dictionary = _state.get("usb", {}) if _state.get("usb") is Dictionary else {}
	var unit := maxf(1.0, float(usb.get("unit", 1000000)))
	_stick_rows = usb.get("sticks", [])
	_hold_rows = usb.get("holds", [])
	var rows: Array = []
	for i: int in _stick_rows.size():
		var s: Dictionary = _stick_rows[i]
		rows.append(["USB %d" % (i + 1), _amount(s, unit) if int(s["u"]) > 0 else "Empty"])
	_sticks.set_rows(rows)
	rows = []
	for h: Dictionary in _hold_rows:
		rows.append(["On the blockchain" if String(h["from"]) == "bank" else "In your wallet", _amount(h, unit)])
	_holds.set_rows(rows)
	var job: Dictionary = usb.get("job", {})
	_clock = float(job.get("left", 0.0))
	var was := _job.visible
	_job.visible = not job.is_empty()
	_actions.visible = job.is_empty()
	if not job.is_empty():
		(_job.get_node(^"What") as Label).text = "%s %s" % ["Writing" if String(job["op"]) == "load" else "Reading",
			_amount(job, unit)]
		_bar.max_value = maxf(0.1, float(job["seconds"]))
		_bar.value = _bar.max_value - _clock
		if not was:
			(_job.get_node(^"Stop") as Button).grab_focus()
	_write_actions()


func _amount(row: Dictionary, unit: float) -> String:
	return "%s %s" % [_press.coins(float(row["u"]) / unit), _coin_tag(String(row["coin"]))]


func _coin_tag(id: String) -> String:
	for coin: Dictionary in _state.get("coins", []):
		if String(coin["id"]) == id:
			return String(coin["tag"])
	return id


func _write_actions() -> void:
	var stick := _picked(_stick_rows, int(_sticks.selected))
	var hold := _picked(_hold_rows, int(_holds.selected))
	var fits_on: bool = not stick.is_empty() and not hold.is_empty() \
		and (int(stick["u"]) <= 0 or String(stick["coin"]) == String(hold["coin"]))
	for node: Node in _actions.get_children():
		(node as Button).disabled = not fits_on
	(_actions.get_node(^"Unload") as Button).disabled = stick.is_empty() or int(stick.get("u", 0)) <= 0


static func _picked(rows: Array, index: int) -> Dictionary:
	return rows[index] if index >= 0 and index < rows.size() else {}


func _load(share: int) -> void:
	var stick := _picked(_stick_rows, int(_sticks.selected))
	var hold := _picked(_hold_rows, int(_holds.selected))
	if not stick.is_empty() and not hold.is_empty():
		_os.ask("usb_load", {"slot": int(stick["slot"]), "from": String(hold["from"]), "coin": String(hold["coin"]),
			"share": share})


func _unload() -> void:
	var stick := _picked(_stick_rows, int(_sticks.selected))
	if not stick.is_empty():
		_os.ask("usb_unload", {"slot": int(stick["slot"])})


# ------------------------------------------------------------------ Rig Watch

## Prices: the phone's graph of a coin, larger. The coins are those the server named.
func _turn_to(tab: String) -> void:
	if _prices == null and tab == "prices":
		_prices = VBoxContainer.new()
		_prices.name = "Prices"
		_prices.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_prices.add_theme_constant_override(&"separation", 8)
		add_child(_prices)
		var coins: Array = (_state.get("coins", []) as Array).map(func(c: Dictionary) -> Array:
			return [String(c["id"]), String(c["name"])])
		if not coins.is_empty():
			var pick: Button = _os.drop(coins, String(coins[0][0]), _show_coin, 200)
			pick.name = "Coin"
			pick.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			_prices.add_child(pick)
			_show_coin(String(coins[0][0]))
	if _prices != null:
		_prices.visible = tab == "prices"
	_table.visible = tab != "prices"


func _show_coin(id: String) -> void:
	var old := _prices.get_node_or_null(^"Graph")
	if old != null:
		_prices.remove_child(old)
		old.queue_free()
	_prices.add_child(_os.graph("coin:" + id, {"title": "Price of one %s" % _coin_tag(id), "unit": "price", "height": 100}))


func _refresh_rigs() -> void:
	var t := _terminal()
	var boost := float(t.get("boost", 0.0))
	var rows: Array = []
	for row: Dictionary in _state.get("rows", []):
		if String(row["kind"]) != "miner":   # a home computer with KASTEL on it is sent the printers too
			continue
		var tag := _coin_tag(String(row["coin"]))
		rows.append(["Rack %d, %d" % [int(row["rack_no"]), int(row["shelf"])], String(row["size"]).capitalize(),
			String(_press.STATES.get(String(row["status"]), "")),
			"%s of %s %s" % [_press.coins(float(row["tray"])), _press.coins(float(row["cap"])), tag],
			"%s %s" % [_press.coins(float(row["per_hour"]) * (1.0 + boost / 100.0)), tag]])
	(_table.get_node(^"Empty") as Label).text = _press.empty_text(_state, NO_MINERS)
	_table.set_rows(rows)
	if _boost != null:
		_boost.text = "%s, %s left" % [_boost_text(t), span(int(t.get("boost_left", 0)))] if boost > 0.0 else "No boost"
