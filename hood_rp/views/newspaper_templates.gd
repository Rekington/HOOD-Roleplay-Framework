extends Node
## The Herald's reserved blocks (switch `herald_blocks`): the block catalogue, the eleven fronts and nine inside grids as
## exact covers, the filler order and the split rule, the layout pick and its windows, and the fit of every piece to its
## block, measured with the width table of the game's own two fonts. MIT License, Copyright (c) 2026 Rekington.
## TWO EQUAL COPIES: hood_rp/views/newspaper_templates.gd (the sheet) and hood_rp_server/data/herald_layout.gd (the
## writer). Change both, byte for byte, like item_shapes.gd. Pure and static: the same edition always gives the same
## tiling and the same lines. The client loads it as a piece (setup does nothing).
## Design: docs/research/herald_newsroom.md section 6 (6.3 catalogue, 6.4 fronts, 6.5 inside, 6.7 fillers, 6.8 pick).
## Docs: docs/herald_blocks.md.
##
## The server calls build(edition, memory, info) after the writer: it picks the tiling, puts every story in the block it
## fits, swaps every block with nothing true to hold for a filler of the same size and writes the whole tiling into the
## edition (`layout`, `lead`, `boxes`, `fillers`, `art`, `index`, `ear`). The sheet (views/newspaper_flow.gd) draws it and
## never decides anything. Photo slots carry a photo id once herald_photos has set one (set_photo); until then the
## sheet draws the slot's drawn art with its caption (decision 42).

## The catalogue's version. A sheet whose copy differs from an edition's `layout.blocks` draws the plain layout (6.14).
const VERSION := "1"

# ------------------------------------------------------------------ the page (6.3)

const PAGE := Vector2(1080, 1440)
const MARGIN := 52.0
const LIVE_W := 976.0
const STEP_X := 166.66667       # one column of 142.67 and its gutter of 24
const STEP_Y := 138.0           # one row of 114 and its gutter of 24
const GUT := 24.0
const TOPS := {"front": 252.0, "tabloid": 114.0, "inside": 114.0}
const ROWS := {"front": 8, "tabloid": 9, "inside": 9}
const FOLD := 720.0
const LIVE_END := 1332.0
const CLASS_SIZE := {"A": 96, "B": 78, "C": 64, "D": 54, "E": 44}
const CLASS_LINES := {"A": 2, "B": 2, "C": 3, "D": 3, "E": 3}
const HEAD_MIN := 24            # 6.14: a head is never fitted under this
const PHOTOS_MAX := 8           # photos in one edition
const PAGES_MAX := 8
const LOOKS_KEPT := 35          # editions the layout memory keeps
const DAYS_KEPT := 7            # papers of counts for the bars and the weather squares
const WORDS_BEFORE_JUMP := 60   # a lead jumps only with this many words before the cut
const EMPTY_LINES_MAX := 2      # 6.7: at most this many lines at the foot of a story block stay empty
const BUILD_MS := 80             # one edition's layout may take this long; past it the paper keeps the plain layout

## Every block kind: its sizes (columns by rows), its group and whether an empty one may be swapped for a filler
## ("yes", "filler": it is a filler itself and may be swapped, "never").
const KINDS := {
	"BAN": {"sizes": [[6, 2]], "group": "head", "swap": "never"},
	"HEAD": {"sizes": [[4, 2]], "group": "head", "swap": "never"},
	"LEAD": {"sizes": [[4, 5]], "group": "lead", "swap": "never"},
	"LEAD-S": {"sizes": [[4, 5]], "group": "lead", "swap": "never"},
	"LEAD-T": {"sizes": [[4, 3]], "group": "lead", "swap": "never"},
	"SPL": {"sizes": [[3, 6]], "group": "lead", "swap": "never"},
	"SPLASH": {"sizes": [[6, 4]], "group": "head", "swap": "never"},
	"QHD": {"sizes": [[6, 1]], "group": "head", "swap": "never"},
	"CVR": {"sizes": [[6, 3]], "group": "head", "swap": "never"},
	"SEC": {"sizes": [[2, 4]], "group": "story", "swap": "yes"},
	"SEC-P": {"sizes": [[4, 3]], "group": "story", "swap": "yes"},
	"SIDE": {"sizes": [[2, 3]], "group": "story", "swap": "yes"},
	"INL": {"sizes": [[4, 5]], "group": "story", "swap": "yes"},
	"STY": {"sizes": [[4, 2]], "group": "story", "swap": "yes"},
	"FEA": {"sizes": [[4, 7]], "group": "story", "swap": "yes"},
	"BRF": {"sizes": [[2, 2]], "group": "story", "swap": "yes"},
	"TEA": {"sizes": [[2, 1]], "group": "tease", "swap": "yes"},
	"TEA2": {"sizes": [[2, 2]], "group": "tease", "swap": "yes"},
	"JMP": {"sizes": [[4, 3], [4, 2], [2, 3]], "group": "jump", "swap": "never"},
	"STRIP": {"sizes": [[6, 2]], "group": "picture", "swap": "yes"},
	"PHO": {"sizes": [[2, 2]], "group": "picture", "swap": "filler"},
	"PHO-L": {"sizes": [[4, 3]], "group": "picture", "swap": "filler"},
	"NUM": {"sizes": [[2, 3]], "group": "box", "swap": "yes"},
	"MKT": {"sizes": [[2, 3]], "group": "box", "swap": "filler"},
	"TAB": {"sizes": [[4, 3]], "group": "box", "swap": "never"},
	"CHT": {"sizes": [[2, 2]], "group": "box", "swap": "yes"},
	"WX": {"sizes": [[2, 2]], "group": "box", "swap": "filler"},
	"WXB": {"sizes": [[6, 2]], "group": "box", "swap": "never"},
	"LET": {"sizes": [[2, 2], [2, 3]], "group": "box", "swap": "filler"},
	"JOB": {"sizes": [[2, 3]], "group": "box", "swap": "yes"},
	"LIST": {"sizes": [[2, 3]], "group": "box", "swap": "yes"},
	"SBX": {"sizes": [[2, 3]], "group": "box", "swap": "yes"},
	"MAP": {"sizes": [[2, 3]], "group": "box", "swap": "yes"},
	"FIG": {"sizes": [[2, 2]], "group": "box", "swap": "yes"},
	"TBL": {"sizes": [[6, 4]], "group": "box", "swap": "never"},
	"WNUM": {"sizes": [[6, 1]], "group": "box", "swap": "never"},
	"ADS": {"sizes": [], "group": "box", "swap": "filler"},     # cells of 2 by 1; 2, 4 or 6 wide, any rows
	"ADV": {"sizes": [[2, 2]], "group": "reader", "swap": "yes"},
	"LTR": {"sizes": [[2, 4]], "group": "reader", "swap": "yes"},
	"STM": {"sizes": [[2, 4]], "group": "reader", "swap": "yes"},
	"IDX": {"sizes": [[2, 1]], "group": "box", "swap": "filler"},
	"PUZ": {"sizes": [[2, 2]], "group": "box", "swap": "yes"},
	"ALM": {"sizes": [[2, 2], [2, 3]], "group": "box", "swap": "filler"},
	"OVH": {"sizes": [[2, 2]], "group": "box", "swap": "yes"},
	"COR": {"sizes": [[2, 1], [2, 2]], "group": "box", "swap": "yes"},
	"HAD": {"sizes": [[2, 1]], "group": "box", "swap": "filler"},
}

## Smaller kinds of the same width a story block may shrink to when its story is short; the rows it frees take fillers.
const SHRINK := {"SEC": ["BRF", "SIDE"], "SIDE": ["BRF"], "INL": ["STY"], "FEA": ["STY", "INL"], "SEC-P": ["STY"]}
## Kinds a story of the day may go into, largest first by area at placing time.
const STORY_KINDS := ["FEA", "INL", "SEC-P", "SEC", "SIDE", "STY", "BRF"]
## Kinds with a photo slot (a story's photo), and how many.
const PHOTO_SLOTS := {"LEAD": 1, "LEAD-S": 1, "SPL": 1, "INL": 1, "SEC-P": 1, "FEA": 1, "STRIP": 3, "PHO": 1, "PHO-L": 1}

## The fillers in Rekington's order (6.7): block kind, sizes, the edition's filler kind.
const FILLERS := [
	["WX", [[2, 2]], "wx"],
	["MKT", [[2, 3]], "mkt"],
	["LET", [[2, 3], [2, 2]], "let"],
	["PHOTO", [[6, 2], [4, 3], [2, 2]], "photo"],
	["ADS", [], "ads"],
	["IDX", [[2, 1]], "idx"],
	["ALM", [[2, 3], [2, 2]], "alm"],
	["HAD", [[2, 1]], "house"],
]
## The paper's own true lines for the house advert (one each, in turn).
const HOUSE_LINES := ["Place a small ad at any Herald counter.", "Letters to the Herald: at any Herald counter.",
	"The Herald prints public news only.", "The Herald is sold at gas stations and grocery shops.",
	"Statements and paid adverts: at any Herald counter.", "A copy of the Herald keeps what it said for good."]
## Story families: tier (4.1: 1 a player's act, 2 other public, 3 the market) and the caption of a big number.
const TIERS := {"robbery": 1, "heist": 1, "wave": 1, "lamps": 1, "arrests": 1, "stolen": 1, "tickets": 2, "trash": 2,
	"bankrupt": 3, "market": 3, "quiet": 0, "first": 0}
const COUNT_WORDS := {"robbery": "times robbed so far", "wave": "shop robberies since the last paper",
	"lamps": "street lamps knocked out", "heist": "alarms at this place", "arrests": "arrests since the last paper",
	"stolen": "cars reported stolen"}
## The figures that belong to the police record (the blotter list).
const POLICE_FIGURES := ["Arrests", "Tickets", "Fines", "Time served, released", "Cars reported stolen"]
const WEEK_FIGURES := ["Arrests", "Tickets", "Shop robberies", "Cars reported stolen", "Fines", "Trash bags collected"]
const DESK_SECTIONS := ["letters", "statements", "adverts"]

# ------------------------------------------------------------------ the tilings (6.4, 6.5)

