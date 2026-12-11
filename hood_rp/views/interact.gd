extends Node
## The Z radial: RP actions on another player (docs/interact_menu.md). By Rekington. All rights reserved (private test build, see LICENSE). Design:
## docs/research/menus_voice_hud_and_kastel_quest.md sections 2 and 3.
##
## - Z (hold): the RP actions radial, aimed at the player you look at (within REACH metres, in front of the camera).
##   Hold Z, move the mouse toward an action, let go of Z: that action runs. A quick tap of Z leaves the radial open to
##   click; Z again or Esc closes it. Nobody in front of you: a toast says so and nothing opens.
##   Actions ("player" entries): INTRODUCE YOURSELF (intro_offer {to}, feature `intros`), SHOW ID CARD
##   (card_show {to}), GIVE YOUR NUMBER (number_give {to}, feature `messages`), HIRE TO MOVE and GIVE CASE ACCESS
##   (views/cases.gd, features `courier_hire` and `cargo_cases`), SEARCH and ROB (views/robbery.gd, feature
##   `robbery`; greyed out as coming soon while that feature is off), CUFF / UNCUFF (views/cuffs.gd), GIVE ITEM
##   greyed out as coming soon.
## - F5 had a "You" window of "self" entries until 2026-12-10. Every row in it had a home of its own already, so it
##   was folded into the HOOD RP menu: F5 opens F3 on ME (views/main_menu.gd, which reads the F5 key now).
##   EDIT MY DESCRIPTION lives in F3 ME, MY ID CARD is F7, HANDS UP is H, the radio and its channel rows are F2,
##   KEYS is F3 CONTROLS, cases and hires are phone pages (Jobs > Courier). add() refuses every "self" entry, and the
##   old ids in MOVED_OUT, so an older caller (views/hands_up.gd, views/radio.gd) can't make a second home again.
## The key is the InputMap action hood_rp_quick (Z) from parts/binds.gd, rebindable.
## The client only names the target; the server checks the distance, the target and everything else for every
## action (hood_rp_server modules/intros.gd, characters.gd, interact.gd, cases.gd, courier_hire.gd, robbery.gd,
## cuffs.gd) and answers with its own toasts.
##
## A number given to you (number_given {from, face, number}) opens the small "Phone number" window: SAVE CONTACT
## sends the texts module's own text_contact {with: number, name}; its answer (text_result) is shown by
## views/texts.gd.
##
## Hooks for other systems (animations, robbery, cuffs, cases): Engine.get_meta(&"hood_rp_interact") is this node.
##   add(id, entry)      add an action or replace one with the same id (the placeholders "search", "rob" and
##                       "hands_up" are replaced this way by views/robbery.gd and views/hands_up.gd, which load
##                       before this file and so call add() deferred; "give_item" is still a placeholder). entry:
##                         label: String      button text, CAPITALS like the game's buttons
##                         who: "player"      the Z radial ("self" is refused: F5 is the F3 menu now)
##                         run: Callable      run(peer: int): the target's peer id; the radial closes first. Ask
##                                            the server; never decide on the client.
##                         order: int         position (lower first; on the radial clockwise from the top); kept
##                                            from the replaced entry if left out
##                         feature: String    only while this server feature is on ("" = always)
##                         soon: bool         shown greyed out with "coming soon", not pressable
##   remove(id)
##   on_no_target(id, fn)    fn() -> bool, asked in order of id when Z finds no player in front; true = it
##                           handled the key (views/body_bags.gd: Z at a dead body). An invalid Callable removes it.
##   target_peer() -> int    the player the radial would aim at right now (0 = nobody)
##   entries(who) -> Array   the entries shown now for "player" (the radial), in order ("self": always empty)
##
## The radial is drawn with the game's own pieces only: a game window (hood.ui.window, which also frees the mouse
## and blocks gameplay keys like every game window), the game's item rows (UITheme.apply_item_button on JuicyButton,
## with its hover and click sounds) placed on a ring, and the game's fonts. The action the mouse points at is shown
## pressed (the item row's own pressed look). No custom art.
##
## Why Z: the game binds F1 (camera), F3 (debug), F4 (HUD) and letters (GameConfig.DEFAULT_KEYS,
## autoload/game_config.gd); Z is not one of them (parts/binds.gd checks every key against the game's binds and shows
## a clash in red). Z also checks that nobody is typing on the phone (parts/phone_keys.gd).
##
## Game pieces used: UIManager.find_window / gameplay_has_focus / is_chat_composing / local_player
## (autoload/ui_manager.gd); the "player" group, Player.peer_id, is_dead(), is_downed() and ragdoll_grab_position()
## (player/player.gd); Viewport.get_camera_3d / get_mouse_position / warp_mouse; UITheme (ui/ui_theme.gd) and
## JuicyButton (ui/juicy_button.gd).

