extends RefCounted
## HOOD 2000: the icon engine. Every picture on our computers is painted here from a line of text, on a grid of 32 by 32 or
## 16 by 16, in 36 inks. Nothing is loaded and nothing is copied. The pictures themselves are in the ICON_FILES beside this
## file, so that several people can draw at once. MIT License, Copyright (c) 2026 Rekington.
## The rules are docs/hood_2000_style.md section 7 and 20; how to add one: docs/computer_kit.md.
##
## Art is "command; command; ...", later over earlier. Inks are single letters (INK), z is clear, @ is the scheme's accent.
##   x y w h ink               a box
##   m x y w h light mid dark  a part: mid, its top and left line light, its bottom and right line dark
##   l x1 y1 x2 y2 ink         a line
##   c x y r ink               a disc          o x y r ink   a ring of one pixel
##   p ink x y x y x y ...     a filled shape
##   d x y w h ink             every second pixel
## Keep the art in 2 to 29 (1 to 14 on 16). The dark edge, the shadow, the 16 from the 32 and the picked and greyed
## looks are made here.

const ICON_FILES := ["icons_first.gd", "icons_second.gd", "icons_third.gd", "icons_fourth.gd", "icons_today.gd"]
const INK := {"k": Color("1c1a18"), "w": Color("ffffff"), "h": Color("cfcbc2"), "g": Color("8f8b84"), "G": Color("55524c"),
	"f": Color("f6e08a"), "F": Color("e2b542"), "D": Color("a97a1d"), "y": Color("f7d56a"), "Y": Color("ecc351"),
	"o": Color("f2a24f"), "O": Color("c26d1f"), "r": Color("e0604c"), "R": Color("8c2a1f"), "e": Color("6fc378"),
	"E": Color("2f7a3a"), "t": Color("52bdb3"), "T": Color("1d6f69"), "b": Color("8ab4e6"), "B": Color("4a7fbd"),
	"n": Color("2a5290"), "N": Color("12284a"), "p": Color("b79ae6"), "P": Color("5a3f96"), "c": Color("f3e8cd"),
	"u": Color("8c5f39"), "U": Color("5c3a1e"), "s": Color("d9a77c"), "a": Color("cfe6f0"), "A": Color("6d98ad"),
	"z": Color("00000000")}
const ACCENT := "@"
const SHADOW := Color("1c1a184d")     # ink k at 30 %
const BADGE_AT := {32: 18, 16: 9}

var registry := {}       # icon id -> {art32, art16, kind, sizes, badge}
var badges := {}         # badge id -> {art12, art6}
var missing := {}        # ids asked for that nobody drew, for the tester
var _made := {}          # "<id>|<px>|<look>" -> ImageTexture


func _init() -> void:
	var dir := (get_script() as Script).resource_path.get_base_dir()
	for file: String in ICON_FILES:
		var art: Script = load(dir.path_join(file))
		var table: Dictionary = art.get_script_constant_map()
		var icons: Dictionary = table.get("ICONS", {})
		for id: String in icons:
			if not registry.has(id):   # a file further up wins: drawn anew over drawn before
				registry[id] = icons[id]
		badges.merge(table.get("BADGES", {}))


func has(id: String) -> bool:
	return registry.has(id)


## A picture as a square of px: 16, 32, 48, 64 or 96. "bills+arrow" is the picture of bills with the badge arrow. `look`: "" as drawn, "off" greyed. An id nobody drew gives
## `instead` and is noted once.
func icon(id: String, px := 32, accent := Color("7aa7dd"), look := "", instead := "program_file") -> ImageTexture:
	var key := "%s|%d|%s|%s" % [id, px, look, accent.to_html(false) if _tinted(id) else ""]
	if not _made.has(key):
		_made[key] = ImageTexture.create_from_image(_finished(id, px, accent, look, instead))
	return _made[key]


## The same with the scheme's select colour on every second pixel: an icon that is picked.
func picked(id: String, px: int, accent: Color, select: Color, instead := "program_file") -> ImageTexture:
	var key := "%s|%d|sel|%s" % [id, px, select.to_html(false)]
	if not _made.has(key):
		var img := _finished(id, px, accent, "", instead)
		for x: int in img.get_width():
			for y: int in img.get_height():
				if (x + y) % 2 == 0 and img.get_pixel(x, y).a > 0.0:
					img.set_pixel(x, y, select)
		_made[key] = ImageTexture.create_from_image(img)
	return _made[key]


