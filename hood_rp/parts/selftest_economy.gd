extends Node
## Tester checks for the Economy app's four categories (views/bank_app.gd, server modules/economy.gd), run by
## parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Design: docs/research/jobs_rework/5-economy-app.md. Same shape as
## parts/selftest_calls.gd.
##
## Inert for players: it does anything only when the game was started with --hood-rp-selftest, and only answers
## run_check(). It reads the Economy view through main.gd `views` (piece "bank_app": current_mode, screen_rows,
## invoices_info), so it adds no listener of its own.
##
## Checks (CHECKS, both normal mode):
##   economy_categories  open Economy: it starts on the hub with exactly 6 rows (the 4 categories, Stock market, then the
##                       Coming soon business row, which never presses); pressing the Banking, Vault,
##                       Invoices and Stock market rows opens "banking", "vault", "invoices" and "stocks"; Back from each returns to the hub;
##                       Back from the hub leaves the app (the phone is no longer on mod:hood_rp_economy).
##   economy_invoices    with feature `invoices` on: invoices_open is answered (invoices_state) within TIMEOUT with
##                       ok true, a whole number total and a rows array whose rows carry kind, title and owed, and
##                       whose pay channels are only police, vehicles or renew; ok false must give a reason. With the
##                       feature off: skip.
##   economy_vault_refused  (2026-12-10, the vault opens only at the bank counter) away from the counter, vault_open and
##                       vault_take {index 0} are each answered with vault_contents {closed: true, away: true} and no
##                       vault rows, and the vault window stays shut. Skips if the tester stands at the counter (it
##                       can't walk there, so it doesn't test the open path).
##   economy_vault_list  vault_view is answered (vault_list) with ok true, slots and a rows array; Economy > Vault
##                       shows the caption IN YOUR VAULT and one row per vault slot, none of them pressable (read only),
##                       and no "Open vault" row.
##   economy_stocks      (2026-12-11) with feature `stocks` on: stocks_open is answered (the Economy view's stocks_info)
##                       with ok true and no key that could carry the week ahead (week, steps, target, pos, from,
##                       weeks) anywhere in it; Economy > Stock market shows exactly three company rows, M-VIDI-YAR,
##                       BRRT Rockets and OUT-SPEAK, each with a price; pressing the first opens "stock" with the
##                       captions LAST 7 DAYS and NEWS, no pressable row (read only), at most 7 day rows and none of
##                       them for a day after the market's own day; Back returns to "stocks", Back again to the hub.
##                       Feature off: skip.
##   economy_bank_read_only  (2026-12-12, deposit and withdraw left the phone) the hub shows the summary (VAULT CASH
##                       label) above its rows; Economy > Bank account shows VAULT CASH and LAST MOVES, and no row
##                       is an old Deposit, Withdraw or Amount row (found by their own lines and by a press: LAST
##                       MOVES rows titled Deposit or Withdrawal are past moves and pass); the only pressable rows are
##                       Nearest ATM and Mark the bank.
##                       Then a bank_move {dir deposit, amount 1} sent the old phone way (no req) is answered with a
##                       bank_state move {ok false, amount 0} and the "at an ATM" reason (economy.gd NO_PHONE_MOVES),
##                       wherever the tester stands, and the pocket and vault cash are unchanged.
##   economy_bank_clerk  (v0.2.104) bank_clerk {} is answered (bank_clerk_state) with found true: the server placed
##                       the clerk's spot at a teller desk of First Midtown Bank (source "desk") or at the
##                       rp_admin/bank.json spot ("admin"), with clerk_at and counter, and for a desk the counter on
##                       the customer side (0.5 to 4 m flat from the clerk). When a clerk is spawned it must be alive
##                       and standing within 2 m of its spot; when none is, the answer must say why. Fails when no
##                       spot is found.
##   economy_provenance  (J38) bank_watch_selftest is answered within TIMEOUT with every engine check passing:
##                       dirty_refused, legal_cash_banks, spend_dirty_first, unusual_flag, repeat_lead, small_quiet,
##                       sources, wage_needs_employee, contract_needs_contract, transfer_not_cash, wage_is_expense
##                       (server modules/economy.gd run_watch_selftest, scratch rows only).
##   economy_bank_leads  (J38) police {op bank_leads}: a civilian, an officer off duty or below the lead rank gets a
##                       police_result refusal; an officer on duty at the rank gets police_bank_leads whose rows carry
##                       name and why and never a place (no at, where, x, pos or peer key).
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.
## It listens to vault_contents and vault_list itself (only in a selftest run), to see the server's answers.