const RADIAL := &"hood_rp_quick"             # Z: the player in front of you
const NUMBER_WINDOW := &"hood_rp_number_given"
const QUICK := &"hood_rp_quick"       # Z by default (parts/binds.gd, rebindable)
const REACH := 3.0             # metres, the server's range for handshakes, ID cards and numbers
const AIM_CONE := 0.6          # radians either side of where the camera looks (~35 degrees)
const CHEST := Vector3(0, 1.2, 0)
const CONTACT_NAME_MAX := 24   # hood_rp_server modules/texts.gd CONTACT_NAME_MAX
## Ids that have a home elsewhere (KEYS: F3 CONTROLS; cases and hires: Jobs > Courier on the phone; the old F5 rows:
## F3 ME, F7, H, F2). Refused by add(), as is every "self" entry.
const MOVED_OUT := ["keys", "my_cases", "my_hires", "describe", "my_id", "hands_up", "radio"]
## The radial: ring size, the ellipse the rows sit on, one row's size, and the mouse distance from the middle
## below which nothing is picked.
const RING_SIZE := Vector2(600, 380)
const RING_RADIUS := Vector2(200, 140)
const SLICE_SIZE := Vector2(196, 38)
const DEADZONE := 36.0
## A release of Z sooner than this after the press is a tap: the radial stays open to click.
const TAP_MS := 250

var hood
var net: Node
var _actions := {}             # id -> entry (see add)
var _no_target := {}           # id -> Callable() -> bool (see on_no_target)
var _radial_box: VBoxContainer
var _ring: Control
var _slices: Array = []        # [{id, button, angle}] on the radial now
var _picked := ""              # the radial slice the mouse points at ("" = none)
var _target := 0               # the player aimed at when the radial opened (0 = nobody)
var _opened_ms := 0
var _held := false             # Z is still down since it opened the radial
var _given := {}               # the number in the "Phone number" window {from, face, number}
var _given_box: VBoxContainer
var _given_name: LineEdit


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_interact", self)
	hood.ui.window(RADIAL, "RP actions", _build_radial, {"width": int(RING_SIZE.x) + 40, "on_open": _on_radial_open,
		"on_close": _on_radial_close})
	hood.ui.window(NUMBER_WINDOW, "Phone number", _build_given, {"width": 400, "on_open": _on_given_open,
		"on_close": func(_w: Node) -> void: _given = {}})
	net.on("number_given", _on_number_given)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			hood.ui.close(RADIAL)
			hood.ui.close(NUMBER_WINDOW))
	_add_builtins()


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_interact") and Engine.get_meta(&"hood_rp_interact") == self:
		Engine.remove_meta(&"hood_rp_interact")


# ------------------------------------------------------------------ actions

func add(id: String, entry: Dictionary) -> void:
	if MOVED_OUT.has(id) or String(entry.get("who", "")) != "player":
		return   # one home per thing: these live in F3, on a key of their own or on the phone
	var e := entry.duplicate()
	var old: Dictionary = _actions.get(id, {})
	if not e.has("order"):
		e["order"] = int(old.get("order", 100 + _actions.size()))
	e["id"] = id
	_actions[id] = e
	_redraw()


