extends Node
## The phone's Economy app on HOOD RP servers (2026-12-08: the Bank app became Economy; 2026-12-09: four categories).
## Copyright (c) 2026 Rekington. All rights reserved (private test build, see LICENSE). Design and test lists: docs/vault_bank.md, docs/market.md,
## docs/phones.md, docs/research/jobs_rework/5-economy-app.md.
## On an RP server the vanilla Bank icon is hidden (views/phone_layout.gd HIDDEN_ON_RP) and this app takes its place,
## with the vanilla Bank glyph, so the phone keeps nine icons. Off RP the Bank icon and its vanilla page are back.
##
## Screens (`_mode`), all inside this one app, each drawn with the phone's own list row (views/phone_row.gd make):
## - "home", the hub: the money summary first (2026-12-12, Rekington: "all the stats should be at the top clear as
##   day"), then the category rows, each opening its screen, grouped in sections with a short line of context each
##   (MONEY: Bank account and Vault; MARKET; BILLS: Invoices; phone_row.gd section).
##   The summary (_summary, plain labels, never a row): VAULT CASH big and green, then Pocket cash, Shares (what they
##   would sell for now, from stocks_state), Bills owed (invoices_state total) and Where you are (the server's
##   `where`: in the bank, at an ATM, or away). A value the server has not sent yet reads "...".
##     Bank account  "Balance and last moves"; chip the vault cash;
##     Vault     your items, kept at the bank; chip "N/48" (slots in use, green) once the list came, else AT BANK;
##     Market    the legal market's own summary and chip (views/market.gd);
##     Invoices  "Nothing to pay" / "N to pay"; chip the total owed (yellow), WARRANT (red) or NONE (grey).
##     Stock market (STOCK MARKET section, 2026-12-11) market day and how many companies; chip what your shares
##               would sell for now (green), NO SHARES (grey), OFF when the server's `stocks` is off.
##   Then BUSINESS, COMING SOON (2026-12-11): one row that never presses, for business management over the phone.
##   So the hub has six rows (Buttons); the four categories keep their indexes 0-3, Stock market is 4 and Business 5
##   (parts/selftest_economy.gd).
## - "banking", BANK ACCOUNT (read only since 2026-12-12: deposit and withdraw on the phone are gone, the ATMs took
##   over): the same money summary at the top, a line saying where money moves, then two rows that each do what they
##   say: Nearest ATM (marks the nearest working ATM on the map; chip its distance) and Mark the bank (MAP). Then LAST
##   MOVES: the server's history of your vault cash (up to 20, newest first).
## - "vault" (read only, 2026-12-10): a status line, Vault cash, Mark the bank (the bank on the map), then the caption
##   IN YOUR VAULT and one row per vault slot (item or bag, the count as the chip), from vault_view anywhere. The rows
##   have no press: nothing moves from the phone. Putting in and taking out happen at the bank counter, by talking to
##   the clerk (hood_rp_server/modules/bank_clerk.gd, views/vault_window.gd). No key opens the vault any more (F6 went).
## - "market": the legal market (views/market.gd draws its screens, server modules/market.gd).
## - "stocks" (read only, 2026-12-11): a status line that buying and selling happen at the bank clerk, a row with what
##   your shares would sell for now, then one row per company (M-VIDI-YAR, BRRT Rockets, OUT-SPEAK) with today's price
##   as the chip (green up, red down since yesterday) and the move under the name, plus your holding in it (shares
##   and what they would sell for) when you hold any. A company row opens "stock". Then MARKET NEWS (G4,
##   2026-12-14): the newest STOCK_NEWS_SHOWN stories as plain lines, and a closing line that trading is at the bank
##   clerk. No trade buttons: the company rows are the only presses (parts/selftest_stocks.gd stocks_phone_section).
## - "stock" (read only): one company. Its line, Today (price, move), Your holding (shares, value now, what you paid),
##   a warning row when it is close to its floor, then LAST 7 DAYS (the server's past days, newest first) and NEWS
##   (the stories that have run for it, newest first). Nothing here trades: the clerk's banker window does
##   (views/shares.gd). Police see it too (legal), on duty or off.
## - "invoices": caption TO PAY with one row per bill (tickets, warrants, impounded cars, leases near their end),
##   warrants and the soonest due first, the amount as the chip; a press asks "PAY $X?" on the chip and a second press
##   within CONFIRM_SECONDS pays through the module that owns the bill (the row's `pay`: police {op: "pay", id},
##   vehicles {op: "release", node}, renew {property_id, days: 1}), from pocket cash. Read only rows (a parking ticket
##   timer, a cab deposit held) have no press. With the feature `invoices` off the page says so. (LAST MOVES moved to
##   Bank account, 2026-12-12.)
## Back: banking, vault, invoices and stocks go to the hub, a company back to stocks; on a market screen one market screen back (market.gd back), then
## the hub; from the hub the phone's menu. Opening the app always starts on the hub. Texts opened from the market come
## back here, on the market (phone_layout.gd came_from, market.gd _came_from).
## The phone's home screen line "BANK $..." shows the vault cash.
##
## Message shapes (hood_rp_server/modules/economy.gd):
## - bank_open {} -> bank_state {ok, pocket, vault, where: "bank" | "atm" | "", bank: [x, y, z],
##   history: [{amount, what, game, at}]} or {ok: false, reason}. history is newest first; amount is signed
##   (+ into the vault); game is game seconds (GameState.clock() * 86400).
## - bank_move is never sent from here any more (2026-12-12): only the game's ATM screen moves money (parts/atm.gd),
##   and the server refuses a move without the ATM screen's req (economy.gd NO_PHONE_MOVES).
## - invoices_open {} -> invoices_state {ok, reason?, total, rows: [{kind, id, title, sub, owed, left, warrant,
##   pay: {channel, data} | {}}]}. Asked when the app opens, when Invoices opens, every POLL while Invoices is on
##   screen, and shortly after a payment. We never listen to police_state, vehicles_state or police_result (their own
##   apps do): the owning modules' refusals come back as their own toasts.
## - market_open {market: "legal"} for the Market row; the market's own messages belong to views/market.gd.
## - stocks_open {} -> stocks_state (hood_rp_server/modules/stocks.gd send_state; read only and answered anywhere):
##   {ok, day, fee, min_fee, cash, total, at_counter, companies: [{id, name, tag, about, price, prev, change, base,
##   floor, warn, danger, history: [{day, price, bailout?, low?}], held (thousandths), value, paid}], news: [{day, id,
##   name, text, up, bailout}]} or {ok: false, reason}. Only today and the past: the server never sends the week
##   ahead, and nothing here works one out. Asked when the app opens (feature `stocks` on), when Stock market opens
##   and every STOCKS_POLL while a stock screen is on screen. views/shares.gd hears the same answer and only opens its
##   window when it asked itself.
## - vault_view {} -> vault_list {ok, slots, rows: [{index, id, name, count, missing, wear, bag?}]} or {ok: false,
##   reason}: asked when the app opens, when Vault opens and every POLL while Vault is on screen (vault.gd answers at
##   most once per 0.8 s, anywhere).
##
## Game and loader pieces used:
## - hood.phone.add_app (loader api/phone.gd): build(page, ui), on_open, on_back; ui.title, ui.padded.
## - hood.phone.override_app(&"bank", cb) and on_built: the Bank icon (hidden on RP) opens Economy while RP is on,
##   and the vanilla page (PhoneWindow._show_bank) otherwise.
## - PhoneWindow._home_bank (the home screen's "BANK  $0" line), _mono_label, _padded, FG and DIM.
## - GameState.money_changed / bank_changed (autoload/game_state.gd): the vanilla _refresh_bank rewrites the home
##   line on these; we write ours after it. GameState.format_money.
## - MapWindow.set_marker(at) (ui/map_window.gd); UIManager.close(&"phone").
## - Engine meta `hood_rp_market` (views/market.gd) and `hood_rp_phone` (views/phone_layout.gd open_app).
##
## Typed amounts: this app has no amount to choose any more. The one amount picked inside it, the count on the
## Market's list-an-item screen, is drawn by views/market.gd and has a typed box there (parts/phone_keys.gd).

