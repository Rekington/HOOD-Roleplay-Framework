extends Node
## Dark web app on the in-game phone (feature switch `darkweb`; server: hood_rp_server/modules/darkweb.gd, design in
## docs/darkweb.md), and the KASTEL Network app it turns into downstairs at the Lucky 14 (docs/kastel_network.md). MIT
## License, Copyright (c) 2026 Rekington. Registered as `hood_rp_darkweb`; built from the phone kit (J55,
## docs/phone_kit.md, views/phone_row.gd): one header, one button size, tight rows, graphs, no filler lines.
##
## One slot, three faces: the Dark web (citizens), the KASTEL Network (downstairs), the Police app (views/police.gd; a
## police phone has no Dark web at all: phone_layout.gd ILLEGAL_APPS, and this view draws nothing and forgets what it
## knew as soon as the phone turns police).
##
## The Dark web's first screen: the gang shut-out if there is one, what is yours right now (a contract, a heist, a buyer
## on the line), then the buttons:
##   - Black Market: the ILLEGAL goods market, drawn by views/market.gd (Engine meta `hood_rp_market`, server
##     modules/market.gd) into our page: attach, open, back, fill, summary, ticking.
##   - Contracts: the criminal jobs by draw: a row per job with its pool, next draw and your state (In, Gang in, On
##     hold, Yours, Open), never whose names; one job: put your name or your gang's in or take it out.
##   - Heists (server modules/heists.gd, docs/heists.md), while the server has `heists` on: a row per heist; one heist
##     shows the crew's buttons (plan, join, leave, start, call off) and what the game's Mission Planner shows.
##     Requests `heists_open` {}, `heists_plan` {heist}, `heists_join` / `heists_leave` / `heists_start` /
##     `heists_abort` {}; the server answers with `heists_state`.
##
## KASTEL Network (G1, Rekington 2026-12-11; the Banking layout, J55): downstairs at the Lucky 14 (the server's
## underground_state says inside and not jammed) for a character who met the cashier (J25, kastel_access {unlocked}) the
## icon reads "KASTEL Network" (phone_layout.gd set_app_label), the page's title is red over a red and darker red bar and
## the home screen takes the criminal look (set_look "kastel"). Its first screen is laid out like Economy's Banking:
##   the balance    banked coins, wallets on you, shares, pocket cash
##   the actions    Illegal banking (the Lucky 14 stash, views/stash_window.gd ask_open(true), stash_open {app: true}),
##                  Crypto, Stocks
##   the history    what the banked coins sold for over time, and Transaction history (your trades among the exchange's
##                  recent ones, under the same graph)
##   the Dark web   the same buttons as on the street
##   - Crypto (I1, docs/crypto.md): your banked coins on top, the wallets you carry (J87, to look at only), the three
##     coins, the exchange's Recent transactions (nobody named, yours marked) and the word downstairs. A coin: what you
##     hold, Buy and Sell, its graph, then Price (what moved it), Last days and Supply, each a screen of its own.
##   - Stocks (I1, J63): the illegal stock market (server modules/kastel_stocks.gd) on the legal market's rules, pocket
##     cash, traded here only: your shares on top, the companies; a company has Buy, Sell, Short, Cover and Orders.
##   - Every trade: an amount screen (a box you tap and type into, parts/phone_keys.gd, or quick picks), then a page with
##     the numbers, then Confirm. For coins that page is the server's crypto_quote and Confirm sends crypto_trade with
##     the quoted fill: nothing here can trade a coin without a quote.
## Back walks up one screen at a time. Leaving downstairs turns it back into the Dark web, on its first screen. The first
## talk with a cashier sends kastel_access {open: "crypto"}: once the talk window closes (and the player is still
## downstairs) the phone opens on the crypto screen. A gang marked traitorous (J34) is told why on the first screen
## (kastel_access shut_out.text).
##
## Hooks: Engine.get_meta(&"hood_rp_darkweb") is this node. open_screen(phone, "crypto" | "stocks") (J62): the Lucky 14
## cashier's TRADE COINS / TRADE STOCKS (views/banker.gd), downstairs only. Tester: kastel(), unlocked(), kastel_rows()
## (the actions of the KASTEL first screen), app_label(), view(), open_kastel(screen, id, side, about), type_amount(text),
## amount_count(), and drawn(): what the last fill drew, in order: {title, sub, chip, open} for a row or button (its
## detail line, its value, can it be pressed), {section: "THE HEADING"} in capitals, {field: text} the amount box,
## {chart: key}.
##
## Requests: `darkweb_open` {}, `darkweb_join` / `darkweb_leave` {job, as_gang}, `market_open` {market: "black"} (the
## market's own messages belong to views/market.gd). The server checks everything, answers with an alert
## (parts/alerts.gd) and sends `darkweb_state` (see the server's `_state_for`).

const APP_ID := "hood_rp_darkweb"
const MOD := "hood_rp"
const CHIP_IN := Color(0.36, 0.86, 0.46)
const CHIP_HOLD := Color(0.98, 0.80, 0.16)
const CHIP_YOURS := Color(0.93, 0.92, 0.86)
const CHIP_OPEN := Color(0.62, 0.62, 0.58)
const CHIP_OUT := Color(0.94, 0.42, 0.38)
const MARKET := "black"
const MARKET_META := &"hood_rp_market"
const MARKET_TITLE := "BLACK MARKET"   # views/market.gd TITLE, before it is on the kit
const REDRAW_EVERY := 1.0
const META := &"hood_rp_darkweb"
const LABEL_DARK := "Dark web"
const LABEL_KASTEL := "KASTEL Network"
## phone_layout.gd KASTEL_RED / KASTEL_DEEP: the criminal look.
const KASTEL_RED := Color(0.86, 0.12, 0.14)
const KASTEL_DEEP := Color(0.45, 0.04, 0.07)
const KASTEL_VIEWS := ["bank", "history", "crypto", "coin", "quote", "news", "stocks", "days", "price",
	"supply", "trades", "amount", "company", "s_confirm", "orders", "gshares"]   # gshares: views/gang_shares.gd
const OPEN_WAIT_MS := 120000   # J25: how long the first cashier talk may stay open before the phone gives up
const OPEN_DELAY_MS := 1500    # J25: the cashier's talk window arrives just after kastel_access: wait for it first
const AMOUNT_DIGITS := 4   # a typed amount: at most 9999 (the server caps a trade at 1000)
const UNIT := 1000000
const UP := CHIP_IN
const DOWN := CHIP_OUT

var _Row: GDScript
var hood
var net: Node
var _pages: Array[Dictionary] = []   # one per built phone: {page, ui, head, title, bar, status, status_box, list, shown, sum}
var _state := {}                     # the server's last darkweb_state
var _job := ""                       # the job shown on the contracts screens, "" = the list
var _view := "home"                  # "home", "jobs" (contracts), "market", "heists" or one of KASTEL_VIEWS
var _heists := {}                    # the server's last heists_state
var _heist := ""                     # the heist shown in detail, "" = the list
var _redraw_left := 0.0
var _kastel := false                 # downstairs at the Lucky 14: this is the KASTEL Network app
var _inside := false                 # the server's last underground_state: inside and not jammed
var _crypto := {}                    # the server's last crypto_state
var _coin := ""                      # the coin on the "coin" and "quote" screens
var _quote := {}                     # the server's last crypto_quote
var _crypto_status := ""             # the last crypto_result's text
var _stash := {}                     # the server's last stash_contents
var _ks := {}                        # the server's last kastel_stocks_state (the illegal market)
var _ks_status := ""                 # the last kastel_stocks_result's text
var _company := ""                   # the company on the "company" screen
var _focus := "coin"                 # what the "days" and "price" screens are about: "coin" or "company"
var _amount := {}                    # the "amount" screen: {kind: "coin" | "stock", id, side, text, note?}
var _opening := Callable()           # _open_then: the screen to show once the app has opened
var _shut := ""                      # kastel_access shut_out.text: the network is closed to a traitorous gang
var _unlocked := false               # J25: the server's last kastel_access: this character has met the cashier
var _open_to := ""                   # J25: open the phone on this KASTEL screen once the cashier's talk closes
var _open_from := 0                  # msec before which the phone does not try (the talk window is still arriving)
var _open_until := 0                 # msec after which _open_to is dropped
var _open_pick := ""                 # J25: the screen the next on_open shows (set as the phone is asked to open)
var _drawn: Array = []               # what the last fill drew (tester, see the header)


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	var added: bool = hood.phone.add_app({
		"id": APP_ID,
		"label": LABEL_DARK,
		"glyph": &"globe",
		"build": _build,
		"on_open": _on_open,
		"on_back": _on_back,
	}, MOD)
	if not added:
		hood.log_info("the phone can't take apps in this game version: no Dark web app", MOD)
		return
	Engine.set_meta(META, self)
	net.active_changed.connect(func(on: bool) -> void:
		_inside = false
		_unlocked = false
		_shut = ""
		_open_to = ""
		_open_pick = ""
		if on:
			net.request("kastel_access", {})
		_forget()
		_check_kastel()
		_refresh())
	net.on("kastel_access", func(data: Variant) -> void:
		if not data is Dictionary:
			return
		_unlocked = bool((data as Dictionary).get("unlocked", false))
		var shut: Variant = (data as Dictionary).get("shut_out")
		var words := String((shut as Dictionary).get("text", "")) if shut is Dictionary else ""
		if words != _shut:
			_shut = words
			_refresh()
		if String((data as Dictionary).get("open", "")) != "":
			_open_to = String((data as Dictionary)["open"])
			_open_from = Time.get_ticks_msec() + OPEN_DELAY_MS
			_open_until = Time.get_ticks_msec() + OPEN_WAIT_MS
		_check_kastel())
	net.on("underground_state", func(data: Variant) -> void:
		if data is Dictionary:
			_inside = bool((data as Dictionary).get("inside", false)) and not bool((data as Dictionary).get("jammed", false))
			_check_kastel())
	net.on("crypto_state", func(data: Variant) -> void:
		if data is Dictionary:
			_crypto = data
			if _kastel:
				_refresh())
	net.on("crypto_quote", func(data: Variant) -> void:
		if data is Dictionary and _view == "quote":
			_quote = data
			_refresh())
	net.on("crypto_result", func(data: Variant) -> void:
		if data is Dictionary:
			_crypto_status = String((data as Dictionary).get("text", ""))
			if _kastel:
				_refresh())
	net.on("kastel_stocks_state", func(data: Variant) -> void:
		if data is Dictionary:
			_ks = data
			if _kastel:
				_refresh())
	net.on("kastel_stocks_result", func(data: Variant) -> void:
		if data is Dictionary:
			_ks_status = String((data as Dictionary).get("text", ""))
			if _kastel:
				_refresh())
	net.on("stash_contents", func(data: Variant) -> void:
		if data is Dictionary and not bool((data as Dictionary).get("closed", false)):
			_stash = data
			if _kastel:
				_refresh())
	var layout = _layout()
	if layout != null and layout.has_signal(&"police_phone_changed"):
		layout.police_phone_changed.connect(_on_police_phone)
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features":
			if _state.is_empty() and net.feature_on("darkweb"):
				net.request("darkweb_open", {})
			if _heists.is_empty() and net.feature_on("darkweb") and net.feature_on("heists"):
				net.request("heists_open", {})
			_refresh())
	net.on("darkweb_state", func(data: Variant) -> void:
		if data is Dictionary:
			_state = data
			_refresh())
	net.on("heists_state", func(data: Variant) -> void:
		if data is Dictionary:
			_heists = data
			_refresh())
	_add_to_search.call_deferred()   # the search loads after this view


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


