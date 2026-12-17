extends Node
## Typing on the phone (fix 2026-12-08). Any phone screen with a text box uses this instead of a LineEdit's own key
## handling. `Engine.get_meta(&"hood_rp_phone_keys")` is this node:
##   begin(who, on_key: Callable, page: Control = null)
##                                    start typing for `who`; on_key(event: InputEventKey) gets every key press
##                                    (repeats too) until end(). With `page`, typing stops by itself once that
##                                    page is off screen (another app, Back, closed).
##   end(who = null)                  stop (null: whoever is typing)
##   typing_for(who) -> bool
##   signal stopped(who)              typing ended for `who` (end(), the phone closed, the page left, RP off)
##   edit(text, event, max_len) -> String
##                                    the usual edit for one key: Backspace (Ctrl: clear), Ctrl+V paste, a printable
##                                    character up to max_len (0: no limit). Enter and Esc are left to the view.
##
## A phone screen opts in to typing with two things: a tap on its text box that calls begin(self, on_key, page),
## and an on_key that handles Enter / Esc and uses edit() for the rest. Typing is on the real keyboard only.
##
## Why the phone's LineEdit didn't take typing in game (Godot 4.7.2, HOOD 0.14.35):
## 1. The phone screen is a SubViewport drawn on the 3D phone. phone_window.gd `_on_hit_gui_input` pushes it only
##    mouse events (`_push_screen_mouse`); keys never reach it by themselves.
## 2. The old texts.gd forwarded keys from its own `_input`, but SceneTree calls `_input` in reverse tree order, so
##    nodes added under the root after our mod (game windows, HUD) get keys first.
## 3. LineEdit has had an "editing" state since Godot 4.4: Enter (text_submitted) ends editing unless
##    keep_editing_on_text_submit is set, and keys typed while not editing are dropped, so after the first Send
##    nothing typed arrived.
## 4. Every redraw of the texts screen hid and showed the compose row (`compose.visible = false` first), which
##    releases the field's focus (Control hidden -> Viewport._gui_hide_control), so any server push (a text
##    arriving, the unread count) silently ended typing.
## So nothing here depends on focus or on the SubViewport: a small node kept LAST under the root (its `_input` runs
## before every other node's) takes every key while someone is typing, hands presses to on_key, and marks all key
## events handled, so the game's own keys (phone M, chat, Esc pause, map, interact: UIManager `_unhandled_input`)
## never fire while typing. F1-F12 pass through. Typing stops by itself when the phone window closes or RP goes off.
## While typing, the phone window's `allows_movement` (JuicyWindow, read by UIManager.movement_has_focus) is off,
## so W A S D and Space type instead of walking or jumping; it is put back afterwards.

signal stopped(who: Object)

var hood
var net: Node
var _owner: Object = null
var _on_key := Callable()
var _page: Control = null       # begin(..., page): typing stops once it is off screen
var _has_page := false
var _catcher: Node = null
var _phone: Object = null       # the PhoneWindow whose allows_movement we turned off
var _phone_was := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_phone_keys", self)
	_catcher = KeyCatcher.new()
	_catcher.keys = self
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_catcher)
	net.active_changed.connect(func(_on: bool) -> void: end())


func _exit_tree() -> void:
	end()
	if is_instance_valid(_catcher):
		_catcher.queue_free()
	if Engine.has_meta(&"hood_rp_phone_keys") and Engine.get_meta(&"hood_rp_phone_keys") == self:
		Engine.remove_meta(&"hood_rp_phone_keys")


## Start typing for `owner`. on_key(event: InputEventKey) is called for every key press until end().
func begin(who: Object, on_key: Callable, page: Control = null) -> void:
	if _owner != null and _owner != who:
		end()
	_owner = who
	_on_key = on_key
	_page = page
	_has_page = page != null
	_hold_still(true)


func end(who: Object = null) -> void:
	if who != null and who != _owner:
		return
	var was = _owner   # untyped: it may be a freed view
	_owner = null
	_on_key = Callable()
	_page = null
	_has_page = false
	_hold_still(false)
	if was != null and is_instance_valid(was):
		stopped.emit(was)


## One key applied to `text`: Backspace (Ctrl+Backspace clears), Ctrl+V pastes (one line), a printable character
## is added while the text is shorter than max_len (0: no limit). Anything else leaves it as it was.
func edit(text: String, event: InputEventKey, max_len: int) -> String:
	if event.keycode == KEY_BACKSPACE:
		return "" if event.ctrl_pressed else text.left(-1)
	if event.keycode == KEY_V and (event.ctrl_pressed or event.meta_pressed):
		var pasted := DisplayServer.clipboard_get().replace("\n", " ").replace("\r", " ").replace("\t", " ")
		return (text + pasted).left(max_len) if max_len > 0 else text + pasted
	if event.unicode < 32 or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		return text
	if max_len > 0 and text.length() >= max_len:
		return text
	return text + char(event.unicode)


## Every frame (from the catcher): stop typing once the owner is gone, the phone is closed or the page left.
func watch() -> void:
	if _owner == null:
		return
	if not is_instance_valid(_owner) or not _phone_open():
		end()
	elif _has_page and (not is_instance_valid(_page) or not _page.is_visible_in_tree()):
		end()


func typing_for(who: Object) -> bool:
	return _owner != null and _owner == who


func typing() -> bool:
	return _owner != null and is_instance_valid(_owner)


## A key event while typing. Returns true when it was taken (marked handled by the catcher).
func take(event: InputEventKey) -> bool:
	if not typing():
		_owner = null
		return false
	if not _phone_open():
		end()
		return false
	if event.keycode >= KEY_F1 and event.keycode <= KEY_F12:
		return false
	if event.pressed and _on_key.is_valid():
		_on_key.call(event)
	return true


func _phone_open() -> bool:
	var phone: Object = UIManager.find_window(&"phone")
	return phone != null and bool(phone.get(&"is_open"))


## Stop the player walking while typing (phone window allows_movement off), and give it back after.
func _hold_still(on: bool) -> void:
	if on:
		if _phone != null:
			return
		var phone: Object = UIManager.find_window(&"phone")
		if phone == null or not ("allows_movement" in phone):
			return
		_phone = phone
		_phone_was = bool(phone.get(&"allows_movement"))
		phone.set(&"allows_movement", false)
	else:
		if _phone != null and is_instance_valid(_phone):
			_phone.set(&"allows_movement", _phone_was)
		_phone = null


## Sits last under the root so its _input runs before every other node's (SceneTree calls _input in reverse tree
## order), and keeps itself last when the game adds a scene after it.
class KeyCatcher extends Node:
	var keys

	func _ready() -> void:
		name = "HoodRPPhoneKeys"
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(_delta: float) -> void:
		var parent := get_parent()
		if parent != null and get_index() != parent.get_child_count() - 1:
			parent.move_child(self, -1)
		if keys != null and is_instance_valid(keys):
			keys.watch()

	func _input(event: InputEvent) -> void:
		var key := event as InputEventKey
		if key == null or keys == null or not is_instance_valid(keys):
			return
		if keys.take(key):
			get_viewport().set_input_as_handled()
