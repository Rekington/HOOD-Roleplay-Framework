extends Node
## The Lucky 14's tables on screen (J59): Texas Hold'em and 8-ball for money. Client only. MIT, by Rekington.
## The flow and the buttons are adapted from SirWiseKnight's Better Casino (poker_hud.gd, billiards_match_control.gd),
## used with their written permission (2026-12-13), drawn again in the game's own look: UITheme, the game's buttons and
## the game's own blackjack card pictures. No picture or model of another mod is used.
## Server: hood_rp_server modules/casino_tables.gd, which holds the money and decides everything; this only asks and
## draws. Docs: docs/casino_tables.md. Does nothing while `casino_tables` is off or the server isn't ours.
##
## Poker: in a chair at the poker table the bottom of the screen is the table: the cards, every seat, your two cards and
## the buttons. The mouse is free there; hold the right mouse button to look around. Near the table, everybody sees the
## board on the felt. Three chairs are added to the game's three, the same as on the server (find_chairs there).
## 8-ball: at one of the pool tables Y sets up a bet or accepts one, N calls it off, the wheel picks the stake, Shift and
## the wheel who against. In a game, hold Y to put the cue ball where you look when it is in your hand.
##
## Poker night (`casino_events`): the same table with chips instead of dollars, no buy-in and no cash out; who isn't on the
## list is asked out of the chair. The dealer's standings are the second page of the winnings window.
##
## Watching: near a game you don't play in, the Z ring has WATCH (STOP WATCHING while you do). The same panels come up with
## nothing to press and the mouse stays yours. The server decides who may watch; opening any window ends it.
##
## The seats: the game's casino chair has its seat marker 36 cm under its seat, so everybody sat inside it. lift_seat()
## puts the marker right on this PC, before anybody sits: your own body goes there and is what the others see.
##
## Messages: see modules/casino_tables.gd. Shared: casino_seated. Z ring: views/interact.gd add_slice.
## For the tester: Engine.get_meta(&"hood_rp_casino_tables") is this node; preview(poker view, pool view) shows made up
## views without a table, controls() returns the named buttons and labels, preview({}, {}) ends it.
##
## Game parts used: Couch, casino_chair.tscn; BilliardTable.participants, sim, _local.mode, is_moving, cue_ball_local,
## ball_center_y; BilliardSim.half_play, head_spot, _spot_clear, pocketed; BilliardBallArt.base_color, IVORY, INK;
## blackjack_table.gd _face_tex, _back_tex, suit_of; Npc.character, stand_pose, CharacterVisual.set_seated, is_seated;
## Player.is_sitting, current_seat, try_stand, billiards_table, is_playing_billiards, camera; UIManager.gameplay_has_focus,
## open_stack, find_window; InputHints.publish; Couch.seated_eye_height, SitPoints/Sit_0; nodes named RouletteChair*.

const MOD := "hood_rp"
const META := &"hood_rp_casino_tables"
const FEATURE := "casino_tables"
const WINDOW := "hood_rp_casino_winnings"
const HINTS := &"hood_rp_casino"
const Blackjack := preload("res://scripts/props/casino/blackjack_table.gd")
const CHAIR_SCENE := "res://scenes/props/casino_chair.tscn"
const CHAIRS := ["PokerChair", "PokerChair2", "PokerChair3"]
## Keep in step with MORE_CHAIRS in modules/casino_tables.gd.
const MORE_CHAIRS := [["HoodRPPokerChair4", 1.38, 1.38], ["HoodRPPokerChair5", -1.38, 1.38], ["HoodRPPokerChair6", 1.38, -1.38]]
const ROULETTE_CHAIRS := "RouletteChair"
## Keep SEAT_TOP in step with modules/casino_tables.gd: how high the seat of casino_chair.tscn is. SEATED_EYE is the eye over
## the seat, where the head of the seated body is (the game had 0.92 over a marker that was too low).
const SEAT_TOP := 0.836
const SEATED_EYE := 0.8
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const SAY := ["Nice hand!", "Hurry up!", "I'm bluffing."]
const GROUPS := ["OPEN", "SOLIDS", "STRIPES"]
const SEATS := 6
const FOLD := 0
const CALL := 1
const RAISE := 2
const GAMES := {"poker": "Poker", "pool": "8-ball", "night": "Poker night", "league": "Pool league"}
const SAY_SECONDS := 4.0
const WATCH_START := 5.0   # metres, data/casino_watch.gd START
const WATCH_HINTS := &"hood_rp_casino_watch"
const RING := &"hood_rp_quick"   # views/interact.gd: the Z ring's window and its key
const WALK := 0   # billiard_local_control.gd Mode.WALK

var hood
var net: Node
var _poker := {}            # the last casino_poker
var _pool := {}             # the last casino_pool
var _preview := false
var _poker_at := 0
var _pool_at := 0
var _raise_to := 0
var _buy := 0
var _said := {}             # seat -> [text, msec]
var _free_mouse := false
var _table: Node3D
var _felt: Node3D
var _find_in := 0.0
var _watch_in := 0.0
var _slices := false
var _was_on := false
var _seated := {}           # npc -> its stand_pose before we sat it down
# 8-ball
var _setup_on := false
var _stake := 0
var _rival := 0             # 0 a guest, else a peer
var _placing := false
var _spot := Vector2.ZERO
var _marker: MeshInstance3D
# the HUD
var _root: Control
var _panel: PanelContainer
var _ui := {}               # name -> control
var _board: Array = []
var _mine: Array = []
var _seats: Array = []
var _pool_panel: PanelContainer
var _pool_sides: Array = []
var _win_box: VBoxContainer
var _winnings := {}


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	hood.ui.add_hud(_make_hud, MOD)
	hood.ui.window(WINDOW, "The Lucky 14", _build_winnings, {"width": 420, "on_open": func(_w: Node) -> void: _fill_winnings()})
	net.on("casino_poker", func(d: Variant) -> void: _on_poker(d if d is Dictionary else {}))
	net.on("casino_pool", func(d: Variant) -> void: _on_pool(d if d is Dictionary else {}))
	net.on("casino_poker_say", func(d: Variant) -> void:
		if d is Dictionary:
			_said[int(d.get("seat", -1))] = [String(d.get("text", "")), Time.get_ticks_msec()]
			_draw_poker())
	net.on("casino_winnings", func(d: Variant) -> void:
		_winnings = d if d is Dictionary else {}
		_open_winnings())
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			_clear())


