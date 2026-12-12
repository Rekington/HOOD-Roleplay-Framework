extends Node
## The phone on the Kastel network downstairs at the casino (docs/underground.md). By Rekington. All rights reserved (private test build, see LICENSE).
## The server (hood_rp_server modules/underground.gd) sends underground_state {inside, network, jammed, text} when you
## go downstairs, when you go on or off duty there, and when you come back up. Downstairs the casino is the Kastel
## network's own area: the phone switches to it. A layer over the phone's screen (the phone's own screen root,
## PhoneWindow._screen_fx) shows a small KASTEL NETWORK banner in the game's font, with a short glitch (flickering dark
## and noise lines) for GLITCH_SECONDS on the way in. An officer on duty down there is jammed: the banner reads
## KASTEL NETWORK: JAMMED and glitches now and then. The layer never takes a click; what gets through (Kastel lines
## only, nothing for jammed police) is the server's call, not this view's. Leaving removes the layer: nothing on the
## phone changed. No new art and no shader: plain ColorRects and a Label.
##
## One header only (Rekington, v0.2.107 playtest: "Stop the double header"): while the phone wears the KASTEL look
## (views/phone_layout.gd look() == "kastel", the red header the KASTEL Network app asks for) the banner strip is
## hidden and only the glitch shows; the red header is the one header. Jammed police (no KASTEL look) keep the strip.
##
## For other screens and the tester: Engine.get_meta(&"hood_rp_underground") is this node; inside() -> bool,
## network() -> String ("KASTEL NETWORK" downstairs, else ""), jammed() -> bool, glitching() -> bool,
## banner_wanted() -> bool (the strip shows: downstairs and the phone has no KASTEL look).
##
## Game pieces used: UIManager.find_window(&"phone") and its `_screen_fx` (ui/phone_window.gd: the Control every
## phone page is built in, SCREEN_SIZE), UITheme.make_label / FONT_SM / font_title.

const META := &"hood_rp_underground"
const LAYER := "HoodRpNoService"
const NOISE_LINES := 14
const STEP := 0.06           # seconds between noise frames
const GLITCH_SECONDS := 1.2  # the glitch on the way in; then the banner stays still
const JAM_GLITCH_EVERY := 6.0   # jammed: a short glitch again this often
const NETWORK := "KASTEL NETWORK"

var hood
var net: Node
var _inside := false
var _jammed := false
var _network := ""
var _glitch_left := 0.0
var _jam_left := 0.0
var _layer: Control
var _dark: ColorRect
var _banner: Control
var _label: Label
var _lines: Array[ColorRect] = []
var _wait := 0.0
var _rng := RandomNumberGenerator.new()


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(META, self)
	set_process(false)
	_rng.randomize()
	net.on("underground_state", _on_state)
	net.active_changed.connect(func(on: bool) -> void:
		if on:
			net.request("underground_state", {})
		else:
			_set_inside(false))


func _exit_tree() -> void:
	_drop_layer()
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func inside() -> bool:
	return _inside


func network() -> String:
	return _network


func jammed() -> bool:
	return _jammed


func glitching() -> bool:
	return _inside and _glitch_left > 0.0


## The KASTEL NETWORK strip shows: downstairs, unless the phone wears the KASTEL look (its red header says it once).
func banner_wanted() -> bool:
	if not _inside:
		return false
	var layout = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return _jammed or layout == null or not layout.has_method(&"look") or String(layout.look()) != "kastel"


func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	var was_jammed := _jammed
	_jammed = bool(d.get("jammed", false))
	var n := String(d.get("network", ""))
	_network = (n if n != "" else NETWORK) if bool(d.get("inside", false)) else ""
	var was_inside := _inside
	_set_inside(bool(d.get("inside", false)))
	if _inside and (not was_inside or _jammed != was_jammed):
		_glitch_left = GLITCH_SECONDS
		_jam_left = JAM_GLITCH_EVERY
	_set_text()


