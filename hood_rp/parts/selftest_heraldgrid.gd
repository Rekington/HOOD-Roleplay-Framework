extends Node
## Tester check for the Herald's classifieds grid (switch herald_classifieds, row 14): the sheet side of
## views/herald_classifieds.gd and views/newspaper_flow.gd, with the grid page of views/newspaper_templates.gd (the same
## catalogue as the server's data/herald_layout.gd). MIT License, Copyright (c) 2026 Rekington. Docs:
## docs/herald_classifieds.md. Run by parts/selftest_newspaper.gd (GRID_CHECKS), which parts/selftest.gd forwards every
## herald_ check to.
##
## Inert for players: it acts only when the game was started with --hood-rp-selftest. No server needed: it lays out
## made up editions here with the catalogue, then draws them with the sheet.
##
## Check:
##   herald_grid   an edition with legal classifieds, Small Ads and two paid adverts: the Classifieds page is I6, drawn
##                 without falling back, nothing printed over anything; the column heads and every cell's label are on
##                 that page inside the grid block; legal and coded cells never in one column; the adverts above the grid.
##                 With many Small Ads the legal cells share one "Classifieds" column. The plain layout prints the
##                 Classifieds too. Without the flag the paper has no grid (as before).

const CHECKS := ["herald_grid"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WINDOW := &"hood_rp_newspaper"
const BOUGHT := "2026-12-16 18:05"
const SENTENCE := "The Herald counts what the city can see and prints it the next morning in plain words."
## Cells as the server's data/herald_desk_classifieds.gd writes them (story "cls-N", cell, col).
const LEGAL := [
	["help", "HELP WANTED", "Four courier runs open. See the jobs board on your phone."],
	["help", "HELP WANTED", "One trash shift open. See the jobs board on your phone."],
	["help", "LICENCES", "Five job licences bought since the last paper, most for the taxi trade."],
	["sale", "FOR SALE BY LOCALS", "Whisky, two of them, $640 the lot. On the Market."],
	["sale", "TO LET", "Plaza Walk-up, a flat, $800 a day, Plaza. See the Leases app."],
	["sale", "ON THE BLOCK", "Sedan, bidding at several thousand, ends within the hour."],
]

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
	if check == "herald_grid":
		return _check_grid(view)
	return _fail("no check named %s" % check)


## A made up edition: a few stories, two paid adverts, the legal cells and `ads` Small Ads; `flag` as the server sets it.
static func made_up(n: int, ads: int, flag: bool) -> Dictionary:
	var sections: Array = []
	var front: Array = [{"story": "s0", "stage": "new", "head": "A shop on the square was robbed", "body": [SENTENCE + " " + SENTENCE]}]
	sections.append({"id": "front", "title": "Front", "articles": front})
	var police: Array = []
	for i in 3:
		police.append({"story": "s%d" % (i + 1), "stage": "new", "head": "A headline for story number %d" % (i + 1), "body": [SENTENCE]})
	sections.append({"id": "police", "title": "Police", "articles": police})
	var adverts: Array = []
	for i in 2:
		adverts.append({"story": "advert-%d" % (i + 1), "stage": "", "head": "Fresh paint", "body": ["Two rooms painted in a day."],
			"label": "PAID ADVERT", "by": "A reader"})
	sections.append({"id": "adverts", "title": "Paid adverts", "articles": adverts})
	var legal: Array = []
	for i in LEGAL.size():
		var row: Array = LEGAL[i]
		legal.append({"story": "cls-%d" % (i + 1), "stage": "", "head": row[1], "body": [row[2]], "cell": true, "col": row[0]})
	sections.append({"id": "classifieds", "title": "Classifieds", "articles": legal})
	var coded: Array = []
	for i in ads:
		coded.append({"story": "smallads-%d" % (i + 1), "stage": "", "head": "FOR SALE", "body": ["Upright piano, walnut, $40. Box %d." % (400 + i)],
			"cell": true})
	if ads > 0:
		sections.append({"id": "smallads", "title": "Small Ads", "articles": coded})
	var out := {"n": n, "date": "2026-12-16", "from": "2026-12-15", "quiet": false, "sections": sections,
		"market": [{"name": "Quayside Couriers", "price": 31.5, "change": -0.4}],
		"figures": [["Arrests", "3"], ["Tickets", "7"]], "weather": "Rain fell on the city."}
	if flag:
		out["classifieds"] = 1
	return out


static func info_for(ed: Dictionary) -> Dictionary:
	var ranks := {}
	var stories := {}
	for section: Dictionary in ed["sections"]:
		for a: Dictionary in section["articles"]:
			var id := String(a["story"])
			ranks[id] = {"score": 72 if id == "s0" else 40, "home": "police"}
			if id.begins_with("s") and not id.begins_with("smallads"):
				stories[id] = {"family": "robbery", "district": "Eastgate", "times": 2, "arrests": 0}
	return {"ranks": ranks, "stories": stories, "price": 2, "photos_free": 0, "budget_ms": 5000}   # waits for a slow PC


## The page with the grid, its ADS block and the box behind it: {p, block, box} or {}.
static func grid_of(ed: Dictionary) -> Dictionary:
	var pages: Array = (ed.get("layout", {}) as Dictionary).get("pages", [])
	for p in pages.size():
		if not ((pages[p] as Dictionary).get("secs", []) as Array).has("classifieds"):
			continue
		for b: Dictionary in pages[p]["blocks"]:
			if String(b["kind"]) != "ADS" or not String(b.get("ref", "")).begins_with("box:"):
				continue
			for row: Variant in ed.get("boxes", []):
				if row is Dictionary and "box:" + String((row as Dictionary).get("id", "")) == String(b["ref"]):
					return {"p": p, "block": b, "box": row, "grid": String(pages[p]["grid"])}
	return {}


func _check_grid(view: Variant) -> Dictionary:
	var bad := PackedStringArray()
	var data := {}
	for ads: int in [5, 14]:
		var ed := made_up(700 + ads, ads, true)
		T.build(ed, {}, info_for(ed))
		var made: Variant = view.block_pages(ed, BOUGHT)
		if not made is Dictionary or String((made as Dictionary).get("problem", "?")) != "":
			bad.append("%d ads: %s" % [ads, (made as Dictionary).get("problem", "no pages") if made is Dictionary else "no pages"])
			continue
		var g := grid_of(ed)
		if g.is_empty() or String(g["grid"]) != "I6":
			bad.append("%d ads: no grid on an I6 Classifieds page" % ads)
			continue
		var p := int(g["p"])
		var items: Array = (made as Dictionary)["pages"][p]
		var texts := {}
		var boxes: Array = []
		var rect: Rect2 = T.rect_of("inside", int(g["block"]["col"]), int(g["block"]["row"]), int(g["block"]["w"]), int(g["block"]["h"]))
		for item: Dictionary in items:
			if not item.has("text"):
				continue
			var box: Rect2 = item["box"]
			for other: Rect2 in boxes:
				if other.grow(-1.0).intersects(box.grow(-1.0)):
					bad.append("%d ads: '%s' is printed over something" % [ads, String(item["text"]).left(30)])
					break
			boxes.append(box)
			if rect.grow(3.0).encloses(box):
				texts[String(item["text"])] = true
		var heads: Array = ["HELP WANTED", "FOR SALE", "SMALL ADS"] if ads == 5 else ["CLASSIFIEDS", "SMALL ADS"]
		var want: Array = heads.duplicate()
		for row: Array in LEGAL:   # six legal cells: all of them fit, in two columns or in the shared one
			want.append(String(row[1]))
		for word: String in want:
			if not texts.has(word):
				bad.append("%d ads: '%s' is not in the grid" % [ads, word])
		var tall := int(g["block"]["h"])
		var cells: Array = (g["box"] as Dictionary).get("cells", [])
		for k in int(int(g["block"]["w"]) / 2.0):
			var kinds := {}
			for r in range(1, tall):
				var cell: Dictionary = cells[k * tall + r]
				if String(cell.get("label", "")) != "":
					kinds["coded" if String(cell.get("of", "")) == "ads" else "legal"] = true
			if kinds.size() > 1:
				bad.append("%d ads: legal and coded cells share a column" % ads)
		var adverts := 0
		for b: Dictionary in ed["layout"]["pages"][p]["blocks"]:
			if String(b["kind"]) == "ADV" and String(b.get("ref", "")).begins_with("a:"):
				adverts += 1
		if adverts != 2:
			bad.append("%d ads: %d paid adverts above the grid, not 2" % [ads, adverts])
		data[str(ads)] = {"page": p + 1, "w": g["block"]["w"], "h": g["block"]["h"]}
	var plain: Array = view.layout(made_up(720, 3, true), BOUGHT)
	var seen_plain := false
	for page: Variant in plain:
		for item: Variant in page:
			if item is Dictionary and String((item as Dictionary).get("text", "")).begins_with("HELP WANTED. Four courier runs"):
				seen_plain = true
	if not seen_plain:
		bad.append("the plain layout does not print the classifieds")
	var before := made_up(730, 3, false)
	T.build(before, {}, info_for(before))
	if not grid_of(before).is_empty():
		bad.append("an edition without the flag has the grid")
	if not bad.is_empty():
		return _fail("; ".join(bad.slice(0, 4)), data)
	return _pass("the grid on I6 with its heads, every cell drawn, legal and coded apart, adverts above; plain prints it; none without the flag", data)


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