func _exit_tree() -> void:
	_clear()
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _clear() -> void:
	_was_on = false
	_table = null
	_poker = {}
	_pool = {}
	_setup_on = false
	_placing = false
	_preview = false
	_said.clear()
	_give_mouse_back()
	InputHints.clear(HINTS)
	InputHints.clear(WATCH_HINTS)
	for npc: Variant in _seated.keys():
		_stand_up(npc)
	_seated.clear()
	if is_instance_valid(_felt):
		_felt.queue_free()
	if is_instance_valid(_marker):
		_marker.queue_free()
	_draw_poker()
	_draw_pool()


func is_on() -> bool:
	return net != null and net.active and net.feature_on(FEATURE)


# ------------------------------------------------------------------ for the tester

func preview(poker: Dictionary, pool: Dictionary) -> void:
	_preview = not poker.is_empty() or not pool.is_empty()
	_on_poker(poker)
	_on_pool(pool)


func controls() -> Dictionary:
	return _ui


func card_controls() -> Array:
	return _board + _mine


# ------------------------------------------------------------------ what the server says

func _on_poker(d: Dictionary) -> void:
	var before: Dictionary = _poker
	_poker = d
	_poker_at = Time.get_ticks_msec()
	if not d.is_empty() and not _preview:
		if int((d.get("board", []) as Array).size()) > int((before.get("board", []) as Array).size()) \
				or (bool(d.get("playing")) and not bool(before.get("playing", false))):
			_sound(&"card_deal")
		elif not bool(d.get("playing")) and bool(before.get("playing", false)):
			_sound(&"money")
	var limits := _raise_limits()
	if not _my_turn() or not before.get("turn") == d.get("turn") or _raise_to < limits.x:
		_raise_to = limits.x
	_draw_poker()
	_draw_felt()


## The poker night at this table, {} in a normal game.
func _night() -> Dictionary:
	return _poker.get("night", {})


## Dollars in a normal game, plain chips in a poker night: those are no money.
func _chips(amount: int) -> String:
	return str(amount) if not _night().is_empty() else GameState.format_money(amount)


func _on_pool(d: Dictionary) -> void:
	_pool = d
	_pool_at = Time.get_ticks_msec()
	if d.is_empty() or d.has("game") or d.has("offer"):
		_setup_on = false
	_draw_pool()


func _sound(id: StringName) -> void:
	if is_instance_valid(_table):
		Sfx.play_at(id, _table, -8.0)


func _you() -> int:
	return int(_poker.get("you", -1))


func _my_turn() -> bool:
	return _you() >= 0 and int(_poker.get("turn", -1)) == _you()


## Smallest and largest bet of this round a raise can go to.
func _raise_limits() -> Vector2i:
	if _you() < 0 or not _poker.has("seats"):
		return Vector2i.ZERO
	var seat: Dictionary = _poker["seats"][_you()]
	var most := int(seat.get("bet", 0)) + int(seat.get("stack", 0))
	return Vector2i(mini(int(_poker.get("highest", 0)) + int(_poker.get("min_raise", 0)), most), most)


func _at_table() -> bool:
	if _preview:
		return true
	var p := hood.player() as Player
	return p != null and p.is_sitting() and is_instance_valid(_table) and _is_our_chair(p.current_seat())


func _is_our_chair(seat: Node) -> bool:
	if seat == null or seat.get_parent() != _table.get_parent():
		return false
	if CHAIRS.has(String(seat.name)):
		return true
	for row: Array in MORE_CHAIRS:
		if String(seat.name) == String(row[0]):
			return true
	return false


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	if not _preview and not is_on():
		if _was_on:
			_clear()
		return
	_was_on = true
	_find_in -= delta
	if _find_in <= 0.0:
		_find_in = 1.0
		_find_table()
		_seat_guests()
		if bool(_night().get("stand", false)) and not _preview and _at_table():
			(hood.player() as Player).try_stand()   # the chair is needed for the poker night
	_watch_in -= delta
	if _watch_in <= 0.0:
		_watch_in = 0.25
		_tick_watch()
	var watching := bool(_poker.get("watching", false))
	var show: bool = not _poker.is_empty() and (watching or (bool(_poker.get("sitting", false)) and _at_table()))
	if is_instance_valid(_panel):
		if _panel.visible != show:
			_panel.visible = show
			_draw_poker()
		if show:
			_tick_clock()
	_mouse(show and not watching and not _preview)
	_tick_pool()


## Seated, the mouse is free for the buttons; hold the right button to look around.
func _mouse(wanted: bool) -> void:
	if not is_instance_valid(_root):
		return
	if not wanted:
		_give_mouse_back()
		return
	if not UIManager.gameplay_has_focus():
		_root.mouse_filter = Control.MOUSE_FILTER_IGNORE   # a window or the pause menu has the mouse
		return
	var look := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE if look else Control.MOUSE_FILTER_STOP   # STOP: moving it doesn't turn your head
	var mode := Input.MOUSE_MODE_CAPTURED if look else Input.MOUSE_MODE_VISIBLE
	_free_mouse = true
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


func _give_mouse_back() -> void:
	if not _free_mouse:
		return
	_free_mouse = false
	if is_instance_valid(_root):
		_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if UIManager.gameplay_has_focus():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------------ watching a game

func _watching() -> bool:
	return bool(_poker.get("watching", false)) or bool(_pool.get("watching", false))


## Is there something to watch right here? The server has the last word.
func _can_watch() -> bool:
	if _preview or not is_on() or _watching():
		return false
	var p := hood.player() as Player
	if p == null or p.is_dead() or p.is_sitting() or p.is_in_vehicle() or p.is_playing_billiards():
		return false
	if is_instance_valid(_table) and _you() < 0 and _near_to(p, _table) \
			and (_poker.get("seats", []) as Array).any(func(seat: Variant) -> bool: return seat is Dictionary and not seat.is_empty()):
		return true
	for node: Node in get_tree().get_nodes_in_group(&"billiard_table"):
		var table := node as BilliardTable
		if table != null and not table.participants.is_empty() and _near_to(p, table):
			return true
	return false


func _near_to(p: Player, what: Node3D) -> bool:
	var off := p.global_position - what.global_position
	return Vector2(off.x, off.z).length() <= WATCH_START and absf(off.y) < 2.5


func _watch(on: bool) -> void:
	net.request("casino_watch", {"on": on})
	if not on:   # gone at once here, the server's answer follows
		_poker.erase("watching")
		if _pool.has("watching"):
			_on_pool({})


## Any window but the Z ring, which is where STOP WATCHING is.
func _window_up() -> bool:
	var ring: Variant = UIManager.find_window(RING)
	for w: Variant in UIManager.open_stack:
		if is_instance_valid(w) and bool((w as Object).get(&"blocks_gameplay")) and not is_same(w, ring):
			return true
	return false