## A map row per grid row, one letter per cell; the key names each letter's kind (kind or kind:variant).
const FRONTS := {
	"F1": {"page": "front", "mirror": true, "map": ["aaaaaa", "aaaaaa", "bbbbcc", "bbbbcc", "bbbbcc", "bbbbcc", "bbbbdd", "eeffdd"],
		"key": {"a": "BAN", "b": "LEAD", "c": "SEC", "d": "BRF:first", "e": "TEA", "f": "TEA"}},
	"F2": {"page": "front", "mirror": false, "map": ["aaabbb", "aaabbb", "aaabbb", "aaabbb", "aaabbb", "aaabbb", "ccddee", "ccddee"],
		"key": {"a": "SPL:lead", "b": "SPL:partner", "c": "BRF:first", "d": "BRF", "e": "BRF"}},
	"F3": {"page": "front", "mirror": true, "map": ["aaaabb", "aaaabb", "ccccbb", "ccccdd", "ccccdd", "ccccdd", "ccccdd", "eeffgg"],
		"key": {"a": "HEAD", "b": "NUM:numbers", "c": "LEAD", "d": "SEC", "e": "TEA", "f": "TEA", "g": "TEA"}},
	"F4": {"page": "front", "mirror": false, "map": ["aabbbb", "aabbbb", "ccdddd", "ccdddd", "ccdddd", "eedddd", "eedddd", "eeffgg"],
		"key": {"a": "FIG", "b": "HEAD", "c": "NUM:week", "d": "LEAD", "e": "SIDE", "f": "TEA", "g": "TEA"}},
	"F5": {"page": "front", "mirror": false, "map": ["aaaaaa", "bbbbbb", "bbbbbb", "ccddee", "ccddee", "ccddee", "ffgghh", "ffgghh"],
		"key": {"a": "QHD", "b": "STRIP:day", "c": "SIDE", "d": "MKT", "e": "LET", "f": "WX", "g": "ALM", "h": "PUZ"}},
	"F6": {"page": "front", "mirror": false, "strip": true, "map": ["aaaaaa", "aaaaaa", "bbbbcc", "bbbbcc", "bbbbcc", "bbbbdd", "bbbbdd", "eeffdd"],
		"key": {"a": "BAN", "b": "LEAD", "c": "SBX:notknown", "d": "SBX:byhour", "e": "IDX", "f": "TEA"}},
	"F7": {"page": "front", "mirror": false, "strip": true, "map": ["aaaaaa", "aaaaaa", "aaaaaa", "bbbbbb", "bbbbbb", "ccddee", "ccddee", "ffffff"],
		"key": {"a": "CVR", "b": "STRIP:week", "c": "TEA2", "d": "TEA2", "e": "TEA2", "f": "WNUM"}},
	"F8": {"page": "tabloid", "mirror": false, "map": ["aaaaaa", "aaaaaa", "aaaaaa", "aaaaaa", "bbbbcc", "bbbbcc", "bbbbcc", "bbbbdd", "bbbbdd"],
		"key": {"a": "SPLASH", "b": "LEAD", "c": "SIDE", "d": "BRF"}},
	"F9": {"page": "front", "mirror": true, "map": ["aaaabb", "aaaabb", "ccccbb", "ccccdd", "ccccdd", "ccccdd", "ccccee", "ffggee"],
		"key": {"a": "HEAD", "b": "MAP", "c": "LEAD", "d": "SIDE", "e": "BRF", "f": "TEA", "g": "TEA"}},
	"F10": {"page": "front", "mirror": true, "map": ["aaaabb", "aaaabb", "ccccdd", "ccccdd", "ccccee", "ffgghh", "ffgghh", "ffgghh"],
		"key": {"a": "HEAD", "b": "BRF:first", "c": "LEAD-T", "d": "BRF", "e": "TEA", "f": "SIDE", "g": "SIDE", "h": "SIDE"}},
	"F11": {"page": "front", "mirror": true, "map": ["aaaabb", "aaaabb", "ccccbb", "ccccdd", "ccccdd", "ccccdd", "ccccee", "ffggee"],
		"key": {"a": "HEAD", "b": "MKT", "c": "LEAD", "d": "NUM:multiples", "e": "BRF", "f": "TEA", "g": "TEA"}},
}
const INSIDES := {
	"I1": {"page": "inside", "map": ["aabbcc", "aabbcc", "aabbcc", "aaddee", "ffddee", "ffddee", "ffddgg", "hhiigg", "hhiijj"],
		"key": {"a": "SEC", "b": "SIDE", "c": "LIST:section", "d": "SEC", "e": "SIDE", "f": "SIDE", "g": "PHO", "h": "BRF:first", "i": "BRF", "j": "COR"}},
	"I2": {"page": "inside", "map": ["aaaabb", "aaaabb", "aaaabb", "aaaacc", "aaaacc", "ddeeff", "ddeeff", "ddeeff", "ddeeff"],
		"key": {"a": "INL", "b": "SIDE", "c": "BRF", "d": "SEC", "e": "SEC", "f": "SEC"}},
	"I3": {"page": "inside", "map": ["aaaabb", "aaaabb", "aaaabb", "aaaacc", "aaaacc", "ddddcc", "ddddee", "ffffee", "ffffgg"],
		"key": {"a": "INL", "b": "LIST:blotter", "c": "LIST:record", "d": "STY", "e": "BRF", "f": "STY", "g": "COR"}},
	"I4": {"page": "inside", "map": ["aaaabb", "aaaabb", "aaaabb", "ccddee", "ccddee", "ffffee", "ffffgg", "hhhhgg", "hhhhgg"],
		"key": {"a": "TAB", "b": "LIST:block", "c": "CHT", "d": "CHT", "e": "LIST:results", "f": "STY", "g": "LET", "h": "STY"}},
	"I5": {"page": "inside", "map": ["aabbcc", "aabbcc", "aabbcc", "ddeeff", "ddeeff", "ddeeff", "gghhii", "gghhii", "gghhii"],
		"key": {"a": "SIDE", "b": "SIDE", "c": "SIDE", "d": "SIDE", "e": "SIDE", "f": "SIDE", "g": "SIDE", "h": "SIDE", "i": "SIDE"}},
	"I5W": {"page": "inside", "map": ["aaaaaa", "aaaaaa", "aaaaaa", "aaaaaa", "bbccdd", "bbccdd", "bbccdd", "eeeeee", "eeeeee"],
		"key": {"a": "TBL", "b": "SIDE", "c": "SIDE", "d": "SIDE", "e": "STRIP:around"}},
	"I6": {"page": "inside", "map": ["aabbcc", "aabbcc", "dddddd", "dddddd", "dddddd", "dddddd", "dddddd", "dddddd", "dddddd"],
		"key": {"a": "ADV", "b": "ADV", "c": "ADV", "d": "ADS"}},
	"I7": {"page": "inside", "map": ["aabbcc", "aabbcc", "aabbcc", "aabbcc", "ddeeff", "ddeeff", "gggggg", "gggggg", "gggggg"],
		"key": {"a": "LTR", "b": "LTR", "c": "STM", "d": "ADV", "e": "ADV", "f": "ADV", "g": "ADS"}},
	"I8": {"page": "inside", "map": ["aaaaaa", "aaaaaa", "bbbbbb", "bbbbbb", "ccddee", "ccddee", "ffgghh", "ffgghh", "ffgghh"],
		"key": {"a": "WXB", "b": "STRIP:around", "c": "PUZ", "d": "ALM", "e": "OVH", "f": "LIST:onthisday", "g": "NUM:day", "h": "JOB"}},
	"I9": {"page": "inside", "map": ["aaaabb", "aaaabb", "aaaabb", "aaaacc", "aaaacc", "aaaacc", "aaaadd", "eeeedd", "eeeeff"],
		"key": {"a": "FEA", "b": "SBX:numbers", "c": "MAP", "d": "PHO", "e": "STY", "f": "IDX"}},
}
## Which inside grids a page may use (6.5), first choice first.
const PLAN := {"police": ["I3", "I1", "I2"], "city": ["I1", "I2", "I9", "I5"], "markets": ["I4", "I1"], "news": ["I1", "I2"],
	"readers": ["I7"], "classifieds": ["I6"], "back": ["I8"]}
## The front layouts each banner class allows, with their base weights (6.8 rule 3).
const CLASS_FRONTS := {
	"A": {"F1": 4, "F2": 3, "F6": 2, "F8": 2},
	"B": {"F1": 3, "F2": 3, "F3": 3, "F4": 2, "F9": 2},
	"C": {"F3": 3, "F9": 3, "F4": 3, "F10": 2, "F2": 1},
	"D": {"F10": 3, "F3": 3, "F9": 2, "F4": 2},
	"E": {"F10": 3, "F3": 3, "F5": 1},
}
const MARKET_FRONTS := {"F11": 4, "F10": 2, "F3": 1}
const JUMPS := {"A": [4, 3], "B": [4, 2], "C": [2, 3]}
const JUMP_SIZES := [[4, 3], [4, 2], [2, 3]]   # a jump block's sizes, biggest first: a page without a host for the
                                               # class's own size takes the next smaller one


func setup(_hood, _net) -> void:
	pass


# ------------------------------------------------------------------ geometry

## A block's rectangle on its page, pixels.
static func rect_of(page_kind: String, col: int, row: int, w: int, h: int) -> Rect2:
	var top: float = float(TOPS.get(page_kind, 114.0))
	return Rect2(MARGIN + col * STEP_X, top + row * STEP_Y, w * STEP_X - GUT, h * STEP_Y - GUT)


static func grid_of(key: String) -> Dictionary:
	if FRONTS.has(key):
		return FRONTS[key]
	return INSIDES.get(key, {})


## The blocks of a map: [{kind, var, col, row, w, h, letter}], in reading order (top to bottom, left to right), or []
## when a letter's cells are not one rectangle.
static func blocks_of(map: Array, key: Dictionary, mirror := false) -> Array:
	var seen := {}
	var out: Array = []
	for r in map.size():
		var line := String(map[r])
		if mirror:
			line = line.reverse()
		for c in line.length():
			var letter := line[c]
			if seen.has(letter):
				continue
			seen[letter] = true
			var w := 0
			while c + w < line.length() and line[c + w] == letter:
				w += 1
			var h := 0
			while r + h < map.size() and _row_of(map, r + h, mirror)[c] == letter:
				h += 1
			var spec := String(key.get(letter, "?"))
			var bits := spec.split(":")
			out.append({"kind": bits[0], "var": bits[1] if bits.size() > 1 else "", "col": c, "row": r, "w": w, "h": h,
				"letter": letter})
	return out


static func _row_of(map: Array, r: int, mirror: bool) -> String:
	var line := String(map[r])
	return line.reverse() if mirror else line


## What is wrong with a tiling: cells covered twice or not at all, a block outside the grid, a kind not in the
## catalogue or in a size it does not come in. Empty: an exact cover.
static func cover_problems(blocks: Array, cols: int, rows: int) -> PackedStringArray:
	var bad := PackedStringArray()
	var cells := {}
	for b: Dictionary in blocks:
		var kind := String(b.get("kind", ""))
		var col := int(b.get("col", -1))
		var row := int(b.get("row", -1))
		var w := int(b.get("w", 0))
		var h := int(b.get("h", 0))
		if not KINDS.has(kind):
			bad.append("unknown kind %s" % kind)
		elif not size_ok(kind, w, h):
			bad.append("%s is never %d by %d" % [kind, w, h])
		if col < 0 or row < 0 or w < 1 or h < 1 or col + w > cols or row + h > rows:
			bad.append("%s at %d,%d is off the grid" % [kind, col, row])
			continue
		for x in range(col, col + w):
			for y in range(row, row + h):
				var k := "%d,%d" % [x, y]
				if cells.has(k):
					bad.append("cell %s twice (%s and %s)" % [k, cells[k], kind])
				cells[k] = kind
	for x in cols:
		for y in rows:
			if not cells.has("%d,%d" % [x, y]):
				bad.append("cell %d,%d empty" % [x, y])
	return bad


static func size_ok(kind: String, w: int, h: int) -> bool:
	if kind == "ADS":
		return w in [2, 4, 6] and h >= 1
	for s: Array in KINDS[kind]["sizes"]:
		if int(s[0]) == w and int(s[1]) == h:
			return true
	return false


# ------------------------------------------------------------------ the width table and lines

static var _widths := {}    # "t:21" -> {character: advance}, made from the game's own fonts on first use
static var _words := {}     # "t:21" -> {word: width}, so a word is measured once per font and size
const WORDS_CACHED := 20000  # the word cache is emptied past this many words in one table


static func font_of(title: bool) -> Font:
	return UITheme.font_title() if title else UITheme.font_body()


## Line height for a size: heads 1.1 times, everything else 1.23 times (6.3).
static func pitch(text_size: int, title: bool) -> float:
	return text_size * (1.1 if title else 1.23)


static func _table(text_size: int, title: bool) -> Dictionary:
	var key := ("t%d" if title else "b%d") % text_size
	var table: Variant = _widths.get(key)
	if table == null:
		table = {}
		_widths[key] = table
	return table


static func advance(ch: String, text_size: int, title: bool) -> float:
	return _advance_in(_table(text_size, title), ch, text_size, title)


static func _advance_in(table: Dictionary, ch: String, text_size: int, title: bool) -> float:
	var known: Variant = table.get(ch)
	if known != null:
		return float(known)
	var w := 0.0
	var font := font_of(title)
	if font != null:
		w = font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
	if w <= 0.0:
		w = text_size * (0.28 if ch == " " else 0.51)   # no font: the design's own count (6.3)
	table[ch] = w
	return w


static func width_of(text: String, text_size: int, title: bool) -> float:
	var table := _table(text_size, title)
	var w := 0.0
	for i in text.length():
		w += _advance_in(table, text[i], text_size, title)
	return w


## One word's width, measured once per font and size.
static func word_width(word: String, text_size: int, title: bool) -> float:
	var key := ("t%d" if title else "b%d") % text_size
	var cache: Variant = _words.get(key)
	if cache == null or (cache as Dictionary).size() > WORDS_CACHED:
		cache = {}
		_words[key] = cache
	var known: Variant = (cache as Dictionary).get(word)
	if known != null:
		return float(known)
	var w := width_of(word, text_size, title)
	(cache as Dictionary)[word] = w
	return w


## The text broken into lines no wider than `width`, as the sheet draws them. A word wider than the line is broken.
## Each word is measured once (word_width) and the line's width is kept as it grows, so a text costs its word count.
static func wrap_text(text: String, width: float, text_size: int, title: bool) -> PackedStringArray:
	var out := PackedStringArray()
	var room := width * 0.98   # the drawn line is shaped: a little room for kerning
	var space := advance(" ", text_size, title)
	for para: String in text.split("\n"):
		var line := ""
		var line_w := 0.0
		for word: String in para.split(" ", false):
			var w := word_width(word, text_size, title)
			if line == "" and w <= room:
				line = word
				line_w = w
				continue
			if line != "" and line_w + space + w <= room:
				line += " " + word
				line_w += space + w
				continue
			if line != "":
				out.append(line)
			line = word
			line_w = w
			if w > room:   # a word wider than the line: broken where it no longer fits
				var table := _table(text_size, title)
				var piece := ""
				var piece_w := 0.0
				for i in word.length():
					var cw := _advance_in(table, word[i], text_size, title)
					if piece != "" and piece_w + cw > room:
						out.append(piece)
						piece = ""
						piece_w = 0.0
					piece += word[i]
					piece_w += cw
				line = piece
				line_w = piece_w
		if line != "" or para == "":
			out.append(line)
	return out


## A head at its block's size, shrunk two pixels at a time down to HEAD_MIN until it takes no more than `lines`.
## {size, lines, over: it does not fit even then}.
static func fit_head(text: String, width: float, text_size: int, lines: int) -> Dictionary:
	var s := text_size
	var got := wrap_text(text, width, s, true)
	while got.size() > lines and s > HEAD_MIN:
		s = maxi(HEAD_MIN, s - 2)
		got = wrap_text(text, width, s, true)
	return {"size": s, "lines": got, "over": got.size() > lines}


## The sentences of a body: [sentence], a sentence ends at ". ", "! " or "? ".
static var _sentences := {}   # body text -> its sentences, so a story is cut once however often it is measured


static func sentences(body: Variant) -> PackedStringArray:
	var pieces: Array = body if body is Array else [str(body)]
	var whole := "\n".join(PackedStringArray(pieces.map(func(x: Variant) -> String: return str(x))))
	var known: Variant = _sentences.get(whole)
	if known != null:
		return known
	if _sentences.size() > 500:
		_sentences.clear()
	var out := PackedStringArray()
	for part: Variant in pieces:
		var text := str(part).strip_edges()
		var start := 0
		for i in text.length():
			var ch := text[i]
			if (ch == "." or ch == "!" or ch == "?") and (i == text.length() - 1 or text[i + 1] == " "):
				var s := text.substr(start, i + 1 - start).strip_edges()
				if s != "":
					out.append(s)
				start = i + 1
		var rest := text.substr(start).strip_edges()
		if rest != "":
			out.append(rest)
	_sentences[whole] = out
	return out


