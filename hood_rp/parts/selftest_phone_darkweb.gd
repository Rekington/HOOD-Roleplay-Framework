extends Node
## Tester checks for the Dark web and the KASTEL Network on the phone kit (J55: views/darkweb.gd), run by
## parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/darkweb.md, docs/kastel_network.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## It draws made-up server answers: while a check runs the app talks to FakeNet, which writes its requests down and
## sends nothing, so no coin, share, licence, contract or heist is touched. The app gets its own net and everything the
## server had told it back after. The server's side is in parts/selftest_kastelapp.gd.
##
## Checks (CHECKS, in game with RP on; on a real police phone all but phonedarkweb_police skip):
##   phonedarkweb_citizen   the Dark web: the front's buttons, Contracts, one contract, Heists and one heist open, each
##                          under its own name, fit the screen, and Back goes one screen back at a time, then out.
##   phonedarkweb_kastel    the KASTEL Network: red title and bar; balance, then the actions, then the graph and
##                          Transaction history, then the Dark web's buttons; every screen opens and Back comes back.
##   phonedarkweb_quote     a coin trade asks for its quote, shows it, and only Confirm sends the trade, at the quoted
##                          fill; a refused quote has no Confirm; a share trade shows its numbers before Confirm; cover
##                          all is all.
##   phonedarkweb_long      worst case long names and numbers on every screen of both faces: nothing cut or off screen.
##   phonedarkweb_shutout   the gang shut-out's text is first on the front, and goes when it ends.
##   phonedarkweb_search    quick search has the Dark web's screens, the KASTEL's only downstairs, and a pick opens its
##                          screen.
##   phonedarkweb_police    the phone turns police with a KASTEL screen open: the app is left, draws nothing, forgets
##                          what it knew, has no search rows, is not KASTEL and takes no new server news to the screen.

const CHECKS := ["phonedarkweb_citizen", "phonedarkweb_kastel", "phonedarkweb_quote", "phonedarkweb_long",
	"phonedarkweb_shutout", "phonedarkweb_search", "phonedarkweb_police"]
const SELFTEST_ARG := "--hood-rp-selftest="
const APP_ID := "hood_rp_darkweb"
const SCREEN := Vector2(320, 426)
const LONG := "Extraordinarily complicated warehouse distribution agreement in Brookhatten"
const SHUT := "Your gang is marked traitorous. The network is closed to you for 3 days."
## What the server told the app: put back after a check.
const KEPT: Array[StringName] = [&"_state", &"_heists", &"_crypto", &"_ks", &"_stash", &"_shut", &"_unlocked",
	&"_inside", &"_lic_status", &"_crypto_status", &"_ks_status"]


## Stands in for the RP net while a check runs: every feature on, requests written down and never sent.
class FakeNet extends Node:
	var active := true
	var sent: Array = []

	func feature_on(_feature: String) -> bool:
		return true

	func request(channel: String, data: Variant = {}) -> bool:
		sent.append([channel, data])
		return true

	func count(channel: String) -> int:
		return sent.filter(func(row: Array) -> bool: return row[0] == channel).size()


