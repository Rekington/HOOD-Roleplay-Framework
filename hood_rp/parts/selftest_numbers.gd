extends Node
## Tester checks for the line graphs (J89: views/phone_chart.gd, server modules/number_history.gd), run by
## parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Inert for players: it only answers run_check() in a
## game started with --hood-rp-selftest.
##
##   numbers_chart_states  a made up graph, phone wide: 0 points and 1 point read "No history yet", many draw a line
##                         with high, low and change, flat ones a line and "No change"; the same line again paints
##                         nothing
##   numbers_periods       1D, 3D, 7D and ALL by their buttons: each cuts the right points
##   numbers_engine        the server's own checks on scratch data (limits, saving, refused keys)
##   numbers_answer        numbers_get answers the vault, a price and an XP line, refuses what it doesn't know
##   numbers_phone         on the open phone: Transaction history, a company, a job with XP, Statistics: the graph is there, shown,
##                         inside the screen's width, and its four buttons can be pressed
##   numbers_kastel        the same downstairs: a coin, its supply, a KASTEL company (needs run_tester.py)
##   numbers_window        the bank clerk's company window: the graph, and an update keeps the scroll and a typed box
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["numbers_chart_states", "numbers_periods", "numbers_engine", "numbers_answer", "numbers_phone",
	"numbers_kastel", "numbers_window"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WIDTH := 280.0
const WAIT := 8.0
const COMPANY := "outspeak"
const EX_COMPANY := "shs"   # F10.3: with `exchanges` on, Scrap Hill Salvage in its place
const KASTEL_PAGES := [["coin", "coin:"], ["supply", "supply:"], ["company", "kco:"]]   # screen, its graph's key

var hood
var net: Node
var _on := false
var _answers: Array = []
var _engine: Array = []


## The company whose graph is looked at: OUT-SPEAK, or with `exchanges` on Scrap Hill Salvage.
func _co() -> String:
	return EX_COMPANY if net.feature_on("exchanges") else COMPANY


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("numbers", func(data: Variant) -> void: _answers.append(data))
	net.on("numbers_selftest_result", func(data: Variant) -> void: _engine.append(data))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _result("skip", "not a selftest run")
	if _charts() == null:
		return _result("fail", "views/phone_chart.gd is not loaded (no hood_rp_charts meta)")
	match check:
		"numbers_chart_states":
			return await _check_states()
		"numbers_periods":
			return await _check_periods()
		"numbers_engine":
			return await _check_engine()
		"numbers_answer":
			return await _check_answer()
		"numbers_phone":
			return await _check_phone()
		"numbers_kastel":
			return await _check_kastel()
		"numbers_window":
			return await _check_window()
	return _result("fail", "no check named %s" % check)


# ------------------------------------------------------------------ the piece

## A graph of made up points in a phone wide box on the screen. {box, chart}.
func _scratch(key: String, opts: Dictionary) -> Dictionary:
	var layer := CanvasLayer.new()
	var box := VBoxContainer.new()
	box.size = Vector2(WIDTH, 300.0)
	box.position = Vector2(20.0, 20.0)
	layer.add_child(box)
	add_child(layer)
	var chart: Control = _charts().call(&"chart", key, opts)
	box.add_child(chart)
	return {"layer": layer, "chart": chart}


func _line(points: Array, now: float, step := false) -> Dictionary:
	return {"ok": true, "now": now, "day1": 0, "step": step, "points": points}


func _check_states() -> Dictionary:
	var charts := _charts()
	var was := String(charts.call(&"period"))
	charts.call(&"set_period", "ALL")
	var problems: Array = []
	var data := {}
	var made := _scratch("test:states", {"title": "TEST", "unit": "money"})
	var chart: Control = made["chart"]
	var many: Array = []
	for i in 30:
		many.append_array([i, 100 + i * 10])
	for state: Array in [["none", [], "No history yet"], ["one", [4, 500], "No history yet"], ["many", many, ""],
			["flat", [1, 50, 2, 50, 3, 50], ""]]:
		var points: Array = state[1]
		charts.call(&"feed", "test:states", _line(points, 30.0))
		await _frames(3)
		var now: Dictionary = charts.call(&"state_of", chart)
		data[state[0]] = now
		if String(now.get("message", "?")) != hood.t(String(state[2])):
			problems.append("%s reads \"%s\"" % [state[0], now.get("message", "?")])
		var drawn := int(now.get("points", 0))
		if (String(state[2]) == "") != (drawn >= 2):
			problems.append("%s draws %d points" % [state[0], drawn])
	charts.call(&"feed", "test:states", {"ok": false})
	await _frames(3)
	var failed: Dictionary = charts.call(&"state_of", chart)
	if String(failed.get("message", "")) != hood.t("Information unavailable.") or int(failed.get("points", 0)) != 0:
		problems.append("a refused line reads \"%s\"" % failed.get("message", ""))
	charts.call(&"feed", "test:states", _line([1, 50, 2, 50, 3, 50], 30.0))
	await _frames(3)
	data["flat"] = charts.call(&"state_of", chart)
	var flat: Dictionary = data["flat"]
	if not String(flat.get("note", "")).begins_with(hood.t("No change")):
		problems.append("flat says \"%s\"" % flat.get("note", ""))
	var line: Dictionary = data["many"]
	if not String(line.get("high", "")).contains("390") or not String(line.get("low", "")).contains("100"):
		problems.append("many: high \"%s\", low \"%s\", want 390 and 100" % [line.get("high"), line.get("low")])
	if not String(line.get("note", "")).begins_with("+") or not String(line.get("note", "")).contains("290.0%"):
		problems.append("many: the change reads \"%s\"" % line.get("note", ""))
	charts.call(&"feed", "test:states", _line([1, 50, 2, 50, 3, 50], 30.0))
	var again: Dictionary = charts.call(&"state_of", chart)
	if int(again.get("paints", -1)) != int(flat.get("paints", -2)):
		problems.append("the same line was painted again")
	problems.append_array(_shown_problems("the made up graph", chart, WIDTH))
	(made["layer"] as Node).queue_free()
	charts.call(&"set_period", was)
	return _verdict(problems, "no points and one point say so, many and flat draw, the same line paints nothing", data)


func _check_periods() -> Dictionary:
	var charts := _charts()
	var was := String(charts.call(&"period"))
	var made := _scratch("test:periods", {"title": "TEST", "unit": "count"})
	var chart: Control = made["chart"]
	var points: Array = []
	for day in range(1, 21):
		points.append_array([day, day * 10])
	charts.call(&"feed", "test:periods", _line(points, 20.0))
	await _frames(2)
	var problems: Array = []
	var data := {}
	var want := {"1D": [2, "190"], "3D": [4, "170"], "7D": [8, "130"], "ALL": [20, "10"]}
	for p: String in want:
		var button := _period_button(chart, p)
		if button == null:
			problems.append("no %s button" % p)
			continue
		button.pressed.emit()
		await _frames(2)
		var now: Dictionary = charts.call(&"state_of", chart)
		data[p] = now
		if String(charts.call(&"period")) != p:
			problems.append("the %s button left the period on %s" % [p, charts.call(&"period")])
		if int(now.get("points", 0)) != int(want[p][0]) or not String(now.get("low", "")).ends_with(" " + String(want[p][1])):
			problems.append("%s draws %d points, %s" % [p, int(now.get("points", 0)), now.get("low", "")])
	# a number that stood still before the period starts at what it was, and runs to now
	var cut: Array = charts.call(&"window", [2.0, 5, 18.5, 9], 20.0, 3.0, true)
	if cut != [17.0, 5.0, 18.5, 9.0, 20.0, 9.0]:
		problems.append("3 days of a still number: %s" % str(cut))
	(made["layer"] as Node).queue_free()
	charts.call(&"set_period", was)
	return _verdict(problems, "1D, 3D, 7D and ALL cut the right days", data)


# ------------------------------------------------------------------ the server

func _check_engine() -> Dictionary:
	_engine.clear()
	net.request("numbers_selftest", {})
	if not await _until(func() -> bool: return not _engine.is_empty()):
		return _result("fail", "no numbers_selftest_result within %.0f s" % WAIT)
	var answer: Dictionary = _engine[-1] if _engine[-1] is Dictionary else {}
	var problems: Array = []
	var results: Array = answer.get("results", [])
	for r: Variant in results:
		if r is Dictionary and not bool((r as Dictionary).get("ok", false)):
			problems.append("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")])
	if results.is_empty() or (problems.is_empty() and not bool(answer.get("ok", false))):
		problems.append("the server sent no results")
	return _verdict(problems, "%d server checks passed" % results.size(), answer)