func remove(id: String) -> void:
	_actions.erase(id)
	_redraw()


## Z with nobody in front: `fn` may take the key instead of the "Nobody in front of you" toast.
func on_no_target(id: String, fn: Callable) -> void:
	if fn.is_valid():
		_no_target[id] = fn
	else:
		_no_target.erase(id)


## The entries shown now for "player" (the Z radial), in order. "self" is always empty now.
func entries(who: String) -> Array:
	return _list(who)


func _add_builtins() -> void:
	add("introduce", {"label": "INTRODUCE YOURSELF", "who": "player", "order": 10, "feature": "intros",
		"run": func(peer: int) -> void: _ask("intro_offer", peer)})
	add("show_id", {"label": "SHOW ID CARD", "who": "player", "order": 20,
		"run": func(peer: int) -> void: _ask("card_show", peer)})
	add("give_number", {"label": "GIVE YOUR NUMBER", "who": "player", "order": 30, "feature": "messages",
		"run": func(peer: int) -> void: _ask("number_give", peer)})
	# cargo cases and courier hires (views/cases.gd; the server checks the courier, the cases and the range)
	add("hire_courier", {"label": "HIRE TO MOVE", "who": "player", "order": 40, "feature": "courier_hire",
		"run": func(peer: int) -> void: _cases_call(&"offer_hire", peer)})
	add("case_access", {"label": "GIVE CASE ACCESS", "who": "player", "order": 45, "feature": "cargo_cases",
		"run": func(peer: int) -> void: _cases_call(&"give_access", peer)})
	# replaced by views/robbery.gd (feature `robbery`) and views/hands_up.gd once they register
	add("search", {"label": "SEARCH", "who": "player", "order": 60, "soon": true})
	add("rob", {"label": "ROB", "who": "player", "order": 70, "soon": true})
	add("give_item", {"label": "GIVE ITEM", "who": "player", "order": 80, "soon": true})


## views/cases.gd, through its Engine meta (nothing happens if that view is missing).
func _cases_call(method: StringName, peer: int) -> void:
	var view = Engine.get_meta(&"hood_rp_cases") if Engine.has_meta(&"hood_rp_cases") else null
	if view != null and view.has_method(method):
		view.call(method, peer)


func _ask(channel: String, peer: int) -> void:
	if net.request(channel, {"to": peer}):
		hood.log_info("interact: %s sent to peer %d" % [channel, peer], "hood_rp")


func _run(id: String) -> void:
	var e: Dictionary = _actions.get(id, {})
	var run: Variant = e.get("run")
	if bool(e.get("soon", false)) or not run is Callable or not (run as Callable).is_valid():
		return
	var peer := _target
	if peer <= 0:
		return
	hood.ui.close(RADIAL)
	(run as Callable).call(peer)


## Entries for "player" or "self" that apply on this server, in order.
func _list(who: String) -> Array:
	var out: Array = []
	for e: Dictionary in _actions.values():
		if String(e.get("who", "")) != who:
			continue
		var feature := String(e.get("feature", ""))
		if feature != "" and not net.feature_on(feature):
			continue
		out.append(e)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["order"]) < int(b["order"]))
	return out


func _redraw() -> void:
	if _is_open(RADIAL):
		_refresh_radial()


# ------------------------------------------------------------------ the keys and the target

func _unhandled_input(event: InputEvent) -> void:
	if not net.active:
		return
	if InputMap.has_action(QUICK) and event.is_action_pressed(QUICK) and not event.is_echo():
		_press_z()


## Z let go: run the action the mouse points at. Read in _input, as the radial window is open by then.
func _input(event: InputEvent) -> void:
	if not _held or not InputMap.has_action(QUICK) or not event.is_action_released(QUICK):
		return
	_held = false
	if not _is_open(RADIAL):
		return
	get_viewport().set_input_as_handled()
	if _picked != "":
		_run(_picked)
	elif Time.get_ticks_msec() - _opened_ms >= TAP_MS:
		hood.ui.close(RADIAL)   # held and let go on nothing: cancelled
	# a tap: the radial stays open to click