func _process(delta: float) -> void:
	if _open_to != "":
		_try_open_to()
	_redraw_left -= delta
	if _redraw_left > 0.0:
		return
	_redraw_left = REDRAW_EVERY
	var market = _market()
	if market == null or not (_view == "market" or _view == "home") or not market.ticking(MARKET):
		return
	for entry: Dictionary in _pages:
		if not is_instance_valid(entry["page"]) or not (entry["page"] as Control).is_visible_in_tree():
			continue
		if _view == "market" and market.tick(MARKET):
			continue   # only the clocks moved
		if _view == "market" or String(entry["sum"]) != str(market.summary(MARKET)):   # home: only when its words changed
			_fill(entry)


## Everything the server told us, and the screen the player was on.
func _forget() -> void:
	_stop_typing()
	_state = {}
	_heists = {}
	_crypto = {}
	_ks = {}
	_stash = {}
	_quote = {}
	_amount = {}
	_crypto_status = ""
	_ks_status = ""
	_job = ""
	_heist = ""
	_coin = ""
	_company = ""
	if _gang_shares() != null:
		_gang_shares().forget()
	_view = "home"


# ------------------------------------------------------------------ the police phone

func _police_phone() -> bool:
	var layout = _layout()
	return layout != null and layout.has_method(&"police_phone") and bool(layout.police_phone())


## The phone became (or stopped being) a police phone: nothing of this app stays on it. Its icon is gone already
## (phone_layout.gd); if its page was up, the phone goes to the app grid.
func _on_police_phone(on: bool) -> void:
	_check_kastel()
	if on:
		_forget()
		_open_to = ""
		_open_pick = ""
	_refresh()
	if not on:
		return
	for entry: Dictionary in _pages:
		if (entry["page"] as Control).is_visible_in_tree():
			entry["ui"].phone.show_page(&"menu")


# ------------------------------------------------------------------ phone hooks