const APP_ID := "hood_rp_economy"
const MOD := "hood_rp"
const MARKET := "legal"
const MARKET_META := &"hood_rp_market"
const INVOICES_FEATURE := "invoices"
const STOCKS_FEATURE := "stocks"
## Seconds between two stocks_open asks while a stock screen is on show (a market day is minutes long).
const STOCKS_POLL := 5.0
## Past days shown for a company (modules/stocks.gd SHOWN_DAYS).
const STOCK_DAYS := 7
## Market news lines on the Stock market screen, newest first (the server keeps 16: modules/stocks.gd NEWS_KEPT).
const STOCK_NEWS_SHOWN := 5
const POLL := 2.0
## Seconds between two redraws of the Nearest ATM chip (its distance) and the hub's timers.
const REDRAW_EVERY := 0.5
## Seconds between two redraws of a market screen or the Market row while its timers run.
const MARKET_EVERY := 1.0
## Seconds a "PAY $X?" chip waits for the second press.
const CONFIRM_SECONDS := 4.0
## Seconds after a payment before Economy asks again (the owning module has answered by then).
const AFTER_PAY := 0.8
## Channels an invoice row may name: the owning modules' existing pay messages. Anything else is not sent.
const PAY_CHANNELS := ["police", "vehicles", "renew"]
## economy.gd ATM_REACH and ATM_GROUP (props/atm.gd Atm.REACH; world ATMs are in group "atm").
const ATM_REACH := 4.5
const ATM_GROUP := &"atm"
const SUMMARY_SIZE := 34
const CHIP_GOOD := Color(0.36, 0.86, 0.46)
const CHIP_BAD := Color(0.93, 0.36, 0.30)
const CHIP_CASH := Color(0.93, 0.92, 0.86)
const CHIP_VAULT := Color(0.36, 0.86, 0.46)
const CHIP_AMOUNT := Color(0.98, 0.80, 0.16)
const CHIP_OFF := Color(0.45, 0.45, 0.42)
const DAY := 86400   # game seconds in an in-game day
## History lines by the server's `what`.
const WHAT := {"deposit": "Deposit", "withdraw": "Withdrawal", "pay": "Pay, pockets full", "eviction": "From a lost lease",
	"added": "Added to your vault", "taken": "Taken from your vault", "bodycam": "Bodycam fine",
	"shares": "Stocks and Shares", "pawnbroker": "Pawnbroker sale"}
## Invoice row glyphs by the server's `kind`.
const KIND_GLYPH := {"ticket": &"news", "impound": &"car", "parking": &"car", "lease": &"key", "deposit": &"cash"}
## Screen titles.
const TITLES := {"home": "ECONOMY", "banking": "BANK ACCOUNT", "vault": "VAULT", "invoices": "INVOICES",
	"stocks": "STOCK MARKET", "stock": "STOCK MARKET"}

var hood
var net: Node
var _Row: GDScript
var _pages: Array[Dictionary] = []   # per built phone: {page, ui, list, status, title, shown}
var _phones: Array = []              # built PhoneWindows: the home screen's BANK line
var _state := {}
var _invoices := {}                  # the server's last invoices_state
var _invoices_ms := -1               # Time.get_ticks_msec() of the last invoices_state (the selftest reads it)
var _vault_list := {}                # the server's last vault_list (read only)
var _vault_ms := -1                  # Time.get_ticks_msec() of the last vault_list (the selftest reads it)
var _stocks := {}                    # the server's last stocks_state (read only)
var _stocks_ms := -1                 # Time.get_ticks_msec() of the last stocks_state (the selftest reads it)
var _stock_id := ""                  # the company on the "stock" screen
var _stocks_poll := 0.0
var _mode := "home"                  # "home", "banking", "vault", "market", "invoices", "stocks" or "stock"
var _confirm := ""                   # the invoice row waiting for its second press ("kind:id"), "" = none
var _confirm_left := 0.0
var _reask_left := -1.0              # seconds to a re-ask after a payment, < 0 = none
var _poll := 0.0
var _redraw_left := 0.0
var _market_left := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	var added: bool = hood.phone.add_app({
		"id": APP_ID,
		"label": "Economy",
		"glyph": &"bank",
		"build": _build,
		"on_open": _on_open,
		"on_back": _on_back,
	}, MOD)
	if not added:
		hood.log_info("the phone can't take apps in this game version: no Economy app", MOD)
	hood.phone.override_app(&"bank", _open_bank)
	hood.phone.on_built(func(phone, _root: Control) -> void:
		_phones.append(phone)
		_home_line())
	net.on("bank_state", _on_state)
	net.on("invoices_state", _on_invoices)
	net.on("vault_list", _on_vault_list)
	net.on("stocks_state", _on_stocks)
	net.active_changed.connect(func(on: bool) -> void:
		_state = {}
		_invoices = {}
		_vault_list = {}
		_stocks = {}
		_stock_id = ""
		_mode = "home"
		_confirm = ""
		_refresh(true)
		if on:
			net.request("bank_open", {})
			_ask_invoices())
	GameState.money_changed.connect(func(_cash) -> void: _home_line.call_deferred())
	GameState.bank_changed.connect(func() -> void: _home_line.call_deferred())


