extends RefCounted
## J56: what gives each of our computers its own character (views/computer_os.gd): the wallpaper, the cards on the desktop
## (Hearth 98's sticky notes, PressRoom's job card, NodeOS' console, Ledgerline's receipt), the screensaver and the thin
## lines of the old glass. All of it is drawn from shapes; the cards only say what the server already sent this player.
## MIT License, Copyright (c) 2026 Rekington. See docs/computers.md "Character".

const CARD_WIDE := 196.0
const MOST_CARDS := 4
const RENT_SOON := 86400        # seconds of the city: "rent due" from a day before the end
const FRIDGE_LOW := 3           # things left in a fridge that make a note
const TIPS := ["KASTEL never sleeps. You may.", "A full tray mines nothing.", "Your coins are safe. Ask your coins.",
	"Obey the meter.", "One code at a time, citizen.", "KASTEL thanks your power bill.", "Trust the network. It knows you."]


class Painter extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## A ring with teeth.
	func gear(at: Vector2, wide: float, teeth: int, turn: float, ink: Color) -> void:
		for i: int in teeth:
			var way := Vector2.from_angle(turn + TAU * i / teeth)
			var side := way.orthogonal() * wide * 0.13
			draw_colored_polygon(PackedVector2Array([at + way * wide * 0.8 - side, at + way * wide * 1.15 - side * 0.7,
				at + way * wide * 1.15 + side * 0.7, at + way * wide * 0.8 + side]), ink)
		draw_arc(at, wide * 0.68, 0.0, TAU, 40, ink, wide * 0.42)


