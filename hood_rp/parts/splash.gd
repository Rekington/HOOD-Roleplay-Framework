extends Node
## HOOD RP splash (2026-12-11, Rekington: "super basic", one logo). An homage to the HOOD Mod Loader splash by
## JuCyCaaT: our own code, same feel (black screen, the picture sprayed on like graffiti with a red overspray flash,
## a glow that pumps on the beat), in the HOOD RP colours (black, blood red, orange gold, white).
##
## Order of our card: the logo sprays on and settles, the HOOD RP name pops in under it, the credit line types out, the logo and
## glow beat a few times, then it all fades. About four seconds. ANY key, mouse click or pad button skips it.
##
## When: once per launch, as the game's own "made by AOZ" card (BootIntro) ends. The card holds the city load until
## the splash is done (patches/splash_hold.gd on BootIntro._finish, the same hold the game gives the mod loader's own
## splash), so it plays on a quiet main thread; then the card hands over and the loading screen starts as usual.
## Without the patch there is no splash. It follows the game's own choice: no game card (a join, a Steam invite, an
## autostart, a graphics restart, headless, Movie Maker) means no splash. Never on the dedicated server (main.gd stops
## before the parts there), in the headless tester (--headless, --hood-rp-selftest*), or with --no-splash. A join
## cuts it at once.
##
## Two cards (Rekington, 2026-12-22): first one for JuCyCaaT, who made the community's HOOD Mod Loader, in the same style
## and with the same rules (our own code and type, no logo or song of his), then ours. One press skips the card that is
## on. Where his loader itself runs and plays its own splash, his card here stays away, and any key, click or pad button
## ends his splash too (it only knows SPACE and ESC): his file is not changed, its own ending is called.
##
## Picture: assets/splash/rekington_logo.webp (the Rekington head, cropped to its spray paint), loaded at runtime from
## the mod folder (mods have no import step). Sounds: the game's own UI sounds (Sfx intro_on, intro_hit, intro_off),
## nothing of our own. Nothing is copied from the community loader: no code, no song, no logo.

const MOD := "hood_rp"
## Over the loading card (50) and the game's intro (60).
const LAYER := 62
const BLACK := Color(0.0, 0.0, 0.0)
const RED := Color("d4150f")
const DARK_RED := Color("5c0604")
const GOLD := Color("f2b416")
const WHITE := Color(1.0, 1.0, 1.0)
const LOGO_FILE := "assets/splash/rekington_logo.webp"
const TITLE := "HOOD RP"
const BYLINE := "THE ROLEPLAY FRAMEWORK  BY REKINGTON"
const CREDITS := "HOOD by AOZ  |  HOOD Mod Loader by JuCyCaaT  |  Built on Godot"
const HINT := "PRESS ANY KEY TO SKIP"
## The card for JuCyCaaT: each word lands on a beat, then his name.
const LOADER_WORDS: Array[String] = ["HOOD", "MOD", "LOADER"]
const LOADER_BY := "BY JuCyCaaT"
const LOADER_PURPLE := Color("9e33ff")
const LOADER_AT := 0.15
const LOADER_FADE_AT := 3.2
const LOADER_H := 0.15           # the words, a part of the screen height
const LOADER_BY_H := 0.07
## The community loader and its own splash, by the names it gives them.
const LOADER_NODE := ^"/root/HoodModLoader"
const LOADER_SPLASH := &"HoodModLoaderSplash"
## Set once the splash has been decided on for this launch, so it never shows twice.
const META_DONE := &"hood_rp_splash_done"
## Any launch option starting with one of these keeps it off.
const OFF_ARGS: Array[String] = ["--no-splash", "--hood-rp-selftest", "--hood-server", "--headless"]
## How long to look for the game's intro card before deciding this start has none.
const INTRO_SEARCH_SECONDS := 2.5
## Where BootIntro finds us (patches/splash_hold.gd): a Callable (intro, done).
const META_PLAY := &"hood_rp_splash_play"
## --hood-rp-splash-capture=<folder>: saves a frame every CAPTURE_STEP seconds while it plays (for checking it).
const CAPTURE_ARG := "--hood-rp-splash-capture="
const CAPTURE_STEP := 0.2
## One beat (110 BPM, the tempo of the splash this pays homage to).
const BEAT := 0.5454
## Timeline, seconds from the start of the splash.
const LOGO_AT := 0.15
const SPRAY_SECONDS := 0.6
const TITLE_AT := 0.7
const BYLINE_AT := 1.05
const CREDITS_AT := 1.4
const BEATS_AT := 1.25
const FADE_AT := 3.9
const FADE_SECONDS := 0.45
const SKIP_SECONDS := 0.22
## Presses before this are ignored (the press that skipped the game's card).
const SKIP_GUARD := 0.15
## Layout, as parts of the screen height.
const LOGO_H := 0.5
const TITLE_H := 0.095
const BYLINE_H := 0.034
const GAP_H := 0.012