static func words_in(text: String) -> int:
	return text.split(" ", false).size()


# ------------------------------------------------------------------ inside a block (6.3 "how a story block is cut")

## The parts of a block, in block pixels: [{p, r: Rect2, size, t: title font, lines, cols, caps, soft, align}].
## opts: cls (banner class), deck (the story has a standfirst), first (the IN BRIEF title), var.
## The writer counts lines with it and the sheet draws with it, so both agree.
static func parts(kind: String, w: int, h: int, opts: Dictionary = {}) -> Array:
	var W := w * STEP_X - GUT
	var H := h * STEP_Y - GUT
	var out: Array = []
	var cls := String(opts.get("cls", "C"))
	var deck := bool(opts.get("deck", false))
	match kind:
		"BAN":
			var hs: int = 96 if cls == "A" else 78
			_kicker(out, W)
			_part(out, "head", Rect2(0, 29, W, hs * 1.1 * 2 + 2), hs, true, {"lines": 2})
		"HEAD":
			var hs: int = CLASS_SIZE.get(cls, 64) if cls != "A" else 78
			var hl: int = CLASS_LINES.get(cls, 3) if cls != "A" else 2
			_kicker(out, W)
			_part(out, "head", Rect2(0, 29, W, hs * 1.1 * hl + 2), hs, true, {"lines": hl})
		"LEAD", "LEAD-S":
			var tall := 2 if kind == "LEAD" else 3
			_photo(out, Rect2(0, 0, W, tall * STEP_Y - GUT))
			_story_foot(out, tall * STEP_Y, W, H, 2 if kind == "LEAD" and deck else (1 if deck else 0), 2, 21)
		"LEAD-T":
			_story_foot(out, 0.0, W, H, 2 if deck else 0, 2, 21)
		"SPL":
			_kicker(out, W)
			var hs: int = 64 if String(opts.get("var", "")) != "partner" or bool(opts.get("even", false)) else 54
			_part(out, "head", Rect2(0, 29, W, hs * 1.1 * 3 + 2), hs, true, {"lines": 3})
			_photo(out, Rect2(0, 2 * STEP_Y, W, 2 * STEP_Y - GUT))
			_story_foot(out, 4 * STEP_Y, W, H, 0, 1, 23)
		"SPLASH":
			_part(out, "head", Rect2(0, 0, W, 150 * 1.1 * 2), 150, true, {"lines": 2, "caps": true})
			_part(out, "deck", Rect2(0, 338, W, 37), 33, true, {"lines": 1})
			_part(out, "strap", Rect2(0, 384, W, 25), 20, false, {"caps": true})
			_part(out, "also", Rect2(0, 414, W, 25), 20, false, {"caps": true, "soft": true})
		"QHD":
			_part(out, "head", Rect2(0, 2, W, 60), 54, true, {"lines": 1, "align": 1})
			_part(out, "line", Rect2(0, 68, W, 31), 25, false, {"lines": 1, "align": 1, "soft": true})
		"CVR":
			var left := 4 * STEP_X - GUT
			_kicker(out, left)
			_part(out, "head", Rect2(0, 29, left, 78 * 1.1 * 2 + 2), 78, true, {"lines": 2})
			_part(out, "deck", Rect2(0, 204, left, 62), 25, false, {"lines": 2})
			_part(out, "by", Rect2(0, 270, left, 25), 20, false, {"caps": true, "soft": true})
			_part(out, "figure", Rect2(4 * STEP_X, 30, W - 4 * STEP_X, 155), 140, true, {"lines": 1})
			_part(out, "caption", Rect2(4 * STEP_X, 192, W - 4 * STEP_X, 50), 20, false, {"lines": 2})
		"SEC":
			_kicker(out, W)
			var y := _part(out, "head", Rect2(0, 29, W, 28 * 1.1 * 3 + 2), 28, true, {"lines": 3})
			y = _part(out, "by", Rect2(0, y + 4, W, 25), 20, false, {"caps": true, "soft": true})
			_part(out, "body", Rect2(0, y + 10, W, H - y - 10), 21, false)
		"SEC-P":
			_kicker(out, W)
			_part(out, "head", Rect2(0, 27, W, 33 * 1.1 * 2 + 2), 33, true, {"lines": 2})
			var half := 2 * STEP_X - GUT
			_photo(out, Rect2(0, STEP_Y, half, 2 * STEP_Y - GUT))
			_part(out, "body", Rect2(2 * STEP_X, STEP_Y, half, 2 * STEP_Y - GUT), 21, false)
		"SIDE":
			_kicker(out, W)
			var y := _part(out, "head", Rect2(0, 29, W, 28 * 1.1 * 2 + 2), 28, true, {"lines": 2})
			_part(out, "body", Rect2(0, y + 10, W, H - y - 10), 21, false)
		"INL":
			_kicker(out, W)
			_part(out, "head", Rect2(0, 27, W, 38 * 1.1 * 2 + 1), 38, true, {"lines": 2})
			_photo(out, Rect2(0, STEP_Y, W, 2 * STEP_Y - GUT))
			_story_foot(out, 3 * STEP_Y, W, H, 1 if deck else 0, 2, 21)
		"STY":
			_kicker(out, W)
			var y := _part(out, "head", Rect2(0, 27, W, 33 * 1.1 + 1), 33, true, {"lines": 1})
			_part(out, "body", Rect2(0, y + 10, W, H - y - 10), 21, false, {"cols": 2})
		"FEA":
			_kicker(out, W)
			_part(out, "head", Rect2(0, 26, W, 48 * 1.1 + 1), 48, true, {"lines": 1})
			_part(out, "deck", Rect2(0, 81, W, 31), 25, false, {"lines": 1})
			_photo(out, Rect2(0, STEP_Y, W, 2 * STEP_Y - GUT))
			_part(out, "figure", Rect2(0, 3 * STEP_Y, W, 80), 72, true, {"lines": 1})
			_part(out, "caption", Rect2(0, 3 * STEP_Y + 82, W, 25), 20, false, {"lines": 1})
			_story_foot(out, 4 * STEP_Y, W, H, 0, 2, 21)
		"BRF":
			var top := 0.0
			if bool(opts.get("first", false)):
				_part(out, "title", Rect2(0, 0, W, 34), 24, true, {"caps": true, "soft": true, "lines": 1})
				top = 40.0
			_part(out, "body", Rect2(0, top, W, H - top), 21, false, {"runin": true})
		"TEA":
			_kicker(out, W)
			_part(out, "head", Rect2(0, 27, W, 31), 28, true, {"lines": 1})
			_part(out, "page", Rect2(0, 62, W, 23), 18, false, {"soft": true})
		"TEA2":
			_kicker(out, W)
			var y := _part(out, "head", Rect2(0, 27, W, 28 * 1.1 * 2 + 2), 28, true, {"lines": 2})
			y = _part(out, "body", Rect2(0, y + 6, W, 104), 21, false, {"lines": 4})
			_part(out, "page", Rect2(0, y + 6, W, 23), 18, false, {"soft": true})
		"JMP":
			_part(out, "head", Rect2(0, 0, W, 31), 28, true, {"lines": 1})
			_part(out, "from", Rect2(0, 33, W, 23), 18, false, {"soft": true})
			_part(out, "body", Rect2(0, 65, W, H - 65), 21, false, {"cols": 2 if w >= 4 else 1})
		"STRIP":
			for i in 3:
				var x := i * 2 * STEP_X
				_photo(out, Rect2(x, 0, 2 * STEP_X - GUT, 196), Rect2(x, 204, 2 * STEP_X - GUT, 45), 2)
		"PHO":
			_photo(out, Rect2(0, 0, W, 196), Rect2(0, 204, W, 45), 2)
		"PHO-L":
			_photo(out, Rect2(0, 0, W, 334), Rect2(0, 342, W, 45), 2)
		"NUM":
			_box_title(out, W)
			_part(out, "chart", Rect2(0, 40, W, 170), 18, false)
			_part(out, "rows", Rect2(0, 216, W, 78), 21, false, {"lines": 3})
			_part(out, "caption", Rect2(0, 300, W, 23), 18, false, {"soft": true, "lines": 1})
		"MKT":
			_box_title(out, W)
			_part(out, "rows", Rect2(0, 40, W, 130), 21, false, {"lines": 5})
			_part(out, "chart", Rect2(0, 175, W, 130), 18, false)
			_part(out, "caption", Rect2(0, 311, W, 23), 18, false, {"soft": true, "lines": 1})
		"TAB":
			_box_title(out, W)
			_part(out, "table", Rect2(0, 40, W, 27.06 * 9), 22, false, {"lines": 9})
			_part(out, "caption", Rect2(0, 290, W, 23), 18, false, {"soft": true, "lines": 1})
		"CHT":
			_box_title(out, W)
			_part(out, "chart", Rect2(0, 40, W, 150), 18, false)
			_part(out, "caption", Rect2(0, 196, W, 23), 18, false, {"soft": true, "lines": 1})
		"WX":
			_box_title(out, W)
			_part(out, "lines", Rect2(0, 40, W, 130), 21, false, {"lines": 5})
			_part(out, "squares", Rect2(0, 175, W, 58), 18, false)
		"WXB":
			var left := 4 * STEP_X - GUT
			_box_title(out, left)
			_part(out, "lines", Rect2(0, 40, left, 181), 21, false, {"lines": 7})
			_part(out, "squares", Rect2(4 * STEP_X, 40, W - 4 * STEP_X, 58), 18, false)
			_part(out, "caption", Rect2(4 * STEP_X, 104, W - 4 * STEP_X, 45), 18, false, {"soft": true, "lines": 2})
		"LET":
			_box_title(out, W)
			var n := 3 if h == 2 else 6
			_part(out, "lines", Rect2(0, 40, W, 24.6 * 2 * n), 20, false, {"lines": 2 * n})
			_part(out, "caption", Rect2(0, 40 + 24.6 * 2 * n + 8, W, 23), 18, false, {"soft": true, "lines": 1})
		"JOB":
			_box_title(out, W)
			_part(out, "rows", Rect2(0, 40, W, 285), 21, false, {"lines": 11})
			_part(out, "caption", Rect2(0, 330, W, 23), 18, false, {"soft": true, "lines": 1})
		"LIST", "SBX":
			_box_title(out, W)
			_part(out, "lines", Rect2(0, 40, W, H - 40), 21, false, {"lines": 12})
		"MAP":
			_part(out, "map", Rect2(0, 0, W, 300), 18, false)
			_part(out, "key", Rect2(0, 306, W, 67), 18, false, {"soft": true, "lines": 3})
		"FIG":
			_part(out, "figure", Rect2(0, 0, W, 155), 140, true, {"lines": 1, "align": 1})
			_part(out, "caption", Rect2(0, 160, W, 50), 20, false, {"lines": 2, "align": 1})
		"TBL":
			_box_title(out, W)
			_part(out, "table", Rect2(0, 40, W, 24.6 * 19), 20, false, {"lines": 19})
		"WNUM":
			for i in 6:
				_part(out, "cell_figure", Rect2(i * STEP_X, 0, STEP_X - GUT, 49), 44, true, {"lines": 1, "cell": i})
				_part(out, "cell_caption", Rect2(i * STEP_X, 52, STEP_X - GUT, 45), 18, false, {"lines": 2, "cell": i})
		"ADS":
			for cx in int(w / 2.0):
				for cy in h:
					var at := Vector2(cx * 2 * STEP_X, cy * STEP_Y)
					_part(out, "cell_label", Rect2(at.x, at.y, 2 * STEP_X - GUT, 25), 20, false, {"caps": true, "cell": cx * h + cy})
					_part(out, "cell_lines", Rect2(at.x, at.y + 26, 2 * STEP_X - GUT, 74), 20, false, {"lines": 3, "cell": cx * h + cy})
		"ADV":
			_part(out, "label", Rect2(6, 6, W - 12, 25), 20, false, {"caps": true, "soft": true})
			_part(out, "head", Rect2(6, 32, W - 12, 31), 28, true, {"lines": 1})
			_part(out, "body", Rect2(6, 66, W - 12, 156), 21, false, {"lines": 6})
			_part(out, "by", Rect2(6, 223, W - 12, 25), 20, false, {"soft": true})
		"LTR", "STM":
			_part(out, "label", Rect2(0, 0, W, 25), 20, false, {"caps": true, "soft": true})
			_part(out, "head", Rect2(0, 27, W, 62), 28, true, {"lines": 2})
			_part(out, "body", Rect2(0, 94, W, 362), 21, false, {"lines": 14})
			_part(out, "by", Rect2(0, 458, W, 25), 20, false, {"soft": true})
			_part(out, "house", Rect2(0, 490, W, 23), 18, false, {"soft": true, "lines": 1})
		"IDX":
			_part(out, "title", Rect2(0, 0, W, 23), 20, true, {"caps": true, "soft": true, "lines": 1})
			_part(out, "lines", Rect2(0, 26, W, 74), 20, false, {"lines": 3})
		"PUZ":
			_box_title(out, W)
			_part(out, "lines", Rect2(0, 40, W, 156), 21, false, {"lines": 6})
			_part(out, "caption", Rect2(0, 200, W, 45), 18, false, {"soft": true, "lines": 2})
		"ALM", "OVH":
			_box_title(out, W)
			_part(out, "lines", Rect2(0, 40, W, H - 40), 21, false)
		"COR":
			_box_title(out, W)
			var top := 36.0 if h == 1 else 40.0
			_part(out, "lines", Rect2(0, top, W, H - top), 21, false)
		"HAD":
			_part(out, "lines", Rect2(8, 8, W - 16, H - 16), 21, false)
	return out