func _build(page: VBoxContainer, ui) -> void:
	var head: Control = _Row.header(LABEL_DARK)
	page.add_child(head)
	var bar := HBoxContainer.new()   # the KASTEL look: a red and darker red bar under the title
	bar.name = "KastelBar"
	bar.add_theme_constant_override("separation", 0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.visible = false
	for c: Color in [KASTEL_RED, KASTEL_DEEP]:
		var light := ColorRect.new()
		light.color = c
		light.custom_minimum_size = Vector2(0, 4)
		light.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		light.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(light)
	page.add_child(bar)
	var status: Label = _Row.para("", CHIP_YOURS, true)   # what the server just said; stays up while the list scrolls
	status.name = "Status"
	var status_box: Control = ui.padded(status, _Row.MARGIN, 6, _Row.MARGIN, 2)
	status_box.visible = false
	page.add_child(status_box)
	var list: VBoxContainer = _Row.column(_Row.list(ui, page))
	page.add_child(_Row.back_hint(ui))
	var entry := {"page": page, "ui": ui, "head": head, "title": head.get_node(^"Pad/Title"), "bar": bar,
		"status": status, "status_box": status_box, "list": list, "shown": "", "sum": ""}
	_pages.append(entry)
	_fill(entry)


func _on_open(_page: Control, _phone) -> void:
	_job = ""
	_heist = ""
	_view = "home"
	_coin = ""
	_quote = {}
	_check_kastel()
	if _open_pick != "" and _kastel and KASTEL_VIEWS.has(_open_pick):
		_view = _open_pick
	_open_pick = ""
	if _police_phone():
		_opening = Callable()
		_refresh()
		return
	if _kastel:
		_ask_kastel()
	if net.feature_on("darkweb"):
		net.request("darkweb_open", {})
		net.request("market_open", {"market": MARKET})
		if net.feature_on("heists"):
			net.request("heists_open", {})
	var run := _opening
	_opening = Callable()
	if run.is_valid():
		run.call()
	_refresh()


func _on_back(_page: Control, _phone) -> bool:
	if _view == "home":
		return false
	match _view:
		"quote":
			_view = "amount"
			_quote = {}
		"s_confirm":
			_view = "amount"
		"orders":
			_view = "company"
		"amount":
			_stop_typing()
			_view = "coin" if String(_amount.get("kind", "")) == "coin" else "company"
			_amount = {}
		"days", "price", "supply":
			_view = _focus
		"coin", "news", "trades":
			_view = "crypto"
		"company":
			_view = "stocks"
		"gshares":
			if _gang_shares() == null or not _gang_shares().back():
				_view = "stocks"
		"market":
			var market = _market()
			if market == null or not market.back(MARKET):
				_view = "home"
		"heists":
			if _heist != "":
				_heist = ""
			else:
				_view = "home"
		"jobs":
			if _job != "":
				_job = ""
			else:
				_view = "home"
		_:
			_view = "home"
	_refresh()
	return true


# ------------------------------------------------------------------ quick search (views/phone_search.gd)

func _add_to_search() -> void:
	var search: Variant = Engine.get_meta(&"hood_rp_phone_search") if Engine.has_meta(&"hood_rp_phone_search") else null
	if search is Object and is_instance_valid(search):
		(search as Object).call(&"add_source", "darkweb", _search_rows)


## The screens this player can open now. Nothing on a police phone (the search asks phone_layout.gd can_open too).
func _search_rows() -> Array:
	var out: Array = []
	if not net.active or _police_phone():
		return out
	if net.feature_on("darkweb"):
		if _market() != null:
			out.append(_search_row("darkweb_market", "Black Market", "buy sell guns drugs illegal", _open_market))
		out.append(_search_row("darkweb_contracts", "Contracts", "criminal jobs draw lenny illegal", _open_jobs))
		if net.feature_on("heists"):
			out.append(_search_row("darkweb_heists", "Heists", "crew plan gang illegal", _open_heists))
	var words := {"bank": ["Illegal banking", "stash casino"], "crypto": ["Crypto", "coins wallet exchange"],
		"stocks": ["KASTEL stocks", "shares companies"]}
	var rows := kastel_rows()
	for id: String in rows:
		out.append(_search_row("kastel_" + id, String(words[id][0]), String(words[id][1]), _go.bind(id)))
	if rows.has("crypto"):
		out.append(_search_row("kastel_history", "KASTEL transaction history", "coins trades moves", _go.bind("history")))
	return out


func _search_row(id: String, title: String, words: String, run: Callable) -> Dictionary:
	return {"id": id, "title": hood.t(title), "app": APP_ID, "words": words,
		"go": func(phone) -> void: _open_then(phone, run)}


## Open this app on `phone`, then one of its screens (our on_open, which starts on the first screen, runs it).
func _open_then(phone, run: Callable) -> void:
	_opening = run
	var layout = _layout()
	if layout != null and layout.has_method(&"open_app"):
		layout.open_app(phone, APP_ID)
	if not _opening.is_valid():
		return   # on_open has shown it
	run.call()   # shown now; if the app opens a moment later, on_open shows it again
	for i in 10:
		await get_tree().process_frame
	_opening = Callable()


# ------------------------------------------------------------------ drawing

func _refresh() -> void:
	_pages = _pages.filter(func(entry: Dictionary) -> bool: return is_instance_valid(entry["page"]))
	for entry: Dictionary in _pages:
		_fill(entry)


func _fill(entry: Dictionary) -> void:
	_drawn = []
	var list: VBoxContainer = entry["list"]
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	(entry["status"] as Label).text = ""
	_draw_screen(entry)
	_settle(entry)


func _draw_screen(entry: Dictionary) -> void:
	if _police_phone():
		_title(entry, "")   # never anything of this app on a police phone
		return
	_title(entry, hood.t(app_label()))
	if not net.active:
		_para(entry, hood.t("The Dark web works on HOOD RP servers only."))
		return
	if KASTEL_VIEWS.has(_view):
		if _kastel:
			_fill_kastel_view(entry)
			return
		_view = "home"   # came back up from downstairs: those screens are the Kastel's
	if _view == "home":
		_fill_home(entry)
		return
	if not net.feature_on("darkweb"):
		_para(entry, hood.t("The Dark web is switched off on this server."))
		return
	match _view:
		"market":
			_fill_market(entry)
		"heists":
			_fill_heists(entry)
		_:
			_fill_contracts(entry)


## After drawing: the look (red title and bar while KASTEL), the status line only when it says something, and a new
## screen starts at the top (the same screen drawn again keeps its place).
func _settle(entry: Dictionary) -> void:
	var title: Label = entry["title"]
	(entry["head"] as Control).visible = title.text != ""
	(entry["bar"] as Control).visible = _kastel
	(entry["status_box"] as Control).visible = (entry["status"] as Label).text != ""
	title.add_theme_color_override("font_color", KASTEL_RED if _kastel else PhoneWindow.FG)
	var shown := "%s|%s" % [_view, title.text]
	if shown == String(entry["shown"]):
		return
	entry["shown"] = shown
	var at: Node = entry["list"]
	while at != null and not at is ScrollContainer:
		at = at.get_parent()
	if at != null:
		(at as ScrollContainer).scroll_vertical = 0


func _title(entry: Dictionary, text: String) -> void:
	_Row.set_header(entry["head"], text)


func _say(entry: Dictionary, text: String) -> void:
	(entry["status"] as Label).text = text


func _put(entry: Dictionary, what: Control) -> void:
	(entry["list"] as VBoxContainer).add_child(what)


## One row of the kit: a button when `press` is given. `detail` only for what the player needs.
func _line(entry: Dictionary, title: String, value := "", colour := CHIP_YOURS, press := Callable(), detail := "") -> void:
	_put(entry, _Row.row(title, value, colour, press, detail))
	_drawn.append({"title": title, "sub": detail, "chip": value, "open": press.is_valid()})


## A set of buttons of one size: [{id, title, press, parts?, selected?}].
func _buttons(entry: Dictionary, entries: Array, columns := 2) -> void:
	if entries.is_empty():
		return
	_put(entry, _Row.grid(entries, {"columns": columns}))
	for e: Dictionary in entries:
		var words := PackedStringArray()
		for part: Array in e.get("parts", []):
			words.append(String(part[0]))
		_drawn.append({"title": String(e["title"]), "sub": "", "chip": " ".join(words), "open": true})


func _action(entry: Dictionary, title: String, press: Callable) -> void:
	_put(entry, _Row.action(title, press))
	_drawn.append({"title": title, "sub": "", "chip": "", "open": true})


func _para(entry: Dictionary, text: String, colour := CHIP_YOURS) -> void:
	_put(entry, _Row.para(text, colour))


## The name of a part of the screen.
func _section(entry: Dictionary, title: String) -> void:
	_put(entry, _Row.head(title))
	_drawn.append({"section": title.to_upper()})


## A number over time (J89, views/phone_chart.gd): not a row, nothing to press but its periods.
func _chart(entry: Dictionary, key: String, opts: Dictionary) -> void:
	_put(entry, _Row.chart(key, opts))
	_drawn.append({"chart": key})


# ------------------------------------------------------------------ the first screen

func _fill_home(entry: Dictionary) -> void:
	if _kastel:
		_fill_kastel_home(entry)
		if not net.feature_on("darkweb"):
			return
		_section(entry, hood.t("Dark web"))
	elif _shut != "":
		_para(entry, _shut, CHIP_OUT)
	if not net.feature_on("darkweb"):
		_para(entry, hood.t("The Dark web is switched off on this server."))
		return
	var buttons: Array = []
	# what is going on now: one tap to it
	var market = _market()
	if market != null:
		market.attach(MARKET, _refresh, _back_to_market)
		var info: Dictionary = market.summary(MARKET)
		entry["sum"] = str(info)
		var chip := String(info.get("chip", ""))
		var parts: Array = []
		if chip.begins_with("$") or chip.contains(":"):   # a buyer's price, or the time left on a deal
			_line(entry, String(info.get("sub", "")), chip, info.get("colour", CHIP_YOURS), _open_market)
		elif chip.is_valid_int() and chip.to_int() > 0:
			parts = [[hood.t("%s for sale") % chip, CHIP_HOLD]]
		buttons.append({"id": "Market", "title": hood.t("Black Market"), "press": _open_market, "parts": parts})
	var holding: Dictionary = _state.get("holding", {})
	if not holding.is_empty():
		var at := String(holding.get("start_at", ""))
		_line(entry, String(holding.get("name", "")), hood.t("Yours"), CHIP_IN, _open_jobs,
			hood.t("See Lenny at %s") % at if at != "" else hood.t("It's in Jobs"))
	var signed := 0
	for row: Dictionary in _state.get("jobs", []):
		if bool(row.get("mine", false)) or bool(row.get("gang", false)):
			signed += 1
	buttons.append({"id": "Contracts", "title": hood.t("Contracts"), "press": _open_jobs,
		"parts": [[hood.t("In %d") % signed, CHIP_IN]] if signed > 0 else []})
	if net.feature_on("heists"):
		var run: Dictionary = _heists.get("run", {})
		var plan: Dictionary = _heists.get("plan", {})
		if not run.is_empty():
			_line(entry, String(run.get("name", "")), hood.t("Live"), CHIP_OUT, _open_heist.bind(String(run.get("heist", ""))),
				_run_progress(run))
		elif not plan.is_empty():
			_line(entry, String(plan.get("name", "")), hood.t("Planned"), CHIP_HOLD,
				_open_heist.bind(String(plan.get("heist", ""))))
		buttons.append({"id": "Heists", "title": hood.t("Heists"), "press": _open_heists})
	if net.feature_on("smallads") and _unlocked:   # herald_smallads: a folded note waits at a Herald counter
		buttons.append({"id": "Words", "title": hood.t("This week's words"),
			"press": func() -> void: net.request("smallads_words_ask", {})})
	_buttons(entry, buttons)


func _open_jobs() -> void:
	_view = "jobs"
	_job = ""
	_refresh()


func _open_heists() -> void:
	_view = "heists"
	_heist = ""
	net.request("heists_open", {})
	_refresh()


# ------------------------------------------------------------------ KASTEL Network (downstairs at the Lucky 14)

func kastel() -> bool:
	return _kastel


func unlocked() -> bool:
	return _unlocked


func app_label() -> String:
	return LABEL_KASTEL if _kastel else LABEL_DARK


## The actions the KASTEL first screen shows now (also what the tester reads), in order.
func kastel_rows() -> Array:
	var out: Array = []
	if not _kastel:
		return out
	if net.feature_on("underground"):
		out.append("bank")
	if net.feature_on("crypto"):
		out.append("crypto")
	if net.feature_on("stocks"):
		out.append("stocks")
	return out


## The tester's view of the screen (see the header), and the screen's name.
func drawn() -> Array:
	return _drawn.duplicate(true)


func view() -> String:
	return _view


## Open a KASTEL screen as a tap would (the tester's hook): "crypto", "stocks", "trades", or with an id "coin" and
## "company"; "days", "price", "supply" open about the coin or company shown last (`about`: "coin" or "company");
## "amount" with id and side. Draws it at once.
func open_kastel(screen: String, id := "", side := "buy", about := "") -> void:
	if not _kastel:
		return
	match screen:
		"coin":
			_open_coin(id)
		"company":
			_open_company(id)
		"days", "price", "supply":
			_open_detail(screen, about if about != "" else _focus)
		"amount":
			_open_amount("coin" if about != "company" else "stock", id, side)
		_:
			_go(screen)


## The Lucky 14 cashier's TRADE COINS or TRADE STOCKS (views/banker.gd, banker_run kastel): open this app on `phone`
## at "crypto" or "stocks". Only downstairs (KASTEL); up top nothing opens.
func open_screen(phone, screen: String) -> void:
	if not ["crypto", "stocks"].has(screen):
		return
	_check_kastel()
	if _kastel:
		_open_then(phone, _go.bind(screen))


func _layout():
	var layout = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return layout if layout != null and is_instance_valid(layout) else null


## KASTEL Network or the Dark web: downstairs (and not jammed) and not a police phone. Renames the icon, sets the
## home screen's look and leaves the Kastel screens when it turns back.
func _check_kastel() -> void:
	var layout = _layout()
	var on: bool = net.active and _inside and not _police_phone() and _unlocked
	if on == _kastel:
		return
	_kastel = on
	if layout != null:
		if layout.has_method(&"set_app_label"):
			layout.set_app_label(APP_ID, hood.t(app_label()))
		if layout.has_method(&"set_look"):
			layout.set_look("kastel", on)
	if not on and KASTEL_VIEWS.has(_view):
		_view = "home"
	_coin = ""
	_quote = {}
	_amount = {}
	_crypto_status = ""
	_ks_status = ""
	_stop_typing()
	if on:
		_ask_kastel()
	_refresh()


## J25: the first cashier talk asked for the phone on a KASTEL screen. Waits for the talk window to close, then opens
## the phone on this app (on_open picks the screen). Waits while the player is not downstairs; dropped after
## OPEN_WAIT_MS or when RP turns off.
func _try_open_to() -> void:
	if Time.get_ticks_msec() > _open_until or not net.active:
		_open_to = ""
		return
	if Time.get_ticks_msec() < _open_from or not _kastel or UIManager == null or not UIManager.gameplay_active \
			or UIManager.has_blocking_window():
		return
	var phone: Object = UIManager.find_window(&"phone")
	var layout = _layout()
	if phone == null or layout == null or not layout.has_method(&"open_app"):
		_open_to = ""
		return
	_open_pick = _open_to
	_open_to = ""
	if not bool(phone.get(&"is_open")):
		UIManager.open(&"phone")
	layout.call_deferred(&"open_app", phone, APP_ID)


func _ask_kastel() -> void:
	if net.feature_on("crypto"):
		net.request("crypto_open", {})
	if net.feature_on("stocks"):
		net.request("kastel_stocks_open", {})


func _go(to: String) -> void:
	_stop_typing()
	_view = to
	_crypto_status = ""
	_ks_status = ""
	match to:
		"crypto", "history":
			net.request("crypto_open", {})
		"stocks":
			net.request("kastel_stocks_open", {})
	_refresh()


## Laid out like Economy's Banking: the balance, the actions, the history with its graph.
func _fill_kastel_home(entry: Dictionary) -> void:
	_balance(entry)
	var buttons: Array = []
	for id: String in kastel_rows():
		match id:
			"bank":
				var parts: Array = []
				if _stash.get("rows") is Array and bool(_stash.get("owned", true)):
					parts = [[hood.t("%d of %d used") % [(_stash["rows"] as Array).size(), int(_stash.get("slots", 24))],
						CHIP_YOURS]]
				buttons.append({"id": "Bank", "title": hood.t("Illegal banking"), "press": _go.bind("bank"), "parts": parts})
			"crypto":
				buttons.append({"id": "Crypto", "title": hood.t("Crypto"), "press": _go.bind("crypto")})
			"stocks":
				buttons.append({"id": "Stocks", "title": hood.t("Stocks"), "press": _go.bind("stocks")})
	_buttons(entry, buttons)
	if kastel_rows().has("crypto"):
		_coins_chart(entry)
		_action(entry, hood.t("Transaction history"), _go.bind("history"))


## What you have down here, each on its row.
func _balance(entry: Dictionary) -> void:
	if net.feature_on("crypto"):
		_line(entry, hood.t("Coins on the blockchain"), _price(float(_crypto.get("total", 0))) if bool(_crypto.get("ok", false)) else "...")
		var carried: Array = _crypto.get("carried", []) if _crypto.get("carried") is Array else []
		if not carried.is_empty():
			var worth := 0
			for w: Variant in carried:
				if w is Dictionary:
					worth += int((w as Dictionary).get("worth", 0))
			_line(entry, hood.t("Wallets on you"), _money(worth))
	if net.feature_on("stocks"):
		_line(entry, hood.t("Shares"), _money(int(_ks.get("total", 0))) if bool(_ks.get("ok", false)) else "...")
	_line(entry, hood.t("Pocket cash"), _money(_cash()))


## What the banked coins would sell for, over time.
func _coins_chart(entry: Dictionary) -> void:
	var opts := {"title": hood.t("Coins on the blockchain")}
	if bool(_crypto.get("ok", false)):
		opts["value"] = int(_crypto.get("total", 0))
	_chart(entry, "coins", opts)


## Your own trades, newest first, under the graph. The exchange keeps only its last trades, everyone's together.
func _fill_history(entry: Dictionary) -> void:
	_title(entry, hood.t("Transaction history"))
	if not _crypto_ready(entry):
		return
	_coins_chart(entry)
	var any := false
	for t: Variant in _crypto.get("trades", []):
		if t is Dictionary and bool((t as Dictionary).get("yours", false)):
			any = true
			_trade_line(entry, t, false)
	_para(entry, hood.t("Older trades drop off the exchange's list.") if any
		else hood.t("No coin trades of yours on the exchange's list."), PhoneWindow.DIM)


func _fill_kastel_view(entry: Dictionary) -> void:
	match _view:
		"bank":
			_fill_bank(entry)
		"history":
			_fill_history(entry)
		"crypto":
			_fill_crypto(entry)
		"coin":
			_fill_coin(entry)
		"quote":
			_fill_quote(entry)
		"news":
			_fill_news(entry)
		"stocks":
			_fill_stocks(entry)
		"days":
			_fill_days(entry)
		"price":
			_fill_price(entry)
		"supply":
			_fill_supply(entry)
		"trades":
			_fill_trades(entry)
		"amount":
			_fill_amount(entry)
		"company":
			_fill_company(entry)
		"s_confirm":
			_fill_s_confirm(entry)
		"orders":
			_fill_orders(entry)
		"gshares":
			if _gang_shares() != null:
				_gang_shares().fill(self, entry)


## Illegal banking: the stash from the phone, anywhere downstairs.
func _fill_bank(entry: Dictionary) -> void:
	_title(entry, hood.t("Illegal banking"))
	if not net.feature_on("underground"):
		_para(entry, hood.t("The casino stash is off on this server."))
		return
	_line(entry, hood.t("Pocket cash"), _money(_cash()))
	if _stash.get("rows") is Array and bool(_stash.get("owned", true)):
		_line(entry, hood.t("In the stash"), hood.t("%d of %d slots") % [(_stash["rows"] as Array).size(),
			int(_stash.get("slots", 24))])
	elif not bool(_stash.get("owned", true)):   # J65: bought at the Lucky 14
		_line(entry, hood.t("Your own stash"), _money(int(_stash.get("price", 0))))
	_action(entry, hood.t("Open the stash"), _open_stash)
	_para(entry, hood.t("Guns, ammo, drugs and contraband. Cash stays in your pockets. It closes when you leave."))


func _open_stash() -> void:
	var stash = Engine.get_meta(&"hood_rp_stash") if Engine.has_meta(&"hood_rp_stash") else null
	if stash != null and stash.has_method(&"ask_open"):
		stash.ask_open(true)
	else:
		net.request("stash_open", {"app": true})


## The coin market's answer is here and says yes; else the screen says what is going on.
func _crypto_ready(entry: Dictionary) -> bool:
	if _crypto.is_empty():
		_para(entry, hood.t("Asking the network..."))
		return false
	if not bool(_crypto.get("ok", false)):
		_para(entry, hood.t(String(_crypto.get("reason", "Nobody trades coins here."))))
		return false
	return true


## Crypto (I1): your banked coins on top (what you hold and what it sells for, each coin opens its page), the wallets in
## your pockets, the three coins, then the exchange.
func _fill_crypto(entry: Dictionary) -> void:
	_title(entry, hood.t("Crypto"))
	if not _crypto_ready(entry):
		return
	if _crypto_status != "":
		_say(entry, hood.t(_crypto_status))
	_section(entry, hood.t("Coins on the blockchain"))
	var held := 0
	for c: Variant in _crypto.get("coins", []):
		if c is Dictionary and int((c as Dictionary).get("held", 0)) > 0:
			var mine: Dictionary = c
			held += 1
			_line(entry, "%s %s" % [_coins(int(mine.get("held", 0))), String(mine.get("tag", ""))],
				_price(float(mine.get("value", 0))), CHIP_YOURS, _open_coin.bind(String(mine.get("id", ""))),
				hood.t("You paid %s") % _money(int(mine.get("paid", 0))))
	if held == 0:
		_line(entry, hood.t("None there"))
	_line(entry, hood.t("Pocket cash"), _money(int(_crypto.get("cash", 0))))
	if held > 0:
		_coins_chart(entry)
	_fill_carried(entry)
	_section(entry, hood.t("Coins"))
	for c: Variant in _crypto.get("coins", []):
		if not c is Dictionary:
			continue
		var coin: Dictionary = c
		var change := float(coin.get("change", 0.0)) * 100.0
		_line(entry, "%s %s" % [String(coin.get("name", "")), String(coin.get("tag", ""))],
			_price(float(coin.get("price", 0.0))), UP if change >= 0.0 else DOWN, _open_coin.bind(String(coin.get("id", ""))),
			hood.t("%s today, %s circulating, network %s rigs") % [_percent(change), _coins(int(coin.get("wallets", 0))),
			_rigs(float(coin.get("network", 0.0)))])
	_section(entry, hood.t("The exchange"))
	var trades: Array = _crypto.get("trades", []) if _crypto.get("trades") is Array else []
	var news: Array = _crypto.get("news", []) if _crypto.get("news") is Array else []
	_line(entry, hood.t("Recent transactions"), str(trades.size()), CHIP_YOURS, _go.bind("trades"))
	_line(entry, hood.t("Word downstairs"), str(news.size()), CHIP_YOURS, _go.bind("news"))


## J87: the crypto wallets in your pockets, to look at only: the phone moves nothing on or off them.
func _fill_carried(entry: Dictionary) -> void:
	var wallets: Array = _crypto.get("carried", []) if _crypto.get("carried") is Array else []
	if wallets.is_empty():
		return
	_section(entry, hood.t("Wallets on you"))
	for w: Variant in wallets:
		if w is Dictionary:
			_line(entry, "%s %s" % [_coins(int((w as Dictionary).get("u", 0))), String((w as Dictionary).get("tag", ""))],
				_money(int((w as Dictionary).get("worth", 0))))
	_para(entry, hood.t("Bank them at the cashier."))


func _open_coin(id: String) -> void:
	_coin = id
	_focus = "coin"
	_quote = {}
	_crypto_status = ""
	_view = "coin"
	_refresh()


func _coin_row(id: String) -> Dictionary:
	for c: Variant in _crypto.get("coins", []):
		if c is Dictionary and String((c as Dictionary).get("id", "")) == id:
			return c
	return {}


## One coin: what you hold, Buy and Sell, its graph, then Price, Last days and Supply (each opens its screen).
func _fill_coin(entry: Dictionary) -> void:
	var c := _coin_row(_coin)
	if c.is_empty():
		_view = "crypto"
		_fill_crypto(entry)
		return
	var tag := String(c.get("tag", ""))
	_title(entry, String(c.get("name", "")))
	if _crypto_status != "":
		_say(entry, hood.t(_crypto_status))
	var held := int(c.get("held", 0))
	if held > 0:
		_line(entry, hood.t("On the blockchain"), "%s %s" % [_coins(held), tag])
		_line(entry, hood.t("Sells for"), _price(float(c.get("value", 0))))
		_line(entry, hood.t("You paid"), _money(int(c.get("paid", 0))))
	_line(entry, hood.t("Pocket cash"), _money(int(_crypto.get("cash", 0))))
	if bool(_crypto.get("at_counter", false)):
		var buttons: Array = []
		if int(c.get("book", 0)) > 0:
			buttons.append({"id": "Buy", "title": hood.t("Buy %s") % tag, "press": _open_amount.bind("coin", _coin, "buy")})
		else:
			_line(entry, hood.t("Buy %s") % tag, hood.t("None to buy"), CHIP_OPEN, Callable(),
				hood.t("Nobody has sold the exchange any yet."))
		if held > 0:
			buttons.append({"id": "Sell", "title": hood.t("Sell %s") % tag, "press": _open_amount.bind("coin", _coin, "sell")})
		_buttons(entry, buttons)
	else:
		_para(entry, hood.t("Coins trade downstairs at the Lucky 14 only."))
	_chart(entry, "coin:" + _coin, {"title": hood.t("Price"), "unit": "price", "value": float(c.get("price", 0.0))})
	_detail_lines(entry, c, "coin")
	_line(entry, hood.t("Supply"), _coins(int(c.get("supply", 0))), CHIP_YOURS, _open_detail.bind("supply", "coin"))
	if String(c.get("about", "")) != "":
		_para(entry, hood.t(String(c["about"])))


## The Price and Last days rows of a coin or a company.
func _detail_lines(entry: Dictionary, c: Dictionary, focus: String) -> void:
	var change := float(c.get("change", 0.0)) * 100.0
	var days: Array = c.get("history", []) if c.get("history") is Array else []
	_line(entry, hood.t("Price"), hood.t("%s today") % _percent(change), UP if change >= 0.0 else DOWN,
		_open_detail.bind("price", focus))
	_line(entry, hood.t("Last days"), hood.t("%d days") % days.size(), CHIP_YOURS, _open_detail.bind("days", focus))


func _open_detail(to: String, focus: String) -> void:
	_focus = focus
	_view = to
	_refresh()


## The thing a detail screen is about: the coin's or the company's row.
func _focus_row() -> Dictionary:
	return _coin_row(_coin) if _focus == "coin" else _company_row(_company)


## Last days: one row a day, newest first, with the move from the day before.
func _fill_days(entry: Dictionary) -> void:
	var c := _focus_row()
	_title(entry, hood.t("Last days"))
	if c.is_empty():
		_para(entry, hood.t("Nothing to show."))
		return
	_section(entry, String(c.get("name", "")))
	var days: Array = c.get("history", []) if c.get("history") is Array else []
	for i in range(days.size() - 1, -1, -1):
		if not days[i] is Dictionary:
			continue
		var h: Dictionary = days[i]
		var price := float(h.get("price", 0.0))
		var value := _price(price)
		var colour := CHIP_YOURS
		var detail := ""
		if bool(h.get("bailout", false)):
			detail = hood.t("Hit the floor at %s and was relaunched") % _price(float(h.get("low", 0.0)))
			colour = CHIP_HOLD
		elif i > 0 and days[i - 1] is Dictionary and float((days[i - 1] as Dictionary).get("price", 0.0)) > 0.0:
			var before := float((days[i - 1] as Dictionary).get("price", 0.0))
			var move := (price - before) / before * 100.0
			value = "%s  %s" % [_percent(move), value]
			colour = UP if move >= 0.0 else DOWN
		_line(entry, _market_day(int(h.get("day", 0)), hood.t("Day %d") % int(h.get("day", 0))), value, colour, Callable(), detail)


## Price: where it stands (and for a coin how far supply lifts it off the floor and what trading did), then the
## news that moved it.
func _fill_price(entry: Dictionary) -> void:
	var c := _focus_row()
	_title(entry, hood.t("Price"))
	if c.is_empty():
		_para(entry, hood.t("Nothing to show."))
		return
	var coin := _focus == "coin"
	var change := float(c.get("change", 0.0)) * 100.0
	_line(entry, String(c.get("name", "")), _price(float(c.get("price", 0.0))), UP if change >= 0.0 else DOWN, Callable(),
		hood.t("%s since yesterday") % _percent(change))
	if coin:
		var adoption := float(c.get("adoption", 1.0))
		_line(entry, hood.t("Market price"), _price(float(c.get("market_price", c.get("price", 0.0)))), CHIP_YOURS, Callable(),
			hood.t("With its full supply out"))
		_line(entry, hood.t("Off the floor"), "%d%%" % roundi(adoption * 100.0), UP if adoption >= 1.0 else CHIP_HOLD,
			_open_detail.bind("supply", "coin"), hood.t("%s of %s coins out") % [_coins(int(c.get("supply", 0))),
			_coins(int(c.get("full_at", 0)))])
		var pressure := float(c.get("pressure", 0.0)) * 100.0
		if pressure <= -0.5:
			_line(entry, hood.t("Sold off"), "%d%%" % roundi(pressure), DOWN, Callable(), hood.t("Mining brings it back"))
		elif pressure >= 0.5:
			_line(entry, hood.t("Bought up"), "+%d%%" % roundi(pressure), UP, Callable(), hood.t("Eases back over time"))
		else:
			_line(entry, hood.t("Steady"), "0%", CHIP_YOURS, Callable(), hood.t("Trades and mining are even"))
	var danger := bool(c.get("danger", false))
	var floor_words: String = hood.t("Near it: sell while you can")
	if not danger:
		floor_words = (hood.t("At the floor it crashes, relaunched at %s") if coin
			else hood.t("At the floor it goes under; the Kastel prop it back up at %s")) % _price(float(c.get("base", 0.0)))
	_line(entry, hood.t("Floor"), _price(float(c.get("floor", 0.0))), DOWN if danger else CHIP_YOURS, Callable(), floor_words)
	var source: Dictionary = _crypto if coin else _ks
	var id := String(c.get("id", ""))
	_section(entry, hood.t("What moved it"))
	var any := false
	for n: Variant in source.get("news", []):
		if n is Dictionary and String((n as Dictionary).get("id", "")) == id:
			any = true
			_news_line(entry, n, Callable(), _market_day(int((n as Dictionary).get("day", 0)), hood.t("Day %d") % int((n as Dictionary).get("day", 0))))
	if not any:
		_para(entry, hood.t("Nothing in the news yet."))


## One story: its words, then up, down or crash.
func _news_line(entry: Dictionary, row: Dictionary, press: Callable, detail: String) -> void:
	var up := bool(row.get("up", false))
	if bool(row.get("bailout", false)):
		_line(entry, String(row.get("text", "")), hood.t("Crash"), CHIP_HOLD, press, detail)
	else:
		_line(entry, String(row.get("text", "")), hood.t("Up") if up else hood.t("Down"), UP if up else DOWN, press, detail)


## Supply, with the numbers. Every coin starts in a miner; a trade only moves coins between a wallet and the exchange.
func _fill_supply(entry: Dictionary) -> void:
	var c := _coin_row(_coin)
	_title(entry, hood.t("Supply"))
	if c.is_empty():
		_para(entry, hood.t("Nothing to show."))
		return
	var tag := String(c.get("tag", ""))
	var devaluing := int(c.get("devaluing", 0))
	var adoption := float(c.get("adoption", 1.0))
	_chart(entry, "supply:" + _coin, {"title": hood.t("Supply"), "unit": "coins", "tag": tag, "neutral": true,
		"value": float(c.get("supply", 0)) / float(UNIT)})
	_line(entry, hood.t("Supply"), "%s %s" % [_coins(int(c.get("supply", 0))), tag])
	_line(entry, hood.t("In circulation"), _coins(int(c.get("wallets", 0))), CHIP_YOURS, Callable(), hood.t("Held in wallets"))
	_line(entry, hood.t("At the exchange"), _coins(int(c.get("book", 0))), CHIP_YOURS, Callable(), hood.t("Ready to buy"))
	_line(entry, hood.t("Mined"), _coins(int(c.get("mined", 0))))
	_line(entry, hood.t("Sold by players"), _coins(int(c.get("sold", 0))))
	_line(entry, hood.t("Bought by players"), _coins(int(c.get("bought", 0))))
	_line(entry, hood.t("Off the floor"), "%d%%" % roundi(adoption * 100.0), UP if adoption >= 1.0 else CHIP_HOLD, Callable(),
		hood.t("Mining lifts it: %s at the floor, %s with %s coins out") % [_price(float(c.get("floor", 0.0))),
		_price(float(c.get("market_price", 0.0))), _coins(int(c.get("full_at", 0)))])
	_chart(entry, "network:" + _coin, {"title": hood.t("Rigs mining it"), "unit": "rigs", "neutral": true,
		"value": float(c.get("network", 0.0))})
	_line(entry, hood.t("Network"), hood.t("%s rigs") % _rigs(float(c.get("network", 0.0))))
	_line(entry, hood.t("Pushed down"), str(devaluing), DOWN if devaluing > 0 else CHIP_YOURS, Callable(),
		hood.t("Rigs pushing it down"))


## Recent transactions on the exchange, newest first; names never leave the server, yours are marked.
func _fill_trades(entry: Dictionary) -> void:
	_title(entry, hood.t("Recent transactions"))
	var trades: Array = _crypto.get("trades", []) if _crypto.get("trades") is Array else []
	if trades.is_empty():
		_para(entry, hood.t("Nobody has traded yet."))
	for t: Variant in trades:
		if t is Dictionary:
			_trade_line(entry, t, true)


## One trade: what, at what price, when; `mark` says which are yours.
func _trade_line(entry: Dictionary, row: Dictionary, mark: bool) -> void:
	var buy := String(row.get("side", "")) == "buy"
	var amount := "%s %s" % [_coins(int(row.get("u", 0))), String(row.get("tag", ""))]
	var day: String = _market_day(int(row.get("day", 0)), hood.t("Day %d") % int(row.get("day", 0)))
	_line(entry, hood.t("Bought %s") % amount if buy else hood.t("Sold %s") % amount,
		hood.t("%s each") % _price(float(row.get("fill", 0.0))), UP if buy else DOWN,
		_open_coin.bind(String(row.get("id", ""))),
		hood.t("%s, yours") % day if mark and bool(row.get("yours", false)) else day)


# ------------------------------------------------------------------ typing an amount (parts/phone_keys.gd)

## How many to buy or sell: {kind: "coin" | "stock", id, side, text}. The text is digits, or ALL (sell or cover all).
func _open_amount(kind: String, id: String, side: String) -> void:
	if kind == "coin":
		_coin = id
	else:
		_company = id
	_amount = {"kind": kind, "id": id, "side": side, "text": ""}
	_crypto_status = ""
	_ks_status = ""
	_view = "amount"
	_refresh()


func _fill_amount(entry: Dictionary) -> void:
	var coin := String(_amount.get("kind", "")) == "coin"
	var row := _coin_row(String(_amount.get("id", ""))) if coin else _company_row(String(_amount.get("id", "")))
	if row.is_empty():
		_view = "crypto" if coin else "stocks"
		_fill_kastel_view(entry)
		return
	var side := String(_amount.get("side", ""))
	var buy := side == "buy" or side == "short"
	var tag := String(row.get("tag", ""))
	_title(entry, "%s %s" % [hood.t(side.capitalize()), tag])
	var note := String(_amount.get("note", ""))
	if note != "":
		_say(entry, hood.t(note))
	var held := int(row.get("short" if side == "cover" else "held", 0))
	_line(entry, hood.t("Price"), _price(float(row.get("price", 0.0))))
	if buy:
		_line(entry, hood.t("Pocket cash"), _money(_cash()))
		if coin:
			_line(entry, hood.t("At the exchange"), "%s %s" % [_coins(int(row.get("book", 0))), tag])
	else:
		_line(entry, hood.t("You are short") if side == "cover" else hood.t("You hold"),
			"%s %s" % [_coins(held) if coin else _shares(held), tag])
	_section(entry, hood.t("How many coins") if coin else hood.t("How many shares"))
	_put(entry, _amount_field(entry))
	_drawn.append({"field": String(_amount.get("text", ""))})
	var picks: Array = [1, 10]
	if coin and buy:
		var book := floori(float(row.get("book", 0)) / float(UNIT))
		if book > 10:
			picks.append(mini(book, 1000))
	elif buy:
		picks.append(100)
	var buttons: Array = []
	for n: int in picks:
		buttons.append({"id": "Pick%d" % n, "title": str(n), "press": _set_amount.bind(str(n))})
	if not buy and held > 0:
		buttons.append({"id": "All", "title": hood.t("All"), "press": _set_amount.bind("ALL")})
	_buttons(entry, buttons, 3)
	_action(entry, hood.t("Check the price"), _submit_amount)


## The amount box: a LineEdit for its look only (as the plate and Records boxes); a tap starts typing.
func _amount_field(entry: Dictionary) -> Control:
	var field := LineEdit.new()
	field.name = "Amount"
	field.editable = false
	field.focus_mode = Control.FOCUS_NONE
	field.selecting_enabled = false
	field.context_menu_enabled = false
	field.placeholder_text = hood.t("Tap and type")
	field.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size = Vector2(0, _Row.BUTTON_H)
	field.add_theme_font_override("font", _Row.font())
	field.add_theme_font_size_override("font_size", _Row.BUTTON)
	field.add_theme_color_override("font_color", PhoneWindow.FG)
	field.add_theme_color_override("font_uneditable_color", PhoneWindow.FG)
	field.add_theme_color_override("font_placeholder_color", PhoneWindow.DIM)
	var typing := _typing()
	var sb: StyleBoxFlat = _Row.frame_box(PhoneWindow.BG, PhoneWindow.FG if typing else PhoneWindow.OUTLINE,
		_Row.BORDER_KEY if typing else _Row.BORDER)
	for state: String in ["normal", "focus", "read_only"]:
		field.add_theme_stylebox_override(state, sb)
	var text := String(_amount.get("text", ""))
	field.text = (hood.t("All") if text == "ALL" else text) + ("_" if typing else "")
	var page: Control = entry["page"]
	field.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			field.accept_event()
			_start_typing(page))
	return field


