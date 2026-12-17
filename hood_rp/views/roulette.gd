extends Node
## Roulette at the Lucky 14 on screen (J59). Client only. By Rekington. All rights reserved (private test build, see LICENSE).
## The betting types are adapted from SirWiseKnight's Better Casino, used with their permission; no picture or model of
## another mod is used. Server: hood_rp_server modules/roulette.gd, which holds the money and the limits. Docs:
## docs/roulette.md. Does nothing until a server of ours shares `casino_roulette`.
##
## The game's own roulette screen stays as it is: click the felt to bet, the wheel of the mouse for the chip, READY. This
## puts the server's line bets on the felt (patches/roulette_*.gd: they light up, take chips and pay like the others) and
## adds the betting window at the left edge, over the wheel and never over the felt: your bets with what each pays, a
## button to take a chip back, what is down, the limits and the last numbers.
##
## Messages: see modules/roulette.gd. Shared: casino_roulette, casino_roulette_last.
## For the tester: Engine.get_meta(&"hood_rp_roulette") is this node; preview(model) shows the window with made up bets
## without a table, controls() returns its parts, preview({}) ends it.
##
## Game parts used: RouletteTable (group casino_roulette) _hud, local_seat, view, can_bet, zone_name, zone_pays, payout,
## client_take; RouletteHud _closing, _hover, _prompt.

const MOD := "hood_rp"
const META := &"hood_rp_roulette"
const WINDOW := "hood_rp_roulette_mine"
const SCRIPT := "res://scripts/props/casino/roulette_table.gd"
const GROUP := &"casino_roulette"
const CREDIT := "Bets by SirWiseKnight"
const EVERY := 0.2
const WIDTH := 264.0
const ROW := 34.0
const ROWS_SHOWN := 6
const REDS := [1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]
const RED_INK := Color(1.0, 0.36, 0.32)   # as the game's roulette screen writes a red number

var hood
var net: Node
var _script: GDScript
var _lines_hash := 0         # of the lines on the felt here, 0: none
var _line_count := 0
var _tick := 0.0
var _table: Node
var _root: Control
var _panel: PanelContainer
var _ui := {}
var _drawn := 0
var _preview := false
var _mine := {}
var _mine_box: VBoxContainer


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	process_priority = 100   # after the game's roulette screen looked what the mouse is over
	Engine.set_meta(META, self)
	hood.ui.add_hud(_make_hud, MOD)
	hood.ui.window(WINDOW, "Roulette", _build_mine, {"width": 360, "on_open": func(_w: Node) -> void: _fill_mine()})
	net.on("roulette_mine", func(d: Variant) -> void:
		_mine = d if d is Dictionary else {}
		_open_mine())
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_clear())


func _exit_tree() -> void:
	_clear()
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _clear() -> void:
	_put_lines({})
	_preview = false
	_table = null
	_drop_panel()


## What the server shares, {} while the switch is off there or the server isn't ours.
func _rules() -> Dictionary:
	if net == null or not net.active:
		return {}
	var d: Variant = net.shared("casino_roulette", {})
	return d if d is Dictionary else {}


# ------------------------------------------------------------------ the lines on the felt

func _put_lines(rules: Dictionary) -> void:
	var rows: Variant = rules.get("lines", [])
	var now := hash(rows) if rows is Array and not rows.is_empty() else 0
	if now == _lines_hash:
		return
	if _script == null:
		_script = load(SCRIPT) as GDScript
	if _script == null or not _script.get_script_constant_map().has("__HOOD_RP_LINES"):
		return   # the game changed and our patch isn't in: its own bets still work
	_lines_hash = now
	var by_id := {}
	if now != 0:
		for row: Variant in rows:
			if row is Array and row.size() >= 8 and row[2] is Array and int(row[0]) >= 100:
				by_id[int(row[0])] = {"name": String(row[1]), "nums": row[2], "pays": int(row[3]),
					"rect": Rect2(float(row[4]), float(row[5]), float(row[6]), float(row[7]))}
	_script.call(&"__hood_rp_set_lines", by_id)
	_line_count = by_id.size()


