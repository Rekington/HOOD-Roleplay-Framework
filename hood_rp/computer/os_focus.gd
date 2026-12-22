extends Control
## HOOD 2000: the dotted line round what has the keys, after a key was pressed, and the outline a controller gets. One
## thing draws it for every control, over all of them. MIT License, Copyright (c) 2026 Rekington. Style sheet 5.8.
##
## A control says with the meta os.FOCUS_META how the dots go: "text" round its words (check boxes), "row" round all of it,
## "none" for one that shows it by itself. Without it: inside the edge of a button.

var _os
var _box := Rect2()
var _pad := false


func setup(os) -> void:
	_os = os
	size = Vector2(os.SCREEN)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func tick() -> void:
	var pad := Pad.nav_active()
	var on: Control = _os.hands.pointed() if pad else _os.has_keys()
	if pad and not (on is BaseButton or on is LineEdit or on is TextEdit):
		on = null
	var box := Rect2()
	if on != null and on.is_visible_in_tree() and not _os.booting() and (_os.hands.keys_used or pad):
		box = on.get_global_rect()
		if not pad:
			box = dots(on, box)
		var shown := _seen(on, box)
		if box.size.x < 3.0 or box.size.y < 3.0 or not shown.encloses(box.grow(-1.0)):
			box = Rect2()
	if box != _box or pad != _pad:
		_box = box
		_pad = pad
		queue_redraw()


func dots(on: Control, box: Rect2) -> Rect2:
	match String(on.get_meta(_os.FOCUS_META, "row" if on is LineEdit or on is TextEdit else "")):
		"none":
			return Rect2()
		"row":
			return Rect2() if on is LineEdit or on is TextEdit else box   # a field has its caret
		"text":
			var b := on as Button
			var type := b.get_theme_font(&"font")
			var wide := type.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size(&"font_size")).x
			return Rect2(box.position + Vector2(20, 2), Vector2(minf(wide + 4.0, box.size.x - 20.0), box.size.y - 4.0)).abs()
	return box.grow(-4.0)


## What of the screen this control may show in: lists cut off their rows.
func _seen(on: Control, box: Rect2) -> Rect2:
	var out := Rect2(Vector2.ZERO, size)
	var node := on.get_parent()
	while node is Control:
		if (node as Control).clip_contents:
			out = out.intersection((node as Control).get_global_rect())
		node = node.get_parent()
	return out if out.size != Vector2.ZERO else box


func _draw() -> void:
	if _box.size.x < 2.0 or _box.size.y < 2.0:
		return
	var box := Rect2(_box.position.floor(), _box.size.floor())
	if _pad:
		draw_rect(box.grow(1.0), _os.look["focus"], false, 2.0)
		return
	for x: int in range(0, int(box.size.x), 2):
		draw_rect(Rect2(box.position + Vector2(x, 0), Vector2.ONE), _os.TEXT)
		draw_rect(Rect2(box.position + Vector2(x, box.size.y - 1.0), Vector2.ONE), _os.TEXT)
	for y: int in range(0, int(box.size.y), 2):
		draw_rect(Rect2(box.position + Vector2(0, y), Vector2.ONE), _os.TEXT)
		draw_rect(Rect2(box.position + Vector2(box.size.x - 1.0, y), Vector2.ONE), _os.TEXT)
