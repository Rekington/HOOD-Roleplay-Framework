extends Node
## The line graph every numeric screen shares (J89): the number big at the top, what it did over the period, the line,
## its high and low, and the period selector 1D, 3D, 7D, ALL. MIT License, Copyright (c) 2026 Rekington.
## Docs: docs/phone_charts.md. Server: hood_rp_server modules/number_history.gd.
##
## Screens draw it with phone_row.gd chart(key, opts) (it finds this node through Engine.get_meta(&"hood_rp_charts"));
## they never handle points. This node asks the server for the lines of the graphs on screen (numbers_get {keys} ->
## numbers {lines}), keeps the last answer, and changes a graph in place when its line changes: the page around it is
## never rebuilt for it, so a list keeps its scroll and a text box its text. A page that is rebuilt for its own reasons
## gets the same graph back at once from what is kept here. The line is painted again only when it is another line.
##
## chart(key, opts): key as in number_history.gd ("vault", "co:qcr", "co:ix_inner", "xp:taxi" ...). opts, all optional:
##   title   the dim line over the number. Without it there is no big number (a graph under a row that shows it)
##   value   the number as the screen knows it now: shown big, and the end of the line
##   unit    "money" (default), "price", "coins", "rigs", "xp", "points" (an exchange's index, F10.3) or "count"
##   tag     written after a "coins" number
##   neutral true: up is not good and down not bad (money spent, supply), so no green or red
##   height  of the line itself (HEIGHT)
## The period is one for all graphs and stays until it is changed or the game closes.
## A number with fewer than two points shows "No history yet"; without an answer, or refused, "Information unavailable."
##
## Tester: set_period(p), period(), feed("test:...", line) (a made up line, never asked for), state_of(chart) -> {key,
##   points, paints, message, high, low, note}.
## Game pieces used: PhoneWindow FG / DIM / PAY_GREEN, UITheme.ERROR, UIThemeLegacy.font_title, Sfx.play_ui (the
## phone's own button sound), GameState.format_money.

const META := &"hood_rp_charts"
const PERIODS := ["1D", "3D", "7D", "ALL"]
const DAYS := {"1D": 1.0, "3D": 3.0, "7D": 7.0, "ALL": 0.0}   # 0: everything kept
const HEIGHT := 88
const FRESH_MS := 20000     # a graph on screen asks again after this
const CHANGED_MS := 3000    # or after this when the screen's own number changed
const ASK_EVERY := 0.6      # seconds between two requests (the server allows one per 0.4 s)
const SWEEP_EVERY := 5.0
const MOST_KEYS := 6        # number_history.gd MAX_KEYS
const WAIT_MS := 4000       # no answer after this: say there is no history
const TEST := "test:"


## The line itself. It paints what set_line gave it, and only then.
class Plot extends Control:
	const PAD := 4.0
	var line := PackedVector2Array()   # 0..1 from the left, 0..1 from the bottom
	var colour := Color.WHITE
	var dim := Color.GRAY
	var message := ""
	var font: Font
	var paints := 0

	func set_line(line_in: PackedVector2Array, colour_in: Color, message_in: String) -> void:
		if line == line_in and colour == colour_in and message == message_in and paints > 0:
			return
		line = line_in
		colour = colour_in
		message = message_in
		paints += 1
		queue_redraw()

	func _draw() -> void:
		var grid := Color(dim.r, dim.g, dim.b, 0.4)
		for i in 3:
			var y := PAD + (size.y - PAD * 2.0) * float(i) / 2.0
			draw_line(Vector2(0.0, y), Vector2(size.x, y), grid, 1.0)
		if message != "":
			if font != null:
				draw_rect(Rect2(0.0, size.y * 0.5 - 12.0, size.x, 24.0), Color.BLACK)
				draw_string(font, Vector2(0.0, size.y * 0.5 + 5.0), message, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, dim)
			return
		if line.size() < 2:
			return
		var room := Vector2(maxf(size.x - PAD * 2.0, 1.0), maxf(size.y - PAD * 2.0, 1.0))
		var at := PackedVector2Array()
		for p: Vector2 in line:
			at.append(Vector2(PAD + p.x * room.x, PAD + (1.0 - p.y) * room.y))
		draw_polyline(at, colour, 2.0, true)
		draw_circle(at[at.size() - 1], 3.0, colour)


