extends RefCounted
## J56: the small pictures of our computers (views/computer_os.gd icon()): drawn here from coloured boxes on a grid of 16 by
## 16, with a dark edge put round each by itself. Nothing is loaded from anywhere. MIT License, Copyright (c) 2026 Rekington.
##
## ART: name -> "x y wide high ink; ...", later boxes over earlier ones. Keep to 1 to 14, the edge needs the rest.

const GRID := 16
const EDGE := Color("1c1a18")
const INK := {"k": Color("1c1a18"), "w": Color("ffffff"), "h": Color("cfcbc2"), "g": Color("8f8b84"), "y": Color("ecc351"),
	"o": Color("dd8a33"), "r": Color("c2402f"), "e": Color("4fa65c"), "t": Color("2f9f96"), "b": Color("4a7fbd"),
	"n": Color("24457a"), "p": Color("8d6fca"), "c": Color("f3e8cd"), "u": Color("8c5f39"), "s": Color("d9a77c")}
const ART := {
	# programs
	"queue": "4 1 8 4 w;5 2 6 1 g;5 3 4 1 g;1 5 14 6 h;1 5 14 1 w;3 7 10 1 k;11 8 2 1 e;4 10 8 5 w;5 11 6 1 e;5 13 4 1 e",
	"rigs": "1 2 14 12 t;3 4 6 6 k;4 5 4 4 y;11 4 2 2 r;11 8 2 1 w;11 10 2 1 w;3 12 8 1 y",
	"log": "3 1 10 14 w;3 1 10 2 r;5 5 6 1 g;5 7 6 1 g;5 9 4 1 g;5 11 6 1 g",
	"overclock": "3 3 10 1 h;2 4 12 8 w;1 6 14 4 w;3 12 10 2 w;4 5 2 1 e;7 4 2 1 y;11 6 2 2 r;8 7 1 3 k;9 6 1 1 k;7 10 2 2 k",
	"writer": "4 1 6 4 h;5 2 1 2 k;8 2 1 2 k;3 5 8 9 t;4 6 1 7 w;6 9 2 3 y",
	"rigwatch": "1 2 14 10 h;2 3 12 8 k;3 8 2 3 e;6 6 2 5 e;9 4 2 7 y;12 7 1 4 e;6 12 4 1 g;4 13 8 1 h",
	"lease": "2 4 6 7 y;4 6 2 3 k;8 7 7 2 y;11 9 1 2 y;13 9 1 3 y;2 4 6 1 w",
	"storage": "2 2 12 2 o;1 4 14 10 u;1 4 14 2 o;7 4 2 5 c;3 10 4 1 c",
	"production": "6 1 4 14 g;1 6 14 4 g;3 3 10 10 g;5 5 6 6 h;7 7 2 2 k",
	"bills": "3 1 10 13 w;4 3 5 1 g;4 5 7 1 g;4 7 7 1 g;4 10 3 1 r;8 9 4 3 r;3 14 2 1 w;6 14 2 1 w;9 14 2 1 w",
	"stock": "1 8 6 6 u;9 8 6 6 u;5 1 6 6 o;3 8 2 2 c;11 8 2 2 c;7 1 2 2 c",
	"prices": "2 2 7 3 y;2 5 10 4 y;4 9 9 2 y;6 11 6 2 y;8 13 3 1 y;4 4 2 2 k;8 7 1 4 k",
	"takings": "2 1 12 5 e;6 2 4 3 w;1 7 14 7 h;1 7 14 1 w;6 10 4 1 k;2 12 12 1 g",
	"staff": "5 1 6 5 s;5 1 6 2 u;2 8 12 6 b;6 7 4 3 w;7 8 2 4 r",
	"contracts": "2 1 9 13 c;4 3 5 1 g;4 5 5 1 g;4 7 5 1 g;4 9 3 1 g;9 8 5 5 r;10 9 3 3 y;9 13 2 2 r;12 13 2 2 r",
	# the desktop's own
	"this": "2 1 12 9 h;3 2 10 6 b;3 2 4 2 t;12 9 1 1 e;6 10 4 1 g;1 11 14 3 h;3 12 8 1 g",
	"help": "3 1 10 14 n;4 1 9 12 b;6 3 4 1 w;9 4 1 2 w;7 6 2 1 w;7 7 1 1 w;7 9 1 1 w;4 13 9 1 w",
	"leave": "1 1 8 14 u;2 2 6 12 o;6 7 1 2 y;9 7 4 2 e;12 5 1 6 e;13 6 1 4 e;14 7 1 2 e",
	# one emblem for each system
	"pressroom": "6 1 4 2 y;5 3 6 3 y;3 6 10 6 o;4 12 8 2 o;5 7 2 4 y",
	"nodeos": "2 1 3 14 t;9 1 4 3 t;7 4 4 3 t;5 7 4 2 t;7 9 4 3 t;9 12 4 3 t",
	"hearth": "7 1 2 2 r;5 3 6 2 r;3 5 10 2 r;1 7 14 1 r;3 8 10 7 c;7 10 3 5 u;4 9 2 2 y",
	"ledgerline": "2 2 12 12 b;2 2 2 12 n;5 4 7 1 w;5 6 7 1 w;5 8 5 1 w;10 10 3 3 y",
	# message boxes
	"info": "4 1 8 14 b;2 3 12 10 b;1 5 14 6 b;7 3 2 2 w;7 6 2 6 w;6 11 4 1 w",
	"ask": "4 1 8 14 b;2 3 12 10 b;1 5 14 6 b;5 4 6 2 w;9 5 2 3 w;7 7 2 3 w;7 11 2 2 w",
	"warn": "7 1 2 3 y;6 4 4 3 y;5 7 6 3 y;3 10 10 3 y;1 13 14 2 y;7 5 2 5 k;7 12 2 2 k",
	"error": "4 1 8 14 r;2 3 12 10 r;1 5 14 6 r;4 4 2 2 w;6 6 4 4 w;10 4 2 2 w;4 10 2 2 w;10 10 2 2 w",
	# the tray
	"net": "1 2 7 6 h;2 3 5 4 e;8 8 7 6 h;9 9 5 4 e;4 8 1 4 g;4 11 4 1 g",
	"netlost": "1 2 7 6 h;2 3 5 4 k;8 8 7 6 h;9 9 5 4 k;10 1 2 2 r;12 3 2 2 r;10 5 2 2 r;14 1 1 2 r;14 5 1 2 r",
	"stop": "1 4 12 7 g;3 6 8 1 k;7 7 8 8 r;8 10 6 2 w",
	"full": "2 8 12 6 h;4 3 8 6 e;5 1 6 2 e;6 4 4 3 w;2 11 12 1 g",
}