func _check_answer() -> Dictionary:
	var keys: Array = ["vault", "co:" + _co(), "xp:courier", "stat:money_earned", "nothing", "stat:felonies"]
	var lines := {}
	for attempt in 3:   # the graphs on screen may have just asked: the server takes one request per 0.4 s
		_answers.clear()
		await get_tree().create_timer(0.6).timeout
		net.request("numbers_get", {"keys": keys})
		if await _until(func() -> bool: return _with_key("nothing") != {}, 2.0):
			lines = _with_key("nothing")
			break
	if lines.is_empty():
		return _result("fail", "numbers_get was not answered")
	var problems: Array = []
	for pair: Array in [["vault", ""], ["co:" + _co(), "stocks"], ["xp:courier", "job_levels"],
			["stat:money_earned", "statistics"]]:
		var line: Dictionary = lines.get(pair[0], {})
		var on: bool = String(pair[1]) == "" or bool(net.feature_on(pair[1]))
		if bool(line.get("ok", false)) != on:
			problems.append("%s: ok %s while it is %s" % [pair[0], line.get("ok"), "on" if on else "off"])
		if (line.get("points", []) as Array).size() > 120:
			problems.append("%s sent more than 60 points" % pair[0])
	for bad: String in ["nothing", "stat:felonies"]:
		if bool((lines.get(bad, {}) as Dictionary).get("ok", true)):
			problems.append("\"%s\" was answered" % bad)
	return _verdict(problems, "vault, price, XP and statistics lines came, unknown keys were refused", lines)