const CHECKS := ["economy_categories", "economy_invoices", "economy_vault_refused", "economy_vault_list",
	"economy_bank_clerk", "economy_stocks", "economy_bank_read_only", "economy_provenance", "economy_bank_leads"]
const WATCH_CHECKS := ["dirty_refused", "legal_cash_banks", "spend_dirty_first", "unusual_flag", "repeat_lead",
	"small_quiet", "sources", "wage_needs_employee", "contract_needs_contract", "transfer_not_cash", "wage_is_expense"]
const PLACE_KEYS := ["at", "where", "x", "pos", "peer", "position"]
const VAULT_WINDOW := &"hood_rp_vault"
const SELFTEST_ARG := "--hood-rp-selftest="
const APP_ID := "hood_rp_economy"
const PIECE := "bank_app"
const FEATURE := "invoices"
const HUB_ROWS := 6   # Banking, Vault, Market, Invoices, Stock market, then Business management (Coming soon)
## Hub row index -> the screen it opens (Market, index 2, has its own screens and is not stepped here).
const OPENS := {0: "banking", 1: "vault", 3: "invoices", 4: "stocks"}
const STOCKS_ROW := 4
## The dim lines of the Deposit, Withdraw and Amount rows the phone had until 2026-12-12.
const OLD_ACTION_LINES := ["Pocket cash into your vault", "Vault cash into your pockets", "Press to change"]
const STOCKS_FEATURE := "stocks"
const STOCK_NAMES := ["M-VIDI-YAR", "BRRT Rockets", "OUT-SPEAK"]
const FUTURE_KEYS := ["week", "steps", "target", "pos", "from", "weeks"]   # hood_rp_server modules/stocks.gd
const TIMEOUT := 6.0
const PAY_CHANNELS := ["police", "vehicles", "renew"]

var hood
var net: Node
var _on := false
var _vault_contents: Array = []   # every vault_contents heard, [{ms, data}]
var _vault_lists: Array = []      # every vault_list heard, [{ms, data}]
var _clerk_states: Array = []     # every bank_clerk_state heard
var _bank_states: Array = []      # every bank_state heard
var _watch_results: Array = []    # every bank_watch_selftest_result heard
var _lead_answers: Array = []     # every police_bank_leads or police_result heard while asking for leads


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("vault_contents", func(d: Variant) -> void:
			_vault_contents.append({"ms": Time.get_ticks_msec(), "data": d}))
		net.on("vault_list", func(d: Variant) -> void:
			_vault_lists.append({"ms": Time.get_ticks_msec(), "data": d}))
		net.on("bank_clerk_state", func(d: Variant) -> void: _clerk_states.append(d))
		net.on("bank_state", func(d: Variant) -> void: _bank_states.append(d))
		net.on("bank_watch_selftest_result", func(d: Variant) -> void: _watch_results.append(d))
		net.on("police_bank_leads", func(d: Variant) -> void: _lead_answers.append({"leads": d}))
		net.on("police_result", func(d: Variant) -> void: _lead_answers.append({"result": d}))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"economy_categories":
			return await _check_categories()
		"economy_invoices":
			return await _check_invoices()
		"economy_vault_refused":
			return await _check_vault_refused()
		"economy_vault_list":
			return await _check_vault_list()
		"economy_bank_clerk":
			return await _check_bank_clerk()
		"economy_stocks":
			return await _check_stocks()
		"economy_bank_read_only":
			return await _check_bank_read_only()
		"economy_provenance":
			return await _check_provenance()
		"economy_bank_leads":
			return await _check_bank_leads()
	return _fail("no check named %s" % check)


