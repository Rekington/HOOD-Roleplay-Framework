extends Node
## The Herald's pages (switch `herald_blocks`): set pages in a fixed order, the same in every edition, each with one job
## and a grand heading: seven, and one more for each stock exchange the edition knows (`exchanges`: two, so nine pages).
## The choice of what goes on them, the text fit and the columns that end together, all measured with the width table of
## the game's own two fonts. MIT License, Copyright (c) 2026 Rekington.
## TWO EQUAL COPIES: hood_rp/views/newspaper_templates.gd (the sheet) and hood_rp_server/data/herald_layout.gd (the
## writer). Change both, byte for byte, like item_shapes.gd. Pure and static: the same edition always gives the same
## pages and the same lines. The client loads it as a piece (setup does nothing).
## Order: Rekington, 2026-12-22 (set pages, no redundant information, no random gaps, a grand heading on every page).
## Docs: docs/herald_blocks.md.
##
## The server calls build(edition, memory, info) after the writer. It
##   1. tidies the news (tidy): one story for each fact, company and head, and no story against the share table;
##   2. gives every story its one home page; the front only teases, with a page number;
##   3. fills each page: its news, then its own tables, then standing notices, picks the text size (SIZE_LEAST to
##      SIZE_MOST) at which each column is full, and spreads what is left over the gaps and the lines; an exchange's page
##      has every company of it, however many (_exchange_page);
##   4. writes the pages into the edition: `layout` {blocks: VERSION, front: "pages", pages: [{id, name, kind, secs,
##      blocks: [{kind, ref, r: [x, y, w, h], s, l, ...}]}]}, `fillers` (the boxes), `art`, `index`.
## The sheet (views/newspaper_flow.gd) draws every block with compose(), the same function that measured it, and never
## decides anything. An edition without pages of a version it can draw (OLD_VERSIONS) is given them there by the same build.

## The version of the pages, and the older ones that are still drawn exactly as they were printed. An edition made by any
## other version is laid out again on the sheet.
const VERSION := "3"
const OLD_VERSIONS := ["2"]    # seven pages, before the exchanges had pages of their own

# ------------------------------------------------------------------ the page

const PAGE := Vector2(1080, 1440)
const MARGIN := 52.0
const LIVE_W := 976.0
const GUT := 32.0
const COL_W := 472.0
const FRONT_TOP := 274.0       # under the masthead
const TOP := 246.0             # under a page's heading
const BOTTOM := 1346.0         # the last line of the columns; the foot line is under it
const FOLD := 720.0
const CLASS_SIZE := {"A": 96, "B": 78, "C": 64, "D": 54, "E": 44}   # the lead's head by class (herald_lead.gd, the plain layout)
const CLASS_LINES := {"A": 2, "B": 2, "C": 3, "D": 3, "E": 3}
const HEAD_MIN := 28           # no head is ever smaller
const SMALL_MIN := 20          # nothing on the paper is ever smaller
const SIZE_LEAST := 24         # body text
const SIZE_LIKED := 28
const SIZE_MOST := 36
const GAP := 30.0              # between two blocks, a thin rule in the middle
const GAP_MORE := 22.0         # what a gap may grow by
const LEAD_MORE := 0.18        # what a line's height may grow by
const EXCHANGES_MOST := 4      # pages for the stock exchanges
const EXCHANGE_AT := 3         # the first of them stands behind Crime and Courts, so that two face each other
const DAYS_KEPT := 7           # closes and days the memory keeps
const LOOKS_KEPT := 35
const BUILD_MS := 5000         # of work, when info.budget_ms says nothing: never reached, it only ends what went wrong
const LEAD_WHOLE := 2          # a lead of this many sentences is told on the front and nowhere else
const LEAD_CHARS := 220        # and of no more letters
const TEASE_CHARS := 170       # what a teaser may tell of its page, at least a sentence
const EMPTY_MOST := 0.07       # the biggest empty rectangle a page may have, a share of its live area (empty_of)

## The pages, always these, always in this order; the exchanges' own come in at EXCHANGE_AT (pages_of). secs: the
## sections of the edition whose stories live here. tag: the name where there is little room (the front's teasers).
const PAGES := [
	{"id": "front", "name": "The Brookhatten Herald", "short": "Front Page", "tag": "Front", "secs": ["front"], "motto": ""},
	{"id": "city", "name": "City News", "short": "City News", "tag": "City News", "secs": ["city", "corrections"],
		"motto": "The streets, the weather and the work of the city"},
	{"id": "crime", "name": "Crime and Courts", "short": "Crime and Courts", "tag": "Crime", "secs": ["police"],
		"motto": "From the public record, and only from the public record"},
	{"id": "markets", "name": "Markets and Business", "short": "Markets and Business", "tag": "Business", "secs": ["markets", "business"],
		"motto": "Every share on the table and every shop in the street"},
	{"id": "property", "name": "Property and Motors", "short": "Property and Motors", "tag": "Property", "secs": ["property", "transport"],
		"motto": "A roof for the night and four wheels for the day"},
	{"id": "life", "name": "Life and Puzzles", "short": "Life and Puzzles", "tag": "City Life", "secs": ["life", "back", "letters", "statements"],
		"motto": "The people of Brookhatten, their letters and a quiet half hour"},
	{"id": "classifieds", "name": "Classifieds", "short": "Classifieds", "tag": "Classifieds", "secs": ["classifieds", "smallads", "adverts"],
		"motto": "Wanted, for sale, lost and found"},
]
## What Markets and Business is for once the shares have pages of their own.
const MARKETS_MOTTO := "The shops, the trade and the money that goes over the counter"
## Where a front story lives when nobody says so, by its family.
const HOME_OF := {"mover": "markets", "market": "markets", "run": "markets", "slide": "markets", "low": "markets",
	"high": "markets", "lots": "markets", "block": "markets", "bankrupt": "markets", "shop_hands": "business",
	"shop_back": "business", "closed": "business", "robbery": "police", "heist": "police", "wave": "police",
	"arrest": "police", "arrests": "police", "tickets": "police", "stolen": "police", "atm": "police", "named": "police",
	"follow": "police", "pound": "transport", "found": "transport", "wardens": "transport", "week": "city"}
const READER_SECS := ["letters", "statements", "adverts"]
const CELL_SECS := ["classifieds", "smallads"]
## Families whose lines are a list with prices: printed as a table.
const TABLE_FAMILIES := ["tolet", "showroom", "fines"]
## The picture slots: width over height of each kind (data/herald_photo_spots.gd SLOTS has the same shapes). In page pixels:
## LEAD-S 600 wide, PHO-W 976 (over the whole page), PHO-M 640 (a wide column), PHO 472 (half a page), PHO-T 472
## and upright, PHO-S 304 (a narrow column).
const PHOTO_SHAPE := {"LEAD-S": 1.756, "PHO": 1.578, "PHO-W": 2.568, "PHO-M": 1.756, "PHO-T": 0.76, "PHO-S": 1.25}
## The kinds the photo store may have nothing for: what a build may use of each shape is info.slots {wide, tall, small}.
const RARE := {"PHO-W": "wide", "PHO-T": "tall", "PHO-S": "small"}
## What one paper can ask of them at most: what modules/herald_photos.gd can_fill is asked before the pages are laid out.
const ASK := ["PHO-W", "PHO-W", "PHO-W", "PHO-T", "PHO-S", "PHO-S", "PHO-S"]
const CAPTION_LINES := 2       # the room under every picture: a photo that comes later may have more words than its drawing

# ------------------------------------------------------------------ the bank of layouts

const TINT_PAD := 14.0         # around the words of a tinted column
## How an inside page can be arranged. w: the widths of its columns; pics: [kind, column, place: 0 at the top, 1 after the
## column's first block, 2 at the foot]; top, foot: what stands over the whole width there (a picture kind, "lead": the
## page's first story, "table": its longest table); tint: the column with a tinted ground, for short things and no story;
## drop: the first story opens with a large letter. The page's heading is over all of it, whatever the layout.
const INSIDE := {
	"plain": {"w": [472.0, 472.0], "pics": [["PHO", 1, 0]]},
	"wide_top": {"w": [472.0, 472.0], "top": "PHO-W", "pics": []},
	"wide_foot": {"w": [472.0, 472.0], "foot": "PHO-W", "pics": [], "drop": true},
	"middle": {"w": [472.0, 472.0], "pics": [["PHO", 0, 1]]},
	"low": {"w": [472.0, 472.0], "pics": [["PHO", 0, 2]], "drop": true},
	"pair": {"w": [472.0, 472.0], "pics": [["PHO", 0, 0], ["PHO", 1, 2]]},
	"tall": {"w": [472.0, 472.0], "pics": [["PHO-T", 0, 0]]},
	"side_box": {"w": [640.0, 304.0], "pics": [["PHO-M", 0, 0]], "tint": 1},
	"rail": {"w": [304.0, 640.0], "pics": [["PHO-M", 1, 2]], "tint": 0, "drop": true},
	"three": {"w": [304.0, 304.0, 304.0], "pics": [["PHO-S", 1, 0]]},
	"notes": {"w": [304.0, 304.0, 304.0], "pics": [], "tint": 1},
	"trio": {"w": [304.0, 304.0, 304.0], "pics": [["PHO-S", 0, 0], ["PHO-S", 2, 2]]},
	"lead": {"w": [472.0, 472.0], "top": "lead", "pics": [["PHO", 1, 2]]},
	"words": {"w": [640.0, 304.0], "top": "lead", "pics": [], "tint": 1},
	"table": {"w": [472.0, 472.0], "foot": "table", "pics": [["PHO", 1, 0]]},
}
## The Classifieds: the city's own notices always in the first column, the readers' coded ones always in the last.
const CLASSIFIED := {
	"c_plain": {"w": [472.0, 472.0], "pics": []},
	"c_three": {"w": [304.0, 304.0, 304.0], "pics": []},
	"c_boxes": {"w": [472.0, 472.0], "top": "boxes", "pics": []},
	"c_foot": {"w": [472.0, 472.0], "foot": "boxes", "pics": []},
}
const FRONTS := ["f_left", "f_right", "f_over", "f_under", "f_type", "f_two", "f_side"]
const LAST_RESORT := {"front": "f_left", "classifieds": "c_plain"}   # every other page: plain
const STEPS_MOST := 2000        # of one paper, against a step that never ends: nine pages take about 120
const TURNS_A_STEP := 2         # ways to share out a page in one step
const TRIES := 5               # layouts a page tries before it takes its last resort
const PAST := 2                # papers a page's own layout stays away for, where another fits
const GAP_LEFT := 24.0         # what may still be left between two blocks of a column after its gaps and lines grew
const CUT_MOST := 0.12         # of the sentences the plain layout can print, what another one may leave out
## What stands in a picture's place until there is a photo: the drawing (views/newspaper_flow.gd) and its line.
const DRAWN := {"city": ["day:", "The roofs of the city by day."], "crime": ["night:", "The city by night."],
	"markets": ["fog:", "The city in the fog."], "property": ["rain:", "The city in the rain."],
	"life": ["water:", "The city from across the water."]}
const DRAWN_TOO := {"city": ["night:", "The streets after the shops close."], "crime": ["rain:", "Wet streets after dark."],
	"markets": ["water:", "The harbour side of the city."], "property": ["night:", "Lit windows on a quiet night."],
	"life": ["fog:", "A grey morning in the city."]}   # a page's second picture
const NUMBERS := ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]

## Standing notices: true every day, from the city's own guide, in turn (the edition's number picks where each page
## starts). [title, line, ...]. A notice is on one page of an edition and no line of it is anywhere else.
const NOTICES := {
	"city": [
		["Getting about", "Call a taxi from the Services app on your phone. A driver has to be on duty, and the meter counts the distance.",
			"New arrivals ride free for their first two hours. The city pays the driver."],
		["Your neighbours", "People live behind many of the city's doors. Stand at one, knock and see who answers.",
			"Ask whether anything needs doing. Some have a small job, paid in cash."],
		["The bank keeps it safe", "Everybody has a vault at the bank. Ask the clerk at the counter to open it.",
			"Pay that does not fit in your pockets waits there for you."],
		["Wash day", "Work makes clothes dirty. The Spin Cycle Laundromat washes them while you wait or walk."],
		["Lost your phone?", "The bank and the hardware store sell new ones, each with a number of its own.",
			"Without a phone in your pocket there are no apps, no calls and no jobs."],
		["Lights out?", "Maintenance crews mend broken lamps and power faults while they are on duty.",
			"Anybody with the licence can join them in the Jobs app."],
		["Looking for work?", "Couriers, trash collectors, locksmiths, cabbies and maintenance crews are all wanted.",
			"The Jobs app shows the work, the pay and where to start. A first licence is free."],
	],
	"crime": [
		["Paying a ticket", "Tickets wait in the Economy app, under Agreements, Bills. Pay them there.",
			"A ticket that is not paid becomes a warrant."],
		["If your car is stolen", "Open Vehicles on your phone and report it. The police then know what to look for."],
		["If you are hurt", "Lie still. Medics and police officers on duty can get you up again.",
			"The bill comes later, in the Economy app."],
		["Join the force", "The police take people with a clean record. Ask from Contacts on your phone.",
			"Officers are paid by rank and get a uniform, a radio and a car."],
		["Join the medics", "The medics are looking for hands. A clean record is all they ask.",
			"On duty, every call for help rings your phone."],
		["Stopped by an officer?", "Hands up means you give up. You can walk, and nothing else.",
			"An officer may write a ticket, serve a warrant or make an arrest."],
		["Lock your door", "A leased door and a parked car both have a lock. Use it, every time.",
			"Lost a house key? Change the locks from inside, in the Leases app."],
	],
	"markets": [
		["How to buy a share", "The clerk at First Midtown Bank has the whole table. Ask for Stocks and Shares.",
			"A price can fall as well as rise."],
		["Borrowing money", "After some hours in the city the bank clerk may lend you money. It is paid back in five payments."],
		["A shop of your own", "Many of the city's shops and bars are for sale. The Leases app lists them, under Businesses.",
			"A shop starts closed and empty, so keep money for stock. One to a person."],
		["Going, going, gone", "The Economy app has an Auctions page. Anybody may bid.",
			"The attendant on Deck Street takes in what you want to sell."],
		["Goods on the road", "Shops need stock and couriers carry it. Shop deliveries are in the Jobs app, under Courier."],
		["The pawnbroker", "The pawnbroker sells what you leave with him, slowly and for a little less."],
		["Hired hands", "A shop owner can take on staff. Ask the owner of a shop you like."],
	],
	"property": [
		["How to rent", "Flats and garages are in the Leases app, paid in cash, one city day at a time.",
			"You may hold two places at once, and renew either whenever you like."],
		["When a lease ends", "What was inside goes to your vault at the bank. Nothing is thrown away."],
		["A key for a friend", "The hardware store copies keys to a home you lease, three at most.",
			"A key opens the doors and the cupboards, so mind who carries one."],
		["Buying a car", "The dealer takes cash, or a deposit now and the rest in payments from your bank."],
		["Selling a car", "Stand beside it with the buyer and agree a price. The papers change hands on the spot."],
		["Insure it", "The Economy app insures a car, or what is in your home. You pay a little every week."],
		["Moving in", "Only the person on the lease may furnish a home. The hardware store sells tools, parts and computers."],
	],
	"life": [
		["Write to the editor", "Letters are taken at any counter that sells the Herald. Say it well and say it briefly."],
		["The Herald at home", "With a computer and a line you can read this paper on the HOOD Browser as well."],
		["A computer at home", "The hardware store sells the parts. Place it, give it power and press the button.",
			"The Help program explains the rest."],
		["Old copies", "Keep your Herald. A copy says for good what it said on the day."],
		["Out for the evening", "The street bars have stools, a radio and somebody to talk to."],
		["Say hello", "Strangers stay strangers until they say their names. Introduce yourself."],
		["Make it yourself", "A crafting bench and a blueprint make many things a shop will not sell you."],
	],
	"classifieds": [
		["Place a small ad", "Small ads are taken at any counter that sells the Herald, for the very next paper."],
		["Box numbers", "A box number is an address at the Herald. Leave your answer at any of our counters."],
		["Say it in print", "Shops and societies may buy a boxed advert on this page. Ask where you bought this copy."],
		["Where to look", "Things for sale are on the Market in the Economy app. Jobs are on the board in the Jobs app."],
		["Before you buy", "See it first, count it twice and pay once. The Herald only prints what it is told."],
		["Clubs and societies", "Your club can have its line on this page. Tell us where you meet and who may come."],
		["Found something?", "Tell the city what you found and where. Somebody is looking for it."],
	],
}


func setup(_hood, _net) -> void:
	pass


## The exchanges an edition has pages for (`exchanges`, made at press time by the server's data/herald_exchanges.gd): only
## those with a company on them. [] in an edition from before they had pages.
static func exchanges_of(edition: Dictionary) -> Array:
	var out: Array = []
	var list: Variant = edition.get("exchanges")
	if list is Array:
		for ex: Variant in list:
			if ex is Dictionary and (ex as Dictionary).get("companies") is Array and not (ex["companies"] as Array).is_empty() and out.size() < EXCHANGES_MOST:
				out.append(ex)
	return out


## The pages of an edition in their order: PAGES, and one for each of its exchanges.
static func pages_of(edition: Dictionary) -> Array:
	var out: Array = PAGES.duplicate()
	var list := exchanges_of(edition)
	if list.is_empty():
		return out
	for p in out.size():
		if String(out[p]["id"]) == "markets":
			out[p] = (out[p] as Dictionary).duplicate()
			out[p]["motto"] = MARKETS_MOTTO
	for i in list.size():
		var name := String(list[i].get("name", ""))
		out.insert(EXCHANGE_AT + i, {"id": "exchange_" + String(list[i].get("id", str(i))), "name": name + " Exchange", "short": name + " Exchange",
			"tag": name, "secs": [], "motto": String(list[i].get("about", "")).trim_suffix("."), "x": i})
	return out


## Can the pages an edition carries be drawn as they are?
static func can_draw(layout: Variant) -> bool:
	if not layout is Dictionary or not (layout as Dictionary).get("pages") is Array:
		return false
	var made := String((layout as Dictionary).get("blocks", ""))
	return made == VERSION or made in OLD_VERSIONS


# ------------------------------------------------------------------ the width table and lines

static var _widths := {}    # size * 2 (+ 1 for the title font) -> {character: advance}, made from the game's own fonts on first use
static var _words := {}     # the same key -> {word: width}, so a word is measured once per font and size
static var _wraps := {}     # the same key and the width -> {text: its lines}: a text is measured many times while a page is fitted
static var builds := 0       # papers laid out since the start; the checks count theirs
static var _wrapped := 0    # how many of those are kept
static var _measuring := false   # compose() only tells the height: nothing is written down
const WORDS_CACHED := 20000  # the word cache is emptied past this many words in one table
const WRAPS_CACHED := 6000


static func font_of(title: bool) -> Font:
	return UITheme.font_title() if title else UITheme.font_body()


## Line height for a size: heads 1.1 times, everything else 1.23 times (6.3).
static func pitch(text_size: int, title: bool) -> float:
	return text_size * (1.1 if title else 1.23)


static func _table(text_size: int, title: bool) -> Dictionary:
	var key := text_size * 2 + int(title)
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
	for ch: String in text:
		var known: Variant = table.get(ch)
		w += float(known) if known != null else _advance_in(table, ch, text_size, title)
	return w


static func _words_of(text_size: int, title: bool) -> Dictionary:
	var key := text_size * 2 + int(title)
	var cache: Variant = _words.get(key)
	if cache == null or (cache as Dictionary).size() > WORDS_CACHED:
		cache = {}
		_words[key] = cache
	return cache


## Measures the letters of one text size ahead, so that the first paper of a server does not pay for them: call it with 0,
## 1, 2... in frames of their own until it says false.
static func warm(step: int) -> bool:
	var text_size := SMALL_MIN + step * 2
	if text_size > 64:
		return false
	for title: bool in [false, true]:
		for code in range(32, 127):
			advance(char(code), text_size, title)
	return true


## One word's width, measured once per font and size.
static func word_width(word: String, text_size: int, title: bool) -> float:
	var cache := _words_of(text_size, title)
	var known: Variant = cache.get(word)
	if known != null:
		return float(known)
	var w := width_of(word, text_size, title)
	cache[word] = w
	return w


## The text broken into lines no wider than `width`, as the sheet draws them. A word wider than the line is broken.
## Each word is measured once (word_width) and the line's width is kept as it grows, so a text costs its word count.
static func wrap_text(text: String, width: float, text_size: int, title: bool) -> PackedStringArray:
	var key := int(round(width * 10.0)) * 1000 + text_size * 2 + int(title)
	var kept: Variant = _wraps.get(key)
	if kept == null:
		kept = {}
		_wraps[key] = kept
	var known: Variant = (kept as Dictionary).get(text)
	if known != null:
		return known
	_wrapped += 1
	if _wrapped > WRAPS_CACHED:
		_wraps.clear()
		_wrapped = 0
		kept = {}
		_wraps[key] = kept
	var made := _wrap(text, width, text_size, title)
	(kept as Dictionary)[text] = made
	return made


static func _wrap(text: String, width: float, text_size: int, title: bool) -> PackedStringArray:
	var words := _words_of(text_size, title)
	var out := PackedStringArray()
	var room := width * 0.98   # the drawn line is shaped: a little room for kerning
	var space := advance(" ", text_size, title)
	for para: String in text.split("\n"):
		var line := ""
		var line_w := 0.0
		for word: String in para.split(" ", false):
			var known: Variant = words.get(word)
			var w := float(known) if known != null else word_width(word, text_size, title)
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



# ------------------------------------------------------------------ small tools

static func _small(s: int) -> int:
	return maxi(SMALL_MIN, int(round(s * 0.8)))


static func number(value: int) -> String:
	return String(NUMBERS[value]) if value >= 0 and value < NUMBERS.size() else str(value)


static func _count_of(value: int, one: String, more: String) -> String:
	return "%s %s" % [number(value), one if value == 1 else more]


static func _cap(text: String) -> String:
	return text.left(1).to_upper() + text.substr(1)


