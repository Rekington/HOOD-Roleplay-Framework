extends RefCounted
## HOOD 2000: the keys, the mouse and the controller on the desktop: who gets a press, the right button's menus, moving a
## window by the keys, the double click, and the computer's own clipboard. os_shell.gd owns it as `hands`. MIT License,
## Copyright (c) 2026 Rekington. Style sheet 14. A key is looked up: an open menu, the text field, the program in front
## (its menus and on_key), the window, the desktop.

const TWICE_FAR := 6.0
const CARRY := 8.0             # pixels a press, moving or sizing a window by the keys
const TEXT_MOST := 8000        # letters the clipboard holds
const CONTEXT_META := &"hood_rp_context"

var os
var keys_used := false         # a key was pressed since the last click: the dotted focus shows
var clip := {}                 # the computer's own clipboard: {text, private, from}
var _press := {}               # the last press, for the double click
var _carry := {}               # a window that the keys move or size


func setup(shell) -> void:
	os = shell


func forget() -> void:
	_carry = {}
	_press = {}


# ------------------------------------------------------------------ the keys

## Every key comes here first, pressed and let go (computer_window.gd). True when it was for the shell, a window or a
## menu; otherwise it goes to the control that has the keys.
func key(event: InputEventKey) -> bool:
	if event.pressed and os.wake():
		return true
	if os.booting():
		return os.boot.key(event)
	if os.switcher.visible:
		return os.switcher.key(event)
	if event.pressed:
		keys_used = true
		os.hide_tip()
	if not _carry.is_empty():
		_carry_key(event)
		return true
	if os.menu.is_open():
		return os.menu.key(event)
	if not event.pressed:
		return false
	var code := event.keycode
	if code == KEY_PRINT and not event.echo:
		os.snap()
		return true
	if code == KEY_ESCAPE and event.ctrl_pressed and event.shift_pressed and os.can_open("taskman"):
		os.open_program("taskman")
		return true
	var plain := not event.ctrl_pressed and not event.alt_pressed
	var box: Control = os.box_up()
	var w = os.model.front()
	if not os.system_box() and event.ctrl_pressed and not event.alt_pressed:
		if code == KEY_TAB:
			os.switcher.step(-1 if event.shift_pressed else 1)
			return true
		if code == KEY_SPACE and not event.echo:
			os.toggle_launcher()
			return true
		if code == KEY_D and event.shift_pressed and not event.echo:
			os.show_desktop()
			return true
	if os.typing() and _field_has(event):
		return false
	if box == null and w != null and not event.echo and _program_key(event):
		return true
	if code == KEY_TAB and plain:
		_tab(-1 if event.shift_pressed else 1)
		return true
	if code in [KEY_ENTER, KEY_KP_ENTER] and plain and not event.echo and _enter():
		return true
	if code == KEY_MENU or (code == KEY_F10 and event.shift_pressed):
		context_here()
		return true
	if box == null and w != null:
		if event.ctrl_pressed and code == KEY_W and not event.echo:
			os.close_program()
			return true
		if code == KEY_F10 and not (w.node.get(&"menus") as Array).is_empty():
			os.open_menu_bar(w.id, 0)
			return true
		if event.alt_pressed and _alt(code):
			return true
		if code == KEY_F1:
			os.open_program("help", {"book": w.program})
			return true
	if box == null and os.desktop.has_keys() and os.desktop.key(event):
		return true
	if plain and code in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		var tree: Node = os.has_keys()
		while tree != null and not (tree is ScrollContainer and tree.has_method(&"key")):
			tree = tree.get_parent()
		if tree == null or not bool(tree.call(&"key", event)):   # os_tree.gd: Left and Right open and shut a row
			_arrow(code)
		return true
	return false


