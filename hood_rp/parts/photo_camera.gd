extends Node
## The Brook 24 Camera on this client (switch `photo_cameras`; server modules/photo_cameras.gd, docs/photo_cameras.md). MIT License,
## Copyright (c) 2026 Rekington. Only shows and asks; does nothing on a server that isn't ours.
##
## - The item, always registered (also with the switch off), so kept cameras stay in saves.
## - Right click with it in the hand: up to the eye. Mouse wheel zooms, left click takes a photo, right click or Esc puts it
##   down. The viewfinder lies over the game's picture and under its HUD. It comes down by itself for what needs hands.
## - A photo is a second view of the same world from the same eye, SHOT pixels, for one frame: people, cars and light as they
##   are. Name tags, bubbles, bars and marks are left out of that frame, and so are first person hands and the HUD. Then it
##   goes to the server as a JPEG in pieces of PART bytes, one every PIECE_GAP s.
## - Who else holds one up (shared `camera_up`) does so on their body (parts/photo_hold.gd), and cam_flash lights and clicks.
## - The photos themselves come through parts/photo_box.gd: photo(id) gives one, or asks for it; signal photo_came(id).
##
## For the computer and the staff panel: texture(id), report(id), forget. Without a server: preview_finder(), preview_on(body),
## preview_photo(id, seed) (docs/photo_cameras.md "Drawing it without a server"). Engine.get_meta(&"hood_rp_photo_camera").
##
## Game pieces used: WorldRuntime.current, Player (camera, hand, inventory, _fp_hands_ok, _apply_view_mode, _set_camera_view,
## _camera_view, carry, phone, builder), UIManager, InputHints.key_line, UITheme, Sfx, NetUtil, GameConfig.field_of_view,
## BuildingInterior.without_fp, RenderingServer.instances_cull_aabb and frame_post_draw. Actions: alt_use_item, use_item,
## hotbar_next, hotbar_prev, ui_pause.

signal photo_came(id: String, ok: bool)
signal photo_went(id: String)     # staff took it away

const META := &"hood_rp_photo_camera"
const FEATURE := "photo_cameras"
const SHARE := "camera_up"
const PRICE_SHARE := "camera_price"
const ITEM_ID := &"hood_rp_camera"
## Equal to hood_rp_server modules/photo_cameras.gd ITEM_FIELDS.
const ITEM_FIELDS := {
	"display_name": "Brook 24 Camera",
	"description": "Holds 24 photos. Right click to look through it.",
	"category": 3,              # ItemData.Category.TOOL
	"max_stack": 1,
	"sell_value": 90,
	"buy_price": 450,
	"unlock_tier": 0,
	"illegal": false,
	"is_scrappable": false,
	"tint": Color(0.30, 0.31, 0.34),
	"icon_shape": 0,            # ItemData.IconShape.SQUARE
	"mesh_kind": 1,             # ItemData.MeshKind.PLATE
	"mesh_size": Vector3(0.13, 0.086, 0.07),
}
const SHOT := Vector2i(640, 480)   # equal to the server's
const PART := 8000                 # equal to the server's
const PIECE_GAP := 0.1
const JPG_LARGE := 110000          # a picture bigger than this is pressed harder
const GAP_MS := 2000               # the server's shot_gap at least: a press before that only clicks
const ANSWER_MS := 4000
const ZOOM_MOST := 2.5
const ZOOM_STEP := 0.25
const FRAME_SHARE := 0.80          # of the screen's height
const RAISE_SECONDS := 0.22
const BLINK_SECONDS := 0.14
const FLASH_SECONDS := 0.13
const TAGS_WITHIN := 90.0          # metres round the eye: name tags further away are too small to see
const AT_ONCE := 3                 # photos asked for at the same time
const TEXTURES_KEPT := 80
const HINT_SECONDS := 6.0
const HINT := "[use_item] Take photo   [hotbar_next] Zoom   [alt_use_item] Put down"
const HIDDEN_BIT := 1 << 9         # as parts/herald_camera.gd
const GIZMO_BIT := 1 << 19
const SHUTTER := &"hood_rp_shutter"
const TIED := ["cuffed", "hands_up", "surrendered", "kidnap"]
## Things of the game for players only that are no Label3D by themselves.
const OVER_HEADS := ["npc_health_bar.gd", "npc_notice_meter.gd", "dialogue_bubble.gd", "job_marker.gd"]