func _with_key(key: String) -> Dictionary:
	for a: Variant in _answers:
		if a is Dictionary and (a as Dictionary).get("lines") is Dictionary and (a["lines"] as Dictionary).has(key):
			return a["lines"]
	return {}


# ------------------------------------------------------------------ the screens

func _check_phone() -> Dictionary:
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if phone == null or layout == null:
		return _result("fail", "no built phone or phone layout")
	var opened := not bool(phone.get(&"is_open"))
	if opened:
		UIManager.open(&"phone")
	await get_tree().create_timer(0.6).timeout
	var problems: Array = []
	var seen: Array = []
	var bank: Object = _piece("bank_app")
	layout.call(&"open_app", phone, "hood_rp_economy")
	await _frames(3)
	bank.call(&"_go", "history")
	await _screen("Transaction history", "vault", seen, problems)
	if net.feature_on("stocks"):
		bank.call(&"_go", "stocks")
		await _until(func() -> bool: return bool((bank.call(&"stocks_info")["state"] as Dictionary).get("ok", false)))
		bank.call(&"_open_stock", _co())
		await _screen("Stock market, a company", "co:" + _co(), seen, problems)
	phone.call(&"show_page", &"menu")
	if net.feature_on("statistics"):
		var services: Object = _piece("stats")
		layout.call(&"open_app", phone, "hood_rp_stats")
		await _frames(3)
		services.call(&"_show", "numbers")
		for stat: String in ["money_earned", "money_spent", "jobs_done"]:
			await _screen("Statistics, " + stat, "stat:" + stat, seen, problems)
		phone.call(&"show_page", &"menu")
	var jobs: Object = Engine.get_meta(&"hood_rp_jobs") if Engine.has_meta(&"hood_rp_jobs") else null
	var job := ""
	var levels: Variant = jobs.get(&"_levels") if jobs != null else null
	if levels is Dictionary:
		for id: Variant in levels:
			if levels[id] is Dictionary and int((levels[id] as Dictionary).get("xp", 0)) > 0:
				job = String(id)
	if job != "":
		jobs.call(&"open_page", job)
		await _screen("Jobs, " + job, "xp:" + job, seen, problems)
		jobs.call(&"_open_job", "")
	else:
		seen.append("no job page: this character has no job XP yet")
	phone.call(&"show_page", &"menu")
	if opened:
		UIManager.close(&"phone")
	return _verdict(problems, "graphs drawn on: " + ", ".join(PackedStringArray(seen)), {"seen": seen})