func _phone_keys():
	return Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null


func _typing() -> bool:
	var keys = _phone_keys()
	return keys != null and is_instance_valid(keys) and bool(keys.typing_for(self))


func _start_typing(page: Control) -> void:
	var keys = _phone_keys()
	if keys == null or not is_instance_valid(keys):
		_amount["note"] = "Typing isn't available: the HOOD RP client is incomplete. Pick an amount below."
		_refresh()
		return
	if not keys.stopped.is_connected(_on_keys_stopped):
		keys.stopped.connect(_on_keys_stopped)
	keys.begin(self, _on_key, page)
	_refresh()


func _stop_typing() -> void:
	var keys = _phone_keys()
	if keys != null and is_instance_valid(keys):
		keys.end(self)   # nothing if another screen is typing


func _on_keys_stopped(who: Object) -> void:
	if who == self:
		_refresh()


## One key typed: Enter checks the amount, Esc stops typing, digits and Backspace edit it (nothing else).
func _on_key(event: InputEventKey) -> void:
	var keys = _phone_keys()
	if keys == null or not is_instance_valid(keys) or _view != "amount":
		return
	match event.keycode:
		KEY_ESCAPE:
			_stop_typing()
			return
		KEY_ENTER, KEY_KP_ENTER:
			_submit_amount()
			return
	var was := String(_amount.get("text", ""))
	var typed: String = keys.edit("" if was == "ALL" else was, event, AMOUNT_DIGITS)
	type_amount(typed)