func _tick_watch() -> void:
	if _preview:
		return
	if not _slices and Engine.has_meta(&"hood_rp_interact"):
		_slices = true
		var menu: Variant = Engine.get_meta(&"hood_rp_interact")
		menu.call(&"add_slice", "casino_watch", {"label": "WATCH", "key": "", "order": 15, "show": _can_watch,
			"run": func() -> void: _watch(true)})
		menu.call(&"add_slice", "casino_unwatch", {"label": "STOP WATCHING", "key": "", "order": 15, "show": _watching,
			"run": func() -> void: _watch(false)})
	if _watching() and _window_up():
		_watch(false)
	if not UIManager.gameplay_has_focus():
		InputHints.clear(WATCH_HINTS)
	elif _watching():
		InputHints.publish(WATCH_HINTS, [[String(RING), "Stop watching"]], "Watching", UITheme.TEXT, 10)
	elif _can_watch():
		InputHints.publish(WATCH_HINTS, [[String(RING), "Watch the game"]], "", UITheme.TEXT, 1)
	else:
		InputHints.clear(WATCH_HINTS)


# ------------------------------------------------------------------ the room

## The poker table (by the pool tables beside it), our three chairs and the board on the felt.
func _find_table() -> void:
	if is_instance_valid(_table) and _table.is_inside_tree():
		return
	_table = null
	for node: Node in get_tree().get_nodes_in_group(&"billiard_table"):
		var up := node.get_parent()
		for k in 3:
			if up == null:
				break
			if up.has_node(^"PokerTable"):
				_table = up.get_node(^"PokerTable") as Node3D
				_add_chairs()
				_lift_seats()
				_draw_felt()
				return
			up = up.get_parent()


func _add_chairs() -> void:
	if not is_on():
		return
	var furniture := _table.get_parent()
	var scene := load(CHAIR_SCENE) as PackedScene
	for row: Array in MORE_CHAIRS:
		if scene == null or furniture.has_node(NodePath(String(row[0]))):
			continue
		var chair := scene.instantiate() as Node3D
		var off := Vector3(float(row[1]), 0.0, float(row[2]))
		chair.name = String(row[0])
		chair.transform = Transform3D(Basis.looking_at(-off.normalized(), Vector3.UP), _table.position + off)
		furniture.add_child(chair)
		chair.remove_from_group(&"placed_prop")


## Every casino chair round the poker and the roulette table. The blackjack chairs stay as the game has them: their table is
## lower (felt at 0.87), so a body on top of that seat would have its legs in the table.
func _lift_seats() -> void:
	if not is_on():
		return
	for node: Node in _table.get_parent().get_children():
		var chair := node as Couch
		if chair == null:
			continue
		if _is_our_chair(chair):
			lift_seat(chair)
			chair.seated_eye_height = SEATED_EYE
		elif String(chair.name).begins_with(ROULETTE_CHAIRS):
			lift_seat(chair)


## Puts the chair's seat marker on top of its seat. Never lowers one: if the game mends its chair, this does nothing.
static func lift_seat(chair: Node) -> void:
	var sit := chair.get_node_or_null(^"SitPoints/Sit_0") as Node3D
	if sit != null:
		sit.position.y = maxf(sit.position.y, SEAT_TOP)


## A plain guest has no seated pose of their own in the game: the ones the server says sit, sit.
func _seat_guests() -> void:
	var want := {}
	var paths: Variant = net.shared("casino_seated", [])
	if paths is Array and is_on():
		for path: Variant in paths:
			var npc := get_node_or_null(NodePath(String(path)))
			if npc != null:
				want[npc] = true
	for npc: Variant in _seated.keys():
		if not is_instance_valid(npc) or not want.has(npc):
			_stand_up(npc)
			_seated.erase(npc)
	for npc: Node in want:
		var body: Variant = npc.get(&"character")
		if body == null or not is_instance_valid(body) or bool(npc.call(&"is_dead")):
			continue
		if not _seated.has(npc):
			_seated[npc] = npc.get(&"stand_pose")
			npc.set(&"stand_pose", -1)   # leaning or smoking would play over it
		if not bool((body as Node).call(&"is_seated")):
			(body as Node).call(&"set_seated", true)


func _stand_up(npc: Variant) -> void:
	if not is_instance_valid(npc):
		return
	(npc as Node).set(&"stand_pose", _seated.get(npc, -1))
	var body: Variant = (npc as Node).get(&"character")
	if body != null and is_instance_valid(body):
		(body as Node).call(&"set_seated", false)


## The five cards and the pot on the table itself, for everybody around it.
func _draw_felt() -> void:
	if is_instance_valid(_felt):
		_felt.queue_free()
		_felt = null
	var board: Array = _poker.get("board", [])
	if _preview or not is_instance_valid(_table) or (board.is_empty() and int(_poker.get("pot", 0)) <= 0):
		return
	_felt = Node3D.new()
	_felt.name = "HoodRpFelt"
	_table.add_child(_felt)
	_felt.position.y = _table_top() + 0.01
	for k in board.size():
		var card := int(board[k])
		var pic := Sprite3D.new()
		pic.texture = Blackjack._face_tex(Blackjack.suit_of(card))
		pic.pixel_size = 0.0007
		pic.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3((k - 2) * 0.14, 0.0, 0.0))
		_felt.add_child(pic)
		var rank := Label3D.new()
		rank.text = RANKS[card % 13]
		UITheme.apply_label3d(rank, true)
		rank.font_size = 96
		rank.outline_size = 0
		rank.pixel_size = 0.0005
		rank.modulate = CardPic.ink(card)
		rank.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3((k - 2) * 0.14 - 0.035, 0.003, -0.06))
		_felt.add_child(rank)
	var pot := Label3D.new()
	pot.text = "Pot %s" % _chips(int(_poker.get("pot", 0)))
	UITheme.apply_label3d(pot, true)
	pot.font_size = 64
	pot.pixel_size = 0.001
	pot.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pot.position.y = 0.2
	pot.visible = int(_poker.get("pot", 0)) > 0
	_felt.add_child(pot)


## How high the model is, so the cards never lie inside the rail.
func _table_top() -> float:
	var top := 0.95
	for node: Node in _table.find_children("*", "MeshInstance3D", true, false):
		if is_instance_valid(_felt) and _felt.is_ancestor_of(node):
			continue
		var mesh := node as MeshInstance3D
		if mesh.mesh != null:
			var box := _table.global_transform.affine_inverse() * mesh.global_transform * mesh.mesh.get_aabb()
			top = maxf(top, box.end.y)
	return minf(top, 1.3)


# ------------------------------------------------------------------ the HUD