## What lies behind everything. Drawn once, and again only when it is made anew.
class Wall extends Painter:
	var device := ""
	var look := {}
	var type: Font
	var own: Texture2D       # a picture of the player's own

	func _draw() -> void:
		if own != null:
			draw_texture_rect(own, Rect2(Vector2.ZERO, size), false)
			return
		match device:
			"plain":
				return
			"grid":
				for x: int in range(0, int(size.x), 32):
					draw_rect(Rect2(x, 0, 1, size.y), Color(1, 1, 1, 0.08))
				for y: int in range(0, int(size.y), 32):
					draw_rect(Rect2(0, y, size.x, 1), Color(1, 1, 1, 0.08))
			"hearth":
				_dusk()
			"nodeos":
				_poster()
			"ledgerline":
				_office()
			_:
				_workshop()

	func _fade(box: Rect2, above: Color, below: Color) -> void:
		draw_polygon(PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end,
			Vector2(box.position.x, box.end.y)]), PackedColorArray([above, above, below, below]))

	## The roofs of Brookhatten with the sun gone down behind them.
	func _dusk() -> void:
		var high := size.y
		_fade(Rect2(0, 0, size.x, high * 0.55), Color("1d1433"), Color("5b3470"))
		_fade(Rect2(0, high * 0.55, size.x, high * 0.45), Color("5b3470"), Color("c9705a"))
		var dice := RandomNumberGenerator.new()
		dice.seed = 98
		for i: int in 40:
			draw_rect(Rect2(dice.randf() * size.x, dice.randf() * high * 0.4, 2, 2), Color(1, 0.95, 0.85, dice.randf_range(0.2, 0.7)))
		for i: int in 4:
			draw_circle(Vector2(size.x * 0.64, high * 0.76), 92.0 - i * 14.0, Color(1.0, 0.72, 0.42, 0.10 + i * 0.09))
		_roofs(dice, high * 0.70, 46, 90, Color("3a2250"), 0.15)
		_roofs(dice, high * 0.80, 62, 120, Color("1b1029"), 0.4)

	func _roofs(dice: RandomNumberGenerator, line: float, low: int, wide: int, ink: Color, lights: float) -> void:
		var x := -20.0
		while x < size.x:
			var w := float(dice.randi_range(low, wide))
			var top := line - float(dice.randi_range(0, 70))
			draw_rect(Rect2(x, top, w, size.y - top), ink)
			if dice.randf() < 0.45:   # a gable, else a flat roof with its tank or chimney
				draw_colored_polygon(PackedVector2Array([Vector2(x - 4, top), Vector2(x + w * 0.5, top - 24), Vector2(x + w + 4, top)]), ink)
			else:
				draw_rect(Rect2(x + w * 0.6, top - 16, 10, 16), ink)
			var at := Vector2(x + 8, top + 12)
			while at.y < size.y - 20:
				if dice.randf() < lights:
					draw_rect(Rect2(at, Vector2(6, 8)), Color(1.0, 0.82, 0.45, 0.75))
				at.x += 16
				if at.x > x + w - 12:
					at = Vector2(x + 8, at.y + 20)
			x += w

	## A wall of a workshop nobody ever cleaned: boards, gears and ink.
	func _workshop() -> void:
		_fade(Rect2(Vector2.ZERO, size), Color("3a2f1f"), Color("211a10"))
		for x: int in range(16, int(size.x), 28):
			for y: int in range(16, int(size.y), 28):
				draw_rect(Rect2(x, y, 3, 3), Color(0, 0, 0, 0.28))
		for row: Array in [[0.62, 0.36, 104.0, 14], [0.80, 0.60, 66.0, 10], [0.50, 0.66, 48.0, 8]]:
			gear(Vector2(size.x * float(row[0]), size.y * float(row[1])), float(row[2]), int(row[3]), 0.2, Color("4d3f2a"))
		var dice := RandomNumberGenerator.new()
		dice.seed = 7
		for i: int in 5:
			var at := Vector2(dice.randf_range(0.2, 0.95) * size.x, dice.randf_range(0.1, 0.9) * size.y)
			for k: int in 7:
				draw_circle(at + Vector2(dice.randf_range(-26, 26), dice.randf_range(-22, 22)), dice.randf_range(2, 13), Color(0.05, 0.04, 0.03, 0.45))
		for i: int in 34:   # the yellow and black edge of a machine
			var x := i * 26.0 - 20.0
			draw_colored_polygon(PackedVector2Array([Vector2(x, size.y), Vector2(x + 13, size.y), Vector2(x + 27, size.y - 14),
				Vector2(x + 14, size.y - 14)]), Color("a8781f"))

	## KASTEL on the wall: the tower, its rays, and what it wants you to think.
	func _poster() -> void:
		_fade(Rect2(Vector2.ZERO, size), Color("04100f"), Color("0b2b28"))
		var foot := Vector2(size.x * 0.52, size.y * 0.80)
		for i: int in 9:
			var turn := lerpf(-1.2, 1.2, i / 8.0)
			draw_colored_polygon(PackedVector2Array([foot - Vector2(0, 210), foot + Vector2(sin(turn - 0.05), -cos(turn - 0.05)) * 620.0,
				foot + Vector2(sin(turn + 0.05), -cos(turn + 0.05)) * 620.0]), Color(0.12, 0.45, 0.41, 0.16))
		var ink := Color("124a45")
		draw_rect(Rect2(foot - Vector2(44, 180), Vector2(88, 180)), ink)
		for i: int in 3:
			draw_rect(Rect2(foot + Vector2(-44 + i * 34, -200), Vector2(20, 20)), ink)
		draw_rect(Rect2(foot - Vector2(96, 70), Vector2(192, 70)), ink)
		draw_rect(Rect2(foot - Vector2(9, 160), Vector2(18, 26)), Color("58d8a0"))
		draw_string(type, Vector2(0, size.y * 0.80 + 46), "ONE CITY. ONE NETWORK.", HORIZONTAL_ALIGNMENT_CENTER, size.x * 1.04, 34, Color("2c8f80"))
		draw_string(type, Vector2(0, size.y * 0.80 + 72), "KASTEL COUNTS ON YOU, AND COUNTS YOU", HORIZONTAL_ALIGNMENT_CENTER, size.x * 1.04, 17, Color("1f6a60"))

	## A tidy desk: lined paper, the red margin, a receipt and a drawer that shuts.
	func _office() -> void:
		_fade(Rect2(Vector2.ZERO, size), Color("26405f"), Color("172a42"))
		for y: int in range(40, int(size.y), 24):
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.6, 0.75, 0.95, 0.10), 1.0)
		draw_line(Vector2(112, 0), Vector2(112, size.y), Color(0.9, 0.4, 0.4, 0.35), 1.0)
		var at := Vector2(size.x * 0.30, size.y * 0.58)
		draw_rect(Rect2(at + Vector2(48, -130), Vector2(96, 150)), Color("d9d4c5"))
		for i: int in 6:
			draw_rect(Rect2(at + Vector2(58, -116 + i * 18), Vector2(50 - (i % 3) * 9, 3)), Color("8d9aa8"))
			draw_rect(Rect2(at + Vector2(118, -116 + i * 18), Vector2(16, 3)), Color("8d9aa8"))
		draw_rect(Rect2(at, Vector2(250, 92)), Color("35557c"))
		draw_rect(Rect2(at, Vector2(250, 5)), Color("5b83b3"))
		draw_rect(Rect2(at + Vector2(12, 46), Vector2(226, 36)), Color("294564"))
		draw_rect(Rect2(at + Vector2(108, 60), Vector2(34, 7)), Color("e0b64c"))
		for i: int in 5:
			for k: int in 2:
				draw_rect(Rect2(at + Vector2(146 + i * 18, 14 + k * 13), Vector2(12, 8)), Color("a9c4e4"))