# ------------------------------------------------------------------ checks

func _check_categories() -> Dictionary:
	var app: Object = _view(PIECE)
	var phone: Object = _phone()
	var layout: Object = _layout()
	if app == null or phone == null or layout == null:
		return _fail("no Economy view, built phone or phone layout")
	if not hood.phone.apps.has(APP_ID):
		return _skip("Economy is not registered (RP off?)")
	if layout.has_method(&"clear_came_from"):
		layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	await _frames(2)
	layout.call(&"open_app", phone, APP_ID)
	await _frames(4)
	var steps: Array = []
	var problems: Array = []
	var mode := String(app.call(&"current_mode"))
	var rows: Array = app.call(&"screen_rows")
	steps.append({"step": "open", "mode": mode, "rows": rows.size(), "page": String(phone.get(&"_page"))})
	if mode != "home":
		problems.append("opened on %s, not the hub" % mode)
	if rows.size() != HUB_ROWS:
		problems.append("hub has %d rows, not %d" % [rows.size(), HUB_ROWS])
	for index: int in OPENS:
		rows = app.call(&"screen_rows")
		if index >= rows.size():
			problems.append("no hub row %d" % index)
			continue
		(rows[index] as Button).pressed.emit()
		await _frames(3)
		var opened := String(app.call(&"current_mode"))
		phone.call(&"_back_step")
		await _frames(3)
		var back := String(app.call(&"current_mode"))
		var page := String(phone.get(&"_page"))
		steps.append({"row": index, "opened": opened, "back_to": back, "page": page})
		if opened != String(OPENS[index]):
			problems.append("row %d opened %s, not %s" % [index, opened, OPENS[index]])
		if back != "home" or page != "mod:" + APP_ID:
			problems.append("Back from %s went to %s (%s), not the hub" % [opened, back, page])
	phone.call(&"_back_step")
	await _frames(3)
	var left := String(phone.get(&"_page"))
	steps.append({"step": "back from hub", "page": left})
	if left == "mod:" + APP_ID:
		problems.append("Back from the hub stayed in Economy")
	phone.call(&"show_page", &"menu")
	var data := {"steps": steps}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("hub has %d rows; Banking, Vault, Invoices and Stock market open and come back; Back leaves the app"
		% HUB_ROWS, data)


func _check_invoices() -> Dictionary:
	if not net.feature_on(FEATURE):
		return _skip("feature invoices is off")
	var app: Object = _view(PIECE)
	if app == null:
		return _fail("no Economy view")
	var before: Dictionary = app.call(&"invoices_info")
	var since := int(before.get("ms", -1))
	await get_tree().create_timer(0.5).timeout   # past the server's 0.4 s request gap
	net.request("invoices_open", {})
	var waited := 0.0
	var info: Dictionary = before
	while waited < TIMEOUT:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
		info = app.call(&"invoices_info")
		if int(info.get("ms", -1)) != since:
			break
	if int(info.get("ms", -1)) == since:
		return _fail("no invoices_state within %.0f s" % TIMEOUT)
	var state: Dictionary = info.get("state", {})
	if not bool(state.get("ok", false)):
		if String(state.get("reason", "")) == "":
			return _fail("invoices_state ok false with no reason", state)
		return _fail("invoices refused: %s" % String(state["reason"]), state)
	var total: Variant = state.get("total")
	var rows: Variant = state.get("rows")
	if not (total is int or (total is float and float(total) == floorf(float(total)))):
		return _fail("total is not a whole number", state)
	if not rows is Array:
		return _fail("rows is not an array", state)
	var bad: Array = []
	for row: Variant in rows:
		if not row is Dictionary:
			bad.append("a row is not a dictionary")
			continue
		var d: Dictionary = row
		for field: String in ["kind", "title", "owed", "pay"]:
			if not d.has(field):
				bad.append("row without %s" % field)
		var pay: Variant = d.get("pay", {})
		if pay is Dictionary and not (pay as Dictionary).is_empty() \
				and not PAY_CHANNELS.has(String((pay as Dictionary).get("channel", ""))):
			bad.append("row pays on %s" % String((pay as Dictionary).get("channel", "")))
	if not bad.is_empty():
		return _fail("; ".join(bad), state)
	return _pass("invoices_state ok: %d row(s), total %s" % [(rows as Array).size(), str(total)], state)