func _press_z() -> void:
	if _is_open(RADIAL):
		hood.ui.close(RADIAL)
		get_viewport().set_input_as_handled()
		return
	if not _can_open():
		return
	get_viewport().set_input_as_handled()
	var peer := target_peer()
	if peer <= 0:
		var ids: Array = _no_target.keys()
		ids.sort()
		for id: Variant in ids:
			var fn: Callable = _no_target[id]
			if fn.is_valid() and bool(fn.call()):
				return
		hood.ui.toast(hood.t("Nobody in front of you. Look at a player within 3 m."), 0)
		return
	_target = peer
	_opened_ms = Time.get_ticks_msec()
	_held = true
	hood.ui.open(RADIAL)


func _can_open() -> bool:
	return not UIManager.is_chat_composing() and UIManager.gameplay_has_focus() and not _phone_typing()


## A key as the game writes it (parts/binds.gd), `fallback` if that part is missing.
func _key_text(id: String, fallback: String) -> String:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	return String(binds.key_text(id)) if binds != null and binds.has_method(&"key_text") else fallback


func _phone_typing() -> bool:
	var keys = Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null
	return keys != null and keys.has_method(&"typing") and bool(keys.typing())


## The living (or downed) player in front of the camera within REACH metres of us: the smallest angle off the
## camera's line of sight wins, nearer breaking ties. A downed body is aimed at by its hips
## (Player.ragdoll_grab_position). 0 when nobody is there.
func target_peer() -> int:
	var me = UIManager.local_player
	if me == null or not is_instance_valid(me) or not me is Node3D:
		return 0
	var cam := get_viewport().get_camera_3d()
	var from: Vector3 = cam.global_position if cam != null else (me as Node3D).global_position + CHEST
	var look: Vector3 = -cam.global_transform.basis.z if cam != null else -(me as Node3D).global_transform.basis.z
	var best := 0
	var best_score := INF
	for node: Node in get_tree().get_nodes_in_group(&"player"):
		var body := node as Player
		# downed players count (robbery: ROB on a downed body); the dead don't
		if body == null or body == me or body.peer_id <= 0 or (body.is_dead() and not body.is_downed()):
			continue
		var aim_at := body.ragdoll_grab_position() if body.is_downed() else body.global_position + CHEST
		var feet := body.ragdoll_grab_position() if body.is_downed() else body.global_position
		var distance := (me as Node3D).global_position.distance_to(feet)
		if distance > REACH:
			continue
		var to := aim_at - from
		if to.length() < 0.01:
			continue
		var angle := look.angle_to(to)
		if angle > AIM_CONE:
			continue
		var score := angle + distance * 0.05
		if score < best_score:
			best_score = score
			best = body.peer_id
	return best


func _target_name(peer: int) -> String:
	var names = Engine.get_meta(&"hood_rp_names") if Engine.has_meta(&"hood_rp_names") else null
	var shown := String(names.name_of_peer(peer)) if names != null else ""
	return shown if shown != "" else "???"


func _is_open(window: StringName) -> bool:
	var w = UIManager.find_window(window)
	return w != null and w.is_open


# ------------------------------------------------------------------ Z: the RP actions radial

func _build_radial(box: VBoxContainer, _w: Node) -> void:
	_radial_box = box


func _on_radial_open(_w: Node) -> void:
	_picked = ""
	_refresh_radial()
	_center_mouse.call_deferred()


## The mouse starts in the middle of the ring, so only a move toward an action picks it.
func _center_mouse() -> void:
	await get_tree().process_frame
	if is_instance_valid(_ring) and _ring.is_visible_in_tree():
		get_viewport().warp_mouse(_ring_middle())
	_pick("")


## The middle of the ring in viewport pixels (the mouse's own space).
func _ring_middle() -> Vector2:
	return _ring.get_global_transform_with_canvas() * (_ring.size / 2.0)


func _on_radial_close(_w: Node) -> void:
	_held = false
	_picked = ""
	_slices.clear()