## Set the box to what was typed, keeping digits only (also the tester's hook). Returns the box's text.
func type_amount(text: String) -> String:
	var digits := ""
	for ch: String in text:
		if ch >= "0" and ch <= "9" and digits.length() < AMOUNT_DIGITS:
			digits += ch
	digits = digits.lstrip("0")
	if String(_amount.get("text", "")) != digits:
		_amount["text"] = digits
		_amount.erase("note")
		_refresh()
	return digits


func _set_amount(text: String) -> void:
	_amount["text"] = text
	_amount.erase("note")
	_refresh()


## The box as a count: whole number, 0 = all (sell and cover), -1 = nothing usable.
func amount_count() -> int:
	var text := String(_amount.get("text", ""))
	if text == "ALL":
		return 0 if ["sell", "cover"].has(String(_amount.get("side", ""))) else -1
	if text == "" or not text.is_valid_int():
		return -1
	var n := text.to_int()
	return n if n >= 1 else -1


func _submit_amount() -> void:
	var count := amount_count()
	if count < 0:
		_amount["note"] = "Type how many first, or pick one below."
		_refresh()
		return
	_stop_typing()
	if String(_amount.get("kind", "")) == "coin":
		_ask_quote(String(_amount.get("id", "")), String(_amount.get("side", "")), count)
	else:
		_view = "s_confirm"
		_refresh()


