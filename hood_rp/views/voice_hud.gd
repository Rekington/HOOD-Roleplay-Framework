extends Node
## Voice on screen (client only): you can see that your mic works and who you hear. MIT, by Rekington.
## Design: docs/research/menus_voice_hud_and_kastel_quest.md section 6 and the answers from Rekington under it.
## Reads parts/voice.gd (sending, mic_level, heard), views/radio.gd (talkers, state), views/calls.gd (last_state)
## and parts/names.gd (name_of_peer, knows_peer, sees_peer). It sends nothing and decides nothing.
##
## On the HUD (hood.ui.add_hud, so the game's F4 HUD toggle hides it with the rest), one small column top right, in
## the game's font and colours, where the radio callsign lines already were:
##   You are talking   a dot that lights while your mic is sending, the route (NEAR, RADIO + channel, PHONE CALL)
##                     and, while V or the radio key is held, the mic level meter: green, then yellow (loud), then red
##                     (too loud, clipping).
##   Radio             "Dispatch: Lt-239" while someone talks on a channel you hear (views/radio.gd's radio_talk
##                     notices, and radio voice that arrives without one).
##   Call              "Call: Mum" while the other end of your call talks: the saved name, else the number.
##   Near              the names you know of the players whose voice you hear nearby, else "Stranger"; "Masked" when
##                     their face is covered; "Someone" when a wall is between you (sees_peer below). At most NEAR_LINES,
##                     one "Someone" for all of them.
## Over heads: a small drawn speaker icon over each player whose nearby voice is playing, pulsing with their level. A
## different icon (a masked head) when they wear something in the mask slot. Hidden while they crouch, past voice range
## (ICON_RANGE), when a wall is between you (the name tag line of sight check, names.gd sees_peer), and with the HUD
## off (F4).
## The mic test (CONTROLS tab of F5, views/main_menu.gd): mic_test_box() is a TEST MIC button and the same meter;
## voice.gd records and measures but sends nothing. It stops when the box leaves the screen.
##
## For the tester and other views: Engine.get_meta(&"hood_rp_voice_hud") is this node; snapshot() returns what is
## shown now: {talking, route, held, level, lines: [String], icons, hud}. While this view is loaded, views/radio.gd
## leaves its own talker stack empty.
##
## Game parts used: hood.ui.add_hud (loader api), UITheme.make_label / apply_text_button / colours and font sizes,
## JuicyButton (ui/); UIManager.is_hud_visible (autoload/ui_manager.gd); NetUtil.player_for_peer; Player.name_tag,
## is_crouched(), equipped_worn ("slot:item,...", slot 9 is MASK: core/item_data.gd ArmorSlot), peer_id
## (player/player.gd). No game patch.

const MOD := "hood_rp"
const META := &"hood_rp_voice_hud"
const HEARD_MS := 600           # a voice heard this recently is talking now
const NEAR_LINES := 4
const RADIO_LINES := 3
const ICON_RANGE := 40.0        # parts/voice.gd MAX_DISTANCE: past it you hear nothing
const ICON_UP := 0.3            # metres above the name tag
const ICON_PX := 32
const ICON_PIXEL_SIZE := 0.0009
const REDRAW_EVERY := 0.1
const MASK_SLOT := "9"
const ROUTE_PROX := 1
const ROUTE_RADIO := 2
const ROUTE_CALL := 4
## The meter bands are in MicMeter: the game's own green, amber and red (UITheme GOOD, the HUD's ACCENT, ERROR);
## yellow from 55 % of full scale, red from 90 %.
const STRANGER := "Stranger"
const MASKED := "Masked"
const UNSEEN := "Someone"