static func _part(out: Array, p: String, r: Rect2, text_size: int, title: bool, more: Dictionary = {}) -> float:
	var row := {"p": p, "r": r, "size": text_size, "t": title, "cols": 1, "caps": false, "soft": false, "align": 0,
		"lines": maxi(1, int(floor((r.size.y + 0.5) / pitch(text_size, title))))}
	row.merge(more, true)
	if int(row["cols"]) > 1 and not more.has("lines"):
		row["lines"] = maxi(1, int(floor((r.size.y + 0.5) / pitch(text_size, title))))
	out.append(row)
	return r.end.y


static func _kicker(out: Array, width: float) -> void:
	_part(out, "kicker", Rect2(0, 0, width, 25), 20, false, {"caps": true, "soft": true, "lines": 1})


static func _box_title(out: Array, width: float) -> void:
	_part(out, "title", Rect2(0, 0, width, 34), 24, true, {"caps": true, "soft": true, "lines": 1})


static func _photo(out: Array, r: Rect2, cap := Rect2(), cap_lines := 1) -> void:
	var image := r
	if cap.size.y <= 0.0:   # the caption sits in the last 24 px of the photo's rows (6.3)
		image = Rect2(r.position, Vector2(r.size.x, r.size.y - 24.0))
		cap = Rect2(r.position.x, r.end.y - 22.0, r.size.x, 23.0)
	out.append({"p": "photo", "r": image, "size": 18, "t": false, "cols": 1, "caps": false, "soft": false, "align": 0, "lines": 0})
	_part(out, "caption", cap, 18, false, {"soft": true, "lines": cap_lines})


## Deck, desk byline and body under a photo or at the top of a lead.
static func _story_foot(out: Array, y: float, W: float, H: float, deck_lines: int, cols: int, body_size: int) -> void:
	if deck_lines > 0:
		y = _part(out, "deck", Rect2(0, y, W, 30.75 * deck_lines + 1), 25, false, {"lines": deck_lines}) + 4.0
	y = _part(out, "by", Rect2(0, y, W, 25), 20, false, {"caps": true, "soft": true})
	_part(out, "body", Rect2(0, y + 10.0, W, H - y - 10.0), body_size, false, {"cols": cols})


static func part_of(list: Array, p: String) -> Dictionary:
	for row: Dictionary in list:
		if String(row["p"]) == p:
			return row
	return {}


## One sub column's width of a body part.
static func col_width(part: Dictionary) -> float:
	var cols := maxi(1, int(part.get("cols", 1)))
	return ((part["r"] as Rect2).size.x - GUT * (cols - 1)) / cols


## Lines a body part holds in all its sub columns.
static func capacity(part: Dictionary) -> int:
	return int(part.get("lines", 0)) * maxi(1, int(part.get("cols", 1)))


## The lines a story's body takes in a body part: the run-in head first (BRF), then the sentences [from, to).
static func body_lines(article: Dictionary, part: Dictionary, from: int, to: int) -> PackedStringArray:
	var text := " ".join(sentences(article.get("body", [])).slice(from, to))
	var out := PackedStringArray()
	if bool(part.get("runin", false)):
		out.append_array(wrap_text(String(article.get("head", "")), col_width(part), int(part["size"]), true))
	out.append_array(wrap_text(text, col_width(part), int(part["size"]), false))
	return out


# ------------------------------------------------------------------ the layout pick and its windows (6.8)

## m: {weekly, special, quiet, market, cls, late, second (score of a tier 1 second story, 0 none), districts, count,
## record, numbers, short, chart}. looks: [{n, front, bits}] newest last. Returns {front, bits}.
static func pick_front(m: Dictionary, looks: Array, n: int) -> Dictionary:
	var weights := front_weights(m)
	var key := ""
	if bool(m.get("special_of", false)):   # herald_specials (row 15): a special edition takes F6, also as the paper of the city week
		key = "F6"
	elif bool(m.get("weekly", false)):
		key = "F7"
	elif bool(m.get("special", false)):
		key = "F6"
	else:
		weights = windowed(weights, looks)
		key = seeded_pick(weights, "%d front.template" % n)
	if key == "":
		key = "F10"
	var bits := pick_bits(key, String(m.get("cls", "C")), n)
	var last: Dictionary = looks.back() if not looks.is_empty() and looks.back() is Dictionary else {}
	if String(last.get("front", "")) == key and last.get("bits") is Dictionary and _same_bits(last["bits"], bits):
		bits["rule"] = "double" if String(bits["rule"]) == "heavy" else "heavy"   # the same look never two days running
	return {"front": key, "bits": bits}


## The eligible front layouts with their weights after the material rules (6.8 rules 2 to 4).
static func front_weights(m: Dictionary) -> Dictionary:
	var out := {}
	if bool(m.get("quiet", false)):
		return {"F5": 1}
	if bool(m.get("market", false)):
		out = MARKET_FRONTS.duplicate()
	else:
		out = (CLASS_FRONTS.get(String(m.get("cls", "E")), CLASS_FRONTS["E"]) as Dictionary).duplicate()
	var cls := String(m.get("cls", "E"))
	var second := int(m.get("second", 0))
	if out.has("F2") and second < (70 if cls == "A" else 60):
		out.erase("F2")
	if out.has("F6") and not bool(m.get("late", false)):
		out.erase("F6")
	if out.has("F8") and (not bool(m.get("short", false)) or cls != "A"):
		out.erase("F8")
	if out.has("F9"):
		var d := int(m.get("districts", 0))
		if d < 1:
			out.erase("F9")
		elif d >= 2:
			out["F9"] = float(out["F9"]) + 2
	if out.has("F4"):
		if int(m.get("count", 0)) < 4 and not bool(m.get("record", false)):
			out.erase("F4")
		elif bool(m.get("record", false)):
			out["F4"] = float(out["F4"]) + 2
	if out.has("F3") and bool(m.get("numbers", false)):
		out["F3"] = float(out["F3"]) + 1
	if out.has("F5") and not bool(m.get("quiet", false)) and int(m.get("tier", 1)) == 1:
		out.erase("F5")   # a player's story never gets the quiet front
	for key: String in out.keys():
		if int(m.get("stories", 99)) < front_story_blocks(key):
			out[key] = float(out[key]) / 2.0   # its empty story blocks would only become fillers
	if out.is_empty():
		out = {"F10": 1}
	return out


## Story blocks a front has besides the lead package.
static var _story_blocks := {}   # front -> its story blocks, counted once


static func front_story_blocks(key: String) -> int:
	if _story_blocks.has(key):
		return int(_story_blocks[key])
	var count := 0
	var grid: Dictionary = FRONTS.get(key, {})
	for b: Dictionary in blocks_of(grid.get("map", []), grid.get("key", {})):
		if String(b["kind"]) in ["SEC", "SIDE", "BRF", "SPL"]:
			count += 1
	_story_blocks[key] = count
	return count


## 6.8 rule 5: used in the last 3 fronts: out (if none is left, the one used longest ago); in the last 7: half weight.
## F8: not in the last 4, never two days running.
static func windowed(weights: Dictionary, looks: Array) -> Dictionary:
	var out := weights.duplicate()
	var recent: Array = []
	for look: Variant in looks:
		if look is Dictionary:
			recent.append(String((look as Dictionary).get("front", "")))
	var last3 := recent.slice(maxi(0, recent.size() - 3))
	var last4 := recent.slice(maxi(0, recent.size() - 4))
	var last7 := recent.slice(maxi(0, recent.size() - 7))
	for key: String in out.keys():
		if last3.has(key) or (key == "F8" and last4.has(key)):
			out.erase(key)
		elif last7.has(key):
			out[key] = float(out[key]) / 2.0
	if out.is_empty() and not weights.is_empty():
		# none is left: the one used longest ago. With four fronts and F8 among them the window of 3 and F8's window of
		# 4 cannot both hold; the window of 3 wins and F8 may come back after 3 papers.
		var oldest := ""
		var at := 1000000
		for key: String in weights:
			var i := recent.rfind(key)
			if i < at:
				at = i
				oldest = key
		if oldest != "":
			out[oldest] = 1
	return out


static func seeded_pick(weights: Dictionary, seed_text: String) -> String:
	var keys: Array = weights.keys()
	keys.sort()
	var total := 0.0
	for key: String in keys:
		total += maxf(0.0, float(weights[key]))
	if total <= 0.0:
		return keys[0] if not keys.is_empty() else ""
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_text.hash()
	var at := rng.randf() * total
	for key: String in keys:
		at -= maxf(0.0, float(weights[key]))
		if at < 0.0:
			return key
	return keys.back()


