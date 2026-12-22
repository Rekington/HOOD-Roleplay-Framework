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
##   herald_item      the paper is an item here: one a slot, priced as the stack says, legal, with our own model: a sheet as big as the
##                    item says, print on both sides, bent at the middle fold and nowhere near flat or folded shut.
##   herald_engine    herald_selftest: the server's own checks on scratch data all pass (ENGINE_CHECKS): secrets fed to
##                    the filter never come out, midnight, restarts, stories, templates, prices, the copy's own data.
##   herald_refused   herald_open of a slot without a paper is refused, and a double-click on one is left to the game.
##   herald_layout    a long made up edition becomes pages: every line on the paper, nothing over anything else, the
##                    text readable in size, the stamp on every page, the same pages the second time.
##   herald_desk      the window to write to the paper (views/herald_desk.gd), opened as the server would: the three kinds,
##                    the title, the text box, the count, the ways to sign and the button are on the screen; the caps
##                    hold, nothing can be handed in empty, and walking away closes it.
##   herald_window    that edition held up: the sheet's view fills the screen at full size, the stamp and the buttons
##                    are visible, have a size and are on the screen; pages turn; BACK takes it all down.
##   herald_unfold    herald_hand: opening a copy unfolds it first: the bar is on the screen, the sheet starts folded and
##                    pages can't turn yet; when the text comes the bar goes and the sheet is open. The paper in the hand
##                    is the size the switch says.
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
	"herald_stock_view",
	"herald_templates_front", "herald_templates_inside", "herald_jump", "herald_no_holes",   # herald_blocks: BLOCK_CHECKS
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
	"herald_words2_grammar", "herald_words2_banks", "herald_words2_variety", "herald_words2_tags", "herald_words2_arrests",
	"herald_blocks_tile", "herald_blocks_budget", "herald_blocks_fillers", "herald_blocks_split", "herald_blocks_fold",
	"herald_layout_pick", "herald_layout_windows",   # herald_blocks (data/herald_layout_checks.gd)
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
const BLOCK_CHECKS := ["herald_templates_front", "herald_templates_inside", "herald_jump", "herald_no_holes"]
const BLOCK_FILES := ["selftest_heraldblocks.gd", "newspaper_flow.gd", "newspaper_templates.gd", "herald_layout.gd"]
## herald_classifieds (row 14): the grid's sheet check, run by parts/selftest_heraldgrid.gd on the sheet alone (no server,
## no join); its files: selftest_heraldgrid.gd, herald_classifieds.gd (views and modules), herald_desk_classifieds.gd,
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
const BOUGHT := "2026-12-16 18:05"

var hood
var net: Node
var _on := false
var _engine: Array = []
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
		"herald_unfold":
			return await _check_unfold()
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
	if absf(box.size.x - item.mesh_size.x) > 0.01 or absf(box.size.y - item.mesh_size.z) > 0.01:
		return _fail("the sheet is not as big as the item says", data)
	if box.size.z < 0.01 or box.size.z > 0.06:
		return _fail("the sheet is flat or folded shut: %.3f m deep" % box.size.z, data)
	return _pass("a sheet of %.2f by %.2f m, bent %.1f cm at the fold" % [box.size.x, box.size.y, box.size.z * 100.0], data)


