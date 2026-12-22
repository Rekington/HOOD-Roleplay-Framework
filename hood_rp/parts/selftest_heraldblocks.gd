extends Node
## Tester checks for the Herald's reserved blocks (switch herald_blocks): the sheet side of views/newspaper_flow.gd and
## views/newspaper_templates.gd (the same catalogue as the server's data/herald_layout.gd). MIT License, Copyright (c)
## 2026 Rekington. Docs: docs/herald_blocks.md. Run by parts/selftest_newspaper.gd (BLOCK_CHECKS), which parts/selftest.gd
## forwards every herald_ check to.
##
## Inert for players: it acts only when the game was started with --hood-rp-selftest. The checks need no server: they
## lay out made up editions here with the catalogue, then draw them with the sheet.
##
## Checks:
##   herald_templates_front   each of the eleven fronts, forced, on a full made up edition: drawn without falling back,
##                            nothing off the page or off its block, no text over other text, the lead's head above the
##                            fold; an edition of another catalogue version falls back to the plain layout.
##   herald_templates_inside  each of the nine inside grids, forced, the same way.
##   herald_jump              a long lead of class A: the front ends in "Continued on page N", page N has its jump block
##                            "from page 1" that starts with the next sentence, the paper is the same the second time.
##   herald_no_holes          12 seeded editions: every page an exact cover, every block drawn with something, no story
##                            block with more than two empty lines unless it holds its whole story.

