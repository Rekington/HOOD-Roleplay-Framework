extends Node
## Tester checks for The Brookhatten Herald (J57: server modules/newspaper.gd and data/herald_*.gd, client
## views/newspaper.gd), run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/newspaper.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. Skips while `newspaper` is off.
##
## Checks:
##   herald_shop_<shop id>  one for each of the seven shops: the server's own look at it (the shopkeeper offers today's
##                    paper, the stack stands on the counter, a copy from it is marked as not paid and carries its
##                    edition, one price), and the stack is drawn here as shared, with its prompt, price and papers.
##                    Skips for a shop that isn't on this map.
##   herald_item      the paper is an item here: one a slot, priced as the stack says, legal, with our own models: a copy
##                    folded shut, as big as the item says, lying in the world and upright with its front page to us in
##                    our own hand; in a body's hand it lies along the palm, not across it.
##   herald_spread    the paper as a spread: which pages stand side by side (1, then 2 and 3, 4 and 5, 6 and 7, and back),
##                    the print each side of the model shows at rest and in the middle of a turn, the front page outside
##                    while closed, front and last page outside when open, the hands wider apart then, and every place
##                    right click goes to is in view on a 16:9 and a 4:3 screen.
##   herald_printed   what the reader's own view really shows, opened as the server does it and as preview() does: every side
##                    of the paper that is towards the reader has a material with a picture of its own page, with print on it.
##                    Closed first (that was once blank), then every spread and the turns between.
##   herald_outside_seen  what somebody else's paper is printed with: herald_outside as the server sends it (blocks with
##                    their print) becomes the front page and the last page of that edition, the inside stays grey.
##   herald_engine    herald_selftest: the server's own checks on scratch data all pass (ENGINE_CHECKS): secrets fed to
##                    the filter never come out, midnight, restarts, stories, templates, prices, the copy's own data.
##   herald_refused   herald_open of a slot without a paper is refused, and a double-click on one is left to the game.
##   herald_layout    a long made up edition becomes pages: every line on the paper, nothing over anything else, the
##                    text readable in size, the stamp on every page, the same pages the second time.
##   herald_desk      the window to write to the paper (views/herald_desk.gd), opened as the server would: the three kinds,
##                    the title, the text box, the count, the ways to sign and the button are on the screen; the caps
##                    hold, nothing can be handed in empty, and walking away closes it.
##   herald_window    that edition held up: no window opens and nothing takes the focus, the sheet's view fills the
##                    screen at full size, one line of keys is on the screen; the wheel and right click, sent as real
##                    input events, turn the page and take it closer; the page number and the stamp are on the page;
##                    Esc takes it all down, and so does a window that opens.
##   herald_unfold    herald_hand: opening a copy unfolds it first: the sheet starts folded and pages can't turn yet;
##                    when the text comes the sheet is open. The paper in the hand is the size the switch says.
##   herald_held      our own body while we read (what others see of a reader: views/newspaper_hold.gd): the open paper is
##                    there, both hands reach its edges and are over the elbows, a turned page moves, and it is all
##                    gone after. Files: newspaper.gd, newspaper_hold.gd.
##   herald_stock_view row 9, a shop a player runs: a stack shows the owner's price, whoever stocks it is asked to put
##                    papers out, a wrong herald_stock is not taken, and the bar of putting them out is on the screen,
##                    fills and goes (views/newspaper_stands.gd stock_report, on made up data). The server's side is
##                    herald_stock among the engine checks (modules/newspaper_stands.gd stock_checks).
##   herald_modules   row 12, the newsroom's desks: a made up edition with every desk's section (business, transport,
##                    to let, city life, puzzle corner, boxes of rows) becomes pages with every headline once, nothing off
##                    the page or over anything else (views/newspaper.gd layout). The server's side is in herald_engine:
##                    herald_filter_new_kinds, herald_module_* (data/herald_modules.gd, data/herald_filter_kinds.gd,
##                    data/herald_modules_checks.gd, modules/newspaper.gd, herald_desk_front.gd, herald_desk_police.gd,
##                    herald_desk_record.gd, herald_desk_city.gd, herald_desk_weather.gd, herald_desk_business.gd,
##                    herald_desk_markets.gd, herald_desk_transport.gd, herald_desk_district.gd, herald_desk_life.gd,
##                    herald_desk_puzzles.gd, herald_desk_property.gd).

const CHECKS := ["herald_item", "herald_engine", "herald_refused", "herald_layout", "herald_window", "herald_desk",
	"herald_shop_grocery_terrace", "herald_shop_gunshop", "herald_shop_gas_terrace", "herald_shop_gas_midtown",
	"herald_shop_grocery_quay", "herald_shop_bodega", "herald_shop_bodega_narrows",
	"herald_unfold",
	"herald_spread", "herald_printed", "herald_outside_seen",   # the spread and the outside (views/newspaper_hold.gd Paper)
	"herald_held",   # the arms and the paper on a body (views/newspaper_hold.gd)
	"herald_stock_view",
	"herald_pages_drawn", "herald_pages_filled", "herald_pages_bought",   # herald_blocks: BLOCK_CHECKS
	"herald_lead_sizes",   # herald_lead: the plain sheet's head sizes by class (views/newspaper.gd lead_head_size), no server
	"herald_grid",   # herald_classifieds (row 14): GRID_CHECKS
	"herald_specials",   # herald_specials (row 15)
	"herald_modules"]   # herald_modules (row 12)
## herald_specials (row 15): the server's checks of the special editions and the monthly review (data/herald_specials_checks.gd).
const SPECIAL_CHECKS := ["special_hush", "specials_pick", "specials_lead", "specials_force", "specials_off", "specials_monthly",
	"specials_review", "specials_words"]