## Keys a text field keeps for itself.
func _field_has(event: InputEventKey) -> bool:
	var field: Control = os.has_keys()
	if event.ctrl_pressed and not event.alt_pressed:
		return event.keycode in [KEY_C, KEY_X, KEY_V, KEY_A, KEY_Z, KEY_LEFT, KEY_RIGHT, KEY_HOME, KEY_END, KEY_BACKSPACE, KEY_DELETE]
	if event.alt_pressed and not event.ctrl_pressed:
		return false
	if event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		return field is TextEdit or not (field as LineEdit).text_submitted.get_connections().is_empty()
	if event.keycode in [KEY_UP, KEY_DOWN] and field is LineEdit:
		return false
	return event.keycode != KEY_TAB and event.keycode != KEY_MENU and not (event.keycode >= KEY_F1 and event.keycode <= KEY_F24)


## Enter with nothing under it that takes it: the box's first button.
func _enter() -> bool:
	var box: Control = os.box_up()
	if box == null or (os.has_keys() is Button and box.is_ancestor_of(os.has_keys())):
		return false
	var b: Button = box.call(&"default_button")
	if b != null and not b.disabled:
		b.pressed.emit()
	return true


## The next control of the box, the window or the desktop, round and round.
func _tab(step: int) -> void:
	var stops: Array = []
	var around: Control = os.scope()
	if around == os.root:
		if os.desktop.stop() != null:
			stops.append(os.desktop.stop())
		stops.append_array(_stops(os.bar))
	else:
		stops = _stops(around)
	if not stops.is_empty():
		var at := stops.find(os.has_keys())
		os.focus(stops[posmod(at + step, stops.size()) if at >= 0 else 0])


func _stops(from: Node) -> Array:
	return from.find_children("*", "Control", true, false).filter(func(n: Node) -> bool:
		var c := n as Control
		return c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not (c is BaseButton and (c as BaseButton).disabled))


## An arrow moves to the control that way, but never out of what is in front.
func _arrow(code: Key) -> void:
	var now: Control = os.has_keys()
	if now == null:
		_tab(1)
		return
	var side: Side = {KEY_LEFT: SIDE_LEFT, KEY_RIGHT: SIDE_RIGHT, KEY_UP: SIDE_TOP, KEY_DOWN: SIDE_BOTTOM}[code]
	var to := now.find_valid_focus_neighbor(side)
	if to != null and os.may_have(to):
		os.focus(to)


## Alt and the first letter of a menu's word.
func _alt(code: Key) -> bool:
	var w = os.model.front()
	var menus: Array = w.node.get(&"menus")
	for i: int in menus.size():
		if String(menus[i]["title"]).to_upper().begins_with(OS.get_keycode_string(code)):
			os.open_menu_bar(w.id, i)
			return true
	return false


## A key that the menus of the program in front list, or that it takes itself.
func _program_key(event: InputEventKey) -> bool:
	var w = os.model.front()
	var name_of := key_name(event)
	if name_of != "":
		for part: Dictionary in w.node.get(&"menus"):
			var items: Variant = part["items"]
			if items is Callable:
				items = (items as Callable).call()
			for item: Dictionary in items:
				if String(item.get("keys", "")) == name_of and item.get("do") is Callable and (item["do"] as Callable).is_valid():
					if bool(item.get("enabled", true)):
						(item["do"] as Callable).call()
					return true
	return w.page.has_method(&"on_key") and bool(w.page.call(&"on_key", event))


## A key as the menus write it: "Ctrl+S", "F5", "Alt+Left"; "" for a plain letter. Pure.
static func key_name(event: InputEventKey) -> String:
	var name_of := "Del" if event.keycode == KEY_DELETE else OS.get_keycode_string(event.keycode)
	var out := ("Ctrl+" if event.ctrl_pressed else "") + ("Alt+" if event.alt_pressed else "") + ("Shift+" if event.shift_pressed else "")
	if out == "" and name_of.length() == 1:
		return ""
	return out + name_of


# ------------------------------------------------------------------ a window moved or sized by the keys