## A minute without a key or a move. The same picture, standing still, is what a resting monitor in the world shows.
class Saver extends Painter:
	const FRAME := 0.05      # twenty pictures a second are plenty
	var device := ""
	var look := {}
	var type: Font
	var terminal: Font
	var word := ""           # READY or IN USE, on a monitor in the world
	var still := false       # no movement wanted
	var run := 0.0           # its own clock, in seconds
	var _wait := 0.0

	func _ready() -> void:
		set_process(word == "" and not still)

	func _process(delta: float) -> void:
		if not visible:
			return
		_wait += delta
		if _wait >= FRAME:
			step(_wait)
			_wait = 0.0

	func step(by: float) -> void:
		run += by
		queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), (look["bar"] as Color).darkened(0.35))
		match device:
			"hearth":
				_night()
			"nodeos":
				_rain()
			"ledgerline":
				_receipt()
			_:
				_gears()
		var big := int(size.x * 0.11)
		var name_of := String(look.get("os", ""))
		while big > 20 and type.get_string_size(name_of, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > size.x * 0.86:
			big -= 2
		var high := size.y * (0.46 if word != "" else 0.46 + 0.16 * sin(run * 0.23))
		for way: Vector2 in [Vector2(2, 2), Vector2.ZERO]:
			draw_string(type, Vector2(0, high) + way, name_of, HORIZONTAL_ALIGNMENT_CENTER, size.x, big,
				Color.BLACK if way != Vector2.ZERO else look["bar_text"])
		if word != "":
			draw_rect(Rect2(size.x * 0.5 - 70, size.y * 0.62 - 28, 140, 40), Color(0, 0, 0, 0.65))
			draw_string(terminal, Vector2(0, size.y * 0.62), word, HORIZONTAL_ALIGNMENT_CENTER, size.x, 32, look["bar_text"])
		else:
			draw_string(terminal, Vector2(0, size.y - 16), "Any key wakes it", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20,
				Color(look["bar_text"], 0.6))

	## Two gears in each other's teeth, and ink that drips.
	func _gears() -> void:
		var ink := Color(look["bar_end"], 0.55)
		var unit := size.x / 800.0
		gear(Vector2(size.x * 0.28, size.y * 0.60), 130.0 * unit, 12, run * 0.4, ink)
		gear(Vector2(size.x * 0.28 + 224.0 * unit, size.y * 0.60 - 88.0 * unit), 98.0 * unit, 9, -run * 0.533 + 0.2, ink.darkened(0.25))
		for i: int in 6:
			var y := fposmod(run * (24.0 + i * 5.0) + i * 97.0, size.y + 40.0) - 20.0
			draw_circle(Vector2(size.x * (0.12 + i * 0.155), y), 5.0 * unit + 1.0, Color(0, 0, 0, 0.5))

	## Codes that fall.
	func _rain() -> void:
		var text := "KASTEL 1C 55 7A BD E9 OBEY "
		var step_x := size.x / 20.0
		for i: int in 20:
			var fall := 34.0 + float((i * 37) % 29)
			var head := fposmod(run * fall + i * 83.0, size.y + 200.0)
			for k: int in 7:
				draw_string(terminal, Vector2(i * step_x + 4.0, head - k * 22.0), text[(i * 5 + k) % text.length()],
					HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.35, 0.95, 0.65, 0.75 - k * 0.1))

	## Stars over a street whose windows go on and off.
	func _night() -> void:
		var unit := size.x / 800.0
		for i: int in 50:
			var at := Vector2(fposmod(i * 137.0 + run * (3.0 + i % 5), size.x), fposmod(i * 71.0, size.y * 0.7))
			draw_rect(Rect2(at, Vector2(2, 2)), Color(1, 0.95, 0.85, 0.35 + 0.3 * sin(run + i)))
		for i: int in 9:
			var top := size.y - (70.0 + float((i * 53) % 80)) * unit
			var left := i * 90.0 * unit
			draw_rect(Rect2(left, top, 84.0 * unit, size.y - top), Color("170d24"))
			draw_colored_polygon(PackedVector2Array([Vector2(left - 4, top), Vector2(left + 42.0 * unit, top - 24.0 * unit),
				Vector2(left + 88.0 * unit, top)]), Color("170d24"))
			for k: int in 3:
				if (int(run / 7.0) + i * 5 + k * 3) % 4 != 0:
					draw_rect(Rect2(left + (12.0 + k * 24.0) * unit, top + 18.0 * unit, 10.0 * unit, 12.0 * unit), Color(1.0, 0.8, 0.45, 0.8))

	## An endless receipt.
	func _receipt() -> void:
		var wide := size.x * 0.34
		var left := (size.x - wide) * 0.5
		draw_rect(Rect2(left, 0, wide, size.y), Color(look["bar_end"], 0.4))
		var gap := size.y / 14.0
		for i: int in 16:
			var y := fposmod(i * gap - run * 14.0, gap * 16.0) - gap
			var long := 0.35 + float((i * 7) % 5) * 0.07
			draw_rect(Rect2(left + wide * 0.08, y, wide * long, 4), Color(look["bar_text"], 0.35))
			draw_rect(Rect2(left + wide * 0.76, y, wide * 0.16, 4), Color(look["bar_text"], 0.35))