func _refresh_radial() -> void:
	if not is_instance_valid(_radial_box):
		return
	for child in _radial_box.get_children():
		_radial_box.remove_child(child)
		child.queue_free()
	_slices.clear()
	_ring = Control.new()
	_ring.name = "Ring"
	_ring.custom_minimum_size = RING_SIZE
	_ring.mouse_filter = Control.MOUSE_FILTER_PASS
	_radial_box.add_child(_ring)
	var middle := RING_SIZE / 2.0
	var head := _head("Looking at", _target_name(_target))
	head.custom_minimum_size = Vector2(SLICE_SIZE.x, 0)
	head.size = Vector2(SLICE_SIZE.x, 60)
	head.position = middle - head.size / 2.0
	for l: Node in head.get_children():
		if l is Label:
			(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			(l as Label).custom_minimum_size = Vector2(SLICE_SIZE.x, 0)
	_ring.add_child(head)
	var list := _list("player")
	var n := list.size()
	for i in n:
		var e: Dictionary = list[i]
		var angle := -PI / 2.0 + TAU * float(i) / float(maxi(n, 1))   # clockwise from the top
		var b := _row(e)
		b.toggle_mode = true
		b.custom_minimum_size = SLICE_SIZE
		b.size = SLICE_SIZE
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.clip_text = true
		b.position = middle + Vector2(cos(angle), sin(angle)) * RING_RADIUS - SLICE_SIZE / 2.0
		b.mouse_entered.connect(_pick.bind(String(e["id"])))
		_ring.add_child(b)
		_slices.append({"id": String(e["id"]), "button": b, "angle": angle, "soon": bool(e.get("soon", false))})
	_radial_box.add_child(hood.ui.rule())
	var hint: String = hood.t("Hold %s, point at an action, let go. Tap %s to click instead. Esc closes.") % [
		_key_text("quick", "Z"), _key_text("quick", "Z")]
	var h := _label(hint, UITheme.FONT_SM, UITheme.TEXT_MUTED)
	h.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.custom_minimum_size = Vector2(RING_SIZE.x, 0)
	_radial_box.add_child(h)
	_pick(_picked)


## While the radial shows: the slice in the mouse's direction from the middle is picked.
func _process(_delta: float) -> void:
	if _slices.is_empty() or not is_instance_valid(_ring) or not _ring.is_visible_in_tree():
		return
	var off := get_viewport().get_mouse_position() - _ring_middle()
	if off.length() < DEADZONE:
		if _picked != "" and not _hovered(_picked):
			_pick("")
		return
	var aim := atan2(off.y / RING_RADIUS.y, off.x / RING_RADIUS.x)   # on the ellipse, as the rows are placed
	var best := ""
	var best_gap := INF
	for s: Dictionary in _slices:
		if bool(s["soon"]):
			continue
		var gap := absf(angle_difference(aim, float(s["angle"])))
		if gap < best_gap:
			best_gap = gap
			best = String(s["id"])
	if best != _picked:
		_pick(best)


func _hovered(id: String) -> bool:
	for s: Dictionary in _slices:
		if String(s["id"]) == id and is_instance_valid(s["button"]):
			return (s["button"] as Button).is_hovered()
	return false


## Shows `id` pressed (the item row's own pressed look) and every other slice not.
func _pick(id: String) -> void:
	_picked = ""
	for s: Dictionary in _slices:
		var b: Button = s["button"]
		if not is_instance_valid(b):
			continue
		var on: bool = String(s["id"]) == id and not bool(s["soon"])
		b.set_pressed_no_signal(on)
		if on:
			_picked = id


# ------------------------------------------------------------------ pieces

## Caption over a line, like the ID card's fields (small muted title-font caption).
func _head(caption: String, line: String) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap: String = hood.t(caption)
	v.add_child(_label(cap.to_upper(), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	var l := _label(line, UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(320, 0)
	v.add_child(l)
	return v


## One action: the game's item row (UITheme.apply_item_button) on a JuicyButton for its sounds. Coming soon:
## the row's own disabled look, with "coming soon" after the label.
func _row(e: Dictionary) -> Button:
	var b := JuicyButton.new()
	var label: String = hood.t(String(e.get("label", "?")))
	var soon := bool(e.get("soon", false))
	if soon:
		var later: String = hood.t("coming soon")
		label = "%s   (%s)" % [label, later]
	b.text = label
	b.name = "Action_" + String(e.get("id", ""))
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 38)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.apply_item_button(b)
	b.add_theme_font_override("font", UITheme.font_title())
	b.add_theme_font_size_override("font_size", UITheme.FONT_MD)
	b.add_theme_color_override("font_disabled_color", UITheme.TEXT_MUTED)
	b.disabled = soon
	b.play_sound = not soon   # no hover sound on a row that does nothing yet
	if not soon:
		b.pressed.connect(_run.bind(String(e["id"])))
	return b


## A label in the game's own fonts (UITheme.make_label); server values are never machine-translated.
func _label(text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ------------------------------------------------------------------ a number given to you

func _on_number_given(data: Variant) -> void:
	if not data is Dictionary or String(data.get("number", "")) == "":
		return
	var face := String(data.get("face", ""))
	if face == "":
		face = "Someone"
	hood.log_info("number_given from peer %d" % int(data.get("from", 0)), "hood_rp")
	var w = UIManager.find_window(NUMBER_WINDOW)
	var open: bool = w != null and w.is_open
	if UIManager.has_blocking_window() and not open:
		hood.ui.toast(hood.t("%s gives you their number: %s.") % [face, String(data["number"])], 0)
		return
	_given = (data as Dictionary).duplicate()
	_given["face"] = face
	if open:
		_on_given_open(w)
	else:
		hood.ui.open(NUMBER_WINDOW)


func _build_given(box: VBoxContainer, _w: Node) -> void:
	_given_box = box


func _on_given_open(_w: Node) -> void:
	if not is_instance_valid(_given_box):
		return
	for child in _given_box.get_children():
		_given_box.remove_child(child)
		child.queue_free()
	_given_name = null
	if _given.is_empty():
		_given_box.add_child(hood.ui.text("Nobody gave you a number.", true))
		return
	var line: String = hood.t("%s gives you their number.") % String(_given["face"])
	var l := _label(line, UITheme.FONT_MD, UITheme.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(340, 0)
	_given_box.add_child(l)
	_given_box.add_child(_label(String(_given["number"]), UITheme.FONT_LG, UITheme.ACCENT_BRIGHT, true))
	_given_box.add_child(_label(hood.t("SAVE AS"), UITheme.FONT_SM, UITheme.TEXT_MUTED, true))
	_given_name = LineEdit.new()
	_given_name.max_length = CONTACT_NAME_MAX
	_given_name.placeholder_text = hood.t("A name for this contact")
	var names = Engine.get_meta(&"hood_rp_names") if Engine.has_meta(&"hood_rp_names") else null
	var from := int(_given.get("from", 0))
	if names != null and from > 0 and bool(names.knows_peer(from)):
		_given_name.text = String(names.name_of_peer(from)).left(CONTACT_NAME_MAX)
	_given_name.text_submitted.connect(func(_t: String) -> void: _save_given())
	_given_box.add_child(_given_name)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.add_child(hood.ui.button("SAVE CONTACT", _save_given))
	row.add_child(hood.ui.button("NOT NOW", func() -> void: hood.ui.close(NUMBER_WINDOW)))
	_given_box.add_child(row)
	_given_name.grab_focus.call_deferred()


func _save_given() -> void:
	if _given.is_empty() or not is_instance_valid(_given_name):
		return
	var nick := _given_name.text.strip_edges()
	if nick == "":
		hood.ui.toast("Type a name for this contact.", 2)
		return
	if net.request("text_contact", {"with": String(_given["number"]), "name": nick}):
		hood.log_info("text_contact sent for a given number", "hood_rp")
		hood.ui.close(NUMBER_WINDOW)