static func money(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-$" if value < 0 else "$") + digits + out


static func change_words(c: float) -> String:
	if c >= 0.05:
		return "up %.1f%%" % c
	if c <= -0.05:
		return "down %.1f%%" % -c
	return "level"


static func family_of(id: String) -> String:
	for sep: String in [":", "-"]:
		if id.contains(sep):
			return id.get_slice(sep, 0)
	return id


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


# ------------------------------------------------------------------ 1. tidy: one story for each fact

const UP_WORDS := ["climb", "good news", "in demand", "buyers", "on the way up", "gain", "edges up", "rise", "rose", "firms",
	"up again", "keeps rising", "a new high", "its highest"]
const DOWN_WORDS := ["slip", "bad news", "loses ground", "sellers", "on the way down", "falls", "fell", "eases", "drops",
	"keeps falling", "a new low", "its lowest", "sinks", "slides"]
const BIGGEST := ", the biggest move on the table"


## 1 when a share story's head says up, -1 down, 0 when it says neither.
static func way_of(head: String) -> int:
	var low := head.to_lower()
	for word: String in DOWN_WORDS:
		if low.contains(word):
			return -1
	for word: String in UP_WORDS:
		if low.contains(word):
			return 1
	return 0


## The company of the share table a head is about, {} when none.
static func _company_in(head: String, market: Array) -> Dictionary:
	for row: Variant in market:
		if row is Dictionary and String((row as Dictionary).get("name", "")) != "" and head.contains(String(row["name"])):
			return row
	return {}


## Makes the edition say each thing once, in place: a company, a head and a story id have one story (the first in the
## paper's own order stays, a share's own move before a rumour about it), a share story that says up while the table
## says down tells both truths instead, and only the share that moved most is called the biggest move. What a dropped
## rumour told goes into the story that stays when it points the same way.
static func tidy(edition: Dictionary) -> int:
	var market: Array = edition.get("market", []) if edition.get("market") is Array else []
	var most := 0.0
	for row: Variant in market:
		if row is Dictionary:
			most = maxf(most, absf(float((row as Dictionary).get("change", 0.0))))
	var heads := {}
	var ids := {}
	var lines := {}   # every sentence printed so far: a closing line is in one story of an edition only
	var by_company := {}
	var dropped := 0
	for pass_no in 2:   # first the stories about a move, then the rumours, so the move stays whatever stands first
		for section: Variant in edition.get("sections", []):
			if not section is Dictionary or String((section as Dictionary).get("id", "")) in READER_SECS + CELL_SECS:
				continue
			var keep: Array = []
			for article: Variant in (section as Dictionary).get("articles", []):
				if not article is Dictionary:
					continue
				var a: Dictionary = article
				var head := String(a.get("head", ""))
				var id := String(a.get("story", ""))
				var rumour := family_of(id) == "market"
				if (pass_no == 1) != rumour:
					keep.append(a)
					continue
				var body: Array = a.get("body", []) if a.get("body") is Array else [str(a.get("body", ""))]
				if heads.has(head.to_lower()) or (id != "" and ids.has(id)):
					dropped += 1
					continue
				var row := _company_in(head, market)
				if not row.is_empty() and (rumour or String((section as Dictionary).get("id", "")) in ["markets", "front"]):
					var name := String(row["name"])
					var change := float(row.get("change", 0.0))
					var way := way_of(head)
					if by_company.has(name):
						var first: Dictionary = by_company[name]
						if rumour and not body.is_empty() and way * change > 0.0:
							(first["body"] as Array).insert(mini(1, (first["body"] as Array).size()), body[0])
						dropped += 1
						continue
					if rumour and way * change < -0.05 and not body.is_empty():
						var fell := change < 0.0
						a["head"] = "%s %s despite %s news" % [name, "falls" if fell else "rises", "good" if fell else "bad"]
						a["body"] = [body[0], "The share still %s %.1f percent since the last paper." % ["fell" if fell else "rose", absf(change)]]
						head = String(a["head"])
					if absf(change) < most - 0.05:
						for i in body.size():
							if String(body[i]).contains(BIGGEST):
								a["body"][i] = String(body[i]).replace(BIGGEST, "")
					by_company[name] = a
				heads[head.to_lower()] = true
				ids[id] = true
				var own: Array = []
				for part: Variant in a.get("body", []) if a.get("body") is Array else [a.get("body", "")]:
					var left := PackedStringArray()
					for s: String in sentences([part]):
						if not lines.has(s) or own.is_empty() and left.is_empty() or s.length() < 24:
							left.append(s)
						lines[s] = true
					if not left.is_empty():
						own.append(" ".join(left))
				a["body"] = own
				keep.append(a)
			(section as Dictionary)["articles"] = keep
	var sections: Array = []
	for section: Variant in edition.get("sections", []):
		if section is Dictionary and not ((section as Dictionary).get("articles", []) as Array).is_empty():
			sections.append(section)
	edition["sections"] = sections
	return dropped


# ------------------------------------------------------------------ 2. what goes on each page

## The pages of `edition`, written into it (see the top). `mem`: {looks, days, closes}. info: {ranks: {story: {score,
## home}}, stories: {id: {family, district}}, snap: what the city shows (modules/newspaper.gd _modules_snapshot), sale:
## the last paper's sale line, day: the day's counts}. All of it may be missing: then the page's notices do the work.
## Returns {look, ms, pages: [the fit of each page]} or {slow: true}. In one go: the sheet and the checks. The press takes
## begin() and step(), a few steps a frame (modules/newspaper.gd _lay_out).
static func build(edition: Dictionary, mem: Dictionary, info: Dictionary) -> Dictionary:
	var job := begin(edition, mem, info)
	for turn in STEPS_MOST:
		if step(job):
			break
	var made: Dictionary = job["made"]
	return made if not made.is_empty() else {"look": {}, "slow": true, "ms": int(job["ctx"]["worked"] / 1000.0)}


## The same work in steps: begin(), then step() until it says true; what came of it is job.made, as build() returns it.
## `edition` is written to all the way through and is whole only at the end: give it a copy when anybody could read it.
## info.budget_ms counts the time worked, not what goes by between the steps.
static func begin(edition: Dictionary, mem: Dictionary, info: Dictionary) -> Dictionary:
	var since := Time.get_ticks_usec()
	builds += 1
	tidy(edition)
	edition["fillers"] = []   # the boxes of these pages; compose() reads them here from the first one on
	var ctx := _context(edition, mem, info)
	ctx["mapped"] = String((ctx["lead"] as Dictionary).get("district", "")) != ""   # one map a paper: the front's, when its story has a district
	ctx["budget"] = int(info.get("budget_ms", BUILD_MS)) * 1000
	ctx["worked"] = Time.get_ticks_usec() - since
	ctx["from"] = 0
	return {"ctx": ctx, "ed": edition, "p": 1, "page": {}, "pages": [], "fits": [], "made": {}}


## One step: a page's material, one layout tried, an exchange's page, or the end. True when there is no more.
static func step(job: Dictionary) -> bool:
	if not (job["made"] as Dictionary).is_empty():
		return true
	var ctx: Dictionary = job["ctx"]
	ctx["from"] = Time.get_ticks_usec()
	var list: Array = ctx["pages"]
	var p := int(job["p"])
	var made := {}
	if p >= list.size():   # the front last: it teases what the others hold
		made = _front_step(ctx, job["page"])
	elif (list[p] as Dictionary).has("x"):
		made = _exchange_page(ctx, p)
	else:
		made = _inside_step(ctx, p, job["page"])
	if not made.is_empty():
		job["page"] = {}
		if p < list.size():
			(job["pages"] as Array).append(made["page"])
			(job["fits"] as Array).append(made["fit"])
			job["p"] = p + 1
		else:
			(job["pages"] as Array).push_front(made["page"])
			(job["fits"] as Array).push_front(made["fit"])
			_finish(job)
	ctx["worked"] = int(ctx["worked"]) + Time.get_ticks_usec() - int(ctx["from"])
	ctx["from"] = 0
	if (job["made"] as Dictionary).is_empty():
		if int(ctx["worked"]) > int(ctx["budget"]):
			job["made"] = {"look": {}, "slow": true, "ms": int(int(ctx["worked"]) / 1000.0)}
	else:
		job["made"]["ms"] = int(int(ctx["worked"]) / 1000.0)
	return not (job["made"] as Dictionary).is_empty()


## Every page is there: into the edition.
static func _finish(job: Dictionary) -> void:
	var ctx: Dictionary = job["ctx"]
	var edition: Dictionary = job["ed"]
	var list: Array = ctx["pages"]
	var pages: Array = job["pages"]
	var index: Array = []
	for p in range(1, list.size()):
		index.append([String(list[p]["short"]), p + 1])
	edition["layout"] = {"blocks": VERSION, "front": "pages", "bits": {}, "pages": pages}
	edition["boxes"] = []
	edition["fillers"] = _in_use(ctx["fillers"], pages)
	edition["art"] = ctx["art"]
	edition["index"] = index
	edition.erase("ear")
	var lead: Dictionary = ctx["lead"]
	if not lead.is_empty():
		edition["lead"] = {"id": lead["id"], "family": lead["family"], "tier": lead["tier"],
			"class": class_of(int(lead["score"]), int(lead["tier"])), "player": int(lead["tier"]) == 1, "late": false}
	else:
		edition["lead"] = {}
	job["made"] = {"look": {"n": int(edition.get("n", 0)), "front": "pages", "bits": {}, "how": ctx["how"]}, "ms": 0, "pages": job["fits"]}


static func _context(edition: Dictionary, mem: Dictionary, info: Dictionary) -> Dictionary:
	var ranks: Dictionary = info.get("ranks", {})
	var stories: Dictionary = info.get("stories", {})
	var arts: Array = []
	var lead := {}
	var pages := pages_of(edition)
	var sections: Array = edition.get("sections", [])
	for s in sections.size():
		var section: Dictionary = sections[s]
		var sec := String(section.get("id", ""))
		var list: Array = section.get("articles", [])
		for i in list.size():
			var a: Dictionary = list[i]
			var id := String(a.get("story", ""))
			var rank: Dictionary = ranks.get(id, {})
			var story: Dictionary = stories.get(id, {})
			var family := String(story.get("family", family_of(id)))
			var quiet: bool = family in ["quiet", "first"]
			var home := sec
			if sec == "front" and not quiet:
				home = String(rank.get("home", ""))
				if home == "" or home == "front":
					home = String(HOME_OF.get(family, "city"))
					if home == "city" and not _company_in(String(a.get("head", "")), edition.get("market", [])).is_empty():
						home = "markets"
			var page := 0 if quiet and sec == "front" else page_of(pages, home)
			var row := {"ref": "a:%d:%d" % [s, i], "a": a, "id": id, "sec": sec, "home": home, "page": page, "family": family,
				"score": int(rank.get("score", 30)), "tier": int(rank.get("tier", 0 if quiet else 3)),
				"district": String(story.get("district", ""))}
			if home == "markets":
				row["px"] = _exchange_no(edition, pages, String(a.get("head", "")))   # the page with that share's price
			arts.append(row)
			if sec == "front" and lead.is_empty() and not a.has("label"):
				lead = row
	if not lead.is_empty() and int(lead["page"]) > 0 and sentences((lead["a"] as Dictionary).get("body", [])).size() <= LEAD_WHOLE \
			and " ".join(sentences((lead["a"] as Dictionary).get("body", []))).length() <= LEAD_CHARS:
		lead["more"] = lead["page"]   # so short that the front has all of it: its own page does not print it again
		if int(lead.get("px", 0)) > 0:
			lead["more"] = int(lead["px"]) - 1   # a share: its graph and its price are on the exchange's page
			lead["px"] = 0
		lead["page"] = 0
	return {"ed": edition, "n": int(edition.get("n", 0)), "mem": mem, "info": info, "arts": arts, "lead": lead, "pages": pages,
		"snap": info.get("snap", {}) if info.get("snap") is Dictionary else {}, "fillers": edition["fillers"], "art": {}, "tops": {}, "how": {}, "slots": ((info.get("slots", {}) as Dictionary).duplicate())}


## Only the boxes a page prints.
static func _in_use(boxes: Array, pages: Array) -> Array:
	var used := {}
	for page: Dictionary in pages:
		for b: Dictionary in page["blocks"]:
			used[String(b.get("ref", ""))] = true
	return boxes.filter(func(box: Dictionary) -> bool: return used.has("fill:" + String(box["id"])))


# ------------------------------------------------------------------ which layout

## The names a page tries, the best first. Numbers only, so that sixty editions can be checked without laying one out.
## suits: {name: how well it goes with what the page holds; one that is missing or 0 is never tried}. used: the layouts of
## this edition's other pages. past: this page's own layouts, the oldest first. One of `used` is never given; one of the
## page's last PAST comes after all the others; among the rest what suits, then what was away longest.
static func ranked(suits: Dictionary, used: Array, past: Array, turn: int) -> Array:
	var rows: Array = []
	var i := 0
	for name: String in suits:
		i += 1
		if float(suits[name]) <= 0.0 or used.has(name):
			continue
		var ago := 12
		for k in past.size():
			if String(past[past.size() - 1 - k]) == name:
				ago = mini(ago, k + 1)
				break
		var points := float(suits[name]) * 2.0 + ago + posmod(turn * 5 + i * 7, 11) * 0.25 - (1000.0 if ago <= PAST else 0.0)
		var at := rows.size()
		while at > 0 and float(rows[at - 1][1]) < points:
			at -= 1
		rows.insert(at, [name, points])
	return rows.map(func(row: Array) -> String: return row[0])


## The layouts a page had in the papers before, the oldest first.
static func _past(ctx: Dictionary, id: String) -> Array:
	var out: Array = []
	var looks: Variant = (ctx["mem"] as Dictionary).get("looks")
	for look: Variant in (looks if looks is Array else []):
		if look is Dictionary and (look as Dictionary).get("how") is Dictionary and (look["how"] as Dictionary).has(id):
			out.append(String(look["how"][id]))
	return out


## The order for page `p` of this edition. info.how {page id: name}: that one first (the checks and the drawings).
static func _order(ctx: Dictionary, p: int, suits: Dictionary) -> Array:
	var id := String(ctx["pages"][p]["id"])
	var can := {}
	for name: String in suits:
		if _can_fill(ctx, name):
			can[name] = suits[name]
	var out := ranked(can, (ctx["how"] as Dictionary).values(), _past(ctx, id), int(ctx["n"]) + p * 3)
	var asked: Variant = (ctx["info"] as Dictionary).get("how")
	if asked is Dictionary and (asked as Dictionary).has(id):
		out.push_front(String(asked[id]))
	return out


## The picture kinds a layout has.
static func kinds_of(name: String) -> Array:
	match name:
		"f_left", "f_right":
			return ["LEAD-S"]
		"f_over", "f_under":
			return ["PHO-W"]
		"f_two":
			return ["PHO"]
		"f_side":
			return ["PHO-M"]
	var spec: Dictionary = INSIDE.get(name, {})
	var out: Array = []
	for edge: String in ["top", "foot"]:
		if PHOTO_SHAPE.has(String(spec.get(edge, ""))):
			out.append(spec[edge])
	for row: Array in spec.get("pics", []):
		out.append(row[0])
	return out


## can_fill's answers to ASK as info.slots: how many photos of each rare shape the store has for this paper.
static func stock_of(can: Array) -> Dictionary:
	var out := {}
	for i in mini(can.size(), ASK.size()):
		if can[i] is bool and bool(can[i]):
			out[RARE[ASK[i]]] = int(out.get(RARE[ASK[i]], 0)) + 1
	return out


## Has the photo store enough for a layout's pictures, after those of the pages before? The usual shape always counts as there.
static func _can_fill(ctx: Dictionary, name: String) -> bool:
	var need := {}
	for kind: String in kinds_of(name):
		if RARE.has(kind):
			need[RARE[kind]] = int(need.get(RARE[kind], 0)) + 1
	for shape: String in need:
		if int(ctx["slots"].get(shape, 0)) < int(need[shape]):
			return false
	return true


## Page `id` has this layout: its pictures are taken from the store's.
static func _take(ctx: Dictionary, id: String, name: String) -> void:
	ctx["how"][id] = name
	for kind: String in kinds_of(name):
		if RARE.has(kind):
			ctx["slots"][RARE[kind]] = int(ctx["slots"].get(RARE[kind], 0)) - 1


## Is there time for try number `tried` on page `p`? The first pages may not eat what the last ones need, and a build that
## is far behind takes the last resort at once.
static func _time_for(ctx: Dictionary, p: int, tried: int) -> bool:
	var whole := float(int(ctx["budget"]))
	return int(ctx["worked"]) + Time.get_ticks_usec() - int(ctx["from"]) < whole * ((0.25 if tried > 0 else 0.4) + 0.5 * p / maxf(1.0, (ctx["pages"] as Array).size()))


## How well each layout of the bank goes with what an inside page holds. facts: {area: its news and tables at the liked
## size, in square pixels, lead: the sentences of its first story, longest: those of its longest one, rows: of its longest
## table, stories: how many}. Numbers only.
static func suits_of(facts: Dictionary) -> Dictionary:
	var out := {}
	for name: String in INSIDE:
		var spec: Dictionary = INSIDE[name]
		var over := float(facts["area"]) / room_of(spec)
		var points := 4.0 - 6.0 * maxf(0.0, over - 0.95)
		if String(spec.get("top", "")) == "lead":
			if int(facts["lead"]) < 5:
				continue
			points += 2.0 if int(facts["lead"]) >= 8 else 1.0
		if String(spec.get("foot", "")) == "table":
			if int(facts["rows"]) < 6:
				continue
			points += 2.0
		if (spec["w"] as Array).size() == 3 and (int(facts["longest"]) > 9 or int(facts["rows"]) > 8):
			continue   # short notes only
		if name == "tall" and over > 1.0:
			continue
		if name == "words" and over > 1.0:
			points += 2.0   # the most room for words
		out[name] = maxf(0.2, points)
	return out


## What a layout leaves for words, in square pixels.
static func room_of(spec: Dictionary) -> float:
	var tall := BOTTOM - TOP
	var out := 0.0
	for w: float in spec["w"]:
		out += w * tall
	for pic: Array in spec["pics"]:
		out -= _pic_room(String(pic[0]), float(spec["w"][int(pic[1])]))
	for edge: String in ["top", "foot"]:
		if PHOTO_SHAPE.has(String(spec.get(edge, ""))):
			out -= _pic_room(String(spec[edge]), LIVE_W)
	return out


static func _pic_room(kind: String, w: float) -> float:
	return w * (w / float(PHOTO_SHAPE[kind]) + 60.0 + GAP)


static func suits_classified(facts: Dictionary) -> Dictionary:
	var out := {"c_plain": 3.0, "c_boxes": 3.0, "c_foot": 3.0}
	if int(facts["longest"]) <= 14:   # so many cells in a column of three
		out["c_three"] = 3.0
	return out


## facts: {class: of the lead ("" on a quiet day), said: its sentences, second: is there another story to stand beside it}.
static func suits_front(facts: Dictionary) -> Dictionary:
	var out := {}
	var cls := String(facts["class"])
	for name: String in FRONTS:
		out[name] = 3.0
	if cls in ["A", "B"]:   # grave news
		out["f_type"] = 6.0
		out["f_over"] = 4.0
	elif cls == "" or int(facts["said"]) < 2:
		out.erase("f_type")
	if not bool(facts["second"]):
		out.erase("f_two")
	return out


static func page_of(pages: Array, section: String) -> int:
	for p in range(1, pages.size()):
		if (pages[p]["secs"] as Array).has(section):
			return p
	return 1


## The number a page has in this edition (the front is 1), by its id.
static func _page_no(ctx: Dictionary, id: String) -> int:
	for p in (ctx["pages"] as Array).size():
		if String(ctx["pages"][p]["id"]) == id:
			return p + 1
	return 1


## The number of the exchange page that has the company a head is about, 0 for none.
static func _exchange_no(edition: Dictionary, pages: Array, head: String) -> int:
	var list := exchanges_of(edition)
	for p in pages.size():
		if (pages[p] as Dictionary).has("x") and not _company_in(head, list[int(pages[p]["x"])]["companies"]).is_empty():
			return p + 1
	return 0


## A box of an edition's own: kept in `fillers`, told by its id. kind "stand": the bot leaves it out.
static func _box(ctx: Dictionary, row: Dictionary) -> String:
	var list: Array = ctx["fillers"]
	row["id"] = "s%d" % (list.size() + 1)
	row["kind"] = "stand"
	list.append(row)
	return "fill:" + String(row["id"])


static func _kicker_of(row: Dictionary, page: Dictionary) -> String:
	var said := String((row["a"] as Dictionary).get("kicker", ""))
	if said != "":
		return said.to_upper()
	var titles := {"business": "THE SHOPS", "markets": "THE MARKET", "transport": "ON THE ROAD", "property": "TO LET",
		"corrections": "CORRECTION", "back": "PUZZLE", "life": "CITY LIFE", "police": "POLICE BEAT", "city": "THE CITY"}
	return String(titles.get(String(row["home"]), String(page["short"]).to_upper()))


## The words of a story from a list with prices ("Hatchback, $3,600.", "The Sedan: $7,200."): {intro, rows, end}, {} when
## fewer than two of its lines are like that.
static func table_of(article: Dictionary) -> Dictionary:
	var rows: Array = []
	var intro := ""
	var ends := PackedStringArray()
	for part: Variant in article.get("body", []):
		var line := String(part).strip_edges()
		var at := line.find("$")
		if at < 3 or line.length() > 110:
			if line.ends_with(":") and intro == "":
				intro = line.trim_suffix(":") + "."
			else:
				ends.append(line)
			continue
		var name := line.left(at).strip_edges()
		var price := line.substr(at).trim_suffix(".")
		var is_least := name.ends_with(" from")
		name = name.trim_suffix(" from").trim_suffix(":").trim_suffix(",")
		if name.ends_with(")"):   # "Pier Loft (a flat, Pier Street)": every line of a list the same way
			name = name.replace(" (", ", ").trim_suffix(")")
		if name.begins_with("The "):
			name = name.substr(4)
		if is_least:
			price = "from " + price
		rows.append([name, price])
	if rows.size() < 2:
		return {}
	return {"intro": intro, "rows": rows, "end": " ".join(ends)}


## Everything one inside page may hold: must (its news and its own tables, in order) and more (what fills it up).
static func _material(ctx: Dictionary, p: int) -> Dictionary:
	var must: Array = []
	var more: Array = []
	var ed: Dictionary = ctx["ed"]
	var snap: Dictionary = ctx["snap"]
	var page: Dictionary = ctx["pages"][p]
	var id := String(page["id"])
	var stories: Array = []
	var seen := {}     # table families this page has from its stories
	for row: Dictionary in ctx["arts"]:
		if int(row["page"]) != p or String(row["sec"]) in CELL_SECS or String(row["sec"]) in READER_SECS:
			continue
		stories.append(row)
	for i in range(1, stories.size()):   # the front's own story opens its page, the rest keep the paper's order
		if String(stories[i]["sec"]) == "front" and String(stories[0]["sec"]) != "front":
			var up: Dictionary = stories[i]
			stories.remove_at(i)
			stories.push_front(up)
	var pics: Array = []   # what stands in the picture slots until a photo comes: the first story's, and another one
	if DRAWN.has(id):
		for i in 2:
			var drawn: Array = DRAWN[id] if i == 0 else DRAWN_TOO[id]
			var pic := {"ref": "", "photos": [""], "art": String(drawn[0]) + str(int(ctx["n"]) * 7 + p + i * 100), "cap": drawn[1], "cl": CAPTION_LINES}
			if i < stories.size():
				pic["ref"] = stories[i]["ref"]
				if not bool(ctx["mapped"]) and String(stories[i]["district"]) != "" and (pics.is_empty() or not (pics[0] as Dictionary).has("map")):
					pic["map"] = stories[i]["district"]
			pics.append(pic)
	var first := true
	for row: Dictionary in stories:
		var a: Dictionary = row["a"]
		if String(row["family"]) in TABLE_FAMILIES:
			var t := table_of(a)
			if not t.is_empty():
				seen[String(row["family"])] = true
				must.append({"kind": "TABLE", "ref": _box(ctx, {"title": String(a.get("head", "")), "intro": t["intro"], "rows": t["rows"],
					"caption": t["end"]}), "tease": _table_tease(String(row["family"]), t["rows"])})
				first = false
				continue
		var count := sentences(a.get("body", [])).size()
		var b := {"kind": "STORY", "ref": row["ref"], "k": _kicker_of(row, page), "from": 0, "to": count, "big": first, "story": true}
		if int(row.get("px", 0)) > 0:
			b["px"] = int(row["px"])
		must.append(b)
		first = false
	match id:
		"city":
			_city(ctx, must, more, stories.is_empty())
		"crime":
			if stories.is_empty():
				must.append({"kind": "LIST", "big": true, "ref": _box(ctx, {"title": "A quiet beat",
					"lines": ["The Herald has no crime to print since the last paper.", "Long may it last."]})})
			_figures_box(ctx, must)
			if not seen.has("fines"):
				var fines: Array = []
				for row: Variant in snap.get("offences", []):
					if row is Array and (row as Array).size() == 3:
						fines.append([String(row[0]), "%s to %s" % [money(int(row[1])), money(int(row[2]))]])
				if fines.size() >= 2:
					more.append({"kind": "TABLE", "ref": _box(ctx, {"title": "What the fines are", "rows": fines.slice(0, 12), "caption": "The city's own list."})})
		"markets":
			if exchanges_of(ed).is_empty():
				_markets(ctx, must, more)
			else:
				_trade(ctx, must, more, stories.is_empty())
		"property":
			_property(ctx, must, more, seen)
		"life":
			_life(ctx, must, more)
		"classifieds":
			_classifieds(ctx, must, more)
	var notes: Array = NOTICES[id]
	for i in notes.size():
		var note: Array = notes[posmod(int(ctx["n"]) + i, notes.size())]
		more.append({"kind": "LIST", "note": true, "ref": _box(ctx, {"title": String(note[0]), "lines": note.slice(1)})})
	return {"must": must, "more": more, "pics": pics}


static func _table_tease(family: String, rows: Array) -> String:
	if family == "tolet":
		return "%s free, from %s a day." % [_cap(_count_of(rows.size(), "place", "places")), String(rows[0][1]).get_slice(" ", 0)]
	if family == "showroom":
		return "%s at the dealer, from %s." % [_cap(_count_of(rows.size(), "car", "cars")), String(rows[0][1]).get_slice(" ", 0)]
	return ""


static func _city(ctx: Dictionary, must: Array, more: Array, quiet: bool) -> void:
	var ed: Dictionary = ctx["ed"]
	var snap: Dictionary = ctx["snap"]
	var text := String(ed.get("weather", ""))
	var lines: Array = [text if text != "" else "No rain and no fog worth a line since the last paper."]
	var wet := 0
	var days: Array = (ctx["mem"] as Dictionary).get("days", []) if (ctx["mem"] as Dictionary).get("days") is Array else []
	for day: Variant in days:
		if day is Dictionary and int((day as Dictionary).get("wet", 0)) > 0:
			wet += 1
	if days.size() >= 3:
		lines.append("Of the last %s papers, %s came out wet." % [number(days.size()), "all" if wet == days.size() else ("none" if wet == 0 else number(wet))])
	must.append({"kind": "LIST", "big": quiet, "ref": _box(ctx, {"title": "The weather", "lines": lines})})
	var now: Array = []
	if not snap.is_empty():
		var dark := 0
		for district: Variant in snap.get("dark", {}):
			dark += int(snap["dark"][district])
		now.append("Every street lamp was lit." if dark == 0 else "%s stood dark." % _cap(_count_of(dark, "street lamp", "street lamps")))
		var out := 0
		for district: Variant in snap.get("atms_out", {}):
			out += int(snap["atms_out"][district])
		if out == 0:
			now.append("Every cash machine was in order.")
		var shut: Array = snap.get("closed", [])
		if shut.is_empty() and not (snap.get("shops", {}) as Dictionary).is_empty():
			now.append("No shop on the city's list had its doors shut.")
		if String(snap.get("city_clock", "")) != "":
			now.append("The presses started at %s by the city's clocks." % String(snap["city_clock"]))
		more.append({"kind": "LIST", "ref": _box(ctx, {"title": "As we went to press", "lines": now})})
		var rows := _shops_by_district(snap)
		if rows.size() >= 3 and exchanges_of(ed).is_empty():   # else Markets and Business has them
			more.append({"kind": "TABLE", "ref": _box(ctx, {"title": "Shops by district", "rows": rows.slice(0, 12), "caption": "Counted at the shop fronts."})})


## The city's shop fronts, [district, how many] by name. Never the secret one.
static func _shops_by_district(snap: Dictionary) -> Array:
	var rows: Array = []
	var shops: Dictionary = snap.get("shops", {}) if snap.get("shops") is Dictionary else {}
	var names := shops.keys()
	names.sort()
	for name: Variant in names:
		if String(name).to_lower().contains("kastel") or not shops[name] is Dictionary:
			continue
		var count := 0
		for kind: Variant in shops[name]:
			count += int(shops[name][kind])
		if count > 0:
			rows.append([String(name), str(count)])
	return rows


## Markets and Business when the shares have pages of their own: the shops by trade and by district, the doors that are
## shut, and where the shares are.
const TRADES := [["food", "Food and drink"], ["clothes", "Clothes"], ["home", "Tools and furniture"], ["fuel", "Fuel"], ["bars", "Bars"],
	["services", "Laundry"], ["boards", "Skateboards"], ["guns", "Licensed guns"], ["other", "Everything else"]]


static func _trade(ctx: Dictionary, must: Array, more: Array, quiet: bool) -> void:
	var snap: Dictionary = ctx["snap"]
	var pages: Array = ctx["pages"]
	var where := PackedStringArray()
	for p in pages.size():
		if (pages[p] as Dictionary).has("x"):
			where.append("%s on page %d" % [String(pages[p]["tag"]), p + 1])
	var by_district := _shops_by_district(snap)
	var shops: Dictionary = snap.get("shops", {}) if snap.get("shops") is Dictionary else {}
	var count := 0
	var top: Array = []
	for row: Array in by_district:
		count += int(String(row[1]))
		if top.is_empty() or int(String(row[1])) > int(String(top[1])):
			top = row
	var trades: Array = []
	for pair: Array in TRADES:
		var here := 0
		for district: Array in by_district:
			here += int((shops[String(district[0])] as Dictionary).get(String(pair[0]), 0))
		if here > 0:
			trades.append([String(pair[1]), str(here)])
	if trades.size() >= 2:
		must.append({"kind": "TABLE", "ref": _box(ctx, {"title": "The shops by trade", "rows": trades, "caption": "Counted at the shop fronts at press time."}),
			"tease": "%s shop fronts in the city, most of them in %s." % [_cap(number(count)), String(top[0])]})
	var shut: Array = []
	for name: Variant in snap.get("closed", []):
		if not shut.has(String(name)) and shut.size() < 10:
			shut.append(String(name))
	if not shut.is_empty():
		must.append({"kind": "LIST", "ref": _box(ctx, {"title": "Doors shut", "lines": ["At press time the doors of %s were shut: %s." % [
			"one shop" if shut.size() == 1 else "these shops", ", ".join(PackedStringArray(shut))]]})})
	var pointer := {"kind": "LIST", "big": quiet and trades.size() < 2, "ref": _box(ctx, {"title": "Looking for the shares?",
		"lines": ["Every company has its price and its graph on the pages of the two exchanges: %s." % " and ".join(where) if where.size() == 2 else
			"Every company has its price and its graph on its exchange's page: %s." % ", ".join(where)]})}
	if quiet and trades.size() < 2:
		must.append(pointer)
	else:
		more.append(pointer)
	if by_district.size() >= 3:
		more.append({"kind": "TABLE", "ref": _box(ctx, {"title": "Shops by district", "rows": by_district.slice(0, 12), "caption": "The same shops, by where they stand."})})


## The city's figures, only the ones above nothing; no box when there are fewer than two.
static func _figures_box(ctx: Dictionary, must: Array) -> void:
	var rows: Array = []
	for row: Variant in (ctx["ed"] as Dictionary).get("figures", []):
		if row is Array and (row as Array).size() == 2 and not String(row[1]).trim_prefix("$") in ["", "0"]:
			rows.append([String(row[0]), String(row[1])])
	if rows.size() >= 2:
		must.append({"kind": "TABLE", "ref": _box(ctx, {"title": "The record in numbers", "rows": rows, "caption": "Since the last paper."})})


static func _markets(ctx: Dictionary, must: Array, more: Array) -> void:
	var ed: Dictionary = ctx["ed"]
	var market: Array = ed.get("market", []) if ed.get("market") is Array else []
	var rows: Array = []
	var up := 0
	var down := 0
	var top := {}
	for row: Variant in market:
		if not row is Dictionary:
			continue
		var c := float((row as Dictionary).get("change", 0.0))
		up += 1 if c >= 0.05 else 0
		down += 1 if c <= -0.05 else 0
		if top.is_empty() or absf(c) > absf(float(top.get("change", 0.0))):
			top = row
		rows.append([String(row.get("name", "")), "$%.2f" % float(row.get("price", 0.0)), change_words(c)])
	if rows.is_empty():
		must.append({"kind": "LIST", "big": true, "ref": _box(ctx, {"title": "The share table", "lines": ["No trading was recorded for this paper."]})})
		return
	var said := "%s rose, %s fell%s." % [_cap(_count_of(up, "share", "shares")), number(down) if down > 0 else "none", "" if up + down == rows.size() else " and the rest stood still"]
	if up + down == 0:
		said = "No share moved."
	must.append({"kind": "TABLE", "ref": _box(ctx, {"title": "The share table", "intro": said, "rows": rows,
		"caption": "Close of trading, and the change since the last paper."}),
		"tease": said if up + down == 0 else said + " %s moved most, %s." % [String(top.get("name", "")), change_words(float(top.get("change", 0.0)))]})
	var closes: Dictionary = (ctx["mem"] as Dictionary).get("closes", {}) if (ctx["mem"] as Dictionary).get("closes") is Dictionary else {}
	var name := String(top.get("name", ""))
	var line: Array = (closes.get(name, []) as Array).duplicate() if closes.get(name) is Array else []
	var papers: Array = []   # the numbers of the daily papers those prices were in
	for day: Variant in (ctx["mem"] as Dictionary).get("days", []):
		if day is Dictionary:
			papers.append(int((day as Dictionary).get("n", 0)))
	if not bool(ed.get("weekly", false)):   # a review comes with the daily of the same night, whose price is already there
		line.append(float(top.get("price", 0.0)))
		papers.append(int(ctx["n"]))
	line = line.slice(maxi(0, line.size() - DAYS_KEPT))
	papers = papers.slice(maxi(0, papers.size() - line.size()))
	if line.size() >= 3 and papers.size() == line.size():
		var labels: Array = []
		for paper: int in papers:
			labels.append("No. %d" % paper)
		(ctx["art"] as Dictionary)["bars"] = [{"title": name, "labels": labels, "values": line}]
		more.append({"kind": "CHART", "bars": 0, "ref": _box(ctx, {"title": name, "caption": "Its price in dollars, paper by paper."})})


## The places to let, the cheapest first: the same ones the property desk counts (herald_desk_property.gd).
static func _to_let(snap: Dictionary) -> Array:
	var free: Array = []
	for row: Variant in snap.get("to_let", []):
		if row is Dictionary and String((row as Dictionary).get("kind", "")) in ["flat", "garage"] \
				and String(row.get("name", "")) != "" and not String(row["name"]).to_lower().contains("kastel"):
			var at := free.size()
			while at > 0 and int(free[at - 1].get("rate", 0)) > int(row.get("rate", 0)):
				at -= 1
			free.insert(at, row)
	return free


static func _property(ctx: Dictionary, must: Array, more: Array, seen: Dictionary) -> void:
	var snap: Dictionary = ctx["snap"]
	ctx["let"] = seen.has("tolet")
	if not seen.has("tolet"):
		var free := _to_let(snap)
		var rows: Array = []
		for row: Dictionary in free.slice(0, 12):
			rows.append(["%s, %s" % [String(row["name"]), "a flat" if String(row["kind"]) == "flat" else "a lock-up"], "%s a day" % money(int(row.get("rate", 0)))])
		if rows.size() >= 2:
			ctx["let"] = true
			must.append({"kind": "TABLE", "ref": _box(ctx, {"title": "Homes and lock-ups to let", "rows": rows, "caption": "Free at press time, by the listing."}),
				"tease": _table_tease("tolet", rows)})
		elif not snap.is_empty():
			must.append({"kind": "LIST", "ref": _box(ctx, {"title": "To let", "lines": ["The listing had %s free at press time." % ("nothing" if rows.is_empty() else "one place")]})})
	if not seen.has("showroom"):
		var cars: Array = []
		for row: Variant in snap.get("showroom", []):
			if row is Array and (row as Array).size() == 2:
				cars.append([String(row[0]), money(int(row[1]))])
		if cars.size() >= 2:
			must.append({"kind": "TABLE", "ref": _box(ctx, {"title": "At the car dealer", "rows": cars.slice(0, 10), "caption": "The dealer's list at press time."}),
				"tease": _table_tease("showroom", cars.slice(0, 10))})


static func _life(ctx: Dictionary, must: Array, more: Array) -> void:
	for row: Dictionary in ctx["arts"]:
		if String(row["sec"]) in ["letters", "statements"]:
			must.append({"kind": "READER", "ref": row["ref"]})
	var words := _hunt_words(ctx)
	if words.size() >= 5:
		must.append({"kind": "HUNT", "ref": _box(ctx, {"title": "Word hunt", "intro": "%s are hidden here, across and down." % _cap(number(words.size()) + " names from the city"),
			"grid": hunt_grid(words, int(ctx["n"])), "lines": [", ".join(PackedStringArray(words)) + "."]})})
	var sale: Variant = (ctx["info"] as Dictionary).get("sale")
	if sale is Array and (sale as Array).size() >= 2 and String(sale[1]) != "":
		more.append({"kind": "LIST", "ref": _box(ctx, {"title": String(sale[0]), "lines": ["The Herald sold %s of the paper before this one. Thank you for reading." % String(sale[1])]})})


## Eight one word names of the city's districts and companies for the word hunt, by the edition's number.
static func _hunt_words(ctx: Dictionary, puzzle := "hunt") -> Array:
	var pool: Array = []
	var names: Array = []
	for d: Variant in (ctx["snap"] as Dictionary).get("districts", []):
		names.append(String(d))
	for row: Variant in (ctx["ed"] as Dictionary).get("market", []):
		if row is Dictionary:
			names.append(String((row as Dictionary).get("name", "")))
	for name: String in names + ["Brookhatten Herald", "Midtown Laundromat Courier Locksmith Cabbie"]:
		if name.to_lower().contains("kastel"):
			continue
		for word: String in name.to_upper().split(" ", false):
			var plain := word.length() >= 5 and word.length() <= HUNT_SIDE - 1
			for i in word.length():
				plain = plain and word[i] >= "A" and word[i] <= "Z"
			if plain and not pool.has(word):
				pool.append(word)
	pool.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d %s" % [int(ctx["n"]), puzzle]).hash()
	var out: Array = []
	while out.size() < 8 and not pool.is_empty():
		var at := rng.randi_range(0, pool.size() - 1)
		out.append(pool[at])
		pool.remove_at(at)
	return out


const HUNT_SIDE := 12
const HUNT_LETTERS := "ETAOINSHRDLUCMFWYPVBGK"


## The letters of the word hunt, a row a string: every word across or down once, the rest filled by the seed. A word that
## finds no place is taken off `words`.
static func hunt_grid(words: Array, n: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d hunt grid" % n).hash()
	var cells: Array = []
	for i in HUNT_SIDE * HUNT_SIDE:
		cells.append("")
	for word: String in words.duplicate():
		var placed := false
		for _try in 60:
			var down := rng.randi_range(0, 1) == 1
			var a := rng.randi_range(0, HUNT_SIDE - word.length())
			var b := rng.randi_range(0, HUNT_SIDE - 1)
			var at := (a * HUNT_SIDE + b) if down else (b * HUNT_SIDE + a)
			var step := HUNT_SIDE if down else 1
			var free := true
			for i in word.length():
				var now := String(cells[at + i * step])
				free = free and (now == "" or now == word[i])
			if not free:
				continue
			for i in word.length():
				cells[at + i * step] = word[i]
			placed = true
			break
		if not placed:
			words.erase(word)
	var out: Array = []
	for r in HUNT_SIDE:
		var line := ""
		for c in HUNT_SIDE:
			var ch := String(cells[r * HUNT_SIDE + c])
			line += ch if ch != "" else HUNT_LETTERS[rng.randi_range(0, HUNT_LETTERS.length() - 1)]
		out.append(line)
	return out


## The last page: the city's own notices in the left column, the readers' small ads in the right one (the two kinds never
## share a column, newsroom 4.13.13), paid adverts boxed. A place to let that the property page lists is not said again.
static func _classifieds(ctx: Dictionary, must: Array, more: Array) -> void:
	var columns := {"help": [], "sale": [], "ads": []}
	for row: Dictionary in ctx["arts"]:
		if not String(row["sec"]) in CELL_SECS:
			continue
		var a: Dictionary = row["a"]
		if String(a.get("head", "")) == "TO LET" and String(row["sec"]) == "classifieds" and bool(ctx.get("let", false)):
			continue
		var col := "ads"
		if String(row["sec"]) == "classifieds":
			col = "help" if String(a.get("col", "")) == "help" else "sale"
		(columns[col] as Array).append(row["ref"])
	var heads := {"help": "Help wanted", "sale": "For sale", "ads": "Small ads"}
	for ref: String in columns["sale"]:
		if String(content(ctx["ed"], ref).get("head", "")) == "TO LET":
			heads["sale"] = "For sale and to let"
	for col: String in ["help", "sale", "ads"]:
		var refs: Array = columns[col]
		if refs.is_empty():
			continue
		must.append({"kind": "CELLS", "col": -1 if col == "ads" else 0, "ref": _box(ctx, {"title": heads[col], "cells": refs, "of": col}), "list": refs})
	for row: Dictionary in ctx["arts"]:
		if String(row["sec"]) == "adverts":
			must.append({"kind": "READER", "ref": row["ref"], "frame": true})
	var words := _hunt_words(ctx, "vowels")
	if words.size() >= 4:
		var asked := PackedStringArray()
		var answers := PackedStringArray()
		for word: String in words:
			var bare := ""
			var back := ""
			for i in word.length():
				back = word[i] + back
				if not word[i] in ["A", "E", "I", "O", "U"]:
					bare += word[i]
			asked.append(bare)
			answers.append(back)
		more.append({"kind": "LIST", "ref": _box(ctx, {"title": "Missing vowels", "lines": ["Put them back and find these words from the city's own signs.",
			", ".join(asked) + ".", "Answers, written backwards: " + ", ".join(answers) + "."]})})


# ------------------------------------------------------------------ 3. the fit

## One inside page in the first layout of the bank that it fills: {page, fit: {how, s, gap, more}}. A step at a time: {}
## while there is more to do. `at`: what the steps of this page keep, {} at the first.
static func _inside_step(ctx: Dictionary, p: int, at: Dictionary) -> Dictionary:
	var ed: Dictionary = ctx["ed"]
	var of: Dictionary = ctx["pages"][p]
	var id := String(of["id"])
	var last: String = LAST_RESORT.get(id, "plain")
	var bank: Dictionary = CLASSIFIED if id == "classifieds" else INSIDE
	if at.is_empty():
		var got := _material(ctx, p)
		at["got"] = got
		var facts := _facts(ed, got["must"])
		at["suits"] = suits_classified(facts) if id == "classifieds" else suits_of(facts)
		at["crowded"] = float(facts["area"]) > room_of(bank[last])
		at["tried"] = 0
		at["try"] = {}
		return {}
	var got: Dictionary = at["got"]
	if not at.has("order"):
		got["keep"] = 1.0 - CUT_MOST
		if bool(at["crowded"]):   # a lot of news: the others may cut about as much as the plain layout has to
			var some: Array = (got["must"] as Array).filter(func(b: Dictionary) -> bool: return not b.has("list")).map(func(b: Dictionary) -> Dictionary: return b.duplicate())
			var whole := maxi(1, _sentence_count(some))
			var tall := BOTTOM - TOP
			var plain: Array = []
			for row: Array in bank[last]["pics"]:
				plain.append([_picture_of(got, 0, String(row[0])), int(row[1]), int(row[2])])
			_trim_news(ed, some, bank[last]["w"], [tall, tall], plain, -1, 0.0)
			got["keep"] = float(got["keep"]) * _sentence_count(some) / whole
		at["order"] = _order(ctx, p, at["suits"])
		return {}
	var one: Dictionary = at["try"]
	if one.is_empty():   # the next layout, or the last resort when none did it
		var order: Array = at["order"]
		var tried := int(at["tried"])
		var name := last
		var must := true
		if tried < mini(order.size(), TRIES) and _time_for(ctx, p, tried):
			name = String(order[tried])
			must = name == last
			at["tried"] = tried + 1
		one = _try_start(ctx, got, bank[name], must)
		if not one.is_empty():
			one["how"] = name
		at["try"] = one
		return {}
	if not bool(one["found"]):
		one["found"] = _try_more(ctx, one)
		return {}
	at["try"] = {}
	var made := _try_end(ctx, one)
	if made.is_empty():
		return {}
	var how := String(one["how"])
	_take(ctx, id, how)
	ctx["mapped"] = bool(ctx["mapped"]) or _has_map(made["blocks"])
	_note_top(ctx, p, made["held"])
	return {"page": {"id": id, "name": of["name"], "motto": of["motto"], "kind": "inside", "secs": of["secs"], "how": how,
		"rules": made["rules"], "blocks": made["blocks"]}, "fit": {"how": how, "s": made["s"], "gap": made["gap"], "more": made["more"]}}


static func _facts(ed: Dictionary, must: Array) -> Dictionary:
	var out := {"area": 0.0, "lead": 0, "longest": 0, "rows": 0, "stories": 0}
	for b: Dictionary in must:
		out["area"] = float(out["area"]) + (height_of(ed, b, SIZE_LIKED) + GAP) * COL_W
		if b.has("story"):
			if int(out["stories"]) == 0:
				out["lead"] = int(b["to"])
			out["stories"] = int(out["stories"]) + 1
			out["longest"] = maxi(int(out["longest"]), int(b["to"]))
		elif b.has("list"):
			out["longest"] = maxi(int(out["longest"]), (b["list"] as Array).size())
		elif String(b["kind"]) == "TABLE":
			out["rows"] = maxi(int(out["rows"]), (content(ed, String(b["ref"])).get("rows", []) as Array).size())
	return out


## A page's material in one layout, in steps: _try_start, _try_more until it says true, _try_end. {} when it would leave a
## hole or cut what another layout can print. `last`: whatever comes out is taken.
static func _try_start(ctx: Dictionary, got: Dictionary, spec: Dictionary, last: bool) -> Dictionary:
	var ed: Dictionary = ctx["ed"]
	var must: Array = []
	for b: Dictionary in got["must"]:   # copies, for what does not fit is cut
		var own := b.duplicate()
		if b.has("list"):   # the box prints this very list
			own["list"] = (b["list"] as Array).duplicate()
			(content(ed, String(b["ref"])) as Dictionary)["cells"] = own["list"]
			own.erase("_h")
		must.append(own)
	var more: Array = (got["more"] as Array).duplicate()
	var blocks: Array = []
	var rules: Array = []
	var held: Array = []
	var held_last: Array = []
	var pics: Array = []   # [block, column, place]
	var pi := 0
	var top := TOP
	var foot := BOTTOM
	for edge: String in ["top", "foot"]:
		var what := String(spec.get(edge, ""))
		if what == "":
			continue
		var most := (BOTTOM - TOP) * (0.5 if what == "lead" else 0.45)
		var band: Array = []
		if PHOTO_SHAPE.has(what):
			band = [[_picture_of(got, pi, what), 0.0, LIVE_W, 26]]
			pi += 1
		elif what == "boxes":
			band = _boxes_band(ed, must, more, most)
		else:
			band = _wide_band(ed, must, what, most)
		if band.is_empty():
			return {}
		var tall := 0.0
		for row: Array in band:
			tall = maxf(tall, compose(ed, row[0], row[2], row[3], 0.0, []))
		for row: Array in band:
			var b: Dictionary = row[0]
			blocks.append(_at(b, MARGIN + float(row[1]), top if edge == "top" else foot - tall, row[2], compose(ed, b, row[2], row[3], 0.0, []), row[3]))
			if what == "lead":
				held.append(b)
			elif not PHOTO_SHAPE.has(what):
				held_last.append(b)
		if edge == "top":
			top += tall + GAP
			rules.append([MARGIN, top - GAP / 2.0, LIVE_W, 2.0])
		else:
			foot -= tall + GAP
			rules.append([MARGIN, foot + GAP / 2.0, LIVE_W, 2.0])
	for row: Array in spec["pics"]:
		pics.append([_picture_of(got, pi, String(row[0])), int(row[1]), int(row[2])])
		pi += 1
	var tint := int(spec.get("tint", -1))
	var wide: Array = []   # the width of the words in each column, and how tall they can be
	var tall_of: Array = []
	for c in (spec["w"] as Array).size():
		wide.append(float(spec["w"][c]) - (TINT_PAD * 2.0 if c == tint else 0.0))
		tall_of.append(foot - top - (TINT_PAD * 2.0 if c == tint else 0.0))
	if bool(spec.get("drop", false)):
		for b: Dictionary in must:
			if b.has("story"):
				b["drop"] = true
				b.erase("_h")
				break
	var was := _sentence_count(must)
	_trim_news(ed, must, wide, tall_of, pics, tint, 0.0 if last else was * float(got["keep"]))
	if not last and _sentence_count(must) < was * float(got["keep"]):
		return {}
	var room := 0.0
	for c in wide.size():
		room += float(wide[c]) * float(tall_of[c])
	for row: Array in pics:
		room -= _pic_room(String(row[0]["kind"]), float(wide[int(row[1])]))
	var need := 0.0
	for b: Dictionary in must:
		need += height_of(ed, b, SIZE_LIKED) * COL_W
	return {"spec": spec, "last": last, "must": must, "more": more, "blocks": blocks, "rules": rules, "held": held, "held_last": held_last,
		"pics": pics, "top": top, "foot": foot, "tint": tint, "wide": wide, "tall_of": tall_of, "room": room, "need": need, "k": 0, "turn": 0,
		"best": {}, "found": false}


## A few ways to share out what the page holds, with one more of its own boxes each time none was good. True when it is done.
static func _try_more(ctx: Dictionary, t: Dictionary) -> bool:
	var ed: Dictionary = ctx["ed"]
	var more: Array = t["more"]
	var room := float(t["room"])
	var k := int(t["k"])
	if int(t["turn"]) == 0:
		if k > more.size():
			return true
		if k > 0:
			t["need"] = float(t["need"]) + height_of(ed, more[k - 1], SIZE_LIKED) * COL_W
		var need := float(t["need"])
		if k < more.size() and need < room * 0.62:
			t["k"] = k + 1
			return false   # too little even in the largest letters: more of the page's own first
		if k > 0 and not (t["best"] as Dictionary).is_empty() and need > room * 1.25:
			return true   # nothing more fits even at the smallest size
	var all: Array = t["must"] + more.slice(0, k)
	for i in TURNS_A_STEP:   # the last one or two blocks in another column, or the tallest shared out first
		var turn := int(t["turn"])
		if turn > 4:
			break
		t["turn"] = turn + 1
		var cols := _share_out(ed, all, t["wide"], t["pics"], int(t["tint"]), turn)
		var fit := _score(ed, cols, t["wide"], t["tall_of"])
		if not fit.is_empty() and ((t["best"] as Dictionary).is_empty() or float(fit["score"]) < float(t["best"]["score"])):
			fit["cols"] = cols
			fit["k"] = k
			t["best"] = fit
	if int(t["turn"]) > 4:
		t["turn"] = 0
		t["k"] = k + 1
		return not (t["best"] as Dictionary).is_empty() and float(t["best"]["score"]) < 16.0   # as good as it gets
	return false


## The best of them, in its places: {blocks, rules, held: what it prints, s, gap, more}.
static func _try_end(ctx: Dictionary, t: Dictionary) -> Dictionary:
	var ed: Dictionary = ctx["ed"]
	var spec: Dictionary = t["spec"]
	var last := bool(t["last"])
	var wide: Array = t["wide"]
	var tall_of: Array = t["tall_of"]
	var tint := int(t["tint"])
	var top := float(t["top"])
	var foot := float(t["foot"])
	var blocks: Array = t["blocks"]
	var rules: Array = t["rules"]
	var best: Dictionary = t["best"]
	if best.is_empty() and last:
		best = _whatever(ed, t["must"], wide, tall_of, t["pics"], tint)
	if best.is_empty() or (not last and float(best["worst"]) > GAP_LEFT):
		return {}
	var x := MARGIN
	for c in wide.size():
		var pad := TINT_PAD if c == tint else 0.0
		if c == tint:
			blocks.append({"kind": "GROUND", "ref": "", "r": [x, snappedf(top, 0.1), spec["w"][c], snappedf(foot - top, 0.1)], "s": SIZE_LEAST, "l": 0.0})
		elif c > 0 and c - 1 != tint:
			rules.append([x - GUT / 2.0 - 0.5, top, 1.0, foot - top])
		blocks.append_array(_set_column(ed, best["cols"][c], x + pad, top + pad, float(tall_of[c]), int(best["s"][c]), float(wide[c])))
		x += float(spec["w"][c]) + GUT
	if not last and _hole_of(ed, blocks, TOP) > EMPTY_MOST:
		return {}
	var held: Array = t["held"] + t["must"] + (t["more"] as Array).slice(0, int(best["k"])) + t["held_last"]
	return {"blocks": blocks, "rules": rules, "held": held, "s": best["s"], "gap": best["gap"], "more": best["k"]}


static func _picture_of(got: Dictionary, i: int, kind: String) -> Dictionary:
	var pic: Dictionary = (got["pics"][mini(i, 1)] as Dictionary).duplicate(true)
	return _drawn(pic, kind)


## The width of each kind of picture on the page.
const PIC_W := {"LEAD-S": 600.0, "PHO": 472.0, "PHO-W": 976.0, "PHO-M": 640.0, "PHO-T": 472.0, "PHO-S": 304.0}


## A picture of this kind, in place: the map of its story's district where one can be read in that slot, else its drawing.
static func _drawn(pic: Dictionary, kind: String) -> Dictionary:
	pic["kind"] = kind
	var where := String(pic.get("map", ""))
	pic.erase("map")
	if where != "" and not map_plan(where, float(PIC_W[kind]), float(PIC_W[kind]) / float(PHOTO_SHAPE[kind])).is_empty():
		pic["art"] = "map:" + where
		pic["cap"] = "%s, in black on the Herald's map of the city." % where
	return pic


static func _has_map(blocks: Array) -> bool:
	for b: Dictionary in blocks:
		if String(b.get("art", "")).begins_with("map:"):
			return true
	return false


# ------------------------------------------------------------------ the city's map

const MAP_SIZES := [26, 24, 22, 20]
const MAP_SIDE := 96.0         # at the left: the north arrow and the bar with metres
const MAP_EDGE := 14.0
static var _plans := {}        # "district w h" -> its plan, for the city in _plans["of"]


## How the map of the city with `name` in black stands in `w` by `h`: true to the city's own borders (TurfCatalog.columns and
## rows, metres), the same scale both ways, north up. The whole city when every name can be read, else the district with the
## ones around it. A name too wide for a district at the east end stands beside it. {} when nothing of that can be read or
## the city has no borders of its own (the game's old list is not this city).
## {s, scale: pixels a metre, x, y: the shown part's corner, cells: [{r, lines, here, out: the sides where the city ends
## [north, east, south, west], beside: x of the name or 0}], bar: metres}
static func map_plan(name: String, w: float, h: float) -> Dictionary:
	if TurfDistricts.current == null or name == "":
		return {}
	var city := str([TurfCatalog.columns(), TurfCatalog.rows()])
	if String(_plans.get("of", "")) != city:
		_plans = {"of": city}
	var key := "%s %d %d" % [name, int(w), int(h)]
	if not _plans.has(key):
		_plans[key] = _map_of(name, w, h)
	return _plans[key]


static func _map_of(name: String, w: float, h: float) -> Dictionary:
	var rows: Array = TurfCatalog.districts()
	var xs: Array = TurfCatalog.columns()
	var ys: Array = TurfCatalog.rows()
	var at := {}
	var here := Vector2i(-1, -1)
	for row: Dictionary in rows:
		var c := int(row.get("col", 0))
		var r := int(row.get("row", 0))
		if c < 0 or r < 0 or c + 1 >= xs.size() or r + 1 >= ys.size():
			return {}
		at["%d,%d" % [c, r]] = String(row.get("name", ""))
		if String(row.get("name", "")) == name:
			here = Vector2i(c, r)
	if here.x < 0:
		return {}
	var c1 := xs.size() - 2
	var r1 := ys.size() - 2
	var near_c := [maxi(0, here.x - 1), mini(c1, here.x + 1)]
	var near_r := [maxi(0, here.y - 1), mini(r1, here.y + 1)]
	for part: Array in [[0, c1, 0, r1], [0, c1, near_r[0], near_r[1]], [near_c[0], near_c[1], near_r[0], near_r[1]]]:
		for s: int in MAP_SIZES:
			var plan := _map_fit(at, xs, ys, part, here, w, h, s)
			if not plan.is_empty():
				return plan
	return {}


static func _map_fit(at: Dictionary, xs: Array, ys: Array, part: Array, here: Vector2i, w: float, h: float, s: int) -> Dictionary:
	var wide := float(xs[int(part[1]) + 1]) - float(xs[int(part[0])])
	var tall := float(ys[int(part[3]) + 1]) - float(ys[int(part[2])])
	if wide <= 0.0 or tall <= 0.0:
		return {}
	var right := MAP_EDGE
	for turn in 2:   # the second time with room for the names at the east end
		var scale := minf((w - MAP_SIDE - right) / wide, (h - 2.0 * MAP_EDGE) / tall)
		if scale <= 0.0:
			return {}
		var x := MAP_SIDE + (w - MAP_SIDE - right - wide * scale) / 2.0
		var y := (h - tall * scale) / 2.0
		var cells: Array = []
		var more := right
		for r in range(int(part[2]), int(part[3]) + 1):
			for c in range(int(part[0]), int(part[1]) + 1):
				if not at.has("%d,%d" % [c, r]):
					continue
				var name := String(at["%d,%d" % [c, r]])
				var box := Rect2(x + (float(xs[c]) - float(xs[int(part[0])])) * scale, y + (float(ys[r]) - float(ys[int(part[2])])) * scale,
					(float(xs[c + 1]) - float(xs[c])) * scale, (float(ys[r + 1]) - float(ys[r])) * scale)
				var fits := true
				for word: String in name.split(" ", false):
					fits = fits and word_width(word, s, false) <= box.size.x - 10.0
				var lines := wrap_text(name, box.size.x - 8.0, s, false)
				fits = fits and lines.size() * pitch(s, false) <= box.size.y - 6.0
				var beside := 0.0
				if not fits or (turn > 0 and c == int(part[1])):   # one beside, then all of that side
					if at.has("%d,%d" % [c + 1, r]) or c < int(part[1]):
						return {}   # no room for its name, nor beside it
					beside = box.end.x + 26.0
					more = maxf(more, width_of(name, s, false) + 32.0)
					lines = PackedStringArray([name])
				cells.append({"r": box, "lines": lines, "here": c == here.x and r == here.y, "beside": beside,
					"out": [not at.has("%d,%d" % [c, r - 1]), not at.has("%d,%d" % [c + 1, r]), not at.has("%d,%d" % [c, r + 1]), not at.has("%d,%d" % [c - 1, r])]})
		if more <= right:
			var bar := 25
			for metres: int in [50, 100]:
				if metres * scale <= MAP_SIDE - 20.0:
					bar = metres
			return {"s": s, "scale": scale, "x": x, "y": y, "cells": cells, "bar": bar}
		right = more
	return {}


static func _sentence_count(must: Array) -> int:
	var out := 0
	for b: Dictionary in must:
		out += int(b["to"]) if b.has("story") else ((b["list"] as Array).size() if b.has("list") else 2)
	return out


## The page's first story ("lead") or its longest table over the whole width: [[block, x, width, size]], taken out of
## `must`. [] when there is none for it, or it is too long for the room.
static func _wide_band(ed: Dictionary, must: Array, what: String, most: float) -> Array:
	var at := -1
	for i in must.size():
		if what == "lead" and (must[i] as Dictionary).has("story"):
			at = i
			break
		if what == "table" and String(must[i]["kind"]) == "TABLE":
			var rows := (content(ed, String(must[i]["ref"]))["rows"] as Array).size()
			if rows >= 6 and (at < 0 or rows > (content(ed, String(must[at]["ref"]))["rows"] as Array).size()):
				at = i
	if at < 0:
		return []
	var b: Dictionary = (must[at] as Dictionary).duplicate()
	b.erase("_h")
	if what == "lead":
		if int(b["to"]) < 4:
			return []   # a few words over the whole page
		b["kind"] = "WIDE"
	else:
		b["split"] = 2
	var size := 0
	for s in [30, 28, 26, 24]:
		if compose(ed, b, LIVE_W, s, 0.0, []) <= most:
			size = s
			break
	if size == 0:
		return []
	must.remove_at(at)
	return [[b, 0.0, LIVE_W, size]]


## Two boxes side by side: the readers' framed adverts, or two of the page's own notices on a tinted ground. Taken out of
## `must` or `more`.
static func _boxes_band(ed: Dictionary, must: Array, more: Array, most: float) -> Array:
	var pile := must
	var notes := false
	var picked: Array = []
	for i in must.size():
		if bool((must[i] as Dictionary).get("frame", false)) and picked.size() < 2:
			picked.append(i)
	if picked.size() < 2:
		picked = []
		pile = more
		notes = true
		for i in more.size():
			if bool((more[i] as Dictionary).get("note", false)) and picked.size() < 2:
				picked.append(i)
	if picked.size() < 2:
		return []
	var two: Array = []
	for i: int in picked:
		var b: Dictionary = (pile[i] as Dictionary).duplicate()
		b.erase("_h")
		if notes:
			b["tint"] = true
		two.append(b)
	for s in [32, 30, 28, 26, 24]:
		var tall := maxf(compose(ed, two[0], COL_W, s, 0.0, []), compose(ed, two[1], COL_W, s, 0.0, []))
		if tall > most:
			continue
		two[0]["hh"] = snappedf(tall, 0.1)   # both as tall as the taller one
		two[1]["hh"] = snappedf(tall, 0.1)
		pile.remove_at(int(picked[1]))
		pile.remove_at(int(picked[0]))
		return [[two[0], 0.0, COL_W, s], [two[1], COL_W + GUT, COL_W, s]]
	return []


## The page's first item for the front's teasers, not the picture and not the lead; and the one after it (`then`), for a
## front that tells the first one itself.
static func _note_top(ctx: Dictionary, p: int, held: Array) -> void:
	var lead: Dictionary = ctx["lead"]
	var tops: Array = []
	for b: Dictionary in held:
		if not lead.is_empty() and String(b["ref"]) == String(lead["ref"]):
			continue
		var c := content(ctx["ed"], String(b["ref"]))
		var line := String(b.get("tease", ""))
		if b.has("list"):
			if (b["list"] as Array).is_empty():
				continue
			line = "%s, among them: %s" % [_cap(_count_of((b["list"] as Array).size(), "notice", "notices")),
				" ".join(PackedStringArray(content(ctx["ed"], String(b["list"][0])).get("body", [])))]
		if line == "":
			var some := PackedStringArray()   # enough for a tall row; the teaser prints what its row has room for
			for s: String in sentences(c.get("body", c.get("lines", []))):
				if not s.ends_with(":") and " ".join(some).length() < TEASE_CHARS:
					some.append(s)
			line = " ".join(some)
		tops.append({"head": String(c.get("head", c.get("title", ""))), "line": line, "ref": String(b["ref"]), "story": b.has("story")})
		if tops.size() == 2:
			break
	while tops.size() < 2:
		tops.append({"head": String(ctx["pages"][p]["short"]), "line": String(ctx["pages"][p]["motto"]) + "."})
	tops[0]["then"] = tops[1]
	ctx["tops"][p] = tops[0]


## News that cannot fit at the smallest size is shortened from the last story up (whole sentences only), then the last
## stories go. The first story and the page's tables stay. It stops when fewer than `keep` sentences are left: this layout
## is not for that page.
static func _trim_news(ed: Dictionary, must: Array, wide: Array, tall_of: Array, pics: Array, tint: int, keep: float) -> void:
	var room := 0.0
	for c in wide.size():
		room += float(wide[c]) * (float(tall_of[c]) + GAP)
	for row: Array in pics:
		var w := float(wide[int(row[1])])
		room -= w * (height_of(ed, row[0], SIZE_LEAST, w) + GAP)
	var guard := 0
	while guard < 200 and not must.is_empty() and _sentence_count(must) >= keep:
		guard += 1
		var need := 0.0
		for b: Dictionary in must:
			var least := INF
			for c in wide.size():
				least = minf(least, float(wide[c]) * (height_of(ed, b, SIZE_LEAST, float(wide[c])) + GAP))
			need += least
		for turn: int in ([4, 0, 1, 2, 3] if need <= room else []):   # else no sharing out can help
			var cols := _share_out(ed, must, wide, pics, tint, turn)
			var fits := true
			for c in cols.size():
				fits = fits and _col_height(ed, cols[c], SIZE_LEAST, float(wide[c])) <= float(tall_of[c])
			if fits:
				return
		var longest := -1
		for i in must.size():
			var b: Dictionary = must[i]
			if b.has("to") and int(b["to"]) > 1 and (longest < 0 or int(b["to"]) >= int(must[longest]["to"])):
				longest = i
		if longest >= 0:
			must[longest]["to"] = maxi(1, int(int(must[longest]["to"]) * 0.75)) if int(must[longest]["to"]) > 4 else int(must[longest]["to"]) - 1
			(must[longest] as Dictionary).erase("_h")
			continue
		var cells := -1
		for i in must.size():
			if (must[i] as Dictionary).has("list") and (must[i]["list"] as Array).size() > 3 and (cells < 0 or (must[i]["list"] as Array).size() > (must[cells]["list"] as Array).size()):
				cells = i
		if cells >= 0:
			(must[cells]["list"] as Array).pop_back()   # the same list as the box's own cells
			(must[cells] as Dictionary).erase("_h")
			continue
		var last := -1
		for i in range(1, must.size()):
			if (must[i] as Dictionary).has("story") or String(must[i]["kind"]) in ["READER", "HUNT"]:
				last = i
		if last < 0:
			last = must.size() - 1
		if last < 1:
			return
		must.remove_at(last)


## The blocks over the columns: one with a column of its own there (-1: the last), a story never on the tinted ground, the
## others into the shortest column in their order; `turn` puts the last (1), the last but one (2) or both (3) into another
## column, 4 shares out the tallest first. In a column the blocks keep their order. The pictures go to their places last.
static func _share_out(ed: Dictionary, all: Array, wide: Array, pics: Array, tint: int, turn: int) -> Array:
	var cols: Array = []
	var tall: Array = []
	var many := wide.size()
	for c in many:
		cols.append([])
		tall.append(0.0)
	for row: Array in pics:
		tall[int(row[1])] += height_of(ed, row[0], SIZE_LIKED, float(wide[int(row[1])])) + GAP
	var free: Array = []
	for b: Dictionary in all:
		if b.has("col"):
			var c := int(b["col"]) if int(b["col"]) >= 0 else many - 1
			(cols[c] as Array).append(b)
			tall[c] += height_of(ed, b, SIZE_LIKED, float(wide[c])) + GAP
		else:
			free.append(b)
	var order: Array = range(free.size())
	if turn == 4:
		order = []
		for i in free.size():
			var at := order.size()
			while at > 0 and height_of(ed, free[int(order[at - 1])], SIZE_LIKED) < height_of(ed, free[i], SIZE_LIKED):
				at -= 1
			order.insert(at, i)
	var goes: Array = []
	goes.resize(free.size())
	for i: int in order:
		var b: Dictionary = free[i]
		var c := 0
		for other in range(1, many):
			if float(tall[other]) < float(tall[c]):
				c = other
		if (turn & 1 and i == free.size() - 1) or (turn & 2 and i == free.size() - 2):
			c = (c + 1) % many
		if tint >= 0 and c == tint and (b.has("story") or String(b["kind"]) in ["READER", "HUNT"]):
			c = 1 - tint if many == 2 else (0 if float(tall[0]) <= float(tall[2]) else 2)
		goes[i] = c
		tall[c] += height_of(ed, b, SIZE_LIKED, float(wide[c])) + GAP
	for i in free.size():
		(cols[int(goes[i])] as Array).append(free[i])
	for row: Array in pics:
		var col: Array = cols[int(row[1])]
		col.insert([0, mini(1, col.size()), col.size()][int(row[2])], row[0])
	return cols


static func height_of(ed: Dictionary, b: Dictionary, s: int, w := COL_W) -> float:
	if not b.has("_h"):
		b["_h"] = {}
		b["_c"] = content(ed, String(b["ref"]))
	var kept: Dictionary = b["_h"]
	var key := s + int(w) * 100
	if not kept.has(key):
		_measuring = true
		kept[key] = compose(ed, b, w, s, 0.0, [])
		_measuring = false
	return float(kept[key])


static func _col_height(ed: Dictionary, col: Array, s: int, w := COL_W) -> float:
	var h := 0.0
	for b: Dictionary in col:
		h += height_of(ed, b, s, w) + GAP
	return maxf(0.0, h - GAP)


## How well the columns fill their room: the biggest even size each fits at, what stays empty after the gaps and lines grew,
## and how far the sizes are from the liked one and from each other. {} when a column does not fit at all.
static func _score(ed: Dictionary, cols: Array, wide: Array, tall_of: Array) -> Dictionary:
	var sizes: Array = []
	var gaps: Array = []
	var score := 0.0
	var worst := 0.0
	for c in cols.size():
		var fit := _fit_column(ed, cols[c], float(wide[c]), float(tall_of[c]))
		if fit.is_empty():
			return {}
		sizes.append(fit["s"])
		gaps.append(fit["gap"])
		score += float(fit["score"])
		worst = maxf(worst, float(fit["gap"]))
		if c > 0:
			score += absf(int(sizes[c]) - int(sizes[c - 1])) * 6.0
	return {"score": score, "s": sizes, "gap": gaps, "worst": worst}


## The last resort's last resort: what must be printed as it is shared out, each column at the biggest size it fits, a
## column that has nothing left without words.
static func _whatever(ed: Dictionary, must: Array, wide: Array, tall_of: Array, pics: Array, tint: int) -> Dictionary:
	var cols := _share_out(ed, must, wide, pics, tint, 0)
	var sizes: Array = []
	var gaps: Array = []
	for c in cols.size():
		var fit := _fit_column(ed, cols[c], float(wide[c]), float(tall_of[c]))
		sizes.append(fit.get("s", SIZE_LEAST))
		gaps.append(fit.get("gap", 0.0))
	return {"score": 0.0, "s": sizes, "gap": gaps, "worst": 0.0, "cols": cols, "k": 0}


## One column `w` wide: {s: the biggest even size at which it fits `tall`, gap: what stays empty after the gaps and lines
## grew, score}. {} when it does not fit at the smallest size.
static func _fit_column(ed: Dictionary, col: Array, w: float, tall: float) -> Dictionary:
	if col.is_empty() or _col_height(ed, col, SIZE_LEAST, w) > tall:
		return {}
	var lo := 0
	var hi := int((SIZE_MOST - SIZE_LEAST) / 2.0)
	while lo < hi:
		var mid := int((lo + hi + 1) / 2.0)
		if _col_height(ed, col, SIZE_LEAST + 2 * mid, w) <= tall:
			lo = mid
		else:
			hi = mid - 1
	var s := SIZE_LEAST + 2 * lo
	var left := tall - _col_height(ed, col, s, w)
	var room := (col.size() - 1) * GAP_MORE + (tall - left) * LEAD_MORE * 0.6
	var gap := maxf(0.0, left - room)
	return {"s": s, "gap": gap, "score": gap * 4.0 + left * 0.3 + ((SIZE_LIKED - s) * 14.0 if s < SIZE_LIKED else (s - SIZE_LIKED) * 5.0)}


## The blocks of a column at their places: what is left goes into the lines first (up to LEAD_MORE), then evenly over the
## gaps, so the last block ends on `top` + `tall`.
static func _set_column(ed: Dictionary, col: Array, x: float, top: float, tall: float, s: int, w := COL_W) -> Array:
	var low := _col_height(ed, col, s, w)
	var high := -GAP
	for b: Dictionary in col:
		high += compose(ed, b, w, s, LEAD_MORE, []) + GAP
	var lead := LEAD_MORE   # a column's height grows evenly with its lines
	if high > tall:
		lead = maxf(0.0, LEAD_MORE * (tall - low) / maxf(1.0, high - low) - 0.001)
	var used := 0.0
	var tops: Array = []
	for b: Dictionary in col:
		var h := compose(ed, b, w, s, lead, [])
		tops.append(h)
		used += h
	var gap := (tall - used) / maxi(1, col.size() - 1)
	var out: Array = []
	var y := top
	for i in col.size():
		var row := clean(col[i])
		row["r"] = [snappedf(x, 0.1), snappedf(y, 0.1), snappedf(w, 0.1), snappedf(float(tops[i]), 0.1)]
		row["s"] = s
		row["l"] = lead
		out.append(row)
		y += float(tops[i]) + gap
	return out


## A block as the edition keeps it: nothing the fit used for itself.
static func clean(b: Dictionary) -> Dictionary:
	var row := {}
	for key: Variant in b:
		if not String(key) in ["_h", "_c", "col", "tease", "story", "list", "map"]:
			row[key] = b[key]
	return row


# ------------------------------------------------------------------ an exchange's page

const X_GAP := 28.0            # between two companies
const X_RAIL := 304.0          # the narrow column with the index beside the companies
## What the words and the price of a company are printed in, the largest first: [name, text, price, lines of the name,
## lines of what it does]. The first that leaves its graph enough room is taken, the same for every company of a page.
const X_SIZES := [[44, 30, 60, 2, 3], [38, 28, 52, 2, 2], [34, 26, 46, 2, 2], [32, 24, 44, 2, 2], [30, 24, 42, 2, 2], [28, 22, 38, 2, 2],
	[30, 24, 40, 1, 1], [28, 22, 36, 1, 1], [26, 22, 34, 1, 1], [22, 20, 30, 1, 1]]
## What a page says about itself where there is room, each at most once in an edition. All of it is so whatever the market
## does; none of it is advice.
const X_NOTES := [
	["What the index is", "It is the average of all the companies on its page. It stands at 100 when each of them is worth its starting price."],
	["How to read a graph", "Every graph has a scale of its own at its left. The squares are the first and the last price."],
	["When a price hits the floor", "Every company has a floor. One that falls to it is bankrupt. The city bails it out, its price starts again, and every holder is left with fewer shares."],
	["Taken at press time", "The prices are those of the moment the presses started. The market did not wait for the ink to dry."],
	["What moves a price", "A new price is set every market day. News, buying and selling push it in between."],
	["Prices, not advice", "The Herald prints what a share costs. What it is worth is for the reader to say."],
	["The short names", "The letters before the words about a company are its short name on the exchange."],
	["Up, down or level", "A triangle that points up is a rise and one that points down is a fall. A bar is a price that stayed where it was."],
]


## The arrangements an exchange's page can have with `n` companies. Every company is on every one of them.
##   x_grid  the index across the top, the companies two by two under it
##   x_rows  the index across the top, each company over the whole width with its graph beside it
##   x_lead  as x_grid, but the company that moved most comes first and over the whole width
##   x_rail  the index and the notes down the left side, the companies one under the other beside them
static func exchange_layouts(n: int) -> Array:
	var out: Array = []
	if n >= 3:
		out.append("x_grid")
	if n <= 5:
		out.append("x_rows")
	if n >= 3 and n <= 5:
		out.append("x_lead")
	if n >= 3 and n <= 5:   # one or two would leave more room than there is to say, six have no room for a long name
		out.append("x_rail")
	return out


## One exchange's page: its index with a wide graph, how many rose and fell, and every company of it with its price, what
## changed, and a graph of its own. {page, fit} as _inside.
static func _exchange_page(ctx: Dictionary, p: int) -> Dictionary:
	var ed: Dictionary = ctx["ed"]
	var of: Dictionary = ctx["pages"][p]
	var e := int(of["x"])
	var ex: Dictionary = exchanges_of(ed)[e]
	var n := (ex["companies"] as Array).size()
	var suits := {}
	for name: String in exchange_layouts(n):
		suits[name] = 1.0
	var order := _order(ctx, p, suits)
	var how := String(order[0]) if not order.is_empty() else String(exchange_layouts(n)[0])   # one company: only one of them fits
	ctx["how"][String(of["id"])] = how
	var said := _exchange_words(ed, ex)
	var blocks: Array = []
	var shown: Array = range(n)
	var index := {"kind": "XINDEX", "ref": "x:%d" % e, "how": "band", "say": said["say"], "since": _since(ed)}
	if how == "x_rail":
		index["how"] = "rail"
		var side := compose(ed, index, X_RAIL, 24, 0.0, [])
		blocks.append(_at(index, MARGIN, TOP, X_RAIL, side, 24))
		blocks.append_array(_notes(ctx, ex, Rect2(MARGIN, TOP + side + GAP, X_RAIL, BOTTOM - TOP - side - GAP), 1))
		var right := Rect2(MARGIN + X_RAIL + GUT, TOP, LIVE_W - X_RAIL - GUT, BOTTOM - TOP)
		_companies(ctx, ex, e, shown, right, 1, true, blocks)
	else:
		index["h"] = 150.0 if n >= 7 else (300.0 if n <= 2 else 206.0)
		var band := compose(ed, index, LIVE_W, 26, 0.0, [])
		blocks.append(_at(index, MARGIN, TOP, LIVE_W, band, 26))
		var rest := Rect2(MARGIN, TOP + band + X_GAP, LIVE_W, BOTTOM - TOP - band - X_GAP)
		if how == "x_lead":
			var first := int(said["top"])
			shown.erase(first)
			var tall: float = rest.size.y / (1.0 + ceil(shown.size() / 2.0)) * 0.94
			_companies(ctx, ex, e, [first], Rect2(rest.position, Vector2(LIVE_W, tall)), 1, true, blocks)
			rest = Rect2(MARGIN, rest.position.y + tall + X_GAP, LIVE_W, rest.size.y - tall - X_GAP)
		_companies(ctx, ex, e, shown, rest, 1 if how == "x_rows" else 2, how == "x_rows", blocks)
	ctx["tops"][p] = {"head": said["head"], "line": said["say"]}
	return {"page": {"id": of["id"], "name": of["name"], "motto": of["motto"], "kind": "exchange", "secs": [], "how": how, "blocks": blocks},
		"fit": {"s": [int(blocks[1]["s"]), int(blocks[blocks.size() - 1]["s"])], "gap": [0.0, 0.0], "more": 0, "how": how}}


static func _since(ed: Dictionary) -> String:
	return "over the month" if bool(ed.get("monthly", false)) else ("over the week" if bool(ed.get("weekly", false)) else "since the last paper")


## How an exchange did, in words: {head: its index, say: how many rose and fell and who moved most, top: that company}.
static func _exchange_words(ed: Dictionary, ex: Dictionary) -> Dictionary:
	var up := 0
	var down := 0
	var fresh := 0
	var top := 0
	var most := 0.0
	var all: Array = ex["companies"]
	for i in all.size():
		var was := float(all[i].get("was", 0.0))
		if was <= 0.0:
			fresh += 1
			continue
		var c := (float(all[i].get("price", 0.0)) - was) / was * 100.0
		up += 1 if c >= 0.05 else 0
		down += 1 if c <= -0.05 else 0
		if absf(c) > absf(most):
			most = c
			top = i
	var ix := float(ex.get("ix", 0.0))
	var before := float(ex.get("was", 0.0))
	var head := "Index at %.1f" % ix
	if before > 0.0:
		head = "Index %s" % change_words((ix - before) / before * 100.0)
	var say := ""
	if fresh == all.size():
		say = "These prices are the first the Herald prints of this exchange."
	elif up + down == 0:
		say = "No company on this exchange moved %s." % _since(ed)
	else:
		if up > 0 and down > 0:
			say = "%s rose and %s fell %s." % [_cap(_count_of(up, "company", "companies")), number(down), _since(ed)]
		else:
			say = "%s %s and none %s %s." % [_cap(_count_of(up + down, "company", "companies")), "rose" if up > 0 else "fell", "fell" if up > 0 else "rose", _since(ed)]
		if up + down > 1:
			say += " %s moved most, %s." % [String(all[top].get("name", "")), change_words(most)]
	return {"head": head, "say": say, "top": top}


## The companies `list` (their places in the exchange) in `area`, `across` beside each other, each with its graph under
## its words or, `wide`, beside them. What they leave empty goes to the notes: the last place of a row, and what is left
## under them when there are so few that they would be blown up.
static func _companies(ctx: Dictionary, ex: Dictionary, e: int, list: Array, area: Rect2, across: int, wide: bool, blocks: Array) -> void:
	var ed: Dictionary = ctx["ed"]
	var rows := int(ceil(list.size() / float(across)))
	var w := (area.size.x - (across - 1) * GUT) / across
	var h := (area.size.y - (rows - 1) * X_GAP) / rows
	var most := 330.0 if wide else 360.0
	if h > most and area.size.y - rows * (most + X_GAP) >= 150.0:
		h = most
	var cards: Array = []
	for i: int in list:
		cards.append({"kind": "XCARD", "ref": "x:%d:%d" % [e, i], "h": snappedf(h, 0.1), "wide": wide})
	var s := _card_sizes(ed, cards, w, h, wide, across)
	for i in cards.size():
		blocks.append(_at(cards[i], area.position.x + (i % across) * (w + GUT), area.position.y + int(i / float(across)) * (h + X_GAP), w, h, s))
	var y := area.position.y + rows * (h + X_GAP)
	if list.size() % across != 0:
		blocks.append_array(_notes(ctx, ex, Rect2(area.position.x + w + GUT, y - h - X_GAP, w, h), 1))
	if area.end.y - y > 100.0:
		blocks.append_array(_notes(ctx, ex, Rect2(area.position.x, y, area.size.x, area.end.y - y), 2))


## Picks the sizes of a page's companies (X_SIZES) and writes them on the cards, with the place where the graphs of a row
## start, so that they stand in a line. Returns the size of the text.
static func _card_sizes(ed: Dictionary, cards: Array, w: float, h: float, wide: bool, across: int) -> int:
	var tw := _card_words(w, wide)
	for i in X_SIZES.size():
		var row: Array = X_SIZES[i]
		var tall := 0.0
		var rows := 1
		var foot: Array = []   # the words' foot, row by row
		for at in cards.size():
			var b: Dictionary = cards[at]
			b["ns"] = row[0]
			b["ps"] = row[2]
			b["nl"] = row[3]
			b["al"] = row[4]
			var c := content(ed, String(b["ref"]))
			var words := _card_text(b, c, tw, int(row[1]), [])
			tall = maxf(tall, words)
			if at % across == 0:
				foot.append(0.0)
			foot[foot.size() - 1] = maxf(float(foot[foot.size() - 1]), words)
			rows = maxi(rows, _under(c.get("line", []), int(c.get("days", 0)), true, w - tw - 24.0 if wide else w, _label(int(row[1]))).size())
		var most := 0.0   # room the graphs have on average: one long name does not make every row's small
		for at in cards.size():
			cards[at]["gt"] = 12.0 if wide else snappedf(float(foot[int(at / float(across))]) + 8.0, 0.1)
			cards[at]["lr"] = rows
			most += (h - float(cards[at]["gt"]) - rows * pitch(_label(int(row[1])), false)) / cards.size()
		var least := h - tall - 8.0 - rows * pitch(_label(int(row[1])), false)
		if (tall <= h if wide else most >= h * 0.4 and least >= 74.0) or i == X_SIZES.size() - 1:
			for b: Dictionary in cards if wide and tall > h else []:   # a long name with trouble under its price
				b["tight"] = true
			for b: Dictionary in cards if tall <= h else []:   # beside its graph each has room of its own: more of what the company does
				while wide and int(b["al"]) < 4:
					b["al"] = int(b["al"]) + 1
					if _card_text(b, content(ed, String(b["ref"])), tw, int(row[1]), []) > h:
						b["al"] = int(b["al"]) - 1
						break
			return int(row[1])
	return SMALL_MIN


static func _card_words(w: float, wide: bool) -> float:
	return round(w * (0.44 if w > 700.0 else 0.5)) if wide else w


static func _label(s: int) -> int:
	return clampi(s - 4, SMALL_MIN, 22)


## The notes in `area`: the exchange's own news first, then what the page says about itself, in `across` columns that
## each fill it from top to bottom.
static func _notes(ctx: Dictionary, ex: Dictionary, area: Rect2, across: int) -> Array:
	var ed: Dictionary = ctx["ed"]
	var id := String(ex.get("id", ""))
	if not ctx.has("xnotes"):
		var all: Array = []
		for i in X_NOTES.size():
			var note: Array = X_NOTES[posmod(int(ctx["n"]) + i, X_NOTES.size())]
			all.append({"kind": "LIST", "note": true, "title": String(note[0]), "lines": note.slice(1)})
		ctx["xnotes"] = all
		ctx["xnews"] = {}
		ctx["xsaid"] = {}
	var pool: Array = ctx["xnotes"]
	var out: Array = []
	var w := (area.size.x - (across - 1) * GUT) / across
	for column in across:
		var first: Array = []
		if not (ctx["xnews"] as Dictionary).has(id):
			ctx["xnews"][id] = true
			var lines := _news_left(ctx, ex)
			if not lines.is_empty():
				first.append({"kind": "LIST", "title": "Heard on the floor", "lines": lines})
		var best := {}
		var picks: Array = [[]]   # nothing, one, two or three of the notes that are left
		for i in pool.size():
			picks.append([i])
			for j in range(i + 1, pool.size()):
				picks.append([i, j])
				if area.size.y > 420.0 and j + 1 < pool.size():
					picks.append([i, j, j + 1])
		for pick: Array in picks:
			var col: Array = first.duplicate()
			for i: int in pick:
				col.append(pool[i])
			for b: Dictionary in col:
				b["_c"] = b if not b.has("_c") else b["_c"]
				b["_h"] = b.get("_h", {})
			var fit := _fit_column(ed, col, w, area.size.y)
			if not fit.is_empty() and (best.is_empty() or float(fit["score"]) < float(best["score"])):
				best = fit
				best["pick"] = pick
				best["col"] = col
		if best.is_empty() and not first.is_empty() and (first[0]["lines"] as Array).size() > 0:
			(ctx["xnews"] as Dictionary).erase(id)   # its news has no room here
			for text: String in first[0]["lines"]:
				(ctx["xsaid"] as Dictionary).erase(text)
			continue
		if best.is_empty():
			continue
		var set_of: Array = []
		for b: Dictionary in best["col"]:
			var row := {"kind": "LIST", "ref": _box(ctx, {"title": b["title"], "lines": b["lines"]})}
			if b.has("note"):
				row["note"] = true
			set_of.append(row)
		out.append_array(_set_column(ed, set_of, area.position.x + column * (w + GUT), area.position.y, area.size.y, int(best["s"]), w))
		var used: Array = best["pick"]
		for i in range(used.size() - 1, -1, -1):
			pool.remove_at(int(used[i]))
	return out


## The exchange's news that no story of this edition and no page before tells, the newest first, three at most. A line that
## names a company of another exchange has no place here.
static func _news_left(ctx: Dictionary, ex: Dictionary) -> Array:
	var told := PackedStringArray()
	for row: Dictionary in ctx["arts"]:
		var body: Variant = (row["a"] as Dictionary).get("body", [])
		told.append(" ".join(sentences(body)))
	var all := " ".join(told)
	var others := PackedStringArray()
	for other: Dictionary in exchanges_of(ctx["ed"]):
		if String(other.get("id", "")) != String(ex.get("id", "")):
			for c: Dictionary in other["companies"]:
				others.append(String(c.get("name", "")))
	var out: Array = []
	var list: Array = ex.get("news", []) if ex.get("news") is Array else []
	for i in range(list.size() - 1, -1, -1):
		var text := String(list[i])
		var first := sentences([text])
		var strange := false
		for name: String in others:
			strange = strange or (name != "" and text.contains(name))
		if out.size() < 3 and not strange and not first.is_empty() and not all.contains(first[0]) and not (ctx["xsaid"] as Dictionary).has(text) and not out.has(text):
			out.append(text)
	for text: String in out:
		ctx["xsaid"][text] = true
	return out


# the index, a company and their graphs, drawn

static func _dollars(v: float) -> String:
	return "$" + _with_commas("%.2f" % v)


static func _with_commas(text: String) -> String:
	var at := text.find(".")
	var whole := text.left(at) if at >= 0 else text
	return money(int(whole)).trim_prefix("$") + (text.substr(at) if at >= 0 else "")


## The mark of a change in ink: a triangle up or down, a bar for a price that stayed. Its width.
static func _mark(out: Array, way: int, x: float, y: float, s: int) -> float:
	var a := s * 0.72
	var top := y + s * 0.26
	if way == 0:
		out.append({"r": Rect2(x, top + a * 0.36, a, a * 0.26), "c": 0})
	elif way > 0:
		out.append({"f": PackedVector2Array([Vector2(x, top + a), Vector2(x + a / 2.0, top), Vector2(x + a, top + a)]), "c": 0})
	else:
		out.append({"f": PackedVector2Array([Vector2(x, top), Vector2(x + a, top), Vector2(x + a / 2.0, top + a)]), "c": 0})
	return a


## What an exchange's index or a company's price did: [the way, "up $1.20, 4.1%"].
static func _moved(now: float, was: float, dollars: bool) -> Array:
	if was <= 0.0:
		return [0, "New in this paper"]
	var by := now - was
	if absf(by) < (0.005 if dollars else 0.05):
		return [0, "level"]
	var size := _dollars(absf(by)) if dollars else "%.1f points" % absf(by)
	return [1 if by > 0.0 else -1, "%s %s, %.1f%%" % ["up" if by > 0.0 else "down", size, absf(by) / was * 100.0]]


## The index: its number large, what changed and its graph beside them, and under both how the exchange did ("band"), or
## all of it one under the other ("rail").
static func _c_index(b: Dictionary, c: Dictionary, W: float, s: int, out: Array) -> float:
	var rail := String(b.get("how", "band")) == "rail"
	var line: Array = c.get("line", [])
	var days := int(c.get("days", 0))
	var tall := 0.0 if rail else float(b.get("h", 206.0))
	var w := W if rail else 300.0
	out.append({"r": Rect2(0, 0, W, 4.0), "c": 0})
	var small := _small(s)
	var y := _line(out, "THE %s INDEX" % String(c.get("tag", "")), 0.0, 10.0, w, small, true, 0, 0)
	var big := 96 if rail or tall >= 280.0 else (84 if tall >= 190.0 else 66)
	var number_text := _with_commas("%.1f" % float(c.get("ix", 0.0)))
	while width_of(number_text, big, true) > w and big > 40:
		big -= 4
	y = _line(out, number_text, 0.0, y, w, big, true, 0, 0)
	var moved := _moved(float(c.get("ix", 0.0)), float(c.get("was", 0.0)), false)
	var ms := s
	while ms > SMALL_MIN and width_of(String(moved[1]), ms, true) > w - ms - 6.0:
		ms -= 1
	var a := _mark(out, int(moved[0]), 0.0, y, ms)
	y = _line(out, String(moved[1]), a + 8.0, y, w - a - 8.0, ms, true, 0, 0)
	if rail:
		y = _para(out, String(b.get("say", "")), 0.0, y + 8.0, W, s, false, 0, 0.0) + 8.0
		var rows := _under(line, days, false, W, SMALL_MIN)
		_graph(out, line, days, Rect2(0, y, W, 210.0), SMALL_MIN, false, -1, rows)
		return y + 210.0 + rows.size() * pitch(SMALL_MIN, false)
	if tall >= 280.0:
		y = _para(out, "since the last paper" if String(b.get("since", "")) == "" else String(b["since"]), 0.0, y, w, small, false, 1, 0.0)
	var under := _under(line, days, false, W - w - 26.0, small)
	_graph(out, line, days, Rect2(w + 26.0, 12.0, W - w - 26.0, tall - 12.0 - under.size() * pitch(small, false)), small, false, -1, under)
	return _para(out, String(b.get("say", "")), 0.0, tall + 6.0, W, s, true, 0, 0.0)


## A company: its name, its price, what it does, what changed, trouble the public can see, and its graph.
static func _c_card(b: Dictionary, c: Dictionary, W: float, s: int, out: Array) -> float:
	var wide := bool(b.get("wide", false))
	var h := float(b.get("h", 200.0))
	out.append({"r": Rect2(0, 0, W, 4.0), "c": 0})
	var tw := _card_words(W, wide)
	_card_text(b, c, tw, s, out)
	var x := tw + 24.0 if wide else 0.0
	var line: Array = c.get("line", [])
	var small := _label(s)
	var rows := _under(line, int(c.get("days", 0)), true, W - x, small)
	var top := float(b.get("gt", 12.0))
	_graph(out, line, int(c.get("days", 0)), Rect2(x, top, W - x, h - top - maxi(rows.size(), int(b.get("lr", 1))) * pitch(small, false)), small, true, int(c.get("bi", -1)), rows)
	return h


## The words of a company in a column `w` wide, the y under them. Beside a graph the price stands under the name, else
## at its right.
static func _card_text(b: Dictionary, c: Dictionary, w: float, s: int, out: Array) -> float:
	var wide := bool(b.get("wide", false))
	var tight := bool(b.get("tight", false))   # even the smallest size is too tall for a card of this page (_card_sizes)
	var ps := int(b["ps"])
	var price := _dollars(float(c.get("price", 0.0)))
	var pw := width_of(price, ps, true)
	var top := 11.0
	var room := w if wide else w - pw - 18.0
	var ns := _whole_words(String(c.get("name", "")), room, int(b["ns"]))
	var names := wrap_text(String(c.get("name", "")), room, ns, true)
	var nl := int(b["nl"])
	while names.size() > nl and ns > SMALL_MIN + 2:
		ns -= 2
		names = wrap_text(String(c.get("name", "")), room, ns, true)
	var under := false   # a long name takes the whole line, and the price stands on the next one
	if names.size() > nl and not wide and nl == 1:
		ns = mini(24, int(b["ns"]))
		while ns > SMALL_MIN and width_of(String(c.get("name", "")), ns, true) > w * 0.98:
			ns -= 1
		names = wrap_text(String(c.get("name", "")), w, ns, true)
		under = names.size() == 1
		room = w if under else room
	if names.size() > nl:   # a name is always printed whole: it gets a second line
		nl = 2
		ns = _whole_words(String(c.get("name", "")), room, 22 if tight else 26)
		names = wrap_text(String(c.get("name", "")), room, ns, true)
		while names.size() > nl and ns > SMALL_MIN:
			ns -= 1
			names = wrap_text(String(c.get("name", "")), room, ns, true)
	var y := top
	for i in mini(names.size(), nl):
		y = _line(out, names[i] if i < nl - 1 or names.size() <= nl else _dots(names[i], room, ns, true), 0.0, y, room, ns, true, 0, 0)
	var price_y := y + 8.0 if under else top - ps * 0.1
	if not wide:
		_line(out, price, 0.0, price_y, w, ps, true, 0, 2)
		if not under:
			y = maxf(y, price_y + pitch(ps, true))
	var aw := w - pw - 18.0 if under else w
	var about := wrap_text("%s: %s" % [String(c.get("tag", "")), String(c.get("about", ""))], aw, s, false)
	var parts := sentences([String(c.get("about", ""))])
	if about.size() > int(b["al"]) and parts.size() > 1:   # too long for the room: its first sentence
		about = wrap_text("%s: %s" % [String(c.get("tag", "")), parts[0]], aw, s, false)
	var al := int(b["al"])
	if tight and al > 1 and y + mini(al, about.size()) * pitch(s, false) + pitch(ps, true) + 2.0 * pitch(s, true) > float(b.get("h", 200.0)):
		al = 1   # a name of two lines leaves room for one line of what it does
	var moved := _moved(float(c.get("price", 0.0)), float(c.get("was", 0.0)), true)
	var mw := s * 0.72 + 8.0 + width_of(String(moved[1]), s, true)
	var trouble := _trouble(c)
	while tight and ps > 28:   # and trouble under the price takes a smaller price
		var own := 0.0 if pw + 18.0 + mw <= w else pitch(s, true)
		var foot := y + mini(al, about.size()) * pitch(s, false) + pitch(ps, true) + own + (0.0 if trouble == "" else pitch(s, true) + 2.0)
		if foot <= float(b.get("h", 200.0)):
			break
		ps -= 2
		pw = width_of(price, ps, true)
	for i in mini(about.size(), al):
		y = _line(out, about[i] if i < al - 1 or about.size() <= al else _dots(about[i], aw, s, false), 0.0, y, aw, s, false, 1, 0)
	if under:
		y = maxf(y, price_y + pitch(ps, true))
	var x := 0.0
	var low := 0.0   # the foot of a price that stands on the line of its change
	if wide:
		_line(out, price, 0.0, y, w, ps, true, 0, 0)
		low = y + pitch(ps, true)
		if pw + 18.0 + mw <= w:
			x = pw + 18.0
			y += (ps - s) * 0.86
		else:
			y += pitch(ps, true)
	else:
		y += 2.0
	var a := _mark(out, int(moved[0]), x, y, s)
	_line(out, String(moved[1]), x + a + 8.0, y, w - x - a - 8.0, s, true, 0, 0)
	if trouble != "":
		if x + mw + 18.0 + width_of(trouble, s, true) > w:
			y = maxf(y + pitch(s, true) + 2.0, low)
			_line(out, trouble, 0.0, y, w, s, true, 1, 0)
		else:
			_line(out, trouble, 0.0, y, w, s, true, 1, 2)
	return maxf(y + pitch(s, true), low)


static func _trouble(c: Dictionary) -> String:
	if float(c.get("near", 0.0)) > 0.0:
		return "Near its floor, %s" % _dollars(float(c["near"]))
	var days := int(c.get("bail", -1))
	if days < 0:
		return ""
	return "Bailed out today" if days == 0 else ("Bailed out %d day%s ago" % [days, "" if days == 1 else "s"])


## The words under a graph, a row or two: [[left, middle, right]]. Highest and lowest stand between the first price and the
## last when there is room.
static func _under(line: Array, days: int, dollars: bool, w: float, s: int) -> Array:
	if line.is_empty():
		return [["No price yet", "", ""]]
	var lo := float(line[0])
	var hi := lo
	for v: Variant in line:
		lo = minf(lo, float(v))
		hi = maxf(hi, float(v))
	var first := "First day" if line.size() < 2 or days <= 0 else "%d day%s ago %s" % [days, "" if days == 1 else "s", _dollars(float(line[0])) if dollars else "%.1f" % float(line[0])]
	var ends := "High %s, low %s" % ([_with_commas("%.2f" % hi), _with_commas("%.2f" % lo)] if dollars else ["%.1f" % hi, "%.1f" % lo])
	if width_of(first, s, false) + width_of(ends, s, false) + width_of("Today", s, false) + 30.0 <= w:
		return [[first, ends, "Today"]]
	return [[first, "", "Today"], [ends, "", ""]]


## The scale of a graph: [the value at its foot, a step, how many steps], round numbers with both ends inside. A line that
## hardly moves keeps a scale of a few percent, so that a flat price looks flat.
static func scale_of(line: Array, most: int) -> Array:
	var lo := float(line[0])
	var hi := lo
	for v: Variant in line:
		lo = minf(lo, float(v))
		hi = maxf(hi, float(v))
	var least := maxf(hi * 0.04, 0.1)
	if hi - lo < least:
		var middle := (hi + lo) / 2.0
		lo = maxf(0.0, middle - least / 2.0)
		hi = lo + least
	var ten := pow(10.0, floor(log((hi - lo) / most) / log(10.0)))
	var best: Array = []
	for m: float in [1.0, 2.0, 2.5, 3.0, 4.0, 5.0, 10.0, 20.0]:
		var step := m * ten
		var foot: float = floor(lo / step + 0.0001) * step
		var n := maxi(1, int(ceil((hi - foot) / step - 0.0001)))
		if n <= most and (best.is_empty() or n * step < float(best[1]) * int(best[2]) - step * 0.001):
			best = [foot, step, n]   # the numbers that lie closest around the line
	return best if not best.is_empty() else [lo, hi - lo, 1]


## A line graph in the paper's own ink in `r`: a scale at the left with a thin line at each number, a light tint under a
## strong line, the first and the last value marked, a bailout as an upright line, and `rows` (_under) under it.
static func _graph(out: Array, line: Array, _days: int, r: Rect2, s: int, dollars: bool, bail: int, rows: Array) -> void:
	var y := r.end.y
	for row: Array in rows:
		_line(out, String(row[0]), r.position.x, y, r.size.x, s, false, 1, 0)
		if String(row[1]) != "":
			var x0 := r.position.x + width_of(String(row[0]), s, false)   # in the middle of what the two others leave
			var x1 := r.end.x - width_of(String(row[2]), s, false)
			_line(out, String(row[1]), x0, y, x1 - x0, s, false, 1, 1)
		_line(out, String(row[2]), r.position.x, y, r.size.x, s, false, 1, 2)
		y += pitch(s, false)
	if line.is_empty():
		return
	var half := pitch(s, false) / 2.0
	var scale := scale_of(line, clampi(int((r.size.y - half * 2.0) / (half * 2.3)), 1, 3))   # its numbers never touch
	var step := float(scale[1])
	var n := int(scale[2])
	var said: Array = []
	var lw := 0.0
	for i in n + 1:
		var v := float(scale[0]) + i * step
		var text := ("%d" % int(round(v))) if step >= 1.0 and absf(step - round(step)) < 0.001 else ("%.2f" % v if dollars or step < 0.1 else "%.1f" % v)
		text = ("$" if dollars else "") + _with_commas(text)
		said.append(text)
		lw = maxf(lw, width_of(text, s, false))
	var plot := Rect2(r.position.x + lw + 8.0, r.position.y + half, r.size.x - lw - 8.0, r.size.y - half * 2.0)
	var tall := plot.size.y
	for i in n + 1:
		_line(out, String(said[i]), r.position.x, plot.end.y - tall * i / n - half, lw, s, false, 1, 2)
	var values: Array = line if line.size() > 1 else [line[0], line[0]]
	var points := PackedVector2Array()
	for i in values.size():
		points.append(Vector2(plot.position.x + 6.0 + (plot.size.x - 12.0) * i / (values.size() - 1),
			plot.end.y - tall * (float(values[i]) - float(scale[0])) / (n * step)))
	var foot := plot.end.y + half * 0.6
	var shape := points.duplicate()
	shape.append(Vector2(points[points.size() - 1].x, foot))
	shape.append(Vector2(points[0].x, foot))
	out.append({"f": shape, "c": 3})
	for i in n + 1:
		out.append({"r": Rect2(plot.position.x, plot.end.y - tall * i / n - 0.5, plot.size.x, 1.0), "c": 1})
	if bail >= 0 and bail < values.size():
		out.append({"r": Rect2(points[bail].x - 1.0, plot.position.y, 2.0, foot - plot.position.y), "c": 1})
	out.append({"l": points, "w": 3.0, "c": 0})
	for at: Vector2 in [points[0], points[points.size() - 1]]:
		out.append({"r": Rect2(at.x - 5.0, at.y - 5.0, 10.0, 10.0), "c": 0})


# ------------------------------------------------------------------ the front

## The front, in one of FRONTS: the lead's head, its picture (f_type has none), how it begins and the page it goes on to,
## the day in brief, and one teaser for every other page.
##   f_left   head over the page, picture at the left; the teasers in two rows of cards
##   f_right  head over the page, picture at the right; the teasers as a list with large page numbers
##   f_over   head over a picture as wide as the page; list
##   f_under  a picture as wide as the page, the head under it; list
##   f_type   no picture: the largest head, the day on a tinted ground; cards
##   f_two    two stories side by side, each with a head of its own; list
##   f_side   everything about the lead in a wide column, the teasers down a tinted one
## In steps, as _inside_step.
static func _front_step(ctx: Dictionary, at: Dictionary) -> Dictionary:
	var last := String(LAST_RESORT["front"])
	if at.is_empty():
		at["parts"] = _front_parts(ctx)
		at["order"] = _order(ctx, 0, suits_front(at["parts"]["facts"]))
		at["tried"] = 0
		return {}
	var parts: Dictionary = at["parts"]
	var order: Array = at["order"]
	var tried := int(at["tried"])
	var how := last
	var made := {}
	if at.has("made"):   # what the step before made of it, when it leaves no hole
		how = String(order[tried - 1])
		made = at["made"]
		at.erase("made")
		if how != last and _hole_of(ctx["ed"], made["blocks"], FRONT_TOP) > EMPTY_MOST:
			return {}
	elif tried < mini(order.size(), TRIES) and _time_for(ctx, (ctx["pages"] as Array).size() - 1, tried):
		at["tried"] = tried + 1
		made = _front_as(ctx, parts, String(order[tried]), String(order[tried]) == last)
		if not made.is_empty():
			at["made"] = made
		return {}
	else:
		made = _front_as(ctx, parts, last, true)
	_take(ctx, "front", how)
	return {"page": {"id": "front", "name": PAGES[0]["name"], "motto": "", "kind": "front", "secs": ["front"], "how": how, "rules": made["rules"],
		"blocks": made["blocks"]}, "fit": {"how": how, "s": made["s"], "gap": [0.0, 0.0], "more": 0}}


## The largest empty part of a page made of these blocks, which begin at `top`.
static func _hole_of(ed: Dictionary, blocks: Array, top: float) -> float:
	var boxes: Array = [Rect2(MARGIN, MARGIN, LIVE_W, top - 1.0 - MARGIN)]
	for row: Array in marks_of(ed, {"blocks": blocks}):
		boxes.append(row[0])
	return float(empty_of(boxes)[0])


## What every front is made of.
static func _front_parts(ctx: Dictionary) -> Dictionary:
	var ed: Dictionary = ctx["ed"]
	var lead: Dictionary = ctx["lead"]
	var ref := ""
	var on := 0
	if lead.is_empty():
		ref = _box(ctx, {"title": "", "head": "Good morning, Brookhatten", "body": ["The city kept to itself since the last paper, and the Herald went looking inside it instead."]})
	else:
		ref = String(lead["ref"])
		on = int(lead["page"]) + 1 if int(lead["page"]) > 0 else 0
	var desk := int(lead.get("more", lead.get("page", 0)))
	var said := sentences(content(ed, ref).get("body", []))
	var cls := class_of(int(lead.get("score", 30)), int(lead.get("tier", 3)))
	var head := {"kind": "BANNER", "ref": ref, "k": _kicker_of(lead, ctx["pages"][desk]) if desk > 0 else "", "hs": 104 if cls in ["A", "B"] else 92}
	var rows := _day_rows(ctx)
	var day := {"kind": "DAY", "ref": _box(ctx, {"title": "At a glance", "rows": rows})}
	var pic := {"kind": "LEAD-S", "ref": ref if not lead.is_empty() else "", "photos": [""], "art": "day:%d" % (int(ctx["n"]) * 7),
		"cap": "Brookhatten in the morning, by the Herald's own artist.", "cl": CAPTION_LINES}
	if String(lead.get("district", "")) != "":
		pic["map"] = lead["district"]
	var open := {"kind": "OPEN", "ref": ref, "from": 0, "to": 1, "on": on if on > 0 else (desk + 1 if desk > 0 else 0), "whole": on == 0}
	if on > 0 and int(lead.get("px", 0)) > 0:
		open["px"] = int(lead["px"])
	if on == 0:
		open["to"] = said.size()   # it is on no other page: all of it
	elif said.size() > 1 and said[0].ends_with(":"):
		open["to"] = 2
	var teasers: Array = []
	var pages: Array = ctx["pages"]
	for p in range(1, pages.size()):
		var top: Dictionary = ctx["tops"].get(p, {})
		teasers.append({"kind": "TEASE", "ref": _box(ctx, {"title": String(pages[p]["short"]), "tag": String(pages[p]["tag"]), "head": String(top.get("head", "")),
			"line": String(top.get("line", "")), "page": p + 1})})
	var second := _second(ctx)
	return {"head": head, "day": day, "rows": rows.duplicate(), "pic": pic, "open": open, "teasers": teasers, "second": second, "said": said.size(),
		"bar": {"kind": "BAR", "ref": _box(ctx, {"title": "Inside this paper"})},
		"facts": {"class": "" if lead.is_empty() else cls, "said": said.size(), "second": not second.is_empty()}}


## Another story worth a place beside the lead: the one with the highest score that opens its page. {p, row}, {} for none.
static func _second(ctx: Dictionary) -> Dictionary:
	var best := {}
	for p: int in ctx["tops"]:
		var top: Dictionary = ctx["tops"][p]
		if not bool(top.get("story", false)):
			continue
		for row: Dictionary in ctx["arts"]:
			if String(row["ref"]) == String(top["ref"]) and sentences((row["a"] as Dictionary).get("body", [])).size() >= 2 \
					and (best.is_empty() or int(row["score"]) > int(best["row"]["score"])):
				best = {"p": p, "row": row}
	return best


static func _front_as(ctx: Dictionary, parts: Dictionary, name: String, last: bool) -> Dictionary:
	var ed: Dictionary = ctx["ed"]
	var blocks: Array = []
	var rules: Array = []
	var head: Dictionary = (parts["head"] as Dictionary).duplicate()
	var open: Dictionary = (parts["open"] as Dictionary).duplicate()
	var day: Dictionary = (parts["day"] as Dictionary).duplicate()
	var pic: Dictionary = (parts["pic"] as Dictionary).duplicate(true)
	content(ed, String(day["ref"]))["rows"] = (parts["rows"] as Array).duplicate()
	for t: Dictionary in parts["teasers"]:
		content(ed, String(t["ref"])).erase("alt")
	var y := FRONT_TOP
	var size := SIZE_LEAST
	var across := 2
	match name:
		"f_left", "f_right":
			var tall := compose(ed, head, LIVE_W, 32, 0.0, [])
			blocks.append(_at(head, MARGIN, y, LIVE_W, tall, 32))
			y += tall + 22.0
			_drawn(pic, "LEAD-S")
			var pw := 600.0
			var ph := compose(ed, pic, pw, 26, 0.0, [])
			var tw := LIVE_W - pw - 28.0
			var right := name == "f_right"
			blocks.append(_at(pic, MARGIN + (tw + 28.0 if right else 0.0), y, pw, ph, 26))
			size = _beside(ed, open, day, MARGIN if right else MARGIN + pw + 28.0, y, tw, ph, blocks)
			y += ph + 26.0
			across = 2 if right else 4
		"f_over", "f_under":
			head["hs"] = 76
			var one := fit_head(String(content(ed, String(head["ref"])).get("head", "")), LIVE_W, 84, 1)
			if int(one["size"]) >= 56 and not bool(one["over"]):   # over the page in one line
				head["hs"] = int(one["size"])
				head["hl"] = 1
			_drawn(pic, "PHO-W")
			var tall := compose(ed, head, LIVE_W, 32, 0.0, [])
			var ph := compose(ed, pic, LIVE_W, 26, 0.0, [])
			var over := name == "f_over"
			blocks.append(_at(head, MARGIN, y if over else y + ph + 14.0, LIVE_W, tall, 32))
			blocks.append(_at(pic, MARGIN, y + tall + 14.0 if over else y, LIVE_W, ph, 26))
			y += tall + ph + 32.0
			var room := clampf(BOTTOM - y - 350.0, 76.0, 220.0)   # the day has no place here: every line of it is on its own page
			if room < 130.0:
				size = _fit_open(ed, open, LIVE_W, room, room)
				blocks.append(_at(open, MARGIN, y, LIVE_W, compose(ed, open, LIVE_W, size, 0.0, []), size))
				y += compose(ed, open, LIVE_W, size, 0.0, []) + 20.0
			else:
				size = _abreast(ed, open, day, y, room, blocks)
				y += room + 22.0
		"f_type":
			head["hs"] = 150
			head["hl"] = 3
			var tall := compose(ed, head, LIVE_W, 32, 0.0, [])
			blocks.append(_at(head, MARGIN, y, LIVE_W, tall, 32))
			y += tall + 20.0
			rules.append([MARGIN, y - 8.0, LIVE_W, 2.0])
			var low := y + clampf(BOTTOM - y - 500.0, 180.0, 330.0)
			day["tint"] = true
			if int(parts["said"]) > 1 and int(open["to"]) < 2:
				open["to"] = 2
			size = _abreast(ed, open, day, y, low - y, blocks)
			y = low + 26.0
			across = 4
		"f_two":
			var low := _two(ctx, parts, head, open, day, pic, y, blocks)
			if low <= 0.0:
				return {}
			rules.append([MARGIN + COL_W + GUT / 2.0 - 0.5, y, 1.0, low - y])
			y = low + 24.0
		"f_side":
			return _beside_rail(ctx, parts, head, open, day, pic, last)
	if y > BOTTOM - 200.0 and not last:
		return {}
	var bh := compose(ed, parts["bar"], LIVE_W, 30, 0.0, [])
	blocks.append(_at(parts["bar"], MARGIN, y, LIVE_W, bh, 30))
	y += bh + 16.0
	var ts := _teasers(ed, parts["teasers"], MARGIN, y, LIVE_W, BOTTOM - y, across, last, blocks)
	return {} if ts == 0 else {"blocks": blocks, "rules": rules, "s": [size, ts]}


## How the story begins at the biggest size that leaves the day its room, and the day under it, both in one column of `w`
## by `h`. The size.
static func _beside(ed: Dictionary, open: Dictionary, day: Dictionary, x: float, y: float, w: float, h: float, blocks: Array) -> int:
	var size := _fit_open(ed, open, w, h, h * 0.62)
	var oh := compose(ed, open, w, size, 0.0, [])
	blocks.append(_at(open, x, y, w, oh, size))
	_fit_day(ed, day, x, y + oh + 24.0, w, h - oh - 24.0, blocks)
	return size


## The same two side by side over the page.
static func _abreast(ed: Dictionary, open: Dictionary, day: Dictionary, y: float, h: float, blocks: Array) -> int:
	var w := 572.0
	var size := _fit_open(ed, open, w, h, h)
	blocks.append(_at(open, MARGIN, y, w, compose(ed, open, w, size, 0.0, []), size))
	if day.has("tint"):
		day["hh"] = h
	_fit_day(ed, day, MARGIN + w + GUT, y, LIVE_W - w - GUT, h, blocks)
	return size


## The size at which the story's beginning takes no more than `liked`; its words are cut to what `h` holds.
static func _fit_open(ed: Dictionary, open: Dictionary, w: float, h: float, liked: float) -> int:
	var size := SIZE_LEAST
	for s in [56, 52, 48, 44, 40, 36, 34, 32, 30, 28, 26, 24]:
		if s > 44 and w < 500.0:
			continue
		size = s
		if compose(ed, open, w, s, 0.0, []) <= liked:
			break
	while compose(ed, open, w, size, 0.0, []) > h and int(open["to"]) > 1:
		open["to"] = int(open["to"]) - 1
	if compose(ed, open, w, size, 0.0, []) > h:
		open["most"] = maxi(1, int((h - 8.0 - pitch(_small(size), true) * (2.0 if open.has("px") else 1.0)) / pitch(size, false)))
	return size


## The day in brief in `w` by `h`, on its last line; the lines that find no room are left out, the last first.
static func _fit_day(ed: Dictionary, day: Dictionary, x: float, y: float, w: float, h: float, blocks: Array) -> void:
	var rows: Array = content(ed, String(day["ref"]))["rows"]
	var inner := w - (2.0 * TINT_PAD if day.has("tint") else 0.0)
	while rows.size() > 0:
		for s in [34, 32, 30, 28, 26, 24]:
			var wide := 0.0
			for row: Array in rows:
				wide = maxf(wide, width_of("%s: %s   %s" % [String(row[0]), String(row[1]), _day_page(row)], s, false))
			if wide > inner or compose(ed, day, w, s, 0.0, []) > h + 0.5:
				continue
			var lead := 0.0
			for step in range(1, 11):
				if compose(ed, day, w, s, step * 0.06, []) > h + 0.5:
					break
				lead = step * 0.06
			var dh := compose(ed, day, w, s, lead, [])
			var placed := _at(day, x, y + h - dh, w, dh, s)
			placed["l"] = lead
			blocks.append(placed)
			return
		rows.pop_back()


## The lead at the left with its picture, another story at the right and the day under it. Where the two end, 0 when they
## do not go together.
static func _two(ctx: Dictionary, parts: Dictionary, head: Dictionary, open: Dictionary, day: Dictionary, pic: Dictionary, y: float, blocks: Array) -> float:
	var ed: Dictionary = ctx["ed"]
	var other: Dictionary = parts["second"]
	if other.is_empty():
		return 0.0
	var row: Dictionary = other["row"]
	var p := int(other["p"])
	var most: float = BOTTOM - 90.0 - 58.0 * ceil((parts["teasers"] as Array).size() / 2.0)   # where the two must end, for the list under them
	head["hl"] = 4
	var h1 := 0.0
	for hs in [68, 62, 56, 50, 44]:
		head["hs"] = hs
		h1 = compose(ed, head, COL_W, 30, 0.0, [])
		if h1 <= 230.0:
			break
	blocks.append(_at(head, MARGIN, y, COL_W, h1, 30))
	_drawn(pic, "PHO")
	var ph := compose(ed, pic, COL_W, 26, 0.0, [])
	blocks.append(_at(pic, MARGIN, y + h1 + 14.0, COL_W, ph, 26))
	var top := y + h1 + ph + 26.0
	if most - top < 100.0:
		return 0.0
	var size := _fit_open(ed, open, COL_W, most - top, most - top)
	var oh := compose(ed, open, COL_W, size, 0.0, [])
	blocks.append(_at(open, MARGIN, top, COL_W, oh, size))
	var low := top + oh
	var x := MARGIN + COL_W + GUT
	var head_too := {"kind": "BANNER", "ref": row["ref"], "k": _kicker_of(row, ctx["pages"][p]), "hs": 58, "hl": 4}
	var h2 := compose(ed, head_too, COL_W, 28, 0.0, [])
	blocks.append(_at(head_too, x, y, COL_W, h2, 28))
	var dh := 200.0
	var room := low - y - h2 - 14.0 - dh - 24.0
	if room < 120.0:
		return 0.0
	var many := sentences((row["a"] as Dictionary).get("body", [])).size()
	var more := {"kind": "OPEN", "ref": row["ref"], "from": 0, "to": 1, "on": p + 1, "whole": false}
	var s := _fit_open(ed, more, COL_W, room, room)
	var mh := compose(ed, more, COL_W, s, 0.0, [])
	while (s >= 40 or room - mh > 60.0) and int(more["to"]) < mini(6, many):   # little to fill it with: the next sentence too
		more["to"] = int(more["to"]) + 1
		s = _fit_open(ed, more, COL_W, room, room)
		mh = compose(ed, more, COL_W, s, 0.0, [])
	if room - mh > 150.0:   # what is left goes into the day's box
		return 0.0
	blocks.append(_at(more, x, y + h2 + 14.0, COL_W, mh, s))
	day["tint"] = true
	day["hh"] = low - (y + h2 + 14.0 + mh + 20.0)
	_fit_day(ed, day, x, y + h2 + 14.0 + mh + 20.0, COL_W, float(day["hh"]), blocks)
	var then: Dictionary = (ctx["tops"][p] as Dictionary).get("then", {})   # its page is teased by what comes after it
	content(ed, String(parts["teasers"][p - 1]["ref"]))["alt"] = then
	return low


## The lead in a wide column, the teasers in a tinted one at the right from the masthead to the foot.
static func _beside_rail(ctx: Dictionary, parts: Dictionary, head: Dictionary, open: Dictionary, day: Dictionary, pic: Dictionary, last: bool) -> Dictionary:
	var ed: Dictionary = ctx["ed"]
	var blocks: Array = []
	var w := 640.0
	var y := FRONT_TOP
	_drawn(pic, "PHO-M")
	var ph := compose(ed, pic, w, 26, 0.0, [])
	head["hl"] = 4
	var tall := 0.0
	for hs in [100, 92, 84, 76, 68, 60]:
		head["hs"] = hs
		tall = compose(ed, head, w, 32, 0.0, [])
		if BOTTOM - y - tall - ph >= 350.0:
			break
	blocks.append(_at(head, MARGIN, y, w, tall, 32))
	y += tall + 16.0
	blocks.append(_at(pic, MARGIN, y, w, ph, 26))
	y += ph + 14.0
	if int(parts["said"]) > 1 and BOTTOM - y > 420.0 and int(open["to"]) < 2:
		open["to"] = 2
	var size := _beside(ed, open, day, MARGIN, y, w, BOTTOM - y, blocks)
	var x := MARGIN + w + GUT
	var side := LIVE_W - w - GUT
	blocks.append({"kind": "GROUND", "ref": "", "r": [x, FRONT_TOP, side, BOTTOM - FRONT_TOP], "s": SIZE_LEAST, "l": 0.0})
	var inner := side - 2.0 * TINT_PAD
	var bs := 30
	while bs > SMALL_MIN and width_of("INSIDE THIS PAPER", bs, true) > inner * 0.94:
		bs -= 2
	var bh := compose(ed, parts["bar"], inner, bs, 0.0, [])
	blocks.append(_at(parts["bar"], x + TINT_PAD, FRONT_TOP + TINT_PAD, inner, bh, bs))
	var top := FRONT_TOP + TINT_PAD + bh + 14.0
	var ts := _teasers(ed, parts["teasers"], x + TINT_PAD, top, inner, BOTTOM - TINT_PAD - top, 1, last, blocks)
	return {} if ts == 0 else {"blocks": blocks, "rules": [], "s": [size, ts]}


## A teaser for every page, `across` in a row: 1 down a narrow column, 2 as a list with large numbers, else cards. As
## large as they fit with all their words, else fewer lines before smaller letters; what is left goes between the rows.
## The size, 0 when they do not fit or leave a hole.
static func _teasers(ed: Dictionary, all: Array, x: float, y: float, w: float, room: float, across_in: int, last: bool, blocks: Array) -> int:
	var many := all.size()
	var across := across_in if across_in < 3 else (3 if many <= 6 else int(ceil(many / 2.0)))
	var gut := GUT if across < 4 else 24.0
	var cw := (w - (across - 1) * gut) / across
	var rows := int(ceil(many / float(across)))
	var sizes: Array = [30, 28, 28, 26, 26, 26, 24, 24, 24, 22, 22, 22, 22, 20, 20, 20]   # the size and the lines of words with it
	var mosts: Array = [6, 6, 5, 6, 5, 4, 6, 5, 4, 5, 4, 3, 2, 3, 1, 0]
	if across == 3:
		sizes = [36, 34, 32, 30, 28, 28, 28, 26, 26, 26, 26, 24, 24, 22, 22, 20]
		mosts = [4, 4, 4, 4, 4, 3, 2, 4, 3, 2, 1, 2, 1, 1, 0, 0]
	elif across == 2:
		sizes = [32, 30, 28, 32, 30, 28, 26, 24, 28, 26, 24, 22, 26, 24, 22, 24, 22, 20]
		mosts = [3, 3, 3, 2, 2, 2, 2, 2, 1, 1, 1, 1, 0, 0, 0, -1, -1, -1]
	elif across == 1:
		sizes = [32, 30, 28, 28, 26, 26, 26, 24, 24, 24, 24, 22, 22, 22, 20, 20]
		mosts = [4, 4, 4, 3, 4, 3, 2, 4, 3, 2, 1, 2, 1, 0, 1, 0]
	var teasers: Array = []
	for t: Dictionary in all:
		var own := t.duplicate()
		if across == 2:
			own["num"] = true
		if across > 3:
			own["tag"] = true
		teasers.append(own)
	var least := 26.0 if across > 2 else (18.0 if across == 1 else 12.0)
	var ts := 20
	var high: Array = []
	var sum := 0.0
	for try_no in sizes.size():
		ts = int(sizes[try_no])
		high = []
		sum = 0.0
		for r in rows:
			high.append(0.0)
		for i in many:
			teasers[i]["most"] = int(mosts[try_no])
			var r := int(i / float(across))
			var tall := compose(ed, teasers[i], cw, ts, 0.0, [])
			if tall > float(high[r]):
				sum += tall - float(high[r])
				high[r] = tall
				if sum + (rows - 1) * least > room and try_no < sizes.size() - 1:
					break   # too large already: the others need not be measured
		if sum + (rows - 1) * least <= room:
			break
	if sum + (rows - 1) * least > room and not last:
		return 0
	for i in many:   # a teaser beside a taller one uses the room under it for its own words
		while across > 1 and int(teasers[i]["most"]) < (8 if across == 3 else 12):
			teasers[i]["most"] = int(teasers[i]["most"]) + 1
			if compose(ed, teasers[i], cw, ts, 0.0, []) > float(high[int(i / float(across))]) + 1.0:
				teasers[i]["most"] = int(teasers[i]["most"]) - 1
				break
	for turn in 3:   # what is left: a line more for a row while there is room, before it goes between the rows
		for r in rows:
			var now := 0.0
			for i in range(r * across, mini(many, (r + 1) * across)):
				teasers[i]["most"] = int(teasers[i]["most"]) + 1
				now = maxf(now, compose(ed, teasers[i], cw, ts, 0.0, []))
			if sum + now - float(high[r]) + (rows - 1) * least > room:
				for i in range(r * across, mini(many, (r + 1) * across)):
					teasers[i]["most"] = int(teasers[i]["most"]) - 1
				continue
			sum += now - float(high[r])
			high[r] = now
	var gap := maxf(least, (room - sum) / maxf(1.0, rows - 1.0))
	if gap > 95.0 and not last:
		return 0
	var ty := y
	for i in many:
		if i > 0 and i % across == 0:
			ty += float(high[int(i / float(across)) - 1]) + gap
		blocks.append(_at(teasers[i], x + (i % across) * (cw + gut), ty, cw, compose(ed, teasers[i], cw, ts, 0.0, []), ts))
	return ts


static func _at(b: Dictionary, x: float, y: float, w: float, h: float, s: int) -> Dictionary:
	var row := clean(b)
	row["r"] = [snappedf(x, 0.1), snappedf(y, 0.1), snappedf(w, 0.1), snappedf(h, 0.1)]
	row["s"] = s
	row["l"] = 0.0
	return row


## The page a line of the day points to: a number, or the words of its fourth part (two pages).
static func _day_page(row: Array) -> String:
	return "p. " + (String(row[3]) if row.size() > 3 else str(int(row[2])))


## The day in brief: [what, how it stands, page, the pages in words when there are two], only what is known and only
## what is something.
static func _day_rows(ctx: Dictionary) -> Array:
	var ed: Dictionary = ctx["ed"]
	var snap: Dictionary = ctx["snap"]
	var out: Array = []
	var text := String(ed.get("weather", "")).to_lower()
	out.append(["Weather", "rain" if text.contains("rain") or text.contains("wet") else ("fog" if text.contains("fog") else "dry"), _page_no(ctx, "city")])
	var arrests := ""
	for row: Variant in ed.get("figures", []):
		if row is Array and (row as Array).size() == 2 and String(row[0]) == "Arrests" and String(row[1]) != "0":
			arrests = String(row[1])
	if arrests != "":
		out.append(["Arrests", arrests, _page_no(ctx, "crime")])
	var up := 0
	var down := 0
	for row: Variant in ed.get("market", []):
		if row is Dictionary:
			up += 1 if float((row as Dictionary).get("change", 0.0)) >= 0.05 else 0
			down += 1 if float((row as Dictionary).get("change", 0.0)) <= -0.05 else 0
	if up + down > 0:
		var on := PackedStringArray()
		for p in (ctx["pages"] as Array).size():
			if (ctx["pages"][p] as Dictionary).has("x"):
				on.append(str(p + 1))
		var row: Array = ["Shares", "%d up, %d down" % [up, down], int(on[0]) if not on.is_empty() else _page_no(ctx, "markets")]
		if on.size() > 1:
			row.append(", ".join(on))
		out.append(row)
	var free := _to_let(snap).size()
	if free > 0:
		out.append(["To let", str(free), _page_no(ctx, "property")])
	return out


# ------------------------------------------------------------------ 4. one block, measured and drawn by the same words

## What a block shows: the article of "a:<section>:<article>", the box of "fill:<id>", the exchange of "x:<exchange>" or
## the company of "x:<exchange>:<company>".
static func content(edition: Dictionary, ref: String) -> Dictionary:
	if ref.begins_with("x:"):
		var parts := ref.split(":")
		var list := exchanges_of(edition)
		var e := int(parts[1])
		if e < 0 or e >= list.size():
			return {}
		if parts.size() < 3:
			return list[e]
		var all: Array = list[e]["companies"]
		return all[int(parts[2])] if int(parts[2]) < all.size() else {}
	if ref.begins_with("a:"):
		var bits := ref.split(":")
		var sections: Array = edition.get("sections", [])
		var s := int(bits[1]) if bits.size() == 3 else -1
		if s < 0 or s >= sections.size():
			return {}
		var arts: Array = (sections[s] as Dictionary).get("articles", [])
		var i := int(bits[2])
		return arts[i] if i >= 0 and i < arts.size() and arts[i] is Dictionary else {}
	var id := ref.get_slice(":", 1)
	for list: Array in [edition.get("fillers", []) if edition.get("fillers") is Array else []]:
		for row: Variant in list:
			if row is Dictionary and String((row as Dictionary).get("id", "")) == id:
				return row
	return {}


## A block of width W at text size s, its lines `lead` higher: its height. `out` gets what is drawn, in block pixels:
## {t: text, x, y, w, s: size, b: title font, c: 0 ink, 1 soft, 2 paper, a: 0 left, 1 middle, 2 right},
## {r: Rect2, c} a rule or a filled box (c 3: the tint), {p: Rect2} the picture, {g: Rect2, i} the bars of art.bars[i],
## {l: PackedVector2Array, w, c} a drawn line of width w and {f: PackedVector2Array, c} a filled shape.
static func compose(edition: Dictionary, b: Dictionary, W: float, s: int, lead: float, out: Array) -> float:
	var kind := String(b["kind"])
	if kind in PHOTO_SHAPE:
		return _c_photo(edition, b, W, s, out)
	if kind == "GROUND":   # a column's tinted ground
		out.append({"r": Rect2(0, 0, W, float(b["r"][3])), "c": 3})
		return float(b["r"][3])
	if b.has("tint"):   # a box on a tinted ground of its own
		var inner := b.duplicate()
		inner.erase("tint")
		var marks: Array = []
		var high := compose(edition, inner, W - 2.0 * TINT_PAD, s, lead, marks) + 2.0 * TINT_PAD
		high = maxf(high, float(b.get("hh", 0.0)))
		out.append({"r": Rect2(0, 0, W, high), "c": 3})
		_shift(marks, Vector2(TINT_PAD, TINT_PAD))
		out.append_array(marks)
		return high
	var c: Dictionary = b["_c"] if b.has("_c") else content(edition, String(b.get("ref", "")))
	match kind:
		"STORY":
			return _c_story(b, c, W, s, lead, out)
		"WIDE":
			return _c_wide(b, c, W, s, lead, out)
		"XINDEX":
			return _c_index(b, c, W, s, out)
		"XCARD":
			return _c_card(b, c, W, s, out)
		"TABLE":
			return _c_split(c, W, s, lead, out) if b.has("split") else _c_table(c, W, s, lead, out)
		"LIST":
			return _c_list(b, c, W, s, lead, out)
		"CHART":
			var y := _title(out, String(c.get("title", "")), W, s, false)
			out.append({"g": Rect2(0, y, W, s * 8.0), "i": int(b.get("bars", 0)), "s": _small(s)})
			return _para(out, String(c.get("caption", "")), 0.0, y + s * 8.0 + 6.0, W, _small(s), false, 1, 0.0)
		"HUNT":
			return _c_hunt(c, W, s, lead, out)
		"READER":
			return _c_reader(b, c, W, s, lead, out)
		"CELLS":
			return _c_cells(edition, c, W, s, lead, out)
		"BANNER":
			var y := 0.0
			if String(b.get("k", "")) != "":
				y = _line(out, String(b["k"]), 0.0, 0.0, W, _small(s), false, 1, 0) + 2.0
			var fit := _banner(String(c.get("head", "")), W, int(b.get("hs", 92))) if not b.has("hl") \
				else fit_head(String(c.get("head", "")), W, _whole_words(String(c.get("head", "")), W, int(b["hs"])), int(b["hl"]))
			for line: String in fit["lines"]:
				y = _line(out, line, 0.0, y, W, int(fit["size"]), true, 0, 0)
			if String(c.get("stand", "")) != "":
				y = _para(out, String(c["stand"]), 0.0, y + 6.0, W, s, false, 1, 0.0)
			return y
		"OPEN":
			var text := " ".join(sentences(c.get("body", [])).slice(int(b.get("from", 0)), int(b.get("to", 1))))
			var y := 0.0
			if int(b.get("n", 1)) > 1:   # over more than one column
				y = _columns(out, text, int(b["n"]), 0.0, W, s, lead, 0)
				if int(b.get("on", 0)) > 0:
					y = _line(out, ("More on page %d" if bool(b.get("whole", false)) else "Full story: page %d") % int(b["on"]), 0.0, y + 8.0, W, _small(s), true, 0, 0)
				if int(b.get("px", 0)) > 0:
					_line(out, "The share: page %d" % int(b["px"]), 0.0, y - (pitch(_small(s), true) if int(b.get("on", 0)) > 0 else 0.0), W, _small(s), true, 0, 2)
				return y
			var lines := wrap_text(text, W, s, false)
			var most := int(b.get("most", lines.size()))   # a sentence too long for the room beside the picture
			for i in mini(most, lines.size()):
				y = _line(out, lines[i] if i < most - 1 or lines.size() == most else _dots(lines[i], W, s, false), 0.0, y, W, s, false, 0, 0)
			if int(b.get("on", 0)) > 0:
				y = _line(out, ("More on page %d" if bool(b.get("whole", false)) else "Full story: page %d") % int(b["on"]), 0.0, y + 8.0, W, _small(s), true, 0, 0)
			if int(b.get("px", 0)) > 0:
				y = _line(out, "The share: page %d" % int(b["px"]), 0.0, y, W, _small(s), true, 0, 0)
			return y
		"DAY":
			var y := _title(out, String(c.get("title", "")), W, s, false)
			for row: Array in c.get("rows", []):
				_line(out, "%s: %s" % [String(row[0]), String(row[1])], 0.0, y, W, s, false, 0, 0)
				_line(out, _day_page(row), 0.0, y, W, s, false, 1, 2)
				y += pitch(s, false) * (1.0 + lead)
			return y
		"BAR":
			out.append({"r": Rect2(0, 0, W, s * 1.5), "c": 0})
			_line(out, String(c.get("title", "")).to_upper(), 0.0, s * 0.2, W, s, true, 2, 1)
			return s * 1.5
		"TEASE":
			if c.get("alt") is Dictionary:   # the front tells its page's first story itself
				var said: Dictionary = c["alt"]
				c = c.duplicate()
				c["head"] = String(said.get("head", ""))
				c["line"] = String(said.get("line", ""))
			if bool(b.get("num", false)):
				return _c_number(b, c, W, s, out)
			var y := 0.0
			var page := "p. %d" % int(c.get("page", 0))
			var small := _small(s)
			_line(out, page, 0.0, 0.0, W, small, false, 0, 2)
			var title := String(c.get("tag" if bool(b.get("tag", false)) else "title", "")).to_upper()
			if c.has("tag") and width_of(title, small, false) + width_of(page, small, false) > W - 12.0:   # beside the page's number
				title = String(c["tag"]).to_upper()
			y = _line(out, title, 0.0, 0.0, W, small, false, 1, 0)
			out.append({"r": Rect2(0, y, W, 2.0), "c": 0})
			y += 8.0
			var hs := int(round(s * 1.25))
			if W < 300.0:   # a narrow one: no word of the head is broken
				hs = _whole_words(String(c.get("head", "")), W, hs)
			var fit := fit_head(String(c.get("head", "")), W, hs, 3)
			var heads: PackedStringArray = fit["lines"]
			for i in mini(3, heads.size()):
				y = _line(out, heads[i] if i < 2 or heads.size() == 3 else _dots(heads[i], W, int(fit["size"]), true), 0.0, y, W, int(fit["size"]), true, 0, 0)
			var lines := wrap_text(String(c.get("line", "")), W, s, false)
			y += 4.0
			var most := int(b.get("most", 4))
			for i in mini(most, lines.size()):
				y = _line(out, lines[i] if i < most - 1 or lines.size() == most else _dots(lines[i], W, s, false), 0.0, y, W, s, false, 0, 0)
			return y
	return 0.0


## Moves what a block drew: a box around it has made room.
static func _shift(marks: Array, by: Vector2) -> void:
	for m: Dictionary in marks:
		if m.has("t"):
			m["x"] = float(m["x"]) + by.x
			m["y"] = float(m["y"]) + by.y
		for key: String in ["r", "p", "g"]:
			if m.has(key):
				var r: Rect2 = m[key]
				m[key] = Rect2(r.position + by, r.size)
		for key: String in ["l", "f"]:
			if m.has(key):
				var moved := PackedVector2Array()
				for point: Vector2 in m[key]:
					moved.append(point + by)
				m[key] = moved


## A text over `n` columns of W, every column with as many lines as the first or one less. `more`: lines the last column
## keeps free at its end. The y under the longest.
static func _columns(out: Array, text: String, n: int, y: float, W: float, s: int, lead: float, more: int) -> float:
	var cw := (W - GUT * (n - 1)) / n
	var lines := wrap_text(text, cw, s, false)
	var per := int(ceil((lines.size() + more) / float(n)))
	var step := pitch(s, false) * (1.0 + lead)
	for i in lines.size():
		_line(out, lines[i], int(i / float(per)) * (cw + GUT), y + (i % per) * step, cw, s, false, 0, 0)
	return y + per * step


## A teaser as a line of a list: the page's number large at the left, its name and its head beside it.
static func _c_number(b: Dictionary, c: Dictionary, W: float, s: int, out: Array) -> float:
	var left := s * 2.0
	out.append({"r": Rect2(0, 0, W, 1.0), "c": 1})
	_line(out, str(int(c.get("page", 0))), 0.0, 6.0, left, int(round(s * 1.9)), true, 0, 0)
	var y := _line(out, String(c.get("title", "")).to_upper(), left, 6.0, W - left, _small(s), false, 1, 0)
	var rows := 1 if int(b.get("most", 0)) < 0 else 2   # -1: no words and the head in one line
	var fit := fit_head(String(c.get("head", "")), W - left, int(round(s * 1.15)), rows)
	var heads: PackedStringArray = fit["lines"]
	for i in mini(rows, heads.size()):
		y = _line(out, heads[i] if i < rows - 1 or heads.size() <= rows else _dots(heads[i], W - left, int(fit["size"]), true), left, y, W - left, int(fit["size"]), true, 0, 0)
	var lines := wrap_text(String(c.get("line", "")), W - left, s, false)
	var most := int(b.get("most", 0))
	for i in mini(most, lines.size()):
		y = _line(out, lines[i] if i < most - 1 or lines.size() == most else _dots(lines[i], W - left, s, false), left, y, W - left, s, false, 0, 0)
	return maxf(y, 6.0 + s * 2.1)


## The front's head: two full lines, or one across the page when the second would be a word or two.
static func _banner(head: String, W: float, most: int) -> Dictionary:
	var fit := fit_head(head, W, most, 2)
	var lines: PackedStringArray = fit["lines"]
	if lines.size() != 2 or width_of(lines[1], int(fit["size"]), true) > W * 0.5:
		return fit
	var one := fit_head(head, W, most, 1)
	if int(one["size"]) >= 60:
		return one
	var half := width_of(head, int(fit["size"]), true) * 0.62   # two lines of about the same length
	var even := wrap_text(head, half, int(fit["size"]), true)
	return {"size": fit["size"], "lines": even, "over": false} if even.size() == 2 else fit


## The biggest size up to `most` at which no word of a head is wider than its line.
static func _whole_words(head: String, W: float, most: int) -> int:
	var s := most
	for word: String in head.split(" ", false):
		while s > SMALL_MIN and word_width(word, s, true) > W * 0.98:
			s -= 2
	return s


static func _dots(text: String, W: float, s: int, title: bool) -> String:
	var t := text
	while t != "" and width_of(t + "...", s, title) > W * 0.98:
		t = t.left(t.length() - 1)
	return t.strip_edges() + "..."


## One line of text; the y under it.
static func _line(out: Array, text: String, x: float, y: float, W: float, s: int, title: bool, color: int, align: int) -> float:
	if text != "" and not _measuring:
		out.append({"t": text, "x": x, "y": y, "w": W, "s": s, "b": title, "c": color, "a": align})
	return y + pitch(s, title)


static func _para(out: Array, text: String, x: float, y: float, W: float, s: int, title: bool, color: int, lead: float) -> float:
	if text == "":
		return y
	for line: String in wrap_text(text, W, s, title):
		_line(out, line, x, y, W, s, title, color, 0)
		y += pitch(s, title) * (1.0 + lead)
	return y


## A box's title between a heavy and a thin rule.
static func _title(out: Array, text: String, W: float, s: int, big: bool) -> float:
	out.append({"r": Rect2(0, 0, W, 4.0), "c": 0})
	var fit := fit_head(text, W, _narrow(text, W, int(round(s * (1.7 if big else 1.2)))), 2)
	var y := 8.0
	for line: String in fit["lines"]:
		y = _line(out, line, 0.0, y, W, int(fit["size"]), true, 0, 0)
	out.append({"r": Rect2(0, y + 2.0, W, 1.0), "c": 0})
	return y + 10.0


## A head's size in a narrow column: no word of it is broken. In a wide one it stays as it is.
static func _narrow(head: String, W: float, s: int) -> int:
	return _whole_words(head, W, s) if W < 330.0 else s


static func _c_story(b: Dictionary, c: Dictionary, W: float, s: int, lead: float, out: Array) -> float:
	var y := _line(out, String(b.get("k", "")), 0.0, 0.0, W, _small(s), false, 1, 0)
	var fit := fit_head(String(c.get("head", "")), W, _narrow(String(c.get("head", "")), W, int(round(s * (1.9 if bool(b.get("big", false)) else 1.35)))), 4)
	for line: String in fit["lines"]:
		y = _line(out, line, 0.0, y, W, int(fit["size"]), true, 0, 0)
	if String(c.get("byline", "")) != "":
		y = _para(out, String(c["byline"]), 0.0, y + 2.0, W, _small(s), false, 1, 0.0)
	var text := " ".join(sentences(c.get("body", [])).slice(int(b.get("from", 0)), int(b.get("to", 1))))
	y = _drop(out, text, y + 6.0, W, s, lead) if bool(b.get("drop", false)) else _para(out, text, 0.0, y + 6.0, W, s, false, 0, lead)
	if int(b.get("px", 0)) > 0:
		y = _line(out, "The share: page %d" % int(b["px"]), 0.0, y + 4.0, W, _small(s), true, 0, 0)
	return y


## A text that opens with a letter two lines tall.
static func _drop(out: Array, text: String, y: float, W: float, s: int, lead: float) -> float:
	var first := text.left(1)
	if first == "" or first.to_upper() == first.to_lower() or text.length() < 120:
		return _para(out, text, 0.0, y, W, s, false, 0, lead)
	var big := int(round(s * 2.25))
	var w := width_of(first, big, true) + s * 0.3
	var beside := wrap_text(text.substr(1), W - w, s, false)
	_line(out, first, 0.0, y, w, big, true, 0, 0)
	var under := y
	for i in 2:
		_line(out, beside[i], w, under, W - w, s, false, 0, 0)
		under += pitch(s, false) * (1.0 + lead)
	return _para(out, " ".join(beside.slice(2)), 0.0, under, W, s, false, 0, lead)


## A story over the whole page: its head in one or two long lines, its words in two columns.
static func _c_wide(b: Dictionary, c: Dictionary, W: float, s: int, lead: float, out: Array) -> float:
	var y := _line(out, String(b.get("k", "")), 0.0, 0.0, W, _small(s), false, 1, 0)
	var fit := fit_head(String(c.get("head", "")), W, int(round(s * 2.3)), 2)
	for line: String in fit["lines"]:
		y = _line(out, line, 0.0, y, W, int(fit["size"]), true, 0, 0)
	if String(c.get("byline", "")) != "":
		y = _para(out, String(c["byline"]), 0.0, y + 2.0, W, _small(s), false, 1, 0.0)
	var text := " ".join(sentences(c.get("body", [])).slice(int(b.get("from", 0)), int(b.get("to", 1))))
	var px := int(b.get("px", 0))
	y = _columns(out, text, 2, y + 8.0, W, s, lead, 1 if px > 0 else 0)
	if px > 0:
		_line(out, "The share: page %d" % px, (W + GUT) / 2.0, y - pitch(s, false) * (1.0 + lead), (W - GUT) / 2.0, _small(s), true, 0, 0)
	return y


## A long table over the whole page, in two halves side by side.
static func _c_split(c: Dictionary, W: float, s: int, lead: float, out: Array) -> float:
	var y := _title(out, String(c.get("title", "")), W, s, true)
	if String(c.get("intro", "")) != "":
		y = _para(out, String(c["intro"]), 0.0, y, W, s, false, 0, lead) + 4.0
	var rows: Array = c.get("rows", [])
	var half := int(ceil(rows.size() / 2.0))
	var cw := (W - GUT) / 2.0
	var low := y
	for part in 2:
		var marks: Array = []
		var h := _rows(rows.slice(part * half, mini(rows.size(), (part + 1) * half)), cw, s, lead, marks)
		_shift(marks, Vector2(part * (cw + GUT), y))
		if not _measuring:
			out.append_array(marks)
		low = maxf(low, y + h)
	if String(c.get("caption", "")) != "":
		low = _para(out, String(c["caption"]), 0.0, low + 3.0, W, _small(s), false, 1, 0.0)
	return low


static func _c_table(c: Dictionary, W: float, s: int, lead: float, out: Array) -> float:
	var y := _title(out, String(c.get("title", "")), W, s, false)
	if String(c.get("intro", "")) != "":
		y = _para(out, String(c["intro"]), 0.0, y, W, s, false, 0, lead) + 4.0
	y = _rows(c.get("rows", []), W, s, lead, out, y)
	if String(c.get("caption", "")) != "":
		y = _para(out, String(c["caption"]), 0.0, y + 3.0, W, _small(s), false, 1, 0.0)
	return y


## Would a text lose a word's end at this width, or take more than two lines?
static func _breaks(text: String, w: float, s: int) -> bool:
	for word: String in text.split(" ", false):
		if word_width(word, s, false) > w * 0.98:
			return true
	return wrap_text(text, w, s, false).size() > 2


## A table's rows from `y` on; the y under them.
static func _rows(rows: Array, W: float, s: int, lead: float, out: Array, y := 0.0) -> float:
	var last := 0.0   # the last cells line up in a column of their own, as wide as the widest
	for row: Array in rows:
		if row.size() > 2:
			last = maxf(last, width_of(String(row[2]), s, false))
	var step := pitch(s, false) * (1.0 + lead)
	for row: Array in rows:
		var right := width_of(String(row[1]), s, false) + (last + s * 0.7 if row.size() > 2 else 0.0)
		var names := wrap_text(String(row[0]), maxf(W * 0.3, W - right - 14.0), s, false)
		if W < 330.0 and _breaks(String(row[0]), W - right - 14.0, s):   # a narrow column: the name first, its price under it
			names = wrap_text(String(row[0]), W, s, false)
			if width_of(names[names.size() - 1], s, false) > W - right - 14.0:
				names = names + PackedStringArray([""])   # a new list: the wrapped text is kept
		for i in names.size():
			_line(out, names[i], 0.0, y, W, s, false, 0, 0)
			if i == names.size() - 1:
				if row.size() > 2:
					_line(out, String(row[1]), 0.0, y, W - last - s * 0.7, s, false, 0, 2)
					_line(out, String(row[2]), 0.0, y, W, s, false, 0, 2)
				else:
					_line(out, String(row[1]), 0.0, y, W, s, false, 0, 2)
			y += step
		out.append({"r": Rect2(0, y, W, 1.0), "c": 1})
		y += 3.0
	return y


static func _c_list(b: Dictionary, c: Dictionary, W: float, s: int, lead: float, out: Array) -> float:
	var y := _title(out, String(c.get("title", "")), W, s, bool(b.get("big", false)))
	var lines: Array = c.get("lines", [])
	if bool(b.get("note", false)):
		return _para(out, " ".join(PackedStringArray(lines)), 0.0, y, W, s, false, 0, lead)
	for i in lines.size():
		y = _para(out, String(lines[i]), 0.0, y + (0.0 if i == 0 else s * 0.3), W, s, false, 0, lead)
	return y


static func _c_hunt(c: Dictionary, W: float, s: int, lead: float, out: Array) -> float:
	var y := _title(out, String(c.get("title", "")), W, s, false)
	y = _para(out, String(c.get("intro", "")), 0.0, y, W, s, false, 0, lead) + 6.0
	var grid: Array = c.get("grid", [])
	var cell := W / maxi(1, grid.size())
	var tall := minf(cell, s * 1.25)
	out.append({"r": Rect2(0, y, W, 2.0), "c": 0})
	y += 6.0
	for line: String in grid:
		for i in line.length():
			_line(out, line[i], i * cell, y, cell, mini(s, int(cell * 0.95)), true, 0, 1)
		y += tall
	y += 4.0
	out.append({"r": Rect2(0, y, W, 2.0), "c": 0})
	for text: Variant in c.get("lines", []):
		y = _para(out, String(text), 0.0, y + 6.0, W, _small(s), false, 0, 0.0)
	return y


static func _c_reader(b: Dictionary, c: Dictionary, W: float, s: int, lead: float, out: Array) -> float:
	var framed := bool(b.get("frame", false))
	var x := 16.0 if framed else 0.0
	var w := W - 2.0 * x
	var y := 12.0 if framed else 0.0
	y = _line(out, String(c.get("label", "READER'S LETTER")), x, y, w, _small(s), false, 1, 0)
	var fit := fit_head(String(c.get("head", "")), w, _narrow(String(c.get("head", "")), w, int(round(s * 1.35))), 3)
	for line: String in fit["lines"]:
		y = _line(out, line, x, y, w, int(fit["size"]), true, 0, 0)
	y = _para(out, " ".join(PackedStringArray(c.get("body", []))), x, y + 4.0, w, s, false, 0, lead)
	if String(c.get("by", "")) != "":
		y = _para(out, String(c["by"]), x, y + 4.0, w, _small(s), false, 1, 0.0)
	if framed:
		y = maxf(y + 12.0, float(b.get("hh", 0.0)))
		for r: Rect2 in [Rect2(0, 0, W, 3), Rect2(0, y - 3.0, W, 3), Rect2(0, 0, 3, y), Rect2(W - 3.0, 0, 3, y)]:
			out.append({"r": r, "c": 0})
	return y


## The small ads: the heading once, then each with its own label and a thin rule between.
static func _c_cells(edition: Dictionary, c: Dictionary, W: float, s: int, lead: float, out: Array) -> float:
	var y := _title(out, String(c.get("title", "")), W, s, true)
	var cells: Array = c.get("cells", [])
	for i in cells.size():
		var a := content(edition, String(cells[i]))
		if i > 0:
			out.append({"r": Rect2(0, y + s * 0.2, W, 1.0), "c": 1})
			y += s * 0.45
		var label := String(a.get("head", ""))
		if not label.to_lower() in [String(c.get("title", "")).to_lower(), "for sale by locals"]:   # the column says it already
			var ls := _small(s)
			while ls > SMALL_MIN and width_of(label, ls, true) > W:   # a long label in a narrow column
				ls -= 1
			y = _line(out, label if width_of(label, ls, true) <= W else _dots(label, W, ls, true), 0.0, y, W, ls, true, 0, 0)
		y = _para(out, " ".join(PackedStringArray(a.get("body", []))), 0.0, y, W, s, false, 0, lead)
	return y


static func _c_photo(edition: Dictionary, b: Dictionary, W: float, s: int, out: Array) -> float:
	var tall := W / float(PHOTO_SHAPE[String(b["kind"])])
	out.append({"p": Rect2(0, 0, W, tall)})
	var small := _small(mini(s, 28))
	if not b.has("cl"):   # a paper from before the bank of layouts
		return _para(out, caption_of(edition, b), 0.0, tall + 6.0, W, small, false, 1, 0.0)
	var lines := wrap_text(caption_of(edition, b), W, small, false)
	var most := int(b["cl"])
	for i in mini(most, lines.size()):
		_line(out, lines[i] if i < most - 1 or lines.size() == most else _dots(lines[i], W, small, false), 0.0, tall + 6.0 + i * pitch(small, false), W, small, false, 1, 0)
	return tall + 6.0 + most * pitch(small, false)


## The words under a picture: the photo's own once there is one, else those of the drawing.
static func caption_of(edition: Dictionary, b: Dictionary) -> String:
	var ids: Array = b.get("photos", [])
	var id := String(ids[0]) if not ids.is_empty() else ""
	if id != "":
		for row: Variant in edition.get("photos", []):
			if row is Dictionary and String((row as Dictionary).get("id", "")) == id:
				return String((row as Dictionary).get("caption", b.get("cap", "")))
	var art := String(b.get("art", ""))
	if art.begins_with("map:"):   # a paper from before the true map, or a world without borders: the sheet draws the skyline
		var w := float(PIC_W.get(String(b["kind"]), 472.0))
		if map_plan(art.substr(4), w, w / float(PHOTO_SHAPE.get(String(b["kind"]), 1.578))).is_empty():
			return "The city, by the Herald's own artist."
	return String(b.get("cap", ""))


# ------------------------------------------------------------------ how full a page is

## What stays empty on a page: [the biggest empty rectangle, all that is empty], shares of the live area. `boxes`: the
## Rect2 of everything printed. Counted on a grid of 24 by 24 pixels.
static func empty_of(boxes: Array) -> Array:
	var cols := int(LIVE_W / 24.0)
	var rows := int((BOTTOM - MARGIN) / 24.0)
	var full := PackedByteArray()
	full.resize(cols * rows)
	for box: Rect2 in boxes:
		var x0 := clampi(int((box.position.x - MARGIN) / 24.0), 0, cols - 1)
		var x1 := clampi(int((box.end.x - MARGIN - 1.0) / 24.0), 0, cols - 1)
		var y0 := clampi(int((box.position.y - MARGIN) / 24.0), 0, rows - 1)
		var y1 := clampi(int((box.end.y - MARGIN - 1.0) / 24.0), 0, rows - 1)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				full[y * cols + x] = 1
	var free := 0
	var best := 0
	var high := PackedInt32Array()
	high.resize(cols)
	for y in rows:
		for x in cols:
			if full[y * cols + x] == 0:
				free += 1
				high[x] += 1
			else:
				high[x] = 0
		for x in cols:
			var low := high[x]
			if low * (cols - x) <= best:
				continue   # not even as wide as the page would it be bigger
			for to in range(x, cols):
				if high[to] < low:
					low = high[to]
					if low < 2 or low * (cols - x) <= best:
						break
				if low > 1 and to > x and low * (to - x + 1) > best:   # a strip one cell wide is a gutter or a gap between lines
					best = low * (to - x + 1)
	return [best / float(cols * rows), free / float(cols * rows)]


## Everything a page's blocks print, as [[Rect2, text or ""]] in page pixels (the heading and the foot are not in it).
static func marks_of(edition: Dictionary, page: Dictionary) -> Array:
	var out: Array = []
	for b: Dictionary in page["blocks"]:
		var at := Vector2(float(b["r"][0]), float(b["r"][1]))
		var marks: Array = []
		compose(edition, b, float(b["r"][2]), int(b["s"]), float(b.get("l", 0.0)), marks)
		for m: Dictionary in marks:
			if m.has("t"):
				var w := word_width(String(m["t"]), int(m["s"]), bool(m["b"]))   # kept: the same lines are measured for every layout tried
				var x := float(m["x"]) + maxf(0.0, float(m["w"]) - w) * int(m["a"]) / 2.0
				out.append([Rect2(at + Vector2(x, float(m["y"])), Vector2(w, pitch(int(m["s"]), bool(m["b"])))), String(m["t"])])
			elif m.has("l") or m.has("f"):
				var r := box_of(m["l"] if m.has("l") else m["f"])
				out.append([Rect2(at + r.position, r.size), ""])
			else:
				var r: Rect2 = m.get("r", m.get("p", m.get("g", Rect2())))
				out.append([Rect2(at + r.position, r.size), ""])
	return out


## The box around a line's or a shape's points.
static func box_of(points: PackedVector2Array) -> Rect2:
	if points.is_empty():
		return Rect2()
	var x0 := points[0].x
	var y0 := points[0].y
	var x1 := x0
	var y1 := y0
	for p: Vector2 in points:
		x0 = minf(x0, p.x)
		y0 = minf(y0, p.y)
		x1 = maxf(x1, p.x)
		y1 = maxf(y1, p.y)
	return Rect2(x0, y0, x1 - x0, y1 - y0)


## What is wrong with an edition's pages, "" when nothing is: the pages of pages_of in their order, every block inside its
## page and on none other, no text over other text, every company of an exchange on its page, and no page emptier than
## EMPTY_MOST. Used by the server's and the sheet's checks.
static func problem_of(edition: Dictionary) -> String:
	var list: Array = (edition.get("layout", {}) as Dictionary).get("pages", [])
	var pages := pages_of(edition)
	if list.size() != pages.size():
		return "%d pages" % list.size()
	var said := {}
	for p in list.size():
		var page: Dictionary = list[p]
		if String(page.get("id", "")) != String(pages[p]["id"]):
			return "page %d is %s" % [p + 1, page.get("id", "")]
		if (pages[p] as Dictionary).has("x"):
			var have := {}
			for b: Dictionary in page["blocks"]:
				have[String(b.get("ref", ""))] = true
			for i in (exchanges_of(edition)[int(pages[p]["x"])]["companies"] as Array).size():
				if not have.has("x:%d:%d" % [int(pages[p]["x"]), i]):
					return "page %d leaves out company %d of its exchange" % [p + 1, i + 1]
		var live := Rect2(MARGIN - 1.0, (FRONT_TOP if p == 0 else TOP) - 1.0, LIVE_W + 2.0, 0.0)
		live.size.y = BOTTOM + 2.0 - live.position.y
		var boxes: Array = [Rect2(MARGIN, MARGIN, LIVE_W, live.position.y - MARGIN)]
		var texts: Array = []
		for row: Array in marks_of(edition, page):
			var box: Rect2 = row[0]
			if not live.encloses(box):
				return "page %d: '%s' is off the page's own area" % [p + 1, row[1]]
			boxes.append(box)
			if String(row[1]) == "":
				continue
			for other: Rect2 in texts:
				if other.grow(-2.0).intersects(box.grow(-2.0)):
					return "page %d: '%s' is printed over something" % [p + 1, row[1]]
			texts.append(box)
		for b: Dictionary in page["blocks"]:
			var ref := String(b.get("ref", ""))
			if p > 0 and not b.has("photos") and ref != "":
				if said.has(ref):
					return "page %d prints again what page %d has" % [p + 1, said[ref]]
				said[ref] = p + 1
		var free: Array = empty_of(boxes)
		if float(free[0]) > EMPTY_MOST:
			return "page %d has an empty hole of %.1f%% of the page" % [p + 1, float(free[0]) * 100.0]
	return ""


# ------------------------------------------------------------------ the memory the pages keep

## The memory after an edition: the look, the day's wet share, the closes. `day`: herald_stories day record of the
## edition's own day, `prices`: {company name: price}.
static func remember(mem: Dictionary, look: Dictionary, day: Dictionary, prices: Dictionary) -> Dictionary:
	var out := mem.duplicate(true)
	var looks: Array = out.get("looks", []) if out.get("looks") is Array else []
	looks.append(look)
	out["looks"] = looks.slice(maxi(0, looks.size() - LOOKS_KEPT))
	out.erase("inside")   # version 1 kept which grid each section had
	if not day.is_empty():
		var wet: int = 100 if bool(day.get("rain", false)) else (50 if bool(day.get("fog", false)) else 0)
		var days: Array = out.get("days", []) if out.get("days") is Array else []
		days.append({"n": int(look.get("n", 0)), "wet": wet})
		out["days"] = days.slice(maxi(0, days.size() - DAYS_KEPT))
	var closes: Dictionary = out.get("closes", {}) if out.get("closes") is Dictionary else {}
	for company: String in prices:
		var list: Array = closes.get(company, [])
		list.append(snappedf(float(prices[company]), 0.01))
		closes[company] = list.slice(maxi(0, list.size() - DAYS_KEPT))
	out["closes"] = closes
	return out


# ------------------------------------------------------------------ for herald_photos (row 6)

## Every photo slot of an edition's pages: [{key: "<page>.<block>.<i>", page, block, i, kind, size: [w, h] pixels, ref
## (the story or ""), filler}]. herald_photos picks a spot for each and calls set_photo. None, one or two on a page, of the
## kinds of PHOTO_SHAPE, wherever the page's layout has them; none on the exchanges' pages and the Classifieds.
static func photo_slots(edition: Dictionary) -> Array:
	var out: Array = []
	var layout: Dictionary = edition.get("layout", {})
	var pages: Array = layout.get("pages", [])
	for p in pages.size():
		var blocks: Array = (pages[p] as Dictionary).get("blocks", [])
		for bi in blocks.size():
			var b: Dictionary = blocks[bi]
			if not b.get("photos") is Array or not PHOTO_SHAPE.has(String(b["kind"])) or not b.get("r") is Array:
				continue
			var w := float(b["r"][2])
			var ref := String(b.get("ref", ""))
			out.append({"key": "%d.%d.0" % [p, bi], "page": p, "block": bi, "i": 0, "kind": b["kind"],
				"size": [snappedf(w, 0.1), snappedf(w / float(PHOTO_SHAPE[String(b["kind"])]), 0.1)],
				"ref": ref if ref.begins_with("a:") else "", "filler": not ref.begins_with("a:")})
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