func _tinted(id: String) -> bool:
	return String((registry.get(id.get_slice("+", 0), {}) as Dictionary).get("art32", "")).contains(ACCENT)


func _finished(id: String, px: int, accent: Color, look: String, instead: String) -> Image:
	var plain := id.get_slice("+", 0)
	var row: Dictionary = registry.get(plain, {})
	if row.is_empty():
		if not missing.has(plain):
			missing[plain] = true
			push_warning("hood2000: no icon '%s'" % plain)
		row = registry.get(instead, {})
	if id.contains("+"):
		row = row.merged({"badge": id.get_slice("+", 1)}, true)
	var img: Image
	if px == 16:
		img = small(row, accent)
	elif px == 48 and row.has("art48"):
		img = _whole(String(row["art48"]), 48, accent, "")
	elif row.has("art32"):
		img = _whole(String(row["art32"]), 32, accent, String(row.get("badge", "")))
	else:
		img = small(row, accent)
	if look == "off":
		img = greyed(img)
	if img.get_width() != px:
		img.resize(px, px, Image.INTERPOLATE_NEAREST)
	return img


## A 16: the hand drawn one when there is one, else made from the 32 before its edge (7.2 rule 6).
func small(row: Dictionary, accent: Color) -> Image:
	var img: Image
	if row.has("art16"):
		img = paint(String(row["art16"]), 16, accent)
	else:
		img = _halved(paint(String(row.get("art32", "")), 32, accent))
	_put_badge(img, String(row.get("badge", "")), accent)
	edge(img)
	return img


func _whole(art: String, grid: int, accent: Color, badge: String) -> Image:
	var img := paint(art, grid, accent)
	_put_badge(img, badge, accent)
	edge(img)
	shadow(img)
	return img


## At most one badge, bottom right. At 16 only the ones with an entry of their own.
func _put_badge(img: Image, badge: String, accent: Color) -> void:
	var row: Dictionary = badges.get(badge, {})
	var big := img.get_width() >= 32
	var art := String(row.get("art12" if big else "art6", ""))
	if art == "":
		return
	var side := 12 if big else 6
	var at := int(BADGE_AT[32 if big else 16])
	img.blend_rect(paint(art, side, accent), Rect2i(0, 0, side, side), Vector2i(at, at))


# ------------------------------------------------------------------ painting, pure

static func paint(art: String, grid: int, accent := Color.WHITE) -> Image:
	var img := Image.create(grid, grid, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	for part: String in art.split(";", false):
		var bits := part.strip_edges().split(" ", false)
		if bits.size() < 4:
			continue
		match bits[0]:
			"m":
				if bits.size() == 8:
					_part(img, _box(bits, 1), [_ink(bits[5], accent), _ink(bits[6], accent), _ink(bits[7], accent)])
			"l":
				_line(img, Vector2i(int(bits[1]), int(bits[2])), Vector2i(int(bits[3]), int(bits[4])), _ink(bits[5], accent))
			"c":
				_disc(img, int(bits[1]), int(bits[2]), int(bits[3]), _ink(bits[4], accent), false)
			"o":
				_disc(img, int(bits[1]), int(bits[2]), int(bits[3]), _ink(bits[4], accent), true)
			"d":
				var area := _box(bits, 1)
				for x: int in range(area.position.x, area.end.x):
					for y: int in range(area.position.y, area.end.y):
						if (x + y) % 2 == 0:
							_dot(img, x, y, _ink(bits[5], accent))
			"p":
				var shape := PackedVector2Array()
				for i: int in range(2, bits.size() - 1, 2):
					shape.append(Vector2(float(bits[i]), float(bits[i + 1])))
				_fill(img, shape, _ink(bits[1], accent))
			_:
				if bits.size() == 5:
					img.fill_rect(_box(bits, 0).intersection(Rect2i(0, 0, grid, grid)), _ink(bits[4], accent))
	return img


static func _ink(letter: String, accent: Color) -> Color:
	return accent if letter == ACCENT else INK.get(letter, INK["k"])


static func _box(bits: PackedStringArray, from: int) -> Rect2i:
	return Rect2i(int(bits[from]), int(bits[from + 1]), int(bits[from + 2]), int(bits[from + 3]))


static func _dot(img: Image, x: int, y: int, ink: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, ink)


static func _part(img: Image, box: Rect2i, tones: Array) -> void:
	for x: int in range(box.position.x, box.end.x):
		for y: int in range(box.position.y, box.end.y):
			var tone: Color = tones[1]
			if x == box.end.x - 1 or y == box.end.y - 1:
				tone = tones[2]
			elif x == box.position.x or y == box.position.y:
				tone = tones[0]
			_dot(img, x, y, tone)


static func _line(img: Image, from: Vector2i, to: Vector2i, ink: Color) -> void:
	var steps := maxi(absi(to.x - from.x), absi(to.y - from.y))
	for i: int in steps + 1:
		var at := Vector2(from).lerp(Vector2(to), float(i) / maxf(steps, 1.0)).round()
		_dot(img, int(at.x), int(at.y), ink)


static func _disc(img: Image, cx: int, cy: int, r: int, ink: Color, ring: bool) -> void:
	for x: int in range(cx - r, cx + r + 1):
		for y: int in range(cy - r, cy + r + 1):
			var far := Vector2(x - cx, y - cy).length()
			if far <= r + 0.3 and (not ring or far > r - 0.7):
				_dot(img, x, y, ink)


static func _fill(img: Image, shape: PackedVector2Array, ink: Color) -> void:
	for x: int in img.get_width():
		for y: int in img.get_height():
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), shape):
				img.set_pixel(x, y, ink)