const CHECKS := ["herald_templates_front", "herald_templates_inside", "herald_jump", "herald_no_holes"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WINDOW := &"hood_rp_newspaper"
const BOUGHT := "2026-12-16 18:05"
const SENTENCE := "The Herald counts what the city can see and prints it the next morning in plain words."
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
		"herald_templates_front":
			return _check_fronts(view)
		"herald_templates_inside":
			return _check_insides(view)
		"herald_jump":
			return _check_jump(view)
		"herald_no_holes":
			return _check_holes(view)
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ made up editions

## `stories` news articles of seeded lengths (1 to `most` sentences) over the four sections, a letter and a market.
static func made_up(n: int, stories: int, seed_text: String, most := 12) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_text.hash()
	var sections := {"front": [], "police": [], "city": [], "markets": []}
	var homes := ["police", "city", "markets"]
	for i in stories:
		var body := PackedStringArray()
		for k in rng.randi_range(1, most):
			body.append(SENTENCE)
		var home: String = "front" if i < 2 else homes[i % 3]
		(sections[home] as Array).append({"story": "s%d" % i, "stage": "new", "head": "A headline for story number %d" % i,
			"body": [" ".join(body)]})
	var out := {"n": n, "date": "2026-12-16", "from": "2026-12-15", "quiet": stories == 0, "sections": [],
		"market": [{"name": "Quayside Couriers", "price": 31.5, "change": -0.4}, {"name": "Spitson Printing Co", "price": 45.0, "change": 1.2}],
		"figures": [["Arrests", "3"], ["Tickets", "7"], ["Fines", "$1,250"]], "weather": "Rain fell on the city."}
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
	return {"ranks": ranks, "stories": stories, "price": 2, "photos_free": 0, "budget_ms": 5000}   # the sheet checks wait for a slow PC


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
			var box: Rect2 = item["box"]
			for other: Rect2 in boxes:
				if other.grow(-1.0).intersects(box.grow(-1.0)):
					out["problem"] = "page %d: '%s' is printed over something" % [p + 1, String(item["text"]).left(30)]
					return out
			boxes.append(box)
	return out


func _check_fronts(view: Variant) -> Dictionary:
	var bad := PackedStringArray()
	var data := {}
	for key: String in T.FRONTS:
		var ed := made_up(400, 11, "front " + key, 14)
		var info := info_for(ed, "robbery", 90 if key in ["F1", "F2", "F6", "F8"] else 72)
		info["front"] = key
		info["photos_free"] = 8
		T.build(ed, {}, info)
		var out := _drawn(view, ed)
		data[key] = out.get("problem", "")
		if String(out.get("problem", "")) != "":
			bad.append("%s: %s" % [key, out["problem"]])
			continue
		var head_top := 2000.0
		for b: Dictionary in out["blocks"]:
			if int(b["page"]) == 1 and String(b["ref"]).begins_with("a:") \
					and String(T.KINDS.get(b["kind"], {}).get("group", "")) in ["head", "lead"]:
				head_top = minf(head_top, (b["rect"] as Rect2).position.y)
		if head_top >= T.FOLD:
			bad.append("%s: the lead's head is under the fold" % key)
	var old := made_up(401, 6, "old")
	T.build(old, {}, info_for(old, "robbery", 72))
	(old["layout"] as Dictionary)["blocks"] = "0"
	var fallback: Variant = view.block_pages(old, BOUGHT)
	if not fallback is Dictionary or String((fallback as Dictionary).get("problem", "")) == "":
		bad.append("an edition of another catalogue version was drawn instead of falling back")
	if not bad.is_empty():
		return _fail("; ".join(bad.slice(0, 4)), data)
	return _pass("%d fronts drawn, nothing over anything, every lead above the fold; another version falls back" % T.FRONTS.size(), data)


func _check_insides(view: Variant) -> Dictionary:
	var bad := PackedStringArray()
	var data := {}
	for key: String in ["I1", "I2", "I3", "I4", "I5", "I6", "I7", "I8", "I9"]:
		var ed := made_up(410, 12, "inside " + key, 10)
		var info := info_for(ed, "wave", 70)
		info["inside"] = key
		T.build(ed, {}, info)
		var out := _drawn(view, ed)
		data[key] = out.get("problem", "")
		if String(out.get("problem", "")) != "":
			bad.append("%s: %s" % [key, out["problem"]])
			continue
		var used := false
		for page: Dictionary in ed["layout"]["pages"]:
			used = used or String(page["grid"]) == key
		if not used and not key in ["I7", "I8"]:   # I7 and I8 are the readers' and the back page's own
			bad.append("%s was never used" % key)
	if not bad.is_empty():
		return _fail("; ".join(bad.slice(0, 4)), data)
	return _pass("nine inside grids drawn, nothing over anything", data)


func _check_jump(view: Variant) -> Dictionary:
	var ed := made_up(420, 8, "jump", 4)
	var long := PackedStringArray()
	for k in 40:
		long.append("Sentence %d of the lead says what the city saw." % k)
	ed["sections"][0]["articles"][0]["body"] = [" ".join(long)]
	var info := info_for(ed, "heist", 92)
	info["front"] = "F1"
	T.build(ed, {}, info)
	var lay: Dictionary = ed["layout"]
	var lead := {}
	for b: Dictionary in lay["pages"][0]["blocks"]:
		if String(b["kind"]) in ["LEAD", "LEAD-S"]:
			lead = b
	if lead.is_empty() or int(lead.get("jump", 0)) < 2:
		return _fail("the long lead did not jump", {"front": lay["pages"][0]["blocks"]})
	var to_page := int(lead["jump"])
	var jumped := {}
	for b: Dictionary in lay["pages"][to_page - 1]["blocks"]:
		if String(b["kind"]) == "JMP" and String(b.get("ref", "")) == String(lead["ref"]):
			jumped = b
	if jumped.is_empty():
		return _fail("page %d has no jump block for the lead" % to_page)
	if int(jumped.get("from", -1)) != int(lead["to"]):
		return _fail("the jump starts at sentence %d, the lead ends at %d" % [jumped.get("from", -1), lead["to"]])
	var out := _drawn(view, ed)
	if String(out.get("problem", "")) != "":
		return _fail(String(out["problem"]))
	var line := "Continued on page %d" % to_page
	var seen_line := false
	var seen_from := false
	for item: Dictionary in out["pages"][0]:
		seen_line = seen_line or String(item.get("text", "")) == line
	for item: Dictionary in out["pages"][to_page - 1]:
		seen_from = seen_from or String(item.get("text", "")).contains("from page 1")
	if not seen_line or not seen_from:
		return _fail("the jump line is %s, the continuation %s" % ["there" if seen_line else "missing", "there" if seen_from else "missing"])
	var again := made_up(420, 8, "jump", 4)
	again["sections"][0]["articles"][0]["body"] = [" ".join(long)]
	T.build(again, {}, info)
	if str(again["layout"]) != str(lay):
		return _fail("the same edition gave another layout the second time")
	return _pass("the lead jumps to page %d at sentence %d, both lines printed, the same the second time" % [to_page, lead["to"]])


func _check_holes(view: Variant) -> Dictionary:
	var bad := PackedStringArray()
	var gaps := 0
	for i in 12:
		var ed := made_up(500 + i, i % 12, "holes %d" % i, 3 + i % 10)
		T.build(ed, {}, info_for(ed, FAMILIES[i % FAMILIES.size()], 40 + (i * 7) % 60))
		var out := _drawn(view, ed)
		if String(out.get("problem", "")) != "":
			bad.append("edition %d: %s" % [i, out["problem"]])
			continue
		for b: Dictionary in out["blocks"]:
			if String(b["ref"]) == "":
				bad.append("edition %d page %d: an empty %s" % [i, b["page"], b["kind"]])
				continue
			if String(T.KINDS.get(b["kind"], {}).get("group", "")) != "story" or int(b["empty"]) <= T.EMPTY_LINES_MAX:
				continue
			var whole := _whole(ed, String(b["ref"]), int(b["page"]))
			if not whole:
				bad.append("edition %d page %d: %s keeps %d lines empty" % [i, b["page"], b["kind"], b["empty"]])
			else:
				gaps += 1
	if not bad.is_empty():
		return _fail("; ".join(bad.slice(0, 4)), {"short stories with room left": gaps})
	return _pass("12 editions: every block holds something; %d short stories leave room in their smallest block" % gaps)


## True when the block of `ref` on page `p` holds its whole story (a short story in its smallest block).
func _whole(ed: Dictionary, ref: String, p: int) -> bool:
	for b: Dictionary in ed["layout"]["pages"][p - 1]["blocks"]:
		if String(b.get("ref", "")) == ref and b.has("to"):
			var bits := ref.split(":")
			var a: Dictionary = ed["sections"][int(bits[1])]["articles"][int(bits[2])]
			return int(b["to"]) >= (T.sentences(a.get("body", [])) as PackedStringArray).size()
	return false


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
