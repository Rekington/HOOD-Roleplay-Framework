extends JuicyWindow
## J56: sitting at one of our computers. The camera stands in front of the monitor in the world, the desktop
## (views/computer_os.gd) is drawn on the monitor's own screen, and the mouse and the keys land on it. The room stays in
## view. MIT License, Copyright (c) 2026 Rekington. See docs/computers.md.
##
## Looking: hold the right mouse button and move (pad: the right stick). Past AWAY_YAW or AWAY_PITCH the player looks
## away: the monitor shows its idle picture and takes no clicks and no keys until they look back.
## Leaving: Esc (after the launcher and the program), the Leave buttons, any walking key while no text field is in use,
## another window, going down, being cuffed or held, or the computer going away. The server has the last word and frees
## the computer by itself when this client says nothing.
##
## While HOOD 2000 runs (os_shell.gd, the switch `pc_shell`) the seat gives it every key but PASS and the PC's own, and a
## short click of the right button; with the desktop before it nothing here is different.
##
## The game's own parts do the hard work, as its ATM does: Player.enter_screen_view / exit_inventory_view (the camera),
## ScreenOverlay (the picture at full resolution over the monitor), JuicyWindow and UIManager (cursor, window stack),
## PadNav (the controller walks the desktop's buttons).

signal left(told: bool)     # told: the server already knows

const ID := &"hood_rp_computer"
const FILL := 0.6            # the screen's share of the view's height
const FILL_WIDE := 0.86      # and at most this much of its width
const LOOK_YAW := 70.0       # how far the head turns, degrees
const LOOK_PITCH := 35.0
const AWAY_YAW := 28.0       # past this the player looks away
const AWAY_PITCH := 22.0
const LOOK_SPEED := 0.16     # degrees per pixel of mouse
const PAD_DEAD := 0.35
const CHECK_SECONDS := 0.25
const WALK := [&"move_forward", &"move_back", &"move_left", &"move_right"]
const OFF_SCREEN := Vector2(-8, -8)
const PASS := [&"hood_rp_voice_ptt", &"hood_rp_radio_ptt", &"hood_rp_report", &"hood_rp_admin", &"chat"]   # HOOD 2000: these still go to the game
const CLICK_MS := 250        # HOOD 2000: a right press let go within this, and CLICK_FAR pixels, is a click and no look
const CLICK_FAR := 6.0

var part                     # parts/computer_screen.gd
var os                       # views/computer_os.gd, or computer/os_shell.gd
var computer: Node3D
var quad: MeshInstance3D
var device := ""
var away := false
var overlay: ScreenOverlay
var _catch: Control
var _hint: Label
var _look := Vector2.ZERO    # yaw, pitch in degrees
var _pad_look := false
var _on_screen := false
var _right := {}             # HOOD 2000: the right press that is held: {ms, far}
var _told := false
var _wait := 0.0
var _cross: CanvasItem        # the game's crosshair, unseen while somebody sits here
var _cross_alpha := 1.0


func _init() -> void:
	window_id = ID
	name = "HoodRpComputer"
	dither_background = false
	exclusive = true
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_catch = Control.new()
	_catch.name = "HitCatch"
	_catch.set_anchors_preset(Control.PRESET_FULL_RECT)
	_catch.mouse_filter = Control.MOUSE_FILTER_STOP
	_catch.gui_input.connect(_on_mouse)
	add_child(_catch)
	var panel := Control.new()
	panel.name = "Panel"
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	_hint = Label.new()
	_hint.name = "Hint"
	_hint.text = "Hold right mouse: look around    Esc: back"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -44.0
	_hint.offset_bottom = -16.0
	panel.add_child(_hint)


func _on_ready_configured() -> void:
	overlay = ScreenOverlay.new()
	add_child(overlay)
	set_process(false)


## Sits down. `state` is what the server sent with it.
func sit(node: Node3D, device_id: String, state: Dictionary) -> void:
	computer = node
	quad = node.get_node(^"Screen") as MeshInstance3D
	device = device_id
	_look = Vector2.ZERO
	_pad_look = false
	_told = false
	_on_screen = false
	away = false
	os.start(device, state)
	ScreenOverlay.fit_view(os.view, os.SCREEN, FILL)
	UIManager.open(ID)


## Gets up. `told`: the server closed it, so it needs no word from us.
func get_up(told := false) -> void:
	_told = _told or told
	close()


func _on_before_open() -> void:
	_wait = 0.0
	_show_desktop(true)
	var player := _player()
	if player != null:
		player.enter_screen_view(view_pose())
	_hide_crosshair(true)
	set_process(true)