## The four variant bits (6.8 rule 7), each seeded on its own.
static func pick_bits(key: String, cls: String, n: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d front.side" % n).hash()
	var side: bool = key in ["F1", "F3", "F9", "F10", "F11"] and cls != "A" and rng.randi_range(0, 2) == 0
	rng.seed = ("%d front.rule" % n).hash()
	var rule := "heavy" if rng.randi_range(0, 1) == 0 else "double"
	rng.seed = ("%d front.tint" % n).hash()
	var tint := rng.randi_range(0, 1) == 0
	rng.seed = ("%d front.ears" % n).hash()
	var ears := "framed" if rng.randi_range(0, 1) == 0 else "open"
	return {"side": side, "rule": rule, "tint": tint, "ears": ears}


static func _same_bits(a: Dictionary, b: Dictionary) -> bool:
	for k: String in ["side", "rule", "tint", "ears"]:
		if str(a.get(k, "")) != str(b.get(k, "")):
			return false
	return true


# ------------------------------------------------------------------ the writer: build the whole tiling

## Adds the block layout to `edition` (6.9) and returns the memory entries to keep: {look, day}. `mem`: {looks: [...],
## days: [...], closes: {company: [prices]}, inside: {section: grid}}. info: {ranks: {story: {score, home}},
## stories: {id: {family, district, times, arrests}}, price, photos_free}; the tester may add front and inside, a grid
## key to use instead of the pick.
static func build(edition: Dictionary, mem: Dictionary, info: Dictionary) -> Dictionary:
	var started := Time.get_ticks_msec()
	var until := started + int(info.get("budget_ms", BUILD_MS))
	var ctx := _context(edition, mem, info)
	_grid_take(ctx)   # herald_classifieds (row 14): the classifieds and the Small Ads leave the stories for their grid
	var m := _material(ctx)
	var pick := pick_front(m, mem.get("looks", []), int(edition.get("n", 0)))
	var forced := String(info.get("front", ""))   # the tester's own pick of a front (parts/selftest_heraldblocks.gd)
	if FRONTS.has(forced):
		pick = {"front": forced, "bits": pick_bits(forced, String(m["cls"]), int(edition.get("n", 0)))}
	ctx["bits"] = pick["bits"]
	var pages := _plan(ctx, String(pick["front"]))
	ctx["pages"] = pages
	# the pages are known: their numbers go into the index, the teasers and the jump lines
	_index_lines(ctx)
	_lead_package(ctx)
	for i in pages.size():
		_place_page(ctx, i)
		if Time.get_ticks_msec() > until:   # too slow: nothing is written into the edition, the paper stays plain
			return {"look": {}, "slow": true, "ms": Time.get_ticks_msec() - started}
	for i in pages.size():
		_fill_boxes(ctx, i)
		if Time.get_ticks_msec() > until:
			return {"look": {}, "slow": true, "ms": Time.get_ticks_msec() - started}
	var out_pages: Array = []
	var inside := {}
	for page: Dictionary in pages:
		var blocks: Array = []
		for b: Dictionary in page["blocks"]:
			var row := b.duplicate()
			row.erase("letter")
			blocks.append(row)
		out_pages.append({"grid": page["grid"], "kind": page["kind"], "secs": page["secs"], "blocks": blocks})
		for s: String in page["secs"]:
			if s != "front":
				inside[s] = page["grid"]
	edition["layout"] = {"front": pick["front"], "bits": pick["bits"], "inside": inside, "blocks": VERSION, "pages": out_pages}
	edition["lead"] = ctx["lead_info"]
	edition["boxes"] = ctx["boxes"]
	edition["fillers"] = ctx["fillers"]
	edition["art"] = ctx["art"]
	edition["index"] = ctx["index"]
	edition["ear"] = _ears(ctx, mem)
	return {"look": {"n": int(edition.get("n", 0)), "front": pick["front"], "bits": pick["bits"], "inside": inside,
		"ears": ctx["ear_keys"]}, "ms": Time.get_ticks_msec() - started}


static func _context(edition: Dictionary, mem: Dictionary, info: Dictionary) -> Dictionary:
	var arts: Array = []
	var sections: Array = edition.get("sections", [])
	var ranks: Dictionary = info.get("ranks", {})
	var stories: Dictionary = info.get("stories", {})
	for s in sections.size():
		var section: Dictionary = sections[s]
		var list: Array = section.get("articles", [])
		for i in list.size():
			var a: Dictionary = list[i]
			var id := String(a.get("story", ""))
			var rank: Dictionary = ranks.get(id, {})
			var story: Dictionary = stories.get(id, {})
			var family := family_of(id, story)
			arts.append({"ref": "a:%d:%d" % [s, i], "a": a, "id": id, "sec": String(section.get("id", "")),
				"title": String(section.get("title", "")), "score": int(rank.get("score", 100 if family in ["quiet", "first"] else 30)),
				"home": String(rank.get("home", section.get("id", ""))), "family": family,
				"tier": int(rank.get("tier", TIERS.get(family, 2))),   # herald_lead: the tier the writer gave (data/herald_lead.gd), else the table
				"district": String(story.get("district", "")), "times": int(story.get("times", 0)),
				"arrests": int(story.get("arrests", 0)), "page": 0, "placed": false})
	return {"ed": edition, "n": int(edition.get("n", 0)), "mem": mem, "info": info, "arts": arts, "boxes": [],
		"fillers": [], "art": {}, "index": [], "limits": {}, "photos": 0, "teased": {}, "house": 0, "ear_keys": []}


static func family_of(id: String, story: Dictionary) -> String:
	if story.has("family"):
		return String(story["family"])
	for sep: String in [":", "-"]:
		if id.contains(sep):
			var head := id.get_slice(sep, 0)
			return "letter" if head == "letter" else head
	return id


static func _front_arts(ctx: Dictionary) -> Array:
	return (ctx["arts"] as Array).filter(func(a: Dictionary) -> bool: return String(a["sec"]) == "front")


## What the pick looks at (6.8), and the lead object of 6.9.
static func _material(ctx: Dictionary) -> Dictionary:
	var ed: Dictionary = ctx["ed"]
	var front := _front_arts(ctx)
	var lead: Dictionary = front[0] if not front.is_empty() else {}
	var best := 0
	var tier_12 := false
	for a: Dictionary in ctx["arts"]:
		if String(a["sec"]) in DESK_SECTIONS:
			continue   # readers' pieces never lead and are no news
		if int(a["tier"]) in [1, 2]:
			tier_12 = true
		if int(a["tier"]) > 0:
			best = maxi(best, int(a["score"]))
	var tier := int(lead.get("tier", 0))
	var score := int(lead.get("score", 0))
	var cls := class_of(score, tier)
	var quiet: bool = bool(ed.get("quiet", false)) or lead.is_empty() or tier == 0 or (not tier_12 and best <= 35)
	var second := 0
	if front.size() > 1 and int(front[1]["tier"]) == 1:
		second = int(front[1]["score"])
	ctx["lead"] = lead
	ctx["cls"] = cls
	ctx["lead_info"] = {} if lead.is_empty() else {"id": lead["id"], "family": lead["family"], "tier": tier, "class": cls,
		"player": tier == 1, "late": false}
	var days: Array = (ctx["mem"] as Dictionary).get("days", [])
	var stories := 0
	for a: Dictionary in front:
		stories += 1
	return {"weekly": bool(ed.get("weekly", false)) or String(ed.get("every", "")) == "week",
		"special": String(ed.get("special", "")) != "", "quiet": quiet, "market": tier == 3, "cls": cls, "tier": tier,
		"special_of": String(ed.get("special_of", "")) != "",   # herald_specials (row 15)
		"late": false, "second": second, "districts": 1 if String(lead.get("district", "")) != "" else 0,
		"count": int(lead.get("times", 0)), "record": false, "numbers": not (ed.get("figures", []) as Array).is_empty(),
		"short": String((lead.get("a", {}) as Dictionary).get("short", "")) != "", "chart": days.size() >= 3,
		"stories": stories - 1}


## The banner class (4.1.3): 85 and up A, 70 B, 55 C, 40 D, else E; a market lead at most C.
static func class_of(score: int, tier: int) -> String:
	var cls := "E"
	if score >= 85:
		cls = "A"
	elif score >= 70:
		cls = "B"
	elif score >= 55:
		cls = "C"
	elif score >= 40:
		cls = "D"
	if tier == 3 and cls in ["A", "B"]:
		cls = "C"
	return cls


## The pages: the front, the news pages (two thin sections share one), the readers' pages, the back. Grids chosen.
static func _plan(ctx: Dictionary, front: String) -> Array:
	var ed: Dictionary = ctx["ed"]
	var grid: Dictionary = FRONTS[front]
	var mirror: bool = bool((ctx["bits"] as Dictionary).get("side", false)) and bool(grid.get("mirror", false))
	var pages: Array = [{"grid": front, "kind": String(grid["page"]), "secs": ["front"], "home": "front",
		"blocks": blocks_of(grid["map"], grid["key"], mirror)}]
	var news: Array = []
	var readers := false
	for section: Dictionary in ed.get("sections", []):
		var id := String(section.get("id", ""))
		if id == "front" or (section.get("articles", []) as Array).is_empty() or (ctx.has("grid") and id in GRID_SECTIONS):   # herald_classifieds: the grid's own page
			continue
		if id in DESK_SECTIONS:
			readers = true
		elif not news.has(id):
			news.append(id)
	var i := 0
	while i < news.size():
		var secs: Array = [news[i]]
		if i + 1 < news.size() and _count(ctx, news[i]) <= 2 and _count(ctx, news[i + 1]) <= 2:
			secs.append(news[i + 1])
			i += 1
		pages.append({"secs": secs, "home": String(secs[0]) if secs.size() == 1 else "news"})
		i += 1
	if readers:
		pages.append({"secs": DESK_SECTIONS.duplicate(), "home": "readers"})
		var pieces := 0
		for a: Dictionary in ctx["arts"]:
			if String(a["sec"]) in DESK_SECTIONS:
				pieces += 1
		if pieces > 6 or _count(ctx, "letters") > 2 or _count(ctx, "statements") > 1:
			pages.append({"secs": [], "home": "readers"})   # what finds no room on the first goes on a second
	_grid_page(ctx, pages)   # herald_classifieds (row 14): the Classifieds page, after the first readers' page
	pages.append({"secs": [], "home": "back"})
	while pages.size() > PAGES_MAX:
		pages.remove_at(pages.size() - 2)
	var last_inside: Dictionary = (ctx["mem"] as Dictionary).get("inside", {})
	for p in range(1, pages.size()):
		var page: Dictionary = pages[p]
		var key := _pick_inside(ctx, page, last_inside)
		var g: Dictionary = INSIDES[key]
		page["grid"] = key
		page["kind"] = "inside"
		page["blocks"] = blocks_of(g["map"], g["key"])
	for p in pages.size():
		for s: String in pages[p]["secs"]:
			for a: Dictionary in ctx["arts"]:
				if String(a["sec"]) == s and int(a["page"]) == 0:
					a["page"] = p + 1
	return pages


static func _count(ctx: Dictionary, section: String) -> int:
	var n := 0
	for a: Dictionary in ctx["arts"]:
		if String(a["sec"]) == section:
			n += 1
	return n


## The inside grid for a page: the first of its plan that suits the material and was not used for that section last
## time; the page that takes the lead's jump must have a slot of the jump's size.
static func _pick_inside(ctx: Dictionary, page: Dictionary, last: Dictionary) -> String:
	var forced := String((ctx["info"] as Dictionary).get("inside", ""))   # the tester's own pick of an inside grid
	if INSIDES.has(forced) and not String(page["home"]) in ["readers", "back"]:
		return forced
	var home := String(page["home"])
	var plan: Array = PLAN.get(home, PLAN["news"])
	var arts: Array = []
	for a: Dictionary in ctx["arts"]:
		if (page["secs"] as Array).has(a["sec"]):
			arts.append(a)
	var ok: Array = []
	for key: String in plan:
		if _suits(ctx, key, arts):
			ok.append(key)
	if ok.is_empty():
		return plan[0] if home in ["readers", "classifieds", "back"] else "I1"
	for key: String in ok:
		if (page["secs"] as Array).is_empty() or String(last.get(String(page["secs"][0]), "")) != key:
			return key
	return ok[0]


static func _suits(ctx: Dictionary, key: String, arts: Array) -> bool:
	var k := arts.size()
	match key:
		"I1":
			return k >= 2
		"I2":
			return k >= 4 and int(arts[0]["score"]) - int(arts[1]["score"]) >= 15
		"I3":
			return k >= 1
		"I4":
			return not ((ctx["ed"] as Dictionary).get("market", []) as Array).is_empty()
		"I5":
			return k >= 6
		"I9":
			return k >= 1 and words_in(" ".join(PackedStringArray((arts[0]["a"] as Dictionary).get("body", [])))) >= 60
	return true


## The lead's head and lead blocks on the front, and its jump on the first inside page of its own section.
static func _lead_package(ctx: Dictionary) -> void:
	var page: Dictionary = ctx["pages"][0]
	var front := _front_arts(ctx)
	var lead: Dictionary = ctx["lead"]
	var cls := String(ctx["cls"])
	var leads: Array = []
	if not lead.is_empty():
		lead["placed"] = true   # the lead lives in the front's lead package only
	for b: Dictionary in page["blocks"]:
		var kind := String(b["kind"])
		match kind:
			"BAN", "HEAD", "SPLASH", "CVR":
				if not lead.is_empty():
					b["ref"] = lead["ref"]
					b["cls"] = cls
					b["k"] = _kicker_of(lead)
			"QHD":
				if not lead.is_empty():
					b["ref"] = lead["ref"]
			"LEAD", "LEAD-T":
				if not lead.is_empty():
					leads.append([b, lead])
			"SPL":
				var which: Dictionary = lead if String(b["var"]) == "lead" else (front[1] if front.size() > 1 else {})
				if not which.is_empty():
					b["k"] = _kicker_of(which)
					b["even"] = String(b["var"]) == "partner" and int(lead.get("score", 0)) - int(which["score"]) <= 5
					leads.append([b, which])
	for pair: Array in leads:
		var b: Dictionary = pair[0]
		var a: Dictionary = pair[1]
		b["ref"] = a["ref"]
		b["cls"] = cls
		a["placed"] = true
		var article: Dictionary = a["a"]
		var all := sentences(article.get("body", []))
		var opts := {"cls": cls, "deck": article.has("stand"), "var": b["var"], "even": b.get("even", false)}
		if String(b["kind"]) == "LEAD":
			# the lead's own steps: LEAD, then LEAD-S (more picture, less text) when its words are short
			var small := part_of(parts("LEAD-S", 4, 5, opts), "body")
			if cls == "E" or body_lines(article, small, 0, all.size()).size() <= capacity(small):
				b["kind"] = "LEAD-S"
		var body := part_of(parts(String(b["kind"]), int(b["w"]), int(b["h"]), opts), "body")
		var to := _fits(article, body, all.size())
		b["from"] = 0
		b["to"] = to
		if to < all.size():
			var size: Array = JUMPS.get(cls, []) if String(b["kind"]) != "SPL" else [4, 2]
			var cut := _fits(article, body, all.size(), 1)   # one line stays for "Continued on page 2"
			var before := " ".join(all.slice(0, cut))
			if not size.is_empty() and words_in(before) >= WORDS_BEFORE_JUMP:
				var jumped := _jump(ctx, a, size, cut, all.size())
				if jumped > 0:
					b["jump"] = jumped
					b["to"] = cut
		if PHOTO_SLOTS.has(String(b["kind"])):
			_slot_art(ctx, b, a)


## The most sentences [0, to) whose lines fit the body part (at least one).
static func _fits(article: Dictionary, body: Dictionary, count: int, keep_free := 0) -> int:
	return fits_from(article, body, 0, count, capacity(body) - keep_free)


## The most sentences [from, to) whose lines fit in `room` lines, at least one: a binary search, so a long story is
## wrapped about log2(sentences) times, not once per sentence.
static func fits_from(article: Dictionary, body: Dictionary, from: int, count: int, room: int) -> int:
	if count <= from + 1 or body_lines(article, body, from, count).size() <= room:
		return count
	var lo := from + 1   # always kept
	var hi := count - 1  # the most that might fit
	while lo < hi:
		var mid := int((lo + hi + 1) / 2.0)
		if body_lines(article, body, from, mid).size() <= room:
			lo = mid
		else:
			hi = mid - 1
	return lo


## Places a jump block of w by h on the first inside page of the lead's section (or page 2), turning a host block
## into the jump and what is left of it. Returns the page number, 0 when no page has room. On each page the class's own
## size is tried first, then the smaller jump sizes (JUMP_SIZES): a grid without a host of the class's size (I1 has no
## INL) still takes the jump in a smaller block rather than none.
static func _jump(ctx: Dictionary, a: Dictionary, size: Array, from: int, to: int) -> int:
	var pages: Array = ctx["pages"]
	var order: Array = []
	for p in range(1, pages.size()):
		if (pages[p]["secs"] as Array).has(a["home"]) or (pages[p]["secs"] as Array).has(a["sec"]):
			order.append(p)
	if pages.size() > 2:
		order.append(1)
	var sizes: Array = JUMP_SIZES.slice(maxi(0, JUMP_SIZES.find(size)))
	for p: int in order:
		var page: Dictionary = pages[p]
		if String(page["home"]) in ["readers", "back"]:
			continue
		var blocks: Array = page["blocks"]
		for sz: Array in sizes:
			var w := int(sz[0])
			var h := int(sz[1])
			for i in blocks.size():
				var host: Dictionary = blocks[i]
				if host.has("ref"):
					continue
				var made := _host(host, w, h)
				if made.is_empty():
					continue
				blocks.remove_at(i)
				for j in made.size():
					blocks.insert(i + j, made[j])
				var jmp: Dictionary = made[0]
				jmp["ref"] = a["ref"]
				jmp["from"] = from
				var body := part_of(parts("JMP", w, h, {}), "body")
				var end := fits_from(a["a"], body, from, to, capacity(body))
				jmp["to"] = end
				jmp["jumped"] = 1
				jmp["k"] = String((a["a"] as Dictionary).get("head", "")).to_upper()
				return p + 1
	return 0


## The jump and what is left of the host: INL 4 by 5 -> JMP 4 by 3 over STY, or JMP 4 by 2 over two SIDE; STY -> JMP
## 4 by 2; SIDE -> JMP 2 by 3; SEC -> JMP 2 by 3 over an empty 2 by 1 (a filler).
static func _host(host: Dictionary, w: int, h: int) -> Array:
	var kind := String(host["kind"])
	var c := int(host["col"])
	var r := int(host["row"])
	if w == 4 and h == 3 and kind == "INL":
		return [_blk("JMP", c, r, 4, 3), _blk("STY", c, r + 3, 4, 2)]
	if w == 4 and h == 3 and kind == "FEA":   # FEA 4 by 7: the jump over two short stories
		return [_blk("JMP", c, r, 4, 3), _blk("STY", c, r + 3, 4, 2), _blk("STY", c, r + 5, 4, 2)]
	if w == 4 and h == 2 and kind == "STY":
		return [_blk("JMP", c, r, 4, 2)]
	if w == 4 and h == 2 and kind == "INL":
		return [_blk("JMP", c, r, 4, 2), _blk("SIDE", c, r + 2, 2, 3), _blk("SIDE", c + 2, r + 2, 2, 3)]
	if w == 2 and h == 3 and kind == "SIDE":
		return [_blk("JMP", c, r, 2, 3)]
	if w == 2 and h == 3 and kind == "SEC":
		return [_blk("JMP", c, r, 2, 3), _blk("", c, r + 3, 2, 1)]
	return []


static func _blk(kind: String, col: int, row: int, w: int, h: int) -> Dictionary:
	return {"kind": kind, "var": "", "col": col, "row": row, "w": w, "h": h}


static func _kicker_of(a: Dictionary) -> String:
	var article: Dictionary = a["a"]
	if String(article.get("kicker", "")) != "":
		return String(article["kicker"]).to_upper()
	var titles := {"police": "POLICE BEAT", "city": "CITY", "markets": "MARKETS", "front": "THE CITY"}
	return String(titles.get(String(a["home"]), String(a["title"]).to_upper()))


## Stories meet blocks (6.7 step 2): the page's story blocks largest first, the stories in their order. A story goes
## into the largest free block it fits (at least one whole sentence); a block shrinks to a smaller kind of its width
## when the story is short, and the rows it frees take fillers.
static func _place_page(ctx: Dictionary, p: int) -> void:
	var page: Dictionary = ctx["pages"][p]
	var arts: Array = []
	for a: Dictionary in ctx["arts"]:
		if not bool(a["placed"]) and int(a["page"]) == p + 1 and not String(a["sec"]) in DESK_SECTIONS:
			arts.append(a)
	if String(page["home"]) == "readers":
		_grid_adverts(ctx)   # herald_classifieds (row 14): paid adverts are boxed above the classifieds grid first
		_place_readers(ctx, page)
		return
	if String(page["home"]) == "classifieds":   # herald_classifieds (row 14)
		_grid_place(ctx, page)
		return
	for a: Dictionary in arts:
		var free: Array = (page["blocks"] as Array).filter(func(b: Dictionary) -> bool:
			return not b.has("ref") and String(b["kind"]) in STORY_KINDS)
		free.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
			var ax := int(x["w"]) * int(x["h"])
			var ay := int(y["w"]) * int(y["h"])
			if ax != ay:
				return ax > ay
			return int(x["row"]) * 10 + int(x["col"]) < int(y["row"]) * 10 + int(y["col"]))
		for b: Dictionary in free:
			if _put_story(ctx, page, b, a):
				break