func line_count() -> int:
	return _line_count


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	_keep_prompt_off()
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = EVERY
	var rules := _rules()
	_put_lines(rules)
	if _preview:
		return
	_table = _my_table() if not rules.is_empty() else null
	if _table == null:
		_drop_panel()
		return
	var hud := _table.get(&"_hud") as Control
	if not is_instance_valid(_panel) or _panel.get_parent() != hud:
		_drop_panel()
		_make_panel(hud)
	_draw(_model(_table, rules))


## The table you sit at, once its screen is up.
func _my_table() -> Node:
	for table: Node in get_tree().get_nodes_in_group(GROUP):
		if not table.has_method(&"local_seat") or int(table.call(&"local_seat")) < 0:
			continue
		var hud: Variant = table.get(&"_hud")
		if is_instance_valid(hud) and hud is Control and not bool(hud.get(&"_closing")):
			return table
	return null


## The mouse on our window is not on the felt behind it.
func _keep_prompt_off() -> void:
	if _preview or not is_instance_valid(_panel) or not is_instance_valid(_table) or not _panel.is_visible_in_tree():
		return
	var hud: Variant = _table.get(&"_hud")
	if not is_instance_valid(hud) or not _panel.get_global_rect().has_point(_panel.get_global_mouse_position()):
		return
	hud.set(&"_hover", -1)
	var prompt: Variant = hud.get(&"_prompt")
	if is_instance_valid(prompt):
		prompt.call(&"hide_prompt")


## Everything the window shows: {bets: [[id, name, pays, stake]], down, best, can_take, player, table, all, last}.
func _model(table: Node, rules: Dictionary) -> Dictionary:
	var seat := int(table.call(&"local_seat"))
	var view: Dictionary = table.call(&"view")
	var all: Array = view.get("bets", [])
	var bets: Array = []
	var down := 0
	var everybody := 0
	for i in all.size():
		for id: int in all[i]:
			var stake := 0
			for chip: int in all[i][id]:
				stake += chip
			everybody += stake
			if i == seat:
				down += stake
				bets.append([id, String(table.call(&"zone_name", id)), int(table.call(&"zone_pays", id)), stake])
	var best := 0
	for n in 37:
		var back := 0
		for bet: Array in bets:
			back += int(table.call(&"payout", bet[0], bet[3], n))
		best = maxi(best, back)
	var last: Dictionary = net.shared("casino_roulette_last", {})
	return {"bets": bets, "down": down, "best": best, "can_take": bool(table.call(&"can_bet")), "player": int(rules.get("player", 0)),
		"table": int(rules.get("table", 0)), "all": everybody, "last": last.get(String(table.get_path()), [])}


# ------------------------------------------------------------------ the window

func _make_hud() -> Control:
	_root = Control.new()
	_root.name = "HoodRpRoulette"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return _root


func _drop_panel() -> void:
	if is_instance_valid(_panel):
		_panel.queue_free()
	_panel = null
	_ui = {}
	_drawn = 0


func _make_panel(parent: Control) -> void:
	_panel = PanelContainer.new()
	_panel.name = "HoodRpRouletteBets"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP   # a click here is no bet on the felt behind it
	_panel.add_theme_stylebox_override("panel", UITheme.window_style(true))
	_panel.custom_minimum_size = Vector2(WIDTH, 0)
	parent.add_child(_panel)
	_panel.grow_horizontal = Control.GROW_DIRECTION_END
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)
	_ui["title"] = _label(box, "Your bets", UITheme.FONT_LG, UITheme.TEXT, true)
	_ui["credit"] = _label(box, CREDIT, UITheme.FONT_SM, UITheme.TEXT_DIM)
	_ui["hint"] = _label(box, "Click a number or a line", UITheme.FONT_SM, UITheme.TEXT_DIM)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_ui["scroll"] = scroll
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 2)
	scroll.add_child(list)
	_ui["list"] = list
	_ui["down"] = _label(box, "", UITheme.FONT_MD, UITheme.MONEY, true)
	_ui["best"] = _label(box, "", UITheme.FONT_SM, UITheme.TEXT)
	_ui["limits"] = _label(box, "", UITheme.FONT_SM, UITheme.TEXT_DIM)
	var last := HBoxContainer.new()
	last.add_theme_constant_override("separation", 7)
	box.add_child(last)
	_ui["last"] = last


