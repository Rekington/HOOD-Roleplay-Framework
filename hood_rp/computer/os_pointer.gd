extends Control
## HOOD 2000: our own pointer, for when the game hides its own. White with a black edge, drawn here. MIT License, Copyright
## (c) 2026 Rekington. Style sheet 20.5. The sand glasses, the hand's double size and the black pointer come with the Mouse
## and program work of wave 2: a shape is one row in SHAPES and, when a control asks for it, one in FOR.

## shape -> [the point that points, its outline].
const SHAPES := {
	"arrow": [Vector2(0, 0), [0, 0, 0, 17, 4, 13, 7, 19, 10, 18, 7, 12, 12, 12]],
	"hand": [Vector2(5, 0), [4, 0, 7, 0, 7, 6, 15, 8, 15, 14, 13, 18, 5, 18, 0, 11, 2, 9, 4, 11]],
	"move": [Vector2(9, 9), [9, 0, 13, 4, 10, 4, 10, 8, 14, 8, 14, 5, 18, 9, 14, 13, 14, 10, 10, 10, 10, 14, 13, 14, 9, 18, 5, 14, 8, 14,
		8, 10, 4, 10, 4, 13, 0, 9, 4, 5, 4, 8, 8, 8, 8, 4, 5, 4]],
	"size_ns": [Vector2(4, 9), [4, 0, 8, 5, 5, 5, 5, 13, 8, 13, 4, 18, 0, 13, 3, 13, 3, 5, 0, 5]],
	"size_we": [Vector2(9, 4), [0, 4, 5, 0, 5, 3, 13, 3, 13, 0, 18, 4, 13, 8, 13, 5, 5, 5, 5, 8]],
	"size_nwse": [Vector2(7, 7), [0, 0, 6, 0, 4, 2, 12, 10, 14, 8, 14, 14, 8, 14, 10, 12, 2, 4, 0, 6]],
	"size_nesw": [Vector2(7, 7), [14, 0, 14, 6, 12, 4, 4, 12, 6, 14, 0, 14, 0, 8, 2, 10, 10, 2, 8, 0]],
}
const FOR := {Control.CURSOR_IBEAM: "text", Control.CURSOR_POINTING_HAND: "hand", Control.CURSOR_VSIZE: "size_ns",
	Control.CURSOR_HSIZE: "size_we", Control.CURSOR_FDIAGSIZE: "size_nwse", Control.CURSOR_BDIAGSIZE: "size_nesw",
	Control.CURSOR_MOVE: "move"}

var shape := "arrow"


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func show_at(at: Vector2, on: bool, over: Control) -> void:
	position = at.floor()
	visible = on
	var want := String(FOR.get(over.get_cursor_shape() if over != null else Control.CURSOR_ARROW, "arrow"))
	if want != shape:
		shape = want
		queue_redraw()


func _draw() -> void:
	if shape == "text":
		for row: Array in [[Color.BLACK, 1.0], [Color.WHITE, 0.0]]:
			for box: Rect2 in [Rect2(-3, -8, 7, 1), Rect2(-3, 7, 7, 1), Rect2(0, -8, 1, 16)]:
				draw_rect(box.grow(row[1]), row[0])
		return
	var from: Vector2 = SHAPES[shape][0]
	var edge := PackedVector2Array()
	var all: Array = SHAPES[shape][1]
	for i: int in range(0, all.size(), 2):
		edge.append(Vector2(all[i], all[i + 1]) - from)
	draw_colored_polygon(edge, Color.WHITE)
	edge.append(edge[0])
	draw_polyline(edge, Color.BLACK, 1.0)
