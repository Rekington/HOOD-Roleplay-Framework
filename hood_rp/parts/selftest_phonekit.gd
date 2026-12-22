extends Node
## Tester checks for the phone kit (J55: views/phone_row.gd, phone_frame.gd, phone_search.gd, jobs_levels.gd), run by
## parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/phone_kit.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## It sends nothing that changes a save: the Courier rows are drawn from made-up server answers and never tapped, the
## police phone and the Jobs data are put back after.
##
## Checks (CHECKS, normal mode, in game with RP on):
##   phonekit_header   the strip says name, number and time; a gang phone says the nickname and never the real name; the
##                     kit's header is on the Jobs app.
##   phonekit_grid     worst case long texts: every button of a set has one size, the columns drop, no word is cut.
##   phonekit_bar      Back, Home and Search are visible, have a size and are inside the phone's screen; a page ends above
##                     them; Home goes to the app grid.
##   phonekit_search   filtering finds names and words; F6 is bound; the search shows its field and rows on the screen;
##                     its Back brings the page back.
##   phonekit_police   a police phone's search never lists the Dark web, a citizen's may; the phone is put back.
##   phonekit_jobs     Jobs and Skills: the front, both lists, a job, its explanation and a locked mission; the game's Back
##                     goes one screen back at a time; nothing is wider than the screen.
##   phonekit_courier  the van deposit line, the card or cash choice (card first), a hire with its fee and bond, one the
##                     courier can't cover (no Take), and a skill's perks, from made-up answers.
##   phonekit_careers  Careers in Services: the jobs, one job's licences by their full names, a licence and a weapon licence.
##   phonekit_records  the police Records: search, a record, each part of it, the revoke's reasons and last step.
##   phonekit_job_rows the free first van, a running and a paused shift, the extras and the Trash Collector's own van.
##   phonekit_icons    every job and skill has a glyph the game can draw, the ten differ, and the map's depot pins use the
##                     same; the first screen's two blocks line up, fit and need no scrolling; every row of both lists has
##                     its glyph and its bar, with long names too; glyphs turn black with the text under the pointer.
##                     These four draw made-up answers on a scratch screen of the phone's size and press nothing.

const CHECKS := ["phonekit_header", "phonekit_grid", "phonekit_bar", "phonekit_search", "phonekit_police",
	"phonekit_jobs", "phonekit_courier",
	"phonekit_careers", "phonekit_records", "phonekit_job_rows", "phonekit_icons"]
const SELFTEST_ARG := "--hood-rp-selftest="
const DARKWEB := "hood_rp_darkweb"
const SCREEN := Vector2(320, 426)
const LONG := "Report a stolen delivery vehicle to the dispatcher"