## Away from the bank counter every vault op is refused: vault_contents {closed, away}, nothing shown.
func _check_vault_refused() -> Dictionary:
	var steps: Array = []
	var problems: Array = []
	for ask: Array in [["vault_open", {}], ["vault_take", {"index": 0, "count": 1}]]:
		var since := _vault_contents.size()
		net.request(String(ask[0]), ask[1])
		var waited := 0.0
		while waited < TIMEOUT and _vault_contents.size() == since:
			await get_tree().create_timer(0.2).timeout
			waited += 0.2
		if _vault_contents.size() == since:
			problems.append("%s: no vault_contents within %.0f s" % [ask[0], TIMEOUT])
			continue
		var got: Variant = _vault_contents[since]["data"]
		var d: Dictionary = got if got is Dictionary else {}
		steps.append({"request": ask[0], "answer": d})
		if not bool(d.get("closed", false)) and d.has("rows"):
			return _skip("%s was served: the tester stands at the bank counter, so the refusal can't be tested here" %
				ask[0], {"steps": steps})
		if not bool(d.get("closed", false)) or not bool(d.get("away", false)):
			problems.append("%s answered %s, not {closed: true, away: true}" % [ask[0], str(d)])
		if d.has("rows"):
			problems.append("%s away from the counter still sent vault rows" % ask[0])
	await _frames(3)
	var w: Object = UIManager.find_window(VAULT_WINDOW)
	var shown: bool = w != null and bool(w.get(&"is_open"))
	if shown:
		problems.append("the vault window opened away from the counter")
	var data := {"steps": steps, "window_open": shown}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("vault_open and vault_take away from the counter: both refused (closed, away), window shut", data)