var hood
var net: Node
var up := false                    # the camera is at our eye
var zoom := 1.0
var count := -1                    # photos on it, -1 until the server said
var most := 24
var last_shot: Image               # the last picture we made (parts/selftest_photocam.gd)
var _dir := ""
var _slot := -1
var _was_view := 0
var _lift := 0.0
var _raised_ms := 0
var _last_ms := -100000
var _asked_ms := 0                 # a press the server has not answered, 0 for none
var _busy := false                 # a picture is being made or sent
var _pieces: Array = []            # messages still to send
var _piece_in := 0.0
var _layer: CanvasLayer
var _finder: Finder
var _hint: Control
var _dot_hidden := false
var _preview := false
var _ups := {}                     # peer -> true, from the server
var _held := {}                    # peer -> photo_hold.gd Holder
var _fresh := {}
var _tools: GDScript
var _shape: Variant
var _textures := {}                # id -> ImageTexture, the last TEXTURES_KEPT
var _want: Array = []              # [[id, staff]] still to ask for
var _asking := {}                  # id -> true
var _gone := {}                    # id -> true: taken away while we were here
var _told_ms := -100000


## What is seen through it: everything but the picture is black, corner marks, a middle mark, the count and the zoom.
class Finder extends Control:
	var count := -1
	var most := 24
	var zoom := 1.0
	var ready_to := true
	var dark := 0.0            # 1.0: the shutter is closed
	var low := 0.0             # how far it is still down, 0 to 1

	## The picture inside a screen of this size.
	static func frame_of(screen: Vector2) -> Rect2:
		var high := minf(screen.y * FRAME_SHARE, screen.x * 0.94 * SHOT.y / SHOT.x)
		var size_of := Vector2(high * SHOT.x / SHOT.y, high)
		return Rect2(((screen - size_of) * 0.5).round(), size_of.round())

	func _draw() -> void:
		var frame := frame_of(size)
		frame.position.y += low * size.y
		var black := Color(0.015, 0.015, 0.02)
		draw_rect(Rect2(0, 0, size.x, maxf(frame.position.y, 0.0)), black)
		draw_rect(Rect2(0, frame.end.y, size.x, maxf(size.y - frame.end.y, 0.0)), black)
		draw_rect(Rect2(0, frame.position.y, frame.position.x, frame.size.y), black)
		draw_rect(Rect2(frame.end.x, frame.position.y, size.x - frame.end.x, frame.size.y), black)
		if low > 0.0:
			draw_rect(frame, Color(black, low))
		if dark > 0.0:
			draw_rect(frame, Color(0, 0, 0, dark))
		var line := Color(0.93, 0.92, 0.86, 0.85)
		var inner := frame.grow(-frame.size.y * 0.045)
		var arm := frame.size.y * 0.075
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
			var at := inner.position + inner.size * corner
			draw_line(at, at + Vector2(arm * (1.0 - corner.x * 2.0), 0), line, 2.0)
			draw_line(at, at + Vector2(0, arm * (1.0 - corner.y * 2.0)), line, 2.0)
		var middle := frame.get_center()
		var mark := frame.size.y * 0.028
		draw_arc(middle, mark * 1.7, 0.0, TAU, 40, Color(line, 0.55), 1.5, true)
		draw_line(middle - Vector2(mark, 0), middle + Vector2(mark, 0), Color(line, 0.55), 1.5)
		draw_line(middle - Vector2(0, mark), middle + Vector2(0, mark), Color(line, 0.55), 1.5)
		var font := UITheme.font_title()
		var tall := clampi(int(frame.size.y * 0.042), 14, 40)
		var foot := frame.end.y + tall * 1.35
		var full := count >= most
		draw_string(font, Vector2(frame.position.x, foot), "%s / %d" % [str(count) if count >= 0 else "--", most], HORIZONTAL_ALIGNMENT_LEFT, -1, tall, Color(0.95, 0.42, 0.34) if full else line)
		draw_string(font, Vector2(frame.end.x - frame.size.x * 0.4, foot), "%.2fx" % zoom, HORIZONTAL_ALIGNMENT_RIGHT, frame.size.x * 0.4, tall, line)
		draw_circle(Vector2(middle.x, foot - tall * 0.35), tall * 0.22, Color(0.45, 0.85, 0.42) if ready_to and not full else Color(0.90, 0.36, 0.24))


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_dir = (get_script() as Script).resource_path.get_base_dir()
	process_priority = 100         # after the game's own hand, which sets the lens every frame
	if not ItemDB.has_item(ITEM_ID):
		hood.items.create(ITEM_ID, ITEM_FIELDS, "hood_rp")
	Engine.set_meta(META, self)
	_tools = load(_dir.path_join("photo_hold.gd"))
	var paper := load(_dir.get_base_dir().path_join("views/newspaper_hold.gd")) as GDScript
	_shape = paper.get_script_constant_map().get("Shape") if paper != null else null
	_load_shutter()
	net.on("cam_state", _on_state)
	net.on("cam_go", _on_go)
	net.on("cam_flash", _on_flash)
	net.on("photo_gone", _on_gone)
	net.shared_changed.connect(func(key: String, value: Variant) -> void:
		if key == SHARE:
			_set_ups(value)
		elif key == PRICE_SHARE:
			_set_price(value))
	net.active_changed.connect(_on_active)
	_box_later.call_deferred()


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)
	for peer: int in _held.keys():
		_let_go(peer)