const ENGINE_CHECKS := ["herald_first", "herald_shops", "herald_filter_secrets", "herald_filter_events", "herald_edition_secrets", "herald_midnight",
	"herald_restart", "herald_stories", "herald_templates", "herald_prices", "herald_weekly", "herald_desk_words", "herald_desk_paper",
	"herald_desk_money", "herald_copies", "herald_lists",
	"herald_week_cycle", "herald_advert_runs",
	"herald_stock",
	"herald_turns", "herald_outside",   # how far a paper is turned, and what of it others get (modules/newspaper.gd spread_of, outside_of)
	"herald_words2_grammar", "herald_words2_banks", "herald_words2_variety", "herald_words2_tags", "herald_words2_arrests",
	"herald_pages_set", "herald_pages_bank", "herald_pages_map", "herald_pages_choice", "herald_pages_full", "herald_pages_once", "herald_exchange_pages", "herald_press_pages", "herald_weekly_pages", "herald_checks_load", "herald_pages_budget", "herald_pages_old",   # herald_blocks (data/herald_layout_checks.gd)
	"herald_lead_player_first", "herald_lead_tier_floor", "herald_lead_each_floor", "herald_lead_continuing",
	"herald_lead_again", "herald_lead_hold", "herald_lead_special", "herald_readers_never_lead", "herald_banner_class",
	"herald_head_ratio", "herald_quiet_front", "herald_lead_second", "herald_lead_discord", "herald_lead_file",   # herald_lead (data/herald_lead_checks.gd, data/herald_lead.gd)
	"herald_classifieds_cells", "herald_classifieds_grid", "herald_classifieds_off", "herald_classifieds_room",   # herald_classifieds (modules/herald_classifieds.gd)
	"herald_filter_new_kinds", "herald_never_lists", "herald_modules_length", "herald_module_isolation", "herald_module_suspend",
	"herald_modules_variety", "herald_modules_switch_off", "herald_module_front", "herald_module_police", "herald_module_record",
	"herald_module_city", "herald_module_weather", "herald_module_business", "herald_module_markets", "herald_module_transport",
	"herald_module_district", "herald_module_life", "herald_module_puzzles", "herald_module_property"]   # herald_modules (data/herald_modules_checks.gd)
## herald_blocks: the reserved blocks' sheet checks, run by parts/selftest_heraldblocks.gd on the sheet alone (no server,
## no join); its files: selftest_heraldblocks.gd, newspaper_flow.gd, newspaper_templates.gd, herald_layout.gd.
const BLOCK_CHECKS := ["herald_pages_drawn", "herald_pages_filled", "herald_pages_bought"]
const BLOCK_FILES := ["selftest_heraldblocks.gd", "newspaper_flow.gd", "newspaper_templates.gd", "herald_layout.gd"]
## herald_classifieds (row 14): the grid's sheet check, run by parts/selftest_heraldgrid.gd on the sheet alone (no server,
## no join); its files: selftest_heraldgrid.gd, herald_classifieds.gd (modules), herald_desk_classifieds.gd,
## newspaper_flow.gd, newspaper_templates.gd, herald_layout.gd.
const GRID_CHECKS := ["herald_grid"]
const GRID_FILES := ["selftest_heraldgrid.gd", "herald_classifieds.gd", "herald_desk_classifieds.gd", "newspaper_flow.gd",
	"newspaper_templates.gd", "herald_layout.gd"]