static func _put_story(ctx: Dictionary, page: Dictionary, b: Dictionary, a: Dictionary) -> bool:
	var article: Dictionary = a["a"]
	var all := sentences(article.get("body", []))
	var opts := {"deck": article.has("stand"), "first": String(b["var"]) == "first"}
	var kind := String(b["kind"])
	var list := parts(kind, int(b["w"]), int(b["h"]), opts)
	var body := part_of(list, "body")
	if body.is_empty():
		return false
	var head := part_of(list, "head")
	if not head.is_empty() and bool(fit_head(String(article.get("head", "")), (head["r"] as Rect2).size.x,
			int(head["size"]), int(head["lines"]))["over"]):
		return false   # 6.14: a head that does not fit its lines takes a smaller block
	var to := _fits(article, body, all.size())
	if body_lines(article, body, 0, to).size() > capacity(body):
		return false
	# shrink to the smallest kind of the same width that holds the same text
	for smaller: String in SHRINK.get(kind, []):
		var sz: Array = KINDS[smaller]["sizes"][0]
		if int(sz[0]) != int(b["w"]) or int(sz[1]) >= int(b["h"]):
			continue
		var slist := parts(smaller, int(sz[0]), int(sz[1]), opts)
		var sbody := part_of(slist, "body")
		var shead := part_of(slist, "head")
		if not shead.is_empty() and bool(fit_head(String(article.get("head", "")), (shead["r"] as Rect2).size.x,
				int(shead["size"]), int(shead["lines"]))["over"]):
			continue
		if body_lines(article, sbody, 0, to).size() <= capacity(sbody):
			var rest := _blk("", int(b["col"]), int(b["row"]) + int(sz[1]), int(b["w"]), int(b["h"]) - int(sz[1]))
			b["kind"] = smaller
			b["h"] = int(sz[1])
			(page["blocks"] as Array).insert((page["blocks"] as Array).find(b) + 1, rest)
			break
	b["ref"] = a["ref"]
	b["from"] = 0
	b["to"] = to
	b["k"] = _kicker_of(a)
	a["placed"] = true
	if String(b["kind"]) == "FEA" and int(a.get("times", 0)) >= 2:   # the pull figure: the story's own count
		b["fig"] = {"value": str(a["times"]), "caption": String(COUNT_WORDS.get(a["family"], "so far")).capitalize() + "."}
	if PHOTO_SLOTS.has(String(b["kind"])):
		_slot_art(ctx, b, a)
	return true


## Readers' pieces into their own blocks: letters LTR, statements STM, adverts ADV, in the order printed.
static func _place_readers(ctx: Dictionary, page: Dictionary) -> void:
	var want := {"letters": "LTR", "statements": "STM", "adverts": "ADV"}
	for a: Dictionary in ctx["arts"]:
		if bool(a["placed"]) or not want.has(a["sec"]):
			continue
		for b: Dictionary in page["blocks"]:
			if not b.has("ref") and String(b["kind"]) == want[a["sec"]]:
				b["ref"] = a["ref"]
				a["placed"] = true
				a["page"] = (ctx["pages"] as Array).find(page) + 1
				break


## A photo slot without a photo shows drawn art of the same size (6.6): the district map, the bars of the story's
## family, the big number, else a tinted panel. The caption stays.
static func _slot_art(ctx: Dictionary, b: Dictionary, a: Dictionary) -> void:
	var art: Dictionary = ctx["art"]
	var district := String(a.get("district", ""))
	var count := int(a.get("times", 0))
	var bars := _family_bars(ctx, String(a["family"]))
	if district != "":
		art["map"] = {"shade": [district]}
		b["art"] = "map"
		b["cap"] = "The Herald's map: %s shaded." % district
	elif bars >= 0:
		b["art"] = "bars:%d" % bars
		b["cap"] = String(art["bars"][bars]["title"]) + ", the last papers."
	elif count >= 2:
		art["figure"] = {"value": str(count), "caption": String(COUNT_WORDS.get(a["family"], "so far"))}
		b["art"] = "figure"
		b["cap"] = "%d %s." % [count, String(COUNT_WORDS.get(a["family"], "so far"))]
	else:
		b["art"] = "panel"
		b["cap"] = _kicker_of(a).capitalize() + "."
	b["photos"] = []
	for i in int(PHOTO_SLOTS.get(String(b["kind"]), 1)):
		(b["photos"] as Array).append("")


## The bars of a family's count over the last papers (memory), as an index into art.bars, -1 without 3 papers.
static func _family_bars(ctx: Dictionary, family: String) -> int:
	var key := {"robbery": "robberies", "wave": "robberies", "arrests": "arrests", "tickets": "tickets", "stolen": "stolen",
		"trash": "trash"}
	if not key.has(family):
		return -1
	var titles := {"robberies": "Shop robberies", "arrests": "Arrests", "tickets": "Tickets", "stolen": "Cars reported stolen",
		"trash": "Trash bags collected"}
	return _bars(ctx, String(key[family]), String(titles[key[family]]))


static func _bars(ctx: Dictionary, count: String, title: String) -> int:
	var days: Array = (ctx["mem"] as Dictionary).get("days", [])
	if days.size() < 3:
		return -1
	var art: Dictionary = ctx["art"]
	if not art.has("bars"):
		art["bars"] = []
	var list: Array = art["bars"]
	for i in list.size():
		if String(list[i]["title"]) == title:
			return i
	var labels: Array = []
	var values: Array = []
	for day: Variant in days.slice(maxi(0, days.size() - DAYS_KEPT)):
		if day is Dictionary:
			labels.append("No. %d" % int((day as Dictionary).get("n", 0)))
			values.append(int(((day as Dictionary).get("counts", {}) as Dictionary).get(count, 0)))
	list.append({"title": title, "labels": labels, "values": values})
	return list.size() - 1


# ------------------------------------------------------------------ boxes and fillers (6.6, 6.7)

## Every block of a page that is still empty gets its own material or is swapped for a filler of the same size.
static func _fill_boxes(ctx: Dictionary, p: int) -> void:
	var page: Dictionary = ctx["pages"][p]
	var blocks: Array = page["blocks"]
	var i := 0
	while i < blocks.size():
		var b: Dictionary = blocks[i]
		if b.has("ref") or b.has("swap"):
			i += 1
			continue
		var id := _material_for(ctx, page, p, b)
		if id != "":
			b["ref"] = id
			i += 1
			continue
		if String(b["kind"]) != "" and String(KINDS.get(String(b["kind"]), {}).get("swap", "yes")) == "never":
			b["ref"] = _house(ctx, page)   # never swapped and nothing true: its frame holds the house line
			i += 1
			continue
		var made := fill_area(ctx, page, p, int(b["col"]), int(b["row"]), int(b["w"]), int(b["h"]), String(b["kind"]))
		blocks.remove_at(i)
		for j in made.size():
			blocks.insert(i + j, made[j])
		i += made.size()


## Fillers for an empty area (6.7): the first filler of the exact size that has material; else split into 2 column
## strips filled top down with the tallest size the next eligible filler has. Always ends in an exact tiling.
static func fill_area(ctx: Dictionary, page: Dictionary, p: int, col: int, row: int, w: int, h: int, was: String) -> Array:
	var whole := _filler(ctx, page, p, w, h, was)
	if not whole.is_empty():
		whole.merge({"col": col, "row": row, "w": w, "h": h}, true)
		return [whole]
	var out: Array = []
	var c := 0
	while c < w:
		var sw := mini(2, w - c)
		var r := 0
		while r < h:
			var placed := {}
			for tall in range(h - r, 0, -1):
				placed = _filler(ctx, page, p, sw, tall, was)
				if not placed.is_empty():
					placed.merge({"col": col + c, "row": row + r, "w": sw, "h": tall}, true)
					break
			if placed.is_empty():   # a 1 column piece (never in our grids): the house line
				placed = {"kind": "HAD", "var": "", "ref": _house(ctx, page), "swap": was, "col": col + c, "row": row + r,
					"w": sw, "h": 1}
			out.append(placed)
			(page["blocks"] as Array).append(placed)   # seen by the next pick's "not twice on a page"
			r += int(placed["h"])
		c += sw
	for f: Dictionary in out:
		(page["blocks"] as Array).erase(f)
	return out


## The first filler in rank order that comes in exactly w by h, has material, is not on this page yet and is under its
## limits. {} when none.
static func _filler(ctx: Dictionary, page: Dictionary, p: int, w: int, h: int, was: String) -> Dictionary:
	for rank: Array in FILLERS:
		var kind := String(rank[0])
		var fits := false
		if kind == "ADS":
			fits = false   # real ads only (4.13): none are waiting in this build
		for s: Array in rank[1]:
			if int(s[0]) == w and int(s[1]) == h:
				fits = true
		if not fits:
			continue
		var block_kind := kind
		if kind == "PHOTO":
			block_kind = "STRIP" if w == 6 else ("PHO-L" if w == 4 else "PHO")
		if kind != "HAD" and _on_page(page, block_kind):
			continue
		var ref := _filler_material(ctx, page, p, block_kind, w, h)
		if ref == "":
			continue
		var out := {"kind": block_kind, "var": "", "ref": ref, "swap": was if was != "" else block_kind}
		if block_kind in ["STRIP", "PHO", "PHO-L"]:
			out["photos"] = []
			for i in int(PHOTO_SLOTS[block_kind]):
				(out["photos"] as Array).append("")
			out["art"] = "panel"
		return out
	return {}


static func _on_page(page: Dictionary, kind: String) -> bool:
	for b: Dictionary in page["blocks"]:
		if String(b.get("kind", "")) == kind and b.has("ref"):
			return true
	return false