func is_on() -> bool:
	return net != null and net.active and net.feature_on(FEATURE)


func _on_active(on: bool) -> void:
	_want.clear()
	_asking.clear()
	_textures.clear()
	_gone.clear()
	count = -1
	if on:
		_set_price(net.shared(PRICE_SHARE, null))
		_set_ups(net.shared(SHARE, {}))
		_fresh.clear()   # they held it up before we came
		return
	_set_ups({})
	put_down()
	_busy = false
	_pieces.clear()


## The hardware store's window counts with the item's own price: the server says what that is.
func _set_price(value: Variant) -> void:
	var item := ItemDB.get_item(ITEM_ID)
	if item != null and (value is int or value is float) and float(value) > 0.0:
		item.buy_price = int(value)
		item.sell_value = floori(float(value) / 5.0)


func _load_shutter() -> void:
	var sirens := load(_dir.path_join("sirens.gd")) as GDScript
	var wav: AudioStreamWAV = sirens.call(&"_load_wav", _dir.get_base_dir().path_join("assets/camera/shutter.wav")) if sirens != null else null
	if wav == null:
		hood.log_error("the camera's shutter sound is missing", "hood_rp")
		return
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	Sfx.register(SHUTTER, wav)


# ------------------------------------------------------------------ up to the eye and down

func _input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed() or not is_on() or not UIManager.gameplay_has_focus():
		return
	if up:
		if press(event):
			get_viewport().set_input_as_handled()
		return
	var player: Variant = hood.player()
	if not _in_hand(player):
		return
	if event.is_action_pressed(&"alt_use_item") and _why_not(player) == "":
		get_viewport().set_input_as_handled()
		take_up()
	elif event.is_action_pressed(&"use_item") and Time.get_ticks_msec() - _told_ms > 15000 and _why_not(player) == "":
		_told_ms = Time.get_ticks_msec()
		hood.ui.toast(hood.t("Right click to look through it"), 0)


## What a press does while it is up; true when it was ours. Everything else goes on as always.
func press(event: InputEvent) -> bool:
	if event.is_action_pressed(&"use_item"):
		shoot()
	elif event.is_action_pressed(&"alt_use_item") or event.is_action_pressed(&"ui_pause"):
		put_down()
	elif event.is_action_pressed(&"hotbar_next"):
		zoom = maxf(zoom - ZOOM_STEP, 1.0)
	elif event.is_action_pressed(&"hotbar_prev"):
		zoom = minf(zoom + ZOOM_STEP, ZOOM_MOST)
	else:
		return false
	return true


static func _in_hand(player: Variant) -> bool:
	return player != null and is_instance_valid(player) and player.get(&"inventory") != null \
		and player.inventory.selected_item_id() == ITEM_ID and not player.is_weapon_holstered()


