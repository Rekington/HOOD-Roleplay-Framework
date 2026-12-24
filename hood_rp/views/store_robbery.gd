extends Node
## Store robbery, client side (J68, feature `store_robbery`; server: hood_rp_server modules/store_robbery.gd;
## docs/store_robbery.md). MIT, by Rekington. Shows and asks only: the server checks the gun, the aim, the distance and
## every rule, and runs the robbery.
##
## - Aim a drawn gun (the game's aim, right mouse, held or toggled) at a shopkeeper and press the game's interact key
##   (the `interact` action, whatever it is bound to): store_rob {op: "start"}. Also with the clerk's talk open.
## - While that would work, a line low on the HUD says so with the real key: "F: hold up the clerk". Never on a police
##   phone.
## - Window "Hold-up" (hood_rp_store_rob), opened by the server's store_rob {phase, ask, label, gang, seconds}:
##     phase "choose" (gang members): ROB, or EXTORT (greyed without territory)  -> {op: "pick", ask, what}
##     phase "sure" (a gang protects the shop): YES, ROB IT or BACK OFF         -> {op: "sure", ask, yes}
##   Closing the window calls the hold-up off ({op: "cancel"}). Any other phase closes it.
##
## Game and loader pieces used: UIManager.local_player, gameplay_has_focus, find_window, close (autoload/ui_manager.gd);
## Player.drawn_weapon, aim_origin, aim_direction, is_in_vehicle, is_dead (player/player.gd); Npc.GROUP, is_shopkeeper,
## is_dead, is_hands_up (npc/npc.gd); UITheme; hood.ui.window, open, close, text, title, button, add_hud. Ours:
## parts/binds.gd guide_key and aim_held (Engine meta hood_rp_binds), views/interact.gd police_phone.

const FEATURE := "store_robbery"
const WINDOW := &"hood_rp_store_rob"
const ACTION := &"interact"
const REACH := 6.0          # metres, the server's default aim_range
const CONE := 10.0          # degrees, the server's default aim_cone_degrees
const CHEST := 1.25         # metres above the clerk's feet, as on the server
const LOOK_EVERY := 0.2     # seconds between looks for a clerk in the sights
const PRESS_GAP_MS := 400

var hood
var net: Node
var _ask := {}              # the open question, as the server sent it ({} when none)
var _box: VBoxContainer
var _closing := false       # we close the window ourselves: nothing is sent
var _holding := false       # the server runs our hold-up now: no hint
var _hud: Control
var _hint: Label
var _look_left := 0.0
var _preview := false       # the tester shows the hint without a clerk
var _last_press := -PRESS_GAP_MS


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	hood.ui.window(WINDOW, "Hold-up", _build, {"width": 420, "on_open": _on_open, "on_close": _on_close})
	hood.ui.add_hud(_make_hud, "hood_rp")
	net.on("store_rob", on_message)
	net.active_changed.connect(func(on: bool) -> void:
		if not on:
			on_message({"phase": ""}))


# ------------------------------------------------------------------ starting

func _input(event: InputEvent) -> void:
	if net == null or not event.is_action_pressed(ACTION) or event.is_echo():
		return
	if not net.feature_on(FEATURE) or _holding or not _ask.is_empty() or not _aiming() or not _clerk_in_sights():
		return
	var now := Time.get_ticks_msec()
	if now - _last_press < PRESS_GAP_MS:
		return
	_last_press = now
	# the event is not swallowed: the server keeps the game's own talk shut while a clerk is held up
	if net.request("store_rob", {"op": "start"}):
		hood.log_info("store_rob start sent", "hood_rp")


## The game's aim is on with a gun drawn: in the open game, or over an open talk (never while typing or in menus).
func _aiming() -> bool:
	var me := _me()
	if me == null or me.is_dead() or me.is_in_vehicle():
		return false
	var gun: ItemData = me.drawn_weapon()
	if gun == null or not gun.is_gun():
		return false
	if not UIManager.gameplay_has_focus() and not _talk_open():
		return false
	if UIManager.is_chat_composing():
		return false
	var binds: Object = _binds()
	if binds != null:
		return bool(binds.call(&"aim_held"))
	return Input.is_action_pressed(&"alt_use_item")


func _talk_open() -> bool:
	var w: Variant = UIManager.find_window(&"dialogue")
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


## A living shopkeeper about where the gun points. Only for the hint and to save the server pointless requests.
func _clerk_in_sights() -> bool:
	var me := _me()
	if me == null:
		return false
	var from := me.aim_origin()
	var dir := me.aim_direction().normalized()
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		var npc := node as Npc
		if npc == null or npc.is_queued_for_deletion():
			continue
		var to := npc.global_position + Vector3.UP * CHEST - from
		var dist := to.length()
		if dist > REACH or dist < 0.3 or npc.is_dead() or not npc.is_shopkeeper():
			continue
		if rad_to_deg(dir.angle_to(to / dist)) <= maxf(CONE, rad_to_deg(atan(0.45 / dist))):
			return true
	return false


func _me() -> Player:
	var me: Variant = UIManager.local_player if UIManager != null else null
	return me as Player if me is Player and is_instance_valid(me) else null


