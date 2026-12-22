extends Control
## HOOD 2000: the box of Ctrl+Tab: every window, the last used first. Each Tab goes on, letting go of Ctrl picks, Esc does
## not. MIT License, Copyright (c) 2026 Rekington. Style sheet 13.6.

const ACROSS := 7

var _os
var _ids: Array = []
var _at := 0


func setup(os) -> void:
	_os = os
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_meta(PadNav.SKIP_META, true)


func step(by: int) -> void:
	if not visible:
		_ids = _os.model.used.duplicate()
		if _ids.is_empty() or _os.system_box():
			return
		_at = 0
		_os.menu.shut()
		_os.hide_tip()
		visible = true
		var cell: float = _os.m("switch")
		var wide := mini(_ids.size(), ACROSS) * cell + 16.0
		size = Vector2(maxf(wide, 240.0), ceilf(_ids.size() / float(ACROSS)) * cell + 48.0)
		position = ((_os.work_area().size - size) * 0.5).floor()
	_at = posmod(_at + by, _ids.size())
	queue_redraw()


func cancel() -> void:
	visible = false


func key(event: InputEventKey) -> bool:
	if not event.pressed and event.keycode == KEY_CTRL:
		visible = false
		_os.show_window(String(_ids[_at]))
	elif event.pressed and event.keycode == KEY_TAB:
		step(-1 if event.shift_pressed else 1)
	elif event.pressed and event.keycode == KEY_ESCAPE:
		cancel()
	return true


func _draw() -> void:
	draw_style_box(_os.frame(), Rect2(Vector2.ZERO, size))
	var cell: float = _os.m("switch")
	var left := floorf((size.x - mini(_ids.size(), ACROSS) * cell) * 0.5)
	for i: int in _ids.size():
		var w = _os.model.win(_ids[i])
		if w == null:
			continue
		var at := Vector2(left + (i % ACROSS) * cell, 8.0 + floorf(i / float(ACROSS)) * cell)
		if i == _at:
			draw_rect(Rect2(at + Vector2(2, 2), Vector2(cell - 4.0, cell - 4.0)), _os.look["select"], false, 2.0)
		draw_texture(_os.icon(String(w.icon), 32), (at + Vector2(cell - 32.0, cell - 32.0) * 0.5).floor())
	var top = _os.model.win(_ids[_at]) if _at < _ids.size() else null
	if top != null:
		var box := Rect2(8, size.y - 36.0, size.x - 16.0, 28)
		draw_style_box(_os.thin(_os.PANEL, true), box)
		draw_string(_os.font("main"), box.position + Vector2(6, 19), String(top.title), HORIZONTAL_ALIGNMENT_CENTER,
			box.size.x - 12.0, _os.fs(16), _os.TEXT)