## The dark line round the finished shape, only where a clear pixel touches it straight on.
static func edge(img: Image) -> void:
	var plain := img.duplicate() as Image
	var grid := img.get_width()
	for x: int in grid:
		for y: int in grid:
			if plain.get_pixel(x, y).a > 0.0:
				continue
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var to := Vector2i(x, y) + step
				if to.x >= 0 and to.y >= 0 and to.x < grid and to.y < grid and plain.get_pixelv(to).a > 0.0:
					img.set_pixel(x, y, INK["k"])
					break


static func shadow(img: Image) -> void:
	var plain := img.duplicate() as Image
	for x: int in range(1, img.get_width()):
		for y: int in range(1, img.get_height()):
			if plain.get_pixel(x, y).a == 0.0 and plain.get_pixel(x - 1, y - 1).a > 0.0:
				img.set_pixel(x, y, SHADOW)


## 32 to 16: the middle of each four pixels, as the ink that is nearest to it. Three or four clear ones stay clear.
static func _halved(big: Image) -> Image:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	for x: int in 16:
		for y: int in 16:
			var sum := Vector3.ZERO
			var solid := 0
			for at: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var c := big.get_pixel(x * 2 + at.x, y * 2 + at.y)
				if c.a > 0.0:
					sum += Vector3(c.r, c.g, c.b)
					solid += 1
			if solid >= 2:
				img.set_pixel(x, y, nearest(sum / solid))
	return img


static func nearest(c: Vector3) -> Color:
	var best: Color = INK["k"]
	var least := INF
	for letter: String in INK:
		if letter == "z":
			continue
		var ink: Color = INK[letter]
		var far := c.distance_squared_to(Vector3(ink.r, ink.g, ink.b))
		if far < least - 0.000001:
			least = far
			best = ink
	return best