func _draw(d: Dictionary) -> void:
	var now := hash(d)
	if _ui.is_empty() or now == _drawn:
		return
	_drawn = now
	var list := _ui["list"] as VBoxContainer
	_empty(list)
	var bets: Array = d["bets"]
	for bet: Array in bets:
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(0, ROW - 2.0)
		list.add_child(row)
		var what := _label(row, String(bet[1]), UITheme.FONT_SM, UITheme.TEXT)
		what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		what.clip_text = true
		_label(row, "%d:1" % int(bet[2]), UITheme.FONT_SM, UITheme.TEXT_DIM)
		_label(row, GameState.format_money(int(bet[3])), UITheme.FONT_SM, UITheme.MONEY)
		var less := JuicyButton.new()
		less.text = "-"
		less.tooltip_text = "Take a chip back"
		less.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		less.focus_mode = Control.FOCUS_NONE   # space is READY, it must not press a button
		less.custom_minimum_size = Vector2(32, ROW - 4.0)
		less.disabled = not bool(d["can_take"])
		UITheme.apply_item_button(less)
		less.pressed.connect(_take.bind(int(bet[0])))
		row.add_child(less)
	(_ui["scroll"] as Control).custom_minimum_size = Vector2(0, ROW * mini(bets.size(), ROWS_SHOWN))
	(_ui["scroll"] as Control).visible = not bets.is_empty()
	(_ui["hint"] as Control).visible = bets.is_empty()
	(_ui["down"] as Label).text = "%s down" % GameState.format_money(int(d["down"]))
	(_ui["best"] as Label).text = "Best spin: %s" % GameState.format_money(int(d["best"]))
	(_ui["best"] as Control).visible = not bets.is_empty()
	(_ui["limits"] as Label).text = "Limit %s, table %s of %s" % [GameState.format_money(int(d["player"])),
		GameState.format_money(int(d["all"])), GameState.format_money(int(d["table"]))]
	var last := _ui["last"] as HBoxContainer
	_empty(last)
	last.visible = not (d["last"] as Array).is_empty()
	for n: Variant in (d["last"] as Array).slice(0, 9):
		_label(last, str(int(n)), UITheme.FONT_SM, UITheme.GOOD if int(n) == 0 else (RED_INK if REDS.has(int(n)) else UITheme.TEXT), true)
	# placed again each time: it shrinks with the list, too
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT, Control.PRESET_MODE_MINSIZE, 16)


func _take(id: int) -> void:
	if is_instance_valid(_table) and not _preview:
		_table.call(&"client_take", id)


func _empty(box: Control) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _label(parent: Control, text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


# ------------------------------------------------------------------ how am I doing (the dealer opens it)

func _open_mine() -> void:
	await get_tree().create_timer(0.2).timeout   # the talk closes first
	hood.ui.open(WINDOW)


func _build_mine(box: VBoxContainer, _w: Node) -> void:
	_mine_box = box


func _fill_mine() -> void:
	if not is_instance_valid(_mine_box):
		return
	_empty(_mine_box)
	var recent: Array = _mine.get("recent", [])
	if recent.is_empty():
		_mine_box.add_child(hood.ui.text("Nothing played yet.", true))
		return
	_mine_box.add_child(hood.ui.text("All in all %s" % _signed(int(_mine.get("net", 0)))))
	_mine_box.add_child(hood.ui.text("Spins: %d    Best: %s" % [int(_mine.get("spins", 0)), _signed(int(_mine.get("best", 0)))], true))
	_mine_box.add_child(hood.ui.rule())
	for row: Variant in recent:
		if row is Array and row.size() >= 2:
			_mine_box.add_child(hood.ui.text("%d  %s" % [int(row[0]), _signed(int(row[1]))]))


static func _signed(amount: int) -> String:
	return ("+" if amount >= 0 else "-") + GameState.format_money(absi(amount))


# ------------------------------------------------------------------ for the tester

func preview(model: Dictionary) -> void:
	_drop_panel()
	_preview = not model.is_empty() and is_instance_valid(_root)
	if _preview:
		_make_panel(_root)
		_draw(model)


func controls() -> Dictionary:
	return _ui