func _ask_quote(id: String, side: String, coins: int) -> void:
	_coin = id
	_quote = {"asking": true, "id": id, "side": side, "coins": coins}
	_view = "quote"
	if not net.request("crypto_quote", {"id": id, "side": side, "coins": coins}):
		_quote = {"ok": false, "why": "Not connected to an RP server."}
	_refresh()


## The trade before it happens: what it fills at, the price after, the exchange's coins, the supply. Confirm or Cancel.
func _fill_quote(entry: Dictionary) -> void:
	_title(entry, hood.t("Confirm"))
	if bool(_quote.get("asking", false)) or _quote.is_empty():
		_para(entry, hood.t("Asking the network..."))
		return
	if not bool(_quote.get("ok", false)):
		_para(entry, hood.t(String(_quote.get("why", "Not now."))))
		_action(entry, hood.t("Change the amount"), _back_to_amount)
		return
	var c := _coin_row(String(_quote.get("id", _coin)))
	var buy := String(_quote.get("side", "")) == "buy"
	var amount := "%s %s" % [_coins(int(_quote.get("u", 0))), String(c.get("tag", ""))]
	_line(entry, hood.t("Buy %s") % amount if buy else hood.t("Sell %s") % amount,
		(hood.t("Pay %s") if buy else hood.t("Get %s")) % _money(int(_quote.get("money", 0))), CHIP_YOURS, Callable(),
		hood.t("%s each, fee included in the total") % _price(float(_quote.get("fill", 0.0))))
	var change := float(_quote.get("change", 0.0)) * 100.0
	_line(entry, hood.t("Price now"), _price(float(_quote.get("price", 0.0))))
	_line(entry, hood.t("Price after"), _price(float(_quote.get("after", 0.0))), UP if change >= 0.0 else DOWN, Callable(),
		hood.t("%s%.2f%% for everyone") % ["+" if change >= 0.0 else "", change])
	_line(entry, hood.t("At the exchange"), hood.t("%s, then %s") % [_coins(int(_quote.get("book", 0))),
		_coins(int(_quote.get("book_after", 0)))])
	_line(entry, hood.t("Supply, unchanged"), _coins(int(_quote.get("supply", 0))))
	_line(entry, hood.t("Network"), hood.t("%s rigs") % _rigs(float(_quote.get("network", 0.0))))
	_confirm_buttons(entry, _confirm_trade, _back_to_coin)
	_para(entry, hood.t("Refused if the price moves against you first."), PhoneWindow.DIM)


func _confirm_buttons(entry: Dictionary, yes: Callable, no: Callable) -> void:
	_buttons(entry, [{"id": "Confirm", "title": hood.t("Confirm"), "press": yes, "selected": true},
		{"id": "Cancel", "title": hood.t("Cancel"), "press": no}])


func _confirm_trade() -> void:
	if not bool(_quote.get("ok", false)):
		return
	net.request("crypto_trade", {"id": String(_quote.get("id", "")), "side": String(_quote.get("side", "")),
		"coins": int(_quote.get("coins", 0)), "fill": float(_quote.get("fill", 0.0))})
	_crypto_status = hood.t("Sent to the network...")
	_back_to_coin(false)


func _back_to_coin(clear_status := true) -> void:
	_quote = {}
	_amount = {}
	if clear_status:
		_crypto_status = ""
	_view = "coin"
	_refresh()


func _back_to_amount() -> void:
	_quote = {}
	_view = "amount"
	_refresh()


func _fill_news(entry: Dictionary) -> void:
	_title(entry, hood.t("Word downstairs"))
	var news: Array = _crypto.get("news", []) if _crypto.get("news") is Array else []
	if news.is_empty():
		_para(entry, hood.t("Nothing yet."))
	for n: Variant in news:
		if n is Dictionary:
			var row: Dictionary = n
			_news_line(entry, row, _open_coin.bind(String(row.get("id", ""))),
				(_market_day(int(row.get("day", 0)), "") + ", " + String(row.get("name", ""))) if bool(_cdate().on()) else hood.t("Day %d, %s") % [int(row.get("day", 0)), String(row.get("name", ""))])


# ------------------------------------------------------------------ KASTEL stocks (server modules/kastel_stocks.gd)

func _company_row(id: String) -> Dictionary:
	for c: Variant in _ks.get("companies", []):
		if c is Dictionary and String((c as Dictionary).get("id", "")) == id:
			return c
	return {}


## Stocks (I1): the illegal market. Your shares on top, then the companies; a company opens its page. The legal market
## stays at the bank.
func _fill_stocks(entry: Dictionary) -> void:
	_title(entry, hood.t("Stocks"))
	if _ks.is_empty():
		_para(entry, hood.t("Asking the network..."))
		return
	if not bool(_ks.get("ok", false)):
		_para(entry, hood.t(String(_ks.get("reason", "Not here."))))
		return
	if _ks_status != "":
		_say(entry, hood.t(_ks_status))
	_section(entry, hood.t("Your shares"))
	var any := false
	for c: Variant in _ks.get("companies", []):
		if not c is Dictionary:
			continue
		var co: Dictionary = c
		var open := _open_company.bind(String(co.get("id", "")))
		if int(co.get("short", 0)) > 0:
			any = true
			_line(entry, hood.t("%s %s short") % [_shares(int(co["short"])), String(co.get("tag", ""))],
				_money(int(co.get("short_back", 0))), CHIP_YOURS, open,
				hood.t("Forced cover at %s") % _price(float(co.get("forced", 0.0))))
		elif int(co.get("held", 0)) > 0:
			any = true
			_line(entry, "%s %s" % [_shares(int(co["held"])), String(co.get("tag", ""))], _money(int(co.get("value", 0))),
				CHIP_YOURS, open, hood.t("You paid %s") % _money(int(co.get("paid", 0))))
	if not any:
		_line(entry, hood.t("None yet"))
	_line(entry, hood.t("Pocket cash"), _money(int(_ks.get("cash", 0))))
	if any:
		_chart(entry, "kshares", {"title": hood.t("Your shares"), "value": int(_ks.get("total", 0))})
	_section(entry, hood.t("Companies"))
	for c: Variant in _ks.get("companies", []):
		if not c is Dictionary:
			continue
		var co: Dictionary = c
		var change := float(co.get("change", 0.0)) * 100.0
		_line(entry, "%s %s" % [String(co.get("name", "")), String(co.get("tag", ""))],
			_price(float(co.get("price", 0.0))), UP if change >= 0.0 else DOWN, _open_company.bind(String(co.get("id", ""))),
			hood.t("%s today") % _percent(change))
	if _gang_shares() != null:
		_gang_shares().stock_rows(self, entry)


## The gangs' screens (J32, views/gang_shares.gd), or null while they are missing.
func _gang_shares():
	var shares: Variant = Engine.get_meta(&"hood_rp_gang_shares") if Engine.has_meta(&"hood_rp_gang_shares") else null
	return shares if is_instance_valid(shares) else null


func _open_company(id: String) -> void:
	_company = id
	_focus = "company"
	_ks_status = ""
	_view = "company"
	_refresh()


## One company: your shares, the trades, its graph, then Price and Last days (each opens its screen).
func _fill_company(entry: Dictionary) -> void:
	var c := _company_row(_company)
	if c.is_empty():
		_view = "stocks"
		_fill_stocks(entry)
		return
	var tag := String(c.get("tag", ""))
	_title(entry, String(c.get("name", "")))
	if _ks_status != "":
		_say(entry, hood.t(_ks_status))
	var held := int(c.get("held", 0))
	var short := int(c.get("short", 0))
	if held > 0:
		_line(entry, hood.t("You hold"), "%s %s" % [_shares(held), tag])
		_line(entry, hood.t("Sells for"), _money(int(c.get("value", 0))))
		_line(entry, hood.t("You paid"), _money(int(c.get("paid", 0))))
	elif short > 0:
		_line(entry, hood.t("You are short"), "%s %s" % [_shares(short), tag], CHIP_YOURS, Callable(),
			hood.t("Sold at %s") % _price(float(c.get("short_at", 0.0))))
		_line(entry, hood.t("Cover gives"), _money(int(c.get("short_back", 0))))
		_line(entry, hood.t("Forced cover at"), _price(float(c.get("forced", 0.0))), DOWN)
	_line(entry, hood.t("Pocket cash"), _money(int(_ks.get("cash", 0))))
	if bool(_ks.get("at_counter", false)):
		var buttons: Array = []
		for side: Array in [["buy", "Buy %s", short <= 0], ["sell", "Sell %s", held > 0], ["short", "Short %s", held <= 0],
				["cover", "Cover %s", short > 0]]:
			if bool(side[2]):
				buttons.append({"id": String(side[0]).capitalize(), "title": hood.t(String(side[1])) % tag,
					"press": _open_amount.bind("stock", _company, String(side[0]))})
		_buttons(entry, buttons)
		if held <= 0:
			_para(entry, hood.t("A short bets it falls: %d%% of the value is held as collateral.") \
				% roundi(float(_ks.get("margin", 0.5)) * 100.0), PhoneWindow.DIM)
		if held > 0 or short > 0:
			var set_now := 0
			for key: String in ["stop", "take"]:
				if float(c.get(key, 0.0)) > 0.0:
					set_now += 1
			_line(entry, hood.t("Orders"), hood.t("%d set") % set_now if set_now > 0 else hood.t("None"), CHIP_YOURS,
				_open_orders, hood.t("Stop loss and take profit"))
	else:
		_para(entry, hood.t("These shares trade downstairs at the Lucky 14 only."))
	_chart(entry, "kco:" + _company, {"title": hood.t("Price"), "unit": "price", "value": float(c.get("price", 0.0))})
	_detail_lines(entry, c, "company")
	if String(c.get("about", "")) != "":
		_para(entry, hood.t(String(c["about"])))