## Greyed: the shape in grey over the same shape in white, one pixel down and to the right.
static func greyed(from: Image) -> Image:
	var img := Image.create(from.get_width(), from.get_height(), false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	for pass_no: int in 2:
		for x: int in from.get_width():
			for y: int in from.get_height():
				if from.get_pixel(x, y).a > 0.9:
					_dot(img, x + 1 - pass_no, y + 1 - pass_no, INK["w"] if pass_no == 0 else INK["g"])
	return img


# ------------------------------------------------------------------ marks on buttons

## The marks drawn on small buttons, and the boxes of check boxes, radios and drop downs.
class Mark extends Button:
	const LIGHT := Color("ffffff")
	const SHADE := Color("85817a")
	const DARK := Color("403e3a")
	const PANEL := Color("d4d0c8")
	const FACE_LIGHT := Color("e1ded8")
	var mark := ""
	var on := false            # a check box or a radio: chosen
	var arrow := Vector2(20, 26)   # the button inside a drop down
	var ink := Color("151515")

	func _held() -> bool:
		return get_draw_mode() == DRAW_PRESSED or get_draw_mode() == DRAW_HOVER_PRESSED

	func _draw() -> void:
		var mid := (size * 0.5).floor()
		if mark == "check" or mark == "radio":
			_box(Vector2(0, mid.y - 8.0))
			return
		if mark == "drop":
			_drop()
			return
		if _held():
			mid += Vector2.ONE
		if disabled:
			_shape(mid + Vector2.ONE, LIGHT)
		_shape(mid, SHADE if disabled else ink)

	func _shape(mid: Vector2, hue: Color) -> void:
		match mark:
			"min":
				draw_rect(Rect2(mid + Vector2(-5, 3), Vector2(7, 2)), hue)
			"max":
				_frame(Rect2(mid + Vector2(-5, -6), Vector2(10, 10)), hue)
			"small":
				_frame(Rect2(mid + Vector2(-2, -6), Vector2(7, 7)), hue)
				draw_rect(Rect2(mid + Vector2(-5, -3), Vector2(7, 7)), PANEL)
				_frame(Rect2(mid + Vector2(-5, -3), Vector2(7, 7)), hue)
			"close":
				for i: int in 8:
					draw_rect(Rect2(mid + Vector2(-5 + i, -5 + i), Vector2(2, 1)), hue)
					draw_rect(Rect2(mid + Vector2(2 - i, -5 + i), Vector2(2, 1)), hue)

	func _frame(box: Rect2, hue: Color) -> void:
		draw_rect(Rect2(box.position, Vector2(box.size.x, 2)), hue)
		draw_rect(Rect2(box.position, Vector2(1, box.size.y)), hue)
		draw_rect(Rect2(box.end.x - 1.0, box.position.y, 1, box.size.y), hue)
		draw_rect(Rect2(box.position.x, box.end.y - 1.0, box.size.x, 1), hue)

	func _edge(box: Rect2, lit: Color, dim: Color) -> void:
		draw_rect(Rect2(box.position, Vector2(box.size.x, 1)), lit)
		draw_rect(Rect2(box.position, Vector2(1, box.size.y)), lit)
		draw_rect(Rect2(box.position.x, box.end.y - 1.0, box.size.x, 1), dim)
		draw_rect(Rect2(box.end.x - 1.0, box.position.y, 1, box.size.y), dim)

	func _box(at: Vector2) -> void:
		var face := PANEL if disabled else LIGHT
		var hue := SHADE if disabled else ink
		if mark == "check":
			var box := Rect2(at, Vector2(16, 16))
			draw_rect(box, face)
			_edge(box, SHADE, LIGHT)
			_edge(box.grow(-1.0), DARK, PANEL)
			if on:
				for i: int in 4:   # the tick: down to (6, 11), then up to (12, 4), two pixels thick
					draw_rect(Rect2(at + Vector2(3 + i, 8 + i), Vector2(1, 2)), hue)
				for i: int in 6:
					draw_rect(Rect2(at + Vector2(7 + i, 10 - i), Vector2(1, 2)), hue)
			return
		for x: int in 16:
			for y: int in 16:
				var way := Vector2(x - 7.5, y - 7.5)
				var far := way.length()
				if far > 8.0:
					continue
				var tl := way.x + way.y < 0.0
				var tone := face
				if far > 7.0:
					tone = SHADE if tl else LIGHT
				elif far > 6.0:
					tone = DARK if tl else PANEL
				elif on and far < 3.2:
					tone = hue
				draw_rect(Rect2(at + Vector2(x, y), Vector2.ONE), tone)

	func _drop() -> void:
		var box := Rect2(Vector2(size.x - 2.0 - arrow.x, 2), Vector2(arrow.x, size.y - 4.0))
		var push := 1.0 if _held() else 0.0
		draw_rect(box, PANEL)
		_edge(box, LIGHT if push == 0.0 else DARK, DARK if push == 0.0 else LIGHT)
		_edge(box.grow(-1.0), FACE_LIGHT if push == 0.0 else SHADE, SHADE if push == 0.0 else FACE_LIGHT)
		var mid := (box.get_center() + Vector2(push, push)).floor()
		for i: int in 4:
			draw_rect(Rect2(mid + Vector2(-3 + i, -2 + i), Vector2(7 - i * 2, 1)), SHADE if disabled else ink)