## vault_view answers anywhere, and Economy > Vault lists it read only.
func _check_vault_list() -> Dictionary:
	var since := _vault_lists.size()
	await get_tree().create_timer(0.9).timeout   # past the server's 0.8 s vault_view gap
	net.request("vault_view", {})
	var waited := 0.0
	while waited < TIMEOUT and _vault_lists.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	if _vault_lists.size() == since:
		return _fail("no vault_list within %.0f s" % TIMEOUT)
	var got: Variant = _vault_lists[since]["data"]
	var answer: Dictionary = got if got is Dictionary else {}
	if not bool(answer.get("ok", false)):
		return _fail("vault_list refused: %s" % String(answer.get("reason", "no reason")), answer)
	if not answer.get("rows") is Array or not (answer.has("slots")):
		return _fail("vault_list without rows or slots", answer)
	var count := (answer["rows"] as Array).size()
	var app: Object = _view(PIECE)
	var phone: Object = _phone()
	var layout: Object = _layout()
	if app == null or phone == null or layout == null:
		return _fail("no Economy view, built phone or phone layout", answer)
	if not hood.phone.apps.has(APP_ID):
		return _skip("Economy is not registered (RP off?)", answer)
	if layout.has_method(&"clear_came_from"):
		layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	await _frames(2)
	layout.call(&"open_app", phone, APP_ID)
	await _frames(4)
	var hub: Array = app.call(&"screen_rows")
	if hub.size() < 2:
		phone.call(&"show_page", &"menu")
		return _fail("the hub has no Vault row", answer)
	(hub[1] as Button).pressed.emit()
	await get_tree().create_timer(1.2).timeout   # the screen asks vault_view itself; let the answer land
	await _frames(3)
	var mode := String(app.call(&"current_mode"))
	var rows: Array = app.call(&"screen_rows")
	var texts: Array = []
	var pressable: Array = []
	for row: Variant in rows:
		var text := _row_text(row as Node)
		texts.append(text)
		if (row as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE and not text.contains("Mark the bank"):
			pressable.append(text)
	var caption_seen := _page_has_text(rows, "IN YOUR VAULT")
	phone.call(&"show_page", &"menu")
	var info: Dictionary = app.call(&"vault_info")
	var data := {"vault_list": answer, "mode": mode, "rows": texts, "pressable": pressable, "caption": caption_seen,
		"app_list": info}
	var problems: Array = []
	if mode != "vault":
		problems.append("the hub's Vault row opened %s" % mode)
	if not caption_seen:
		problems.append("no IN YOUR VAULT caption")
	var item_rows := texts.filter(func(t: String) -> bool:
		return not t.contains("Vault cash") and not t.contains("Mark the bank")).size()
	if item_rows != count:
		problems.append("%d vault row(s) on screen, the server listed %d" % [item_rows, count])
	if not pressable.is_empty():
		problems.append("pressable rows on the read only vault: %s" % ", ".join(PackedStringArray(pressable)))
	for t: String in texts:
		if t.contains("Open vault"):
			problems.append("an Open vault row is still there")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("vault_list ok with %d row(s); Economy > Vault lists them read only" % count, data)


## The server reports the bank clerk placed at a teller desk (or the admin spot); a spawned clerk stands on it.
func _check_bank_clerk() -> Dictionary:
	var since := _clerk_states.size()
	net.request("bank_clerk", {})
	var waited := 0.0
	while waited < TIMEOUT and _clerk_states.size() == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	if _clerk_states.size() == since:
		return _fail("no bank_clerk_state within %.0f s (server without the bank_clerk module?)" % TIMEOUT)
	var got: Variant = _clerk_states[since]
	var d: Dictionary = got if got is Dictionary else {}
	if not bool(d.get("found", false)):
		return _fail("the server found no spot for the bank clerk: %s" % String(d.get("why", "no reason")), d)
	var at: Variant = _vec(d.get("clerk_at"))
	var counter: Variant = _vec(d.get("counter"))
	if at == null or counter == null:
		return _fail("bank_clerk_state has no clerk_at or counter", d)
	var source := String(d.get("source", ""))
	if source != "desk" and source != "admin":
		return _fail("unknown clerk source %s" % source, d)
	if source == "desk":
		var flat := Vector2((counter as Vector3).x - (at as Vector3).x, (counter as Vector3).z - (at as Vector3).z).length()
		if flat < 0.5 or flat > 4.0:
			return _fail("the counter is %.2f m from the clerk, not on the customer side of the desk" % flat, d)
	if bool(d.get("spawned", false)):
		var stand: Variant = _vec(d.get("standing"))
		if not bool(d.get("alive", false)) or stand == null:
			return _fail("a clerk is spawned but not alive", d)
		var off := Vector2((stand as Vector3).x - (at as Vector3).x, (stand as Vector3).z - (at as Vector3).z).length()
		if off > 2.0:
			return _fail("the clerk stands %.1f m from its spot" % off, d)
		return _pass("bank clerk placed (%s, desk %d) and standing at its spot" % [source, int(d.get("desk", 0))], d)
	if String(d.get("why", "")) == "":
		return _fail("no clerk spawned and no reason given", d)
	return _pass("bank clerk spot placed (%s, desk %d); not spawned yet: %s" % [source, int(d.get("desk", 0)),
		String(d["why"])], d)


func _vec(v: Variant) -> Variant:
	if v is Array and (v as Array).size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return null


## All the label text inside a row, joined.
func _row_text(node: Node) -> String:
	var out := PackedStringArray()
	for label: Node in node.find_children("*", "Label", true, false):
		out.append((label as Label).text)
	return " | ".join(out)


## Does the list holding these rows show a label with this text (the caption is a plain label, not a row)?
func _page_has_text(rows: Array, text: String) -> bool:
	if rows.is_empty():
		return false
	var list := (rows[0] as Node).get_parent()
	if list == null:
		return false
	for label: Node in list.find_children("*", "Label", true, false):
		if (label as Label).text.contains(text):
			return true
	return false


func _check_stocks() -> Dictionary:
	if not net.feature_on(STOCKS_FEATURE):
		return _skip("feature stocks is off")
	var app: Object = _view(PIECE)
	var phone: Object = _phone()
	var layout: Object = _layout()
	if app == null or phone == null or layout == null:
		return _fail("no Economy view, built phone or phone layout")
	if not hood.phone.apps.has(APP_ID):
		return _skip("Economy is not registered (RP off?)")
	var since := int((app.call(&"stocks_info") as Dictionary).get("ms", -1))
	await get_tree().create_timer(0.5).timeout   # past the server's 0.4 s request gap
	if layout.has_method(&"clear_came_from"):
		layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	await _frames(2)
	layout.call(&"open_app", phone, APP_ID)   # opening asks stocks_open
	await _frames(4)
	var hub: Array = app.call(&"screen_rows")
	if hub.size() <= STOCKS_ROW:
		phone.call(&"show_page", &"menu")
		return _fail("the hub has no Stock market row")
	(hub[STOCKS_ROW] as Button).pressed.emit()
	var waited := 0.0
	var info: Dictionary = app.call(&"stocks_info")
	while waited < TIMEOUT and int(info.get("ms", -1)) == since:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
		info = app.call(&"stocks_info")
	await _frames(3)
	var problems: Array = []
	var state: Dictionary = info.get("state", {})
	var data := {"state_ok": state.get("ok"), "day": state.get("day")}
	if int(info.get("ms", -1)) == since:
		phone.call(&"show_page", &"menu")
		return _fail("no stocks_state within %.0f s" % TIMEOUT, data)
	if not bool(state.get("ok", false)):
		phone.call(&"show_page", &"menu")
		return _fail("stocks_state not ok: %s" % String(state.get("reason", "")), data)
	var future := _future_keys(state)
	if not future.is_empty():
		problems.append("the week ahead in stocks_state: %s" % ", ".join(PackedStringArray(future)))
	var mode := String(app.call(&"current_mode"))
	var rows: Array = app.call(&"screen_rows")
	var texts: Array = []
	for row: Variant in rows:
		texts.append(_row_text(row as Node))
	data["stocks_mode"] = mode
	data["stocks_rows"] = texts
	if mode != "stocks":
		problems.append("the hub's Stock market row opened %s" % mode)
	var company_rows: Array = []   # [index, text]
	for i in rows.size():
		if (rows[i] as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			company_rows.append([i, texts[i]])
	if company_rows.size() != STOCK_NAMES.size():
		problems.append("%d company row(s), not %d" % [company_rows.size(), STOCK_NAMES.size()])
	for company_name: String in STOCK_NAMES:
		var found := false
		for pair: Array in company_rows:
			if String(pair[1]).contains(company_name) and String(pair[1]).contains("$"):
				found = true
		if not found:
			problems.append("no row for %s with a price" % company_name)
	if company_rows.is_empty():
		phone.call(&"show_page", &"menu")
		return _fail("; ".join(problems), data)
	(rows[int(company_rows[0][0])] as Button).pressed.emit()
	await _frames(3)
	var stock_mode := String(app.call(&"current_mode"))
	var stock_rows: Array = app.call(&"screen_rows")
	var stock_texts: Array = []
	var pressable: Array = []
	var day_rows := 0
	var market_day := int(state.get("day", 0))
	for row: Variant in stock_rows:
		var text := _row_text(row as Node)
		stock_texts.append(text)
		if (row as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			pressable.append(text)
		if text.begins_with("Day "):
			day_rows += 1
			var day := text.trim_prefix("Day ").get_slice(" ", 0).to_int()
			if day > market_day:
				problems.append("a day row after the market day %d: %s" % [market_day, text])
	data["stock_mode"] = stock_mode
	data["stock_rows"] = stock_texts
	if stock_mode != "stock":
		problems.append("a company row opened %s" % stock_mode)
	if not _page_has_text(stock_rows, "LAST 7 DAYS"):
		problems.append("no LAST 7 DAYS caption")
	if not _page_has_text(stock_rows, "NEWS"):
		problems.append("no NEWS caption")
	if day_rows > 7:
		problems.append("%d day rows, more than 7" % day_rows)
	if not pressable.is_empty():
		problems.append("pressable rows on the read only company page: %s" % ", ".join(PackedStringArray(pressable)))
	phone.call(&"_back_step")
	await _frames(3)
	var back1 := String(app.call(&"current_mode"))
	phone.call(&"_back_step")
	await _frames(3)
	var back2 := String(app.call(&"current_mode"))
	data["back"] = [back1, back2]
	if back1 != "stocks" or back2 != "home":
		problems.append("Back went %s then %s, not stocks then home" % [back1, back2])
	phone.call(&"show_page", &"menu")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("Stock market shows the three companies; a company shows %d past day(s) and its news, read only; "
		% day_rows + "no week ahead in stocks_state", data)


func _check_bank_read_only() -> Dictionary:
	var app: Object = _view(PIECE)
	var phone: Object = _phone()
	var layout: Object = _layout()
	if app == null or phone == null or layout == null:
		return _fail("no Economy view, built phone or phone layout")
	if not hood.phone.apps.has(APP_ID):
		return _skip("Economy is not registered (RP off?)")
	if layout.has_method(&"clear_came_from"):
		layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	await _frames(2)
	layout.call(&"open_app", phone, APP_ID)
	await get_tree().create_timer(1.0).timeout   # the hub asks bank_open; let the answer land
	await _frames(3)
	var problems: Array = []
	var hub: Array = app.call(&"screen_rows")
	var data := {"hub_rows": hub.size()}
	if hub.is_empty():
		phone.call(&"show_page", &"menu")
		return _fail("the hub has no rows", data)
	if not _page_has_text(hub, "VAULT CASH"):
		problems.append("no VAULT CASH summary on the hub")
	(hub[0] as Button).pressed.emit()
	await _frames(3)
	var mode := String(app.call(&"current_mode"))
	var rows: Array = app.call(&"screen_rows")
	var texts: Array = []
	var pressable: Array = []
	for row: Variant in rows:
		var text := _row_text(row as Node)
		texts.append(text)
		if (row as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			pressable.append(text)
	data["mode"] = mode
	data["rows"] = texts
	if mode != "banking":
		problems.append("hub row 0 opened %s, not banking" % mode)
	# The old action rows, found by their own lines: LAST MOVES lists past moves as rows titled "Deposit" and
	# "Withdrawal" (bank_app.gd WHAT), so a title alone is not an action row (2026-12-12 live FAIL).
	for t: String in texts:
		for line: String in OLD_ACTION_LINES:
			if t.contains(line):
				problems.append("an old action row on the Bank account page: %s" % t)
	for t: String in pressable:
		for word: String in ["Deposit", "Withdraw", "Amount"]:
			if t.begins_with(word):
				problems.append("a pressable %s row on the Bank account page" % word)
	for t: String in pressable:
		if not t.begins_with("Nearest ATM") and not t.begins_with("Mark the bank"):
			problems.append("an unexpected pressable row: %s" % t)
	if not rows.is_empty() and not _page_has_text(rows, "VAULT CASH"):
		problems.append("no VAULT CASH summary on Bank account")
	if not rows.is_empty() and not _page_has_text(rows, "LAST MOVES"):
		problems.append("no LAST MOVES on Bank account")
	phone.call(&"_back_step")
	await _frames(2)
	phone.call(&"show_page", &"menu")
	# the old phone path: a move with no req
	await get_tree().create_timer(0.5).timeout   # past the server's 0.4 s request gap
	var before: Dictionary = {}
	for i in range(_bank_states.size() - 1, -1, -1):
		var st: Variant = _bank_states[i]
		if st is Dictionary and bool((st as Dictionary).get("ok", false)):
			before = st
			break
	var since := _bank_states.size()
	net.request("bank_move", {"dir": "deposit", "amount": 1})
	var answer: Dictionary = {}
	var waited := 0.0
	while waited < TIMEOUT and answer.is_empty():
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
		for i in range(since, _bank_states.size()):
			var st: Variant = _bank_states[i]
			if st is Dictionary and (st as Dictionary).get("move") is Dictionary:
				answer = st
				break
	data["answer"] = answer
	if answer.is_empty():
		problems.append("no bank_state with a move within %.0f s" % TIMEOUT)
	else:
		var move: Dictionary = answer["move"]
		if bool(move.get("ok", true)) or int(move.get("amount", -1)) != 0:
			problems.append("a move with no req was not refused: %s" % str(move))
		elif not String(move.get("reason", "")).contains("at an ATM"):
			problems.append("refused for another reason: %s" % String(move.get("reason", "")))
		if not before.is_empty() and bool(answer.get("ok", false)) and (int(answer.get("vault", -1)) !=
				int(before.get("vault", -2)) or int(answer.get("pocket", -1)) != int(before.get("pocket", -2))):
			problems.append("cash changed: before %s/%s, after %s/%s" % [str(before.get("pocket")),
				str(before.get("vault")), str(answer.get("pocket")), str(answer.get("vault"))])
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("summary on the hub and Bank account; no Deposit or Withdraw; a phone move is refused", data)


func _check_provenance() -> Dictionary:
	var since := _watch_results.size()
	if not net.request("bank_watch_selftest", {}):
		return _fail("could not ask bank_watch_selftest (RP not active)")
	var waited := 0.0
	while waited < TIMEOUT and _watch_results.size() == since:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _watch_results.size() == since:
		return _fail("no bank_watch_selftest_result within %.0f s" % TIMEOUT)
	var d: Variant = _watch_results[since]
	if not d is Dictionary:
		return _fail("bank_watch_selftest_result is not an object", {"got": d})
	var seen: Array = []
	for r: Variant in (d as Dictionary).get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String(r.get("name", "")))
		if not bool(r.get("ok", false)):
			return _fail("%s: %s" % [r.get("name", "?"), r.get("detail", "")], d)
	for want: String in WATCH_CHECKS:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("deposit and payment rules pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_bank_leads() -> Dictionary:
	var since := _lead_answers.size()
	if not net.request("police", {"op": "bank_leads"}):
		return _fail("could not ask police bank_leads (RP not active)")
	var waited := 0.0
	while waited < TIMEOUT and _lead_answers.size() == since:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _lead_answers.size() == since:
		return _fail("no answer to police bank_leads within %.0f s" % TIMEOUT)
	var a: Dictionary = _lead_answers[since]
	if a.has("result"):
		var res: Variant = a["result"]
		if res is Dictionary and not bool((res as Dictionary).get("ok", true)) \
				and String((res as Dictionary).get("reason", "")) != "":
			return _pass("refused: %s" % (res as Dictionary)["reason"], a)
		return _fail("police_result without a refusal reason", a)
	var leads: Variant = a.get("leads")
	if not leads is Dictionary or not (leads as Dictionary).get("rows") is Array:
		return _fail("police_bank_leads without rows", a)
	for row: Variant in (leads as Dictionary)["rows"]:
		if not row is Dictionary or String((row as Dictionary).get("name", "")) == "" \
				or String((row as Dictionary).get("why", "")) == "":
			return _fail("a lead row without name or why", a)
		for key: String in PLACE_KEYS:
			if (row as Dictionary).has(key):
				return _fail("a lead row carries a place key: %s" % key, a)
	return _pass("%d lead(s), none with a place" % ((leads as Dictionary)["rows"] as Array).size(), a)


## Every FUTURE_KEYS key anywhere in a message (dictionaries and arrays, all the way down).
func _future_keys(value: Variant) -> Array:
	var out: Array = []
	if value is Dictionary:
		for key: Variant in value:
			if FUTURE_KEYS.has(String(key)):
				out.append(String(key))
			out.append_array(_future_keys((value as Dictionary)[key]))
	elif value is Array:
		for item: Variant in value:
			out.append_array(_future_keys(item))
	return out


# ------------------------------------------------------------------ helpers

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _phone() -> Object:
	return UIManager.find_window(&"phone") if UIManager != null else null


func _layout() -> Object:
	return Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null


func _view(piece: String) -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var node: Variant = (views as Dictionary).get(piece) if views is Dictionary else null
	return node if node is Object else null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