## The vanilla Bank icon (hidden on RP): Economy while RP is on, the game's own page otherwise.
func _open_bank(phone) -> void:
	if net.active and hood.phone.apps.has(APP_ID):
		var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
		if layout != null and layout.has_method(&"open_app"):
			layout.call(&"open_app", phone, APP_ID)
			return
	phone._show_bank()


# ------------------------------------------------------------------ phone hooks

func _build(page: VBoxContainer, ui) -> void:
	var phone = ui.phone
	var title: Control = ui.title("ECONOMY")
	page.add_child(title)
	var status: Label = phone._mono_label("", 13, PhoneWindow.FG)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(ui.padded(status, 10, 0, 10, 6))
	var list: VBoxContainer = _Row.list(ui, page)
	page.add_child(_Row.back_hint(ui))
	var entry := {"page": page, "ui": ui, "list": list, "status": status, "title": title.get_child(0), "shown": []}
	_pages.append(entry)
	_fill(entry)


func _on_open(_page: Control, _phone) -> void:
	_mode = "home"
	_confirm = ""
	if net.active:
		_ask()
		_ask_invoices()
		_ask_vault()
		_ask_stocks()
		net.request("market_open", {"market": MARKET})
	_refresh(true)


func _on_back(_page: Control, _phone) -> bool:
	_confirm = ""
	match _mode:
		"home":
			return false
		"market":
			var market = _market()
			if market == null or not market.back(MARKET):
				_mode = "home"
				_ask()
		"stock":
			_mode = "stocks"
		_:
			_mode = "home"
	_refresh(true)
	return true


func _process(delta: float) -> void:
	if not net.active:
		return
	_poll += delta
	_stocks_poll += delta
	_redraw_left -= delta
	_market_left -= delta
	if _confirm != "":
		_confirm_left -= delta
		if _confirm_left <= 0.0:
			_confirm = ""
			_refresh()
	if _reask_left >= 0.0:
		_reask_left -= delta
		if _reask_left < 0.0:
			_ask()
			_ask_invoices()
	if _market_left <= 0.0:
		_market_left = MARKET_EVERY
		var market = _market()
		if market != null and market.ticking(MARKET) and _on_screen():
			# the market's timers; on the hub only when the Market row's chip changed (_fill's key)
			_refresh(_mode == "market")
	if _redraw_left > 0.0:
		return
	_redraw_left = REDRAW_EVERY
	if _mode == "market" or not _on_screen():
		return
	if _poll >= POLL:
		_ask()   # where you stand changes as you walk
		if _mode == "invoices":
			_ask_invoices()
		elif _mode == "vault":
			_ask_vault()
	if (_mode == "stocks" or _mode == "stock") and _stocks_poll >= STOCKS_POLL:
		_ask_stocks()
	if _mode == "banking":
		_refresh()   # the Nearest ATM chip's distance (rebuilt only when it changed: _fill's key)


## Is an Economy page on screen?
func _on_screen() -> bool:
	for entry: Dictionary in _pages:
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return true
	return false


func _ask() -> void:
	_poll = 0.0
	net.request("bank_open", {})


func _ask_invoices() -> void:
	if net.feature_on(INVOICES_FEATURE):
		net.request("invoices_open", {})


func _ask_vault() -> void:
	net.request("vault_view", {})


func _ask_stocks() -> void:
	_stocks_poll = 0.0
	if net.feature_on(STOCKS_FEATURE):
		net.request("stocks_open", {})


func _on_stocks(data: Variant) -> void:
	if not data is Dictionary:
		return
	_stocks = data
	_stocks_ms = Time.get_ticks_msec()
	_refresh()


func _on_vault_list(data: Variant) -> void:
	if not data is Dictionary:
		return
	_vault_list = data
	_vault_ms = Time.get_ticks_msec()
	_refresh()


func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	_state = data
	_refresh()


func _on_invoices(data: Variant) -> void:
	if not data is Dictionary:
		return
	_invoices = data
	_invoices_ms = Time.get_ticks_msec()
	_refresh()


# ------------------------------------------------------------------ for the selftest (parts/selftest_economy.gd)

## The screen on show: "home", "banking", "vault", "market", "invoices", "stocks" or "stock".
func current_mode() -> String:
	return _mode


## The rows (buttons) of the Economy page on screen, in order; [] when none is on screen.
func screen_rows() -> Array:
	for entry: Dictionary in _pages:
		if not is_instance_valid(entry["page"]) or not (entry["page"] as Control).is_visible_in_tree():
			continue
		var out: Array = []
		for child: Node in (entry["list"] as Node).get_children():
			if child is Button and not child.is_queued_for_deletion():
				out.append(child)
		return out
	return []


## The server's last invoices_state and when it came (Time.get_ticks_msec(), -1 = never).
func invoices_info() -> Dictionary:
	return {"state": _invoices.duplicate(true), "ms": _invoices_ms}


## The server's last stocks_state and when it came (Time.get_ticks_msec(), -1 = never).
func stocks_info() -> Dictionary:
	return {"state": _stocks.duplicate(true), "ms": _stocks_ms}


## The server's last vault_list and when it came (Time.get_ticks_msec(), -1 = never).
func vault_info() -> Dictionary:
	return {"list": _vault_list.duplicate(true), "ms": _vault_ms}