func _exit_tree() -> void:
	_hide_crosshair(false)


## The game shows its crosshair again every frame (hud.gd _update_prompt), so it is made see-through, not hidden.
func _hide_crosshair(on: bool) -> void:
	if on and _cross == null:
		var hud: Node = UIManager.hud_node()
		_cross = hud.get(&"crosshair") as CanvasItem if hud != null else null
		if _cross != null:
			_cross_alpha = _cross.modulate.a
			_cross.modulate.a = 0.0
	elif not on:
		if is_instance_valid(_cross):
			_cross.modulate.a = _cross_alpha
		_cross = null


func _on_before_close() -> void:
	set_process(false)
	_hide_crosshair(false)
	overlay.set_active(false)
	var player := _player()
	if player != null and player.is_inventory_view():
		player.exit_inventory_view()
	os.stop()
	if is_instance_valid(quad):
		part.paint(computer)
	computer = null
	quad = null
	left.emit(_told)


func _player() -> Player:
	var p := UIManager.local_player as Player
	return p if is_instance_valid(p) else null


func _process(delta: float) -> void:
	if not is_open:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = CHECK_SECONDS
		if must_leave():
			get_up()
			return
	_read_pad(delta)
	var player := _player()
	if player != null and is_instance_valid(quad):
		player.set(&"_screen_cam", view_pose())   # the game reads it every frame while the view is on


## Anything that takes the player off the chair on this side. The server checks the same for itself.
func must_leave() -> bool:
	var player := _player()
	if player == null or not is_instance_valid(quad) or not quad.is_inside_tree():
		return true
	if player.is_dead() or player.is_ragdolling() or player.is_in_vehicle() or part.tied(player):
		return true
	if not part.net.active or not part.net.feature_on(part.FEATURE):
		return true
	if not player.is_inventory_view():
		return true   # the game refused the view, or took it back
	if UIManager.open_stack.is_empty():
		return false
	var top: JuicyWindow = UIManager.open_stack.back()
	return top != self and top.blocks_gameplay


# ------------------------------------------------------------------ the camera

## In front of the monitor, so far off that its screen fills FILL of the view, turned by the look.
func view_pose() -> Transform3D:
	var at := quad.global_transform.orthonormalized()
	var fov := 75.0
	var aspect := 16.0 / 9.0
	var player := _player()
	if player != null and player.camera != null:
		fov = player.camera.fov
		var vp := player.camera.get_viewport()
		if vp != null and vp.get_visible_rect().size.y > 0.0:
			aspect = vp.get_visible_rect().size.x / vp.get_visible_rect().size.y
	var size := (quad.mesh as QuadMesh).size
	var pose := Transform3D(at.basis, at.origin + at.basis.z * distance_for(size, fov, aspect))
	pose.basis = pose.basis * Basis(Vector3.UP, deg_to_rad(_look.x)) * Basis(Vector3.RIGHT, deg_to_rad(_look.y))
	return pose


static func distance_for(size: Vector2, fov: float, aspect: float) -> float:
	var half := tan(deg_to_rad(clampf(fov, 20.0, 130.0)) * 0.5)
	return maxf(size.y / FILL, size.x / FILL_WIDE / maxf(aspect, 0.5)) / (2.0 * half)


func turn(by: Vector2) -> void:
	_look = Vector2(clampf(_look.x + by.x, -LOOK_YAW, LOOK_YAW), clampf(_look.y + by.y, -LOOK_PITCH, LOOK_PITCH))
	var gone := looks_away(_look)
	if gone != away:
		_show_desktop(not gone)


static func looks_away(look: Vector2) -> bool:
	return absf(look.x) > AWAY_YAW or absf(look.y) > AWAY_PITCH


## On: the desktop on the monitor, taking clicks. Off: its idle picture, taking none.
func _show_desktop(on: bool) -> void:
	away = not on
	os.set_awake(on)
	if not is_instance_valid(quad):
		return
	if on:
		part.put_picture(quad, os.view.get_texture())
		var s := (quad.mesh as QuadMesh).size * 0.5
		overlay.bind({"mesh": quad, "uv_rect": Rect2(0.0, 0.0, 1.0, 1.0), "flip_v": false, "grain_mix": 0.0,
			"tris": [{"a": Vector3(-s.x, s.y, 0.0), "b": Vector3(s.x, s.y, 0.0), "c": Vector3(-s.x, -s.y, 0.0),
				"uva": Vector2(0, 0), "uvb": Vector2(1, 0), "uvc": Vector2(0, 1)}]}, os.view)
	else:
		_leave_screen()
		part.put_picture(quad, null if is_shell() and os.power() == "off" else os.idle_texture(device, false))
	overlay.set_active(on)