var hood
var net: Node
var _Row: GDScript
var _period := "7D"
var _lines := {}                     # key -> the server's last line {ok, now, points, day1, step}
var _asked := {}                     # key -> msec of the last request
var _first := {}                     # key -> msec it was first wanted, until an answer
var _values := {}                    # key -> the last value a screen gave
var _queue: Array = []               # keys to ask for
var _charts: Array[Dictionary] = []  # the graphs that exist: {root, plot, key, opts, value, note, from, high, low, periods, message}
var _ask_left := 0.0
var _sweep_left := SWEEP_EVERY


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	net.on("numbers", _on_numbers)
	net.active_changed.connect(func(_on: bool) -> void:
		_lines.clear()
		_asked.clear()
		_first.clear()
		_values.clear()
		_queue.clear())


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ asking

func _process(delta: float) -> void:
	_ask_left -= delta
	_sweep_left -= delta
	if _sweep_left <= 0.0:
		_sweep_left = SWEEP_EVERY
		_sweep()
	if _ask_left > 0.0 or _queue.is_empty() or not net.active:
		return
	_ask_left = ASK_EVERY
	var keys: Array = _queue.slice(0, MOST_KEYS)
	_queue = _queue.slice(MOST_KEYS)
	if not net.request("numbers_get", {"keys": keys}):
		return
	var now := Time.get_ticks_msec()
	for key: String in keys:
		_asked[key] = now


## The graphs a player is looking at stay fresh; the ones that are gone are forgotten.
func _sweep() -> void:
	_prune()
	for c: Dictionary in _charts:
		if (c["root"] as Control).is_visible_in_tree():
			_want(String(c["key"]), FRESH_MS)
			_update(c)


func _prune() -> void:
	_charts = _charts.filter(func(c: Dictionary) -> bool:
		return is_instance_valid(c["root"]) and not (c["root"] as Node).is_queued_for_deletion())


func _want(key: String, older_than: int) -> void:
	if key.begins_with(TEST) or _queue.has(key):
		return
	if Time.get_ticks_msec() - int(_asked.get(key, -1000000)) >= older_than:
		_queue.append(key)
		if not _lines.has(key) and not _first.has(key):
			_first[key] = Time.get_ticks_msec()


