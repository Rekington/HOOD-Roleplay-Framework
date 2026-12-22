extends Node
## Tester checks for the Economy app on the phone kit (J55: views/bank_app.gd, views/market.gd), run by parts/selftest.gd.
## MIT License, Copyright (c) 2026 Rekington. Docs: docs/vault_bank.md "The Economy app", docs/phone_kit.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## It sends nothing that changes a save: long texts come from made-up answers (bank_app.gd show_made_up, under which
## nothing is sent) and the made-up market is drawn off the screen and never tapped.
##
## Checks (CHECKS, normal mode, in game with RP on):
##   phoneeco_walk     every Economy screen by its own buttons: it opens, has its title, everything on it has a size and
##                     fits the screen, and Back goes one screen back at a time, then leaves the app. Business management
##                     is text, not a button.
##   phoneeco_long     worst case long names, sums and stories on every screen: nothing cut or off the screen, every vault
##                     slot accounted for, a bill asks before it pays, a day's move is split in three.
##   phoneeco_market   every market screen with long names, for an app with the kit's header and for one with the old
##                     title and status labels.
##   phoneeco_search   the search has each Economy row once, and a row opens its screen.

const CHECKS := ["phoneeco_walk", "phoneeco_long", "phoneeco_market", "phoneeco_search"]
const SELFTEST_ARG := "--hood-rp-selftest="
const APP := "hood_rp_economy"
const SCREEN := Vector2(320, 426)
const IDS := ["bank_banking", "bank_vault", "bank_history", "bank_agreements", "bank_atm"]
const LONG := "Reinforced titanium delivery briefcase with combination lock"
const LONG_NAME := "Bartholomew Featherstonehaugh"
const BIG := 99999999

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
	if _phone() == null or _layout() == null or _bank() == null or _market() == null:
		return _fail("no phone window, or views/phone_layout.gd, bank_app.gd or market.gd is not running")
	if check == "phoneeco_market":
		return await _check_market()
	var was_open := bool(_phone().get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(_phone().get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var result: Dictionary = {}
	match check:
		"phoneeco_walk":
			result = await _check_walk()
		"phoneeco_long":
			result = await _check_long()
		"phoneeco_search":
			result = await _check_search()
		_:
			result = _fail("no check named %s" % check)
	_phone().call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return result


func _open_app() -> void:
	_layout().call(&"clear_came_from")
	_phone().call(&"show_page", &"menu")
	await _frames(3)
	_layout().call(&"open_app", _phone(), APP)
	await _frames(6)


func _check_walk() -> Dictionary:
	var bad: Array[String] = []
	var walked: Array = []
	await _open_app()
	await _wait(1.5)   # the bank's, the bills' and the market's answers
	await _look("home", "Economy", bad, walked)
	var list: Node = _bank().call(&"shown_list")
	if not net.feature_on("businesses") and list != null and _button_text(list).contains("Business management"):
		bad.append("Business management can be pressed, and the server has nothing for it")
	await _press("Banking", "banking", "Banking", bad, walked)
	await _press("History", "history", "Transaction history", bad, walked)
	await _back_to("banking", bad)
	await _press("Vault", "vault", "Vault", bad, walked)
	await _back_to("banking", bad)
	await _back_to("home", bad)
	await _press("Market", "market", "", bad, walked)
	for i in 4:   # a call or a drop-off opens the market on its own screen
		if _mode() != "market":
			break
		await _back()
	if _mode() != "home":
		bad.append("Back from the market ends on %s" % _mode())
	if net.feature_on("stocks"):
		await _press("Stocks", "stocks", "Stock market", bad, walked)
		var exchanges: bool = net.feature_on("exchanges")   # F10.3: the companies are one screen further in
		if exchanges and await _press_mark("exchange", bad):
			await _look("exchange", "", bad, walked)
		if await _press_mark("company", bad):
			await _look("stock", "", bad, walked)
			if await _press_mark("day", bad):
				await _look("day", "", bad, walked)
				await _back_to("stock", bad)
			if exchanges:
				await _back_to("exchange", bad)
			await _back_to("stocks", bad)
		await _back_to("home", bad)
	await _press("Agreements", "agreements", "Agreements", bad, walked)
	for step: Array in [["Bills", "invoices", "invoices"], ["Deposits", "deposits", "invoices"], ["Leases", "leases", ""],
			["Contracts", "contracts", "courier_hire"]]:
		if String(step[2]) != "" and not net.feature_on(String(step[2])):
			continue
		await _press(step[0], step[1], "", bad, walked)
		await _back_to("agreements", bad)
	await _back_to("home", bad)
	await _back()
	if String(_phone().get(&"_page")) == "mod:" + APP:
		bad.append("Back on the front did not leave the app")
	return _done(bad, "%d screens open, fit, and come back one at a time" % walked.size(), {"walked": walked})


func _check_long() -> Dictionary:
	var bad: Array[String] = []
	var walked: Array = []
	var bank := _bank()
	await _open_app()
	bank.call(&"show_made_up", _made_up())
	for step: Array in [["home", "Economy"], ["banking", "Banking"], ["history", "Transaction history"], ["vault", "Vault"],
			["agreements", "Agreements"], ["invoices", "Bills"], ["deposits", "Deposits"], ["stocks", "Stock market"]]:
		bank.call(&"_go", step[0])
		await _look(step[0], step[1], bad, walked)
		if step[0] == "vault" and int(bank.call(&"vault_drawn")) != 9:
			bad.append("the kinds hold %d slots, not 9" % int(bank.call(&"vault_drawn")))
		if step[0] == "vault" and not (bank.call(&"screen_rows") as Array).is_empty():
			((bank.call(&"screen_rows") as Array)[0] as Button).pressed.emit()
			await _look("vault", "", bad, walked)
			await _back_to("vault", bad)
			if String(bank.call(&"shown_title")) != "Vault":
				bad.append("Back from a kind of item is not the vault")
		if step[0] == "invoices" and net.feature_on("invoices"):
			if await _press_mark("bill", bad):
				if not _all_text().contains("Pay $"):
					bad.append("one press on a bill doesn't ask before it pays")
				await _look("invoices", "Bills", bad, walked)
				await _press_mark("bill", bad)   # the second press sends: nothing more to press until the new bills
				if not _all_text().contains("Sent..."):
					bad.append("a paid bill doesn't say Sent...")
				if (bank.call(&"screen_rows") as Array).any(func(b: Variant) -> bool: return String((b as Node).get_meta(&"rp_row", "")) == "bill"):
					bad.append("a bill can be pressed while a payment is on its way")
				await _look("invoices", "Bills", bad, walked)
	await _contract_words(bank, bad)
	if net.feature_on("stocks"):
		bank.call(&"_open_stock", "selftest")
		await _look("stock", "", bad, walked)
		bank.call(&"_open_day", "selftest", 3)
		await _look("day", "", bad, walked)
		var text := _all_text()
		for want: String in ["+12.0%", "+10.0%", "+3.0%", "-1.0%"]:
			if not text.contains(want):
				bad.append("the day page doesn't say %s" % want)
		bank.call(&"_open_day", "selftest", 2)
		await _look("day", "", bad, walked)
		if not _all_text().contains("No estimate"):
			bad.append("a day without a split doesn't say so")
	bank.call(&"show_made_up", {})
	return _done(bad, "%d screens with the longest texts, nothing cut" % walked.size(), {"walked": walked})


## Courier contracts: asked, not answered, none and off read differently, and "none" only comes after an answer.
func _contract_words(bank: Object, bad: Array[String]) -> void:
	var cases: Object = bank.call(&"_cases")
	if cases == null or not net.feature_on("courier_hire"):
		return
	var real: Dictionary = cases.get(&"_hires")
	for step: Array in [[{}, Time.get_ticks_msec(), "Asking..."], [{}, 1, "Information unavailable."],
			[{"on": true, "contracts": []}, -1, "No courier contracts."], [{"on": false}, -1, "Courier deliveries are off on this server."]]:
		cases.set(&"_hires", step[0])
		bank.set(&"_hires_ms", step[1])
		bank.call(&"_go", "contracts")
		await _frames(2)
		if not _all_text().contains(hood.t(String(step[2]))):
			bad.append("courier contracts don't say \"%s\"" % step[2])
	cases.set(&"_hires", real)
	bank.set(&"_hires_ms", -1)


## Answers as the server writes them, with the longest texts it could.
func _made_up() -> Dictionary:
	var moves: Array = []
	var what := ["deposit", "withdraw", "pay", "eviction", "added", "taken", "bodycam", "shares", "pawnbroker"]
	for i in 20:
		moves.append({"amount": BIG if i % 2 == 0 else -BIG, "what": what[i % what.size()], "game": 86400 * 400 - i * 20000, "at": 0})
	var items: Array = []
	for i in 9:
		items.append({"index": i, "id": "selftest_%d" % i, "name": LONG, "count": 9999, "missing": i == 0, "wear": 0.5})
	items[8]["bag"] = {"label": LONG, "items": 12}
	var bills: Array = [
		{"kind": "ticket", "id": "t", "title": "Warrant: " + LONG, "sub": "Pay before day 400 14:00 or you can be arrested for it",
			"owed": BIG, "left": 0, "warrant": true, "pay": {"channel": "police", "data": {}}},
		{"kind": "impound", "id": "i", "title": LONG, "sub": LONG, "owed": 5, "left": 0, "warrant": false,
			"pay": {"channel": "vehicles", "data": {}}},
		{"kind": "parking", "id": "p", "title": LONG, "sub": "", "owed": 0, "left": 60, "warrant": false, "pay": {}},
		{"kind": "deposit", "id": "van", "title": "Van deposit held", "sub": "Back when you return the van to the Courier depot",
			"owed": BIG, "left": 0, "warrant": false, "pay": {}}]
	var company := {"id": "selftest", "name": LONG_NAME + " Holdings", "tag": "LONGTAG", "about": LONG + ". " + LONG + ".",
		"price": 112.0, "prev": 100.0, "change": 0.12, "base": 100.0, "floor": 12.34, "warn": true, "danger": true,
		"held": 123456789, "value": BIG, "paid": BIG, "short": 0,
		"history": [{"day": 1, "price": 80.0}, {"day": 2, "price": 100.0},
			{"day": 3, "price": 111.0, "by_news": 0.1, "by_trades": 0.03, "by_drift": -0.01}]}
	var other: Dictionary = company.duplicate(true)
	other.merge({"id": "selftest_b", "name": "B", "held": 0, "short": 4500, "short_back": BIG}, true)
	var news: Array = []
	for i in 12:
		news.append({"day": 3 - i % 3, "id": "selftest" if i % 2 == 0 else "selftest_b", "name": company["name"],
			"text": LONG + " was all over the news today, and everybody had something to say about it.", "up": i % 2 == 0,
			"bailout": false})
	return {"bank": {"ok": true, "pocket": BIG, "vault": BIG, "where": "", "bank": [1.0, 1.0, 1.0], "history": moves},
		"invoices": {"ok": true, "total": BIG, "rows": bills},
		"vault": {"ok": true, "slots": 48, "rows": items},
		"stocks": {"ok": true, "day": 3, "total": BIG, "companies": [company, other], "news": news}}


func _check_market() -> Dictionary:
	var market := _market()
	var bad: Array[String] = []
	var rows: Array = []
	for i in 9:
		rows.append({"listing": i + 1, "local": i + 1, "item": "selftest", "name": LONG, "count": 20, "seller": LONG_NAME,
			"left": 6000, "wanted": 12, "asked": i == 0, "lo": 1000, "hi": 99999, "price": BIG})
	var deal := {"deal": 1, "count": 20, "item_name": LONG, "contact": LONG_NAME, "price": BIG, "left": 200, "pickup": true}
	var offer := {"offer": 1, "count": 20, "item_name": LONG, "contact": LONG_NAME, "price": BIG, "left": 30}
	var base := {"on": true, "npc_calls": true, "call_secs": 30, "next_call": 20, "mine": rows.slice(0, 3), "max_listings": 3,
		"locals": rows, "locals_size": 9, "next_local": 7000, "board": rows, "texts": true, "offer": {}, "deal": {},
		"busy": "", "listing_secs": 600, "deliver_secs": 240, "pickup_secs": 300}
	var screens := 0
	for head: bool in [true, false]:
		for id: String in ["legal", "black"]:
			for step: Array in [["front", {}], ["front", {"deal": deal}], ["front", {"offer": offer, "busy": "Market"}], ["sell", {}],
					["mine", {}], ["theirs", {}], ["local", {}], ["players", {}], ["locals", {}], ["offer", {"offer": offer}],
					["deal", {"deal": deal}]]:
				var state: Dictionary = base.duplicate(true)
				state.merge(step[1], true)
				var entry := _off_screen(head)
				_draw_market(market, id, String(step[0]), state, entry)
				await _frames(4)
				var what := "%s %s, %s" % [id, step[0], "header" if head else "title"]
				var list := entry["list"] as Control
				if list.get_child_count() == 0:
					bad.append("%s is empty" % what)
				_fits(list, what, 308.0 - 2000.0, bad)
				if step[0] == "front" and (step[1] as Dictionary).is_empty():
					var text := "\n".join(_texts(list))
					if text.find("Players selling") < 0 or text.find("Players selling") > text.find("Locals selling"):
						bad.append("%s: players' listings are not before the locals'" % what)
					if not text.contains("All 9 from players") or not text.contains("All 9 from locals"):
						bad.append("%s: a long list has no button to all of it" % what)
				if head and step[0] == "offer" and not ((entry["head"] as Node).get_node(^"Pad/Title") as Label).text.contains(LONG_NAME):
					bad.append("%s: the header doesn't name the caller" % what)
				if not head and (entry["title"] as Label).text == "":
					bad.append("%s: no title" % what)
				(entry["layer"] as Node).queue_free()
				screens += 1
	return _done(bad, "%d market screens with the longest texts, nothing cut" % screens)


## Draw one market screen from a made-up state, and put the real one back before anything else runs.
func _draw_market(market: Object, id: String, screen: String, state: Dictionary, entry: Dictionary) -> void:
	var kept := {}
	for field: StringName in [&"_state", &"_at", &"_screen", &"_pick", &"_status", &"_timers", &"_drawn_stock"]:
		kept[field] = market.get(field).duplicate()
	(market.get(&"_state") as Dictionary)[id] = state
	(market.get(&"_at") as Dictionary)[id] = Time.get_ticks_msec()
	(market.get(&"_screen") as Dictionary)[id] = screen
	(market.get(&"_pick") as Dictionary)[id] = 1
	(market.get(&"_status") as Dictionary)[id] = ""
	market.call(&"fill", id, entry)
	for field: StringName in kept:
		market.set(field, kept[field])


## A page like an app's, off the screen: with the kit's header, or with the old title and status labels.
func _off_screen(head: bool) -> Dictionary:
	var layer := CanvasLayer.new()
	var page := VBoxContainer.new()
	page.position = Vector2(-2000, 0)
	layer.add_child(page)
	var entry := {"page": page, "ui": null, "layer": layer}
	if head:
		entry["head"] = _Row.header("Economy")
		page.add_child(entry["head"])
	else:
		entry["title"] = _Row.para("")
		entry["status"] = _Row.para("")
		page.add_child(entry["title"])
		page.add_child(entry["status"])
	var holder := MarginContainer.new()
	holder.custom_minimum_size = Vector2(308, 0)   # the kit's 288 and its margins
	page.add_child(holder)
	var list := VBoxContainer.new()
	holder.add_child(list)
	entry["list"] = list
	add_child(layer)
	return entry


func _check_search() -> Dictionary:
	var search: Variant = Engine.get_meta(&"hood_rp_phone_search") if Engine.has_meta(&"hood_rp_phone_search") else null
	if not search is Object:
		return _fail("views/phone_search.gd is not running")
	var bad: Array[String] = []
	var rows: Array = (search as Object).call(&"destinations", _phone())
	var ids: Array = rows.map(func(r: Dictionary) -> String: return String(r["id"]))
	var want: Array = IDS + ["bank_market"]
	if net.feature_on("stocks"):
		want.append("bank_stocks")
	if net.feature_on("invoices"):
		want.append("bank_invoices")
	for id: String in want:
		if ids.count(id) != 1:
			bad.append("%s is listed %d times" % [id, ids.count(id)])
	_phone().call(&"show_page", &"menu")
	await _frames(3)
	for row: Dictionary in rows:
		if String(row["id"]) == "bank_history":
			(row["go"] as Callable).call(_phone())
	await _frames(6)
	if _mode() != "history" or String(_phone().get(&"_page")) != "mod:" + APP:
		bad.append("Transaction history from the search opened %s on %s" % [_mode(), _phone().get(&"_page")])
	return _done(bad, "%d Economy rows, each once, and they open" % want.size(), {"want": want})


# ------------------------------------------------------------------ helpers

func _mode() -> String:
	return String(_bank().call(&"current_mode"))


func _press(button: String, mode: String, title: String, bad: Array[String], walked: Array) -> void:
	var list: Node = _bank().call(&"shown_list")
	var btn: Button = null
	if list != null:
		btn = list.find_child(button, true, false) as Button
	if btn == null:
		bad.append("no %s button on %s" % [button, _mode()])
		return
	btn.pressed.emit()
	await _look(mode, title, bad, walked)


## Press the first row with this mark (meta rp_row).
func _press_mark(mark: String, bad: Array[String]) -> bool:
	for row: Variant in _bank().call(&"screen_rows"):
		if String((row as Node).get_meta(&"rp_row", "")) == mark:
			(row as Button).pressed.emit()
			await _frames(6)
			return true
	bad.append("no %s row on %s" % [mark, _mode()])
	return false


## A server answer fills the list again, and its new rows have no width until the end of that frame. Waits for that, at
## most 30 frames: rows that stay thin still fail in _look.
func _laid_out() -> void:
	for i in 30:
		var thin := false
		var list: Node = _bank().call(&"shown_list")
		for child: Node in (list.get_children() if list != null else []):
			if child is Control and not child.is_queued_for_deletion() and (child as Control).size.x < 100.0:
				thin = true
		if not thin:
			return
		await get_tree().process_frame


## The screen on show: is it the one, with its title, and does everything on it fit?
func _look(mode: String, title: String, bad: Array[String], walked: Array) -> void:
	await _frames(6)
	await _laid_out()
	walked.append(mode)
	if _mode() != mode:
		bad.append("%s shows, want %s" % [_mode(), mode])
	var shown := String(_bank().call(&"shown_title"))
	if shown == "" or (title != "" and shown != String(hood.t(title))):
		bad.append("%s has the title '%s'" % [mode, shown])
	var list: Node = _bank().call(&"shown_list")
	if list == null:
		bad.append("%s is not on the screen" % mode)
		return
	var rows := 0
	for child: Node in list.get_children():
		if not child is Control or child.is_queued_for_deletion():
			continue
		rows += 1
		var c := child as Control
		if not c.is_visible_in_tree() or c.size.x < 100.0 or c.size.y < 10.0:
			bad.append("%s: %s is %s" % [mode, c.name, c.size])
	if rows == 0:
		bad.append("%s is empty" % mode)
	_fits(list, mode, SCREEN.x, bad)


## No button too small or past `right`, no text cut or out of its button.
func _fits(list: Node, what: String, right: float, bad: Array[String]) -> void:
	for node: Node in list.find_children("*", "Button", true, false):
		var btn := node as Control
		if btn.size.x < 40.0 or btn.size.y < 24.0 or btn.get_global_rect().end.x > right + 0.5:
			bad.append("%s: button %s is %s" % [what, btn.name, btn.get_global_rect()])
		for l: Node in btn.find_children("*", "Label", true, false):
			if not btn.get_global_rect().grow(0.5).encloses((l as Control).get_global_rect()):
				bad.append("%s: '%s' is out of its button" % [what, (l as Label).text])
	for l: Node in list.find_children("*", "Label", true, false):
		var label := l as Label
		if not label.is_visible_in_tree():
			continue
		if label.get_line_count() > label.get_visible_line_count() or label.get_global_rect().end.x > right + 0.5:
			bad.append("%s: '%s' is cut (%d of %d lines, %s)" % [what, label.text, label.get_visible_line_count(),
				label.get_line_count(), label.get_global_rect()])


func _texts(node: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for l: Node in node.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	return out


func _all_text() -> String:
	var list: Node = _bank().call(&"shown_list")
	return "\n".join(_texts(list)) if list != null else ""


func _button_text(list: Node) -> String:
	var out := ""
	for btn: Node in list.find_children("*", "Button", true, false):
		out += "\n".join(_texts(btn)) + "\n"
	return out


func _back() -> void:
	_phone().call(&"_back_step")
	await _frames(6)


func _back_to(mode: String, bad: Array[String]) -> void:
	var from := _mode()
	await _back()
	if _mode() != mode:
		bad.append("Back from %s shows %s, want %s" % [from, _mode(), mode])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _phone() -> Object:
	return UIManager.find_window(&"phone") if UIManager != null else null


func _layout() -> Object:
	return Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null


func _market() -> Object:
	return Engine.get_meta(&"hood_rp_market") if Engine.has_meta(&"hood_rp_market") else null


func _bank() -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var node: Variant = (views as Dictionary).get("bank_app") if views is Dictionary else null
	return node as Object if node is Object else null


func _done(bad: Array[String], detail: String, data: Variant = {}) -> Dictionary:
	return _pass(detail, data) if bad.is_empty() else _fail("; ".join(PackedStringArray(bad)), data)


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