## A share trade before it is sent: the shares, the price, the fee and the total. The server works it out again.
func _fill_s_confirm(entry: Dictionary) -> void:
	var c := _company_row(String(_amount.get("id", "")))
	var count := amount_count()
	if c.is_empty() or count < 0:
		_view = "amount"
		_fill_amount(entry)
		return
	_title(entry, hood.t("Confirm"))
	var side := String(_amount.get("side", ""))
	var buy := side == "buy" or side == "short"   # cash leaves the pockets
	var price := float(c.get("buy_at" if side in ["buy", "cover"] else "sell_at", c.get("price", 0.0)))   # J41: apart while the market is shaken
	var held := int(c.get("short" if side == "cover" else "held", 0))
	var milli := count * 1000 if count > 0 else held
	if not buy:
		milli = mini(milli, held)
	var value := price * float(milli) / 1000.0
	var fee := maxi(int(_ks.get("min_fee", 1)), ceili(value * float(_ks.get("fee", 0.03)) - 0.0001))
	var total := 0
	var collateral := 0
	match side:
		"buy":
			total = ceili(value - 0.0001) + fee
		"sell":
			total = maxi(0, floori(value + 0.0001) - fee)
		"short":
			collateral = ceili(value * float(_ks.get("margin", 0.5)) - 0.0001)
			total = collateral + fee
		_:
			var part := float(milli) / float(maxi(1, held))
			var back := float(c.get("short_col", 0)) * part + float(c.get("short_sold", 0.0)) * part
			total = maxi(0, floori(back - value + 0.0001) - fee)
	_line(entry, "%s %s %s" % [hood.t(side.capitalize()), _shares(milli), String(c.get("tag", ""))],
		(hood.t("Pay %s") if buy else hood.t("Get %s")) % _money(total))
	_line(entry, hood.t("Price a share"), _price(price))
	if collateral > 0:
		_line(entry, hood.t("Collateral, held"), _money(collateral))
	_line(entry, hood.t("Fee"), _money(fee))
	_line(entry, hood.t("Pocket cash"), _money(_cash()))
	if buy and total > _cash():
		_para(entry, hood.t("Not enough cash on you."), CHIP_OUT)
	_confirm_buttons(entry, _confirm_shares, _back_to_company)
	_para(entry, hood.t("Your trade pushes the price a little: it fills about here."), PhoneWindow.DIM)
	if c.has("buy_at"):
		_para(entry, hood.t("The market is shaken. It calms down by itself."), PhoneWindow.DIM)


func _confirm_shares() -> void:
	var count := amount_count()
	if count < 0:
		return
	net.request("kastel_stocks_trade", {"id": String(_amount.get("id", "")), "side": String(_amount.get("side", "")),
		"shares": count})
	_ks_status = hood.t("Sent to the network...")
	_back_to_company(false)


## Orders (J63): a stop loss and a take profit as steps from today's price; a pick is sent at once, the other order
## kept. The server checks the side and fills them every market day at that day's price.
const ORDER_STEPS := [0.05, 0.10, 0.20]


func _open_orders() -> void:
	_ks_status = ""
	_view = "orders"
	_refresh()


func _fill_orders(entry: Dictionary) -> void:
	var c := _company_row(_company)
	var held := int(c.get("held", 0))
	var short := int(c.get("short", 0))
	if c.is_empty() or (held <= 0 and short <= 0):
		_view = "company"
		_fill_company(entry)
		return
	_title(entry, hood.t("Orders %s") % String(c.get("tag", "")))
	if _ks_status != "":
		_say(entry, hood.t(_ks_status))
	var price := float(c.get("price", 0.0))
	var stop := float(c.get("stop", 0.0))
	var take := float(c.get("take", 0.0))
	_line(entry, hood.t("Price"), _price(price))
	_line(entry, hood.t("Stop loss"), _price(stop) if stop > 0.0 else hood.t("None"))
	_line(entry, hood.t("Take profit"), _price(take) if take > 0.0 else hood.t("None"))
	if short > 0:
		_line(entry, hood.t("Forced cover at"), _price(float(c.get("forced", 0.0))), DOWN)
	var down := 1.0 if held > 0 else -1.0   # a long's stop is under the price, a short's over it
	var stops: Array = []
	var takes: Array = []
	for step: float in ORDER_STEPS:
		var name_now := "%d%%" % roundi(step * 100.0)
		var low := snappedf(price * (1.0 - step * down), 0.01)
		var high := snappedf(price * (1.0 + step * down), 0.01)
		stops.append({"id": "Stop%d" % roundi(step * 100.0), "title": name_now, "parts": [[_price(low), DOWN]],
			"press": _send_orders.bind(low, take), "selected": is_equal_approx(low, stop)})
		takes.append({"id": "Take%d" % roundi(step * 100.0), "title": name_now, "parts": [[_price(high), UP]],
			"press": _send_orders.bind(stop, high), "selected": is_equal_approx(high, take)})
	_section(entry, hood.t("Stop loss, under the price") if held > 0 else hood.t("Stop loss, over the price"))
	_buttons(entry, stops, 3)
	_section(entry, hood.t("Take profit, over the price") if held > 0 else hood.t("Take profit, under the price"))
	_buttons(entry, takes, 3)
	if stop > 0.0 or take > 0.0:
		_action(entry, hood.t("Clear orders"), _send_orders.bind(0.0, 0.0))
	_para(entry, hood.t("Checked every market day and filled at that day's price, even while you are away."), PhoneWindow.DIM)


func _send_orders(stop: float, take: float) -> void:
	net.request("kastel_stocks_orders", {"id": _company, "stop": stop, "take": take})
	_ks_status = hood.t("Sent to the network...")
	_refresh()


func _back_to_company(clear_status := true) -> void:
	_amount = {}
	if clear_status:
		_ks_status = ""
	_view = "company"
	_refresh()


## "$12.40" or "$250".
func _price(amount: float) -> String:
	if is_equal_approx(amount, floorf(amount)):
		return _money(int(amount))
	return "$%.2f" % amount


## Millionths of a coin as text: "3", "0.104166", "12.5".
func _coins(u: int) -> String:
	var whole := floori(float(u) / float(UNIT))
	var part := u - whole * UNIT
	if part == 0:
		return str(whole)
	return ("%d.%06d" % [whole, part]).rstrip("0")


## Thousandths of a share as text.
func _shares(milli: int) -> String:
	if milli % 1000 == 0:
		return str(milli / 1000)
	return ("%d.%03d" % [milli / 1000, milli % 1000]).rstrip("0")


func _rigs(n: float) -> String:
	return str(roundi(n)) if n >= 10.0 or is_equal_approx(n, roundf(n)) else "%.1f" % n


## "+1.2%" or "-3.0%".
func _percent(change: float) -> String:
	return "%s%.1f%%" % ["+" if change >= 0.0 else "", change]


## Pocket cash (as views/careers.gd reads it); the server checks the real amount.
func _cash() -> int:
	return GameState.cash_count()


## The Black Market screens (views/market.gd), or null while they are missing.
func _market():
	if not Engine.has_meta(MARKET_META):
		return null
	var market = Engine.get_meta(MARKET_META)
	return market if is_instance_valid(market) else null


## Back from Texts opened on the Black Market (views/market.gd, phone_layout.gd came_from): Dark web is open again
## on its front page; show the market screen the player left (the market keeps its own screen).
func _back_to_market() -> void:
	_job = ""
	_view = "market"
	_refresh()


func _open_market() -> void:
	var market = _market()
	if market == null:
		return
	market.attach(MARKET, _refresh, _back_to_market)
	market.open(MARKET)
	_view = "market"
	_refresh()


## The Black Market's screens are views/market.gd's: it draws them into our page.
func _fill_market(entry: Dictionary) -> void:
	var market = _market()
	if market == null:
		_para(entry, hood.t("The market isn't loaded."))
		return
	market.attach(MARKET, _refresh, _back_to_market)
	market.fill(MARKET, entry)
	if (entry["title"] as Label).text == MARKET_TITLE:
		_title(entry, hood.t("Black Market"))


# ------------------------------------------------------------------ Contracts (server modules/darkweb.gd)

func _fill_contracts(entry: Dictionary) -> void:
	_title(entry, hood.t("Contracts"))
	if _state.is_empty():
		_para(entry, hood.t("Connecting..."))
		return
	var row := _row_of(_job)
	if row.is_empty():
		_job = ""
		_fill_jobs(entry)
	else:
		_fill_job(entry, row)


## One row per job.
func _fill_jobs(entry: Dictionary) -> void:
	var holding: Dictionary = _state.get("holding", {})
	if bool(_state.get("police", false)):
		_para(entry, hood.t("Police can't sign up here."))
	elif not holding.is_empty():
		var whose: String = hood.t("Your gang's contract") if bool(holding.get("as_gang", false)) else hood.t("Your contract")
		if String(holding.get("start_at", "")) != "":   # server darkweb.gd: not started yet, see Lenny at the old market
			_para(entry, hood.t("%s: %s. Start it with Lenny at %s.") % [whose, String(holding.get("name", "")),
				String(holding["start_at"])])
		else:
			_para(entry, hood.t("%s: %s. It's in Jobs.") % [whose, String(holding.get("name", ""))])
	else:
		_para(entry, hood.t("Put your name in. One taker per draw."))
	for row: Dictionary in _state.get("jobs", []):
		var state := _job_state(row)
		_line(entry, hood.t(String(row.get("name", ""))), state[0], state[1], _open_job.bind(String(row.get("job", ""))),
			hood.t("%d in the pool, next draw %s") % [int(row.get("pool", 0)), _clock(_next_draw_of(row))])


## One job: sign up or leave, for yourself and for your gang, then the pool and the draws.
func _fill_job(entry: Dictionary, row: Dictionary) -> void:
	var job := String(row.get("job", ""))
	_title(entry, hood.t(String(row.get("name", ""))))
	var holding: Dictionary = _state.get("holding", {})
	var police := bool(_state.get("police", false))
	if String(holding.get("job", "")) == job:
		_para(entry, hood.t("This contract is yours. Finish it in Jobs."))
	elif police:
		_para(entry, hood.t("Police can't sign up here."))
	else:
		_para(entry, hood.t("The draw picks one name. Nobody else gets it."))
	var buttons: Array = []
	if bool(row.get("mine", false)):
		buttons.append({"id": "Me", "title": hood.t("Take my name out"), "press": _ask.bind("darkweb_leave", job, false)})
	elif not police:
		buttons.append({"id": "Me", "title": hood.t("Put my name in"), "press": _ask.bind("darkweb_join", job, false)})
	if String(_state.get("gang", "")) != "":
		if bool(row.get("gang", false)):
			buttons.append({"id": "Gang", "title": hood.t("Take my gang out"), "press": _ask.bind("darkweb_leave", job, true)})
		elif not police:
			buttons.append({"id": "Gang", "title": hood.t("Put my gang in"), "press": _ask.bind("darkweb_join", job, true)})
	_buttons(entry, buttons)
	var state := _job_state(row)
	_line(entry, hood.t("Your status"), state[0], state[1], Callable(),
		hood.t("On hold while you have a contract") if bool(row.get("hold", false)) else "")
	if String(_state.get("gang", "")) != "":
		_line(entry, hood.t("Your gang"), String(_state.get("gang_name", _state.get("gang", ""))))
	_line(entry, hood.t("Names in the pool"), str(int(row.get("pool", 0))))
	_line(entry, hood.t("Next draw"), _clock(_next_draw_of(row)), CHIP_YOURS, Callable(), hood.t("Draws at %s") % _draw_times())