func _on_numbers(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("lines") is Dictionary:
		return
	var lines: Dictionary = (data as Dictionary)["lines"]
	for key: Variant in lines:
		if lines[key] is Dictionary:
			_put(String(key), lines[key])


func _put(key: String, line: Dictionary) -> void:
	_lines[key] = line
	_first.erase(key)
	_prune()
	for c: Dictionary in _charts:
		if String(c["key"]) == key:
			_update(c)


# ------------------------------------------------------------------ the piece

func chart(key: String, opts: Dictionary = {}) -> Control:
	var root := VBoxContainer.new()
	root.name = "Chart"
	root.add_theme_constant_override("separation", 2)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c := {"root": root, "key": key, "opts": opts, "message": ""}
	var titled := String(opts.get("title", "")) != ""
	if titled:
		var head: Control = _Row.number_head(String(opts["title"]), "...", PhoneWindow.FG)
		root.add_child(head)
		c["value"] = head.get_node(^"Value")
	var note: Label = _Row.number_label(" ", 16, PhoneWindow.DIM)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if titled else HORIZONTAL_ALIGNMENT_LEFT
	_one_line(note)
	root.add_child(note)
	c["note"] = note
	var plot := Plot.new()
	plot.name = "Plot"
	plot.custom_minimum_size = Vector2(120, int(opts.get("height", HEIGHT)))
	plot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plot.clip_contents = true
	plot.dim = PhoneWindow.DIM
	plot.font = UIThemeLegacy.font_title()
	root.add_child(plot)
	c["plot"] = plot
	var under := HBoxContainer.new()
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	under.add_theme_constant_override("separation", 6)
	root.add_child(under)
	for part: Array in [["from", HORIZONTAL_ALIGNMENT_LEFT], ["low", HORIZONTAL_ALIGNMENT_CENTER],
			["high", HORIZONTAL_ALIGNMENT_RIGHT]]:
		var l: Label = _Row.number_label(" ", 12, PhoneWindow.DIM)
		l.horizontal_alignment = part[1]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_one_line(l)
		under.add_child(l)
		c[part[0]] = l
	var line: HBoxContainer = _Row.periods(PERIODS, set_period)
	root.add_child(line)
	c["periods"] = line
	if opts.has("value"):
		var value := float(opts["value"])
		_want(key, CHANGED_MS if _values.has(key) and absf(float(_values[key]) - value) > 0.004 else FRESH_MS)
		_values[key] = value
	else:
		_want(key, FRESH_MS)
	_charts.append(c)
	_update(c)
	var pad := MarginContainer.new()
	pad.name = "ChartBox"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["margin_left", "margin_right"]:
		pad.add_theme_constant_override(side, 4)
	pad.add_theme_constant_override("margin_top", 4)
	pad.add_theme_constant_override("margin_bottom", 8)
	pad.add_child(root)
	return pad


static func _one_line(l: Label) -> void:
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func period() -> String:
	return _period


func set_period(p: String) -> void:
	if not PERIODS.has(p):
		return
	_period = p
	_prune()
	for c: Dictionary in _charts:
		_update(c)


## A made up line for the tester, under a "test:" key.
func feed(key: String, line: Dictionary) -> void:
	if key.begins_with(TEST):
		_put(key, line)


## What a graph shows now (tester): `box` is what chart() gave.
func state_of(box: Node) -> Dictionary:
	for c: Dictionary in _charts:
		if is_instance_valid(c["root"]) and (c["root"] as Node).get_parent() == box:
			var plot: Plot = c["plot"]
			return {"key": c["key"], "points": plot.line.size(), "paints": plot.paints, "message": plot.message,
				"high": (c["high"] as Label).text, "low": (c["low"] as Label).text, "note": (c["note"] as Label).text}
	return {}


# ------------------------------------------------------------------ the numbers

## The points of the chosen period, oldest first, as [t, v, ...]. days 0: all. A number that stands still between its
## points (step) starts at what it was when the period began and runs to now; a daily price shows its days only.
static func window(points: Array, now: float, days: float, step: bool) -> Array:
	var out: Array = []
	var start := now - days
	var before: Variant = null
	for i in range(0, points.size() - 1, 2):
		var t := float(points[i])
		if days > 0.0 and t < start - 0.001:
			before = points[i + 1]
			continue
		if step and before != null and out.is_empty() and t > start + 0.001:
			out.append_array([start, float(before)])
		out.append_array([t, float(points[i + 1])])
	if step and out.is_empty() and before != null:
		out.append_array([start, float(before)])
	if step and not out.is_empty() and float(out[out.size() - 2]) < now:
		out.append_array([now, float(out[out.size() - 1])])
	return out


## {first, last, high, low, change, percent (null from 0)} of a window with at least one point.
static func figures(points: Array) -> Dictionary:
	var first := float(points[1])
	var last := float(points[points.size() - 1])
	var high := first
	var low := first
	for i in range(1, points.size(), 2):
		high = maxf(high, float(points[i]))
		low = minf(low, float(points[i]))
	var percent: Variant = null
	if absf(first) > 0.0001:
		percent = (last - first) / absf(first) * 100.0
	return {"first": first, "last": last, "high": high, "low": low, "change": last - first, "percent": percent}


## The window as a line from 0 to 1 both ways. Flat numbers run through the middle.
static func shape(points: Array, f: Dictionary, step: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var t0 := float(points[0])
	var width := maxf(float(points[points.size() - 2]) - t0, 0.0001)
	var low := float(f["low"])
	var height := float(f["high"]) - low
	var last_y := 0.0
	for i in range(0, points.size(), 2):
		var x := clampf((float(points[i]) - t0) / width, 0.0, 1.0)
		var y := (float(points[i + 1]) - low) / height if height > 0.0001 else 0.5
		if step and i > 0 and not is_equal_approx(y, last_y):
			out.append(Vector2(x, last_y))
		out.append(Vector2(x, y))
		last_y = y
	return out


func _update(c: Dictionary) -> void:
	var key := String(c["key"])
	var opts: Dictionary = c["opts"]
	var unit := String(opts.get("unit", "money"))
	var tag := String(opts.get("tag", ""))
	var line: Dictionary = _lines.get(key, {})
	var points: Array = (line.get("points") as Array).duplicate() if line.get("points") is Array else []
	var now := float(line.get("now", 0.0))
	var step := bool(line.get("step", false))
	var day1 := int(line.get("day1", 0))
	if opts.has("value") and points.size() >= 2 and absf(float(points[points.size() - 1])
			- float(opts["value"])) > 0.004:
		if step and float(points[points.size() - 2]) < now:
			points.append_array([now, float(opts["value"])])   # the screen knows it is newer than the line
		else:
			points[points.size() - 1] = float(opts["value"])
	if c.has("value"):
		var shown: Variant = opts.get("value")
		if shown == null and points.size() >= 2:
			shown = points[points.size() - 1]
		(c["value"] as Label).text = text_of(float(shown), unit, tag) if shown != null else "..."
	_Row.show_period(c["periods"], _period)
	var plot: Plot = c["plot"]
	var days := float(DAYS[_period])
	var cut: Array = window(points, now, days, step)
	if points.size() < 4 or cut.size() < 4:
		var message := "No history yet"   # only after an answer
		if line.is_empty() and not key.begins_with(TEST):
			var waiting: bool = net.active and Time.get_ticks_msec() - int(_first.get(key, Time.get_ticks_msec())) < WAIT_MS
			message = "Asking..." if waiting else "Information unavailable."
		elif not bool(line.get("ok", true)):
			message = "Information unavailable."
		plot.set_line(PackedVector2Array(), PhoneWindow.DIM, hood.t(message))
		for part: String in ["note", "from", "high", "low"]:
			(c[part] as Label).text = " "
		return
	var f := figures(cut)
	var change := float(f["change"])
	var flat := absf(change) < 0.005
	var colour: Color = PhoneWindow.FG
	if not flat and not bool(opts.get("neutral", false)):
		colour = PhoneWindow.PAY_GREEN if change > 0.0 else UITheme.ERROR
	plot.set_line(shape(cut, f, step), colour, "")
	var first_day := floori(float(cut[0]) + 0.001) + day1
	var over: String = hood.t("in 1 day") if _period == "1D" else hood.t("in %d days") % int(days)
	if days <= 0.0 or float(cut[0]) > now - days + 0.5:
		over = (hood.t("since %s") % _cdate().day(floori(float(cut[0]) + 0.001) + 1, "")) if bool(_cdate().on()) else hood.t("since day %d") % first_day   # there is no more history than this
	var note: Label = c["note"]
	note.text = (hood.t("No change") if flat else change_text(change, f["percent"], unit, tag)) + " " + over
	note.add_theme_color_override("font_color", colour)
	(c["from"] as Label).text = _cdate().day(floori(float(cut[0]) + 0.001) + 1, hood.t("Day %d") % first_day)
	(c["low"] as Label).text = hood.t("Low %s") % text_of(float(f["low"]), unit, "")
	(c["high"] as Label).text = hood.t("High %s") % text_of(float(f["high"]), unit, "")


## "+$120 (+3.2%)": the sign says it too, not only the colour.
static func change_text(change: float, percent: Variant, unit: String, tag: String) -> String:
	var plus := "+" if change >= 0.0 else "-"
	var text := plus + text_of(absf(change), unit, tag)
	if percent != null:
		text += " (%s%.1f%%)" % [plus, absf(float(percent))]
	return text


static func text_of(value: float, unit: String, tag: String) -> String:
	match unit:
		"money":
			return GameState.format_money(roundi(value))
		"price":
			return "$%.2f" % value if absf(value - roundf(value)) >= 0.005 else GameState.format_money(roundi(value))
		"coins", "rigs":
			var text := str(roundi(value)) if absf(value - roundf(value)) < 0.005 else str(snappedf(value, 0.01))
			return text if tag == "" else text + " " + tag
		"xp":
			return "%d XP" % roundi(value)
		"points":
			return "%.1f" % value
	return str(roundi(value))


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