var _made := {}      # "<name>|<size>" -> ImageTexture


## A picture as a square of `px` (16 and its multiples stay crisp). An unknown name gives the computer.
func icon(name_of: String, px := 32) -> ImageTexture:
	var key := "%s|%d" % [name_of, px]
	if not _made.has(key):
		var img := paint(String(ART.get(name_of, ART["this"])))
		if px != GRID:
			img.resize(px, px, Image.INTERPOLATE_NEAREST)
		_made[key] = ImageTexture.create_from_image(img)
	return _made[key]


static func paint(art: String) -> Image:
	var img := Image.create(GRID, GRID, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	for box: String in art.split(";"):
		var bits := box.strip_edges().split(" ")
		if bits.size() != 5:
			continue
		var at := Rect2i(int(bits[0]), int(bits[1]), int(bits[2]), int(bits[3])).intersection(Rect2i(0, 0, GRID, GRID))
		img.fill_rect(at, INK.get(bits[4], EDGE))
	var plain := img.duplicate() as Image
	for x: int in GRID:
		for y: int in GRID:
			if plain.get_pixel(x, y).a > 0.0:
				continue
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var to := Vector2i(x, y) + step
				if to.x >= 0 and to.y >= 0 and to.x < GRID and to.y < GRID and plain.get_pixelv(to).a > 0.0:
					img.set_pixel(x, y, EDGE)
					break
	return img


## The marks drawn on small buttons: the window buttons, the arrow of a drop down, the tick of a check box.
class Mark extends Button:
	var mark := ""
	var on := false            # a check box: ticked
	var ink := Color("1c1a18")

	func _draw() -> void:
		var mid := (size * 0.5).floor()
		var hue := Color(ink, 0.45) if disabled else ink
		if get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED:
			mid += Vector2.ONE
		match mark:
			"min":
				draw_rect(Rect2(mid + Vector2(-5, 3), Vector2(7, 2)), hue)
			"max":
				draw_rect(Rect2(mid + Vector2(-5, -5), Vector2(10, 2)), hue)
				draw_rect(Rect2(mid + Vector2(-4.5, -4.5), Vector2(9, 9)), hue, false, 1.0)
			"small":
				for at: Vector2 in [Vector2(-2, -5), Vector2(-5, -1)]:
					draw_rect(Rect2(mid + at, Vector2(7, 2)), hue)
					draw_rect(Rect2(mid + at + Vector2(0.5, 0.5), Vector2(6, 5)), hue, false, 1.0)
			"close":
				draw_line(mid + Vector2(-4, -4), mid + Vector2(4, 4), hue, 2.0)
				draw_line(mid + Vector2(4, -4), mid + Vector2(-4, 4), hue, 2.0)
			"drop":
				var x := size.x - 14.0
				for i: int in 4:
					draw_rect(Rect2(x - 3.0 + i, mid.y - 2.0 + i, 7.0 - i * 2.0, 1.0), hue)
			"check":
				var box := Rect2(6, mid.y - 7.0, 14, 14)
				draw_rect(box, Color.WHITE)
				draw_rect(Rect2(box.position + Vector2(0.5, 0.5), box.size - Vector2.ONE), Color("6b675f"), false, 1.0)
				if on:
					draw_polyline(PackedVector2Array([box.position + Vector2(3, 7), box.position + Vector2(6, 10),
						box.position + Vector2(11, 3)]), hue, 2.0)
