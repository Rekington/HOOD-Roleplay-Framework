extends RefCounted
## HOOD 2000: the fields one types in. Copy, cut and paste go through the computer's own clipboard (os.clip): nothing here
## ever reads or writes the real one of the PC, so no password can come in and no private page can go out. MIT License,
## Copyright (c) 2026 Rekington. Style sheet 6.4 and 14.6. Made with os.field() and os.memo().


## Copy, cut, paste, select all and undo for either kind. True when the key was one of them.
static func edit_key(f: Control, os, event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or not key.ctrl_pressed or key.alt_pressed:
		return false
	var may: bool = bool(f.get(&"editable"))
	match key.keycode:
		KEY_C, KEY_X:
			var got := String(f.call(&"get_selected_text"))
			if got != "" and not (f is LineEdit and (f as LineEdit).secret):
				os.clip_put(got, f)
				if key.keycode == KEY_X and may:
					_drop_selection(f)
		KEY_V:
			var text: String = os.clip_text(f)
			if may and text != "":
				_drop_selection(f)
				if f is LineEdit:
					(f as LineEdit).insert_text_at_caret(text.get_slice("\n", 0))
					(f as LineEdit).text_changed.emit((f as LineEdit).text)
				else:
					(f as TextEdit).insert_text_at_caret(text)
		KEY_A:
			f.call(&"select_all")
		KEY_Z:
			if may:
				f.call(&"menu_option", LineEdit.MENU_UNDO if f is LineEdit else TextEdit.MENU_UNDO)
		_:
			return false
	return true


static func _drop_selection(f: Control) -> void:
	if not bool(f.call(&"has_selection")):
		return
	if f is TextEdit:
		(f as TextEdit).delete_selection()
		return
	var line := f as LineEdit
	var from := line.get_selection_from_column()
	line.delete_text(from, line.get_selection_to_column())
	line.deselect()
	line.caret_column = from
	line.text_changed.emit(line.text)


class Line extends LineEdit:
	var os

	func _init() -> void:
		context_menu_enabled = false
		shortcut_keys_enabled = false
		middle_mouse_paste_enabled = false
		drag_and_drop_selection_enabled = false
		select_all_on_focus = false
		keep_editing_on_text_submit = true   # else the second Enter in a box that stays does nothing
		caret_blink = true
		caret_blink_interval = 0.5
		secret_character = "*"
		mouse_default_cursor_shape = Control.CURSOR_IBEAM

	func _ready() -> void:
		if os != null:
			caret_blink_interval = clampi(os.store.settings["blink"], 30, 120) * 0.01

	func _gui_input(event: InputEvent) -> void:
		if os != null and os.fields.edit_key(self, os, event):
			accept_event()


class Memo extends TextEdit:
	var os

	func _init() -> void:
		context_menu_enabled = false
		shortcut_keys_enabled = false
		middle_mouse_paste_enabled = false
		drag_and_drop_selection_enabled = false
		caret_blink = true
		caret_blink_interval = 0.5
		wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		mouse_default_cursor_shape = Control.CURSOR_IBEAM

	func _ready() -> void:
		if os != null:
			caret_blink_interval = clampi(os.store.settings["blink"], 30, 120) * 0.01

	func _gui_input(event: InputEvent) -> void:
		if os != null and os.fields.edit_key(self, os, event):
			accept_event()