## herald_modules (row 12): the server files herald_modules and the engine's herald_module_* checks cover.
const MODULE_FILES := ["herald_modules.gd", "herald_filter_kinds.gd", "herald_modules_checks.gd", "herald_desk_front.gd",
	"herald_desk_police.gd", "herald_desk_record.gd", "herald_desk_city.gd", "herald_desk_weather.gd",
	"herald_desk_business.gd", "herald_desk_markets.gd", "herald_desk_transport.gd", "herald_desk_district.gd",
	"herald_desk_life.gd", "herald_desk_puzzles.gd", "herald_desk_property.gd"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "newspaper"
const WINDOW := &"hood_rp_newspaper"
const DESK := &"hood_rp_herald_desk"
const STANDS := &"hood_rp_newspaper_stands"
const WAIT := 10.0
const ENGINE_WAIT := 35.0   # the server spreads its checks over many frames
const BOUGHT := "2026-12-16 18:05"

var hood
var net: Node
var _on := false
var _engine: Array = []
var _asked := -1000000   # when the server was asked for them
var _papers: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("herald_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))
	net.on("herald_paper", func(d: Variant) -> void:
		if d is Dictionary:
			_papers.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if BLOCK_CHECKS.has(check):   # herald_blocks: forwarded to parts/selftest_heraldblocks.gd
		return await _blocks_check(check)
	if check == "herald_lead_sizes":   # herald_lead: the sheet alone, no server needed
		return _check_lead_sizes()
	if GRID_CHECKS.has(check):   # herald_classifieds: forwarded to parts/selftest_heraldgrid.gd
		return await _grid_check(check)
	if not net.active:
		return _skip("RP is not active")
	if not net.feature_on(FEATURE):
		return _skip("the newspaper feature is off on this server")
	if _view() == null:
		return _fail("views/newspaper.gd is not loaded")
	if check.begins_with("herald_shop_"):
		return await _check_shop(check.trim_prefix("herald_shop_"))
	match check:
		"herald_item":
			return _check_item()
		"herald_engine":
			return await _check_engine()
		"herald_refused":
			return await _check_refused()
		"herald_layout":
			return _check_layout()
		"herald_window":
			return await _check_window()
		"herald_desk":
			return await _check_desk()
		"herald_spread":
			return _check_spread()
		"herald_printed":
			return await _check_printed()
		"herald_outside_seen":
			return _check_outside_seen()
		"herald_unfold":
			return await _check_unfold()
		"herald_held":
			return await _check_held()
		"herald_stock_view":
			return _check_stock_view()
		"herald_specials":   # herald_specials (row 15)
			return await _check_specials()
		"herald_modules":
			return _check_modules()   # herald_modules (row 12)
	return _fail("no check named %s" % check)


## Row 12: an edition with every desk's section is laid out whole (the desks' sections are plain sections to the view).
func _check_modules() -> Dictionary:
	var view: Variant = _view()
	var edition := _made_up()
	var sections: Array = edition["sections"]
	var heads := 0
	for row: Array in [["business", "Business", 2], ["transport", "Transport", 2], ["property", "To let", 1],
			["life", "City life", 2], ["back", "Puzzle corner", 1]]:
		var articles: Array = []
		for i in int(row[2]):
			heads += 1
			articles.append({"story": "%s:%d" % [row[0], i], "stage": "", "head": "A desk headline %d" % heads,
				"body": ["The desk's own first line.", "Row one: two.", "Row two: three.", "Row three: four."]})
		sections.insert(sections.size() - 2, {"id": row[0], "title": row[1], "articles": articles})
	edition["weather"] = "Rain for about a third of the day. Changeable. At press time: rain."
	var pages: Array = view.layout(edition, BOUGHT)
	var data := {"pages": pages.size()}
	if pages.is_empty() or pages.size() > 6:
		return _fail("%d pages" % pages.size(), data)
	var paper := Rect2(Vector2.ZERO, view.PAGE)
	var seen := {}
	for page: Array in pages:
		var boxes: Array = []
		for item: Dictionary in page:
			if item.has("rule"):
				continue
			var font: Font = item["font"]
			var tall: float = font.get_multiline_string_size(item["text"], item["align"], item["width"], item["size"]).y
			var box := Rect2(item["at"], Vector2(item["width"], tall))
			if not paper.encloses(box):
				return _fail("'%s' is off the page" % String(item["text"]).left(40), data)
			for other: Rect2 in boxes:
				if other.intersects(box.grow(-1.0)) and absf(other.position.y - box.position.y) > 0.5:
					return _fail("'%s' is printed over something" % String(item["text"]).left(40), data)
			boxes.append(box)
			if String(item["text"]).begins_with("A desk headline"):
				seen[item["text"]] = int(seen.get(item["text"], 0)) + 1
	if seen.size() != heads or seen.values().any(func(v: Variant) -> bool: return int(v) != 1):
		return _fail("%d of %d desk headlines printed once" % [seen.size(), heads], data)
	return _pass("%d desk pieces in five desk sections on %d pages, nothing off the page or over anything else" % [heads, pages.size()], data)


## Row 9: the stack of a player's shop here (views/newspaper_stands.gd stock_report).
func _check_stock_view() -> Dictionary:
	var stands: Variant = Engine.get_meta(STANDS) if Engine.has_meta(STANDS) else null
	if stands == null or not (stands as Object).has_method(&"stock_report"):
		return _fail("views/newspaper_stands.gd is not loaded")
	var bad := String(stands.stock_report())
	if bad != "":
		return _fail(bad)
	return _pass("the owner's price on the prompt, put papers out for those who stock it, the bar on the screen")


func _view() -> Variant:
	return Engine.get_meta(WINDOW) if Engine.has_meta(WINDOW) else null


func _check_item() -> Dictionary:
	var item := ItemDB.get_item(_view().ITEM_ID)
	if item == null:
		return _fail("ItemDB does not know the paper")
	if int(item.max_stack) != 1 or int(item.sell_value) != 0 or bool(item.illegal):
		return _fail("the paper stacks, can be sold or is illegal")
	var stands: Variant = net.shared("herald_stands", {})
	var price := int((stands as Dictionary).get("price", 0)) if stands is Dictionary else 0
	if int(item.buy_price) != price or price < 1:
		return _fail("the paper costs $%d, the stacks say $%d" % [int(item.buy_price), price])
	if item.world_scene == null:
		return _fail("the paper has no model of its own")
	var model := item.world_scene.instantiate()
	var parts := model.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = (parts[0] as MeshInstance3D).mesh if parts.size() == 1 else null
	model.free()
	if mesh == null:
		return _fail("the paper's model has %d meshes" % parts.size())
	var box := mesh.get_aabb()
	var data := {"size": str(box.size)}
	if absf(box.size.x - item.mesh_size.x) > 0.01 or absf(box.size.z - item.mesh_size.z) > 0.01:
		return _fail("the folded copy is not as big as the item says", data)
	if box.size.y < 0.008 or box.size.y > 0.03:
		return _fail("the folded copy is %.3f m thick" % box.size.y, data)
	var held := Placeholder.hand_visual_for(item)
	var front: Array = held.find_children("*", "MeshInstance3D", true, false) if held != null else []
	var faces_us: bool = front.size() == 1 and (front[0] as MeshInstance3D).basis.y.normalized().z > 0.7 \
		and (front[0] as MeshInstance3D).basis.z.normalized().y < -0.7
	if held != null:
		held.free()
	if item.hand_scene == null or not faces_us:
		return _fail("the copy in our own hand doesn't show its front page upright", data)
	var seat := item.tp_hold_transform().basis.orthonormalized()
	if absf(seat.y.x) < 0.95 or absf(seat.z.y) < 0.95:
		return _fail("the copy lies across a body's hand: %s" % seat, data)
	return _pass("a folded copy of %.2f by %.2f m, %.1f cm thick, front page up in our hand and along the palm in others'"
		% [box.size.x, box.size.z, box.size.y * 100.0], data)


func _check_engine() -> Dictionary:
	if _engine.is_empty():   # the shops' checks have asked already, and the server doesn't answer twice in a row
		if not await _ask_engine():
			return _fail("no herald_selftest_result (server without modules/newspaper.gd?)")
	var d: Dictionary = _engine.back()
	var seen: Array = []
	var bad := PackedStringArray()
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			seen.append(String(r.get("name", "")))
			if not bool(r.get("ok", false)):
				bad.append("%s: %s" % [r.get("name", "?"), r.get("detail", "")])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	if not bad.is_empty():
		return _fail("; ".join(bad), d)
	return _pass("the server's %d Herald checks all pass" % seen.size(), d)


func _check_shop(id: String) -> Dictionary:
	var stands: Variant = Engine.get_meta(STANDS) if Engine.has_meta(STANDS) else null
	if stands == null:
		return _fail("views/newspaper_stands.gd is not loaded")
	if _engine.is_empty():
		if not await _ask_engine():
			return _fail("no herald_selftest_result")
	var row := {}
	for r: Variant in (_engine.back() as Dictionary).get("results", []):
		if r is Dictionary and String((r as Dictionary).get("name", "")) == "herald_at_" + id:
			row = r
	if row.is_empty():
		return _fail("the server did not look at this shop")
	if not bool(row.get("ok", false)):
		return _fail("server: %s" % row.get("detail", ""), row)
	if String(row.get("detail", "")) == "not on this map":
		if bool(stands.report(id)["listed"]):
			return _fail("a stack without a shop", row)
		return _skip("this shop is not on this map", row)
	await _wait(func() -> bool: return bool(stands.report(id)["listed"]), 5.0)
	var seen: Dictionary = stands.report(id)
	if not bool(seen["listed"]):
		return _fail("no stack was shared for this shop", seen)
	if String(seen["problem"]) != "":
		return _fail(seen["problem"], seen)
	return _pass("%s; drawn here with %d papers" % [row["detail"], int(seen["left"])], seen)


func _check_refused() -> Dictionary:
	if bool(_view().open_slot(-1)) or bool(_view().open_slot(9999)):
		return _fail("a double-click on no slot was taken from the game")
	var since := _papers.size()
	net.request("herald_open", {"slot": 9999})
	if not await _wait(func() -> bool: return _papers.size() > since):
		return _fail("no herald_paper answer")
	var d: Dictionary = _papers[since]
	if bool(d.get("ok", false)) or d.has("edition") or String(d.get("reason", "")) == "":
		return _fail("herald_open without a paper was not refused", d)
	return _pass("no paper, no text: %s" % d["reason"], d)


## A long edition of our own, as data/herald_writer.gd shapes it.
func _made_up() -> Dictionary:
	var sections: Array = []
	for row: Array in [["front", "Front page", 2], ["police", "Police beat", 4], ["city", "City", 3], ["markets", "Markets", 3]]:
		var articles: Array = []
		for i in int(row[2]):
			articles.append({"story": "test", "stage": "new", "head": "A test headline about the %s" % row[1],
				"body": ["This is a test line for the tester and nobody else.", "It is long enough to need a few lines in a narrow column of print.",
					"It ends here."]})
		sections.append({"id": row[0], "title": row[1], "articles": articles})
	# readers' pieces as long as the server lets them be
	sections.append({"id": "letters", "title": "Letters to the editor", "articles": [{"story": "letter-1", "stage": "",
		"head": "A test letter with a title of forty letters", "body": ["word ".repeat(60).strip_edges()],
		"label": "READER'S LETTER", "by": "A reader, name withheld"}]})
	sections.append({"id": "adverts", "title": "Paid adverts", "articles": [{"story": "advert-2", "stage": "",
		"head": "A test advert", "body": ["word ".repeat(32).strip_edges()], "label": "PAID ADVERT",
		"by": "Paid for by Night Owl"}]})
	return {"n": 412, "date": "2026-12-16", "from": "2026-12-15", "quiet": false, "sections": sections,
		"market": [{"name": "Quayside Couriers", "price": 31.5, "change": -0.4}, {"name": "Spitson Printing Co", "price": 45.0, "change": 1.2}],
		"figures": [["Arrests", "3"], ["Tickets", "7"], ["Fines", "$1,250"]], "weather": "Rain fell on the city.",
		"exchanges": load((get_script() as Script).resource_path.get_base_dir().path_join("selftest_heraldblocks.gd")).exchanges(5, "made up")}


func _check_layout() -> Dictionary:
	var view: Variant = _view()
	var pages: Array = view.layout(_made_up(), BOUGHT)
	var data := {"pages": pages.size()}
	if pages.is_empty() or pages.size() > 4:
		return _fail("%d pages" % pages.size(), data)
	var paper := Rect2(Vector2.ZERO, view.PAGE)
	var heads := 0
	var marks := {"PAID ADVERT": 0, "READER'S LETTER": 0, "Paid for by Night Owl": 0, "A reader, name withheld": 0}
	for page: Array in pages:
		var boxes: Array = []
		var stamped := false
		for item: Dictionary in page:
			if item.has("rule"):
				if not paper.encloses(item["rule"]):
					return _fail("a rule is off the page", data)
				continue
			var font: Font = item["font"]
			var tall: float = font.get_multiline_string_size(item["text"], item["align"], item["width"], item["size"]).y
			var box := Rect2(item["at"], Vector2(item["width"], tall))
			if not paper.encloses(box):
				return _fail("'%s' is off the page" % String(item["text"]).left(40), data)
			if int(item["size"]) < 18:
				return _fail("'%s' is printed too small" % String(item["text"]).left(40), data)
			stamped = stamped or String(item["text"]).contains(BOUGHT)
			if marks.has(item["text"]):
				marks[item["text"]] += 1
			heads += 1 if String(item["text"]).begins_with("A test headline") else 0
			# two texts may share a line (left and right of it), never overlap otherwise
			for other: Rect2 in boxes:
				if other.intersects(box.grow(-1.0)) and absf(other.position.y - box.position.y) > 0.5:
					return _fail("'%s' is printed over something" % String(item["text"]).left(40), data)
			boxes.append(box)
		if not stamped:
			return _fail("a page has no stamp of purchase", data)
	if heads != 12:
		return _fail("%d of 12 headlines were printed" % heads, data)
	for mark: String in marks:
		if int(marks[mark]) != 1:
			return _fail("'%s' is printed %d times" % [mark, marks[mark]], data)
	var weekly := _made_up()
	weekly["weekly"] = true
	if view.number_line(weekly) != "Weekly No. 412" or view.number_line(_made_up()) != "No. 412":
		return _fail("a weekly calls itself %s" % view.number_line(weekly), data)
	if view.layout(_made_up(), BOUGHT).size() != pages.size():
		return _fail("the same edition gives other pages the second time", data)
	return _pass("12 articles, a letter and an advert on %d pages, nothing off the page or over anything else" % pages.size(), data)


func _check_window() -> Dictionary:
	var view: Variant = _view()
	await _put_down(view)
	var windows := UIManager.open_stack.size()
	var focus := UIManager.gameplay_has_focus()
	view.show_edition(_made_up(), BOUGHT, 0)
	await _settle()
	await _wait(func() -> bool: return _printed(view, 1), 5.0)   # a slow PC may still be laying it out
	var data := {"focus": focus}
	var bad := "" if view.is_open() else "the paper did not open"
	if bad == "" and (UIManager.open_stack.size() > windows or UIManager.gameplay_has_focus() != focus):
		bad = "a window opened or the paper took the focus"
	for control: String in ["HeraldPicture", "HeraldHint"]:
		if bad == "":
			bad = _shown(view._layer, control, data)
	if bad == "":
		var screen := get_viewport().get_visible_rect()
		var picture := (view._picture as Control).get_global_rect()
		var eyes: Vector2i = view._eye_view.size
		data["eyes"] = str(eyes)
		if picture.size.x < screen.size.x * 0.95 or picture.size.y < screen.size.y * 0.95:
			bad = "the paper's view does not fill the screen"
		elif eyes.x < int(picture.size.x * 0.9):
			bad = "the paper's view is drawn at %s for a picture of %s" % [eyes, picture.size]
		elif (view._picture as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			bad = "the paper takes the mouse"
		elif not _printed(view, 1) or (not net.feature_on("herald_blocks") and not _printed(view, 1, BOUGHT)):
			bad = "the page number or the stamp is not on the page"
		elif view._hands == null or view._hands.skeleton == null:
			bad = "no hands hold it"
	if bad == "":
		await _press(view, &"hotbar_next", focus)
		if view._spread != 1 or view._page != 1:
			bad = "the wheel did not open the paper"
	if bad == "":
		await _settle()
		if bool(view._eye_paper.turning()) or not _printed(view, 2) or (view._pages.size() > 2 and not _printed(view, 3)):
			bad = "pages 2 and 3 did not come to rest side by side"
		elif not _me_in_third() and (absf(view._eye_sheet.position.x) > 0.05 or view._eye_sheet.position.z > -0.2):
			bad = "the sheet is not in front of us: %s" % view._eye_sheet.position
	if bad == "":
		await _press(view, &"alt_use_item", focus)
		if view._hold != (0 if _me_in_third() else 1):   # in third person the first click brings it before the eyes
			bad = "right click did not take it closer"
	if bad == "":
		await _press(view, &"ui_pause", focus)
		await _settle()
		if view.is_open() or UIManager.open_stack.size() > windows:
			bad = "Esc did not put it away, or it opened the pause menu"
		elif view._layer.visible or view._eye_view.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			bad = "something of the paper is still drawn"
	if bad == "" and focus:   # a window that opens takes it down
		view.show_edition(_made_up(), BOUGHT, 0)
		await get_tree().create_timer(view.GRACE_MS / 1000.0 + 0.3).timeout
		if not view.is_open():
			bad = "it does not stay up by itself"
		hood.ui.open(&"hood_rp_key_guide")
		await _settle()
		if bad == "" and view.is_open():
			bad = "a window opened and the paper is still up"
		hood.ui.close(&"hood_rp_key_guide")
	await _put_down(view)
	if bad != "":
		return _fail(bad, data)
	return _pass("the paper is up with no window and no focus taken, the wheel turns pages, right click takes it closer, Esc%s takes it down"
		% (" or a window" if focus else ""), data)


## A press as the player makes it. Without the game's focus (some headless runs) the view is asked directly.
func _press(view: Variant, action: StringName, focus: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	if focus:
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	else:
		view.read_key(event)
	await get_tree().process_frame
	await get_tree().process_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame


## Is that page printed for the reader now, with `text` on it (or anything)?
func _printed(view: Variant, page: int, text := "") -> bool:
	var row: Dictionary = view._print_of(page)
	for item: Dictionary in (row["print"].items if not row.is_empty() else []):
		if item.has("text") and (text == "" or String(item["text"]).contains(text)):   # contains("") is false
			return true
	return false


func _me_in_third() -> bool:
	var me = hood.player()
	return me != null and is_instance_valid(me) and bool(me.is_third_person())


func _put_down(view: Variant) -> void:
	if view.is_open():
		view.close_paper()
	await _settle()


## herald_hand: the paper as the server's {ok, unfold} opens it, then the text as it comes. Nothing is sent before it
## is closed.
func _check_unfold() -> Dictionary:
	var view: Variant = _view()
	var data := {}
	var item := ItemDB.get_item(view.ITEM_ID)
	var want: float = view.HAND_BIGGER if net.feature_on(view.HAND_FEATURE) else 1.0
	if item == null or not item.hand_scale.is_equal_approx(Vector3.ONE * want):
		return _fail("the paper in the hand is not %.1f times its size" % want)
	await _put_down(view)
	view.begin_unfold(6.0)
	await _settle()
	var bad := "" if view.is_open() else "the paper did not start to unfold"
	if bad == "":
		data["folded"] = snappedf(view._eye_paper.open, 0.01)
		view.turn_page(1)
		if view._eye_paper.open > 0.95:
			bad = "the sheet is open at once"
		elif view._spread != 0 or bool(view._eye_paper.turning()):
			bad = "pages can be turned before it is open"
	if bad == "":
		view.show_edition(_made_up(), BOUGHT, 0)
		await _settle()
		data["open"] = snappedf(view._eye_paper.open, 0.01)
		if view._eye_paper.open < 0.999:
			bad = "the sheet stays folded"
		elif not _printed(view, 1):
			bad = "it opened without its text"
	await _put_down(view)
	if bad == "" and view.is_open():
		bad = "closing left the paper up"
	if bad != "":
		return _fail(bad, data)
	return _pass("it unfolds in the hands first, then has its text; %.1f times in the hand" % want, data)


## The arms and the paper on our own body, posed exactly as another reader's are.
func _check_held() -> Dictionary:
	var view: Variant = _view()
	var me = hood.player()
	if me == null or not is_instance_valid(me) or me.get(&"character") == null or me.character.skeleton == null:
		return _skip("no body to look at")
	await _put_down(view)
	view.show_edition(_made_up(), BOUGHT, 0)
	await _settle()
	var data := {}
	var bad := ""
	var reader: Variant = view._held.get(int(me.peer_id))
	if not is_instance_valid(reader):
		bad = "nothing holds the paper on the body"
	else:
		data = {"poses": reader.poses, "short_cm": snappedf(reader.miss * 100.0, 0.1), "over_elbow_cm": snappedf(reader.hands_up * 100.0, 0.1),
			"amount": reader.amount, "closed_cm": snappedf(reader.apart * 100.0, 0.1)}
		if int(reader.poses) < 1:
			bad = "the arms were never posed"
		elif reader.amount < 0.99 or not bool(reader.paper.visible):
			bad = "the paper is not up"
		elif reader.miss > 0.03:
			bad = "the hands are %.0f cm short of the paper" % (reader.miss * 100.0)
		elif reader.hands_up < 0.0:
			bad = "the arms hang down"
		else:
			view.turn_page(1)
			await get_tree().process_frame
			await get_tree().process_frame
			if not bool(reader.turning()):
				bad = "a turned page is not seen on the body"
			await _settle()
			data["spread_cm"] = snappedf(reader.apart * 100.0, 0.1)
			data["spread_short_cm"] = snappedf(reader.miss * 100.0, 0.1)
			if bad == "" and float(data["spread_cm"]) < float(data["closed_cm"]) + 20.0:
				bad = "the hands are not wider apart on the spread"
			elif bad == "" and reader.miss > 0.03:
				bad = "the hands are %.0f cm short of the spread" % (reader.miss * 100.0)
	await _put_down(view)
	if bad == "" and view._held.has(int(me.peer_id)):
		bad = "the paper stays on the body"
	if bad != "":
		return _fail(bad, data)
	return _pass("both hands on the open paper in front of the chest (%.1f cm off), a turned page moves, gone after" % float(data["short_cm"]), data)


## The paper itself, on made up materials: nothing is opened.
func _check_spread() -> Dictionary:
	var view: Variant = _view()
	var bad := PackedStringArray()
	var pairs: Array = []
	for i in 5:
		pairs.append(view.pages_at(i, 9))
	if pairs != [[0, 1], [2, 3], [4, 5], [6, 7], [8, 9]] or view.last_spread(9) != 4 or view.last_spread(7) != 3 or view.last_spread(4) != 2 or view.pages_at(2, 4) != [4, 0] \
			or view.last_spread(1) != 0:
		bad.append("the pages of the spreads: %s" % str(pairs))
	var prints := {}
	for page: Variant in ["front", "last", 0, 1, 2, 3, 4, 5, 6, 7, 8, 9]:
		var m := StandardMaterial3D.new()
		m.resource_name = str(page)
		prints[page] = m
	var face := func(page: int) -> Material:
		return prints[page]
	var paper: Variant = view._hold_tools.paper(face, prints["front"], prints["last"], view.GRIP)
	var apart := {}
	# [from, to, how far over, left inside, left outside, right inside, right outside, turning inside, turning outside]
	for row: Array in [[0, 0, -1.0, "", "", "1", "front", "", ""], [1, 1, -1.0, "2", "front", "3", "last", "", ""],
			[4, 4, -1.0, "8", "front", "9", "last", "", ""], [0, 1, 0.2, "", "", "3", "front", "1", "2"],
			[0, 1, 0.8, "", "", "3", "last", "1", "2"], [1, 0, 0.8, "", "", "3", "front", "1", "2"],
			[1, 2, 0.5, "2", "front", "5", "last", "3", "4"], [4, 3, 0.5, "6", "front", "9", "last", "7", "8"]]:
		if float(row[2]) < 0.0:
			paper.jump(row[1])
			apart[row[1]] = (paper.left_hand as Vector3).distance_to(paper.right_hand)
		else:
			paper.stand(row[0], row[1], row[2])
		var seen: Array = []
		for leaf: MeshInstance3D in [paper._left, paper._right, paper._leaf]:
			for side in 2:
				var m := leaf.get_surface_override_material(side)
				seen.append(m.resource_name if leaf.visible and m != null else "")
		if seen != row.slice(3):
			bad.append("%s shows %s, not %s" % [str(row.slice(0, 3)), str(seen), str(row.slice(3))])
	paper.free()
	if float(apart[1]) < float(apart[0]) + 0.25:
		bad.append("the hands are %.2f m apart closed and %.2f open" % [apart[0], apart[1]])
	for aspect: float in [16.0 / 9.0, 4.0 / 3.0]:
		for open: bool in [false, true]:
			var at: Vector3 = view.steps(open, aspect)[0]
			var half := (0.3 if open else 0.15) / (-at.z - (0.042 if open else 0.0))
			if half > tan(deg_to_rad(view.EYE_FOV / 2.0)) * aspect or (0.2 + absf(at.y)) / -at.z > tan(deg_to_rad(view.EYE_FOV / 2.0)):
				bad.append("the paper is wider than a screen of %.2f" % aspect)
	if (view.steps(false, 1.8) as Array).size() != 3 or (view.steps(true, 1.8) as Array).size() != 5:
		bad.append("right click has %d and %d places" % [view.steps(false, 1.8).size(), view.steps(true, 1.8).size()])
	if not bad.is_empty():
		return _fail("; ".join(bad))
	return _pass("1, then 2 and 3 up to 8 and 9, each side with its own print; the hands %.0f cm apart closed, %.0f open"
		% [float(apart[0]) * 100.0, float(apart[1]) * 100.0], apart)


## What the paper before the eyes shows, side by side with the pages it should show.
func _check_printed() -> Dictionary:
	var view: Variant = _view()
	await _put_down(view)
	var bad := PackedStringArray()
	view.begin_unfold(0.2)   # as a player opens it: it unfolds, then the text comes
	await get_tree().process_frame
	view.show_edition(_made_up(), BOUGHT, 0)
	bad.append_array(_unprinted(view, "opened"))
	await _settle()
	bad.append_array(_unprinted(view, "opened, a moment later"))
	var turns := 0
	for by: int in [1, 1, 1, 1, -1, -1, -1, -1, 1, 1]:
		var was := int(view._spread)
		view.turn_page(by)
		turns += int(view._spread != was)
		bad.append_array(_unprinted(view, "turning %d to %d" % [was, view._spread]))
		if turns % 2 == 0:   # every second turn comes before the last one is done
			await _settle()
			bad.append_array(_unprinted(view, "at %d" % view._spread))
	await _put_down(view)
	for state: String in view.PREVIEWS:
		view.preview(state)
		bad.append_array(_unprinted(view, "preview %s" % state))
	view.preview_off()
	await _put_down(view)
	if not bad.is_empty():
		return _fail("; ".join(bad.slice(0, 6)))
	return _pass("page 1 is printed as soon as the paper is open, and every page after it, also in the middle of %d turns" % turns)


## The sides towards the reader that have no print of their page, as text; empty when all is well.
func _unprinted(view: Variant, when: String) -> PackedStringArray:
	var out := PackedStringArray()
	var paper: Variant = view._eye_paper
	var turning := bool(paper.turning())
	var low := mini(paper._at, paper._from) if turning else int(paper._at)
	var high := maxi(paper._at, paper._from) if turning else int(paper._at)
	var sides: Array = [[paper._right, 0, high * 2 + 1]]   # [leaf, side, page]
	if low > 0:
		sides.append([paper._left, 0, low * 2])
	if turning:
		sides.append_array([[paper._leaf, 0, low * 2 + 1], [paper._leaf, 1, high * 2]])
	for side: Array in sides:
		if int(side[2]) > view._pages.size():
			continue   # the plain layout can end on a left page
		var m := (side[0] as MeshInstance3D).get_surface_override_material(side[1]) as StandardMaterial3D
		var row: Dictionary = view._print_of(side[2])
		if m == null or m.albedo_texture == null or m.emission_texture == null:
			out.append("%s: page %d has no printed picture" % [when, side[2]])
		elif row.is_empty() or row["material"] != m or (row["print"].items as Array).is_empty() \
				or row["print"].items != view._pages[int(side[2]) - 1]:
			out.append("%s: the side of page %d shows something else" % [when, side[2]])
	return out


## A made up herald_outside, as the server's outside_of makes them.
func _check_outside_seen() -> Dictionary:
	var view: Variant = _view()
	var T: GDScript = load((view.get_script() as Script).resource_path.get_base_dir().path_join("newspaper_templates.gd"))
	var pages: Array = []
	for p in 9:
		var word := "FRONTWORD" if p == 0 else "LASTWORD"
		pages.append({"name": "", "motto": "", "blocks": [] if p > 0 and p < 8 else [{"kind": "STORY", "r": [52, 400, 460, 60], "s": 24,
			"m": [{"t": word, "x": 0.0, "y": 0.0, "w": 460.0, "s": 24, "b": false, "c": 0, "a": 0}]}]})
	var key := 999123
	view._on_outside({"edition": {"outside": true, "n": key, "date": "2026-12-16", "layout": {"blocks": T.VERSION, "pages": pages}}})
	var row: Dictionary = view._outsides.get(key, {})
	var bad := ""
	if row.is_empty() or (row["pages"] as Array).size() != 2:
		bad = "no outside was printed"
	else:
		for i in 2:
			var words := PackedStringArray()
			for item: Dictionary in row["pages"][i]:
				words.append(String(item.get("text", "")))
			if not words.has(["FRONTWORD", "LASTWORD"][i]) or " ".join(words).contains("Bought"):
				bad = "side %d is not the page that was sent: %s" % [i, " ".join(words).left(200)]
		view._readers[-5] = key   # nobody has that number
		var worn: Array = view._print_for(-5, false)
		view._readers.erase(-5)
		var inside: Callable = worn[0]
		if worn[1] != row["front"] or worn[2] != row["last"]:
			bad = "the reader's paper does not wear it"
		elif inside.call(1) != row["front"] or inside.call(2) != view._grey or inside.call(9) != view._grey:
			bad = "something of the inside is shown"
	view._outsides.erase(key)
	return _fail(bad) if bad != "" else _pass("the front page and the last page of that edition outside, grey print inside")


## The desk's window with a made up offer: nothing is sent, so no counter is needed and nothing is paid.
func _check_desk() -> Dictionary:
	var desk: Variant = Engine.get_meta(DESK) if Engine.has_meta(DESK) else null
	if desk == null:
		return _fail("views/herald_desk.gd is not loaded")
	var signs := ["none", "name", "pen"]
	desk.preview({"open": true, "title_max": 40, "pen_max": 24, "name": "Ada Cole", "kinds": [
		{"id": "letter", "price": 5, "text_max": 300, "signs": signs},
		{"id": "statement", "price": 25, "text_max": 300, "signs": ["name", "pen"]},
		{"id": "advert", "price": 100, "text_max": 160, "signs": signs}]})
	var opened := await _wait(desk.is_open, 3.0)
	await _settle()
	var w: Node = UIManager.find_window(DESK)
	var data := {}
	var bad := "" if opened else "the desk did not open"
	for control: String in ["DeskKind_letter", "DeskKind_statement", "DeskKind_advert", "DeskClose"]:
		if bad == "":
			bad = _shown(w, control, data)
	if bad == "":
		bad = _one_way_out(w, "DeskClose")
	if bad == "":
		desk.pick("advert")
		await _settle()
		bad = _one_way_out(w, "DeskBack")
		for control: String in ["DeskTitle", "DeskText", "DeskCount", "DeskSign_none", "DeskSign_name", "DeskSign_pen", "DeskSend",
				"DeskBack"]:
			if bad == "":
				bad = _shown(w, control, data)
	if bad == "" and not (w.find_child("DeskSend", true, false) as Button).disabled:
		bad = "an empty advert can be handed in"
	if bad == "":
		desk.fill("x".repeat(90), "word ".repeat(80))
		await _settle()
		var count: String = (w.find_child("DeskCount", true, false) as Label).text
		var title: LineEdit = w.find_child("DeskTitle", true, false)
		var text: TextEdit = w.find_child("DeskText", true, false)
		if title.text.length() > 40 or text.text.length() > 160 or not count.contains("160"):
			bad = "the caps don't hold: %d and %d letters, '%s'" % [title.text.length(), text.text.length(), count]
		elif (w.find_child("DeskSend", true, false) as Button).disabled:
			bad = "a finished advert can't be handed in"
	if bad == "":
		desk.sign_as("pen")
		await _settle()
		bad = _shown(w, "DeskPen", data)
		if bad == "" and not (w.find_child("DeskSend", true, false) as Button).disabled:
			bad = "an empty pen name can be handed in"
	if bad == "":
		(w.find_child("DeskBack", true, false) as Button).pressed.emit()
		await _settle()
		bad = _shown(w, "DeskKind_advert", data)
		if bad == "":
			bad = _one_way_out(w, "DeskClose")
	if bad == "":
		desk.preview({"closed": true})
		await _settle()
		if desk.is_open():
			bad = "walking away left the desk open"
	hood.ui.close(DESK)
	await _settle()
	if bad != "":
		return _fail(bad, data)
	return _pass("three kinds, title, text, count, signature and button are on the screen and the caps hold", data)


## One button to leave a page with, and it is ours: the window's own BACK under it stays hidden.
func _one_way_out(w: Node, ours: String) -> String:
	var seen := PackedStringArray()
	for n: Node in w.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and ["BACK", "CLOSE"].has(b.text.to_upper()):
			seen.append(String(b.name))
	return "" if seen.size() == 1 and seen[0] == ours else "the ways out of the page are %s, not %s" % [", ".join(seen), ours]


func _shown(w: Node, node_name: String, data: Dictionary) -> String:
	var control: Control = w.find_child(node_name, true, false) as Control if w != null else null
	if control == null:
		return "%s is not there" % node_name
	data[node_name] = str(control.get_global_rect())
	var n: Node = control
	while n != null and n != w:
		if n is CanvasItem and (not (n as CanvasItem).visible or (n as CanvasItem).modulate.a < 0.05):
			return "%s: %s is hidden" % [node_name, n.name]
		n = n.get_parent()
	if control.size.x < 1.0 or control.size.y < 1.0:
		return "%s has no size" % node_name
	if not get_viewport().get_visible_rect().grow(1.0).encloses(control.get_global_rect()):
		return "%s is not on the screen: %s" % [node_name, data[node_name]]
	return ""


func _settle() -> void:
	await get_tree().create_timer(0.6).timeout


## The server's own checks, asked for once: it runs them a little at a time and keeps the answer for the others that ask.
func _ask_engine() -> bool:
	if _engine.is_empty() and Time.get_ticks_msec() - _asked > int(ENGINE_WAIT * 1000.0):
		_asked = Time.get_ticks_msec()
		net.request("herald_selftest", {})
	return await _wait(func() -> bool: return not _engine.is_empty(), ENGINE_WAIT)


func _wait(done: Callable, seconds := WAIT) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		if bool(done.call()):
			return true
		await get_tree().create_timer(0.1).timeout
	return bool(done.call())


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}


## herald_blocks: parts/selftest_heraldblocks.gd runs the sheet's block checks (BLOCK_CHECKS); it is a piece of main.gd.
func _blocks_check(check: String) -> Dictionary:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var node: Variant = (views as Dictionary).get("selftest_heraldblocks") if views is Dictionary else null
	if node == null or not (node as Object).has_method(&"run_check"):
		return _fail("parts/%s is not loaded" % BLOCK_FILES[0])
	var out: Variant = await (node as Object).call(&"run_check", check)
	return out if out is Dictionary else _fail("parts/%s gave no result for %s" % [BLOCK_FILES[0], check])


## herald_lead (row 11): the plain sheet draws the lead's head at its class's size (edition.lead.size, lines), fitted to
## its lines, and every other head at most the lead's divided by 1.4; with no size in the edition, today's 54 and 33.
func _check_lead_sizes() -> Dictionary:
	var view: Variant = _view()
	if view == null:
		return _fail("views/newspaper.gd is not loaded")
	var seen := {}
	for row: Array in [["", 0, 0, "Alarm at First Midtown Bank"], ["A", 96, 2, "Alarm at First Midtown Bank"],
			["A", 96, 2, "Shops robbed four times in one day as the alarms ring all over the city again tonight"],
			["B", 78, 2, "Shops hit four times in a day"], ["C", 64, 3, "Save-Rite Market robbed again"],
			["D", 54, 3, "Arrest in Pier Street after shop robbery"], ["E", 44, 3, "Five lamps down in Old Brook"]]:
		var edition := _made_up()
		var front: Dictionary = (edition["sections"] as Array)[0]
		(front["articles"] as Array)[0]["head"] = String(row[3])
		if String(row[0]) != "":
			edition["lead"] = {"id": "test", "tier": 1, "class": row[0], "size": row[1], "lines": row[2]}
		var lead_size := -1
		var others := 0
		var font: Font = null
		for page: Array in view.layout(edition, BOUGHT):
			for item: Dictionary in page:
				if item.has("rule"):
					continue
				if String(item["text"]) == String(row[3]):
					lead_size = int(item["size"])
					font = item["font"]
				elif String(item["text"]).begins_with("A test headline"):
					others = maxi(others, int(item["size"]))
		var want := int(row[1]) if String(row[0]) != "" else int(view.SIZE_LEAD)
		if lead_size < 0 or font == null:
			return _fail("class '%s': the lead's head is not on the sheet" % row[0])
		if lead_size > want or lead_size < 24:
			return _fail("class '%s': the head is %d, the class says %d" % [row[0], lead_size, want])
		if String(row[0]) == "" and (lead_size != int(view.SIZE_LEAD) or others != int(view.SIZE_HEAD)):
			return _fail("no class: the heads are %d and %d, not today's" % [lead_size, others])
		if String(row[0]) != "":
			var tall: float = font.get_multiline_string_size(String(row[3]), HORIZONTAL_ALIGNMENT_LEFT, view.PAGE.x - view.MARGIN * 2.0, lead_size).y
			if tall > font.get_height(lead_size) * int(row[2]) + 1.0:
				return _fail("class %s: the head takes more than %d lines" % [row[0], row[2]])
		if float(lead_size) < 1.4 * float(others):
			return _fail("class '%s': the lead's head %d is under 1.4 times %d" % [row[0], lead_size, others])
		seen["%s %s" % [row[0], row[3].left(12)]] = [lead_size, others]
	return _pass("the lead's head by class on the plain sheet, the others under it by 1.4", seen)
## herald_classifieds (row 14): parts/selftest_heraldgrid.gd runs the grid's sheet check (GRID_CHECKS); a piece of main.gd.
func _grid_check(check: String) -> Dictionary:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var node: Variant = (views as Dictionary).get("selftest_heraldgrid") if views is Dictionary else null
	if node == null or not (node as Object).has_method(&"run_check"):
		return _fail("parts/%s is not loaded" % GRID_FILES[0])
	var out: Variant = await (node as Object).call(&"run_check", check)
	return out if out is Dictionary else _fail("parts/%s gave no result for %s" % [GRID_FILES[0], check])
## herald_specials (row 15): the server's special and monthly checks all pass (they run on scratch data whatever the switch
## says), and the sheet's number line says "Monthly No." and "SPECIAL EDITION" for the new editions only.
func _check_specials() -> Dictionary:
	var view: Variant = _view()
	var lines := {"monthly": "", "special": "", "plain": ""}
	if view != null and (view as Object).has_method(&"number_line"):
		lines["monthly"] = str(view.number_line({"n": 7, "weekly": true, "monthly": true}))
		lines["special"] = str(view.number_line({"n": 9, "special": "wave", "special_of": "wave"}))
		lines["plain"] = str(view.number_line({"n": 9}))
	var bad := PackedStringArray()
	if not String(lines["monthly"]).begins_with("Monthly No. 7") or not String(lines["special"]).contains("SPECIAL EDITION") \
			or String(lines["plain"]) != "No. 9":
		bad.append("the number line: %s" % str(lines))
	if _engine.is_empty():
		if not await _ask_engine():
			return _fail("no herald_selftest_result")
	var d: Dictionary = _engine.back()
	var seen := {}
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			seen[String(r.get("name", ""))] = r
	for want: String in SPECIAL_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
		elif not bool((seen[want] as Dictionary).get("ok", false)):
			bad.append("%s: %s" % [want, (seen[want] as Dictionary).get("detail", "")])
	if not bad.is_empty():
		return _fail("; ".join(bad), lines)
	return _pass("the server's %d special and monthly checks pass, the number line says so" % SPECIAL_CHECKS.size(), lines)