# ------------------------------------------------------------------ drawing

## force: rebuild even if nothing the screen shows changed (a market redraw, a new screen).
func _refresh(force := false) -> void:
	_pages = _pages.filter(func(e: Dictionary) -> bool: return is_instance_valid(e["page"]) and is_instance_valid(e["list"]))
	for entry: Dictionary in _pages:
		if force:
			entry["shown"] = []
		_fill(entry)
	_home_line()


func _fill(entry: Dictionary) -> void:
	var key: Array = [_mode, _state.duplicate(), _invoices.duplicate(), _atm_chip(), net.active, _market_key(), _confirm,
		net.feature_on(INVOICES_FEATURE), _vault_list.duplicate(), _stocks.duplicate(), _stock_id,
		net.feature_on(STOCKS_FEATURE)]
	if _mode != "market" and entry["shown"] == key:
		return   # rebuilding resets the rows' hover, so only when something changed
	entry["shown"] = key
	var list: VBoxContainer = entry["list"]
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var status: Label = entry["status"]
	(entry["title"] as Label).text = String(TITLES.get(_mode, "ECONOMY"))
	status.visible = true
	status.text = ""
	if not net.active:
		status.text = hood.t("Economy works on HOOD RP servers only.")
		return
	match _mode:
		"market":
			var market = _market()
			if market == null:
				status.text = hood.t("The market isn't loaded.")
			else:
				market.attach(MARKET, _refresh.bind(true), _back_to_market)
				market.fill(MARKET, entry)
		"banking":
			_fill_banking(entry)
		"vault":
			_fill_vault(entry)
		"invoices":
			_fill_invoices(entry)
		"stocks":
			_fill_stocks(entry)
		"stock":
			_fill_stock(entry)
		_:
			_fill_home(entry)
	if _mode != "market" and status.text == "":
		status.visible = false


## The bank's own refusal or wait text for the status line, "" when the bank answered ok.
func _bank_wait_text() -> String:
	if _state.is_empty():
		return hood.t("Asking the bank...")
	if not bool(_state.get("ok", false)):
		return String(_state.get("reason", hood.t("The bank is closed on this server.")))
	return ""


func _where() -> String:
	return String(_state.get("where", "")) if bool(_state.get("ok", false)) else ""


