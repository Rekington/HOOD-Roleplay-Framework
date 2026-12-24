extends Node
## Tester checks for the Herald's set pages (switch herald_blocks): the sheet side of views/newspaper_flow.gd and
## views/newspaper_templates.gd (the same pages as the server's data/herald_layout.gd). MIT License, Copyright (c)
## 2026 Rekington. Docs: docs/herald_blocks.md. Run by parts/selftest_newspaper.gd (BLOCK_CHECKS), which parts/selftest.gd
## forwards every herald_ check to.
##
## Inert for players: it acts only when the game was started with --hood-rp-selftest. The checks need no server: they
## lay out made up editions here with the catalogue, then draw them with the sheet.
##
## Checks:
##   herald_pages_drawn   a full, a thin and an empty edition, drawn as a player sees them: nine pages, nothing off the
##                        page, no text over other text, every page's name large at the top with the paper's name, its
##                        number and the in game date; the lead's head above the fold; no real world date anywhere.
##   herald_pages_filled  12 seeded editions, from none to 11 stories: the biggest empty rectangle of every drawn page
##                        stays under EMPTY_MOST of it (the worst is in the detail).
##   herald_pages_bought  a copy of the old layout and one without a layout, through pages_for as a player opens them:
##                        seven pages, for they know no exchange; one printed with seven pages is drawn as it was
##                        printed; and the copy in the pocket is not changed.