## Why it cannot be held up now, "" when it can. The server looks again.
func _why_not(player: Variant) -> String:
	if not _in_hand(player):
		return "no camera"
	if player.is_dead() or player.is_ragdolling() or player.is_in_vehicle():
		return "not now"
	var me := str(int(player.peer_id))
	for table: String in TIED:
		var rows: Variant = net.shared(table, {})
		if rows is Dictionary and (rows as Dictionary).has(me):
			return "tied"
	if UIManager.has_blocking_window() or bool(UIManager.cinematic):
		return "a window"
	var phone: Variant = player.get(&"phone")
	if phone is Object and is_instance_valid(phone) and bool(phone.is_raised()):
		return "the phone"
	var carry: Variant = player.get(&"carry")
	if carry is Object and is_instance_valid(carry) and bool(carry.is_carrying()):
		return "carrying"
	var builder: Variant = player.get(&"builder")
	if builder is Object and is_instance_valid(builder) and (bool(builder.is_building()) or bool(builder.destroy_mode)):
		return "building"
	return "busy" if player.is_store_building() or player.is_playing_billiards() else ""


func take_up() -> void:
	var player: Variant = hood.player()
	if up or not _in_hand(player):
		return
	_make_finder()
	up = true
	zoom = 1.0
	count = -1
	_raised_ms = Time.get_ticks_msec()
	_slot = int(player.inventory.selected_index)
	if _lift <= 0.0:   # else it was still coming down: the view before that one counts
		_was_view = int(player.get(&"_camera_view")) if player.get(&"_camera_view") != null else 0
	if _was_view != 0:   # through a camera you look with your own eyes
		_view_to(player, 0)
	_layer.visible = true
	net.request("cam_raise", {"up": true})


func put_down() -> void:
	if not up:
		return
	up = false
	_asked_ms = 0
	if not _preview and net.active:
		net.request("cam_raise", {"up": false})


static func _view_to(player: Variant, view: int) -> void:
	player.call(&"_set_camera_view", view)
	player.set(&"_third_person_arm", -1.0)
	player.call(&"_apply_view_mode")
	var camera: Variant = player.get(&"camera")
	if camera is Camera3D:
		(camera as Camera3D).position = Vector3.ZERO
		(camera as Camera3D).rotation = Vector3.ZERO
	player.call(&"_apply_active_camera")


func _process(delta: float) -> void:
	_send_pieces(delta)
	_ask_photos()
	if not _ups.is_empty() or not _held.is_empty():
		_hold_all()
	if _asked_ms != 0 and Time.get_ticks_msec() - _asked_ms > ANSWER_MS:
		_asked_ms = 0
	if _layer == null or not _layer.visible or _preview:
		return
	var player: Variant = hood.player()
	if player != null and not is_instance_valid(player):
		player = null
	if up and (player == null or _why_not(player) != "" or int(player.inventory.selected_index) != _slot):
		put_down()
	if up and int(player.get(&"_camera_view")) != 0:   # the view key was pressed
		_view_to(player, 0)
	_lift = move_toward(_lift, 1.0 if up else 0.0, delta / RAISE_SECONDS)
	if not up and _lift <= 0.0:
		_layer.visible = false
		_show_dot(true)
		if player != null:
			if _was_view != 0 and not player.is_dead() and not player.is_in_vehicle():
				_view_to(player, _was_view)
			else:
				player.call(&"_apply_view_mode")   # the game's own hands come back
		_was_view = 0
		return
	if player != null and player.get(&"camera") is Camera3D:
		player.set(&"_fp_hands_ok", false)
		if player.get(&"hand") is Node3D:
			(player.get(&"hand") as Node3D).visible = false
		if up:
			(player.get(&"camera") as Camera3D).fov = fov_at(GameConfig.field_of_view, zoom)
	_show_dot(false)
	_finder.low = 1.0 - smoothstep(0.0, 1.0, _lift)
	_finder.dark = move_toward(_finder.dark, 0.0, delta / BLINK_SECONDS)
	_finder.count = count
	_finder.most = most
	_finder.zoom = zoom
	_finder.ready_to = not _busy and _asked_ms == 0 and Time.get_ticks_msec() - _last_ms >= GAP_MS
	_finder.queue_redraw()
	var left := HINT_SECONDS - (Time.get_ticks_msec() - _raised_ms) / 1000.0
	_hint.modulate.a = clampf(left, 0.0, 1.0)
	_hint.visible = left > 0.0


## A lens drawn closer: half the width at zoom 2.
static func fov_at(fov: float, by: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) / maxf(by, 1.0)))


func _show_dot(on: bool) -> void:
	if on != _dot_hidden:
		return
	var hud := UIManager.hud_node()
	var dot: Variant = hud.get(&"crosshair") if hud != null else null
	if dot is CanvasItem and is_instance_valid(dot):
		(dot as CanvasItem).modulate.a = 1.0 if on else 0.0
		_dot_hidden = not on