func _check_kastel() -> Dictionary:
	var app: Object = Engine.get_meta(&"hood_rp_darkweb") if Engine.has_meta(&"hood_rp_darkweb") else null
	var helper: Object = _piece("selftest_kastelapp")
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if app == null or helper == null or phone == null or layout == null:
		return _result("fail", "no Dark web view, built phone, phone layout or parts/selftest_kastelapp.gd")
	if bool(helper.call(&"_police_phone")):
		return _result("skip", "a police phone has no KASTEL Network")
	if not net.feature_on("crypto") or not net.feature_on("stocks"):
		return _result("skip", "needs crypto and stocks on")
	if not bool(await helper.call(&"_down")):
		return _result("skip", "needs run_tester.py to place the tester downstairs")
	await _until(func() -> bool: return bool(app.call(&"kastel")))
	var opened := not bool(phone.get(&"is_open"))
	if opened:
		UIManager.open(&"phone")
	await get_tree().create_timer(0.6).timeout
	var problems: Array = []
	var seen: Array = []
	layout.call(&"open_app", phone, "hood_rp_darkweb")
	await _frames(3)
	app.call(&"open_kastel", "crypto")
	await _until(func() -> bool: return bool((app.get(&"_crypto") as Dictionary).get("ok", false)))
	app.call(&"open_kastel", "stocks")
	await _until(func() -> bool: return bool((app.get(&"_ks") as Dictionary).get("ok", false)))
	for page: Array in KASTEL_PAGES:
		var id := ""
		if page[0] == "company":
			id = _first_id(app.get(&"_ks"), "companies")
		elif page[0] == "coin":
			id = _first_id(app.get(&"_crypto"), "coins")
		if page[0] == "supply":
			app.call(&"open_kastel", "supply", "", "", "coin")
			id = String(app.get(&"_coin"))
			await _screen("KASTEL, network", "network:" + id, seen, problems)
		else:
			app.call(&"open_kastel", String(page[0]), id)
		await _screen("KASTEL, " + String(page[0]), String(page[1]) + id, seen, problems)
	phone.call(&"show_page", &"menu")
	if opened:
		UIManager.close(&"phone")
	await helper.call(&"_up")
	return _verdict(problems, "graphs drawn on: " + ", ".join(PackedStringArray(seen)), {"seen": seen})


func _first_id(state: Variant, list: String) -> String:
	if state is Dictionary and (state as Dictionary).get(list) is Array:
		for row: Variant in (state as Dictionary)[list]:
			if row is Dictionary:
				return String((row as Dictionary).get("id", ""))
	return ""


func _check_window() -> Dictionary:
	if not net.feature_on("stocks"):
		return _result("skip", "stocks is off")
	var view: Object = Engine.get_meta(&"hood_rp_shares") if Engine.has_meta(&"hood_rp_shares") else null
	if view == null:
		return _result("fail", "views/shares.gd is not loaded")
	await get_tree().create_timer(1.0).timeout
	view.call(&"ask_open")
	if not await _until(func() -> bool: return bool(view.call(&"_is_open"))):
		return _result("fail", "the Stocks and Shares window did not open")
	view.call(&"open_company", _co())
	await get_tree().create_timer(0.8).timeout
	var problems: Array = []
	var chart := _chart_on_screen("co:" + _co())
	if chart == null:
		problems.append("no graph on the company page")
	else:
		problems.append_array(_shown_problems("the company window", chart, 0.0))
	# An update of the window: the scroll stays, and so does a box being typed in (a made up box page, no trade sent).
	var scroll: ScrollContainer = view.get(&"_scroll")
	scroll.scroll_vertical = 60
	await _frames(2)
	var at := scroll.scroll_vertical
	var boxes: Array = scroll.find_children("*", "LineEdit", true, false)
	var typed := ""
	if not boxes.is_empty():
		(boxes[0] as LineEdit).grab_focus()
		typed = (boxes[0] as LineEdit).placeholder_text
		at = scroll.scroll_vertical
	view.call(&"_refresh")
	await _frames(4)
	var after: ScrollContainer = view.get(&"_scroll")
	if absi(after.scroll_vertical - at) > 2:
		problems.append("an update moved the scroll from %d to %d" % [at, after.scroll_vertical])
	if typed != "":
		var kept := false
		for n: Node in after.find_children("*", "LineEdit", true, false):
			if (n as LineEdit).has_focus() and (n as LineEdit).placeholder_text == typed:
				kept = true
		if not kept:
			problems.append("an update took the typing out of \"%s\"" % typed)
	view.call(&"open_company", "")
	hood.ui.close(&"hood_rp_shares")
	return _verdict(problems, "the graph shows and an update keeps the scroll%s" % (" and the box being typed in"
		if typed != "" else " (no box away from the counter)"), {"scroll": at})