## [text, colour] of your state in a job's pool.
func _job_state(row: Dictionary) -> Array:
	var holding: Dictionary = _state.get("holding", {})
	if String(holding.get("job", "")) == String(row.get("job", "")):
		return [hood.t("Yours"), CHIP_IN]
	var signed := bool(row.get("mine", false)) or bool(row.get("gang", false))
	if signed and bool(row.get("hold", false)):
		return [hood.t("On hold"), CHIP_HOLD]
	if bool(row.get("mine", false)):
		return [hood.t("In"), CHIP_IN]
	if bool(row.get("gang", false)):
		return [hood.t("Gang in"), CHIP_IN]
	return [hood.t("Open"), CHIP_YOURS]


func _row_of(job: String) -> Dictionary:
	if job == "":
		return {}
	for row: Dictionary in _state.get("jobs", []):
		if String(row.get("job", "")) == job:
			return row
	return {}


func _open_job(job: String) -> void:
	_view = "jobs"
	_job = job
	_refresh()


func _ask(channel: String, job: String, as_gang: bool) -> void:
	net.request(channel, {"job": job, "as_gang": as_gang})

## The row's next draw time (game seconds); older servers sent it once for all jobs.
func _next_draw_of(row: Dictionary) -> int:
	return int(row.get("next_draw", _state.get("next_draw", 0)))


## "18:00" for a time in game seconds.
func _clock(game_seconds: int) -> String:
	var minutes := posmod(game_seconds, 86400) / 60
	return "%02d:%02d" % [minutes / 60, minutes % 60]


## "06:00 and 18:00" from the server's draws per day.
func _draw_times() -> String:
	var n := maxi(int(_state.get("draws_per_day", 2)), 1)
	var times: Array[String] = []
	for i in n:
		times.append(_clock(int((float(i) + 0.5) / n * 86400)))
	if times.size() == 1:
		return times[0]
	return ", ".join(PackedStringArray(times.slice(0, -1))) + " and " + times[-1]


# ------------------------------------------------------------------ Heists (server modules/heists.gd)

func _fill_heists(entry: Dictionary) -> void:
	_title(entry, hood.t("Heists"))
	if _heists.is_empty():
		_para(entry, hood.t("Connecting..."))
		return
	if not bool(_heists.get("on", false)):
		_para(entry, hood.t("Heists are switched off on this server."))
		return
	var row := _heist_row(_heist)
	if row.is_empty():
		_heist = ""
		_fill_heist_list(entry)
	else:
		_fill_heist(entry, row)


## The list: your crew's run or plan on top, then one row per heist.
func _fill_heist_list(entry: Dictionary) -> void:
	var run: Dictionary = _heists.get("run", {})
	var plan: Dictionary = _heists.get("plan", {})
	if bool(_heists.get("police", false)):
		_para(entry, hood.t("Police can't plan heists."))
	elif String(_heists.get("gang", "")) == "":
		_para(entry, hood.t("Only gang members plan heists. Join a gang in Contacts."))
	elif run.is_empty() and String(_heists.get("busy", "")) != "":
		_para(entry, hood.t(String(_heists.get("busy", ""))))
	else:
		_para(entry, hood.t("Plan one, gather your gang near you, set off together."))
	if not run.is_empty():
		_line(entry, hood.t("On now: %s") % String(run.get("name", "")), hood.t("Live"), CHIP_OUT,
			_open_heist.bind(String(run.get("heist", ""))), "%s, %s" % [_phase(run), _run_progress(run)])
	elif not plan.is_empty():
		_line(entry, hood.t("Plan: %s") % String(plan.get("name", "")), "%d / %d" % [int(plan.get("size", 0)),
			int(plan.get("max", 0))], CHIP_HOLD, _open_heist.bind(String(plan.get("heist", ""))),
			hood.t("Led by %s") % String(plan.get("leader", "")))
	for row: Dictionary in _heists.get("heists", []):
		var state := _heist_state(row)
		_line(entry, hood.t(String(row.get("name", ""))), state[0], state[1], _open_heist.bind(String(row.get("id", ""))),
			"%s, %s, %s" % [hood.t(String(row.get("area", ""))), String(row.get("stars", "")), _money_range(row)])


## One heist: the crew's buttons, then what the game's Mission Planner shows.
func _fill_heist(entry: Dictionary, row: Dictionary) -> void:
	var id := String(row.get("id", ""))
	_title(entry, hood.t(String(row.get("name", ""))))
	if String(row.get("blurb", "")) != "":
		_para(entry, hood.t(String(row["blurb"])))
	var run: Dictionary = _heists.get("run", {})
	var plan: Dictionary = _heists.get("plan", {})
	var why := String(row.get("why", ""))
	var crew_size: Array = row.get("crew", [2, 4])
	if String(run.get("heist", "")) == id:
		_line(entry, _phase(run), hood.t("Live"), CHIP_OUT, Callable(), _run_progress(run))
		_line(entry, hood.t("Crew paid"), _money(int(run.get("cash", 0))), CHIP_IN)
		if bool(run.get("leader_me", false)):
			_action(entry, hood.t("Call off the heist"), _ask_heist.bind("heists_abort", ""))
			_para(entry, hood.t("The site shuts, unbanked bags are lost."), PhoneWindow.DIM)
	elif String(plan.get("heist", "")) == id:
		var names: Array = plan.get("crew", [])
		_line(entry, hood.t("Crew, %d needed") % int(plan.get("min", 0)), "%d / %d" % [int(plan.get("size", 0)),
			int(plan.get("max", 0))], CHIP_HOLD, Callable(), ", ".join(PackedStringArray(names)))
		if bool(plan.get("leader_me", false)):
			_line(entry, hood.t("Plan runs out in"), hood.t("%d min") % maxi(1, ceili(float(plan.get("left_s", 0)) / 60.0)),
				CHIP_HOLD)
			_buttons(entry, [{"id": "Start", "title": hood.t("Start the heist"), "press": _ask_heist.bind("heists_start", ""),
				"selected": true}, {"id": "CallOff", "title": hood.t("Call off the plan"),
				"press": _ask_heist.bind("heists_leave", "")}])
			_para(entry, hood.t("Everyone in the crew must be near you."), PhoneWindow.DIM)
		else:
			_line(entry, hood.t("Led by"), String(plan.get("leader", "")))
			if bool(plan.get("in", false)):
				_action(entry, hood.t("Leave the crew"), _ask_heist.bind("heists_leave", ""))
			else:
				_action(entry, hood.t("Join the crew"), _ask_heist.bind("heists_join", ""))
				_para(entry, hood.t("Stay near them."), PhoneWindow.DIM)
	elif not plan.is_empty():
		_line(entry, hood.t("Your gang plans %s") % String(plan.get("name", "")), hood.t("Planned"), CHIP_HOLD,
			_open_heist.bind(String(plan.get("heist", ""))), hood.t("One plan at a time"))
	elif why != "":
		var state := _heist_state(row)
		_line(entry, hood.t("Can't plan now"), state[0], state[1], Callable(), hood.t(why))
	else:
		_action(entry, hood.t("Plan this heist"), _ask_heist.bind("heists_plan", id))
		_para(entry, hood.t("Gang members within %d m are told.") % int(_heists.get("near", 30)), PhoneWindow.DIM)
	# what the Mission Planner shows
	_section(entry, hood.t("The job"))
	_line(entry, hood.t("Where"), hood.t(String(row.get("area", ""))))
	_line(entry, hood.t("Difficulty"), String(row.get("stars", "")), CHIP_HOLD)
	_line(entry, hood.t("Pays"), _money_range(row), CHIP_IN, Callable(), hood.t("Split evenly in the crew"))
	_line(entry, hood.t("Time"), String(row.get("time", "")), CHIP_YOURS, Callable(),
		hood.t(String(row.get("goal", "Bag it and bring it to the Kastel drop-off"))))
	if crew_size.size() >= 2:
		_line(entry, hood.t("Crew"), hood.t("%d to %d") % [int(crew_size[0]), int(crew_size[1])], CHIP_YOURS, Callable(),
			hood.t("Members of one gang, near each other"))
	if int(row.get("bags", 0)) > 0:
		_line(entry, hood.t("Bags"), str(int(row.get("bags", 0))), CHIP_YOURS, Callable(),
			hood.t("At least this many back at the drop-off"))
	var security := String(row.get("security", ""))
	var alarm := bool(row.get("alarm", false))
	if security != "" or alarm:
		_line(entry, hood.t("Security"), hood.t(security) if security != "" else hood.t("Alarm"),
			CHIP_OUT if alarm else CHIP_HOLD, Callable(), hood.t("An alarm calls the police") if alarm else "")
	var gear: Array = row.get("gear", [])
	if not gear.is_empty():
		_section(entry, hood.t("Gear the crew carries"))
	for piece: Dictionary in gear:
		var need := int(piece.get("need", 0))
		var have := int(piece.get("have", 0))
		_line(entry, hood.t(String(piece.get("label", ""))), "%d / %d" % [mini(have, need), need],
			CHIP_OUT if have < need else CHIP_IN)


## [text, colour] of a heist in the list.
func _heist_state(row: Dictionary) -> Array:
	var id := String(row.get("id", ""))
	if String((_heists.get("run", {}) as Dictionary).get("heist", "")) == id:
		return [hood.t("Live"), CHIP_OUT]
	if String((_heists.get("plan", {}) as Dictionary).get("heist", "")) == id:
		return [hood.t("Planned"), CHIP_HOLD]
	if bool(row.get("hot", false)):
		return [hood.t("Hot"), CHIP_HOLD]
	if String(row.get("why", "")) != "":
		return [hood.t("Locked"), CHIP_OPEN]
	return [hood.t("Open"), CHIP_IN]


## "In progress" from the server's "IN PROGRESS".
func _phase(run: Dictionary) -> String:
	match String(run.get("phase", "")):
		"IN PROGRESS":
			return hood.t("In progress")
		"RETURN TO HQ":
			return hood.t("Return to HQ")
	return hood.t(String(run.get("phase", "")))


func _heist_row(id: String) -> Dictionary:
	if id == "":
		return {}
	for row: Dictionary in _heists.get("heists", []):
		if String(row.get("id", "")) == id:
			return row
	return {}


func _open_heist(id: String) -> void:
	_view = "heists"
	_heist = id
	_refresh()


func _ask_heist(channel: String, heist: String) -> void:
	net.request(channel, {"heist": heist})


## A live run's progress line: the server's (bags banked, or Harbour Boys down for the Narrows Purge), else bags.
func _run_progress(run: Dictionary) -> String:
	var progress := String(run.get("progress", ""))
	if progress != "":
		return hood.t(progress)
	return hood.t("bags %d / %d") % [int(run.get("bags", 0)), int(run.get("bags_total", 0))]


## "$6,000 to $9,000" from a heist row's profit.
func _money_range(row: Dictionary) -> String:
	var profit: Array = row.get("profit", [0, 0])
	if profit.size() < 2:
		return ""
	return "%s to %s" % [_money(int(profit[0])), _money(int(profit[1]))]


## "$12,500".
func _money(amount: int) -> String:
	var digits := str(absi(amount))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-$" if amount < 0 else "$") + digits + out


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))


## A market day as the city's date: market day 0 is game day 1 (crypto.gd's default market day of 24 game hours).
func _market_day(market_day: int, off: String) -> String:
	return _cdate().day(market_day + 1, off)