## Over the game's picture and under its HUD (layer 2); it takes no mouse and no focus.
func _make_finder() -> void:
	if _layer != null:
		return
	_layer = CanvasLayer.new()
	_layer.name = "HoodRpViewfinder"
	_layer.layer = 1
	_layer.visible = false
	add_child(_layer)
	_finder = Finder.new()
	_finder.name = "Finder"
	_finder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_finder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_finder)
	_hint = InputHints.key_line(hood.t(HINT))
	_hint.name = "Hint"
	_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_hint.offset_top = 14.0
	if _hint is HFlowContainer:
		(_hint as HFlowContainer).alignment = FlowContainer.ALIGNMENT_CENTER
	_layer.add_child(_hint)


func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	if data.get("n") is int or data.get("n") is float:
		count = int(data["n"])
		most = int(data.get("most", most))
	if String(data.get("text", "")) != "":
		hood.ui.toast(hood.t(String(data["text"])), 2)
	if up and not bool(data.get("up", true)):
		up = false   # the server put it down


# ------------------------------------------------------------------ taking one

func shoot() -> void:
	if _busy or _asked_ms != 0 or Time.get_ticks_msec() - _last_ms < GAP_MS or Time.get_ticks_msec() - _raised_ms < 300:
		return
	if count >= most:
		hood.ui.toast(hood.t("The camera is full"), 2)
		return
	_asked_ms = Time.get_ticks_msec()
	net.request("cam_shoot", {})


func _on_go(data: Variant) -> void:
	_asked_ms = 0
	if not data is Dictionary:
		return
	if not bool(data.get("ok", false)):
		hood.ui.toast(hood.t(String(data.get("text", ""))), 2)
		return
	var token := int(data.get("token", 0))
	var player: Variant = hood.player()
	_last_ms = Time.get_ticks_msec()
	_busy = true
	var bytes := PackedByteArray()
	if player != null and is_instance_valid(player) and player.get(&"camera") is Camera3D:
		var eye: Camera3D = player.get(&"camera")
		_flash(eye, true)
		var shown := eye.fov
		var image := await shot(eye, shot_fov(shown, _finder.size if _finder != null else Vector2(1280, 720)))
		if _finder != null:
			_finder.dark = 1.0
		last_shot = image
		if image != null:
			bytes = pressed(image)
	if not net.active:
		_busy = false
		return
	_pieces = pieces_of(bytes, token)


## The lens of the photo: what stands inside the viewfinder's frame, no more and no less.
static func shot_fov(fov: float, screen: Vector2) -> float:
	var share := Finder.frame_of(screen).size.y / maxf(screen.y, 1.0)
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(fov) * 0.5) * share))


## The world from this eye, SHOT large, or null when this game draws nothing. Also used by the drawing script.
func shot(eye: Camera3D, fov: float) -> Image:
	if DisplayServer.get_name() == "headless" or eye == null or not eye.is_inside_tree():
		return null
	var view := SubViewport.new()
	view.name = "HoodRpPhoto"
	view.size = SHOT
	view.world_3d = eye.get_world_3d()
	view.msaa_3d = Viewport.MSAA_4X
	view.audio_listener_enable_3d = false
	view.handle_input_locally = false
	view.positional_shadow_atlas_size = 2048
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var lens := Camera3D.new()
	lens.fov = clampf(fov, 5.0, 120.0)
	lens.near = eye.near
	lens.far = eye.far
	lens.keep_aspect = Camera3D.KEEP_HEIGHT
	lens.attributes = eye.attributes
	lens.environment = eye.environment
	lens.cull_mask = BuildingInterior.without_fp(eye.cull_mask) & ~HIDDEN_BIT & ~GIZMO_BIT
	view.add_child(lens)
	add_child(view)
	lens.current = true
	lens.global_transform = eye.global_transform.orthonormalized()
	await get_tree().process_frame
	if not is_instance_valid(eye) or not eye.is_inside_tree():
		view.queue_free()
		return null
	lens.global_transform = eye.global_transform.orthonormalized()
	var marks := marks_near(eye)
	var layers: Array = marks.map(func(v: VisualInstance3D) -> int: return v.layers)
	for v: VisualInstance3D in marks:
		v.layers = HIDDEN_BIT
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	for i: int in marks.size():
		if is_instance_valid(marks[i]):
			(marks[i] as VisualInstance3D).layers = layers[i]
	var image := view.get_texture().get_image()
	view.queue_free()
	if image == null or image.is_empty():
		return null
	image.convert(Image.FORMAT_RGB8)
	return image