var hood
var net: Node
var _root: VBoxContainer
var _self_row: HBoxContainer
var _dot: TalkDot
var _route: Label
var _meter: MicMeter
var _lines: VBoxContainer
var _shown_lines: Array = []
var _test_meter: MicMeter
var _test_button: Button
var _test_note: Label
var _icons := {}                # peer -> Sprite3D
var _tex_voice: ImageTexture
var _tex_masked: ImageTexture
var _left := 0.0
var _model := {"talking": false, "route": "", "held": false, "level": 0.0, "lines": [], "icons": 0}


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	_tex_voice = _make_icon(false)
	_tex_masked = _make_icon(true)
	hood.ui.add_hud(_make_hud, MOD)
	net.active_changed.connect(func(_on: bool) -> void:
		_clear_icons()
		_model = {"talking": false, "route": "", "held": false, "level": 0.0, "lines": [], "icons": 0}
		_draw_model())


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)
	_clear_icons()


# ------------------------------------------------------------------ for the tester and the menu

## What the HUD shows now.
func snapshot() -> Dictionary:
	var out := _model.duplicate(true)
	out["hud"] = is_instance_valid(_root) and _root.is_visible_in_tree()
	out["row_visible"] = is_instance_valid(_self_row) and _self_row.visible
	out["line_nodes"] = _lines.get_child_count() if is_instance_valid(_lines) else 0
	return out


## The mic test for F5 > CONTROLS: TEST MIC / STOP TEST, the level meter and a line on what it does.
func mic_test_box() -> Control:
	var v := VBoxContainer.new()
	v.name = "HoodRpMicTest"
	v.add_theme_constant_override("separation", 4)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var title := _label(hood.t("MIC TEST"), UITheme.FONT_MD, UITheme.ACCENT_BRIGHT, true)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(title)
	_test_button = _text_button(hood.t("TEST MIC"), _toggle_test)
	h.add_child(_test_button)
	_test_meter = MicMeter.new()
	_test_meter.custom_minimum_size = Vector2(180, 12)
	_test_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_test_meter)
	v.add_child(h)
	_test_note = _label(hood.t("Talk and watch the bar: green is fine, yellow is loud, red is too loud. Nothing is sent while you test."),
		UITheme.FONT_SM, UITheme.TEXT_DIM)
	_test_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_test_note.custom_minimum_size = Vector2(540, 0)
	v.add_child(_test_note)
	v.tree_exiting.connect(func() -> void:
		var voice: Object = _voice()
		if voice != null and voice.has_method(&"set_mic_test"):
			voice.call(&"set_mic_test", false))
	return v


func _toggle_test() -> void:
	var voice: Object = _voice()
	if voice == null or not voice.has_method(&"set_mic_test"):
		_note(hood.t("Voice is not loaded."), true)
		return
	var on := not bool(voice.call(&"mic_test_on"))
	if not bool(voice.call(&"set_mic_test", on)):
		_note(hood.t("Steam voice can't record here: start the game through Steam and check your microphone in Steam's voice settings."), true)
		return
	if is_instance_valid(_test_button):
		_test_button.text = hood.t("STOP TEST") if on else hood.t("TEST MIC")
	_note(hood.t("Testing: talk and watch the bar. Nothing is sent.") if on else
		hood.t("Talk and watch the bar: green is fine, yellow is loud, red is too loud. Nothing is sent while you test."), false)


func _note(text: String, bad: bool) -> void:
	if is_instance_valid(_test_note):
		_test_note.text = text
		_test_note.add_theme_color_override("font_color", UITheme.ERROR if bad else UITheme.TEXT_DIM)


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	var voice: Object = _voice()
	var level: float = float(voice.call(&"mic_level")) if voice != null and voice.has_method(&"mic_level") else 0.0
	if is_instance_valid(_test_meter):
		_test_meter.set_level(level)
		if not _test_meter.is_visible_in_tree() and voice != null and voice.has_method(&"mic_test_on") 				and bool(voice.call(&"mic_test_on")):
			voice.call(&"set_mic_test", false)   # the menu closed or another tab: the test stops
			if is_instance_valid(_test_button):
				_test_button.text = hood.t("TEST MIC")
	if not net.active or voice == null or not voice.has_method(&"sending"):
		if not _icons.is_empty():
			_clear_icons()
		return
	var s: Dictionary = voice.call(&"sending")
	_model["talking"] = bool(s.get("on", false))
	_model["held"] = bool(s.get("held", false))
	_model["level"] = level
	if is_instance_valid(_meter):
		_meter.set_level(level)
	_left -= delta
	if _left <= 0.0:
		_left = REDRAW_EVERY
		_model["route"] = _route_text(bool(s.get("radio", false)))
		_model["lines"] = _who_lines(voice)
		_update_icons(voice)
		_draw_model()
	_place_icons(voice)


