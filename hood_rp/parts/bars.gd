extends Node
## The three street bars on this computer (F8.4, feature `bars`; server modules/bars.gd, docs/bars.md). MIT, by Rekington.
##
## - The line and bar of a step at a bar (bar_step), as leaning on a shop has.
## - What guests ordered, on the screen of who pours (bar_orders).
## - A bar that is being smashed up or is shut looks it, for everybody: seats on their side, bottles and glasses gone, a
##   crash now and then while it goes on. The shared value `bars` says how far (0..4); at 0 everything is as it was.
## Only looks: nothing here decides anything, and on a server that isn't ours nothing happens.
## Game parts used: the children of City/Props/corner_street_bar*, Interactable.enabled, Sfx.play_at.

const FEATURE := "bars"
const KEY := "bars"
const STAGES := 4
const POLL := 0.5
const CRASH_EVERY := 2.4
const CRASHES: Array[StringName] = [&"destroy", &"pole_impact", &"melee_hit", &"breached_door"]
const SEATS := ["StoolRed", "Chair4", "StoolRed2", "Chair42", "StoolRed3", "Chair43", "StoolRed4", "Chair44"]
const GLASS := ["Bottle", "Cocktail", "Whisky", "Cup3", "Champagne", "Bottle1", "SodaCup", "Whisky2", "Cocktail2", "Bottle2", "Cup",
	"Champagne2", "Bottle12", "Cup32", "Cocktail3", "SodaCup2"]
const FALLEN := PI * 0.47
const FALLEN_LIFT := 0.22

var hood: Node
var net: Node
var _step := {}            # {seconds, from (what was done), label, stop, ms}
var _orders := {}          # {name, rows}
var _hud: Control = null
var _label: Label = null
var _back: ColorRect = null
var _fill: ColorRect = null
var _panel: PanelContainer = null
var _panel_text: Label = null
var _poll := 0.0
var _crash := 0.0
var _looks := {}           # bar id -> {node, stage}
var _was := {}             # node -> {place: Transform3D} | {shown: bool} | {enabled: bool}


func setup(hood_in: Node, net_in: Node) -> void:
	hood = hood_in
	net = net_in
	net.on("bar_step", _on_step)
	net.on("bar_orders", _on_orders)
	net.active_changed.connect(func(_on: bool) -> void:
		_step = {}
		_orders = {}
		_show()
		_look())
	hood.ui.add_hud(_make_hud, "hood_rp")


func _exit_tree() -> void:
	for id: String in _looks:
		var bar: Variant = _looks[id]["node"]
		if is_instance_valid(bar):
			wreck(bar, 0)


func _on_step(d: Variant) -> void:
	_step = {}
	if d is Dictionary and bool((d as Dictionary).get("on", false)):
		var data := d as Dictionary
		_step = {"seconds": maxf(float(data.get("seconds", 5.0)), 0.5), "from": clampf(float(data.get("done", 0.0)), 0.0, 1.0),
			"label": String(data.get("label", "")), "stop": String(data.get("stop", "")), "ms": Time.get_ticks_msec()}
	_show()


func _on_orders(d: Variant) -> void:
	_orders = {}
	if d is Dictionary and bool((d as Dictionary).get("on", false)) and (d as Dictionary).get("rows") is Array:
		_orders = {"name": String((d as Dictionary).get("name", "")), "rows": (d as Dictionary)["rows"]}
	_show()


# ------------------------------------------------------------------ the screen

## Where the step at a shop has its line and bar (views/territory.gd), and the orders at the left.
func _make_hud() -> Control:
	var root := Control.new()
	root.name = "HoodRpBarHud"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.offset_left = -200.0
	box.offset_right = 200.0
	box.offset_top = -190.0
	box.offset_bottom = -150.0
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_label = hood.ui.text("", false)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_label)
	_back = ColorRect.new()
	_back.color = UITheme.PANEL_LIGHT
	_back.custom_minimum_size = Vector2(320, 8)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_back)
	_fill = ColorRect.new()
	_fill.color = UITheme.ACCENT
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill.size = Vector2(0, 8)
	_back.add_child(_fill)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", UITheme.flat(Color(UITheme.PANEL, 0.86), UITheme.BORDER, 1, 8, UITheme.RADIUS_WINDOW))
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_panel.offset_left = 24.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_END
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(_panel)
	_panel_text = hood.ui.text("", false)
	_panel_text.autowrap_mode = TextServer.AUTOWRAP_OFF   # a wrapping one is a column one letter wide in here
	_panel_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_panel_text)
	_hud = root
	_show()
	return root