## What hangs in the air near this eye for players only: name tags, bubbles, bars, pops, pings. Signs of shops stay.
func marks_near(eye: Camera3D) -> Array:
	var out: Array = []
	var room := AABB(eye.global_position - Vector3.ONE * TAGS_WITHIN, Vector3.ONE * TAGS_WITHIN * 2.0)
	for id: int in RenderingServer.instances_cull_aabb(room, eye.get_world_3d().scenario):
		var v := instance_from_id(id) as VisualInstance3D
		if v != null and is_mark(v):
			out.append(v)
	return out


static func is_mark(v: VisualInstance3D) -> bool:
	if v is Label3D and ((v as Label3D).billboard != BaseMaterial3D.BILLBOARD_DISABLED or (v as Label3D).no_depth_test):
		return true
	if v is SpriteBase3D and ((v as SpriteBase3D).billboard != BaseMaterial3D.BILLBOARD_DISABLED or (v as SpriteBase3D).no_depth_test):
		return true
	var node: Node = v
	for i: int in 4:
		if node == null:
			return false
		if node.is_in_group(&"hood_rp_photo_hidden") or node.is_in_group(&"ping_marker"):
			return true
		var script := node.get_script() as Script
		if script != null and OVER_HEADS.has(script.resource_path.get_file()):
			return true
		node = node.get_parent()
	return false


static func pressed(image: Image) -> PackedByteArray:
	var out := PackedByteArray()
	for quality: float in [0.86, 0.72, 0.55]:
		out = image.save_jpg_to_buffer(quality)
		if out.size() <= JPG_LARGE:
			break
	return out


## The messages of a picture. Without one: a single empty piece, which tells the server that nothing came out. Pure.
static func pieces_of(bytes: PackedByteArray, token: int) -> Array:
	var of := ceili(bytes.size() / float(PART))
	if of == 0:
		return [{"token": token, "i": 0, "of": 0, "data": PackedByteArray()}]
	var out: Array = []
	for i: int in of:
		out.append({"token": token, "i": i, "of": of, "data": bytes.slice(i * PART, (i + 1) * PART)})
	return out


func _send_pieces(delta: float) -> void:
	_piece_in -= delta
	if _pieces.is_empty() or _piece_in > 0.0:
		return
	_piece_in = PIECE_GAP
	net.request("cam_part", _pieces.pop_front())
	if _pieces.is_empty():
		_busy = false


# ------------------------------------------------------------------ the flash and the click

func _on_flash(data: Variant) -> void:
	if not data is Dictionary or not is_on():
		return
	var peer := int(data.get("peer", 0))
	var player := NetUtil.player_for_peer(peer)
	if player == null or not is_instance_valid(player):
		return
	var holder: Variant = _held.get(peer)
	if is_instance_valid(holder) and holder.model is Node3D and (holder.model as Node3D).is_inside_tree():
		_flash(holder.model, false)
	else:
		_flash(player, false)


## A short white light in front of `at` and the click there. `own`: at our own eye, which looks along -Z.
func _flash(at: Node3D, own: bool) -> void:
	var light := OmniLight3D.new()
	light.name = "HoodRpFlash"
	light.light_color = Color(1.0, 0.98, 0.93)
	light.light_energy = 3.2
	light.omni_range = 11.0
	light.omni_attenuation = 1.1
	light.shadow_enabled = false
	light.light_cull_mask = 0xFFFFF & ~BuildingInterior.FP_MASK
	at.add_child(light)
	light.position = Vector3(0.05, 0.08, -0.25) if own else (Vector3(0.045, 0.06, 0.12) if not at is Player else Vector3(0.0, 1.6, -0.3))
	if not own:
		var glare := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.035
		ball.height = 0.07
		ball.radial_segments = 8
		ball.rings = 4
		glare.mesh = ball
		var white := StandardMaterial3D.new()
		white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		white.albedo_color = Color(1.0, 1.0, 0.97)
		glare.material_override = white
		glare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		light.add_child(glare)
	Sfx.play_at(SHUTTER, at, -8.0 if own else -4.0, randf_range(0.97, 1.03), 25.0, 4.0)
	get_tree().create_timer(FLASH_SECONDS, true, false, true).timeout.connect(func() -> void:
		if is_instance_valid(light):
			light.queue_free())