## The glass: every third line a little darker, and darker towards the edge. So faint that small text stays sharp.
class Glass extends Control:
	var lines: ImageTexture

	func _init() -> void:
		name = "Glass"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		var img := Image.create(1, 3, false, Image.FORMAT_RGBA8)
		img.fill(Color.TRANSPARENT)
		img.set_pixel(0, 2, Color(0, 0, 0, 0.05))
		lines = ImageTexture.create_from_image(img)

	func _draw() -> void:
		draw_texture_rect(lines, Rect2(Vector2.ZERO, size), true)
		var dark := Color(0, 0, 0, 0.12)
		var none := Color(0, 0, 0, 0)
		var deep := 26.0
		for row: Array in [[Vector2.ZERO, Vector2(size.x, 0), Vector2(0, deep)], [Vector2(0, size.y), size, Vector2(0, -deep)],
				[Vector2.ZERO, Vector2(0, size.y), Vector2(deep, 0)], [Vector2(size.x, 0), size, Vector2(-deep, 0)]]:
			var a: Vector2 = row[0]
			var b: Vector2 = row[1]
			var into: Vector2 = row[2]
			draw_polygon(PackedVector2Array([a, b, b + into, a + into]), PackedColorArray([dark, dark, none, none]))


## A card on the desktop. It is a button: a press opens the program it speaks of.
class Card extends Button:
	var kind := "note"       # note, job, console, receipt
	var head := ""
	var lines: Array = []    # [[left, right]]
	var face := Color.WHITE
	var ink := Color.BLACK
	var type: Font
	var bars: Array = []     # the last days, 0 to 1

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, size)
		draw_rect(Rect2(3, 4, size.x, size.y), Color(0, 0, 0, 0.35))
		var lit := get_draw_mode() == DRAW_HOVER or get_draw_mode() == DRAW_PRESSED
		draw_rect(box, face.lightened(0.12) if lit else face)
		match kind:
			"note":
				draw_rect(Rect2(size.x * 0.36, -5, size.x * 0.28, 12), Color(1, 1, 1, 0.45))   # the tape
			"job":
				draw_circle(Vector2(size.x * 0.5, 9), 4.0, Color(0, 0, 0, 0.6))
				draw_rect(Rect2(6, 6, size.x - 12, size.y - 12), Color(ink, 0.35), false, 1.0)
			"console":
				draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2.ONE), ink, false, 1.0)
			"receipt":
				for i: int in int(size.x / 8.0):
					draw_colored_polygon(PackedVector2Array([Vector2(i * 8, size.y), Vector2(i * 8 + 4, size.y + 5), Vector2(i * 8 + 8, size.y)]), face)
		var y := 24.0
		draw_string(type, Vector2(10, y), head, HORIZONTAL_ALIGNMENT_LEFT, size.x - 20, 17, ink)
		for row: Array in lines:
			y += 19.0
			var right := String(row[1])
			var room := size.x - 20.0
			if right != "":
				var wide := minf(type.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x, room * 0.6)
				draw_string(type, Vector2(size.x - 10.0 - wide, y), right, HORIZONTAL_ALIGNMENT_LEFT, wide + 1.0, 15, ink)
				room -= wide + 8.0
			draw_string(type, Vector2(10, y), String(row[0]), HORIZONTAL_ALIGNMENT_LEFT, room, 15, Color(ink, 0.85))
		if not bars.is_empty():
			var wide_bar := (size.x - 20.0) / bars.size()
			for i: int in bars.size():
				var high := 2.0 + 30.0 * float(bars[i])
				draw_rect(Rect2(10.0 + i * wide_bar, size.y - 10.0 - high, wide_bar - 3.0, high), Color("3f78bd"))