## Our own spray reveal: blotchy noise decides which part of the picture shows first (the middle a bit earlier),
## the moving edge is speckled like spray paint and flashes in the overspray colour.
const SPRAY_SHADER := """
shader_type canvas_item;
uniform float reveal = 0.0;
uniform float flash = 0.0;
uniform float seed = 1.0;
uniform vec4 overspray : source_color = vec4(0.83, 0.08, 0.06, 1.0);

float h21(vec2 p) {
	p = fract(p * vec2(233.34, 851.73) + seed);
	p += dot(p, p + 23.45);
	return fract(p.x * p.y);
}

float soft_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), u.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float order = soft_noise(UV * 4.0) * 0.55 + soft_noise(UV * 11.0) * 0.2 + distance(UV, vec2(0.5)) * 0.35;
	float d = reveal * 1.3 - order;
	float edge = clamp(d / 0.09, 0.0, 1.0);
	float grain = h21(floor(UV * 260.0));
	float shown = reveal >= 1.0 ? 1.0 : step(grain, edge) * step(0.0, d);
	float fresh = step(0.0, d) * (1.0 - clamp(d / 0.22, 0.0, 1.0));
	// only paint flashes: the picture's black background stays black, so its edges never show as a box
	float paint = smoothstep(0.03, 0.2, max(c.r, max(c.g, c.b)));
	c.rgb = mix(c.rgb, overspray.rgb, clamp(fresh * flash * paint, 0.0, 0.8));
	c.a *= shown;
	COLOR = c;
}
"""

var hood
var net: Node
var _layer: CanvasLayer
var _root: Control
var _logo: TextureRect
var _glow: TextureRect
var _title: Label
var _byline: Label
var _credits: Label
var _hint: Label
var _words: Array[Label] = []
var _on_loader_card := false
var _his: Node                  # his own splash while it plays
var _his_since := 0
var _logo_mat: ShaderMaterial
var _timeline: Tween
var _elapsed := 0.0
var _playing := false
var _ending := false
var _done := false
var _cancelled := false
var _beats_on := false
var _next_beat := 0.0
var _intro_done: Callable
var _capture_dir := ""
var _capture_next := 0.0
var _capture_n := 0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	set_process_input(false)
	if not _wanted():
		return
	Engine.set_meta(META_DONE, true)
	var game_net: Node = get_node_or_null(^"/root/Net")
	if game_net != null:
		for sig: StringName in [&"join_started", &"session_started"]:
			if game_net.has_signal(sig):
				game_net.connect(sig, _on_join)
	for arg: String in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if arg.begins_with(CAPTURE_ARG):
			_capture_dir = arg.substr(CAPTURE_ARG.length())
	Engine.set_meta(META_PLAY, _held_play)
	get_tree().node_added.connect(_look_for_his)
	_wait_for_intro()


## Off headless, in tests, on a server, in Movie Maker, with --no-splash, and after it was shown this launch.
func _wanted() -> bool:
	if Engine.has_meta(META_DONE) or Engine.is_editor_hint():
		return false
	if DisplayServer.get_name() == "headless" or Engine.get_write_movie_path() != "":
		return false
	var args: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for arg: String in args:
		for off: String in OFF_ARGS:
			if arg.begins_with(off):
				return false
	return true


# ------------------------------------------------------------------ when

## Waits for the game's intro card; the splash starts when it leaves. No card this start: no splash.
func _wait_for_intro() -> void:
	var waited := 0.0
	var intro: Node = null
	while waited < INTRO_SEARCH_SECONDS and not _cancelled:
		intro = _find_intro()
		if intro != null:
			break
		await get_tree().process_frame
		waited += get_process_delta_time()
	if intro == null or _cancelled:
		if Engine.has_meta(META_PLAY):
			Engine.remove_meta(META_PLAY)
		_stop_looking()
		_log("no game intro this start: no splash")
		return
	intro.tree_exiting.connect(_on_intro_gone, CONNECT_ONE_SHOT)