const CHECKS := ["herald_pages_drawn", "herald_pages_filled", "herald_pages_bought"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WINDOW := &"hood_rp_newspaper"
const BOUGHT := "2026-12-16 18:05"
const SENTENCE := "On count %d of story %d the Herald saw what the city can see, and prints it in plain words."
const FAMILIES := ["robbery", "heist", "wave", "lamps", "bankrupt"]

var hood
var net: Node
var _on := false
var T: GDScript


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	var view: Variant = Engine.get_meta(WINDOW) if Engine.has_meta(WINDOW) else null
	if view == null or not (view as Object).has_method(&"block_pages"):
		return _fail("views/newspaper.gd is not loaded or has no block_pages")
	if T == null:
		var dir := (view.get_script() as Script).resource_path.get_base_dir()
		var loaded: Variant = load(dir.path_join("newspaper_templates.gd"))
		if not loaded is GDScript:
			return _fail("views/newspaper_templates.gd is missing")
		T = loaded
	if T.font_of(true) == null:
		return _fail("the game's fonts did not load")
	match check:
		"herald_pages_drawn":
			return _check_drawn(view)
		"herald_pages_filled":
			return _check_filled(view)
		"herald_pages_bought":
			return _check_bought(view)
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ made up editions

## Two exchanges of made up companies as the server's data/herald_exchanges.gd keeps them in an edition: `each` companies
## each, one that never moves, one just bailed out, one close to its floor, one with only two days behind it.
static func exchanges(each: int, seed_text: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("exchanges " + seed_text).hash()
	var out: Array = []
	for e in 2:
		var companies: Array = []
		var index: Array = []
		for i in each:
			var price := 12.0 + 9.0 * i + 4.0 * e
			var line: Array = []
			for d in (2 if i == 4 else 30):
				if i != 1:
					price = maxf(6.0, price * (1.0 + rng.randf_range(-0.06, 0.06)))
				line.append(snappedf(price, 0.01))
			companies.append({"name": "%s %s Company" % [["Harbour", "Hillside"][e], ["Bread", "Lamp", "Glass", "Rope", "Paint", "Tile", "Clock", "Boot"][i % 8]],
				"tag": "%s%d" % [["HB", "HS"][e], i], "about": "Makes one thing and makes it well.", "price": line.back(), "was": line[line.size() - 2],
				"line": line, "days": line.size() - 1, "near": 9.0 if i == 2 else 0.0, "bail": 3 if i == 3 else -1, "bi": 24 if i == 3 else -1})
		for d in 30:
			index.append(snappedf(100.0 + rng.randf_range(-4.0, 4.0), 0.01))
		out.append({"id": ["inner", "outer"][e], "name": ["Inner City", "Outer City"][e], "tag": ["ICX", "OCX"][e], "about": "The firms of one side of the city.",
			"ix": index[29], "was": index[27], "line": index, "days": 29, "news": ["The %s district opens a new market hall." % ["harbour", "hill"][e]],
			"companies": companies})
	return out


## `stories` news articles of seeded lengths (1 to `most` sentences) over the four sections, a letter and a market.
static func made_up(n: int, stories: int, seed_text: String, most := 12) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_text.hash()
	var sections := {"front": [], "police": [], "city": [], "markets": []}
	var homes := ["police", "city", "markets"]
	for i in stories:
		var body := PackedStringArray()
		for k in rng.randi_range(1, most):
			body.append(SENTENCE % [k + 1, i])
		var home: String = "front" if i < 2 else homes[i % 3]
		(sections[home] as Array).append({"story": "s%d" % i, "stage": "new", "head": "A headline for story number %d" % i,
			"body": [" ".join(body)]})
	var out := {"n": n, "date": "2026-12-16", "from": "2026-12-15", "quiet": stories == 0, "sections": [],
		"market": [{"name": "Quayside Couriers", "price": 31.5, "change": -0.4}, {"name": "Spitson Printing Co", "price": 45.0, "change": 1.2}],
		"figures": [["Arrests", "3"], ["Tickets", "7"], ["Fines", "$1,250"]], "weather": "Rain fell on the city.",
		"exchanges": exchanges(1 + n % 8, seed_text)}
	if stories == 0:
		(sections["front"] as Array).append({"story": "quiet:%d" % n, "stage": "", "head": "A quiet day in Brookhatten",
			"body": ["Nothing the Herald could print happened since the last paper."]})
	for id: String in ["front", "police", "city", "markets"]:
		if not (sections[id] as Array).is_empty():
			(out["sections"] as Array).append({"id": id, "title": id.capitalize(), "articles": sections[id]})
	(out["sections"] as Array).append({"id": "letters", "title": "Letters to the editor", "articles": [{"story": "letter-1",
		"stage": "", "head": "A letter", "body": ["word ".repeat(50).strip_edges()], "label": "READER'S LETTER",
		"by": "A reader, name withheld"}]})
	return out


static func info_for(ed: Dictionary, family: String, score: int) -> Dictionary:
	var ranks := {}
	var stories := {}
	for section: Dictionary in ed["sections"]:
		for a: Dictionary in section["articles"]:
			var id := String(a["story"])
			ranks[id] = {"score": score if id == "s0" else 40, "home": "police"}
			if id.begins_with("s"):
				stories[id] = {"family": family, "district": "Eastgate", "times": 4, "arrests": 0}
	return {"ranks": ranks, "stories": stories, "budget_ms": 5000, "slots": {"wide": 9, "tall": 9, "small": 9}}   # the sheet checks wait for a slow PC


# ------------------------------------------------------------------ checks

## Draws an edition and checks every page: no fallback, no text over other text. "" or what went wrong.
func _drawn(view: Variant, ed: Dictionary) -> Dictionary:
	var made: Variant = view.block_pages(ed, BOUGHT)
	if not made is Dictionary:
		return {"problem": "block_pages gave nothing"}
	var out: Dictionary = made
	if String(out.get("problem", "")) != "":
		return out
	for p in (out["pages"] as Array).size():
		var boxes: Array = []
		for item: Dictionary in out["pages"][p]:
			if not item.has("text"):
				continue
			var box: Rect2 = (item["box"] as Rect2).grow(-maxf(2.0, int(item["size"]) * 0.08))   # a line's box is taller than its letters
			for other: Rect2 in boxes:
				if other.intersects(box):
					out["problem"] = "page %d: '%s' is printed over something" % [p + 1, String(item["text"]).left(30)]
					return out
			boxes.append(box)
	return out


func _check_drawn(view: Variant) -> Dictionary:
	var bad := PackedStringArray()
	for i in 3:
		var ed := made_up(400 + i, [11, 2, 0][i], "drawn %d" % i, 14)
		if i == 2:
			ed = {"n": 1, "date": "2026-12-16", "sections": [], "exchanges": exchanges(5, "empty")}
		var shown: String = view.long_date(String(ed["date"]))
		T.build(ed, {}, info_for(ed, "robbery", 90))
		var out := _drawn(view, ed)
		if String(out.get("problem", "")) != "":
			bad.append("edition %d: %s" % [i, out["problem"]])
			continue
		var pages: Array = out["pages"]
		if pages.size() != 9:
			bad.append("edition %d has %d pages" % [i, pages.size()])
			continue
		var names: Array = T.pages_of(ed)
		for p in 9:
			var texts := PackedStringArray()
			var name_size := 0
			var top := ""
			for item: Dictionary in pages[p]:
				if not item.has("text"):
					continue
				texts.append(String(item["text"]))
				if (item["box"] as Rect2).position.y < T.FRONT_TOP:
					top += String(item["text"]) + "|"
				if String(item["text"]) == String(names[p]["name"]):
					name_size = maxi(name_size, int(item["size"]))
			if name_size < 64:
				bad.append("edition %d page %d: its name is %d high at the top" % [i, p + 1, name_size])
			if not top.contains(shown) or (p > 0 and (not top.contains("The Brookhatten Herald") or not top.contains("Page %d" % (p + 1)))):
				bad.append("edition %d page %d: the heading says %s" % [i, p + 1, top])
			if "|".join(texts).contains("2026"):
				bad.append("edition %d page %d prints the real date" % [i, p + 1])
		for b: Dictionary in out["blocks"]:
			if String(b["kind"]) == "BANNER" and (b["rect"] as Rect2).position.y > T.FOLD:
				bad.append("edition %d: the lead's head is under the fold" % i)
	if not bad.is_empty():
		return _fail("; ".join(bad.slice(0, 4)))
	return _pass("three editions, nine pages each, every heading large with name, number and in game date")


func _check_filled(view: Variant) -> Dictionary:
	var bad := PackedStringArray()
	var worst := 0.0
	for i in 12:
		var ed := made_up(500 + i, i, "filled %d" % i, 3 + i % 10)
		T.build(ed, {}, info_for(ed, FAMILIES[i % FAMILIES.size()], 40 + (i * 7) % 60))
		var out := _drawn(view, ed)
		if String(out.get("problem", "")) != "":
			bad.append("edition %d: %s" % [i, out["problem"]])
			continue
		for p in (out["empty"] as Array).size():
			var hole := float(out["empty"][p][0])
			worst = maxf(worst, hole)
			if hole > T.EMPTY_MOST:
				bad.append("edition %d page %d: %.1f%% of it is one empty hole" % [i, p + 1, hole * 100.0])
	if not bad.is_empty():
		return _fail("; ".join(bad.slice(0, 4)))
	return _pass("12 editions, the biggest hole is %.1f%% of a page, at most %.0f%%" % [worst * 100.0, T.EMPTY_MOST * 100.0])


func _check_bought(view: Variant) -> Dictionary:
	var bad := PackedStringArray()
	for i in 3:
		var ed := made_up(401 + i, 6, "bought %d" % i)
		ed.erase("exchanges")
		if i == 0:
			ed["layout"] = {"blocks": "1", "front": "F3", "pages": [{"grid": "F3", "kind": "front", "blocks": []}]}
			ed["fillers"] = [{"id": "f1", "kind": "alm", "title": "Almanac", "lines": ["Printed on 2026-12-16."]}]
		elif i == 2:   # printed with seven pages: its own blocks are drawn
			T.build(ed, {}, info_for(ed, "robbery", 60))
			ed["layout"]["blocks"] = "2"
		var before := JSON.stringify(ed)
		var out := _drawn(view, ed)
		if String(out.get("problem", "")) != "" or (out.get("pages", []) as Array).size() != 7:
			bad.append("copy %d: %s" % [i, out.get("problem", "not seven pages")])
		if net != null and net.feature_on("herald_blocks") and (view.pages_for(ed, BOUGHT) as Array).size() != 7:
			bad.append("copy %d opens without the seven pages" % i)
		if JSON.stringify(ed) != before:
			bad.append("copy %d was changed" % i)
	if not bad.is_empty():
		return _fail("; ".join(bad.slice(0, 4)))
	return _pass("an old copy, one without a layout and one of seven pages open with seven pages, the copies unchanged")


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