## Filler content, "" when the filler has nothing true to hold here.
static func _filler_material(ctx: Dictionary, page: Dictionary, p: int, kind: String, w: int, h: int) -> String:
	var limits: Dictionary = ctx["limits"]
	var home := String(page["home"])
	match kind:
		"WX", "MKT", "LET":
			var own: bool = (kind == "WX" and home == "back") or (kind != "WX" and home == "markets")
			if not own and int(limits.get(kind, 0)) >= 1:
				return ""
			var id := _box_material(ctx, page, p, kind, "", w, h)
			if id == "":
				return ""
			if not own:
				limits[kind] = int(limits.get(kind, 0)) + 1
			return _as_filler(ctx, id, kind.to_lower())
		"STRIP", "PHO", "PHO-L":
			var need := int(PHOTO_SLOTS[kind])
			var on_page := 0
			for b: Dictionary in page["blocks"]:
				if String(b.get("kind", "")) in ["STRIP", "PHO", "PHO-L"] and b.has("swap"):
					on_page += int(PHOTO_SLOTS[String(b["kind"])])
			if on_page + need > 2 and kind != "STRIP" or int(ctx["photos"]) + need > PHOTOS_MAX \
					or int((ctx["info"] as Dictionary).get("photos_free", 0)) - int(ctx["photos"]) < need:
				return ""
			ctx["photos"] = int(ctx["photos"]) + need
			return _add_filler(ctx, {"kind": "photo", "title": "", "caption": "Around the city. Herald photo."})
		"IDX":
			if p > 1:
				return ""
			return _add_filler(ctx, {"kind": "idx", "title": "Inside today", "lines": _index_lines(ctx)})
		"ALM":
			return _add_filler(ctx, {"kind": "alm", "title": "Almanac", "lines": _almanac(ctx, 8 if h == 2 else 12)})
		"HAD":
			return _house(ctx, page)
	return ""


static func _add_filler(ctx: Dictionary, row: Dictionary) -> String:
	ctx["seq"] = int(ctx.get("seq", 0)) + 1
	row["id"] = "f%d" % int(ctx["seq"])
	(ctx["fillers"] as Array).append(row)
	return "fill:" + String(row["id"])


static func _add_box(ctx: Dictionary, row: Dictionary) -> String:
	ctx["seq"] = int(ctx.get("seq", 0)) + 1
	row["id"] = "b%d" % int(ctx["seq"])
	(ctx["boxes"] as Array).append(row)
	return "box:" + String(row["id"])


## A box made by _box_material, moved to the fillers (6.9 `fillers`) under its filler kind.
static func _as_filler(ctx: Dictionary, ref: String, kind: String) -> String:
	var boxes: Array = ctx["boxes"]
	for i in boxes.size():
		if "box:" + String(boxes[i]["id"]) == ref:
			var row: Dictionary = boxes[i]
			boxes.remove_at(i)
			row["kind"] = kind
			return _add_filler(ctx, row)
	return ""


static func _house(ctx: Dictionary, _page: Dictionary) -> String:
	var line := String(HOUSE_LINES[(int(ctx["n"]) + int(ctx["house"])) % HOUSE_LINES.size()])
	ctx["house"] = int(ctx["house"]) + 1
	return _add_filler(ctx, {"kind": "house", "lines": [line]})


## A box block's own material (6.6 "boxes print only true rows"): "box:<id>", or "" when it has none.
static func _material_for(ctx: Dictionary, page: Dictionary, p: int, b: Dictionary) -> String:
	var kind := String(b["kind"])
	if kind == "" or KINDS.get(kind, {}).get("group", "") in ["story", "lead"]:
		return ""
	if kind in ["TEA", "TEA2"]:
		return _tease(ctx, page, p, kind)
	if kind == "WNUM":
		var cells: Array = []
		for label: String in WEEK_FIGURES:
			cells.append({"label": label, "value": _figure(ctx, label, "0")})
		return _add_box(ctx, {"title": "The week in numbers", "cells": cells})
	return _box_material(ctx, page, p, kind, String(b["var"]), int(b["w"]), int(b["h"]))


static func _figure(ctx: Dictionary, label: String, none: String) -> String:
	for row: Variant in (ctx["ed"] as Dictionary).get("figures", []):
		if row is Array and (row as Array).size() == 2 and String(row[0]) == label:
			return str(row[1])
	return none


static func _box_material(ctx: Dictionary, page: Dictionary, p: int, kind: String, variant: String, w: int, h: int) -> String:
	var ed: Dictionary = ctx["ed"]
	var figures: Array = ed.get("figures", [])
	var market: Array = ed.get("market", [])
	match kind:
		"NUM":
			var titles := {"numbers": "By the numbers", "week": "The last seven days", "day": "Numbers of the day",
				"multiples": "Small multiples"}
			var title := String(titles.get(variant, "By the numbers"))
			if variant == "multiples":   # the day's three biggest movers, the chart of the first
				if market.is_empty():
					return ""
				var movers := market.duplicate()
				movers.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
					return absf(float(x.get("change", 0.0))) > absf(float(y.get("change", 0.0))))
				var top: Array = []
				for row: Dictionary in movers.slice(0, 3):
					top.append([String(row.get("name", "")).left(20), _change(float(row.get("change", 0.0)))])
				return _add_box(ctx, {"title": "The movers", "rows": top, "bars": _closes_bars(ctx, String(movers[0].get("name", ""))),
					"caption": "Close of trading"})
			var bars: int = _bars(ctx, "arrests", "Arrests") if figures.is_empty() else _first_bars(ctx, figures)
			if (figures.is_empty() or variant == "week") and bars < 0:
				return ""
			var rows: Array = []
			for row: Variant in figures.slice(0, 3):
				rows.append([str(row[0]), str(row[1])])
			return _add_box(ctx, {"title": title, "rows": rows, "bars": bars, "caption": "Counted by the Herald."})
		"MKT":
			if market.is_empty():
				return ""
			var moved := false
			for row: Dictionary in market:
				moved = moved or absf(float(row.get("change", 0.0))) > 0.0
			if not moved:
				return ""
			var sorted := market.duplicate()
			sorted.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
				return absf(float(x.get("change", 0.0))) > absf(float(y.get("change", 0.0))))
			var rows: Array = []
			for row: Dictionary in sorted.slice(0, 5):
				rows.append([String(row.get("name", "")).left(14), "$%.2f" % float(row.get("price", 0.0)), _change(float(row.get("change", 0.0)))])
			var bars := _closes_bars(ctx, String(sorted[0].get("name", "")))
			return _add_box(ctx, {"title": "Markets", "rows": rows, "bars": bars, "caption": "Close of trading"})
		"TAB":
			var rows: Array = []
			for row: Dictionary in market.slice(0, 8):
				rows.append([String(row.get("name", "")), "$%.2f" % float(row.get("price", 0.0)), _change(float(row.get("change", 0.0)))])
			if rows.is_empty():
				return _add_box(ctx, {"title": "Share prices", "lines": ["No trading was recorded."]})
			return _add_box(ctx, {"title": "Share prices", "head": ["Company", "Price", "Change"], "rows": rows,
				"caption": "Close of trading"})
		"CHT":
			for row: Dictionary in market:
				var company := String(row.get("name", ""))
				if (ctx.get("charted", []) as Array).has(company):
					continue
				var bars := _closes_bars(ctx, company)
				if bars < 0:
					continue
				if not ctx.has("charted"):
					ctx["charted"] = []
				(ctx["charted"] as Array).append(company)
				return _add_box(ctx, {"title": company.left(25), "bars": bars, "caption": "Closes, the last papers."})
			return ""
		"WX", "WXB":
			var text := String(ed.get("weather", ""))
			var lines: Array = [text if text != "" else "No rain or fog was noted since the last paper."]
			var squares: Array = []
			for day: Variant in ((ctx["mem"] as Dictionary).get("days", []) as Array).slice(-DAYS_KEPT):
				if day is Dictionary:
					squares.append(clampi(int((day as Dictionary).get("wet", 0)), 0, 100))
			return _add_box(ctx, {"title": "Weather", "lines": lines, "squares": squares,
				"caption": "Wet days, the last papers." if not squares.is_empty() else ""})
		"LIST":
			var lines: Array = []
			var title := ""
			var want: Array = []
			if variant == "blotter" or (variant == "section" and (page["secs"] as Array).has("police")):
				title = "Blotter"
				want = POLICE_FIGURES
			elif variant == "section":
				title = "City figures"
			if title == "":
				return ""
			for row: Variant in figures:
				if row is Array and (want.is_empty() or want.has(String(row[0]))):
					lines.append("%s: %s" % [str(row[0]), str(row[1])])
			if lines.is_empty():
				return ""
			return _add_box(ctx, {"title": title, "lines": lines.slice(0, 12)})
		"SBX":
			var lead: Dictionary = ctx["lead"]
			if variant == "notknown" and not lead.is_empty() and int(lead["tier"]) == 1 and int(lead.get("arrests", 0)) == 0 \
					and String(lead["family"]) in ["robbery", "heist", "wave", "stolen"]:
				return _add_box(ctx, {"title": "What is not known", "tint": true, "lines": ["No arrest has been announced.",
					"No name has been made public.", "The Herald prints only what the city can know."]})
			if variant == "numbers" and not figures.is_empty():
				var lines: Array = []
				for row: Variant in figures:
					lines.append("%s: %s" % [str(row[0]), str(row[1])])
				return _add_box(ctx, {"title": "By the numbers", "tint": true, "lines": lines.slice(0, 12)})
			return ""
		"MAP":
			var shade: Array = []
			for a: Dictionary in ctx["arts"]:
				if int(a["page"]) == p + 1 and String(a["district"]) != "" and not shade.has(a["district"]):
					shade.append(a["district"])
			if shade.is_empty():
				return ""
			(ctx["art"] as Dictionary)["map"] = {"shade": shade}
			return _add_box(ctx, {"title": "", "map": true, "shade": shade, "lines": shade.slice(0, 3)})
		"FIG":
			var lead: Dictionary = ctx["lead"]
			if lead.is_empty() or int(lead.get("times", 0)) < 2:
				return ""
			var caption := String(COUNT_WORDS.get(lead["family"], "so far"))
			(ctx["art"] as Dictionary)["figure"] = {"value": str(lead["times"]), "caption": caption}
			return _add_box(ctx, {"figure": str(lead["times"]), "caption": caption.capitalize() + "."})
		"IDX":
			if p > 1:
				return ""
			return _add_box(ctx, {"title": "Inside today", "lines": _index_lines(ctx)})
		"ALM":
			return _add_box(ctx, {"title": "Almanac", "lines": _almanac(ctx, 8 if h == 2 else 12)})
		"COR", "LET", "JOB", "PUZ", "OVH", "TBL", "ADS", "STRIP", "PHO", "PHO-L", "ADV", "LTR", "STM", "HAD":
			return ""
	return ""


static func _first_bars(ctx: Dictionary, figures: Array) -> int:
	var by := {"Arrests": "arrests", "Tickets": "tickets", "Shop robberies": "robberies", "Cars reported stolen": "stolen",
		"Trash bags collected": "trash"}
	for row: Variant in figures:
		if row is Array and by.has(String(row[0])):
			return _bars(ctx, String(by[String(row[0])]), String(row[0]))
	return -1


static func _closes_bars(ctx: Dictionary, company: String) -> int:
	var closes: Array = ((ctx["mem"] as Dictionary).get("closes", {}) as Dictionary).get(company, [])
	if closes.size() < 3:
		return -1
	var art: Dictionary = ctx["art"]
	if not art.has("bars"):
		art["bars"] = []
	var labels: Array = []
	var values: Array = []
	for i in closes.size():
		labels.append(str(i + 1))
		values.append(snappedf(float(closes[i]), 0.01))
	(art["bars"] as Array).append({"title": company, "labels": labels, "values": values})
	return (art["bars"] as Array).size() - 1


static func _change(c: float) -> String:
	if c > 0.0:
		return "up %.1f%%" % c
	if c < 0.0:
		return "down %.1f%%" % -c
	return "level"


## A teaser for a story on another page, not teased yet.
static func _tease(ctx: Dictionary, page: Dictionary, p: int, kind: String) -> String:
	var teased: Dictionary = ctx["teased"]
	for a: Dictionary in ctx["arts"]:
		if int(a["page"]) <= 1 or int(a["page"]) == p + 1 or teased.has(a["ref"]) or String(a["sec"]) in DESK_SECTIONS:
			continue
		teased[a["ref"]] = true
		var row := {"kicker": _kicker_of(a), "head": String((a["a"] as Dictionary).get("head", "")), "page": int(a["page"]),
			"of": a["ref"]}
		if kind == "TEA2":
			var first := sentences((a["a"] as Dictionary).get("body", []))
			row["line"] = first[0] if not first.is_empty() else ""
		return _add_box(ctx, row)
	return ""


static func _index_lines(ctx: Dictionary) -> Array:
	var index: Array = ctx["index"]
	if index.is_empty():
		var pages: Array = ctx["pages"]
		var names := {"police": "Police", "city": "City", "markets": "Markets", "readers": "Readers", "back": "Back",
			"news": "News"}
		for p in range(1, pages.size()):
			var home := String(pages[p]["home"])
			var title := String(names.get(home, home.capitalize()))
			var already := false
			for row: Array in index:
				already = already or String(row[0]) == title
			if not already:
				index.append([title, p + 1])
	var lines: Array = []
	var line := ""
	for row: Array in index:
		var bit := "%s %d" % [String(row[0]), int(row[1])]
		if line == "":
			line = bit
		else:
			lines.append(line + "   " + bit)
			line = ""
	if line != "":
		lines.append(line)
	return lines.slice(0, 3)