func _draw_model() -> void:
	if not is_instance_valid(_root):
		return
	var talking := bool(_model.get("talking", false))
	_self_row.visible = talking or bool(_model.get("held", false))
	_dot.lit = talking
	_dot.queue_redraw()
	_route.text = String(_model.get("route", ""))
	_meter.visible = bool(_model.get("held", false))
	var lines: Array = _model.get("lines", [])
	if lines == _shown_lines:
		return
	_shown_lines = lines.duplicate()
	for child in _lines.get_children():
		_lines.remove_child(child)
		child.queue_free()
	for line: String in lines:
		var l := _label(line, UITheme.FONT_MD, UITheme.ACCENT_BRIGHT, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_lines.add_child(l)


## NEAR, RADIO + the channel we talk on, or PHONE CALL while a call is live.
func _route_text(radio: bool) -> String:
	if radio:
		var short := _tx_short()
		return hood.t("RADIO") + (" " + short if short != "" else "")
	if _call_live():
		return hood.t("PHONE CALL")
	return hood.t("NEAR")


## The HUD lines under our own indicator: radio talkers, then the call, then who talks nearby.
func _who_lines(voice: Object) -> Array:
	var out: Array = []
	var now := Time.get_ticks_msec()
	var me := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 0
	var heard: Dictionary = voice.call(&"heard") if voice.has_method(&"heard") else {}
	var radio: Object = _meta(&"hood_rp_radio")
	var radio_peers := {}   # talkers (voice ids) that have their line
	if radio != null and radio.has_method(&"talkers"):
		for t: Dictionary in radio.call(&"talkers"):
			if out.size() >= RADIO_LINES:
				break
			radio_peers[int(t.get("talker", 0))] = true
			out.append(_radio_line(String(t.get("short", "")), String(t.get("callsign", ""))))
	var near: Array = []
	var call_line := ""
	for peer: int in heard:
		var h: Dictionary = heard[peer]
		var routes: Dictionary = h.get("routes", {})
		# somebody near who also talks on our channel: their radio_talk line has another id, so no second one here
		if now - int(routes.get(ROUTE_RADIO, -100000)) < HEARD_MS and not radio_peers.has(peer) \
				and (peer < 0 or peer == me) and out.size() < RADIO_LINES:
			radio_peers[peer] = true
			if peer == me:   # the tester's echo: our own transmission as a listener hears it
				out.append(_radio_line(_tx_short(), String(_radio_state().get("callsign", ""))))
			else:
				out.append(_radio_line(hood.t("Radio"), ""))
		if now - int(routes.get(ROUTE_CALL, -100000)) < HEARD_MS and call_line == "":
			call_line = hood.t("Call: %s") % _caller_name()
		if now - int(routes.get(ROUTE_PROX, -100000)) < HEARD_MS and near.size() < NEAR_LINES:
			var who := _who(peer)
			if who != hood.t(UNSEEN) or not near.has(who):
				near.append(who)
	if call_line != "":
		out.append(call_line)
	out.append_array(near)
	return out


func _radio_line(short: String, callsign: String) -> String:
	return "%s: %s" % [_title(short if short != "" else "Radio"), callsign if callsign != "" else hood.t("Unknown")]


## DISPATCH -> Dispatch, TAC 1 and EMS stay (short words are names).
func _title(text: String) -> String:
	var words := PackedStringArray()
	for w: String in text.split(" ", false):
		words.append(w.to_lower().capitalize() if w.length() > 3 else w)
	return " ".join(words)


## The name we know for `peer`, else Stranger; Masked when their face is covered; Someone when we don't see them.
func _who(peer: int) -> String:
	var names: Object = _meta(&"hood_rp_names")
	var me := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 0
	if peer != me and (names == null or not names.has_method(&"sees_peer") or not bool(names.call(&"sees_peer", peer))):
		return hood.t(UNSEEN)
	if _masked(_body(peer)):
		return hood.t(MASKED)
	if names != null and names.has_method(&"knows_peer") and bool(names.call(&"knows_peer", peer)):
		var n := String(names.call(&"name_of_peer", peer))
		if n != "" and n != "???":
			return n
	return hood.t(STRANGER)


func _caller_name() -> String:
	var calls: Object = _meta(&"hood_rp_calls")
	var st: Variant = calls.get(&"last_state") if calls != null else null
	if st is Dictionary:
		var d: Dictionary = st
		var n := String(d.get("name", ""))
		if n == "":
			n = String(d.get("with", ""))
		if n != "":
			return n
	return hood.t("Unknown number")


func _call_live() -> bool:
	var calls: Object = _meta(&"hood_rp_calls")
	if calls == null or not calls.has_method(&"in_call") or not bool(calls.call(&"in_call")):
		return false
	var st: Variant = calls.get(&"last_state")
	return st is Dictionary and String((st as Dictionary).get("state", "")) == "live"


func _radio_state() -> Dictionary:
	var radio: Object = _meta(&"hood_rp_radio")
	var st: Variant = radio.get(&"state") if radio != null else null
	return st if st is Dictionary else {}


## The short name of the channel we talk on (DISPATCH), or "".
func _tx_short() -> String:
	var st := _radio_state()
	var tx := String(st.get("tx", ""))
	var channels: Variant = st.get("channels", [])
	if tx != "" and channels is Array:
		for row: Variant in channels:
			if row is Dictionary and String((row as Dictionary).get("id", "")) == tx:
				return String((row as Dictionary).get("short", tx.to_upper()))
	return tx.to_upper()


# ------------------------------------------------------------------ icons over heads

func _update_icons(voice: Object) -> void:
	var now := Time.get_ticks_msec()
	var me := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 0
	var heard: Dictionary = voice.call(&"heard") if voice.has_method(&"heard") else {}
	var hud_on := UIManager == null or not UIManager.has_method(&"is_hud_visible") or bool(UIManager.call(&"is_hud_visible"))
	var names: Object = _meta(&"hood_rp_names")
	var cam := net.camera() as Camera3D
	var want := {}
	if hud_on and cam != null:
		for peer: int in heard:
			if peer == me:
				continue
			var routes: Dictionary = (heard[peer] as Dictionary).get("routes", {})
			if now - int(routes.get(ROUTE_PROX, -100000)) >= HEARD_MS:
				continue
			var body := _body(peer)
			if body == null or body.global_position.distance_to(cam.global_position) > ICON_RANGE:
				continue
			if body.has_method(&"is_crouched") and bool(body.call(&"is_crouched")):
				continue
			if names == null or not names.has_method(&"sees_peer") or not bool(names.call(&"sees_peer", peer)):
				continue   # a wall between us, or not checked yet
			want[peer] = body
	for peer: int in _icons.keys():
		if not want.has(peer):
			var old: Sprite3D = _icons[peer]
			if is_instance_valid(old):
				old.queue_free()
			_icons.erase(peer)
	for peer: int in want:
		var icon: Sprite3D = _icons.get(peer)
		if not is_instance_valid(icon):
			icon = _new_icon()
			add_child(icon)
			_icons[peer] = icon
		icon.texture = _tex_masked if _masked(want[peer]) else _tex_voice
	_model["icons"] = _icons.size()


## Every frame: follow the heads and pulse with the voice.
func _place_icons(voice: Object) -> void:
	if _icons.is_empty():
		return
	var heard: Dictionary = voice.call(&"heard") if voice.has_method(&"heard") else {}
	var t := Time.get_ticks_msec() / 1000.0
	for peer: int in _icons:
		var icon: Sprite3D = _icons[peer]
		var body := _body(peer)
		if not is_instance_valid(icon) or body == null:
			continue
		var tag: Variant = body.get(&"name_tag")
		var at: Vector3 = (tag as Node3D).global_position if tag is Node3D and is_instance_valid(tag) \
			else body.global_position + Vector3.UP * 2.1
		icon.global_position = at + Vector3.UP * ICON_UP
		var level := float((heard.get(peer, {}) as Dictionary).get("level", 0.0))
		icon.scale = Vector3.ONE * (1.0 + 0.35 * clampf(level * 2.0, 0.0, 1.0) * (0.75 + 0.25 * sin(t * 14.0)))


func _new_icon() -> Sprite3D:
	var s := Sprite3D.new()
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.no_depth_test = true   # walls are handled by the line of sight check, like the name tag
	s.fixed_size = true
	s.pixel_size = ICON_PIXEL_SIZE
	s.shaded = false
	s.double_sided = true
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	s.render_priority = 10
	s.modulate = Color(1, 1, 1, 0.92)
	return s


func _clear_icons() -> void:
	for peer: int in _icons:
		var icon: Sprite3D = _icons[peer]
		if is_instance_valid(icon):
			icon.queue_free()
	_icons.clear()
	_model["icons"] = 0


func _body(peer: int) -> Node3D:
	var body := NetUtil.player_for_peer(peer) as Node3D
	if body == null or not is_instance_valid(body) or not body.is_inside_tree():
		return null
	return body


## Something in the mask slot (equipped_worn "9:item").
func _masked(body: Node3D) -> bool:
	if body == null:
		return false
	var worn: Variant = body.get(&"equipped_worn")
	if not worn is String:
		return false
	for piece: String in String(worn).split(",", false):
		var kv := piece.split(":", false)
		if kv.size() >= 2 and kv[0].strip_edges() == MASK_SLOT and kv[1].strip_edges() != "":
			return true
	return false


## The two head icons, drawn here (no art files): a speaker with sound waves, or a masked head with one wave.
func _make_icon(masked: bool) -> ImageTexture:
	var n := ICON_PX
	var fill := PackedByteArray()
	fill.resize(n * n)
	for y in n:
		for x in n:
			fill[y * n + x] = 1 if (_masked_shape(x, y) if masked else _speaker_shape(x, y)) else 0
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		for x in n:
			if fill[y * n + x] == 1:
				img.set_pixel(x, y, Color(1, 1, 1, 1))
				continue
			var edge := false
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var xx := x + dx
					var yy := y + dy
					if xx >= 0 and yy >= 0 and xx < n and yy < n and fill[yy * n + xx] == 1:
						edge = true
			if edge:
				img.set_pixel(x, y, Color(0, 0, 0, 0.75))
	return ImageTexture.create_from_image(img)


func _speaker_shape(x: int, y: int) -> bool:
	if x >= 5 and x <= 9 and y >= 12 and y <= 19:
		return true   # the box
	if x >= 9 and x <= 15:
		var half := 4.0 + (x - 9) * 1.1
		if absf(y - 15.5) <= half:
			return true   # the cone
	return _wave(x, y, 16.0, 15.5, 5.5) or _wave(x, y, 16.0, 15.5, 10.0)


func _masked_shape(x: int, y: int) -> bool:
	var d := Vector2(x - 12.0, y - 15.5).length()
	if d <= 8.5 and not (y >= 12 and y <= 15 and d <= 7.5):
		return true   # a head with the eye band cut out
	return _wave(x, y, 19.0, 15.5, 7.5)


## A sound wave: an arc of a ring (two pixels thick) to the right of (cx, cy).
func _wave(x: int, y: int, cx: float, cy: float, r: float) -> bool:
	var v := Vector2(x - cx, y - cy)
	if v.x <= 0.0 or absf(v.angle()) > 0.85:
		return false
	return absf(v.length() - r) <= 1.0


# ------------------------------------------------------------------ the HUD column

func _make_hud() -> Control:
	var box := VBoxContainer.new()
	box.name = "HoodRpVoiceHud"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.anchor_left = 1.0
	box.anchor_right = 1.0
	box.offset_left = -380.0
	box.offset_right = -24.0
	box.offset_top = 140.0
	box.add_theme_constant_override("separation", 2)
	_self_row = HBoxContainer.new()
	_self_row.alignment = BoxContainer.ALIGNMENT_END
	_self_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_self_row.add_theme_constant_override("separation", 8)
	_meter = MicMeter.new()
	_meter.custom_minimum_size = Vector2(90, 8)
	_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_self_row.add_child(_meter)
	_route = _label("", UITheme.FONT_MD, UITheme.ACCENT_BRIGHT, true)
	_self_row.add_child(_route)
	_dot = TalkDot.new()
	_dot.custom_minimum_size = Vector2(12, 12)
	_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_self_row.add_child(_dot)
	_self_row.visible = false
	box.add_child(_self_row)
	_lines = VBoxContainer.new()
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.add_theme_constant_override("separation", 2)
	box.add_child(_lines)
	_root = box
	_shown_lines = []
	_draw_model()
	return box


# ------------------------------------------------------------------ pieces

func _voice() -> Object:
	return _meta(&"hood_rp_voice")


func _meta(key: StringName) -> Object:
	var o: Object = Engine.get_meta(key) if Engine.has_meta(key) else null
	return o if o != null and is_instance_valid(o) else null


func _text_button(text: String, on_press: Callable) -> Button:
	var b := JuicyButton.new()
	b.text = text
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UITheme.apply_text_button(b, UITheme.FONT_MD)
	b.add_theme_stylebox_override("focus", UITheme.empty())
	b.pressed.connect(on_press)
	return b


func _label(text: String, size: int, color: Color, title := false) -> Label:
	var l := UITheme.make_label(text, size, color, title)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The mic level bar: SEGMENTS blocks, lit up to the level, green then yellow then red.
class MicMeter extends Control:
	const SEGMENTS := 12
	const C_GREEN := Color("6fbf73")
	const C_YELLOW := Color("e0a33e")
	const C_RED := Color("d1584f")
	const C_YELLOW_AT := 0.55
	const C_RED_AT := 0.9
	var level := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_level(v: float) -> void:
		v = clampf(v, 0.0, 1.0)
		if not is_equal_approx(v, level):
			level = v
			queue_redraw()

	func _draw() -> void:
		var gap := 2.0
		var w := (size.x - gap * (SEGMENTS - 1)) / SEGMENTS
		draw_rect(Rect2(Vector2(-2, -2), size + Vector2(4, 4)), Color(0, 0, 0, 0.45))
		for i in SEGMENTS:
			var at := float(i + 1) / SEGMENTS
			var c: Color = C_GREEN if at <= C_YELLOW_AT else (C_YELLOW if at <= C_RED_AT else C_RED)
			if level < at - 0.5 / SEGMENTS:
				c = Color(c, 0.18)
			draw_rect(Rect2(Vector2(i * (w + gap), 0), Vector2(w, size.y)), c)


## The "you are talking" light: a ring, filled green while the mic is sending.
class TalkDot extends Control:
	const C_ON := Color("6fbf73")
	var lit := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		draw_circle(c, r, Color(0, 0, 0, 0.5))
		draw_circle(c, r - 2.0, C_ON if lit else Color(1, 1, 1, 0.25))