# ------------------------------------------------------------------ looking at a graph

## Wait for the graph of `key` on the screen that is open and judge it.
func _screen(what: String, key: String, seen: Array, problems: Array) -> void:
	if not await _until(func() -> bool: return _chart_on_screen(key) != null, 5.0):
		problems.append("%s: no graph of %s" % [what, key])
		return
	await get_tree().create_timer(1.6).timeout   # its line, and the page's own answers
	var chart := _chart_on_screen(key)
	if chart == null:
		problems.append("%s: the graph went away" % what)
		return
	var scroll := _scroll_of(chart)
	if scroll != null:
		scroll.ensure_control_visible(chart)
		await _frames(2)
		chart = _chart_on_screen(key)
		if chart == null:
			problems.append("%s: the graph went away" % what)
			return
		scroll = _scroll_of(chart)
	problems.append_array(_shown_problems(what, chart, scroll.size.x if scroll != null else 0.0))
	if scroll != null and not scroll.get_global_rect().intersects(chart.get_global_rect()):
		problems.append("%s: the graph is off the screen" % what)
	var now: Dictionary = _charts().call(&"state_of", chart)
	seen.append("%s (%d points%s)" % [what, int(now.get("points", 0)),
		", " + String(now["message"]) if String(now.get("message", "")) != "" else ""])


## The newest graph of `key` that is visible, as chart() gave it.
func _chart_on_screen(key: String) -> Control:
	var found: Control = null
	for c: Dictionary in _charts().get(&"_charts"):
		if String(c["key"]) == key and is_instance_valid(c["root"]) and (c["root"] as Control).is_visible_in_tree():
			found = (c["root"] as Node).get_parent() as Control
	return found


func _scroll_of(node: Node) -> ScrollContainer:
	var at := node
	while at != null:
		if at is ScrollContainer:
			return at
		at = at.get_parent()
	return null


func _shown_problems(what: String, chart: Control, width: float) -> Array:
	var out: Array = []
	if not chart.is_visible_in_tree() or chart.size.x < 100.0 or chart.size.y < 100.0:
		out.append("%s: the graph is %s, %s" % [what, chart.size, "shown" if chart.is_visible_in_tree() else "hidden"])
	if width > 0.0 and chart.size.x > width + 1.0:
		out.append("%s: the graph is %d wide, the screen %d" % [what, int(chart.size.x), int(width)])
	var plots := chart.find_children("Plot", "Control", true, false)
	if plots.is_empty() or (plots[0] as Control).size.y < 50.0:
		out.append("%s: the line has no room" % what)
	for p: String in ["1D", "3D", "7D", "ALL"]:
		var b := _period_button(chart, p)
		if b == null or not b.is_visible_in_tree() or b.disabled or b.size.x < 30.0 or b.size.y < 30.0:
			out.append("%s: the %s button can't be pressed" % [what, p])
	return out


func _period_button(chart: Control, p: String) -> Button:
	for n: Node in chart.find_children("*", "Button", true, false):
		if (n as Button).text == p:
			return n
	return null


# ------------------------------------------------------------------ helpers

func _charts() -> Object:
	return Engine.get_meta(&"hood_rp_charts") if Engine.has_meta(&"hood_rp_charts") else null


func _piece(piece: String) -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var node: Variant = (views as Dictionary).get(piece) if views is Dictionary else null
	return node as Object if node is Object else null


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _until(cond: Callable, seconds := WAIT) -> bool:
	var left := seconds
	while left > 0.0:
		if bool(cond.call()):
			return true
		await get_tree().create_timer(0.1).timeout
		left -= 0.1
	return bool(cond.call())


func _verdict(problems: Array, good: String, data: Variant) -> Dictionary:
	if not problems.is_empty():
		return _result("fail", "; ".join(PackedStringArray(problems)), data)
	return _result("pass", good, data)


func _result(status: String, detail: String, data: Variant = {}) -> Dictionary:
	return {"status": status, "detail": detail, "data": data}