func _make_hud() -> Control:
	for list: Array in [_board, _mine, _seats, _pool_sides]:   # the game builds its HUD anew for every world
		list.clear()
	_ui.clear()
	_root = Control.new()
	_root.name = "HoodRpCasinoTables"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_make_poker()
	_make_pool()
	_draw_poker()
	_draw_pool()
	return _root


func _make_poker() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Poker"
	_panel.add_theme_stylebox_override("panel", UITheme.window_style(true))
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -12.0
	_panel.custom_minimum_size = Vector2(760, 0)
	_panel.visible = false
	_root.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)

	var head := _row(box)
	_ui["blinds"] = _label(head, "", UITheme.FONT_SM, UITheme.TEXT_DIM)
	_ui["status"] = _label(head, "", UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true)
	(_ui["status"] as Label).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(_ui["status"] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui["credit"] = _label(head, "Poker by SirWiseKnight", UITheme.FONT_SM, UITheme.TEXT_DIM)
	_ui["clock"] = ProgressBar.new()
	var clock := _ui["clock"] as ProgressBar
	clock.show_percentage = false
	clock.max_value = 1.0
	clock.step = 0.001
	clock.custom_minimum_size = Vector2(0, 4)
	clock.add_theme_stylebox_override("background", UITheme.flat(UITheme.PANEL, UITheme.PANEL, 0, 0, 2))
	clock.add_theme_stylebox_override("fill", UITheme.flat(UITheme.WARN, UITheme.WARN, 0, 0, 2))
	box.add_child(clock)

	var seats := _row(box)
	for i in SEATS:
		seats.add_child(_make_seat(i))

	var cards := _row(box)
	cards.add_theme_constant_override("separation", 8)
	for k in 5:
		_board.append(_card(cards, Vector2(50, 70)))
	var pot := VBoxContainer.new()
	pot.custom_minimum_size = Vector2(120, 0)
	pot.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_child(pot)
	_ui["pot"] = _label(pot, "", UITheme.FONT_LG, UITheme.MONEY, true)
	_ui["hand"] = _label(pot, "", UITheme.FONT_SM, UITheme.TEXT)
	for key: String in ["pot", "hand"]:
		(_ui[key] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for k in 2:
		_mine.append(_card(cards, Vector2(64, 90)))

	var acts := _row(box)
	_ui["acts"] = acts
	_button(acts, "fold", "FOLD", func() -> void: _act(FOLD, 0))
	_button(acts, "call", "CHECK", func() -> void: _act(CALL, 0), true)
	_button(acts, "less", "-", func() -> void: _step_raise(-1))
	_button(acts, "raise", "BET", func() -> void: _act(RAISE, _raise_to))
	_button(acts, "more", "+", func() -> void: _step_raise(1))
	_button(acts, "allin", "ALL IN", func() -> void: _act(RAISE, _raise_limits().y))

	var buy := _row(box)
	_ui["buy_row"] = buy
	_button(buy, "buy_less", "-", func() -> void: _step_buy(-100))
	_button(buy, "buy", "BUY IN", func() -> void: net.request("casino_poker_buy", {"amount": _buy}), true)
	_button(buy, "buy_more", "+", func() -> void: _step_buy(100))

	var vote := _row(box)
	_ui["vote_row"] = vote
	_ui["vote"] = _label(vote, "", UITheme.FONT_MD, UITheme.WARN)
	_button(vote, "yes", "YES", func() -> void: net.request("casino_poker_vote", {"yes": true}))
	_button(vote, "no", "NO", func() -> void: net.request("casino_poker_vote", {"yes": false}))

	var talk := _row(box)
	for k in SAY.size():
		_button(talk, "say%d" % k, "\"%s\"" % SAY[k], func() -> void: net.request("casino_poker_say", {"line": k}))
	_button(talk, "cash_out", "CASH OUT", _leave)
	_ui["look"] = _label(talk, "Hold RMB to look", UITheme.FONT_SM, UITheme.TEXT_DIM)
	_ui["watch"] = _label(talk, "Watching", UITheme.FONT_MD, UITheme.TEXT)


func _make_seat(i: int) -> Control:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(118, 84)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	frame.add_child(box)
	var who := _label(box, "", UITheme.FONT_SM, UITheme.TEXT, true)
	var chips := _label(box, "", UITheme.FONT_SM, UITheme.MONEY)
	var cards := HBoxContainer.new()
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 3)
	box.add_child(cards)
	var pics := [_card(cards, Vector2(24, 34)), _card(cards, Vector2(24, 34))]
	var last := _label(box, "", UITheme.FONT_SM, UITheme.TEXT_DIM)
	for l: Label in [who, chips, last]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
	_seats.append({"frame": frame, "who": who, "chips": chips, "cards": pics, "last": last})
	_ui["seat%d" % i] = frame
	return frame


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	return row


func _label(parent: Control, text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(parent: Control, key: String, text: String, pressed: Callable, main := false) -> void:
	var b := JuicyButton.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE   # space stands up, it must not press a button
	b.custom_minimum_size = Vector2(44, 32)
	if main:
		UITheme.apply_primary_button(b)
	else:
		UITheme.apply_item_button(b)
	b.pressed.connect(pressed)
	parent.add_child(b)
	_ui[key] = b


func _card(parent: Control, card_size: Vector2) -> Control:
	var c := CardPic.new()
	c.custom_minimum_size = card_size
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(c)
	return c


func _act(what: int, amount: int) -> void:
	if _my_turn():
		net.request("casino_poker_act", {"what": what, "amount": amount})


## Raise steps grow with the bet: $10 at first, then $25, then $100.
func _step_raise(way: int) -> void:
	var step := 10 if _raise_to < 100 else (25 if _raise_to < 500 else 100)
	var limits := _raise_limits()
	_raise_to = clampi(_raise_to + way * step, limits.x, limits.y)
	_draw_poker()


func _step_buy(by: int) -> void:
	var limits: Array = _poker.get("buy", [0, 0])
	_buy = clampi(_buy + by, int(limits[0]), int(limits[1]))
	_draw_poker()


func _leave() -> void:
	if _night().is_empty():   # a poker night has no cash out: you get up, and have a while to come back
		net.request("casino_poker_out", {})
	var p := hood.player() as Player
	if p != null and p.is_sitting() and not _preview:
		p.try_stand()


func _draw_poker() -> void:
	if not is_instance_valid(_panel) or _ui.is_empty() or not _poker.has("seats"):
		return
	var you := _you()
	var playing := bool(_poker.get("playing", false))
	var turn := int(_poker.get("turn", -1))
	var mode := String(_poker.get("mode", "cash"))
	var names: Array = _poker.get("names", [])
	var results: Array = _poker.get("results", [])
	var board: Array = _poker.get("board", [])
	var night := _night()
	var watching := bool(_poker.get("watching", false))
	_ui["blinds"].text = "%s  $%d / $%d" % ["Match" if mode == "match" else "Cash game", int(_poker.get("small", 0)), int(_poker.get("big", 0))]
	_ui["status"].text = _status(names, results)
	if not night.is_empty():
		_ui["blinds"].text = "Poker night  %d / %d" % [int(_poker.get("small", 0)), int(_poker.get("big", 0))]
	_ui["pot"].text = "Pot %s" % _chips(int(_poker.get("pot", 0))) if int(_poker.get("pot", 0)) > 0 else ""
	_ui["hand"].text = String(_poker.get("hand", ""))
	for k in 5:
		_board[k].show_card(int(board[k]) if k < board.size() else CardPic.EMPTY)
	var mine: Array = _poker.get("mine", [])
	for k in 2:
		_mine[k].visible = you >= 0
		_mine[k].show_card(int(mine[k]) if k < mine.size() else CardPic.EMPTY)

	for i in SEATS:
		var seat: Dictionary = _poker["seats"][i]
		var ui: Dictionary = _seats[i]
		var frame: PanelContainer = ui["frame"]
		var won: bool = results.any(func(r: Variant) -> bool: return r is Array and int(r[0]) == i)
		var edge: Color = UITheme.GOOD if won and not playing else (UITheme.ACCENT_BRIGHT if turn == i else UITheme.BORDER)
		frame.add_theme_stylebox_override("panel", UITheme.flat(UITheme.PANEL_HOVER if turn == i else UITheme.PANEL, edge, 1, 4))
		var folded: bool = playing and not bool(seat.get("in", false))
		frame.modulate = Color(1, 1, 1, 0.5 if seat.is_empty() or folded else 1.0)
		if seat.is_empty():
			ui["who"].text = "Free seat"
			ui["chips"].text = ""
			ui["last"].text = ""
			for pic: CardPic in ui["cards"]:
				pic.show_card(CardPic.EMPTY)
			continue
		ui["who"].text = String(names[i]) + ("  D" if int(_poker.get("button", -1)) == i else "")
		ui["chips"].text = _chips(int(seat["stack"])) + ("  bet %s" % _chips(int(seat["bet"])) if int(seat["bet"]) > 0 else "")
		var words := String(seat.get("last", ""))
		if not night.is_empty():
			words = words.replace("$", "")
		if bool(seat.get("out", false)):
			words = "AWAY"
		var said: Array = _said.get(i, [])
		if not said.is_empty() and Time.get_ticks_msec() - int(said[1]) < SAY_SECONDS * 1000.0:
			words = said[0]
		ui["last"].text = words
		var open: Array = seat.get("cards", [])
		for k in 2:
			var card := CardPic.EMPTY
			if open.size() == 2:
				card = int(open[k])
			elif i == you and mine.size() == 2:
				card = int(mine[k])
			elif int(seat.get("dealt", 0)) == 2 and not folded:
				card = CardPic.BACK
			ui["cards"][k].show_card(card)

	var my_turn := _my_turn()
	var limits := _raise_limits()
	var call_for := int(_poker.get("to_call", 0))
	var highest := int(_poker.get("highest", 0))
	var can_raise: bool = my_turn and limits.y > highest
	_ui["acts"].visible = you >= 0 and int((_poker["seats"][you] as Dictionary).get("stack", 0)) + (1 if playing else 0) > 0
	_ui["fold"].disabled = not my_turn
	_ui["call"].disabled = not my_turn
	_ui["call"].text = "CHECK" if call_for == 0 else "CALL %s" % _chips(call_for)
	_ui["raise"].disabled = not can_raise
	_ui["raise"].text = "%s %s" % ["BET" if highest == 0 else "RAISE", _chips(_raise_to)]
	_ui["less"].disabled = not can_raise or _raise_to <= limits.x
	_ui["more"].disabled = not can_raise or _raise_to >= limits.y
	_ui["allin"].disabled = not can_raise

	var buy: Array = _poker.get("buy", [0, 0])
	if _buy < int(buy[0]) or _buy > int(buy[1]):
		_buy = int(buy[0]) if mode != "cash" else clampi(500, int(buy[0]), int(buy[1]))
	var broke: bool = you >= 0 and int(_poker["seats"][you]["stack"]) == 0 and not (playing and bool(_poker["seats"][you]["in"]))
	_ui["buy_row"].visible = not watching and mode != "match" and night.is_empty() and (you < 0 or broke)
	_ui["buy"].text = "%s %s" % ["BUY IN" if you < 0 else "REBUY", GameState.format_money(_buy)]
	_ui["buy_less"].visible = int(buy[0]) != int(buy[1])
	_ui["buy_more"].visible = int(buy[0]) != int(buy[1])
	_ui["cash_out"].text = "CASH OUT" if you >= 0 and night.is_empty() else "STAND UP"
	_ui["cash_out"].visible = not watching
	_ui["look"].visible = not watching
	_ui["watch"].visible = watching
	for k in SAY.size():
		_ui["say%d" % k].visible = you >= 0

	var vote: Dictionary = _poker.get("vote", {})
	_ui["vote_row"].visible = not vote.is_empty() and you >= 0
	if not vote.is_empty():
		_ui["vote"].text = "%s  %d of %d" % ["Play a match?" if vote.get("what") == "signup" else "Back to a cash game?", int(vote.get("yes", 0)), int(vote.get("need", 0))]
		_ui["yes"].disabled = bool(vote.get("voted", false))
		_ui["no"].disabled = bool(vote.get("voted", false))


func _status(names: Array, results: Array) -> String:
	var mode := String(_poker.get("mode", "cash"))
	var turn := int(_poker.get("turn", -1))
	if bool(_poker.get("playing", false)):
		if turn == _you() and turn >= 0:
			return "Your turn"
		if turn >= 0:
			return "%s thinks..." % names[turn]
		return "Dealing..."
	if mode == "night" and not bool(_night().get("playing", false)):
		var left := maxi(0, ceili(float(_night().get("starts", 0)) - (Time.get_ticks_msec() - _poker_at) / 1000.0))
		return "Starts in %d:%02d" % [floori(left / 60.0), left % 60] if left > 0 else "Starting..."
	if mode == "signup":
		if int(_poker.get("starts", 0)) > 0:
			return "Match starts soon"
		return "Match: %d players needed" % int(_poker.get("need", 0))
	if not results.is_empty():
		var parts := PackedStringArray()
		for r: Array in results:
			if int(r[0]) < names.size() and String(names[int(r[0])]) != "":
				parts.append("%s won %s%s" % [names[int(r[0])], _chips(int(r[1])), ", %s" % r[2] if String(r[2]) != "" else ""])
		return "; ".join(parts)
	return "Next hand soon"


func _tick_clock() -> void:
	var left := float(_poker.get("left", 0.0)) - (Time.get_ticks_msec() - _poker_at) / 1000.0
	var clock := _ui["clock"] as ProgressBar
	clock.value = clampf(left / maxf(float(_poker.get("turn_time", 1.0)), 1.0), 0.0, 1.0) if int(_poker.get("turn", -1)) >= 0 else 0.0
	var night := _night()
	if not night.is_empty():
		if not bool(night.get("playing", false)):
			_ui["status"].text = _status(_poker.get("names", []), _poker.get("results", []))
		else:
			var rise := maxi(0, int(float(night.get("next", 0)) - (Time.get_ticks_msec() - _poker_at) / 1000.0))
			_ui["blinds"].text = "Poker night  %d / %d   up in %d:%02d" % [int(_poker.get("small", 0)), int(_poker.get("big", 0)),
				floori(rise / 60.0), rise % 60]
	for i: int in _said.keys():
		if Time.get_ticks_msec() - int(_said[i][1]) > SAY_SECONDS * 1000.0:
			_said.erase(i)
			_draw_poker()


# ------------------------------------------------------------------ 8-ball

func _make_pool() -> void:
	_pool_panel = PanelContainer.new()
	_pool_panel.name = "Pool"
	_pool_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pool_panel.add_theme_stylebox_override("panel", UITheme.window_style(true))
	_pool_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_pool_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pool_panel.offset_top = 12.0
	_pool_panel.visible = false
	_root.add_child(_pool_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_pool_panel.add_child(box)
	var row := _row(box)
	_ui["pool_row"] = row
	_pool_sides.append(_make_side(row))
	var mid := VBoxContainer.new()
	mid.custom_minimum_size = Vector2(110, 0)
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(mid)
	_ui["pool_pot"] = _label(mid, "", UITheme.FONT_LG, UITheme.MONEY, true)
	_ui["pool_clock"] = _label(mid, "", UITheme.FONT_SM, UITheme.TEXT_DIM, true)
	_pool_sides.append(_make_side(row))
	_ui["pool_note"] = _label(box, "", UITheme.FONT_MD, UITheme.TEXT)
	_ui["pool_watch"] = _label(box, "Watching", UITheme.FONT_SM, UITheme.TEXT)
	_ui["pool_credit"] = _label(box, "8-ball by SirWiseKnight", UITheme.FONT_SM, UITheme.TEXT_DIM)
	for key: String in ["pool_pot", "pool_clock", "pool_note", "pool_watch", "pool_credit"]:
		(_ui[key] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func _make_side(parent: Control) -> Dictionary:
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(frame)
	var box := VBoxContainer.new()
	frame.add_child(box)
	var who := _label(box, "", UITheme.FONT_MD, UITheme.TEXT, true)
	var group := _label(box, "", UITheme.FONT_SM, UITheme.TEXT_DIM)
	var balls := BallRow.new()
	box.add_child(balls)
	for l: Label in [who, group]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
	return {"frame": frame, "who": who, "group": group, "balls": balls}


func _pool_table() -> BilliardTable:
	var p := hood.player() as Player
	var table: Variant = p.billiards_table if p != null else null
	if table is BilliardTable and not _pool.is_empty() and String((table as Node).get_path()) == String(_pool.get("table", "")):
		return table
	return null


## The table we watch, for the balls that are down.
func _watched_table() -> BilliardTable:
	var path := String(_pool.get("table", ""))
	return get_node_or_null(NodePath(path)) as BilliardTable if path != "" and bool(_pool.get("watching", false)) else null


func _draw_pool() -> void:
	if not is_instance_valid(_pool_panel):
		return
	var game: Dictionary = _pool.get("game", {})
	var offer: Dictionary = _pool.get("offer", {})
	var note := ""
	_ui["pool_row"].visible = not game.is_empty()
	if not game.is_empty():
		var first := 1 if int(game.get("you", -1)) == 1 else 0   # you are always on the left
		for k in 2:
			var who := (first + k) % 2
			var side: Dictionary = _pool_sides[k]
			var lit := int(game["turn"]) == who
			side["who"].text = String(game["names"][who])
			side["group"].text = "BACK IN %d s" % int(game["away"][who]) if int(game["away"][who]) > 0 else GROUPS[int(game["groups"][who])]
			side["frame"].add_theme_stylebox_override("panel", UITheme.flat(UITheme.PANEL_HOVER if lit else UITheme.PANEL,
				UITheme.ACCENT_BRIGHT if lit else UITheme.BORDER, 1, 6))
			side["frame"].modulate = Color(1, 1, 1, 1.0 if lit else 0.6)
		_ui["pool_pot"].text = GameState.format_money(int(game["stake"]) * 2)
		note = String(game.get("note", ""))
	elif not offer.is_empty():
		var stake := GameState.format_money(int(offer["stake"]))
		if bool(offer.get("to_me", false)):
			note = "%s bets you %s on 8-ball" % [offer["from"], stake]
		elif bool(offer.get("mine", false)):
			note = "Waiting for %s: %s" % [offer["to"], stake]
		else:
			note = "%s bets %s %s" % [offer["from"], offer["to"], stake]
	elif _pool.has("over"):
		note = String(_pool["over"])
	elif _setup_on:
		note = "Bet %s against %s" % [GameState.format_money(_stake_now()), _rival_name()]
	_ui["pool_note"].text = note
	_ui["pool_watch"].visible = bool(_pool.get("watching", false))
	_pool_panel.visible = note != "" or not game.is_empty()


func _stakes() -> Array:
	return _pool.get("stakes", [50])


func _stake_now() -> int:
	var stake := int(_stakes()[clampi(_stake, 0, _stakes().size() - 1)])
	return mini(stake, int(_pool.get("guest_max", stake))) if _rival == 0 else stake


## Who you can bet against: the players at the table, then one of the casino's guests (0).
func _rivals() -> Array:
	var out: Array = []
	for row: Variant in _pool.get("rivals", []):
		if row is Array:
			out.append(int(row[0]))
	out.append(0)
	return out


func _rival_name() -> String:
	for row: Variant in _pool.get("rivals", []):
		if row is Array and int(row[0]) == _rival:
			return String(row[1])
	return "a guest"


func _tick_pool() -> void:
	var table := _pool_table()
	if not _preview and table == null and not _pool.has("game") and not bool(_pool.get("watching", false)):
		if is_instance_valid(_pool_panel):
			_pool_panel.visible = false
		_setup_on = false
		InputHints.clear(HINTS)
		_show_marker(null)
		return
	var game: Dictionary = _pool.get("game", {})
	if not game.is_empty():
		var shown := table if table != null else _watched_table()
		var since := (Time.get_ticks_msec() - _pool_at) / 1000.0
		var rolling := bool(game.get("rolling", false))
		_ui["pool_clock"].text = "ROLLING" if rolling else "%s%d s" % ["BREAK  " if bool(game["breaking"]) else "", maxi(0, ceili(float(game["clock"]) - since))]
		for k in 2:
			var who := ((1 if int(game.get("you", -1)) == 1 else 0) + k) % 2
			var away := int(game["away"][who])
			if away > 0:
				_pool_sides[k]["group"].text = "BACK IN %d s" % maxi(0, ceili(away - since))
			_pool_sides[k]["balls"].show_group(int(game["groups"][who]), shown.sim.pocketed if shown != null else 0)
	if table == null:
		_show_marker(null)
		return
	var focus := UIManager.gameplay_has_focus()
	var mine: bool = not game.is_empty() and int(game["you"]) == int(game["turn"])
	var in_hand: bool = mine and int(game["hand"]) != 0 and not table.is_moving() and _walking(table)
	if _placing and (not in_hand or not focus):
		_placing = false
	elif in_hand and focus and Input.is_physical_key_pressed(KEY_Y):
		_placing = true
		_spot = _look_spot(table, int(game["hand"]) == 2)
	elif _placing:
		_placing = false
		net.request("casino_pool_place", {"x": _spot.x, "y": _spot.y})
	_show_marker(table if _placing else null)
	_publish_hints(game, in_hand)


func _walking(table: BilliardTable) -> bool:
	var local: Variant = table._local
	return local != null and is_instance_valid(local) and int((local as Node).get(&"mode")) == WALK


func _publish_hints(game: Dictionary, in_hand: bool) -> void:
	var offer: Dictionary = _pool.get("offer", {})
	var rows: Array = []
	if _setup_on:
		rows = [["Wheel", "Stake"], ["Shift+Wheel", "Who"], ["Y", "Send the bet"], ["N", "Cancel"]]
	elif _placing:
		rows = [["Look", "Move the cue ball"], ["Let go of Y", "Put it here"]]
	elif bool(offer.get("to_me", false)):
		rows = [["Y", "Accept"], ["N", "Decline"]]
	elif bool(offer.get("mine", false)):
		rows = [["N", "Call it off"]]
	elif in_hand:
		rows = [["RMB", "Aim"], ["Hold Y", "Place the cue ball"]]
	elif game.is_empty() and offer.is_empty():
		rows = [["RMB", "Aim"], ["Hold R", "Re-rack"], ["Y", "Bet on a game"]]
	elif not game.is_empty() and int(game["you"]) == int(game["turn"]):
		rows = [["RMB", "Aim"]]
	# the game's own rows stay while you aim: they explain the cue
	var table := _pool_table()
	if rows.is_empty() or (table != null and not _walking(table) and not _setup_on):
		InputHints.clear(HINTS)
	else:
		InputHints.publish(HINTS, rows, "8-ball for money", UITheme.TEXT, 20)


## Y and N at a pool table, and the wheel while you set up a bet.
func _input(event: InputEvent) -> void:
	if _pool.is_empty() or _preview or not is_on() or not UIManager.gameplay_has_focus() or _pool_table() == null:
		return
	var used := false
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).physical_keycode
		if key == KEY_Y:
			used = _yes()
		elif key == KEY_N:
			used = _no()
	elif _setup_on and event is InputEventMouseButton and event.pressed:
		var way := 0
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			way = 1
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			way = -1
		if way != 0:
			used = true
			if Input.is_key_pressed(KEY_SHIFT):
				var list := _rivals()
				_rival = int(list[posmod(list.find(_rival) + way, list.size())])
			else:
				_stake = clampi(_stake + way, 0, _stakes().size() - 1)
			Sfx.play_ui(&"ui_click", -14.0)
			_draw_pool()
	if used:
		get_viewport().set_input_as_handled()


func _yes() -> bool:
	var offer: Dictionary = _pool.get("offer", {})
	if not offer.is_empty():
		if bool(offer.get("to_me", false)):
			net.request("casino_pool_answer", {"yes": true})
		return true
	if _pool.has("game"):
		return false   # held: the cue ball (_tick_pool)
	if _setup_on:
		_setup_on = false
		net.request("casino_pool_offer", {"to": _rival, "stake": _stake_now()})
	else:
		_setup_on = true
		if not _rivals().has(_rival) or _rival == 0:
			_rival = int(_rivals()[0])
	_draw_pool()
	return true


func _no() -> bool:
	var offer: Dictionary = _pool.get("offer", {})
	if bool(offer.get("to_me", false)) or bool(offer.get("mine", false)):
		net.request("casino_pool_answer", {"yes": false})
		return true
	if _setup_on:
		_setup_on = false
		_draw_pool()
		return true
	return false


## Where you look on the cloth, kept on the table (and behind the line for a break).
func _look_spot(table: BilliardTable, behind_line: bool) -> Vector2:
	var cam := (hood.player() as Player).camera
	var from := table.to_local(cam.global_position)
	var way := table.global_basis.inverse() * -cam.global_basis.z
	var at := table.cue_ball_local()
	if way.y < -0.01:
		var hit := from + way * ((table.ball_center_y() - from.y) / way.y)
		at = Vector2(hit.x, hit.z)
	var edge: Vector2 = table.sim.half_play - Vector2.ONE * (BilliardSim.BALL_RADIUS * 1.2)
	at = at.clamp(-edge, edge)
	if behind_line:
		at.x = minf(at.x, table.sim.head_spot().x)
	return at


## A see-through ball where the cue ball would go: green when it fits, red when another ball is in the way.
func _show_marker(table: BilliardTable) -> void:
	if table == null:
		if is_instance_valid(_marker):
			_marker.queue_free()
		_marker = null
		return
	if not is_instance_valid(_marker) or _marker.get_parent() != table:
		_show_marker(null)
		_marker = MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = BilliardSim.BALL_RADIUS
		ball.height = BilliardSim.BALL_RADIUS * 2.0
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_marker.mesh = ball
		_marker.material_override = look
		table.add_child(_marker)
	_marker.position = Vector3(_spot.x, table.ball_center_y(), _spot.y)
	var fits := table.sim._spot_clear(_spot, BilliardSim.CUE)
	(_marker.material_override as StandardMaterial3D).albedo_color = Color(UITheme.GOOD if fits else UITheme.ERROR, 0.6)


# ------------------------------------------------------------------ the winnings list

## The dealer's talk closes in the same moment: open once it has gone, once more shortly after if needed.
func _open_winnings() -> void:
	await get_tree().create_timer(0.2).timeout
	hood.ui.open(WINDOW)
	await get_tree().create_timer(0.3).timeout
	var w = UIManager.find_window(WINDOW)
	if w == null or not w.is_open:
		hood.ui.open(WINDOW)


func _build_winnings(box: VBoxContainer, _w: Node) -> void:
	_win_box = box


func _fill_winnings() -> void:
	if not is_instance_valid(_win_box):
		return
	for child in _win_box.get_children():
		_win_box.remove_child(child)
		child.queue_free()
	if String(_winnings.get("show", "mine")) == "events":
		_fill_events(_winnings.get("events", {}))
		return
	var recent: Array = _winnings.get("recent", [])
	if recent.is_empty():
		_win_box.add_child(hood.ui.text("Nothing played yet.", true))
		return
	_win_box.add_child(hood.ui.text("Poker %s    8-ball %s" % [_signed(int(_winnings.get("poker", 0))), _signed(int(_winnings.get("pool", 0)))]))
	if int(_winnings.get("night", 0)) != 0 or int(_winnings.get("league", 0)) != 0:
		_win_box.add_child(hood.ui.text("Poker nights %s    League %s" % [_signed(int(_winnings.get("night", 0))), _signed(int(_winnings.get("league", 0)))]))
	_win_box.add_child(hood.ui.text("Games: %d    Best: %s" % [int(_winnings.get("played", 0)), _signed(int(_winnings.get("best", 0)))], true))
	_win_box.add_child(hood.ui.rule())
	for row: Variant in recent:
		if row is Array and row.size() >= 2:
			_win_box.add_child(hood.ui.text("%s  %s" % [GAMES.get(row[0], "8-ball"), _signed(int(row[1]))]))


## The dealer's standings: the next poker night, the league table and who won last time. Names as this player knows them.
func _fill_events(d: Dictionary) -> void:
	var night: Dictionary = d.get("night", {})
	if bool(night.get("playing", false)):
		_win_box.add_child(hood.ui.text("Poker night: playing now"))
	elif not night.is_empty():
		_win_box.add_child(hood.ui.text("Poker night %s, $%d" % [night.get("when", ""), int(night.get("fee", 0))]))
		_win_box.add_child(hood.ui.text("%d on the list%s" % [int(night.get("names", 0)), ", you too" if bool(night.get("you", false)) else ""], true))
	else:
		_win_box.add_child(hood.ui.text(_next("Poker night", String(d.get("next_night", "")))))
	_winners(d.get("last_night", []))
	_win_box.add_child(hood.ui.rule())
	var league: Dictionary = d.get("league", {})
	if league.is_empty():
		_win_box.add_child(hood.ui.text(_next("Pool league", String(d.get("next_league", "")))))
	else:
		_win_box.add_child(hood.ui.text("Pool league ends %s" % league.get("ends", "")))
		_win_box.add_child(hood.ui.text("%d players    Prizes %s" % [int(league.get("names", 0)), GameState.format_money(int(league.get("pot", 0)))], true))
		for row: Variant in league.get("rows", []):
			if row is Array and row.size() >= 5:
				_win_box.add_child(hood.ui.text("%d. %s  %d points  %d won, %d lost" % [int(row[0]), row[1], int(row[2]), int(row[3]), int(row[4])]))
	_winners(d.get("last_league", []))


func _next(what: String, at: String) -> String:
	return "%s: none planned" % what if at == "" else "%s %s" % [what, at]


func _winners(rows: Array) -> void:
	if rows.is_empty():
		return
	_win_box.add_child(hood.ui.text("Last time", true))
	for row: Variant in rows:
		if row is Array and row.size() >= 3:
			_win_box.add_child(hood.ui.text("%d. %s  %s" % [int(row[0]), row[1], GameState.format_money(int(row[2]))]))


static func _signed(amount: int) -> String:
	return ("+" if amount >= 0 else "-") + GameState.format_money(absi(amount))


# ------------------------------------------------------------------ drawn parts

## One playing card: the game's blackjack card with the rank in the corners, its back, or an empty place.
class CardPic extends Control:
	const BACK := -1
	const EMPTY := -2

	var card := EMPTY

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	static func ink(of: int) -> Color:
		var suit := clampi(floori(of / 13.0), 0, 3)
		return Color(0.78, 0.06, 0.08) if suit == 1 or suit == 2 else Color(0.06, 0.06, 0.08)

	func show_card(which: int) -> void:
		if which != card:
			card = which
			queue_redraw()

	func _draw() -> void:
		var all := Rect2(Vector2.ZERO, size)
		if card == EMPTY:
			draw_rect(all, Color(1, 1, 1, 0.04))
			draw_rect(all, UITheme.BORDER, false, 1.0)
			return
		if card == BACK:
			draw_texture_rect(Blackjack._back_tex(), all, false)
			return
		draw_texture_rect(Blackjack._face_tex(Blackjack.suit_of(card)), all, false)
		var font := UITheme.font_title()
		var px := maxi(10, roundi(size.y * 0.26))
		var text: String = RANKS[card % 13]
		draw_string(font, Vector2(size.x * 0.08, font.get_ascent(px) * 0.95), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink(card))


## The balls of one group in a row; the ones that are down fade.
class BallRow extends Control:
	const R := 8.0

	var _group := -1
	var _down := -1

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(8.0 * (R * 2.0 + 3.0), R * 2.0 + 4.0)

	func show_group(group: int, down: int) -> void:
		if group != _group or down != _down:
			_group = group
			_down = down
			queue_redraw()

	func _draw() -> void:
		if _group <= 0:
			return
		var list: Array = [1, 2, 3, 4, 5, 6, 7, 8] if _group == 1 else [9, 10, 11, 12, 13, 14, 15, 8]
		for k in list.size():
			var n := int(list[k])
			var at := Vector2(R + 1.0 + k * (R * 2.0 + 3.0), size.y * 0.5)
			var a := 0.18 if (_down >> n) & 1 == 1 else 1.0
			draw_circle(at, R, Color(BilliardBallArt.IVORY if n > 8 else BilliardBallArt.base_color(n), a))
			if n > 8:
				draw_rect(Rect2(at - Vector2(R * 0.8, R * 0.5), Vector2(R * 1.6, R)), Color(BilliardBallArt.base_color(n), a))
			draw_circle(at, R * 0.5, Color(BilliardBallArt.IVORY, a))
			var font := UITheme.font_title()
			var text := str(n)
			var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
			draw_string(font, at + Vector2(-wide * 0.5, 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(BilliardBallArt.INK, a))