## The hub: four category rows in three sections, the Stock market row in its own, then the Coming soon business row. Drawn before the server answers
## too (the rows then say they are asking).
func _fill_home(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var status: Label = entry["status"]
	var wait := _bank_wait_text()
	status.text = wait
	status.visible = wait != ""
	_summary(entry)
	list.add_child(_Row.section(ui, hood.t("MONEY"),
		hood.t("Your bank account is the cash in your vault. Deposit and withdraw at any ATM.")))
	# Bank account (read only)
	var known_cash := bool(_state.get("ok", false))
	list.add_child(_Row.make(ui, &"atm", hood.t("Bank account"),
		wait if wait != "" else hood.t("See your balance and last moves"),
		GameState.format_money(int(_state.get("vault", 0))) if known_cash else "...",
		CHIP_VAULT if known_cash else CHIP_OFF, _go.bind("banking")))
	# Vault
	var known := bool(_vault_list.get("ok", false)) and _vault_list.get("rows") is Array
	var used := (_vault_list["rows"] as Array).size() if known else 0
	list.add_child(_Row.make(ui, &"bag", hood.t("Vault"), hood.t("See the items kept at the bank"),
		"%d/%d" % [used, int(_vault_list.get("slots", 48))] if known else hood.t("AT BANK"),
		CHIP_VAULT if known else CHIP_OFF, _go.bind("vault")))
	# Market
	list.add_child(_Row.section(ui, hood.t("MARKET"), hood.t("Buy from and sell to other players, legally.")))
	var market = _market()
	if market != null:
		market.attach(MARKET, _refresh.bind(true), _back_to_market)
		var info: Dictionary = market.summary(MARKET)
		var colour: Color = info.get("colour", CHIP_CASH)
		list.add_child(_Row.make(ui, &"cash", hood.t("Market"), String(info.get("sub", "")),
			String(info.get("chip", "")), colour, _open_market))
	else:
		list.add_child(_Row.make(ui, &"cash", hood.t("Market"), hood.t("The market isn't loaded."), hood.t("N/A"),
			CHIP_OFF, Callable()))
	# Invoices
	list.add_child(_Row.section(ui, hood.t("BILLS"),
		hood.t("Tickets, pound fees and rent coming due. Pay them from here.")))
	var inv := _invoice_summary()
	list.add_child(_Row.make(ui, &"card", hood.t("Invoices"), String(inv["sub"]), String(inv["chip"]),
		inv["colour"], _go.bind("invoices")))
	# Stock market (read only; trading is at the bank clerk)
	list.add_child(_Row.section(ui, hood.t("STOCK MARKET"),
		hood.t("Today's share prices, the last days and the news. Buy and sell at the bank clerk.")))
	var st := _stocks_summary()
	list.add_child(_Row.make(ui, &"bank", hood.t("Stock market"), String(st["sub"]), String(st["chip"]), st["colour"],
		_go.bind("stocks")))
	# Business management (coming soon): never presses
	list.add_child(_Row.section(ui, hood.t("BUSINESS, COMING SOON"),
		hood.t("Run a business you own from your phone: stock, prices, staff and takings.")))
	list.add_child(_Row.make(ui, &"shop", hood.t("Business management"), hood.t("Not open yet"), hood.t("SOON"),
		CHIP_OFF, Callable()))


## The Invoices row on the hub: {sub, chip, colour}.
func _invoice_summary() -> Dictionary:
	if not net.feature_on(INVOICES_FEATURE):
		return {"sub": hood.t("Invoices are off on this server. Last moves inside"), "chip": hood.t("OFF"),
			"colour": CHIP_OFF}
	if _invoices.is_empty():
		return {"sub": hood.t("Asking..."), "chip": "...", "colour": CHIP_OFF}
	if not bool(_invoices.get("ok", false)):
		return {"sub": String(_invoices.get("reason", hood.t("Invoices are off on this server."))), "chip": hood.t("OFF"),
			"colour": CHIP_OFF}
	var count := 0
	var warrant := false
	for row: Variant in _invoice_rows():
		if not ((row as Dictionary).get("pay", {}) as Dictionary).is_empty():
			count += 1
		if bool((row as Dictionary).get("warrant", false)):
			warrant = true
	var total := int(_invoices.get("total", 0))
	if count == 0:
		return {"sub": hood.t("Nothing to pay"), "chip": hood.t("NONE"), "colour": CHIP_OFF}
	var sub: String = hood.t("1 to pay") if count == 1 else hood.t("%d to pay") % count
	if warrant:
		return {"sub": sub, "chip": hood.t("WARRANT"), "colour": CHIP_BAD}
	return {"sub": sub, "chip": GameState.format_money(total), "colour": CHIP_AMOUNT}


## The Stock market row on the hub: {sub, chip, colour}.
func _stocks_summary() -> Dictionary:
	if not net.feature_on(STOCKS_FEATURE):
		return {"sub": hood.t("Stocks and Shares is closed on this server."), "chip": hood.t("OFF"), "colour": CHIP_OFF}
	if _stocks.is_empty():
		return {"sub": hood.t("Asking the bank..."), "chip": "...", "colour": CHIP_OFF}
	if not bool(_stocks.get("ok", false)):
		return {"sub": String(_stocks.get("reason", hood.t("Stocks and Shares is closed on this server."))),
			"chip": hood.t("OFF"), "colour": CHIP_OFF}
	var sub: String = hood.t("Market day %d, %d companies") % [int(_stocks.get("day", 0)), _companies().size()]
	var total := int(_stocks.get("total", 0))
	if _holds_any():
		return {"sub": sub, "chip": GameState.format_money(total), "colour": CHIP_VAULT}
	return {"sub": sub, "chip": hood.t("NO SHARES"), "colour": CHIP_OFF}


## The server's company rows (dictionaries only), in its order.
func _companies() -> Array:
	var out: Array = []
	var rows: Variant = _stocks.get("companies", [])
	if rows is Array:
		for row: Variant in rows:
			if row is Dictionary:
				out.append(row)
	return out


func _company_of(id: String) -> Dictionary:
	for c: Dictionary in _companies():
		if String(c.get("id", "")) == id:
			return c
	return {}


func _holds_any() -> bool:
	for c: Dictionary in _companies():
		if int(c.get("held", 0)) > 0:
			return true
	return false


## The status line text for the stock screens while the server has not answered ok, "" once it has.
func _stocks_wait_text() -> String:
	if not net.feature_on(STOCKS_FEATURE):
		return hood.t("Stocks and Shares is closed on this server.")
	if _stocks.is_empty():
		return hood.t("Asking the bank for today's prices...")
	if not bool(_stocks.get("ok", false)):
		return String(_stocks.get("reason", hood.t("Stocks and Shares is closed on this server.")))
	return ""


## Stock market: the clerk line, your shares' worth, then one row per company (press: its own screen).
func _fill_stocks(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var status: Label = entry["status"]
	var wait := _stocks_wait_text()
	if wait != "":
		status.text = wait
		return
	status.text = hood.t("Buying and selling happen at the bank clerk, with the cash in your vault.")
	list.add_child(_Row.make(ui, &"bag", hood.t("Your shares"), hood.t("What they would sell for now, after the fee"),
		GameState.format_money(int(_stocks.get("total", 0))), CHIP_VAULT if _holds_any() else CHIP_OFF, Callable()))
	list.add_child(_caption(phone, hood.t("MARKET DAY %d") % int(_stocks.get("day", 0))))
	for c: Dictionary in _companies():
		var id := String(c.get("id", ""))
		var sub: String = hood.t("%s, %s today") % [String(c.get("tag", "")), _move_text(float(c.get("change", 0.0)))]
		var held := int(c.get("held", 0))
		if held > 0:
			sub += hood.t(", you hold %s (%s)") % [_shares_text(held), GameState.format_money(int(c.get("value", 0)))]
		if bool(c.get("danger", false)):
			sub += hood.t(", near its floor")
		list.add_child(_Row.make(ui, &"cash", String(c.get("name", id)), sub, _price(float(c.get("price", 0.0))),
			_move_colour(float(c.get("change", 0.0))), _open_stock.bind(id)))
	# The market's latest news, plain lines (never rows: the company rows stay the only presses here)
	list.add_child(_caption(phone, hood.t("MARKET NEWS")))
	var news: Array = _stocks.get("news", []) if _stocks.get("news") is Array else []
	var shown := 0
	for n: Variant in news:
		if not n is Dictionary or shown >= STOCK_NEWS_SHOWN:
			continue
		var row: Dictionary = n
		var mark: String = hood.t("BAILOUT") if bool(row.get("bailout", false)) else (hood.t("UP")
			if bool(row.get("up", false)) else hood.t("DOWN"))
		list.add_child(_dim_line(phone, hood.t("Day %d, %s, %s: %s") % [int(row.get("day", 0)),
			String(row.get("name", "")), mark, String(row.get("text", ""))]))
		shown += 1
	if shown == 0:
		list.add_child(_dim_line(phone, hood.t("No news yet.")))
	elif news.size() > shown:
		list.add_child(_dim_line(phone, hood.t("Open a company for all of its news.")))
	list.add_child(_dim_line(phone, hood.t("To buy or sell, talk to the clerk at the bank counter.")))


## One company: its line, today, your holding, then its last days and its news (read only).
func _fill_stock(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var status: Label = entry["status"]
	var wait := _stocks_wait_text()
	if wait != "":
		status.text = wait
		return
	var c := _company_of(_stock_id)
	if c.is_empty():
		status.text = hood.t("This company is not on the market.")
		return
	var change := float(c.get("change", 0.0))
	status.text = "%s (%s). %s" % [String(c.get("name", "")), String(c.get("tag", "")), String(c.get("about", ""))]
	list.add_child(_Row.make(ui, &"cash", hood.t("Today"), hood.t("%s since yesterday") % _move_text(change),
		_price(float(c.get("price", 0.0))), _move_colour(change), Callable()))
	var held := int(c.get("held", 0))
	if held > 0:
		list.add_child(_Row.make(ui, &"bag", hood.t("Your holding"), hood.t("%s shares, you paid %s") % [
			_shares_text(held), GameState.format_money(int(c.get("paid", 0)))],
			GameState.format_money(int(c.get("value", 0))), CHIP_VAULT, Callable()))
	else:
		list.add_child(_Row.make(ui, &"bag", hood.t("Your holding"), hood.t("No shares in this company"),
			hood.t("NONE"), CHIP_OFF, Callable()))
	if bool(c.get("danger", false)):
		list.add_child(_Row.make(ui, &"lock", hood.t("Close to its floor"),
			hood.t("At %s it goes bankrupt and holdings are diluted") % _price(float(c.get("floor", 0.0))),
			hood.t("RISK"), CHIP_BAD, Callable()))
	list.add_child(_caption(phone, hood.t("LAST %d DAYS") % STOCK_DAYS))
	var days: Array = []
	if c.get("history") is Array:
		for h: Variant in c["history"]:
			if h is Dictionary:
				days.append(h)
	days = days.slice(maxi(0, days.size() - STOCK_DAYS))
	if days.is_empty():
		list.add_child(_dim_line(phone, hood.t("No past days yet.")))
	var before := -1.0
	var moves: Array = []   # the move of each day against the day before it, oldest first
	for h: Dictionary in days:
		var p := float(h.get("price", 0.0))
		moves.append((p - before) / before if before > 0.0 else 0.0)
		before = p
	for i in range(days.size() - 1, -1, -1):
		var h: Dictionary = days[i]
		var bailed := bool(h.get("bailout", false))
		var sub: String = hood.t("City bailout") if bailed else (_move_text(float(moves[i])) if i > 0
			else hood.t("Oldest day shown"))
		var colour: Color = CHIP_AMOUNT if bailed else _move_colour(float(moves[i]))
		list.add_child(_Row.make(ui, &"news", hood.t("Day %d") % int(h.get("day", 0)), sub,
			_price(float(h.get("price", 0.0))), colour, Callable()))
	list.add_child(_caption(phone, hood.t("NEWS")))
	var shown := 0
	var news: Variant = _stocks.get("news", [])
	if news is Array:
		for n: Variant in news:
			if not n is Dictionary or String((n as Dictionary).get("id", "")) != _stock_id:
				continue
			var row: Dictionary = n
			var bail := bool(row.get("bailout", false))
			var mark: String = hood.t("BAILOUT") if bail else (hood.t("UP") if bool(row.get("up", false)) else hood.t("DOWN"))
			list.add_child(_dim_line(phone, hood.t("Day %d, %s: %s") % [int(row.get("day", 0)), mark,
				String(row.get("text", ""))]))
			shown += 1
	if shown == 0:
		list.add_child(_dim_line(phone, hood.t("No news about this company yet.")))
	list.add_child(_dim_line(phone, hood.t("To buy or sell, talk to the clerk at the bank counter.")))


func _move_text(change: float) -> String:
	return "%s%.1f%%" % ["+" if change >= 0.0 else "", change * 100.0]


func _move_colour(change: float) -> Color:
	if is_zero_approx(change):
		return CHIP_CASH
	return CHIP_GOOD if change > 0.0 else CHIP_BAD


## A share price: whole dollars as the game writes money, else two decimals.
func _price(amount: float) -> String:
	if is_equal_approx(amount, floorf(amount)):
		return GameState.format_money(int(amount))
	return "$%.2f" % amount


## Shares from thousandths (modules/stocks.gd `held`).
func _shares_text(milli: int) -> String:
	if milli % 1000 == 0:
		return str(int(milli / 1000.0))
	return String.num(float(milli) / 1000.0, 3)


func _open_stock(id: String) -> void:
	_stock_id = id
	_mode = "stock"
	_refresh(true)


## The server's invoice rows that are dictionaries with a `pay` dictionary.
func _invoice_rows() -> Array:
	var out: Array = []
	var rows: Variant = _invoices.get("rows", [])
	if not rows is Array:
		return out
	for row: Variant in rows:
		if row is Dictionary:
			var copy: Dictionary = (row as Dictionary).duplicate()
			if not copy.get("pay") is Dictionary:
				copy["pay"] = {}
			out.append(copy)
	return out


## Bank account, read only: the summary, where money moves, Nearest ATM and Mark the bank, then LAST MOVES.
func _fill_banking(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var status: Label = entry["status"]
	var wait := _bank_wait_text()
	if wait != "":
		status.text = wait
		return
	_summary(entry)
	var where := _where()
	var how: String = hood.t("You're at an ATM: press F on it to deposit or withdraw.") if where == "atm" else (
		hood.t("You're in the bank: use an ATM here to deposit or withdraw.") if where == "bank"
		else hood.t("Deposit and withdraw at any ATM. Nothing moves from the phone."))
	list.add_child(_dim_line(phone, how))
	var chip := _atm_chip()
	list.add_child(_Row.make(ui, &"map", hood.t("Nearest ATM"), hood.t("Put it on your map"),
		chip if chip != "" else hood.t("NONE"), CHIP_GOOD if where != "" else CHIP_AMOUNT,
		_mark_atm if chip != "" else Callable()))
	list.add_child(_Row.make(ui, &"bank", hood.t("Mark the bank"), hood.t("Put the bank on your map"),
		hood.t("MAP"), CHIP_AMOUNT, _mark_bank))
	_fill_history(phone, ui, list)


## The money summary at the top of the hub and Bank account: VAULT CASH big, then pocket, shares, bills, where.
func _summary(entry: Dictionary) -> void:
	var phone = entry["ui"].phone
	var list: VBoxContainer = entry["list"]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var known := bool(_state.get("ok", false))
	var head: Label = phone._mono_label(hood.t("VAULT CASH"), 11, PhoneWindow.DIM)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(head)
	var big: Label = phone._mono_label(GameState.format_money(int(_state.get("vault", 0))) if known else "...",
		SUMMARY_SIZE, CHIP_VAULT)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(big)
	box.add_child(phone._make_id_line(hood.t("Pocket cash"),
		GameState.format_money(int(_state.get("pocket", 0))) if known else "..."))
	var shares := "..."
	if not net.feature_on(STOCKS_FEATURE):
		shares = hood.t("Off")
	elif bool(_stocks.get("ok", false)):
		shares = GameState.format_money(int(_stocks.get("total", 0)))
	box.add_child(phone._make_id_line(hood.t("Shares"), shares))
	var owed := "..."
	if not net.feature_on(INVOICES_FEATURE):
		owed = hood.t("Off")
	elif bool(_invoices.get("ok", false)):
		owed = GameState.format_money(int(_invoices.get("total", 0)))
	box.add_child(phone._make_id_line(hood.t("Bills owed"), owed))
	var where := _where()
	var place: String = "..." if not known else (hood.t("In the bank") if where == "bank" else (
		hood.t("At an ATM") if where == "atm" else hood.t("Away from ATMs")))
	box.add_child(phone._make_id_line(hood.t("Where"), place))
	list.add_child(phone._padded(box, 4, 4, 4, 8))


## Vault, read only: a status line, Vault cash, Mark the bank, then what is in the vault (no row moves anything).
func _fill_vault(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var status: Label = entry["status"]
	status.text = hood.t("To put in or take out, talk to the clerk at the bank counter.")
	if bool(_state.get("ok", false)):
		list.add_child(_Row.make(ui, &"bank", hood.t("Vault cash"), hood.t("Your account, kept at the bank"),
			GameState.format_money(int(_state.get("vault", 0))), CHIP_VAULT, Callable()))
	list.add_child(_Row.make(ui, &"map", hood.t("Mark the bank"), hood.t("Put the bank on your map"),
		hood.t("MAP"), CHIP_OFF, _mark_bank))
	if _vault_list.is_empty():
		list.add_child(_caption(phone, hood.t("IN YOUR VAULT")))
		list.add_child(_dim_line(phone, hood.t("Asking the bank...")))
		return
	if not bool(_vault_list.get("ok", false)):
		list.add_child(_caption(phone, hood.t("IN YOUR VAULT")))
		list.add_child(_dim_line(phone, String(_vault_list.get("reason", hood.t("The vault is closed on this server.")))))
		return
	var rows: Array = []
	for row: Variant in _vault_list.get("rows", []):
		if row is Dictionary:
			rows.append(row)
	list.add_child(_caption(phone, hood.t("IN YOUR VAULT, %d OF %d SLOTS") % [rows.size(),
		int(_vault_list.get("slots", 48))]))
	if rows.is_empty():
		list.add_child(_dim_line(phone, hood.t("Your vault is empty.")))
		return
	for row: Dictionary in rows:
		list.add_child(_vault_row(ui, row))


## One vault slot, read only: an item (name, wear) or a bag (label, what is inside); the count as the chip.
func _vault_row(ui, row: Dictionary) -> Control:
	var count := int(row.get("count", 0))
	var item_name := String(row.get("name", row.get("id", "?")))
	var bag: Variant = row.get("bag")
	if bag is Dictionary:
		var label := String((bag as Dictionary).get("label", "Bag"))
		var items := int((bag as Dictionary).get("items", 0))
		var inside: String = hood.t("Bag, empty") if items <= 0 else (hood.t("Bag, 1 item inside") if items == 1
			else hood.t("Bag, %d items inside") % items)
		return _Row.make(ui, &"bag", label, inside, "x%d" % count, CHIP_CASH, Callable())
	var sub: String = hood.t("Kept at the bank")
	if bool(row.get("missing", false)):
		sub = hood.t("From a mod this server no longer runs")
	elif row.has("wear") and row.get("wear") != null and float(row.get("wear")) >= 0.0 and float(row.get("wear")) < 1.0:
		sub = hood.t("Condition %d%%") % int(round(float(row.get("wear")) * 100.0))   # wear 1.0 is new (Inventory.wear_of)
	return _Row.make(ui, &"bag", item_name if not bool(row.get("missing", false)) else "?", sub, "x%d" % count, CHIP_CASH,
		Callable())


## Invoices: TO PAY (the bills, then read only rows), then LAST MOVES.
func _fill_invoices(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	list.add_child(_caption(phone, hood.t("TO PAY")))
	if not net.feature_on(INVOICES_FEATURE):
		list.add_child(_dim_line(phone, hood.t("Invoices are off on this server.")))
	elif _invoices.is_empty():
		list.add_child(_dim_line(phone, hood.t("Asking...")))
	elif not bool(_invoices.get("ok", false)):
		list.add_child(_dim_line(phone, String(_invoices.get("reason", hood.t("Invoices are off on this server.")))))
	else:
		var rows := _invoice_rows()
		var payable := 0
		for row: Dictionary in rows:
			if not (row["pay"] as Dictionary).is_empty():
				payable += 1
		if payable == 0:
			list.add_child(_dim_line(phone, hood.t("Nothing to pay.")))
		for row: Dictionary in rows:
			list.add_child(_invoice_row(ui, row))
		if payable > 0:
			list.add_child(_dim_line(phone, hood.t("Paid from the cash on you. Total %s.") %
				GameState.format_money(int(_invoices.get("total", 0)))))


## One bill: glyph by kind, its title and line, the amount as the chip. Press twice to pay; read only rows don't press.
func _invoice_row(ui, row: Dictionary) -> Control:
	var kind := String(row.get("kind", ""))
	var key := "%s:%s" % [kind, String(row.get("id", ""))]
	var pay: Dictionary = row["pay"]
	var owed := int(row.get("owed", 0))
	var warrant := bool(row.get("warrant", false))
	var glyph: StringName = &"lock" if warrant else StringName(KIND_GLYPH.get(kind, &"card"))
	var chip: String = GameState.format_money(owed) if owed > 0 else hood.t("INFO")
	var colour: Color = CHIP_BAD if warrant else CHIP_AMOUNT
	var press := Callable()
	if pay.is_empty():
		colour = CHIP_OFF
		if kind == "deposit" and owed > 0:
			chip = GameState.format_money(owed)
	else:
		press = _press_invoice.bind(key, pay)
		if _confirm == key:
			chip = hood.t("PAY %s?") % GameState.format_money(owed)
			colour = CHIP_GOOD
	return _Row.make(ui, glyph, String(row.get("title", "")), String(row.get("sub", "")), chip, colour, press)


func _caption(phone, text: String) -> Control:
	var caption: Label = phone._mono_label(text, 11, PhoneWindow.DIM)
	return phone._padded(caption, 2, 10, 2, 0)


func _dim_line(phone, text: String) -> Control:
	var line: Label = phone._mono_label(text, 11, PhoneWindow.DIM)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return phone._padded(line, 2, 0, 2, 0)


## The nearest working world ATM to the local player, or null (no player yet, or none). The same ATMs economy.gd
## at_atm counts: group ATM_GROUP, not placed by a player (meta prop_item_id), not broken.
func _nearest_atm() -> Node3D:
	var player: Variant = UIManager.local_player
	if not is_instance_valid(player) or not (player is Node3D) or not (player as Node3D).is_inside_tree():
		return null
	var at: Vector3 = (player as Node3D).global_position
	var best: Node3D = null
	var best_d := -1.0
	for node: Node in (player as Node3D).get_tree().get_nodes_in_group(ATM_GROUP):
		var atm := node as Node3D
		if atm == null or atm.has_meta(&"prop_item_id"):
			continue
		if atm.has_method(&"is_broken") and bool(atm.call(&"is_broken")):
			continue
		var d := at.distance_to(atm.global_position)
		if best_d < 0.0 or d < best_d:
			best_d = d
			best = atm
	return best


## The Nearest ATM chip: "HERE" within ATM_REACH, else the distance in whole metres; "" when there is none. Only
## worked out on the Bank account screen.
func _atm_chip() -> String:
	if _mode != "banking":
		return ""
	var atm := _nearest_atm()
	var player: Variant = UIManager.local_player
	if atm == null or not is_instance_valid(player):
		return ""
	var d := (player as Node3D).global_position.distance_to(atm.global_position)
	if d <= ATM_REACH:
		return hood.t("HERE")
	return "%dM" % floori(d)


func _mark_atm() -> void:
	var atm := _nearest_atm()
	if atm == null:
		return
	MapWindow.set_marker(atm.global_position)
	hood.ui.toast(hood.t("The nearest ATM is marked on your map."), 1)


## "Last moves": one plain row per move of vault cash, as the server lists them (newest first).
func _fill_history(phone, ui, list: VBoxContainer) -> void:
	list.add_child(_caption(phone, hood.t("LAST MOVES")))
	var rows: Variant = _state.get("history", [])
	if not rows is Array or (rows as Array).is_empty():
		list.add_child(_dim_line(phone, hood.t("No moves of your vault cash yet.") if bool(_state.get("ok", false))
			else _bank_wait_text()))
		return
	for row: Variant in rows:
		if not row is Dictionary:
			continue
		var amount := int((row as Dictionary).get("amount", 0))
		var what: String = str((row as Dictionary).get("what", ""))
		var title: String = hood.t(String(WHAT.get(what, "Vault cash")))
		var when: String = _game_time(int((row as Dictionary).get("game", 0)))
		var chip: String = ("+" if amount > 0 else "") + GameState.format_money(amount)
		list.add_child(_Row.make(ui, &"bank" if amount > 0 else &"cash", title, when, chip,
			CHIP_VAULT if amount > 0 else CHIP_CASH, Callable()))


## Game seconds as "Day 3, 14:20" (day 1 is the first in-game day, as GameState.clock() counts).
func _game_time(game_seconds: int) -> String:
	var day: int = maxi(game_seconds, 0) / DAY + 1
	var minutes: int = posmod(game_seconds, DAY) / 60
	return hood.t("Day %d, %02d:%02d") % [day, minutes / 60, minutes % 60]


## The home screen's "BANK  $..." line shows the vault cash on RP servers.
func _home_line() -> void:
	if not net.active or not bool(_state.get("ok", false)):
		return
	var text := "BANK  %s" % GameState.format_money(int(_state.get("vault", 0)))
	_phones = _phones.filter(func(p) -> bool: return is_instance_valid(p))
	for phone in _phones:
		var line: Variant = phone.get(&"_home_bank")
		if line is Label:
			(line as Label).text = text


# ------------------------------------------------------------------ Market (views/market.gd)

## The market screens (views/market.gd), or null while they are missing.
func _market():
	if not Engine.has_meta(MARKET_META):
		return null
	var market = Engine.get_meta(MARKET_META)
	return market if is_instance_valid(market) else null


## What the Market row shows, so the hub redraws when it changes.
func _market_key() -> Dictionary:
	var market = _market()
	return market.summary(MARKET) if market != null else {}


func _open_market() -> void:
	var market = _market()
	if market == null:
		return
	market.attach(MARKET, _refresh.bind(true), _back_to_market)
	market.open(MARKET)
	_mode = "market"
	_refresh(true)


## Back from Texts opened on the Market (market.gd _came_from, phone_layout.gd came_from): Economy is open again on
## its hub; show the market screen the player left (the market keeps its own screen).
func _back_to_market() -> void:
	_mode = "market"
	_refresh(true)


# ------------------------------------------------------------------ presses

## A hub row: open its screen (and ask for what it shows).
func _go(mode: String) -> void:
	_mode = mode
	_confirm = ""
	if net.active:
		_ask()
		if mode == "invoices":
			_ask_invoices()
		elif mode == "vault":
			_ask_vault()
		elif mode == "stocks":
			_ask_stocks()
	_refresh(true)


## First press: the chip asks "PAY $X?". Second press within CONFIRM_SECONDS: the owning module's own message.
func _press_invoice(key: String, pay: Dictionary) -> void:
	if _confirm != key:
		_confirm = key
		_confirm_left = CONFIRM_SECONDS
		_refresh()
		return
	_confirm = ""
	var channel := String(pay.get("channel", ""))
	var data: Variant = pay.get("data", {})
	if PAY_CHANNELS.has(channel) and data is Dictionary:
		net.request(channel, data)
		_reask_left = AFTER_PAY
	_refresh()


## The bank on the map (the server's bank point), as the vault does when it is refused away from the counter.
func _mark_bank() -> void:
	var at: Variant = _state.get("bank")
	if not at is Array or (at as Array).size() != 3:
		return
	var point := Vector3(float(at[0]), float(at[1]), float(at[2]))
	if point == Vector3.ZERO:
		return
	MapWindow.set_marker(point)
	hood.ui.toast(hood.t("The bank is marked on your map."), 1)