func _binds() -> Object:
	var binds: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	return binds as Object if binds is Object and is_instance_valid(binds) else null


func _police() -> bool:
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	return menu is Object and is_instance_valid(menu) and (menu as Object).has_method(&"police_phone") \
		and bool((menu as Object).call(&"police_phone"))


# ------------------------------------------------------------------ the hint on the HUD

func _make_hud() -> Control:
	_hud = Control.new()
	_hud.name = "HoodRpStoreRobHud"
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hint = Label.new()
	_hint.name = "Hint"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UITheme.apply_label(_hint, true)
	_hint.add_theme_font_size_override("font_size", UITheme.FONT_MD)
	_hint.add_theme_color_override("font_color", UITheme.WARN)
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.offset_left = -240.0
	_hint.offset_right = 240.0
	_hint.offset_top = -240.0
	_hint.offset_bottom = -210.0
	_hint.visible = false
	_hud.add_child(_hint)
	return _hud


## The hint with the interact key as it is bound now.
func hint_text() -> String:
	var key := ""
	var binds: Object = _binds()
	if binds != null:
		key = String(binds.call(&"guide_key", {"game": String(ACTION)}))
	if key == "" or key == "?":
		key = hood.t("Interact")
	return "%s: %s" % [key, hood.t("hold up the clerk")]


func _process(delta: float) -> void:
	if not is_instance_valid(_hint):
		return
	_look_left -= delta
	if _look_left > 0.0:
		return
	_look_left = LOOK_EVERY
	var show: bool = _preview
	if not show and net != null and net.feature_on(FEATURE) and not _holding and _ask.is_empty():
		show = _aiming() and not _police() and _clerk_in_sights()
	if show:
		_hint.text = hint_text()
	_hint.visible = show


## Tester: shows the hint without a clerk; returns its label.
func preview_hint(on: bool) -> Label:
	_preview = on
	_look_left = 0.0
	return _hint


# ------------------------------------------------------------------ the server's questions

func on_message(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	var phase := String(d.get("phase", ""))
	_holding = phase == "hold"
	if phase == "choose" or phase == "sure":
		_ask = d.duplicate()
		var w: Variant = UIManager.find_window(WINDOW)
		if w is Object and bool((w as Object).get(&"is_open")):
			_refresh()
		else:
			hood.ui.open(WINDOW)
		return
	_shut()


func _shut() -> void:
	_ask = {}
	_closing = true
	var w: Variant = UIManager.find_window(WINDOW)
	if w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open")):
		hood.ui.close(WINDOW)
	_closing = false


func _build(box: VBoxContainer, _w: Node) -> void:
	_box = box


func _on_open(_w: Node) -> void:
	_refresh()


## Closed with BACK or Esc while a question was open: the hold-up is off.
func _on_close(_w: Node) -> void:
	if _closing or _ask.is_empty():
		return
	_ask = {}
	net.request("store_rob", {"op": "cancel"})


func _refresh() -> void:
	if not is_instance_valid(_box):
		return
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	if _ask.is_empty():
		_box.add_child(hood.ui.text("Keep the gun on them.", true))
		return
	_box.add_child(hood.ui.title(String(_ask.get("label", "The shop"))))
	if String(_ask.get("phase", "")) == "sure":
		var line: Label = hood.ui.text(hood.t("%s protects this place. They will know it's under attack. Are you sure?")
			% String(_ask.get("gang", "A gang")))
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_box.add_child(line)
		var pact: Variant = _ask.get("pact", {})
		if pact is Dictionary and not (pact as Dictionary).is_empty():
			var free: Variant = (pact as Dictionary).get("free", false)
			var cost: Label = hood.ui.text(hood.t("You have a pact with them. This ends it, for free: they are marked traitorous.")
				if free is bool and bool(free) else hood.t("You have a pact with them. This breaks it, and your gang is marked traitorous for 7 days."))
			cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_box.add_child(_named("Pact", cost))
		_box.add_child(_named("Yes", hood.ui.button("YES, ROB IT", _send.bind({"op": "sure", "yes": true}))))
		_box.add_child(_named("No", hood.ui.button("BACK OFF", _send.bind({"op": "sure", "yes": false}))))
		return
	_box.add_child(hood.ui.text("What do you want from them?", true))
	_box.add_child(_named("Rob", hood.ui.button("ROB", _send.bind({"op": "pick", "what": "rob"}))))
	if net.feature_on("territory"):
		_box.add_child(_named("Extort", hood.ui.button("EXTORT", _send.bind({"op": "pick", "what": "extort"}))))
		return
	var extort: Control = _named("Extort", hood.ui.button("EXTORT (coming soon)", func() -> void: pass))
	if extort is BaseButton:
		(extort as BaseButton).disabled = true
	extort.modulate.a = 0.45
	_box.add_child(extort)


func _named(id: String, c: Control) -> Control:
	c.name = id
	return c


## Sends the answer. The window stays until the server's next message turns it into the next question or closes it.
func _send(answer: Dictionary) -> void:
	if _ask.is_empty():
		return
	answer = answer.duplicate()
	answer["ask"] = int(_ask.get("ask", 0))
	_ask = {}
	_refresh()
	net.request("store_rob", answer)