# ------------------------------------------------------------------ others who hold one up

func _set_ups(value: Variant) -> void:
	var now := {}
	if value is Dictionary and net.active:
		for key: Variant in value:
			var peer := int(str(key))
			now[peer] = true
			if not _ups.has(peer) and not _held.has(peer):
				_fresh[peer] = true
	_ups = now


func _hold_all() -> void:
	var player: Variant = hood.player()
	var own := int(player.peer_id) if player != null and is_instance_valid(player) else 0
	for peer: int in _held.keys():
		var holder: Variant = _held[peer]
		if not is_instance_valid(holder) or _body_of(peer) == null:
			_let_go(peer)
		elif not _ups.has(peer):
			holder.goal = 0.0
			if holder.amount <= 0.0:
				_let_go(peer)
	for peer: int in _ups:
		if peer != own:
			_hold_one(peer)


func _hold_one(peer: int) -> void:
	var player := NetUtil.player_for_peer(peer)
	var body := _body_of(peer)
	var skeleton: Skeleton3D = body.get(&"skeleton") as Skeleton3D if body != null else null
	if player == null or skeleton == null or _tools == null or _shape == null:
		return
	if player.is_dead() or player.is_ragdolling() or player.is_in_vehicle():
		_let_go(peer)
		return
	var holder: Variant = _held.get(peer)
	if is_instance_valid(holder) and (holder as Node).get_parent() != skeleton:
		_let_go(peer)   # another body was put on
		holder = null
	if not is_instance_valid(holder):
		var model := model_of()
		if model == null:
			return
		holder = _tools.hold_on(skeleton, model, _shape, 0.0 if _fresh.has(peer) else 1.0)
		_held[peer] = holder
	_fresh.erase(peer)
	var last := skeleton.get_child_count() - 1
	if (holder as Node).get_index() != last:
		skeleton.move_child(holder, last)   # after the game's aiming and our leaning
	holder.goal = 1.0
	_show_carried(body, false)


## The camera itself, its foot at 0 and its front to +Z (item_looks.gd), null before the items are dressed.
static func model_of() -> Node3D:
	var item := ItemDB.get_item(ITEM_ID)
	return item.world_scene.instantiate() as Node3D if item != null and item.world_scene != null else null


## The one hanging in the right hand is the one at the eye: it is not seen twice.
static func _show_carried(body: Object, on: bool) -> void:
	if body == null or not body.has_method(&"held_visual"):
		return
	var carried: Variant = body.call(&"held_visual")
	if carried is Node3D and is_instance_valid(carried):
		(carried as Node3D).visible = on


func _let_go(peer: int) -> void:
	var holder: Variant = _held.get(peer)
	if is_instance_valid(holder):
		(holder as Node).queue_free()
	_held.erase(peer)
	_show_carried(_body_of(peer), true)


static func _body_of(peer: int) -> Object:
	var player := NetUtil.player_for_peer(peer)
	if player == null or not is_instance_valid(player):
		return null
	var body: Variant = player.get(&"character")
	return body as Object if body is Object and is_instance_valid(body) else null


# ------------------------------------------------------------------ photos to look at (the computer, letters, pages, staff)

func _box() -> Node:
	return Engine.get_meta(&"hood_rp_photo_box") if Engine.has_meta(&"hood_rp_photo_box") else null


func _box_later() -> void:
	var box := _box()
	if box != null and not box.is_connected(&"came", _on_came):
		box.connect(&"came", _on_came)


## The picture of a photo, or null: then it is asked for and photo_came tells when it is there. The server decides who sees it.
func texture(id: String, staff := false) -> Texture2D:
	if id == "" or _gone.has(id):
		return null
	if _textures.has(id):
		return _textures[id]
	var box := _box()
	if box == null:
		return null
	var image: Image = box.call(&"image", id)
	if image != null:
		keep_texture(id, image)
		return _textures[id]
	if net != null and net.active and not bool(box.call(&"lost", id)) and not _asking.has(id) and not _want.any(func(row: Array) -> bool: return row[0] == id):
		_box_later()
		_want.append([id, staff])
	return null