## What the desktop has to say, out of the numbers this player was sent: [{kind, head, lines: [[left, right]], opens, bars}].
static func cards(device: String, state: Dictionary, programs: Array) -> Array:
	match device:
		"hearth":
			return _notes(state, programs)
		"nodeos":
			return _console(state)
		"ledgerline":
			return _till(state)
	return _job(state)


static func _money(amount: int) -> String:
	return GameState.format_money(amount)


static func _sub(from: Dictionary, key: String) -> Dictionary:
	return from[key] if from.get(key) is Dictionary else {}


static func _notes(state: Dictionary, programs: Array) -> Array:
	var hearth := _sub(state, "hearth")
	var out: Array = []
	var lease := _sub(hearth, "lease")
	if programs.has("lease") and lease.has("left") and int(lease["left"]) < RENT_SOON:
		out.append({"kind": "note", "head": "Rent is due!", "lines": [["Left", String(lease.get("left_text", ""))],
			["One more day", _money(int(lease.get("price", 0)))]], "opens": "lease"})
	var owed := int(_sub(hearth, "bills").get("total", 0))
	if programs.has("bills") and owed > 0:
		out.append({"kind": "note", "head": "Pay the bills", "lines": [["Together", _money(owed)]], "opens": "bills"})
	var full := 0
	for row: Dictionary in state.get("rows", []):
		if String(row["status"]) == "full":
			full += 1
	if full > 0:
		out.append({"kind": "note", "head": "Empty the trays", "lines": [["Full", str(full)]], "opens": "production"})
	if programs.has("storage"):
		for box: Dictionary in hearth.get("boxes", []):
			if not String(box["name"]).to_lower().contains("fridge") or bool(box["fresh"]):
				continue
			var left := int(box["more"])
			for thing: Dictionary in box["things"]:
				left += int(thing["count"])
			if left <= FRIDGE_LOW:
				out.append({"kind": "note", "head": "Buy food", "lines": [["In the fridge", str(left) if left > 0 else "only light"]],
					"opens": "storage"})
				break
	return out.slice(0, MOST_CARDS)


static func _job(state: Dictionary) -> Array:
	var rows: Array = state.get("rows", [])
	var run := 0
	var cash := 0
	var an_hour := 0
	for row: Dictionary in rows:
		var on := String(row["status"]) == "run"
		run += 1 if on else 0
		if String(row["kind"]) == "printer":
			cash += floori(float(row["tray"]))
			an_hour += roundi(float(row["per_hour"])) if on else 0
	if rows.is_empty():
		return [{"kind": "job", "head": "Job card", "lines": [["No machines, no mess", ""]], "opens": "queue"}]
	return [{"kind": "job", "head": "Job card", "lines": [["Running", "%d of %d" % [run, rows.size()]], ["Cash in trays", _money(cash)],
		["Cash an hour", _money(an_hour)]], "opens": "queue", "count": [1, cash]}]


static func _console(state: Dictionary) -> Array:
	var t := _sub(state, "terminal")
	var rows: Array = state.get("rows", [])
	var run := rows.filter(func(row: Dictionary) -> bool: return String(row["status"]) == "run").size()
	var boost := float(t.get("boost", 0.0))
	return [{"kind": "console", "head": "> kastel status", "lines": [["miners running", "%d of %d" % [run, rows.size()]],
		["boost", "+%d%%" % roundi(boost) if boost > 0.0 else "none"], ["your loyalty", "noted"], ["> _", ""]], "opens": "rigwatch"}]


static func _till(state: Dictionary) -> Array:
	var ledger := _sub(state, "ledger")
	var shop := _sub(ledger, "shop")
	var days: Array = ledger.get("days", []) if ledger.get("days") is Array else []
	if shop.is_empty() or days.is_empty():
		return []
	var most := 1
	var last: Array = days.slice(-7)
	for day: Dictionary in last:
		most = maxi(most, int(day.get("money", 0)))
	var today := int(shop.get("today", 0))
	return [{"kind": "receipt", "head": "Today's takings", "lines": [["Today", _money(today)], ["Last 7 days", _money(int(shop.get("week", 0)))],
		["In the till", _money(int(shop.get("till", 0)))]], "opens": "takings", "count": [0, today],
		"bars": last.map(func(day: Dictionary) -> float: return clampf(float(day.get("money", 0)) / most, 0.0, 1.0))}]