## Called by BootIntro._finish (patches/splash_hold.gd). The card waits until `done` is called.
func _held_play(_intro: Node, done: Callable) -> void:
	Engine.remove_meta(META_PLAY)
	_intro_done = done
	if _cancelled or _joining():
		_log("a join is under way: no splash")
		_hand_back()
		return
	if _loader_shows_its_own():
		_play()
	else:
		_play_loader_card()
	if not _playing:
		_hand_back()


## Lets the game's card hand over (once).
func _hand_back() -> void:
	if _intro_done.is_valid():
		var d := _intro_done
		_intro_done = Callable()
		d.call()


func _find_intro() -> Node:
	var scene: Node = get_tree().current_scene
	if scene == null:
		return null
	var intro: Node = scene.get_node_or_null(^"BootIntro")
	if intro is CanvasLayer and intro.has_signal(&"finished"):
		return intro
	return null


## The card left. If it never called us (its patch is missing), there is no splash: playing over the city load
## only stutters.
func _on_intro_gone() -> void:
	_stop_looking()
	if Engine.has_meta(META_PLAY):
		Engine.remove_meta(META_PLAY)
		if not _playing and not _done:
			_log("the game's card ended without the splash hold (patch missing?): no splash")


func _joining() -> bool:
	var game_net: Node = get_node_or_null(^"/root/Net")
	if game_net != null and game_net.has_method(&"is_online") and bool(game_net.call(&"is_online")):
		return true
	var scene: Node = get_tree().current_scene
	if scene != null:
		var phase: Variant = scene.get(&"_join_phase")
		if phase is int and int(phase) != 0:
			return true
	return false


func _on_join() -> void:
	_cancelled = true
	if _playing:
		_finish()


# ------------------------------------------------------------------ JuCyCaaT

## True when the community loader runs here and plays its own splash this start.
func _loader_shows_its_own() -> bool:
	var loader: Node = get_node_or_null(LOADER_NODE)
	return loader != null and loader.has_method(&"splash_wanted") and bool(loader.call(&"splash_wanted"))


## His own splash came on: every press ends it, not only SPACE and ESC. The window hears a press before his splash
## takes it.
func _look_for_his(node: Node) -> void:
	if node.name != LOADER_SPLASH or not node.has_method(&"_end"):
		return
	_his = node
	_his_since = Time.get_ticks_msec()
	var window := get_tree().root
	if not window.window_input.is_connected(_his_press):
		window.window_input.connect(_his_press)
	node.tree_exiting.connect(_his_gone, CONNECT_ONE_SHOT)


## The game's card is gone: no splash of anybody comes any more.
func _stop_looking() -> void:
	if get_tree().node_added.is_connected(_look_for_his):
		get_tree().node_added.disconnect(_look_for_his)


func _his_press(event: InputEvent) -> void:
	if is_instance_valid(_his) and _is_press(event) and Time.get_ticks_msec() - _his_since >= int(SKIP_GUARD * 1000.0):
		_his.call(&"_end", SKIP_SECONDS)


func _his_gone() -> void:
	_his = null
	var window := get_tree().root if is_inside_tree() else null
	if window != null and window.window_input.is_connected(_his_press):
		window.window_input.disconnect(_his_press)


func _play_loader_card() -> void:
	_playing = true
	_on_loader_card = true
	_build_loader_card()
	_timeline = create_tween()
	_timeline.tween_interval(LOADER_AT)
	for word: Label in _words:
		_timeline.tween_callback(_slam.bind(word))
		_timeline.tween_interval(BEAT)
	_timeline.tween_callback(_start_beats)
	_timeline.tween_interval(LOADER_FADE_AT - LOADER_AT - BEAT * _words.size())
	_timeline.tween_callback(_end.bind(FADE_SECONDS))
	_fade_in(_hint, 0.4)
	set_process(true)
	set_process_input(true)
	_log("the loader's card playing")