func _show() -> void:
	if not is_instance_valid(_hud):
		return
	_label.visible = not _step.is_empty()
	_back.visible = not _step.is_empty()
	_panel.visible = not _orders.is_empty()
	if not _orders.is_empty():
		var lines := PackedStringArray([String(_orders["name"]).to_upper()])
		for row: Variant in _orders["rows"]:
			if row is Array and (row as Array).size() == 2:
				lines.append("%s   $%d" % [hood.t(String(row[0])), int(row[1])])
		if lines.size() == 1:
			lines.append(hood.t("Nobody waits."))
		_panel_text.text = "\n".join(lines)
	_hud.visible = not _step.is_empty() or not _orders.is_empty()
	_draw_step()


func _draw_step() -> void:
	if _step.is_empty() or not is_instance_valid(_hud):
		return
	var from := float(_step["from"])
	var done := clampf(from + float(Time.get_ticks_msec() - int(_step["ms"])) / (float(_step["seconds"]) * 1000.0), 0.0, 1.0)
	_label.text = "%s   (%s)" % [String(hood.t(String(_step["label"]))).to_upper(), hood.t(String(_step["stop"]))]
	_fill.size = Vector2(_back.size.x * done, _back.size.y)


# ------------------------------------------------------------------ how the bars look

func _process(delta: float) -> void:
	_draw_step()
	_poll -= delta
	_crash -= delta
	if _poll > 0.0:
		return
	_poll = POLL
	_look()


func _look() -> void:
	var bars: Dictionary = {}
	if net != null and net.active and net.feature_on(FEATURE) and net.shared(KEY, {}) is Dictionary:
		bars = net.shared(KEY, {})
	for id: String in _looks.keys():
		if not bars.has(id):
			if is_instance_valid(_looks[id]["node"]):
				wreck(_looks[id]["node"], 0)
			_looks.erase(id)
	var props: Node = WorldRuntime.current.get_node_or_null(^"City/Props") if is_instance_valid(WorldRuntime.current) else null
	for id: String in bars:
		if props == null or not bars[id] is Dictionary:
			continue
		var row: Dictionary = bars[id]
		var bar := props.get_node_or_null(NodePath(String(row.get("node", "?")).validate_node_name())) as Node3D
		if bar == null:
			continue
		var stage := clampi(int(row.get("broken", 0)), 0, STAGES)
		var had: Dictionary = _looks.get(id, {})
		if had.is_empty() or not is_instance_valid(had["node"]) or had["node"] != bar or int(had["stage"]) != stage:
			_looks[id] = {"node": bar, "stage": stage}
			wreck(bar, stage)
		if bool(row.get("smashing", false)) and _crash <= 0.0:
			_crash = CRASH_EVERY * randf_range(0.6, 1.3)
			Sfx.play_at(CRASHES.pick_random(), bar, -2.0, randf_range(0.8, 1.15), 45.0)


## Seats over and glass gone for this stage: 0 puts everything back exactly, STAGES is all of it.
func wreck(bar: Node3D, stage: int) -> void:
	for i: int in SEATS.size():
		_topple(bar.find_child(SEATS[i], true, false), stage * SEATS.size() > i * STAGES, i)
	for i: int in GLASS.size():
		_hide_thing(bar.find_child(GLASS[i], true, false), stage * GLASS.size() > i * STAGES)
	for node: Variant in _was.keys():
		if not is_instance_valid(node):
			_was.erase(node)


## Only what you see of it falls over, and nobody can sit on it: what you bump into stays where the game has it.
func _topple(seat: Node, over: bool, i: int) -> void:
	if seat == null:
		return
	var model := seat.get_node_or_null(^"Model") as Node3D
	if model != null:
		if over and not _was.has(model):
			_was[model] = {"place": model.transform}
			var turned := Basis(Vector3.UP, i * 1.3) * Basis(Vector3.RIGHT, FALLEN)
			model.transform = Transform3D(turned * model.transform.basis, model.transform.origin + Vector3(0, FALLEN_LIFT, 0))
		elif not over and _was.has(model):
			model.transform = _was[model]["place"]
			_was.erase(model)
	var use := seat.get_node_or_null(^"Interactable")
	if use != null and use.get(&"enabled") is bool:
		if over and not _was.has(use):
			_was[use] = {"enabled": use.get(&"enabled")}
			use.set(&"enabled", false)
		elif not over and _was.has(use):
			use.set(&"enabled", _was[use]["enabled"])
			_was.erase(use)


func _hide_thing(node: Node, gone: bool) -> void:
	var thing := node as Node3D
	if thing == null:
		return
	if gone and not _was.has(thing):
		_was[thing] = {"shown": thing.visible}
		thing.visible = false
	elif not gone and _was.has(thing):
		thing.visible = bool(_was[thing]["shown"])
		_was.erase(thing)
