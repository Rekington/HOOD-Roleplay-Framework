extends Control
## HOOD 2000: the balloons over the tray. say() puts one in the queue; it shows when somebody sits here and nothing is in
## front of everything. MIT License, Copyright (c) 2026 Rekington. Style sheet 6.12 and 19.2.
## Two show at once, the newest nearest the tray. The same kind again writes over the one that is there. The important ones
## go first, and one of the two most important kinds takes the place of a lesser one. Under the pointer it stays.

const STAYS := 8.0
const FADES := 0.3
const QUEUE := 5
const AT_ONCE := 2
const GAP := 6.0
const AT_FIRST := 3            # how many of those that waited show when somebody sits down
const PUSHES := 2              # a `first` up to this does not wait for room

var _os
var _queue: Array = []
var _shown: Array = []         # Shape, the newest first
var _ready_now := false


## The shape: rounded by steps, a dark line, and a tail down to its icon.
class Shape extends Panel:
	var face := Color.WHITE
	var ink := Color.BLACK
	var tail_x := 20.0
	var tail := true
	var row := {}
	var left := 0.0

	func _draw() -> void:
		var low := size.y - 12.0
		var steps := [4, 2, 1, 1, 0, 0]
		for inner: int in 2:
			var tone := ink if inner == 0 else face
			for y: int in range(inner, int(low) - inner):
				var edge := mini(y, int(low) - 1 - y)
				var off: int = steps[edge] if edge < steps.size() else 0
				draw_rect(Rect2(off + inner, y, size.x - (off + inner) * 2.0, 1), tone)
			for i: int in 12 - inner * 2 if tail else 0:
				draw_rect(Rect2(tail_x + inner, low - 1.0 + i, maxf(12.0 - i - inner * 2.0, 0.0), 1), tone)


func setup(os) -> void:
	_os = os
	size = Vector2(os.SCREEN)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Somebody sits here now. Of what waited the most important few show.
func begin() -> void:
	_ready_now = true
	_sort()
	_queue = _queue.slice(0, AT_FIRST)


## {title, text, icon: a tray icon's id, opens: the program a press opens, kind, first: 1 (most) to 6}.
func say(row: Dictionary) -> void:
	for b: Shape in _shown:
		if row.has("kind") and b.row.get("kind") == row["kind"]:
			shut(b)
			_show(row)
			return
	_queue = _queue.filter(func(one: Dictionary) -> bool: return not row.has("kind") or one.get("kind") != row["kind"])
	_queue.append(row)
	_sort()
	_queue = _queue.slice(0, QUEUE)


func _sort() -> void:
	var at := {}
	for i: int in _queue.size():
		at[_queue[i]] = _first(_queue[i]) * 100 + i
	_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return at[a] < at[b])


static func _first(row: Dictionary) -> int:
	return int(row.get("first", 6))


## The one nearest the tray.
func showing() -> Control:
	return _shown[0] if not _shown.is_empty() else null


func shut(b: Control) -> void:
	_shown.erase(b)
	b.name = "Shut"
	b.visible = false
	b.queue_free()
	_lay()


func tick(delta: float) -> void:
	for b: Shape in _shown.duplicate():
		var on: Control = _os.hands.pointed()
		if on != null and (on == b or b.is_ancestor_of(on)):
			b.left = maxf(b.left, STAYS * 0.5)
		b.left -= delta
		b.modulate.a = clampf(b.left / FADES, 0.0, 1.0) if _os.lively() else 1.0
		if b.left <= 0.0:
			shut(b)
	if not _ready_now or _queue.is_empty() or _os.booting() or _os.system_box() or _os.resting():
		return
	if _shown.size() < AT_ONCE:
		_show(_queue.pop_front())
	elif _first(_queue[0]) <= PUSHES:
		var least: Shape = _shown[0]
		for b: Shape in _shown:
			if _first(b.row) > _first(least.row):
				least = b
		if _first(least.row) > PUSHES:
			var row: Dictionary = _queue.pop_front()
			_queue.push_front(least.row)
			shut(least)
			_show(row)


## The newest over its icon with its tail, the other one over that.
func _lay() -> void:
	var low := INF
	for b: Shape in _shown:
		var to: Vector2 = _os.bar.tray.spot(String(b.row.get("icon", "")))
		if low == INF:
			low = to.y - 2.0
		b.position = Vector2(minf(to.x - 20.0, size.x - b.size.x - 4.0), low - b.size.y).floor()
		b.tail = b == _shown[0]
		b.tail_x = clampf(to.x - b.position.x - 6.0, 8.0, b.size.x - 24.0)
		b.queue_redraw()
		low = b.position.y + 12.0 - GAP


func _show(row: Dictionary) -> void:
	var wide: float = _os.m("balloon_w")
	var b := Shape.new()
	b.name = "Balloon"
	b.face = _os.TIP
	b.ink = _os.TEXT
	b.add_theme_stylebox_override(&"panel", StyleBoxEmpty.new())
	b.add_child(_os.picture(String(row.get("icon", "info")), 16, Vector2(8, 8)))
	var head: Label = _os.bold(String(row.get("title", "")), 16, _os.TEXT)
	head.position = Vector2(28, 6)
	b.add_child(head)
	var words: Label = _os.label(String(row.get("text", "")), 15, _os.TEXT)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.max_lines_visible = 5
	words.position = Vector2(8, 34 if _os.large else 30)
	var type: Font = _os.font("main")
	var high := ceilf(type.get_multiline_string_size(words.text, HORIZONTAL_ALIGNMENT_LEFT, wide - 16.0, _os.fs(15), 5).y) + 4.0
	words.size = Vector2(wide - 16.0, high)
	b.add_child(words)
	var x: Button = _os.mark_button("close", shut.bind(b), Vector2(14, 14))
	x.name = "CloseBalloon"
	x.focus_mode = Control.FOCUS_NONE
	_os.flat_button(x, 0)
	x.position = Vector2(wide - 22.0, 8)
	b.size = Vector2(wide, words.position.y + high + 8.0 + 12.0)
	b.gui_input.connect(func(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			shut(b)
			if String(row.get("opens", "")) != "":
				_os.open_program(String(row["opens"])))
	add_child(b)
	b.add_child(x)
	b.row = row
	b.left = STAYS
	_shown.push_front(b)
	_lay()