func _build_loader_card() -> void:
	var view := _stage()
	var px := maxi(24, int(minf(view.y * LOADER_H, view.x * 0.09)))
	var by_px := maxi(16, int(view.y * LOADER_BY_H))
	var high := float(px) * 1.25
	var top := (view.y - high - float(by_px) * 1.5) * 0.5
	_glow = _glow_rect(LOADER_PURPLE, 0.4, view.y * 0.9)
	_glow.position = view * 0.5 - _glow.size * 0.5
	_root.add_child(_glow)
	# the three words side by side, placed by hand so each can jump on its own
	var gap := float(px) * 0.35
	var wide := -gap
	for text: String in LOADER_WORDS:
		var word := _label(text, px, WHITE)
		_paint_outline(word, px, LOADER_PURPLE, LOADER_PURPLE.darkened(0.65))
		word.size = Vector2(word.get_theme_font(&"font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, high)
		wide += word.size.x + gap
		_words.append(word)
	var x := (view.x - wide) * 0.5
	for word: Label in _words:
		word.position = Vector2(x, top)
		x += word.size.x + gap
	var by := _label(LOADER_BY, by_px, GOLD)
	_place(by, top + high, float(by_px) * 1.5, view.x)
	_words.append(by)
	for word: Label in _words:
		word.pivot_offset = word.size * 0.5
		word.modulate.a = 0.0
		_root.add_child(word)
	_add_hint(view)


## A word lands from a bit bigger, with a hit and a kick of the glow.
func _slam(word: Label) -> void:
	word.scale = Vector2.ONE * 1.5
	var tw := create_tween()
	tw.tween_property(word, ^"modulate:a", 1.0, 0.08)
	tw.parallel().tween_property(word, ^"scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_glow_kick(0.9, 0.45)
	_sfx(&"intro_hit", -7.0, 1.0 if word != _words[-1] else 0.85)


## His card is over: ours follows on the same hold.
func _loader_card_over() -> void:
	if _done:   # a join cut it
		return
	_on_loader_card = false
	_playing = false
	_ending = false
	_beats_on = false
	_elapsed = 0.0
	_words.clear()
	if is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	if not _cancelled:
		_play()
	if not _playing:
		_finish()


# ------------------------------------------------------------------ build

func _play() -> void:
	var logo_tex := _load_texture(LOGO_FILE)
	if logo_tex == null:
		_log("logo picture missing: no splash")
		return
	_playing = true
	_build(logo_tex)
	_start_timeline()
	set_process(true)
	set_process_input(true)
	_log("splash playing")


## A .webp in the mod folder as a texture (read as bytes: mods have no import step).
func _load_texture(rel: String) -> ImageTexture:
	var dir: String = (get_script() as Script).resource_path.get_base_dir().get_base_dir()
	var path := dir.path_join(rel)
	if not FileAccess.file_exists(path):
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	var img := Image.new()
	if img.load_webp_from_buffer(bytes) != OK or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


## An empty black screen over everything; returns its size.
func _stage() -> Vector2:
	_layer = CanvasLayer.new()
	_layer.name = "HoodRpSplash"
	_layer.layer = LAYER
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)

	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP   # nothing under it takes clicks while it plays
	_layer.add_child(_root)

	var black := ColorRect.new()
	black.color = BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(black)
	return _root.get_viewport_rect().size


## A round glow of one colour, added on top of what is under it, invisible until _glow_kick.
func _glow_rect(color: Color, strength: float, wide: float) -> TextureRect:
	var grad := Gradient.new()
	grad.set_color(0, Color(color, strength))
	grad.set_color(1, Color(color, 0.0))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	gtex.width = 256
	gtex.height = 256
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var glow := TextureRect.new()
	glow.texture = gtex
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.material = add
	glow.size = Vector2.ONE * wide
	glow.modulate.a = 0.0
	return glow


## Spray painted letters: a thick outline and a dark drop under it.
func _paint_outline(l: Label, px: int, outline: Color, drop: Color) -> void:
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", maxi(6, int(px / 7.0)))
	l.add_theme_color_override("font_shadow_color", drop)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", maxi(3, int(px / 14.0)))
	l.add_theme_constant_override("shadow_outline_size", maxi(6, int(px / 7.0)))


func _add_hint(view: Vector2) -> void:
	var small := maxi(13, int(view.y * 0.02))
	_hint = _label(HINT, small, Color(GOLD, 0.55))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.position = Vector2(0.0, 18.0)
	_hint.size = Vector2(view.x - 24.0, float(small) * 1.4)
	_hint.modulate.a = 0.0
	_root.add_child(_hint)


## Logo, name and byline as one block in the middle of the screen; credits at the bottom, the skip hint bottom right.
## Everything is placed by hand (no containers), so the tweens own position and scale.
func _build(logo_tex: ImageTexture) -> void:
	var view := _stage()
	var aspect := float(logo_tex.get_width()) / maxf(float(logo_tex.get_height()), 1.0)
	var logo_h := minf(view.y * LOGO_H, view.x * 0.8 / aspect)
	var logo_size := Vector2(logo_h * aspect, logo_h)
	var title_px := maxi(24, int(view.y * TITLE_H))
	var byline_px := maxi(14, int(view.y * BYLINE_H))
	var title_h := float(title_px) * 1.25
	var byline_h := float(byline_px) * 1.4
	var gap := view.y * GAP_H
	var top := (view.y - (logo_size.y + gap + title_h + byline_h)) * 0.5

	# blood red glow on the logo, added on top (the picture's background is solid black, a glow behind it would only
	# show as a box); it pumps on the beat
	_logo_mat = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = SPRAY_SHADER
	_logo_mat.shader = shader
	_logo_mat.set_shader_parameter(&"reveal", 0.0)
	_logo_mat.set_shader_parameter(&"flash", 0.0)
	_logo_mat.set_shader_parameter(&"seed", randf() * 10.0)
	_logo_mat.set_shader_parameter(&"overspray", RED)

	_logo = TextureRect.new()
	_logo.texture = logo_tex
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.material = _logo_mat
	_logo.position = Vector2((view.x - logo_size.x) * 0.5, top)
	_logo.size = logo_size
	_logo.pivot_offset = logo_size * 0.5
	_logo.modulate.a = 0.0
	_root.add_child(_logo)

	_glow = _glow_rect(RED, 0.3, logo_size.y * 1.45)
	_glow.position = _logo.position + logo_size * 0.5 - _glow.size * 0.5
	_root.add_child(_glow)

	# the name: white with a red outline and a dark red drop, like the spray painted letters of the HOOD RP art
	var y := top + logo_size.y + gap
	_title = _label(TITLE, title_px, WHITE)
	_paint_outline(_title, title_px, RED, DARK_RED)
	_place(_title, y, title_h, view.x)
	_title.modulate.a = 0.0
	_root.add_child(_title)

	_byline = _label(BYLINE, byline_px, GOLD)
	_place(_byline, y + title_h, byline_h, view.x)
	# letters appear in place (shaped first), so the centred line does not slide while it types out
	_byline.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_byline.visible_ratio = 0.0
	_root.add_child(_byline)

	var small := maxi(13, int(view.y * 0.02))
	_credits = _label(CREDITS, small, Color(WHITE, 0.6))
	_place(_credits, view.y - 18.0 - float(small) * 1.4, float(small) * 1.4, view.x)
	_credits.modulate.a = 0.0
	_root.add_child(_credits)

	_add_hint(view)


func _place(l: Label, y: float, h: float, w: float) -> void:
	l.position = Vector2(0.0, y)
	l.size = Vector2(w, h)
	l.pivot_offset = l.size * 0.5


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", UITheme.font_title())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ------------------------------------------------------------------ timeline

func _start_timeline() -> void:
	_timeline = create_tween()
	_timeline.tween_interval(LOGO_AT)
	_timeline.tween_callback(_logo_in)
	_timeline.tween_interval(TITLE_AT - LOGO_AT)
	_timeline.tween_callback(_title_in)
	_timeline.tween_interval(BYLINE_AT - TITLE_AT)
	_timeline.tween_callback(_byline_in)
	_timeline.tween_interval(BEATS_AT - BYLINE_AT)
	_timeline.tween_callback(_start_beats)
	_timeline.tween_interval(CREDITS_AT - BEATS_AT)
	_timeline.tween_callback(_fade_in.bind(_credits, 0.5))
	_timeline.tween_interval(FADE_AT - CREDITS_AT)
	_timeline.tween_callback(_end.bind(FADE_SECONDS))
	_fade_in(_hint, 0.4)


func _process(delta: float) -> void:
	_elapsed += delta
	if _capture_dir != "" and _elapsed >= _capture_next:
		_capture_next += CAPTURE_STEP
		_capture()
	if _beats_on and not _ending and _elapsed >= _next_beat:
		_next_beat += BEAT
		if _on_loader_card:
			for word: Label in _words:
				_bounce(word, 0.03)
		else:
			_bounce(_logo, 0.03)
		_glow_kick(0.7, 0.4)


## The logo sprays on: the paint spreads from the middle with a red overspray flash while it grows into place.
func _logo_in() -> void:
	_logo.scale = Vector2.ONE * 0.86
	var tw := create_tween()
	tw.tween_property(_logo, ^"modulate:a", 1.0, 0.18)
	tw.parallel().tween_property(_logo, ^"scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(_set_param.bind(&"reveal"), 0.0, 1.0, SPRAY_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(_set_param.bind(&"flash"), 1.0, 0.0, SPRAY_SECONDS + 0.25)
	# the glow comes once the paint lands, not before it (else a red blob shows on an empty screen)
	get_tree().create_timer(0.14).timeout.connect(_glow_kick.bind(0.9, 0.45))
	_sfx(&"intro_hit", -5.0, 0.85)


## The name drops in from a bit bigger and settles with a small overshoot, on the beat.
func _title_in() -> void:
	_title.scale = Vector2.ONE * 1.4
	_title.position.y += 10.0
	var tw := create_tween()
	tw.tween_property(_title, ^"modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(_title, ^"scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_title, ^"position:y", _title.position.y - 10.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_bounce(_logo, 0.025)
	_sfx(&"intro_on", -8.0)


## The credit line types out from left to right (the letters keep their places).
func _byline_in() -> void:
	create_tween().tween_property(_byline, ^"visible_ratio", 1.0, 0.45)


func _start_beats() -> void:
	_beats_on = true
	_next_beat = _elapsed


func _fade_in(node: CanvasItem, seconds: float) -> void:
	create_tween().tween_property(node, ^"modulate:a", 1.0, seconds)


func _bounce(node: Control, amount: float) -> void:
	node.scale = Vector2.ONE * (1.0 + amount)
	create_tween().tween_property(node, ^"scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _glow_kick(peak: float, rest: float) -> void:
	if not is_instance_valid(_glow):
		return
	var g := create_tween()
	g.tween_property(_glow, ^"modulate:a", peak, 0.05)
	g.tween_property(_glow, ^"modulate:a", rest, 0.4)


func _set_param(value: float, param: StringName) -> void:
	_logo_mat.set_shader_parameter(param, value)


## The game's own UI sounds, if this build has them (Sfx plays nothing for an id it doesn't know).
func _sfx(id: StringName, volume_db: float, pitch: float = 1.0) -> void:
	var sfx: Node = get_node_or_null(^"/root/Sfx")
	if sfx != null and sfx.has_method(&"play_ui"):
		sfx.call(&"play_ui", id, volume_db, pitch)


# ------------------------------------------------------------------ skip / end

## Any key, mouse button or pad button skips. Every press is eaten while it plays, so the menu under it never gets it.
func _input(event: InputEvent) -> void:
	if not _playing or _done:
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
	if _is_press(event) and _elapsed >= SKIP_GUARD:
		_end(SKIP_SECONDS)


static func _is_press(event: InputEvent) -> bool:
	return (event is InputEventKey and event.is_pressed() and not event.is_echo()) \
		or (event is InputEventMouseButton and event.is_pressed()) \
		or (event is InputEventJoypadButton and event.is_pressed())


func _end(seconds: float) -> void:
	if _ending or _done:
		return
	_ending = true
	if _timeline != null and _timeline.is_valid():
		_timeline.kill()
	_sfx(&"intro_off", -10.0)
	var tw := create_tween()
	tw.tween_property(_root, ^"modulate:a", 0.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_callback(_loader_card_over if _on_loader_card else _finish)


func _finish() -> void:
	if _done:
		return
	_done = true
	_playing = false
	_on_loader_card = false
	set_process(false)
	set_process_input(false)
	if _timeline != null and _timeline.is_valid():
		_timeline.kill()
	if is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	_log("splash done (%.1f s)" % _elapsed)
	_hand_back()


## One frame of the screen to <capture dir>/splash_NN.png (debug only, --hood-rp-splash-capture).
func _capture() -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	img.save_png(_capture_dir.path_join("splash_%02d.png" % _capture_n))
	_capture_n += 1


func _log(text: String) -> void:
	if hood != null:
		hood.log_info("splash: " + text, MOD)