## The system menu's Move and Size: the arrows do it, Enter keeps it, Esc does not.
func take(id: String, sizes: bool) -> void:
	var w = os.model.win(id)
	_carry = {"id": id, "size": sizes, "was": w.rect, "rect": w.rect}
	if sizes:
		w.node.call(&"outline", _carry["rect"])


func carrying() -> bool:
	return not _carry.is_empty()


func _carry_key(event: InputEventKey) -> void:
	if event.pressed:
		match event.keycode:
			KEY_LEFT:
				carry(Vector2.LEFT)
			KEY_RIGHT:
				carry(Vector2.RIGHT)
			KEY_UP:
				carry(Vector2.UP)
			KEY_DOWN:
				carry(Vector2.DOWN)
			KEY_ENTER, KEY_KP_ENTER:
				carry_end(true)


func carry(way: Vector2) -> void:
	var w = os.model.win(String(_carry["id"]))
	if w == null:
		_carry = {}
	elif bool(_carry["size"]):
		_carry["rect"] = os.Windows.resized(_carry["rect"], Vector2i(1, 1), way * CARRY, w.small, os.work_area())
		w.node.call(&"outline", _carry["rect"])
	else:
		_carry["rect"] = os.Windows.fit(Rect2((_carry["rect"] as Rect2).position + way * CARRY, w.rect.size), w.small, os.work_area())
		os.model.set_rect(w.id, _carry["rect"])


func carry_end(keep: bool) -> void:
	var was := _carry
	_carry = {}
	var w = os.model.win(String(was["id"]))
	if w != null:
		w.node.call(&"outline", Rect2())
		os.model.set_rect(w.id, was["rect"] if keep else was["was"])


# ------------------------------------------------------------------ the controller

## The controller's own buttons: Y the menu of the focused thing, View STARTUP, X picks, and a window on the move. True
## when it was for us; everything else is PadNav's.
func pad(event: InputEvent) -> bool:
	var button := event as InputEventJoypadButton
	if button == null or not button.pressed or os.booting():
		return false
	keys_used = true
	if not _carry.is_empty():
		match button.button_index:
			JOY_BUTTON_DPAD_LEFT:
				carry(Vector2.LEFT)
			JOY_BUTTON_DPAD_RIGHT:
				carry(Vector2.RIGHT)
			JOY_BUTTON_DPAD_UP:
				carry(Vector2.UP)
			JOY_BUTTON_DPAD_DOWN:
				carry(Vector2.DOWN)
			JOY_BUTTON_A:
				carry_end(true)
			JOY_BUTTON_B:
				carry_end(false)
		return true
	match button.button_index:
		JOY_BUTTON_BACK:
			os.toggle_launcher()
		JOY_BUTTON_Y:
			context_here()
		JOY_BUTTON_X:
			return os.desktop.toggle_at(pointed())
		_:
			return false
	return true


# ------------------------------------------------------------------ the mouse