static func _almanac(ctx: Dictionary, most: int) -> Array:
	var ed: Dictionary = ctx["ed"]
	var stories := 0
	for a: Dictionary in ctx["arts"]:
		if not String(a["sec"]) in DESK_SECTIONS and int(a["tier"]) > 0:
			stories += 1
	var lines: Array = ["%s No. %d." % ["Weekly" if bool(ed.get("weekly", false)) else "Daily", int(ed.get("n", 0))]]
	if int((ctx["info"] as Dictionary).get("price", 0)) > 0:
		lines.append("Price: $%d a copy." % int(ctx["info"]["price"]))
	lines.append("Stories in this paper: %d." % stories)
	lines.append("Printed for the day of %s." % String(ed.get("date", "")))
	for row: Variant in ed.get("figures", []):
		if row is Array and (row as Array).size() == 2:
			lines.append("%s: %s." % [str(row[0]), str(row[1])])
	return lines.slice(0, most)


## The two ears (6.11): three short lines each, a seeded pair, never yesterday's pair.
static func _ears(ctx: Dictionary, mem: Dictionary) -> Array:
	var ed: Dictionary = ctx["ed"]
	var weekly: bool = bool(ed.get("weekly", false)) or String(ed.get("every", "")) == "week"
	var sets := {"price": ["Price", "$%d a copy" % int((ctx["info"] as Dictionary).get("price", 2)), "at the counter"],
		"printed": ["Printed", "once a week" if weekly else "at midnight", ""],
		"public": ["Public news", "only", ""],
		"weather": ["Weather", "wet" if String(ed.get("weather", "")) != "" else "no rain noted", ""],
		"letters": ["Letters", "at any Herald", "counter"]}
	if int((ctx["info"] as Dictionary).get("price", 0)) <= 0:
		sets.erase("price")
	var sale: Variant = (ctx["info"] as Dictionary).get("sale")   # herald_archive (row 10): yesterday's sale, always one ear
	if sale is Array and (sale as Array).size() == 3:
		sets["sale"] = sale
	var keys: Array = sets.keys()
	keys.sort()
	var looks: Array = mem.get("looks", [])
	var last: Array = (looks.back() as Dictionary).get("ears", []) if not looks.is_empty() and looks.back() is Dictionary else []
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d front.ears.pair" % int(ctx["n"])).hash()
	var a := rng.randi_range(0, keys.size() - 1)
	var b := (a + 1 + rng.randi_range(0, keys.size() - 2)) % keys.size()
	if last.size() == 2 and ((last.has(keys[a]) and last.has(keys[b]))):
		b = (b + 1) % keys.size()
		if b == a:
			b = (b + 1) % keys.size()
	if sets.has("sale"):   # herald_archive (row 10): the sale line is always one ear, the other never yesterday's
		a = keys.find("sale")
		if b == a or last.has(keys[b]):
			for step in keys.size():
				var c: int = (b + step) % keys.size()
				if c != a and not last.has(keys[c]):
					b = c
					break
			if b == a:
				b = (a + 1) % keys.size()
	ctx["ear_keys"] = [keys[a], keys[b]]
	return [sets[keys[a]], sets[keys[b]]]


# ------------------------------------------------------------------ the memory the layout keeps

## The memory after an edition: the look, the day's counts and wet share, the closes. `day`: herald_stories day
## record of the edition's own day (counts), `prices`: {company name: price}.
static func remember(mem: Dictionary, look: Dictionary, day: Dictionary, prices: Dictionary) -> Dictionary:
	var out := mem.duplicate(true)
	var looks: Array = out.get("looks", []) if out.get("looks") is Array else []
	looks.append(look)
	out["looks"] = looks.slice(maxi(0, looks.size() - LOOKS_KEPT))
	var inside: Dictionary = out.get("inside", {}) if out.get("inside") is Dictionary else {}
	inside.merge(look.get("inside", {}), true)
	out["inside"] = inside
	if not day.is_empty():
		var counts := {"robberies": int(day.get("robberies", 0)), "stolen": int(day.get("stolen", 0)),
			"trash": int(day.get("trash", 0)), "arrests": _sum(day.get("arrests", {})), "tickets": _sum(day.get("tickets", {}))}
		var wet: int = 100 if bool(day.get("rain", false)) else (50 if bool(day.get("fog", false)) else 0)
		var days: Array = out.get("days", []) if out.get("days") is Array else []
		days.append({"n": int(look.get("n", 0)), "counts": counts, "wet": wet})
		out["days"] = days.slice(maxi(0, days.size() - DAYS_KEPT))
	var closes: Dictionary = out.get("closes", {}) if out.get("closes") is Dictionary else {}
	for company: String in prices:
		var list: Array = closes.get(company, [])
		list.append(snappedf(float(prices[company]), 0.01))
		closes[company] = list.slice(maxi(0, list.size() - DAYS_KEPT))
	out["closes"] = closes
	return out


static func _sum(counts: Variant) -> int:
	var n := 0
	if counts is Dictionary:
		for k: Variant in counts:
			n += int(counts[k])
	return n


# ------------------------------------------------------------------ for herald_photos (row 6)

## Every photo slot of an edition's layout: [{key: "<page>.<block>.<i>", page, block, i, kind, size: [w, h] pixels,
## ref (the story or ""), filler}]. herald_photos picks a spot for each and calls set_photo.
static func photo_slots(edition: Dictionary) -> Array:
	var out: Array = []
	var layout: Dictionary = edition.get("layout", {})
	var pages: Array = layout.get("pages", [])
	for p in pages.size():
		var blocks: Array = (pages[p] as Dictionary).get("blocks", [])
		for bi in blocks.size():
			var b: Dictionary = blocks[bi]
			if not b.get("photos") is Array:
				continue
			var list := parts(String(b["kind"]), int(b["w"]), int(b["h"]), {"cls": String(b.get("cls", "C"))})
			var i := 0
			for part: Dictionary in list:
				if String(part["p"]) != "photo":
					continue
				var r: Rect2 = part["r"]
				out.append({"key": "%d.%d.%d" % [p, bi, i], "page": p, "block": bi, "i": i, "kind": b["kind"],
					"size": [snappedf(r.size.x, 0.1), snappedf(r.size.y, 0.1)], "ref": String(b.get("ref", "")) if String(b.get("ref", "")).begins_with("a:") else "",
					"filler": b.has("swap")})
				i += 1
	return out


## Puts photo `id` (edition.photos[].id) into a slot key of photo_slots. False when the slot is not there.
static func set_photo(edition: Dictionary, key: String, id: String) -> bool:
	var bits := key.split(".")
	if bits.size() != 3:
		return false
	var pages: Array = (edition.get("layout", {}) as Dictionary).get("pages", [])
	var p := int(bits[0])
	if p < 0 or p >= pages.size():
		return false
	var blocks: Array = (pages[p] as Dictionary).get("blocks", [])
	var bi := int(bits[1])
	if bi < 0 or bi >= blocks.size() or not (blocks[bi] as Dictionary).get("photos") is Array:
		return false
	var list: Array = blocks[bi]["photos"]
	var i := int(bits[2])
	if i < 0 or i >= list.size():
		return false
	list[i] = id
	return true


# ------------------------------------------------------------------ herald_classifieds (row 14): the classifieds grid
# Added for the switch herald_classifieds (docs/herald_classifieds.md, newsroom phase 14). Only an edition that carries
# `classifieds` (set by the server's modules/herald_classifieds.gd while the switch is on) takes these paths; every other
# edition is laid out exactly as before. The legal cells and the coded Small Ads share the grid of I6 but never a
# column: each kind has its own columns under its own head (4.13.13).

## The sections that go into the grid instead of story blocks.
const GRID_SECTIONS := ["classifieds", "smallads"]
const GRID_HEADS := {"help": "HELP WANTED", "sale": "FOR SALE", "legal": "CLASSIFIEDS", "ads": "SMALL ADS"}
const GRID_CELLS := 6   # cells under one column head (I6's grid is 7 rows tall, the top one the head)


## The grid's sections leave the stories (they never lead, are no news, are never teased) for ctx.grid:
## {help: [cell], sale: [cell], ads: [cell]}, a cell {label, lines}.
static func _grid_take(ctx: Dictionary) -> void:
	var ed: Dictionary = ctx["ed"]
	var flag: Variant = ed.get("classifieds", 0)
	if not (flag is int or flag is float) or int(flag) <= 0:
		return
	var grid := {"help": [], "sale": [], "ads": []}
	for section: Variant in ed.get("sections", []):
		if not section is Dictionary or not String((section as Dictionary).get("id", "")) in GRID_SECTIONS:
			continue
		var coded := String((section as Dictionary)["id"]) == "smallads"
		for article: Variant in (section as Dictionary).get("articles", []):
			if not article is Dictionary:
				continue
			var col := "ads"
			if not coded:
				col = "help" if String((article as Dictionary).get("col", "")) == "help" else "sale"
			var lines: Array = []
			for line: Variant in (article as Dictionary).get("body", []):
				lines.append(str(line))
			(grid[col] as Array).append({"label": String((article as Dictionary).get("head", "")), "lines": lines})
	ctx["arts"] = (ctx["arts"] as Array).filter(func(a: Dictionary) -> bool: return not String(a["sec"]) in GRID_SECTIONS)
	ctx["grid"] = grid


## The Classifieds page (I6) after the first readers' page, or before the back page. When the only readers' pieces
## are paid adverts that fit above the grid, the readers' page is left out: they go on the Classifieds page.
static func _grid_page(ctx: Dictionary, pages: Array) -> void:
	if not ctx.has("grid"):
		return
	var grid: Dictionary = ctx["grid"]
	if (grid["help"] as Array).is_empty() and (grid["sale"] as Array).is_empty() and (grid["ads"] as Array).is_empty():
		return
	if _count(ctx, "letters") == 0 and _count(ctx, "statements") == 0 and _count(ctx, "adverts") <= 3:
		for p in range(pages.size() - 1, 0, -1):
			if String(pages[p]["home"]) == "readers":
				pages.remove_at(p)
	var at := pages.size()
	for p in range(1, pages.size()):
		if String(pages[p]["home"]) == "readers":
			at = p + 1
			break
	pages.insert(at, {"secs": GRID_SECTIONS.duplicate(), "home": "classifieds"})


## Paid adverts not placed yet into the free ADV blocks of the Classifieds page, in the order printed.
static func _grid_adverts(ctx: Dictionary) -> void:
	var pages: Array = ctx["pages"]
	for p in pages.size():
		var page: Dictionary = pages[p]
		if String(page["home"]) != "classifieds":
			continue
		for a: Dictionary in ctx["arts"]:
			if bool(a["placed"]) or String(a["sec"]) != "adverts":
				continue
			for b: Dictionary in page["blocks"]:
				if not b.has("ref") and String(b["kind"]) == "ADV":
					b["ref"] = a["ref"]
					a["placed"] = true
					a["page"] = p + 1
					break


## The Classifieds page: the adverts above, the grid in the ADS block cut to the columns and rows it holds; what is
## left of the block becomes empty areas for the fillers (6.7).
static func _grid_place(ctx: Dictionary, page: Dictionary) -> void:
	_grid_adverts(ctx)
	var blocks: Array = page["blocks"]
	var host := {}
	for b: Dictionary in blocks:
		if String(b["kind"]) == "ADS" and not b.has("ref"):
			host = b
			break
	if host.is_empty() or not ctx.has("grid"):
		return
	var cols := grid_columns(ctx["grid"])
	if cols.is_empty():
		return
	var tall := 2
	for col: Array in cols:
		tall = maxi(tall, col.size())
	var c0 := int(host["col"])
	var r0 := int(host["row"])
	var wide := mini(2 * cols.size(), int(host["w"]))
	tall = mini(tall, int(host["h"]))
	var cells: Array = []
	for k in int(wide / 2.0):
		var col: Array = cols[k]
		for r in tall:
			cells.append(col[r] if r < col.size() else {"label": "", "lines": []})
	var whole_w := int(host["w"])
	var whole_h := int(host["h"])
	host["w"] = wide
	host["h"] = tall
	host["ref"] = _add_box(ctx, {"title": "Small ads and classifieds", "cells": cells, "tall": tall})
	var at := blocks.find(host) + 1
	if wide < whole_w:
		blocks.insert(at, _blk("", c0 + wide, r0, whole_w - wide, tall))
		at += 1
	if tall < whole_h:
		blocks.insert(at, _blk("", c0, r0 + tall, whole_w, whole_h - tall))


## The grid's columns, each [head cell, cells...] with at most GRID_CELLS cells: Help wanted, For sale, then the Small
## Ads. When the Small Ads need two columns and both legal kinds are there, the legal cells share one "Classifieds"
## column. Legal and coded cells are never in the same column.
static func grid_columns(grid: Dictionary) -> Array:
	var help: Array = grid.get("help", [])
	var sale: Array = grid.get("sale", [])
	var ads: Array = grid.get("ads", [])
	var legal := (1 if not help.is_empty() else 0) + (1 if not sale.is_empty() else 0)
	var coded := mini(ceili(ads.size() / float(GRID_CELLS)), 3 if legal == 0 else 2)
	var out: Array = []
	if legal + coded > 3:
		out.append(_grid_column("legal", help + sale))
	else:
		if not help.is_empty():
			out.append(_grid_column("help", help))
		if not sale.is_empty():
			out.append(_grid_column("sale", sale))
	for k in coded:
		out.append(_grid_column("ads", ads.slice(k * GRID_CELLS, (k + 1) * GRID_CELLS)))
	return out


static func _grid_column(kind: String, list: Array) -> Array:
	var col: Array = [{"label": String(GRID_HEADS[kind]), "lines": [], "head": true, "of": kind}]
	for cell: Dictionary in list.slice(0, GRID_CELLS):
		var row := cell.duplicate()
		row["of"] = kind
		col.append(row)
	return col
