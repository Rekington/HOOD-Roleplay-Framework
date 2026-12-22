extends RefCounted
## HOOD 2000: the open windows as plain data. One Win record each, which one is in front, and the sums of placing them. It
## knows no controls: os_shell.gd changes it, os_window.gd draws it. So a test can ask it anything. MIT License, Copyright
## (c) 2026 Rekington. Style sheet 13.

signal changed(win: Win)        # its place, size, state or title
signal order_changed            # one came, went, or another is in front

const MOST := 12                # open windows in one sitting
const WRAP := 8


## One open window.
class Win extends RefCounted:
	var id := ""                # "bills", and "word#2" for the second window of a program
	var program := ""
	var title := ""
	var icon := ""
	var args := {}
	var rect := Rect2()
	var restore := Rect2()      # where it goes back to when it is big
	var small := Vector2(320, 220)   # never smaller
	var fixed := false
	var minimised := false
	var big := false
	var news := false           # something happened in it while it was behind
	var hung := false           # an ask without an answer for long
	var private := false
	var node: Control           # os_window.gd
	var page: Control           # the program
	var keys: Control           # what had the keys in it last


var wins := {}                  # id -> Win
var opened: Array = []          # ids as they were opened: the taskbar
var stack: Array = []           # ids from the back to the front
var used: Array = []            # ids, the last used first: the switcher
var _count := 0                 # opened this sitting, for the cascade


func win(id: String) -> Win:
	return wins.get(id)


func clear() -> void:
	wins = {}
	opened = []
	stack = []
	used = []
	_count = 0


## A free id for another window of this program.
func free_id(program: String) -> String:
	if not wins.has(program):
		return program
	var i := 2
	while wins.has("%s#%d" % [program, i]):
		i += 1
	return "%s#%d" % [program, i]


## The windows of a program, the last used first.
func of(program: String) -> Array:
	return used.filter(func(id: String) -> bool: return (wins[id] as Win).program == program)


func add(w: Win) -> void:
	wins[w.id] = w
	opened.append(w.id)
	_count += 1
	raise(w.id)


func remove(id: String) -> void:
	wins.erase(id)
	opened.erase(id)
	stack.erase(id)
	used.erase(id)
	order_changed.emit()


## The window in front: the topmost that is not put away.
func front() -> Win:
	for i: int in range(stack.size() - 1, -1, -1):
		var w: Win = wins[stack[i]]
		if not w.minimised:
			return w
	return null


func raise(id: String) -> void:
	if not wins.has(id):
		return
	var w: Win = wins[id]
	w.minimised = false
	w.news = false
	for list: Array in [stack, used]:
		list.erase(id)
	stack.append(id)
	used.push_front(id)
	changed.emit(w)
	order_changed.emit()


func minimise(id: String) -> void:
	if wins.has(id):
		(wins[id] as Win).minimised = true
		changed.emit(wins[id])
		order_changed.emit()


func set_rect(id: String, to: Rect2) -> void:
	if wins.has(id):
		(wins[id] as Win).rect = to
		changed.emit(wins[id])


func set_big(id: String, on: bool, area: Rect2) -> void:
	var w: Win = wins.get(id)
	if w == null or w.big == on or (on and w.fixed):
		return
	if on:
		w.restore = w.rect
		w.rect = area
	else:
		w.rect = fit(w.restore, w.small, area)
	w.big = on
	changed.emit(w)


func next_place(step: float) -> Vector2:
	return cascade(_count, step)


# ------------------------------------------------------------------ the sums, pure

static func cascade(n: int, step: float) -> Vector2:
	return Vector2(24, 24) + Vector2(step, step) * float(n % WRAP)


## A window shrunk to the area where it must be, never under its least size, and wholly inside.
static func fit(want: Rect2, least: Vector2, area: Rect2) -> Rect2:
	var size := want.size.max(least).min(area.size).floor()
	return Rect2(want.position.clamp(area.position, area.end - size).floor(), size)


## Which edges a point of a window holds: x -1 left, 1 right; y -1 top, 1 bottom; (0, 0) none.
static func grip(at: Vector2, size: Vector2) -> Vector2i:
	if not Rect2(Vector2.ZERO, size).has_point(at):
		return Vector2i.ZERO
	var left := at.x < 12.0
	var right := at.x >= size.x - 12.0
	var top := at.y < 12.0
	var low := at.y >= size.y - 12.0
	if (left or right) and (top or low):
		if not (top and not (at.x < 5.0 or at.y < 5.0 or at.x >= size.x - 5.0)):   # the picture and Close lie in the upper corners
			return Vector2i(-1 if left else 1, -1 if top else 1)
		return Vector2i.ZERO
	var out := Vector2i.ZERO
	if at.x < 5.0:
		out.x = -1
	elif at.x >= size.x - 5.0:
		out.x = 1
	if at.y < 5.0:
		out.y = -1
	elif at.y >= size.y - 5.0:
		out.y = 1
	return out


## The rect after one of its edges moved: never under its least size, never past the area.
static func resized(from: Rect2, edges: Vector2i, by: Vector2, least: Vector2, area: Rect2) -> Rect2:
	var a := from.position
	var b := from.end
	if edges.x < 0:
		a.x = clampf(a.x + by.x, area.position.x, b.x - least.x)
	elif edges.x > 0:
		b.x = clampf(b.x + by.x, a.x + least.x, area.end.x)
	if edges.y < 0:
		a.y = clampf(a.y + by.y, area.position.y, b.y - least.y)
	elif edges.y > 0:
		b.y = clampf(b.y + by.y, a.y + least.y, area.end.y)
	return Rect2(a.floor(), (b - a).floor())


## Equal shares of the area for n windows: rows below each other, or columns side by side.
static func shares(n: int, area: Rect2, side_by_side: bool) -> Array:
	var out: Array = []
	for i: int in n:
		var from := float(i) / n
		var to := float(i + 1) / n
		if side_by_side:
			var x := floorf(area.size.x * from)
			out.append(Rect2(area.position + Vector2(x, 0), Vector2(floorf(area.size.x * to) - x, area.size.y)))
		else:
			var y := floorf(area.size.y * from)
			out.append(Rect2(area.position + Vector2(0, y), Vector2(area.size.x, floorf(area.size.y * to) - y)))
	return out