## Every click on the screen comes by here before the controls get it.
func heard(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var motion := event as InputEventMouseMotion
	if (motion == null or motion.relative != Vector2.ZERO) and os.wake():
		os.view.set_input_as_handled()   # what ends the screensaver does nothing else
		return
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or os.booting():
		return
	os.hide_tip()
	var wheel := button.button_index >= MOUSE_BUTTON_WHEEL_UP and button.button_index <= MOUSE_BUTTON_WHEEL_RIGHT
	if not wheel:
		keys_used = false
	var at := button.position
	if not _carry.is_empty():
		carry_end(true)
		os.view.set_input_as_handled()
		return
	if os.menu.is_open():
		if os.menu.has_point(at):
			return
		var which: String = os.menu.named()
		if which == "MenuBarMenu" and os.on_menu_word(at):
			return
		if which == "Startup" and os.bar.start.get_global_rect().has_point(at):
			return   # the button shuts it itself
		var list := bool(os.menu.how.get("list", false))
		os.menu.shut()
		if list:   # a press beside an open list only shuts it
			os.view.set_input_as_handled()
			return
	if not wheel and not os.system_box():
		os.raise_at(at)


## A short click of the right button (the seat tells it from a look).
func right_click(at: Vector2) -> void:
	if os.booting() or os.resting():
		return
	os.hide_tip()
	keys_used = false
	if os.menu.is_open():
		if os.menu.has_point(at):
			return
		os.menu.shut()
	if not _carry.is_empty():
		carry_end(false)
		return
	if not os.system_box():
		os.raise_at(at)
	_context_of(control_at(os.root, at), at)


## What the pointer is on. The controller moves the pointer too (PadNav hovers what it is on), so this is its place.
func pointed() -> Control:
	return os.view.gui_get_hovered_control()


## The menu of what has the keys: the menu key and the pad's Y.
func context_here() -> void:
	var on: Control = pointed() if Pad.nav_active() else os.has_keys()
	if on == null and os.model.front() == null:
		on = os.desktop
	if on != null:
		var box := on.get_global_rect()
		var here: bool = on == os.desktop or os.desktop.is_ancestor_of(on)
		_context_of(on, os.desktop.menu_at() if here and not Pad.nav_active() else Vector2(box.position.x, box.end.y))


func _context_of(on: Control, at: Vector2) -> void:
	var node: Node = on
	while node != null and node != os.root:
		if node is Control and node.has_meta(CONTEXT_META):
			var items: Array = (node.get_meta(CONTEXT_META) as Callable).call(at)
			if not items.is_empty():
				os.open_menu(items, {"at": at, "name": "Context"})
			return
		if node is LineEdit or node is TextEdit:
			os.open_menu(_field_menu(node as Control), {"at": at, "name": "Context", "back": node})
			return
		node = node.get_parent()


func _field_menu(f: Control) -> Array:
	var press := func(code: Key) -> Callable:
		return func() -> void:
			var made := InputEventKey.new()
			made.keycode = code
			made.ctrl_pressed = true
			made.pressed = true
			os.fields.edit_key(f, os, made)
	var some := bool(f.call(&"has_selection"))
	var may := bool(f.get(&"editable"))
	var line := {"sep": true}
	return [os.word("undo", press.call(KEY_Z), {"enabled": may}), line, os.word("cut", press.call(KEY_X), {"enabled": some and may}),
		os.word("copy", press.call(KEY_C), {"enabled": some}),
		os.word("paste", press.call(KEY_V), {"enabled": may and clip_text(f) != ""}), line, os.word("select_all", press.call(KEY_A))]


## The topmost control at a place that takes clicks.
static func control_at(node: Node, at: Vector2) -> Control:
	var c := node as Control
	if c != null and (not c.visible or (c.clip_contents and not c.get_global_rect().has_point(at))):
		return null
	for i: int in range(node.get_child_count() - 1, -1, -1):
		var found := control_at(node.get_child(i), at)
		if found != null:
			return found
	if c != null and c.mouse_filter != Control.MOUSE_FILTER_IGNORE and c.get_global_rect().has_point(at):
		return c
	return null


## Two presses on the same thing, soon after each other: our own double click. `thing`: any name for it.
func twice(thing: String, at: Vector2) -> bool:
	var now := Time.get_ticks_msec()
	var yes: bool = String(_press.get("thing", "")) == thing and now - int(_press["ms"]) <= int(os.store.settings["double"]) \
		and at.distance_to(_press["at"]) <= TWICE_FAR
	_press = {} if yes else {"thing": thing, "ms": now, "at": at}
	return yes


# ------------------------------------------------------------------ the clipboard

func clip_put(text: String, from: Control) -> void:
	var w = os.window_of(from)
	clip = {"text": text.left(TEXT_MOST), "private": w != null and w.private, "from": w.id if w != null else ""}


## What can be pasted here, "" for nothing: private text only goes back where it came from.
func clip_text(into: Control) -> String:
	if bool(clip.get("private", false)):
		var w = os.window_of(into)
		if w == null or w.id != String(clip["from"]):
			return ""
	return String(clip.get("text", ""))