func _check_engine() -> Dictionary:
	if _engine.is_empty():   # the shops' checks have asked already, and the server doesn't answer twice in a row
		net.request("herald_selftest", {})
		if not await _wait(func() -> bool: return not _engine.is_empty()):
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
		net.request("herald_selftest", {})
		if not await _wait(func() -> bool: return not _engine.is_empty()):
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
		"figures": [["Arrests", "3"], ["Tickets", "7"], ["Fines", "$1,250"]], "weather": "Rain fell on the city."}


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
	if view.is_open():
		hood.ui.close(WINDOW)
		await _settle()
	view.show_edition(_made_up(), BOUGHT, 0)
	var opened := await _wait(view.is_open, 3.0)
	await _settle()
	var w: Node = UIManager.find_window(WINDOW)
	var data := {}
	var bad := "" if opened else "the paper did not open"
	for control: String in ["HeraldPicture", "HeraldStamp", "HeraldPrev", "HeraldNext", "HeraldCloser"]:
		if bad == "":
			bad = _shown(w, control, data)
	if bad == "":
		var screen := get_viewport().get_visible_rect()
		var picture := (w.find_child("HeraldPicture", true, false) as Control).get_global_rect()
		var stamp: Label = w.find_child("HeraldStamp", true, false)
		var eyes: Vector2i = view._eye_view.size
		data["eyes"] = str(eyes)
		if picture.size.x < screen.size.x * 0.95 or picture.size.y < screen.size.y * 0.95:
			bad = "the paper's view does not fill the screen"
		elif eyes.x < int(picture.size.x * 0.9):
			bad = "the paper's view is drawn at %s for a picture of %s" % [eyes, picture.size]
		elif not stamp.text.contains(BOUGHT) or not stamp.text.contains("No. 412"):
			bad = "the stamp reads '%s'" % stamp.text
		elif not (w.find_child("HeraldPrev", true, false) as Button).disabled:
			bad = "page 1 has a page before it"
	if bad == "":
		view.turn_page(1)
		await _settle()
		if view._page != 1:
			bad = "the page did not turn"
		elif absf(view._eye_sheet.position.x) > 0.05 or view._eye_sheet.position.z > -0.2:
			bad = "the sheet is not in front of us: %s" % view._eye_sheet.position
	hood.ui.close(WINDOW)
	await _settle()
	if bad == "" and (view.is_open() or view._eye_view.render_target_update_mode != SubViewport.UPDATE_DISABLED):
		bad = "closing left the paper up"
	if bad != "":
		return _fail(bad, data)
	return _pass("the paper is up, its stamp and buttons are on the screen, pages turn, BACK takes it down", data)


## herald_hand: the window as the server's {ok, unfold} opens it, then the text as it comes. Nothing is sent.
func _check_unfold() -> Dictionary:
	var view: Variant = _view()
	var data := {}
	var item := ItemDB.get_item(view.ITEM_ID)
	var want: float = view.HAND_BIGGER if net.feature_on(view.HAND_FEATURE) else 1.0
	if item == null or not item.hand_scale.is_equal_approx(Vector3.ONE * want):
		return _fail("the paper in the hand is not %.1f times its size" % want)
	if view.is_open():
		hood.ui.close(WINDOW)
		await _settle()
	view.begin_unfold(6.0)
	var opened := await _wait(view.is_open, 3.0)
	await _settle()
	var w: Node = UIManager.find_window(WINDOW)
	var bad := "" if opened else "the paper did not start to unfold"
	if bad == "":
		bad = _shown(w, "HeraldUnfold", data)
	if bad == "":
		var sheet: Node3D = view._eye_sheet
		data["folded"] = str(sheet.scale)
		if sheet.scale.y > 0.95:
			bad = "the sheet is open at once"
		elif not (w.find_child("HeraldNext", true, false) as Button).disabled:
			bad = "pages can be turned before it is open"
	if bad == "":
		view.show_edition(_made_up(), BOUGHT, 0)
		await _settle()
		data["open"] = str(view._eye_sheet.scale)
		if (w.find_child("HeraldUnfold", true, false) as Control).visible:
			bad = "the bar stays after it opened"
		elif not (view._eye_sheet.scale as Vector3).is_equal_approx(Vector3.ONE):
			bad = "the sheet stays folded"
	hood.ui.close(WINDOW)
	await _settle()
	if bad == "" and view.is_open():
		bad = "closing left the paper up"
	if bad != "":
		return _fail(bad, data)
	return _pass("it unfolds with a bar first, then opens with the text; %.1f times in the hand" % want, data)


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
		desk.pick("advert")
		await _settle()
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
		desk.preview({"closed": true})
		await _settle()
		if desk.is_open():
			bad = "walking away left the desk open"
	hood.ui.close(DESK)
	await _settle()
	if bad != "":
		return _fail(bad, data)
	return _pass("three kinds, title, text, count, signature and button are on the screen and the caps hold", data)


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
		net.request("herald_selftest", {})
		if not await _wait(func() -> bool: return not _engine.is_empty()):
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