func keep_texture(id: String, image: Image) -> void:
	_textures[id] = ImageTexture.create_from_image(image)
	while _textures.size() > TEXTURES_KEPT:
		_textures.erase(_textures.keys()[0])


## Did the server have none for us?
func missing(id: String) -> bool:
	var box := _box()
	return _gone.has(id) or box == null or bool(box.call(&"lost", id))


func _ask_photos() -> void:
	while not _want.is_empty() and _asking.size() < AT_ONCE:
		var row: Array = _want.pop_front()
		var id := String(row[0])
		var ask := {"id": id, "staff": true} if bool(row[1]) else {"id": id}
		var box := _box()
		if box == null:
			return
		_asking[id] = true
		box.call(&"want", id, func() -> void: net.request("photo_get", ask))
		if bool(box.call(&"has", id)) or bool(box.call(&"lost", id)):   # nothing will come any more
			_on_came.call_deferred(id, bool(box.call(&"has", id)))


func _on_came(id: String, ok: bool) -> void:
	if _asking.erase(id):
		photo_came.emit(id, ok)


func _on_gone(data: Variant) -> void:
	if not data is Dictionary:
		return
	var id := String(data.get("id", ""))
	_gone[id] = true
	_textures.erase(id)
	var box := _box()
	if box != null:
		box.call(&"forget", id)
	photo_went.emit(id)


## Staff gave it back: it may be asked for again.
func forget(id: String) -> void:
	_gone.erase(id)


func report(id: String) -> void:
	net.request("photo_report", {"id": id})


# ------------------------------------------------------------------ drawing it without a server (docs/photo_cameras.md)

## The viewfinder over whatever is drawn now, or away with it.
func preview_finder(on: bool, photos := 7, close := 1.0, loading := false) -> Control:
	_make_finder()
	_preview = on
	_layer.visible = on
	_hint.visible = on
	_hint.modulate.a = 1.0
	_finder.count = photos
	_finder.zoom = close
	_finder.ready_to = not loading
	_finder.low = 0.0
	_finder.dark = 0.0
	_finder.queue_redraw()
	return _finder


## Puts a camera to the eye of a body (a CharacterVisual or its Skeleton3D). Free the node it gives to take it away.
func preview_on(body: Node) -> Node:
	var skeleton: Skeleton3D = body as Skeleton3D if body is Skeleton3D else body.get(&"skeleton") as Skeleton3D
	var model := model_of()
	if skeleton == null or model == null or _shape == null:
		return null
	return _tools.hold_on(skeleton, model, _shape, 1.0)


## A made up photo under a made up id, for screens drawn without a server.
func preview_photo(id: String, seed_of: int) -> Image:
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_of
	var image := Image.create_empty(SHOT.x, SHOT.y, false, Image.FORMAT_RGB8)
	var sky := Color.from_hsv(dice.randf_range(0.52, 0.66), 0.35, dice.randf_range(0.35, 0.85))
	image.fill(sky)
	image.fill_rect(Rect2i(0, 330, SHOT.x, 150), Color(0.24, 0.24, 0.26))
	var x := 0
	while x < SHOT.x:
		var wide := dice.randi_range(60, 150)
		var high := dice.randi_range(110, 270)
		var wall := Color.from_hsv(dice.randf_range(0.02, 0.12), 0.35, dice.randf_range(0.25, 0.55))
		image.fill_rect(Rect2i(x, 330 - high, wide, high), wall)
		for wy: int in range(330 - high + 14, 312, 34):
			for wx: int in range(x + 10, x + wide - 16, 26):
				image.fill_rect(Rect2i(wx, wy, 13, 18), Color(0.95, 0.82, 0.45) if dice.randf() < 0.4 else wall.darkened(0.5))
		x += wide
	for i: int in 3:
		var px := dice.randi_range(60, SHOT.x - 90)
		var coat := Color.from_hsv(dice.randf(), 0.5, 0.6)
		image.fill_rect(Rect2i(px, 300, 34, 74), coat)
		image.fill_rect(Rect2i(px + 6, 270, 22, 26), Color(0.72, 0.52, 0.40))
		image.fill_rect(Rect2i(px + 3, 374, 12, 52), Color(0.15, 0.16, 0.22))
		image.fill_rect(Rect2i(px + 19, 374, 12, 52), Color(0.15, 0.16, 0.22))
	_gone.erase(id)
	keep_texture(id, image)
	return image