var hood
var net: Node
var _on := false
var _fake: FakeNet
var _bad: Array[String] = []
var _walked: Array = []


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
	if not net.active:
		return _skip("RP is not active")
	if not net.feature_on("darkweb"):
		return _skip("darkweb is off")
	var app := _app()
	var layout := _layout()
	if _phone() == null or app == null or layout == null:
		return _fail("no phone window, or views/darkweb.gd or phone_layout.gd is not running")
	var police := bool(layout.call(&"police_phone"))
	if police and check != "phonedarkweb_police":
		return _skip("a police phone has no Dark web")
	var was_open := bool(_phone().get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(_phone().get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	_bad = []
	_walked = []
	var kept := {}
	for key: StringName in KEPT:
		kept[key] = app.get(key)
	_fake = FakeNet.new()
	add_child(_fake)
	app.set(&"net", _fake)
	if police:   # an officer's phone: a citizen's for a moment, so the check can watch it turn
		layout.call(&"set_police_phone", false)
	await _frames(2)
	var detail: String = await _run(check)
	_phone().call(&"show_page", &"menu")
	app.set(&"net", net)
	layout.call(&"set_police_phone", police)
	app.set(&"_inside", kept[&"_inside"])
	app.set(&"_unlocked", kept[&"_unlocked"])
	app.call(&"_check_kastel")
	app.call(&"_forget")
	for key: StringName in KEPT:
		app.set(key, kept[key])
	app.call(&"_refresh")
	_fake.queue_free()
	_fake = null
	await _frames(2)
	if not was_open:
		UIManager.close(&"phone")
	if not _bad.is_empty():
		return _fail("; ".join(PackedStringArray(_bad)), {"walked": _walked})
	return _pass(detail, {"walked": _walked})


func _run(check: String) -> String:
	match check:
		"phonedarkweb_citizen":
			return await _check_citizen()
		"phonedarkweb_kastel":
			return await _check_kastel()
		"phonedarkweb_quote":
			return await _check_quote()
		"phonedarkweb_long":
			return await _check_long()
		"phonedarkweb_shutout":
			return await _check_shutout()
		"phonedarkweb_search":
			return await _check_search()
		"phonedarkweb_police":
			return await _check_police()
	_bad.append("no check named %s" % check)
	return ""


# ------------------------------------------------------------------ the checks

func _check_citizen() -> String:
	var app := _app()
	_feed(false, false)
	await _open_app()
	await _look("home", "Dark web")
	if (_entry().get("bar") as Control).visible:
		_bad.append("the Dark web has the KASTEL bar")
	for id: String in ["Contracts", "Heists"]:
		if _button(id) == null:
			_bad.append("no %s button on the front" % id)
	await _press("Contracts")
	await _look("jobs", "Contracts")
	app.call(&"_open_job", "a")
	await _look("jobs", "Warehouse raid")
	for id: String in ["Me", "Gang"]:
		if _button(id) == null:
			_bad.append("a contract has no %s button" % id)
	await _press("Me")
	if _fake.count("darkweb_join") != 1:
		_bad.append("Put my name in sent nothing")
	await _back()
	await _look("jobs", "Contracts")
	await _back()
	await _look("home", "Dark web")
	await _press("Heists")
	await _look("heists", "Heists")
	app.call(&"_open_heist", "h1")
	await _look("heists", "Harbour vault")
	await _back()
	await _look("heists", "Heists")
	await _back()
	await _look("home", "Dark web")
	await _back()
	if not _entry().is_empty():
		_bad.append("Back on the first screen did not leave the app")
	return "every Dark web screen opens under its name, Back goes one at a time"


func _check_kastel() -> String:
	var app := _app()
	_feed(true, false)
	await _open_app()
	await _look("home", "KASTEL Network")
	var entry := _entry()
	if entry.is_empty():
		return ""
	if not (entry["bar"] as Control).visible or (entry["bar"] as Control).size.y < 2.0:
		_bad.append("no red bar under the KASTEL title")
	if (entry["title"] as Label).get_theme_color("font_color") != Color(0.86, 0.12, 0.14):
		_bad.append("the KASTEL title is not red")
	var layout := _layout()
	if layout.has_method(&"look") and String(layout.call(&"look")) != "kastel":
		_bad.append("the phone's look is '%s'" % layout.call(&"look"))
	# the Banking layout: the balance, the actions, the graph and the history, then the Dark web
	if _place("Licences") >= 0:
		_bad.append("the front still has Licences (J35: no illegal licences)")
	var at := -1
	for want: String in ["Coins on the blockchain", "Pocket cash", "Illegal banking", "Crypto", "Stocks", "chart:coins",
			"Transaction history", "DARK WEB", "Contracts"]:
		var found := _place(want)
		if found < 0:
			_bad.append("the front has no '%s'" % want)
		elif found < at:
			_bad.append("'%s' is out of order on the front" % want)
		at = maxi(at, found)
	for step: Array in [["Bank", "bank", "Illegal banking"], ["Crypto", "crypto", "Crypto"], ["Stocks", "stocks", "Stocks"]]:
		await _press(step[0])
		await _look(step[1], step[2])
		await _back()
		await _look("home", "KASTEL Network")
	await _walk_kastel("Chromium", "Harbour Boys")
	if _fake.count("crypto_trade") + _fake.count("kastel_stocks_trade") > 0:
		_bad.append("walking the screens traded something")
	_feed(false, false)   # back up the stairs
	await _look("home", "Dark web")
	if app.call(&"kastel") or (_entry()["bar"] as Control).visible:
		_bad.append("up top it is still the KASTEL Network")
	return "every KASTEL screen opens under its name, laid out like Banking, Back comes back"


## Every KASTEL screen below the front's buttons, in and out.
func _walk_kastel(coin: String, company: String) -> void:
	var app := _app()
	var home := "KASTEL Network"
	app.call(&"_go", "history")
	await _look("history", "Transaction history")
	if _place("chart:coins") < 0:
		_bad.append("the history has no graph")
	await _back()
	await _look("home", home)
	app.call(&"_go", "crypto")
	await _look("crypto", "Crypto")
	for step: Array in [["trades", "Recent transactions"], ["news", "Word downstairs"]]:
		app.call(&"_go", step[0])
		await _look(step[0], step[1])
		await _back()
		await _look("crypto", "Crypto")
	app.call(&"_open_coin", "chrome")
	await _look("coin", coin)
	for step: Array in [["price", "Price"], ["days", "Last days"], ["supply", "Supply"]]:
		app.call(&"_open_detail", step[0], "coin")
		await _look(step[0], step[1])
		await _back()
		await _look("coin", coin)
	await _press("Sell")
	await _look("amount", "")
	await _back()
	await _look("coin", coin)
	await _back()
	await _look("crypto", "Crypto")
	await _back()
	await _look("home", home)
	app.call(&"_go", "stocks")
	await _look("stocks", "Stocks")
	app.call(&"_open_company", "hbs")
	await _look("company", company)
	for step: Array in [["price", "Price"], ["days", "Last days"]]:
		app.call(&"_open_detail", step[0], "company")
		await _look(step[0], step[1])
		await _back()
		await _look("company", company)
	app.call(&"_open_orders")
	await _look("orders", "")
	for id: String in ["Stop5", "Stop10", "Stop20", "Take5", "Take10", "Take20"]:
		if _button(id) == null:
			_bad.append("Orders has no %s" % id)
	await _back()
	await _look("company", company)
	await _press("Cover")
	await _look("amount", "")
	await _press("Pick1")
	app.call(&"_submit_amount")
	await _look("s_confirm", "Confirm")
	await _back()
	await _look("amount", "")
	await _back()
	await _look("company", company)
	await _back()
	await _look("stocks", "Stocks")
	await _back()
	await _look("home", home)


func _check_quote() -> String:
	var app := _app()
	_feed(true, false)
	await _open_app()
	app.call(&"_open_coin", "chrome")
	await _look("coin", "Chromium")
	await _press("Buy")
	await _look("amount", "")
	app.call(&"_submit_amount")
	if String(app.call(&"view")) != "amount" or _fake.count("crypto_quote") > 0:
		_bad.append("an empty amount went through")
	await _press("Pick1")
	app.call(&"_submit_amount")
	await _look("quote", "Confirm")
	if _fake.count("crypto_quote") != 1 or _button("Confirm") != null:
		_bad.append("Check the price did not wait for a quote")
	app.set(&"_quote", {"ok": false, "why": "The exchange holds none."})
	app.call(&"_refresh")
	await _look("quote", "Confirm")
	if _button("Confirm") != null:
		_bad.append("a refused quote can be confirmed")
	_quote(1)
	await _look("quote", "Confirm")
	for want: String in ["Price now", "Price after", "At the exchange", "Supply, unchanged", "Network"]:
		if _place(want) < 0:
			_bad.append("the quote has no '%s'" % want)
	if _fake.count("crypto_trade") > 0:
		_bad.append("a coin was traded before Confirm")
	await _press("Confirm")
	await _look("coin", "Chromium")
	var trades := _fake.sent.filter(func(row: Array) -> bool: return row[0] == "crypto_trade")
	if trades.size() != 1 or not is_equal_approx(float((trades[0][1] as Dictionary).get("fill", 0.0)), 1234.56):
		_bad.append("Confirm did not send one trade at the quoted fill: %s" % str(trades))
	if not ((_entry()["status"] as Label).is_visible_in_tree()):
		_bad.append("the trade's answer line does not show")
	app.call(&"_open_company", "hbs")
	await _press("Cover")
	await _press("All")
	if int(app.call(&"amount_count")) != 0:
		_bad.append("cover All is not all")
	app.call(&"_submit_amount")
	await _look("s_confirm", "Confirm")
	if _fake.count("kastel_stocks_trade") > 0:
		_bad.append("shares were traded before Confirm")
	await _press("Confirm")
	if _fake.count("kastel_stocks_trade") != 1:
		_bad.append("Confirm did not send the share trade")
	return "no trade goes out before its numbers and Confirm"


func _check_long() -> String:
	var app := _app()
	_feed(false, true)
	await _open_app()
	await _look("home", "Dark web")
	await _press("Contracts")
	await _look("jobs", "Contracts")
	app.call(&"_open_job", "a")
	await _look("jobs", LONG)
	await _back()
	await _back()
	await _press("Heists")
	await _look("heists", "Heists")
	app.call(&"_open_heist", "h1")
	await _look("heists", LONG)
	await _back()
	await _back()
	_feed(true, true)
	await _look("home", "KASTEL Network")
	app.call(&"_go", "bank")
	await _look("bank", "Illegal banking")
	await _back()
	await _walk_kastel(LONG, LONG)
	app.call(&"_open_amount", "coin", "chrome", "buy")
	app.call(&"_set_amount", "1000")
	app.call(&"_submit_amount")
	_quote(1000)
	await _look("quote", "Confirm")
	return "long names and numbers are whole on every screen"


func _check_shutout() -> String:
	var app := _app()
	_feed(false, false)
	app.set(&"_shut", SHUT)
	await _open_app()
	await _look("home", "Dark web")
	var list := _entry().get("list") as Node
	var first: Label = list.get_child(0) as Label if list != null and list.get_child_count() > 0 else null
	if first == null or first.text != SHUT or not first.is_visible_in_tree():
		_bad.append("the shut-out is not the first line")
	app.set(&"_shut", "")
	app.call(&"_refresh")
	await _look("home", "Dark web")
	if _texts().has(SHUT):
		_bad.append("the shut-out stays after it ended")
	return "the shut-out text is on top, and goes when it ends"


func _check_search() -> String:
	var app := _app()
	_feed(false, false)
	await _open_app()
	var ids := _row_ids(app.call(&"_search_rows"))
	for want: String in ["darkweb_contracts", "darkweb_heists"]:
		if not ids.has(want):
			_bad.append("search has no %s" % want)
	for id: String in ids:
		if id.begins_with("kastel_"):
			_bad.append("search has %s up top" % id)
	_feed(true, false)
	var rows: Array = app.call(&"_search_rows")
	ids = _row_ids(rows)
	for want: String in ["kastel_bank", "kastel_crypto", "kastel_stocks", "kastel_history"]:
		if not ids.has(want):
			_bad.append("search has no %s downstairs" % want)
	if ids.has("kastel_licences"):
		_bad.append("search still has the illegal licences")
	_phone().call(&"show_page", &"menu")
	await _frames(4)
	for row: Dictionary in rows:
		if String(row["id"]) == "kastel_history":
			(row["go"] as Callable).call(_phone())
	await _frames(14)
	await _look("history", "Transaction history")
	return "the app's screens are in the search and open from it"


func _check_police() -> String:
	var app := _app()
	var layout := _layout()
	_feed(true, false)
	await _open_app()
	app.call(&"_go", "crypto")
	await _look("crypto", "Crypto")
	var entry := _entry()
	if entry.is_empty():
		return ""
	layout.call(&"set_police_phone", true)
	await _frames(6)
	if (entry["page"] as Control).is_visible_in_tree():
		_bad.append("the Dark web stays open on a police phone")
	_nothing_on(entry, "turned police")
	if app.call(&"kastel") or not (app.call(&"kastel_rows") as Array).is_empty() or String(app.call(&"app_label")) != "Dark web":
		_bad.append("a police phone is still the KASTEL Network")
	if layout.has_method(&"look") and String(layout.call(&"look")) == "kastel":
		_bad.append("a police phone keeps the KASTEL look")
	if not (app.call(&"_search_rows") as Array).is_empty():
		_bad.append("a police phone's search has the Dark web's screens")
	for key: StringName in [&"_crypto", &"_ks", &"_stash", &"_state", &"_heists"]:
		if not (app.get(key) as Dictionary).is_empty():
			_bad.append("a police phone still holds %s" % key)
	if bool(layout.call(&"can_open", _phone(), APP_ID)):
		_bad.append("a police phone can open the Dark web")
	layout.call(&"open_app", _phone(), APP_ID)
	await _frames(4)
	if (entry["page"] as Control).is_visible_in_tree():
		_bad.append("open_app leads to the Dark web on a police phone")
	_feed(true, false)   # news from the server that was still on its way
	await _frames(4)
	_nothing_on(entry, "sent news")
	layout.call(&"set_police_phone", false)
	await _frames(4)
	return "a phone that turns police leaves the app and shows none of it"


func _nothing_on(entry: Dictionary, when: String) -> void:
	for child: Node in (entry["list"] as Node).get_children():
		if not child.is_queued_for_deletion():
			_bad.append("%s: the page still has rows" % when)
			break
	if (entry["title"] as Label).text != "" or (entry["head"] as Control).visible or (entry["bar"] as Control).visible \
			or (entry["status"] as Label).text != "":
		_bad.append("%s: the page still has a title, a bar or a status line" % when)


# ------------------------------------------------------------------ made-up server answers

## The app as the server would have it: up top or downstairs, with short or worst case long texts.
func _feed(down: bool, long: bool) -> void:
	var app := _app()
	var big := 987654321
	app.set(&"_inside", down)
	app.set(&"_unlocked", down)
	app.set(&"_shut", "")
	app.call(&"_check_kastel")
	app.set(&"_state", {"gang": "g1", "gang_name": LONG if long else "Testers", "police": false, "draws_per_day": 4,
		"holding": {"job": "z", "name": LONG, "start_at": LONG, "as_gang": true} if long else {},
		"jobs": [{"job": "a", "name": LONG if long else "Warehouse raid", "pool": 128 if long else 3, "next_draw": 64800,
			"mine": long, "gang": long, "hold": long},
			{"job": "b", "name": "Van job", "pool": 0, "next_draw": 21600, "mine": false, "gang": false, "hold": false}]})
	app.set(&"_heists", {"on": true, "gang": "g1", "police": false, "near": 30, "busy": "",
		"run": {}, "plan": {"heist": "h1", "name": LONG, "leader": LONG, "leader_me": true, "in": true, "min": 2, "max": 4,
			"size": 4, "left_s": 600, "crew": [LONG, LONG, "Al", "Bo"]} if long else {},
		"heists": [{"id": "h1", "name": LONG if long else "Harbour vault", "area": LONG if long else "Harbour",
			"stars": "*****", "profit": [big, big] if long else [6000, 9000], "blurb": LONG, "why": "", "crew": [2, 4],
			"time": "Night only, 20 minutes" if long else "20 min", "bags": 6, "security": LONG if long else "Guards",
			"alarm": true, "gear": [{"label": LONG if long else "Drill", "need": 2, "have": 1}]}]})
	app.set(&"_stash", {"rows": [{}, {}], "slots": 24, "owned": true})
	var days := [{"day": 1, "price": 10.0}, {"day": 2, "price": 99999.5 if long else 12.5},
		{"day": 3, "price": 20.0, "low": 1.0, "bailout": true}]
	var u := 987654321987 if long else 2500000
	var tag := "CHRM"
	app.set(&"_crypto", {"ok": true, "day": 3, "cash": big if long else 900, "total": big if long else 3000, "at_counter": true,
		"carried": [{"id": "chrome", "name": "Chromium", "tag": tag, "u": u, "worth": big if long else 100}],
		"coins": [{"id": "chrome", "name": LONG if long else "Chromium", "tag": tag, "price": 99999.99 if long else 1200.5,
			"market_price": 1300.0, "change": -0.123, "held": u, "value": big if long else 3000, "paid": big if long else 2000,
			"wallets": u, "network": 123.4, "book": u, "supply": u, "full_at": u, "mined": u, "sold": u, "bought": u,
			"adoption": 0.5, "floor": 5.0, "base": 10.0, "pressure": -0.25, "devaluing": 2, "history": days,
			"about": LONG if long else ""}],
		"news": [{"id": "chrome", "name": LONG if long else "Chromium", "day": 3, "up": false, "text": LONG},
			{"id": "chrome", "name": "Chromium", "day": 2, "up": false, "bailout": true, "text": "Relaunched."}],
		"trades": [{"id": "chrome", "tag": tag, "side": "buy", "u": u, "fill": 99999.99 if long else 1200.5, "day": 3, "yours": true},
			{"id": "chrome", "tag": tag, "side": "sell", "u": 1000000, "fill": 1190.0, "day": 2, "yours": false}]})
	var milli := 987654321 if long else 5000
	app.set(&"_ks", {"ok": true, "cash": big if long else 900, "total": big if long else 300, "margin": 0.5, "fee": 0.03,
		"min_fee": 1, "at_counter": true, "companies": [{"id": "hbs", "name": LONG if long else "Harbour Boys", "tag": "HBS",
			"price": 99999.99 if long else 50.25, "change": 0.05, "held": 0, "short": milli, "short_back": big if long else 120,
			"short_at": 60.0, "short_col": 150, "short_sold": 300.0, "forced": 99999.99 if long else 90.0,
			"stop": 55.28, "take": 0.0, "floor": 5.0, "base": 25.0, "danger": true, "history": days,
			"about": LONG if long else ""},
			{"id": "lgh", "name": "Greatest Hits", "tag": "LGH", "price": 20.0, "change": -0.02, "held": milli,
			"value": big if long else 100, "paid": big if long else 80, "short": 0, "history": days}],
		"news": [{"id": "hbs", "name": "Harbour Boys", "day": 3, "up": true, "text": LONG}]})
	app.call(&"_refresh")


func _quote(coins: int) -> void:
	var app := _app()
	app.set(&"_quote", {"ok": true, "id": "chrome", "side": "buy", "coins": coins, "u": coins * 1000000, "fill": 1234.56,
		"money": 1235 * coins, "price": 1200.5, "after": 1269.25, "change": 0.0573, "book": 987654321987,
		"book_after": 987654321987 - coins * 1000000, "supply": 987654321987, "network": 123.4})
	app.call(&"_refresh")


# ------------------------------------------------------------------ helpers

func _open_app() -> void:
	var layout := _layout()
	if layout.has_method(&"clear_came_from"):
		layout.call(&"clear_came_from")
	_phone().call(&"show_page", &"menu")
	await _frames(3)
	layout.call(&"open_app", _phone(), APP_ID)
	await _frames(6)
	if _entry().is_empty() and layout.has_method(&"lock_reason") and String(layout.call(&"lock_reason", APP_ID)) != "":
		if not (hood.phone.has_method(&"_app_pressed") and hood.phone._app_pressed(_phone(), StringName(APP_ID))):
			_phone().call(&"show_page", StringName(APP_ID))   # an officer on duty: the icon is locked, the page still builds
		await _frames(6)


## The app's page that is on the screen now, {} when it is not.
func _entry() -> Dictionary:
	for entry: Dictionary in _app().get(&"_pages"):
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return entry
	return {}


func _button(id: String) -> Button:
	var list := _entry().get("list") as Node
	if list == null:
		return null
	for btn: Node in list.find_children(id, "Button", true, false):
		if not btn.is_queued_for_deletion():
			return btn as Button
	return null


func _press(id: String) -> void:
	var btn := _button(id)
	if btn == null or btn.disabled:
		_bad.append("no %s button to press on '%s'" % [id, _app().call(&"view")])
		return
	btn.pressed.emit()
	await _frames(4)


func _back() -> void:
	_phone().call(&"_back_step")
	await _frames(4)


## Where something is on the screen, in what the app says it drew: a row's title, a HEADING, "chart:key"; -1 = nowhere.
func _place(what: String) -> int:
	var rows: Array = _app().call(&"drawn")
	for i in rows.size():
		var row: Dictionary = rows[i]
		if String(row.get("title", "")) == what or String(row.get("section", "")) == what \
				or "chart:" + String(row.get("chart", "")) == what:
			return i
	return -1


func _texts() -> Array:
	var out: Array = []
	var list := _entry().get("list") as Node
	if list != null:
		for l: Node in list.find_children("*", "Label", true, false):
			out.append((l as Label).text)
	return out


func _row_ids(rows: Array) -> Array:
	return rows.map(func(r: Dictionary) -> String: return String(r["id"]))


## The screen that shows: is it the one, under its name ("" = any), has it rows, and is every one whole and on it?
func _look(want: String, title: String) -> void:
	await _frames(5)
	var view := String(_app().call(&"view"))
	_walked.append(view)
	var entry := _entry()
	if entry.is_empty():
		_bad.append("'%s': the app is not on the screen" % want)
		return
	var head := entry["title"] as Label
	if view != want:
		_bad.append("'%s' shows, want '%s'" % [view, want])
	if (title != "" and head.text != hood.t(title)) or head.text == "":
		_bad.append("'%s': the header says '%s', want '%s'" % [want, head.text, title])
	_whole(head, want)
	var status := entry["status"] as Label
	if (entry["status_box"] as Control).visible != (status.text != ""):
		_bad.append("'%s': the status line shows empty, or is hidden with words" % want)
	var rows := 0
	for child: Node in (entry["list"] as Node).get_children():
		var c := child as Control
		if c == null or c.is_queued_for_deletion():
			continue
		rows += 1
		if not c.is_visible_in_tree() or c.size.x < 100.0 or c.size.y < 4.0 or c.get_global_rect().end.x > SCREEN.x + 0.5 \
				or c.global_position.x < -0.5:
			_bad.append("'%s': row %d is %s at %s" % [want, rows, c.size, c.global_position])
		if c is Label:
			_whole(c as Label, want)
		for l: Node in c.find_children("*", "Label", true, false):
			_whole(l as Label, want)
		for b: Node in c.find_children("*", "Button", true, false) + ([c] if c is Button else []):
			var btn := b as Button
			if btn.size.x < 24.0 or btn.size.y < 18.0:
				_bad.append("'%s': a button is %s" % [want, btn.size])
	if rows == 0:
		_bad.append("'%s' is empty" % want)


## No line hidden, nothing past the screen's edge, and inside its button.
func _whole(l: Label, want: String) -> void:
	if l.text.strip_edges() == "" or not l.is_visible_in_tree() or l.clip_text:
		return
	if l.autowrap_mode != TextServer.AUTOWRAP_OFF and l.get_line_count() > l.get_visible_line_count():
		_bad.append("'%s': '%s' shows %d of %d lines" % [want, l.text, l.get_visible_line_count(), l.get_line_count()])
	var rect := l.get_global_rect()
	if rect.end.x > SCREEN.x + 0.5 or rect.position.x < -0.5:
		_bad.append("'%s': '%s' runs off the screen" % [want, l.text])
	var at: Node = l.get_parent()
	while at != null and not at is ScrollContainer:
		if at is Button:
			if not (at as Button).get_global_rect().grow(0.5).encloses(rect):
				_bad.append("'%s': '%s' leaves its button" % [want, l.text])
			return
		at = at.get_parent()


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


func _layout() -> Object:
	return _meta(&"hood_rp_phone")


func _app() -> Object:
	return _meta(&"hood_rp_darkweb")


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