func _read_pad(delta: float) -> void:
	var stick := Vector2(Input.get_joy_axis(Pad.device, JOY_AXIS_RIGHT_X), 0.0)
	if absf(stick.x) > PAD_DEAD:
		_pad_look = true
		turn(Vector2(-stick.x * LOOK_YAW - _look.x, 0.0) * minf(delta * 6.0, 1.0))
	elif _pad_look:   # the stick let go: the head comes back
		turn(-_look * minf(delta * 6.0, 1.0))
		if _look.length() < 0.5:
			turn(-_look)
			_pad_look = false


# ------------------------------------------------------------------ the mouse

func _on_mouse(event: InputEvent) -> void:
	var mouse := event as InputEventMouse
	if not is_open or mouse == null:
		return
	_catch.accept_event()
	var button := mouse as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_RIGHT:
		_right_button(button)
		return
	var motion := mouse as InputEventMouseMotion
	if motion != null and (motion.button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
		if not _right.is_empty():   # not a look yet: it may be a click
			_right["far"] = float(_right["far"]) + motion.relative.length()
			if float(_right["far"]) < CLICK_FAR and Time.get_ticks_msec() - int(_right["ms"]) < CLICK_MS:
				return
		_pad_look = false
		turn(-motion.relative * LOOK_SPEED)
		return
	var uv := pick(mouse.global_position)
	if away or uv.x < 0.0:
		_leave_screen()
		return
	_on_screen = true
	os.point(uv * Vector2(os.SCREEN), true)
	_push_mouse(mouse, uv * Vector2(os.SCREEN))


## A short click of the right button opens a menu on the screen; anything longer or further is a look.
func _right_button(button: InputEventMouseButton) -> void:
	if not is_shell():
		return
	if button.pressed:
		_right = {"ms": Time.get_ticks_msec(), "far": 0.0}
		return
	var was := _right
	_right = {}
	if was.is_empty() or away or float(was["far"]) >= CLICK_FAR or Time.get_ticks_msec() - int(was["ms"]) >= CLICK_MS:
		return
	var uv := pick(button.global_position)
	if uv.x >= 0.0:
		os.right_click(uv * Vector2(os.SCREEN))


## Does HOOD 2000 run here?
func is_shell() -> bool:
	return os != null and os.has_method(&"shortcut")


## Where this window position is on the monitor's screen, 0 to 1 each way; (-1, -1) beside it.
func pick(at: Vector2) -> Vector2:
	var miss := Vector2(-1, -1)
	var player := _player()
	if player == null or player.camera == null or not is_instance_valid(quad):
		return miss
	var cam: Camera3D = player.camera
	var vp := cam.get_viewport()
	var host := vp.get_parent() as SubViewportContainer
	var inside := at
	if host != null:
		if host.size.x < 1.0 or host.size.y < 1.0:
			return miss
		inside = host.get_global_transform_with_canvas().affine_inverse() * at
		inside *= vp.get_visible_rect().size / host.size
	return hit(quad.global_transform, (quad.mesh as QuadMesh).size, cam.project_ray_origin(inside),
		cam.project_ray_normal(inside))


## A ray against a quad that faces its own +Z. Pure, for the tester.
static func hit(at: Transform3D, size: Vector2, from: Vector3, dir: Vector3) -> Vector2:
	var inv := at.affine_inverse()
	var start := inv * from
	var way := inv.basis * dir
	if start.z <= 0.0 or way.z >= -0.000001:
		return Vector2(-1, -1)   # behind it, or past it
	var p := start + way * (start.z / -way.z)
	var uv := Vector2(p.x / size.x + 0.5, 0.5 - p.y / size.y)
	return uv if uv.x >= 0.0 and uv.x <= 1.0 and uv.y >= 0.0 and uv.y <= 1.0 else Vector2(-1, -1)


func _push_mouse(source: InputEventMouse, at: Vector2) -> void:
	var copy := source.duplicate() as InputEventMouse
	copy.position = at
	copy.global_position = at
	os.view.push_input(copy, true)


## The pointer left the screen: nothing on it stays lit or held down.
func _leave_screen() -> void:
	if not _on_screen or os.view == null:
		return
	_on_screen = false
	os.point(OFF_SCREEN, false)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	_push_mouse(up, OFF_SCREEN)
	_push_mouse(InputEventMouseMotion.new(), OFF_SCREEN)


# ------------------------------------------------------------------ the keys

func _input(event: InputEvent) -> void:
	if not is_open or os == null or not os.live or UIManager.is_chat_composing():
		return
	var key := event as InputEventKey
	if key == null:
		return
	if event.is_action_pressed(&"ui_pause") or (key.pressed and not key.echo and key.keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		step_back()
		return
	if is_shell():
		_shell_key(key)
		return
	if is_function_key(key):
		return   # F1, Alt+F4 and the rest keep doing what they do
	if not away and key.pressed and os.wake():   # the key that ends the screensaver does nothing else
		get_viewport().set_input_as_handled()
		return
	var typing: bool = os.typing()
	if not typing:
		for action: StringName in WALK:
			if event.is_action_pressed(action):
				get_viewport().set_input_as_handled()
				get_up()
				return
	if away:
		return
	if key.ctrl_pressed and key.pressed and not key.echo and (key.keycode == KEY_SPACE or key.keycode == KEY_F):
		get_viewport().set_input_as_handled()
		if key.keycode == KEY_SPACE:
			os.toggle_launcher()
		else:
			os.show_launcher(true)
		return
	if key.ctrl_pressed and key.pressed and not key.echo and key.keycode == KEY_TAB:
		get_viewport().set_input_as_handled()
		os.next_window()
		return
	if typing or is_screen_key(key):
		get_viewport().set_input_as_handled()
		if key.pressed and not key.echo and (key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER) and os.booting() and not os.at_log_on():
			os.skip_boot()
			return
		os.view.push_input(key.duplicate() as InputEventKey, true)


## HOOD 2000 has every key while the player looks at it (style sheet 14.3): only PASS, the keys of the PC itself and the
## walking keys do what they do elsewhere.
func _shell_key(key: InputEventKey) -> void:
	var typing: bool = os.typing()
	var plain := not key.ctrl_pressed and not key.alt_pressed and not key.meta_pressed
	if is_pc_key(key):
		return
	if plain and not is_screen_key(key) and not (typing and key.unicode != 0):
		for action: StringName in PASS:
			if InputMap.has_action(action) and key.is_action(action) and not (typing and action == &"chat"):
				return
	if plain and not typing and not (os.menu.is_open() and not away):
		for action: StringName in WALK:
			if key.is_action_pressed(action):
				get_viewport().set_input_as_handled()
				get_up()
				return
	if away:
		return
	get_viewport().set_input_as_handled()
	if not os.shortcut(key):
		os.view.push_input(key.duplicate() as InputEventKey, true)


## Keys the PC or the game's platform takes, which we leave alone.
static func is_pc_key(key: InputEventKey) -> bool:
	return key.keycode == KEY_META or key.meta_pressed or key.keycode == KEY_F12 or (key.alt_pressed and key.keycode in [KEY_F4, KEY_TAB])


static func is_function_key(key: InputEventKey) -> bool:
	return key.alt_pressed or (key.keycode >= KEY_F1 and key.keycode <= KEY_F24)


## Keys that walk and press buttons on the screen. All others go to the game while no text field is in use.
static func is_screen_key(key: InputEventKey) -> bool:
	return key.keycode in [KEY_TAB, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT,
		KEY_PAGEUP, KEY_PAGEDOWN]


## Esc: a look away comes back first, then an open box or menu, the window in front, and at last the chair.
func step_back() -> void:
	if away:
		turn(-_look)
	elif not os.back():
		get_up()


# ------------------------------------------------------------------ the controller (PadNav)

func pad_nav_roots() -> Array:
	return [] if away or os == null else os.pad_roots()


func pad_view_rect(_view: Viewport) -> Rect2:
	return get_viewport().get_final_transform() * overlay.screen_rect()


## HOOD 2000: Y, X, View, a window on the move, and the right stick's press, which brings the look back.
func pad_input(event: InputEvent) -> bool:
	if not is_open or not is_shell():
		return false
	var button := event as InputEventJoypadButton
	if button != null and button.pressed and button.button_index == JOY_BUTTON_RIGHT_STICK:
		turn(-_look)
		return true
	return not away and os.pad(event)


## HOOD 2000: the shoulder buttons go through the tabs of the window in front, and from window to window without any.
func pad_tab(dir: int) -> bool:
	if not is_open or away or not is_shell() or os.front() == null or os.box_up() != null:
		return false
	for row: Node in os.front().find_children("*", "Container", true, false):
		if row.has_meta(PadNav.TABS_META) and (row as Control).is_visible_in_tree():
			return false
	os.next_window(dir)
	return true


func pad_back() -> bool:
	if not is_open:
		return false
	step_back()
	return true