var hood
var net: Node
var _Row: GDScript
var _on := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		_Row = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("views/phone_row.gd"))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if _phone() == null or _frame() == null or _search() == null or _layout() == null:
		return _fail("no phone window, or views/phone_frame.gd, phone_search.gd or phone_layout.gd is not running")
	match check:
		"phonekit_grid":
			return await _check_grid()
		"phonekit_courier":
			return _check_courier()
		"phonekit_careers":
			return await _check_careers()
		"phonekit_records":
			return await _check_records()
		"phonekit_job_rows":
			return await _check_job_rows()
		"phonekit_icons":
			return await _check_icons()
	var was_open := bool(_phone().get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(_phone().get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var result: Dictionary = await _on_phone(check)
	if not was_open:
		UIManager.close(&"phone")
	return result


## The checks that need the phone open.
func _on_phone(check: String) -> Dictionary:
	match check:
		"phonekit_header":
			return await _check_header()
		"phonekit_bar":
			return await _check_bar()
		"phonekit_search":
			return await _check_search()
		"phonekit_police":
			return await _check_police()
		"phonekit_jobs":
			return await _check_jobs()
	return _fail("no check named %s" % check)


func _check_header() -> Dictionary:
	var frame := _frame()
	var bad: Array[String] = []
	var gang := {"gang": {"id": "g1", "name": "Testers"}, "nick": "Nightowl"}
	for row: Array in [[gang, "", "Real Name", true, "Nightowl"], [gang, "Owner Name", "Real Name", true, "Nightowl"],
			[{}, "", "Real Name", true, ""], [{"gang": {}}, "", "Real Name", true, "Real Name"],
			[{"gang": {}}, "Owner Name", "Real Name", true, "Owner Name"], [{}, "", "Real Name", false, "Real Name"],
			[{"gang": {"id": "g1"}, "nick": ""}, "", "Real Name", true, ""]]:
		var got := String(frame.call(&"name_for", row[0], row[1], row[2], row[3]))
		if got != String(row[4]):
			bad.append("name_for gave '%s', want '%s'" % [got, row[4]])
	var phone := _phone()
	phone.call(&"show_page", &"menu")
	await _wait(0.6)
	var e: Dictionary = frame.call(&"entry_of", phone)
	if e.is_empty():
		return _fail("the phone has no strip and bar")
	var strip := e["strip"] as Control
	if not strip.visible or strip.size.y < 10.0:
		bad.append("the strip is not shown")
	var clock := e["clock"] as Label
	if clock.text == "":
		bad.append("no time in the strip")
	for part: String in ["name", "number", "clock"]:
		var l := e[part] as Label
		if l.visible and l.text != "" and l.get_global_rect().end.x > SCREEN.x + 0.5:
			bad.append("the strip's %s runs off the screen" % part)
	var id: Dictionary = frame.call(&"identity")
	if (e["name"] as Label).text != String(id["name"]):
		bad.append("the strip's name is not identity()'s")
	var data := {"has_name": String(id["name"]) != "", "has_number": String(id["number"]) != "", "clock": clock.text}
	return _done(bad, "name, number and time on the strip; a gang phone says only the nickname", data)


func _check_grid() -> Dictionary:
	var holder := VBoxContainer.new()
	holder.custom_minimum_size = Vector2(float(_Row.CONTENT_W), 0)
	holder.position = Vector2(-2000, 0)
	var layer := CanvasLayer.new()
	layer.add_child(holder)
	add_child(layer)
	var nothing := func() -> void: pass
	var short: Array = []
	var long: Array = []
	for i in 6:
		short.append({"id": "S%d" % i, "title": ["Call", "Text", "Map", "Pay", "Sell", "Buy"][i], "press": nothing})
		long.append({"id": "L%d" % i, "title": LONG if i == 3 else "Call", "press": nothing,
			"parts": [["EN 3", Color.WHITE], ["Extraordinarily", Color.WHITE]] if i == 1 else []})
	var bad: Array[String] = []
	var data := {}
	for set_: Array in [["short", short], ["long", long]]:
		var grid: GridContainer = _Row.grid(set_[1], {"columns": 3})
		holder.add_child(grid)
		await _frames(3)
		var size := Vector2.ZERO
		for btn: Node in grid.get_children():
			var c := btn as Control
			if size == Vector2.ZERO:
				size = c.size
			if absf(c.size.x - size.x) > 1.01 or absf(c.size.y - size.y) > 0.01:   # a third of the width rounds to a pixel
				bad.append("%s: %s is %s, the first is %s" % [set_[0], c.name, c.size, size])
			for l: Node in c.find_children("*", "Label", true, false):
				var label := l as Label
				if label.get_line_count() > label.get_visible_line_count() or label.get_global_rect().end.x > c.get_global_rect().end.x + 0.5 \
						or label.get_global_rect().end.y > c.get_global_rect().end.y + 0.5:
					bad.append("%s: '%s' is cut (%d of %d lines, %s in %s)" % [set_[0], label.text, label.get_visible_line_count(),
						label.get_line_count(), label.get_global_rect(), c.get_global_rect()])
				if label.get_theme_font_size("font_size") < int(_Row.META):
					bad.append("%s: '%s' is smaller than %d px" % [set_[0], label.text, int(_Row.META)])
		data[set_[0]] = {"columns": grid.columns, "size": str(size)}
		if grid.size.x > float(_Row.CONTENT_W) + 0.5:
			bad.append("%s: the grid is %s px wide" % [set_[0], grid.size.x])
		holder.remove_child(grid)
		grid.queue_free()
	if int(data["short"]["columns"]) != 3:
		bad.append("short names should fit three columns")
	if int(data["long"]["columns"]) >= 3:
		bad.append("a long name should drop the columns")
	layer.queue_free()
	return _done(bad, "one size per set, long texts whole (%s)" % str(data), data)


func _check_bar() -> Dictionary:
	var phone := _phone()
	var bad: Array[String] = []
	phone.call(&"show_page", &"menu")
	await _wait(0.6)
	var e: Dictionary = _frame().call(&"entry_of", phone)
	if e.is_empty():
		return _fail("the phone has no strip and bar")
	var data := {}
	var top := SCREEN.y
	for id: String in ["back", "home", "search"]:
		var btn := e[id] as Button
		var rect := btn.get_global_rect()
		top = minf(top, rect.position.y)
		data[id] = str(rect)
		if not btn.is_visible_in_tree() or btn.disabled:
			bad.append("%s is not visible or not working" % id)
		if rect.size.x < 40.0 or rect.size.y < 24.0:
			bad.append("%s is too small: %s" % [id, rect.size])
		if not Rect2(Vector2.ZERO, SCREEN).grow(0.5).encloses(rect):
			bad.append("%s is off the screen: %s" % [id, rect])
	var grid := phone.get(&"_apps_box") as Control
	if grid != null and grid.get_global_rect().end.y > top + 0.5:
		bad.append("the app grid reaches under the bar")
	phone.call(&"show_page", &"jobs")
	await _frames(4)
	(e["home"] as Button).pressed.emit()
	await _frames(4)
	if StringName(phone.get(&"_page")) != &"menu":
		bad.append("Home did not go to the app grid")
	return _done(bad, "Back, Home and Search are on the screen; Home goes to the app grid", data)


func _check_search() -> Dictionary:
	var search := _search()
	var phone := _phone()
	var bad: Array[String] = []
	var rows := [{"id": "a", "title": "Bank account", "place": "Economy", "words": "money"},
		{"id": "b", "title": "My account", "place": "", "words": ""}, {"id": "c", "title": "Courier", "place": "Jobs", "words": "cases"}]
	for row: Array in [["acc", ["a", "b"]], ["ban", ["a"]], ["jobs cour", ["c"]], ["cases", ["c"]], ["zzz", []], ["", ["a", "b", "c"]]]:
		var got: Array = (search.call(&"filter", rows, row[0]) as Array).map(func(r: Dictionary) -> String: return r["id"])
		if got != row[1]:
			bad.append("'%s' finds %s, want %s" % [row[0], str(got), str(row[1])])
	if not InputMap.has_action(&"hood_rp_phone_search") or InputMap.action_get_events(&"hood_rp_phone_search").is_empty():
		bad.append("the search key is not bound")
	phone.call(&"show_page", &"menu")
	await _frames(3)
	search.call(&"open_search", phone)
	await _frames(4)
	var data := {}
	if not bool(search.call(&"is_up")):
		return _fail("the search did not open")
	var all: Array = search.call(&"shown_ids")
	data["all"] = all.size()
	if all.is_empty():
		bad.append("the search lists nothing")
	search.call(&"set_query", "jobs")
	await _frames(4)
	var found: Array = search.call(&"shown_ids")
	data["jobs"] = found
	if not found.has("jobs"):
		bad.append("'jobs' does not find Jobs and Skills")
	var view: Dictionary = search.get(&"_up")
	var list := view["list"] as Control
	for child: Node in list.get_children():
		if child is Button and ((child as Control).size.x < 100.0 or (child as Control).get_global_rect().end.x > SCREEN.x + 0.5):
			bad.append("a result is too small or off the screen: %s" % (child as Control).get_global_rect())
	var root := view["root"] as Control
	if not root.is_visible_in_tree() or root.size.y < 100.0:
		bad.append("the search screen has no size")
	search.call(&"back")
	await _frames(2)
	if bool(search.call(&"is_up")) or StringName(phone.get(&"_page")) != &"menu" or not (view["fx"] as Control).visible:
		bad.append("Back did not bring the page back")
	return _done(bad, "%d places to open; filtering, the key and Back work" % all.size(), data)


func _check_police() -> Dictionary:
	var layout := _layout()
	var search := _search()
	var phone := _phone()
	var was := bool(layout.get(&"_police_phone"))
	var bad: Array[String] = []
	var data := {}
	layout.call(&"set_police_phone", true)
	await _frames(4)
	var police := _ids(search.call(&"destinations", phone))
	search.call(&"open_search", phone)
	search.call(&"set_query", "dark web")
	await _frames(3)
	var shown: Array = search.call(&"shown_ids")
	search.call(&"back")
	layout.call(&"set_police_phone", false)
	await _frames(4)
	var citizen := _ids(search.call(&"destinations", phone))
	layout.call(&"set_police_phone", was)
	await _frames(4)
	data = {"police": police.size(), "citizen": citizen.size(), "citizen_darkweb": citizen.has(DARKWEB)}
	if police.is_empty():
		bad.append("a police phone's search lists nothing")
	for row: String in police + shown:
		if row.contains("darkweb") or row.contains("kastel"):
			bad.append("a police phone's search lists %s" % row)
	if net.feature_on("darkweb") and not was and not citizen.has(DARKWEB) and bool(layout.call(&"can_open", phone, DARKWEB)):
		bad.append("a citizen's search misses the Dark web")
	return _done(bad, "a police phone's search never lists the Dark web", data)


func _check_jobs() -> Dictionary:
	if not net.feature_on("job_levels"):
		return _skip("job_levels is off")
	var jobs := _jobs()
	var phone := _phone()
	if jobs == null:
		return _fail("views/jobs_levels.gd is not running")
	var layout := _layout()
	layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	await _frames(3)
	layout.call(&"open_app", phone, "jobs")
	for i in 40:
		if not (jobs.get(&"_levels") as Dictionary).is_empty():
			break
		await _wait(0.2)
	if (jobs.get(&"_levels") as Dictionary).is_empty():
		return _fail("the server sent no job levels")
	jobs.call(&"to_front", phone)   # on duty it opens on the duty job
	await _frames(6)
	var bad: Array[String] = []
	var walked: Array = []
	_look(jobs, phone, "", bad, walked)
	var head := (phone.get(&"_jobs") as Node).get_node_or_null(^"KitHeader") as Control
	if head == null or not head.is_visible_in_tree() or head.size.y < 10.0:
		bad.append("the Jobs app has no header")
	var job := ""
	var locked := 0
	for id: String in (jobs.get(&"_levels") as Dictionary):
		var row: Variant = jobs.get(&"_levels")[id]
		for tier: Variant in ((row as Dictionary).get("tiers", []) if row is Dictionary else []):
			if tier is Dictionary and bool((tier as Dictionary).get("needs_level", false)) and locked == 0:
				job = id
				locked = int((tier as Dictionary).get("level", 0))
		if job == "":
			job = id
	for step: Array in [[&"_go_tab", "skills", "skills"], [&"_go_tab", "jobs", "jobs"], [&"_open_job", job, job]]:
		jobs.call(step[0], step[1])
		await _frames(6)
		_look(jobs, phone, step[2], bad, walked)
	jobs.call(&"_open_about")
	await _frames(6)
	_look(jobs, phone, job + "/about", bad, walked)
	await _back(phone)
	_look(jobs, phone, job, bad, walked)
	if locked > 0:
		jobs.call(&"_open_why", locked)
		await _frames(6)
		_look(jobs, phone, "%s/why%d" % [job, locked], bad, walked)
		await _back(phone)
		_look(jobs, phone, job, bad, walked)
	await _back(phone)
	_look(jobs, phone, "jobs", bad, walked)
	await _back(phone)
	_look(jobs, phone, "", bad, walked)
	if StringName(phone.get(&"_page")) != &"jobs":
		bad.append("Back left the app before its first screen")
	await _back(phone)
	if StringName(phone.get(&"_page")) == &"jobs":
		bad.append("Back on the first screen did not leave the app")
	phone.call(&"show_page", &"menu")
	return _done(bad, "every screen opens, Back goes one at a time", {"walked": walked})


## The screen that shows: is it the one, has it rows, and do they fit?
func _look(jobs: Object, phone: Object, want: String, bad: Array[String], walked: Array) -> void:
	var page := String(jobs.call(&"page"))
	walked.append(page)
	if page != want:
		bad.append("page '%s' shows, want '%s'" % [page, want])
	var rows := 0
	for child: Node in (phone.get(&"_jobs_list") as Node).get_children():
		if not child is Control or child.is_queued_for_deletion() or not (child as Control).is_visible_in_tree():
			continue
		rows += 1
		var c := child as Control
		if c.size.x < 100.0 or c.size.y < 10.0 or c.get_global_rect().end.x > SCREEN.x + 0.5:
			bad.append("'%s': row %s is %s at %s" % [want, c.name, c.size, c.global_position])
	if rows == 0:
		bad.append("'%s' is empty" % want)


func _back(phone: Object) -> void:
	phone.call(&"_back_step")
	await _frames(6)


func _check_courier() -> Dictionary:
	var jobs := _jobs()
	var cases: Variant = Engine.get_meta(&"hood_rp_cases") if Engine.has_meta(&"hood_rp_cases") else null
	if jobs == null or not cases is Object:
		return _fail("views/jobs_levels.gd or views/cases.gd is not running")
	var bad: Array[String] = []
	var kept: Variant = (cases as Object).get(&"_quote")
	var ask := {"ok": true, "uid": "selftest", "name": "Duffel bag", "where": "Midtown", "fee": 240, "why": "", "why_card": "",
		"why_cash": "You need $240 in cash."}
	(cases as Object).set(&"_quote", ask)
	var rows: Array = jobs.call(&"_send_page")
	var words := ""
	for row: Variant in rows:
		words += _words(row) + "\n"
	for want: String in ["Duffel bag", "$240", "Midtown", "by card", "Card", "Cash", "Yes", "No"]:
		if not words.contains(want):
			bad.append("sending a case doesn't say '%s'" % want)
	_free(rows)
	(jobs.get(&"_pay_cash") as Dictionary)["selftest"] = true
	rows = jobs.call(&"_send_page")
	words = ""
	for row: Variant in rows:
		words += _words(row) + "\n"
	if not words.contains("cash in hand") or not words.contains("You need $240") or words.contains("Yes"):
		bad.append("cash you don't have can still be picked, or doesn't say why")
	_free(rows)
	(jobs.get(&"_pay_cash") as Dictionary).erase("selftest")
	ask["why"] = "That case is booked already."
	rows = jobs.call(&"_send_page")
	words = ""
	for row: Variant in rows:
		words += _words(row) + "\n"
	if not words.contains("booked already") or words.contains("Yes"):
		bad.append("a case that can't go still has a Yes")
	_free(rows)
	(cases as Object).set(&"_quote", kept)
	var job := {"id": "selftest", "name": "Duffel bag", "other": "Someone", "fee": 120, "pays": "Asks to pay cash",
		"asks_cash": true, "bond": 300, "bond_why": "", "bonus": 24, "where": "Midtown"}
	var ok: Control = jobs.call(&"_hire_row", cases, job, "selftest")
	words = _words(ok)
	for want: String in ["$120", "Asks to pay cash", "Bond $300", "$24", "Take"]:
		if not words.contains(want):
			bad.append("a hire doesn't say '%s'" % want)
	if not ok is Button:
		bad.append("a hire the courier can cover can't be taken")
	job["bond_why"] = "The bond is $300, your bank has $10."
	var no: Control = jobs.call(&"_hire_row", cases, job, "selftest")
	if no is Button or not _words(no).contains("your bank has $10"):
		bad.append("a bond the courier can't cover can still be taken, or doesn't say why")
	_free([ok, no])
	if net.feature_on("job_depots"):
		var depots: Variant = jobs.get(&"_depots")
		jobs.set(&"_depots", {"on": true, "van_deposit": {"job": "courier", "amount": 250, "held": false, "can_pay": true}})
		rows = jobs.call(&"_deposit_lines", "courier")
		if rows.size() != 1 or not _words(rows[0]).contains("$250"):
			bad.append("the Courier's missions don't show the van deposit")
		_free(rows)
		rows = jobs.call(&"_deposit_lines", "trash")
		if not rows.is_empty():
			bad.append("another job shows the van deposit")
		_free(rows)
		jobs.set(&"_depots", depots)
	rows = jobs.call(&"_skill_page", {"id": "engineering", "name": "Engineering", "job": "scrap", "level": 3, "xp": 0, "next_xp": -1,
		"perks": [{"id": "street_radio", "level": 3, "name": "Street radio", "text": "A radio on your channel.", "held": true}]})
	var all := ""
	for row: Variant in rows:
		all += _words(row) + "\n"
	if not all.contains("Street radio") or not all.contains("A radio on your channel.") or not all.contains("Held"):
		bad.append("a skill's page doesn't show its perks")
	_free(rows)
	return _done(bad, "deposit, card or cash, fee, bond and perks show")


## Careers in Services and its longest names, from made-up state on a scratch screen of the phone's size.
func _check_careers() -> Dictionary:
	var view := _meta(&"hood_rp_careers_view")
	if not net.feature_on("careers"):
		return _skip("careers is off")
	var ui: Variant = _loader_ui(view)
	if view == null or ui == null:
		return _fail("views/careers.gd is not running or has no page")
	var keep := _take(view, [&"_state", &"_c_mode", &"_c_status", &"_job", &"_licence"])
	var licences: Array = []
	var titles := ["Trainee Trash Collector", "Trash Collector", "Senior Trash Collector"]
	for i in 3:
		licences.append({"id": "trash_%d" % (i + 1), "job": "trash", "level": i + 1, "title": titles[i], "price": 400 * (i + 1),
			"base": 400, "mult": 2.0, "job_order": 2, "job_level": 1, "state": ["owned", "available", "locked"][i],
			"reason": ["You hold this licence.", "", "Reach level 2 as Trash Collector first."][i]})
	view.set(&"_state", {"licences": licences, "record": {"tickets": 2}, "felony": false, "points": 1, "scaling": {"on": true},
		"weapons": [{"id": "pistol", "level": 1, "title": "Pistol licence", "line": "legal", "price": 5000, "buys": "pistols",
			"state": "available", "reason": "Lets you buy pistols."}]})
	view.set(&"_c_status", "")
	var layer := CanvasLayer.new()
	var box := _scratch(layer)
	view.call(&"embed", box, ui)
	var entry: Dictionary = (view.get(&"_careers_pages") as Array)[-1]
	var bad: Array[String] = []
	var data := {}
	for step: Array in [["jobs", "", "", "Careers", ["Trainee Trash Collector", "Weapon licences", "Free licence point"]],
			["job", "trash", "", "Trash Collector", titles], ["licence", "trash", "trash_2", "Trash Collector", ["Buy licence ($800)", "Base price"]],
			["licence", "weapons", "pistol", "Pistol licence", ["Buy licence ($5000)", "pistols"]]]:
		view.set(&"_c_mode", step[0])
		view.set(&"_job", step[1])
		view.set(&"_licence", step[2])
		view.call(&"_fill_careers", entry)
		await _frames(4)
		data["%s %s" % [step[0], step[2]]] = _look_at(entry, step[3], step[4], bad)
	layer.free()
	_give(view, keep)
	view.call(&"_refresh")
	return _done(bad, "the jobs, the licences and both licence pages fit, names whole", data)


## The police Records on the same scratch screen: search, a record, each part of it, the reasons and the last step.
func _check_records() -> Dictionary:
	var view := _meta(&"hood_rp_careers_view")
	if not net.feature_on("careers"):
		return _skip("careers is off")
	var ui: Variant = _loader_ui(view)
	if view == null or ui == null:
		return _fail("views/careers.gd is not running or has no page")
	var keep := _take(view, [&"_records_on", &"_r_mode", &"_r_status", &"_query", &"_results", &"_record", &"_part", &"_reason",
		&"_revoke_job"])
	view.set(&"_records_on", true)
	view.set(&"_r_status", "")
	view.set(&"_query", "")
	view.set(&"_results", [{"name": "Maximiliana Featherstonehaugh", "number": "HC12345678", "near": true, "distance": 4}])
	view.set(&"_record", {"card": {"first": "Maximiliana", "last": "Featherstonehaugh", "number": "HC12345678", "born": "1990-01-01",
			"nationality": "Brookhatten", "height": 180}, "online": true, "tickets": 1, "arrests": 0,
		"warrants": [{"text": LONG, "by": "Officer Test"}], "felonies": [{"text": "Store robbery", "amount": 500, "by": "Officer Test"}],
		"licences": [{"title": "Senior Trash Collector", "state": "revoked", "revoked_until": 1800000000, "revoked_by": "Officer Test"}],
		"guns": [{"name": "Pistol", "serial": 123456}],
		"history": [{"at": 1790000000, "kind": "ticket", "text": "Speeding", "amount": 100, "by": "Officer Test", "cleared": true}],
		"revoke": {"can": true, "why": "", "jobs": ["trash"], "days": 7}})
	var layer := CanvasLayer.new()
	var box := _scratch(layer)
	view.call(&"_build_records", box, ui)
	var entry: Dictionary = (view.get(&"_records_pages") as Array)[-1]
	var bad: Array[String] = []
	var data := {}
	var who := "Maximiliana Featherstonehaugh"
	for step: Array in [["search", "", "Records", [who, "HC 1234 5678", "4 m away"]],
			["record", "", who, ["Warrants", LONG, "Felonies", "Licences", "Registered guns", "Latest"]],
			["part", "felonies", "Felonies", ["Store robbery", "$500"]],
			["part", "licences", "Licences", ["Senior Trash Collector", "Revoked", "Revoke Trash Collector licences"]],
			["part", "guns", "Registered guns", ["Serial 123456"]], ["part", "history", "Latest", ["Speeding", "Ticket", "cleared"]],
			["revoke", "licences", "Revoke licences", ["Heist", "Cancel"]],
			["confirm", "licences", "Revoke licences", ["Store robbery", "7 days", "Revoke", "Cancel"]]]:
		view.set(&"_revoke_job", "trash")
		view.set(&"_reason", "Store robbery" if step[0] == "confirm" else "")
		view.set(&"_r_mode", step[0])
		view.set(&"_part", step[1])
		view.call(&"_fill_records", entry)
		await _frames(4)
		data["%s %s" % [step[0], step[1]]] = _look_at(entry, step[2], step[3], bad)
		var field := entry["field"] as Control
		if field.is_visible_in_tree() != (step[0] in ["search", "revoke"]):
			bad.append("%s: the box to type in is %s" % [step[0], "shown" if field.is_visible_in_tree() else "missing"])
	layer.free()
	_give(view, keep)
	view.call(&"_refresh")
	return _done(bad, "the search, a record with its parts and the revoke fit", data)


## Made-up job answers on the Jobs pages: the free first van, a kept and a paused shift, the extras, the Trash Collector's
## own van. Nothing is pressed.
func _check_job_rows() -> Dictionary:
	var jobs := _jobs()
	if jobs == null or not net.feature_on("job_levels"):
		return _skip("job_levels is off, or views/jobs_levels.gd is not running")
	var keep := _take(jobs, [&"_levels", &"_stints", &"_depots"])
	var bad: Array[String] = []
	var data := {}
	var layer := CanvasLayer.new()
	var box := _scratch(layer)
	var sets := {}
	if net.feature_on("job_depots"):
		for step: Array in [["free", true, false, ["Free", "Your first Courier Run is free", "$250"]],
				["free out", false, true, ["Free", "next one needs $250"]]]:
			jobs.set(&"_depots", {"on": true, "van_deposit": {"job": "courier", "amount": 250, "held": false, "can_pay": true,
				"first_free": step[1], "first_out": step[2]}})
			sets[step[0]] = [jobs.call(&"_deposit_lines", "courier"), step[3]]
	var own := {"what": "van", "line": "Needs a Courier licence too", "models": {}, "ok": false}
	jobs.set(&"_depots", {"on": true, "own_from": 2, "own": {"trash": own}, "choices": {}})
	sets["own van locked"] = [jobs.call(&"_vehicle_rows", "trash", {"noun": "van"}, 2), ["Your own van", "Needs a Courier licence too", "Locked"]]
	own["ok"] = true
	sets["own van"] = [jobs.call(&"_vehicle_rows", "trash", {"noun": "van"}, 2), ["Your own van", "Use"]]
	for paused: bool in [false, true]:
		jobs.set(&"_levels", {"trash": {"xp": 140, "stint": {"started": 1, "xp": 40, "duty": true, "paused": paused, "seconds": 3900}}})
		jobs.call(&"_take_stints")
		if ((jobs.get(&"_levels") as Dictionary)["trash"] as Dictionary).has("stint"):
			bad.append("the shift's clock stays in the levels: the page would redraw at every answer")
		sets["paused" if paused else "shift"] = [jobs.call(&"_performance", null, "trash", {"level": 2, "title": "Trash Collector",
			"xp": 140, "next_xp": 250, "next_title": "Senior Trash Collector", "done": 4}, 2),
			["Paused shift" if paused else "This shift", "1 h 5 min, +40 XP"]]
	sets["extras"] = [jobs.call(&"_why_page", null, "trash", {"level": 2, "title": "Trash Collector", "needs_level": true,
		"extras": "Luck adds $0 to $46 to the pay"}), ["Extras", "Luck adds $0 to $46 to the pay"]]
	for what: String in sets:
		var words := ""
		for row: Variant in sets[what][0]:
			words += _words(row) + "\n"
			box.add_child(row as Node)
		await _frames(4)
		for want: String in sets[what][1]:
			if not words.contains(want):
				bad.append("%s doesn't say '%s'" % [what, want])
		_fits(what, sets[what][0], bad)
		data[what] = words.strip_edges()
		_free(sets[what][0])
	layer.free()
	_give(jobs, keep)
	return _done(bad, "the free first van, the shift, the extras and the own van show", data)


## The glyphs of Jobs and Skills: the table behind them, then the first screen and both lists from made-up levels, on a
## column as wide as the kit's, so anything wider shows. Nothing is pressed.
func _check_icons() -> Dictionary:
	var jobs := _jobs()
	if jobs == null:
		return _fail("views/jobs_levels.gd is not running")
	var bad: Array[String] = []
	var data := {}
	var looks: Dictionary = (jobs.get_script() as Script).get_script_constant_map().get("LOOKS", {})
	var of_glyph := {}
	for id: String in looks:
		var one: Dictionary = jobs.call(&"look", id)
		var glyph := StringName(one["glyph"])
		data[id] = String(glyph)
		if not HubTile.has_glyph(glyph):
			bad.append("%s has no glyph the game can draw ('%s')" % [id, glyph])
		if of_glyph.has(glyph):
			bad.append("%s and %s share the glyph %s" % [id, of_glyph[glyph], glyph])
		of_glyph[glyph] = id
		if String(one["code"]).length() != 2 or String(one["name"]) == "":
			bad.append("%s has no letters or no name" % id)
	if looks.size() != 12:
		bad.append("%d jobs and skills have a look, want 12 (five jobs, seven skills)" % looks.size())
	for src: Dictionary in CompassCatalog.all_sources():
		var pin := String(src.get("id", ""))
		if pin.begins_with("hood_rp_depot_") and String(src.get("glyph", "")) != String(data.get(pin.trim_prefix("hood_rp_depot_"), "")):
			bad.append("the map pin %s has another glyph than its job" % pin)
	var keep := _take(jobs, [&"_levels", &"_skills", &"_grid", &"_trash", &"_stints"])
	var levels := {}
	var skills: Array = []
	var long := ["Strassenbeleuchtung und Instandhaltung", "Scavenging", "Lockwork", "Driving", "Logistics"]
	var of_job := {"scrap": "engineering", "trash": "scavenging", "locksmith": "lockwork", "taxi": "driving", "courier": "logistics"}
	var i := 0
	for row: Array in [["scrap", 3, 1800, -1], ["trash", 0, 0, 1], ["locksmith", 2, 620, 1500], ["taxi", 1, 480, 500], ["courier", 1, 30, 500]]:
		levels[row[0]] = {"level": row[1], "xp": row[2], "next_xp": row[3], "title": "Senior Trash Collector",
			"next_title": "Senior Trash Collector", "tiers": [{"level": 1, "cooldown_until": float(jobs.call(&"_now")) + 4000.0}]}
		skills.append({"id": of_job[row[0]], "name": long[i], "job": row[0], "level": row[1], "xp": row[2], "next_xp": row[3]})
		i += 1
	jobs.set(&"_levels", levels)
	jobs.set(&"_skills", skills)
	jobs.set(&"_grid", {})
	jobs.set(&"_trash", {})
	var layer := CanvasLayer.new()
	var box := _scratch(layer)
	var head: Control = _Row.header("Jobs and Skills")
	box.add_child(head)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(float(_Row.CONTENT_W), 0)
	col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_theme_constant_override("separation", int(_Row.ROW_GAP))
	box.add_child(col)
	var now := float(jobs.call(&"_now"))
	for screen: Array in [["front", jobs.call(&"_front")], ["jobs", jobs.call(&"_job_list", _phone(), now)], ["skills", jobs.call(&"_skill_list")]]:
		var rows: Array = screen[1]
		for row: Variant in rows:
			col.add_child(row as Node)
		await _frames(4)
		_fits(screen[0], rows, bad)
		data[screen[0]] = str(col.size)
		if col.size.x > float(_Row.CONTENT_W) + 0.5:
			bad.append("%s is %s px wide, its column has %s" % [screen[0], col.size.x, _Row.CONTENT_W])
		if screen[0] == "front":
			_look_blocks(rows[0], bad)
			if head.size.y + col.size.y + float(_Row.GAP) * 2.0 > 362.0:
				bad.append("the first screen is %s px tall and has to scroll" % (head.size.y + col.size.y))
		for btn: Variant in rows:
			if not btn is Button:
				continue
			var what := "%s, %s" % [screen[0], (btn as Node).get_meta(&"rp_id", "?")]
			_glyph_in(btn, what, bad)
			var fill := (btn as Node).find_child("BarFill", true, false) as Control
			if fill == null or fill.size.x > (fill.get_parent() as Control).size.x + 0.5 or (fill.get_parent() as Control).size.y < 2.0:
				bad.append("%s has no progress bar, or it runs over" % what)
		if screen[0] != "front" and rows.filter(func(r: Variant) -> bool: return r is Button).size() != 5:
			bad.append("%s does not have five rows" % screen[0])
		_free(rows)
	for title: String in ["Taxi Driver", LONG]:   # a page's glyph beside its name
		_Row.set_header(head, title, &"taxi", Color.WHITE)
		await _frames(3)
		var glyph := head.get_node_or_null(^"Pad/Title/Glyph") as Control
		if glyph == null or glyph.size.x < 20.0 or glyph.get_global_rect().position.x < 0.0 \
				or (head.get_node(^"Pad/Title") as Control).get_global_rect().end.x > SCREEN.x + 0.5:
			bad.append("the header of '%s' has no glyph on the screen" % title)
	_Row.set_header(head, "Jobs")
	if head.get_node_or_null(^"Pad/Title/Glyph") != null:
		bad.append("a list's header keeps the last page's glyph")
	var many: Array = []
	for n in 5:
		many.append({"id": "C%d" % n, "glyph": &"taxi", "text": "Fahrerin 3", "colour": Color.WHITE})
	var wide: Button = _Row.board(LONG, many, func() -> void: pass)   # longer letters: fewer a line, never cut
	col.add_child(wide)
	await _frames(4)
	if (wide.find_child("Cells", true, false) as GridContainer).columns >= 5 or col.size.x > float(_Row.CONTENT_W) + 0.5:
		bad.append("long letters in a block don't drop its columns")
	_fits("a block with long letters", [wide], bad)
	_inside(wide, "a block with long letters", bad)
	layer.free()
	_give(jobs, keep)
	return _done(bad, "ten glyphs, all different, on every block, row and page, and everything fits", data)


## The first screen's two blocks: five things each, of one size, under each other, each a glyph over its letters.
func _look_blocks(blocks: Node, bad: Array[String]) -> void:
	var first: Array = []
	for id: String in ["Jobs", "Skills"]:
		var btn := blocks.get_node_or_null(NodePath(id)) as Button
		if btn == null:
			bad.append("the first screen has no block %s" % id)
			continue
		_inside(btn, id, bad)
		var cells := btn.find_child("Cells", true, false)
		if cells == null or cells.get_child_count() != 5:
			bad.append("%s does not show five things" % id)
			continue
		for n in 5:
			var cell := cells.get_child(n) as Control
			_glyph_in(cell, "%s, %s" % [id, cell.name], bad)
			var rect := cell.get_global_rect()
			if id == "Jobs":
				first.append(rect)
			elif first.size() > n and (absf((first[n] as Rect2).position.x - rect.position.x) > 1.01 \
					or (first[n] as Rect2).size.distance_to(rect.size) > 1.5):
				bad.append("%s does not line up with the job above it" % cell.name)
		var glyph := btn.find_child("Glyph", true, false) as Control
		var ink: Variant = glyph.get(&"ink") if glyph != null else null
		btn.mouse_entered.emit()
		if glyph != null and glyph.get(&"ink") != Color.BLACK:
			bad.append("%s: the glyphs stay light on the white button" % id)
		btn.mouse_exited.emit()
		if glyph != null and glyph.get(&"ink") != ink:
			bad.append("%s: the glyphs don't get their colour back" % id)


func _glyph_in(c: Node, what: String, bad: Array[String]) -> void:
	var glyph := c.find_child("Glyph", true, false) as Control
	if glyph == null or not glyph.is_visible_in_tree() or glyph.size.x < 20.0 or glyph.size.y < 20.0:
		bad.append("%s has no glyph" % what)
	elif not (c as Control).get_global_rect().grow(0.5).encloses(glyph.get_global_rect()):
		bad.append("%s: the glyph hangs out at %s" % [what, glyph.get_global_rect()])


## Every text of a button lies inside it.
func _inside(btn: Button, what: String, bad: Array[String]) -> void:
	for l: Node in btn.find_children("*", "Label", true, false):
		if not btn.get_global_rect().grow(0.5).encloses((l as Label).get_global_rect()):
			bad.append("%s: '%s' hangs out of its button" % [what, (l as Label).text])


## A screen of the phone's size, drawn over the game for a moment.
func _scratch(layer: CanvasLayer) -> VBoxContainer:
	add_child(layer)
	var box := VBoxContainer.new()
	layer.add_child(box)
	box.size = Vector2(SCREEN.x, 362)
	return box


## The loader's page kit, from a page careers.gd already has.
func _loader_ui(view: Object) -> Variant:
	if view == null:
		return null
	for list: StringName in [&"_records_pages", &"_careers_pages"]:
		for entry: Dictionary in view.get(list):
			if is_instance_valid(entry["page"]):
				return entry["ui"]
	return null


func _take(view: Object, names: Array) -> Dictionary:
	var out := {}
	for n: StringName in names:
		out[n] = view.get(n)
	return out


func _give(view: Object, kept: Dictionary) -> void:
	for n: StringName in kept:
		view.set(n, kept[n])


## A filled careers.gd page: its header, the texts it must say, and whether everything fits. How many rows it has.
func _look_at(entry: Dictionary, title: String, wants: Array, bad: Array[String]) -> int:
	var head := (entry["head"] as Node).get_node(^"Pad/Title") as Label
	if head.text != title or not head.is_visible_in_tree():
		bad.append("the header says '%s', want '%s'" % [head.text, title])
	var list := entry["list"] as Control
	var words := _words(list)
	for want: String in wants:
		if not words.contains(want):
			bad.append("'%s' doesn't say '%s'" % [title, want])
	if not list.is_visible_in_tree() or list.get_child_count() == 0:
		bad.append("'%s' is empty" % title)
	_fits(title, list.get_children(), bad)
	return list.get_child_count()


## Every row is visible, has a size, is inside the screen's width and cuts no text.
func _fits(what: String, rows: Array, bad: Array[String]) -> void:
	for row: Variant in rows:
		var c := row as Control
		if not c.is_visible_in_tree() or c.size.x < 100.0 or c.size.y < 10.0 or c.get_global_rect().end.x > SCREEN.x + 0.5:
			bad.append("%s: %s is %s at %s" % [what, c.name, c.size, c.global_position])
		var labels: Array = c.find_children("*", "Label", true, false)
		if c is Label:
			labels.append(c)
		for l: Label in labels:
			if l.is_visible_in_tree() and l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.get_line_count() > l.get_visible_line_count():
				bad.append("%s: '%s' is cut" % [what, l.text])


# ------------------------------------------------------------------ helpers

## Every text in a row.
func _words(row: Variant) -> String:
	var out := PackedStringArray()
	if row is Label:
		out.append((row as Label).text)
	if row is Node:
		for l: Node in (row as Node).find_children("*", "Label", true, false):
			out.append((l as Label).text)
	return "\n".join(out)


func _free(rows: Array) -> void:
	for row: Variant in rows:
		if row is Node:
			(row as Node).free()


func _ids(rows: Array) -> Array:
	return rows.map(func(r: Dictionary) -> String: return String(r["id"]))


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _phone() -> Object:
	return UIManager.find_window(&"phone") if UIManager != null else null


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _frame() -> Object:
	return _meta(&"hood_rp_phone_frame")


func _search() -> Object:
	return _meta(&"hood_rp_phone_search")


func _layout() -> Object:
	return _meta(&"hood_rp_phone")


func _jobs() -> Object:
	return _meta(&"hood_rp_jobs")


func _done(bad: Array[String], detail: String, data: Variant = {}) -> Dictionary:
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)), data)
	return _pass(detail, data)


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