func _set_inside(on: bool) -> void:
	_inside = on
	set_process(on)
	if not on:
		_jammed = false
		_network = ""
		_glitch_left = 0.0
		_drop_layer()


func _set_text() -> void:
	if _label != null and is_instance_valid(_label):
		var shown: String = hood.t(_network if _network != "" else NETWORK)
		_label.text = shown + (": " + String(hood.t("JAMMED")) if _jammed else "")


func _process(delta: float) -> void:
	var screen := _phone_screen()
	if screen == null:
		return
	if _layer == null or not is_instance_valid(_layer) or _layer.get_parent() != screen:
		_drop_layer()
		_build_layer(screen)
	if _layer.get_index() != screen.get_child_count() - 1:
		screen.move_child(_layer, -1)   # pages added later stay under the banner
	if is_instance_valid(_banner):
		_banner.visible = banner_wanted()
	if _jammed:
		_jam_left -= delta
		if _jam_left <= 0.0:
			_jam_left = JAM_GLITCH_EVERY
			_glitch_left = maxf(_glitch_left, 0.4)
	if _glitch_left <= 0.0:
		return
	_glitch_left -= delta
	if _glitch_left <= 0.0:
		_calm()
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = STEP
	_shake()


func _phone_screen() -> Control:
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	if phone == null or not is_instance_valid(phone):
		return null
	var fx: Variant = phone.get(&"_screen_fx")
	return fx as Control if fx is Control and is_instance_valid(fx) else null


func _build_layer(screen: Control) -> void:
	_layer = Control.new()
	_layer.name = LAYER
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.clip_contents = true
	screen.add_child(_layer)
	_dark = ColorRect.new()
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.color = Color(0, 0, 0, 0.3)
	_layer.add_child(_dark)
	_lines.clear()
	for i in NOISE_LINES:
		var line := ColorRect.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(line)
		_lines.append(line)
	var strip := PanelContainer.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.75)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	strip.add_theme_stylebox_override("panel", style)
	var label := UITheme.make_label(hood.t(NETWORK), UITheme.FONT_SM, Color(1, 1, 1, 0.92), true)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	strip.add_child(label)
	strip.set_anchors_preset(Control.PRESET_TOP_WIDE)
	strip.offset_top = 34
	_layer.add_child(strip)
	_banner = strip
	_label = label
	_set_text()
	if _glitch_left > 0.0:
		_shake()
	else:
		_calm()


## No glitch: the dark and the noise go, the banner stays still.
func _calm() -> void:
	if _layer == null or not is_instance_valid(_layer):
		return
	_dark.color.a = 0.0
	for line: ColorRect in _lines:
		line.visible = false
	if is_instance_valid(_banner):
		_banner.position.x = 0.0
		_banner.modulate.a = 1.0


## One noise frame: the dark layer flickers, the lines jump, now and then the banner tears sideways.
func _shake() -> void:
	if _layer == null or not is_instance_valid(_layer):
		return
	var size := _layer.size
	if size.x < 2.0 or size.y < 2.0:
		return
	_dark.color.a = _rng.randf_range(0.12, 0.42) if _rng.randf() < 0.85 else 0.62
	for line: ColorRect in _lines:
		var h := _rng.randf_range(1.0, 4.0)
		var w := _rng.randf_range(size.x * 0.2, size.x)
		line.position = Vector2(_rng.randf_range(-20.0, size.x - w * 0.5), _rng.randf_range(0.0, size.y - h))
		line.size = Vector2(w, h)
		var v := _rng.randf_range(0.55, 1.0)
		line.color = Color(v, v, v, _rng.randf_range(0.08, 0.45))
		line.visible = _rng.randf() < 0.8
	if is_instance_valid(_banner):
		_banner.position.x = _rng.randf_range(-6.0, 6.0) if _rng.randf() < 0.2 else 0.0
		_banner.modulate.a = 0.35 if _rng.randf() < 0.08 else 1.0


func _drop_layer() -> void:
	if _layer != null and is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	_dark = null
	_banner = null
	_label = null
	_lines.clear()
