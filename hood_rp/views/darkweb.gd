extends Node
## Dark web app on the in-game phone (feature switch `darkweb`; server: hood_rp_server/modules/darkweb.gd, design in
## docs/darkweb.md). Registered as `hood_rp_darkweb`, so it takes the place of the Coming soon placeholder
## (views/phone_layout.gd); the icon shows while RP is on, like the placeholder did. While the server has the feature
## off, the page says so and offers nothing.
##
## A front page with two rows, Black Market and Contracts, and a third, Heists, while the server has `heists` on.
##   - Black Market: the ILLEGAL goods market (drugs, guns, contraband), drawn by views/market.gd (Engine meta
##     `hood_rp_market`, server modules/market.gd): list what you carry that is illegal, see other players'
##     anonymous listings and say "I want it" (phone numbers swapped by text, trade in person), NPC buyers who call
##     (one call at a time, 30 s apart; an ON/OFF switch turns them off) and give you a drop-off job. Legal goods
##     are refused there (they go on Economy > Market).
##   - Contracts: the criminal jobs by draw, two screens drawn like the Leases app with the shared row (phone_row.gd):
##   1. Work: one row per criminal job (Corner round, Box parts, Assassination) with how many names are in its pool
##      and the next draw time ("3 in the pool · next draw 18:00", both from the server, never whose names), and your
##      status as the chip (IN, GANG IN, ON HOLD, YOURS, or OPEN).
##   2. One job: put your name in or take it out, the same for your gang if you are in one, and the pool and draw
##      times. The phone's back button returns to the list, then to the front page.
##   - Heists (server modules/heists.gd, docs/heists.md): the game's own heists, planned by a gang crew. A list of
##     heists with area, difficulty and potential profit, chip OPEN, PLAN, LIVE, HOT or a lock; one heist shows what
##     the game's Mission Planner shows (target, payout, time, crew size, bags, security, the gear the crew carries)
##     and the crew's buttons: plan, join, leave, start, call off. Requests `heists_open` {}, `heists_plan` {heist},
##     `heists_join` / `heists_leave` / `heists_start` / `heists_abort` {}; the server answers with `heists_state`.
##
##   - Licences (2026-12-11, server modules/careers.gd, docs/careers.md "Weapon and tool licences"): the illegal
##     line, Explosives (grenades), Terror (trap bombs) and Safecracking (the heist drill), bought with pocket cash.
##     The black market dealer at the old market downstairs sells those goods only to holders (J24: and only there, on the
##     KASTEL Network, to a character who met the cashier; the Black Market's locals sell no weapon stock up top).
##     Requests `weapon_licences_get` {}
##     and `weapon_licence_buy` {licence}; answers `weapon_licences` and `weapon_licence_result`.
##
## KASTEL Network (G1, Rekington 2026-12-11): downstairs at the Lucky 14 (the server's underground_state says inside
## and not jammed) this app becomes the KASTEL Network app: its icon reads "KASTEL Network" (phone_layout.gd
## set_app_label), its page and the home screen take the criminal look, red with a darker red accent
## (phone_layout.gd set_look "kastel", like the police phone's blue and red), and its front page opens with the
## network's own drilldowns before the Dark web rows:
##   - Illegal banking: the Lucky 14 stash (views/stash_window.gd ask_open(true), stash_open {app: true}), usable
##     anywhere downstairs without the cashier; the server (modules/underground.gd) checks downstairs again.
##   - Crypto (I1 rework): your wallet pinned at the top (not a menu row), the three coins, Recent transactions (the
##     exchange's trades, nobody named, yours marked) and the word downstairs. A coin's Price opens what moved it
##     (market price, how far supply lifts it off the floor, trading pressure, floor, its news), Last days the day by
##     day list, Supply what supply, the exchange's coins, circulation, the network and the rigs pushing it down (J42) mean, with the numbers; each coin row shows its circulating supply and network (G2). Buy and Sell open an
##     amount screen: a box you tap and type the number into (parts/phone_keys.gd, as the plate box), or quick picks;
##     then crypto_quote shows the trade's numbers (fill, the price after, the exchange's coins before and after, the
##     unchanged supply); CONFIRM sends crypto_trade with the quoted fill. Server modules/crypto.gd, docs/crypto.md.
##   - Stocks (I1, 2026-12-12): the illegal stock market (server modules/kastel_stocks.gd): Lenny's Greatest Hits,
##     Harbour Boys Security and Gaul Suedman's Firm, on the legal market's rules (weekly path, news, bailouts), pocket
##     cash, traded here only. Your shares pinned at the top; a company opens Price (the news that moved it), Last days
##     (day by day), Buy and Sell (a typed amount, then a confirm page with the total). The legal market stays at the
##     bank clerk. J63: Short and Cover the same way (collateral from your pockets, the forced cover price shown), and
##     Orders: a stop loss and a take profit picked as a step under or over today's price (kastel_stocks_orders);
##     the server fills them every market day (data/stock_orders.gd).
##   - Licences: the illegal line, bought here now (careers.gd illegal_where "downstairs"). Above ground the Dark web
##     only points there.
## Back walks up one level. Leaving downstairs turns it back into the Dark web (on its front page). A police phone
## never has this app (phone_layout.gd ILLEGAL_APPS) and never turns KASTEL.
## The unlock (J25, Rekington 2026-12-14): the app turns KASTEL only for a character the server says has met the Lucky
## 14 cashier (kastel_access {unlocked}, server modules/kastel_network.gd); before that it stays the Dark web
## downstairs too, and the server refuses every KASTEL request anyway. The first talk with a cashier sends
## kastel_access {open: "crypto"}: once the talk window closes (and the player is still downstairs) the phone opens on
## the KASTEL crypto screen. Asked with kastel_access {} when RP turns on.
## Hooks (tester): Engine.get_meta(&"hood_rp_darkweb") is this node: kastel() -> bool, unlocked() -> bool,
## kastel_rows() -> Array of the drilldown ids the KASTEL front page shows now, app_label() -> String, drawn() -> Array
## (what the screen shows), view() -> String, open_kastel(screen, id, side, about), type_amount(text) -> String, amount_count() -> int.
## open_screen(phone, "crypto" | "stocks") (J62): the Lucky 14 cashier's TRADE COINS / TRADE STOCKS (views/banker.gd)
## open this app on that screen, downstairs only.
##
## Requests: `darkweb_open` {}, `darkweb_join` / `darkweb_leave` {job, as_gang}, and for the front page
## `market_open` {market: "black"} (the market's own messages belong to views/market.gd). The server checks everything, answers
## with an alert (toast and sound, parts/alerts.gd) and sends `darkweb_state` (see the server's `_state_for`).

const APP_ID := "hood_rp_darkweb"
const MOD := "hood_rp"
## The game's own job glyphs (jobs/jobs_catalog.gd `glyph` of each template).
const GLYPHS := {"weed_round": &"leaf", "atm_parts": &"atm", "hitman": &"crosshair"}
const CHIP_IN := Color(0.36, 0.86, 0.46)
const CHIP_HOLD := Color(0.98, 0.80, 0.16)
const CHIP_YOURS := Color(0.93, 0.92, 0.86)
const CHIP_OPEN := Color(0.45, 0.45, 0.42)
const CHIP_OUT := Color(0.86, 0.33, 0.30)
const MARKET := "black"
const MARKET_META := &"hood_rp_market"
const REDRAW_EVERY := 1.0
const META := &"hood_rp_darkweb"
const LABEL_DARK := "Dark web"
const LABEL_KASTEL := "KASTEL Network"
## phone_layout.gd KASTEL_RED / KASTEL_DEEP: the criminal look.
const KASTEL_RED := Color(0.86, 0.12, 0.14)
const KASTEL_DEEP := Color(0.45, 0.04, 0.07)
const KASTEL_VIEWS := ["bank", "crypto", "coin", "quote", "news", "stocks", "licences", "days", "price", "supply",
	"trades", "amount", "company", "s_confirm", "orders"]
const OPEN_WAIT_MS := 120000   # J25: how long the first cashier talk may stay open before the phone gives up
const OPEN_DELAY_MS := 1500    # J25: the cashier's talk window arrives just after kastel_access: wait for it first
const AMOUNT_DIGITS := 4   # a typed amount: at most 9999 (the server caps a trade at 1000)
const UNIT := 1000000
const UP := Color(0.36, 0.86, 0.46)
const DOWN := Color(0.86, 0.33, 0.30)

var _Row: GDScript
var hood
var net: Node
var _pages: Array[Dictionary] = []   # one per built phone: {page, ui, list, status, title}
var _state := {}                     # the server's last darkweb_state
var _job := ""                       # the job shown on screen 2, "" = the list
var _view := "home"                  # "home" (front page), "jobs" (contracts), "market", "heists" or "licences"
var _heists := {}                    # the server's last heists_state
var _heist := ""                     # the heist shown in detail, "" = the list
var _licences := {}                  # the server's last weapon_licences
var _lic_status := ""                # the last weapon_licence_result's reason
var _redraw_left := 0.0
var _kastel := false                 # downstairs at the Lucky 14: this is the KASTEL Network app
var _inside := false                 # the server's last underground_state: inside and not jammed
var _crypto := {}                    # the server's last crypto_state
var _coin := ""                      # the coin on the "coin" and "quote" screens
var _quote := {}                     # the server's last crypto_quote
var _crypto_status := ""             # the last crypto_result's text
var _stocks := {}                    # the server's last stocks_state
var _stash := {}                     # the server's last stash_contents
var _ks := {}                        # the server's last kastel_stocks_state (the illegal market)
var _ks_status := ""                 # the last kastel_stocks_result's text
var _company := ""                   # the company on the "company" screen
var _focus := "coin"                 # what the "days" and "price" screens are about: "coin" or "company"
var _amount := {}                    # the "amount" screen: {kind: "coin" | "stock", id, side, text, note?}
var _opening := ""                   # open_screen: the KASTEL screen to show when the app opens next
var _unlocked := false               # J25: the server's last kastel_access: this character has met the cashier
var _open_to := ""                   # J25: open the phone on this KASTEL screen once the cashier's talk closes
var _open_from := 0                  # msec before which the phone does not try (the talk window is still arriving)
var _open_until := 0                 # msec after which _open_to is dropped
var _open_pick := ""                 # J25: the screen the next on_open shows (set as the phone is asked to open)
var _drawn: Array = []               # what the last fill drew (tester): {title, chip, open} rows, {section}, {field}


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	var added: bool = hood.phone.add_app({
		"id": APP_ID,
		"label": "Dark web",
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
		_state = {}
		_heists = {}
		_job = ""
		_heist = ""
		_view = "home"
		_inside = false
		_unlocked = false
		_open_to = ""
		_open_pick = ""
		if on:
			net.request("kastel_access", {})
		_crypto = {}
		_stocks = {}
		_stash = {}
		_quote = {}
		_ks = {}
		_amount = {}
		_check_kastel()
		_refresh())
	net.on("kastel_access", func(data: Variant) -> void:
		if not data is Dictionary:
			return
		_unlocked = bool((data as Dictionary).get("unlocked", false))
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
	net.on("stocks_state", func(data: Variant) -> void:
		if data is Dictionary:
			_stocks = data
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
		layout.police_phone_changed.connect(func(_on: bool) -> void: _check_kastel())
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
	net.on("weapon_licences", func(data: Variant) -> void:
		if data is Dictionary:
			_licences = data
			_refresh())
	net.on("weapon_licence_result", func(data: Variant) -> void:
		if data is Dictionary:
			_lic_status = String((data as Dictionary).get("reason", ""))   # shown as the status line
			_refresh())
	net.on("heists_state", func(data: Variant) -> void:
		if data is Dictionary:
			_heists = data
			_refresh())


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
	if market == null or _view == "jobs" or not market.ticking(MARKET):
		return
	for entry: Dictionary in _pages:
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			_fill(entry)


# ------------------------------------------------------------------ phone hooks

func _build(page: VBoxContainer, ui) -> void:
	var title: Control = ui.title("DARK WEB")
	page.add_child(title)
	var bar := HBoxContainer.new()   # the KASTEL look: a red and darker red bar under the title
	bar.add_theme_constant_override("separation", 0)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: Color in [KASTEL_RED, KASTEL_DEEP]:
		var light := ColorRect.new()
		light.color = c
		light.custom_minimum_size = Vector2(0, 4)
		light.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		light.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(light)
	var bar_box: Control = ui.padded(bar, 10, 0, 10, 0)
	bar_box.visible = false
	page.add_child(bar_box)
	var status: Label = ui.phone._mono_label("", 13, PhoneWindow.FG)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(ui.padded(status, 10, 0, 10, 6))
	var list: VBoxContainer = _Row.list(ui, page)
	page.add_child(_Row.back_hint(ui))
	var entry := {"page": page, "ui": ui, "list": list, "status": status, "title": title.get_child(0), "bar": bar_box}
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
	if _kastel:
		_ask_kastel()
		if _opening != "":
			_go(_opening)
	_opening = ""
	if net.feature_on("darkweb"):
		net.request("darkweb_open", {})
		net.request("market_open", {"market": MARKET})
		if net.feature_on("careers"):
			net.request("weapon_licences_get", {})
		if net.feature_on("heists"):
			net.request("heists_open", {})
	_refresh()


func _on_back(_page: Control, _phone) -> bool:
	if KASTEL_VIEWS.has(_view):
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
			_:
				_view = "home"
		_refresh()
		return true
	if _view == "market":
		var market = _market()
		if market == null or not market.back(MARKET):
			_view = "home"
		_refresh()
		return true
	if _view == "licences":
		_view = "home"
		_refresh()
		return true
	if _view == "heists":
		if _heist != "":
			_heist = ""
		else:
			_view = "home"
		_refresh()
		return true
	if _job != "":
		_job = ""
		_refresh()
		return true
	if _view == "jobs":
		_view = "home"
		_refresh()
		return true
	return false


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
	var status: Label = entry["status"]
	(entry["title"] as Label).text = "KASTEL NETWORK" if _kastel else "DARK WEB"
	_style_page(entry)
	if not net.active:
		status.text = hood.t("The Dark web works on HOOD RP servers only.")
		return
	if _kastel and KASTEL_VIEWS.has(_view):
		_fill_kastel_view(entry, status)
		return
	if KASTEL_VIEWS.has(_view):
		_view = "home"   # came back up from downstairs: those screens are the Kastel's
	if _view == "home" and _kastel:
		_fill_home(entry, status)
		return
	if not net.feature_on("darkweb"):
		status.text = hood.t("The Dark web is switched off on this server.")
		return
	if _view == "market":
		var market = _market()
		if market == null:
			status.text = hood.t("The market isn't loaded.")
		else:
			market.attach(MARKET, _refresh, _back_to_market)
			market.fill(MARKET, entry)
		return
	if _view == "home":
		_fill_home(entry, status)
		return
	if _view == "heists":
		_fill_heists(entry, status)
		return
	if _view == "licences":
		_fill_licences(entry, status)
		return
	if _state.is_empty():
		status.text = hood.t("Connecting...")
		return
	var row := _row_of(_job)
	if row.is_empty():
		_job = ""
		_fill_jobs(entry, status)
	else:
		_fill_job(entry, status, row)


## The front page: downstairs the KASTEL Network's drilldowns first; then the Black Market, the contracts and heists.
func _fill_home(entry: Dictionary, status: Label) -> void:
	status.text = hood.t("Pick one. Everything here is illegal.")
	var list: VBoxContainer = entry["list"]
	if _kastel:
		status.text = hood.t("The Kastel network. Nothing down here reaches the street.")
		_fill_kastel_home(entry)
		if not net.feature_on("darkweb"):
			return
		list.add_child(_Row.section(entry["ui"], hood.t("DARK WEB"), hood.t("The same as on the street.")))
	var market = _market()
	if market != null:
		list.add_child(_Row.section(entry["ui"], hood.t("BLACK MARKET"),
			hood.t("Buy and sell what the legal market won't touch.")))
		market.attach(MARKET, _refresh, _back_to_market)
		var info: Dictionary = market.summary(MARKET)
		var colour: Color = info.get("colour", CHIP_YOURS)
		_add(entry, &"bag", hood.t("Black Market"), String(info.get("sub", "")), String(info.get("chip", "")), colour,
			_open_market)
	var holding: Dictionary = _state.get("holding", {})
	var sub: String = hood.t("Criminal jobs by draw")
	var chip: String = hood.t("OPEN")
	var colour_jobs := CHIP_OPEN
	if not holding.is_empty():
		sub = hood.t("Yours: %s") % String(holding.get("name", ""))
		if String(holding.get("start_at", "")) != "":
			sub = hood.t("Yours: %s, see Lenny at %s") % [String(holding.get("name", "")), String(holding["start_at"])]
		chip = hood.t("YOURS")
		colour_jobs = CHIP_YOURS
	list.add_child(_Row.section(entry["ui"], hood.t("CONTRACTS"),
		hood.t("Criminal jobs handed out by draw, for you alone or for your gang.")))
	_add(entry, &"crosshair", hood.t("Contracts"), sub, chip, colour_jobs, func() -> void:
		_view = "jobs"
		_job = ""
		_refresh())
	if net.feature_on("careers") and not _kastel:
		_add(entry, &"lock", hood.t("Licences"), hood.t("Explosives, terror, safecracking: KASTEL Network, downstairs")
			if _unlocked else hood.t("Explosives, terror, safecracking: ask the cashier downstairs"),
			hood.t("LUCKY 14"), CHIP_OPEN, Callable())
	if net.feature_on("heists"):
		var heist_chip: Array = _heists_home_chip()
		list.add_child(_Row.section(entry["ui"], hood.t("HEISTS"),
			hood.t("Plan a big job with your gang, run it as a crew, split the loot.")))
		_add(entry, &"crew", hood.t("Heists"), String(heist_chip[2]), String(heist_chip[0]), heist_chip[1],
			func() -> void:
				_view = "heists"
				_heist = ""
				net.request("heists_open", {})
				_refresh())


# ------------------------------------------------------------------ KASTEL Network (downstairs at the Lucky 14)

func kastel() -> bool:
	return _kastel


func unlocked() -> bool:
	return _unlocked


func app_label() -> String:
	return LABEL_KASTEL if _kastel else LABEL_DARK


## The drilldowns the KASTEL front page shows now (also what the tester reads), in order.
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
	if net.feature_on("careers"):
		out.append("licences")
	return out


## The tester's view of the screen: what the last fill drew, in order ({title, chip, open} rows, {section: title}
## headings, {field: text} the amount box), and the screen's name.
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
	_refresh()


## The Lucky 14 cashier's TRADE COINS or TRADE STOCKS (views/banker.gd, banker_run kastel): open this app on `phone`
## at "crypto" or "stocks". Only downstairs (KASTEL); up top nothing opens.
func open_screen(phone, screen: String) -> void:
	if not ["crypto", "stocks"].has(screen):
		return
	_check_kastel()
	if not _kastel:
		return
	_opening = screen
	var layout = _layout()
	if layout != null and layout.has_method(&"open_app"):
		layout.open_app(phone, APP_ID)
	open_kastel(screen)   # shown now; if the app opens a moment later, _on_open goes to _opening again
	for i in 10:
		await get_tree().process_frame
	_opening = ""


func _layout():
	var layout = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return layout if layout != null and is_instance_valid(layout) else null


## KASTEL Network or the Dark web: downstairs (and not jammed) and not a police phone. Renames the icon, sets the
## home screen's look and leaves the Kastel screens when it turns back.
func _check_kastel() -> void:
	var layout = _layout()
	var police: bool = layout != null and layout.has_method(&"police_phone") and bool(layout.police_phone())
	var on: bool = net.active and _inside and not police and _unlocked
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
	if net.feature_on("careers"):
		net.request("weapon_licences_get", {})


## The page's look: the red title and the red and darker red bar while KASTEL, the phone's own otherwise.
func _style_page(entry: Dictionary) -> void:
	var title: Label = entry["title"]
	if _kastel:
		title.add_theme_color_override("font_color", KASTEL_RED)
	else:
		title.remove_theme_color_override("font_color")
	if entry.has("bar") and is_instance_valid(entry["bar"]):
		(entry["bar"] as Control).visible = _kastel


func _go(view: String) -> void:
	_view = view
	_lic_status = ""
	_crypto_status = ""
	_ks_status = ""
	match view:
		"crypto":
			net.request("crypto_open", {})
		"stocks":
			net.request("kastel_stocks_open", {})
		"licences":
			net.request("weapon_licences_get", {})
	_refresh()


func _fill_kastel_home(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	list.add_child(_Row.section(entry["ui"], hood.t("KASTEL NETWORK"), hood.t("Only down here at the Lucky 14.")))
	for id: String in kastel_rows():
		match id:
			"bank":
				var used := (_stash.get("rows", []) as Array).size() if _stash.get("rows") is Array else -1
				var sub: String = hood.t("Your stash: what the bank won't hold") if used < 0 \
					else hood.t("Your stash: %d of %d slots used") % [used, int(_stash.get("slots", 24))]
				if used >= 0 and not bool(_stash.get("owned", true)):   # J65: bought at the Lucky 14
					sub = hood.t("No stash yet: set one up for $%d") % int(_stash.get("price", 0))
				_add(entry, &"bank", hood.t("Illegal banking"), sub, hood.t("STASH"), KASTEL_RED, _go.bind("bank"))
			"crypto":
				var sub: String = hood.t("Wallet, coins, the exchange")
				var chip: String = hood.t("OPEN")
				if bool(_crypto.get("ok", false)):
					sub = hood.t("Wallet sells for %s · %d coins") % [_price(float(_crypto.get("total", 0))),
						(_crypto.get("coins", []) as Array).size()]
					chip = _price(float(_crypto.get("total", 0)))
				_add(entry, &"atm", hood.t("Crypto"), sub, chip, KASTEL_RED, _go.bind("crypto"))
			"stocks":
				var sub: String = hood.t("Lenny's, the Harbour Boys, Gaul Suedman: shares the bank won't list")
				var chip: String = hood.t("OPEN")
				if bool(_ks.get("ok", false)) and int(_ks.get("total", 0)) > 0:
					sub = hood.t("Your shares sell for %s") % _money(int(_ks.get("total", 0)))
					chip = _money(int(_ks.get("total", 0)))
				_add(entry, &"news", hood.t("Stocks"), sub, chip, KASTEL_RED, _go.bind("stocks"))
			"licences":
				var held := 0
				for row: Variant in _licences.get("rows", []):
					if row is Dictionary and String((row as Dictionary).get("state", "")) == "owned":
						held += 1
				_add(entry, &"lock", hood.t("Licences"), hood.t("Explosives, terror, safecracking"),
					"%d/3" % held if held > 0 else hood.t("OPEN"), CHIP_YOURS if held > 0 else KASTEL_RED,
					_go.bind("licences"))


func _fill_kastel_view(entry: Dictionary, status: Label) -> void:
	match _view:
		"bank":
			_fill_bank(entry, status)
		"crypto":
			_fill_crypto(entry, status)
		"coin":
			_fill_coin(entry, status)
		"quote":
			_fill_quote(entry, status)
		"news":
			_fill_news(entry, status)
		"stocks":
			_fill_stocks(entry, status)
		"licences":
			_fill_licences(entry, status)
		"days":
			_fill_days(entry, status)
		"price":
			_fill_price(entry, status)
		"supply":
			_fill_supply(entry, status)
		"trades":
			_fill_trades(entry, status)
		"amount":
			_fill_amount(entry, status)
		"company":
			_fill_company(entry, status)
		"s_confirm":
			_fill_s_confirm(entry, status)
		"orders":
			_fill_orders(entry, status)


## Illegal banking: the stash from the phone, anywhere downstairs.
func _fill_bank(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "ILLEGAL BANKING"
	if not net.feature_on("underground"):
		status.text = hood.t("The casino stash is off on this server.")
		return
	status.text = hood.t("The Lucky 14 stash, from your phone. No cashier, no questions. It closes when you leave.")
	_add(entry, &"bag", hood.t("Open the stash"), hood.t("Guns, ammo, drugs, contraband: what the bank refuses"),
		hood.t("OPEN"), UP, _open_stash)
	if _stash.get("rows") is Array and bool(_stash.get("owned", true)):
		var rows: Array = _stash["rows"]
		_add(entry, &"backpack", hood.t("In the stash"), hood.t("%d of %d slots used") % [rows.size(),
			int(_stash.get("slots", 24))], str(rows.size()), CHIP_YOURS, Callable())
	_add(entry, &"cash", hood.t("Cash"), hood.t("Cash stays in your pockets down here"), _money(_cash()), CHIP_YOURS,
		Callable())


func _open_stash() -> void:
	var stash = Engine.get_meta(&"hood_rp_stash") if Engine.has_meta(&"hood_rp_stash") else null
	if stash != null and stash.has_method(&"ask_open"):
		stash.ask_open(true)
	else:
		net.request("stash_open", {"app": true})


## Crypto (I1): your wallet pinned at the top (what you hold and what it sells for, each coin opens its page), then the
## three coins, then the exchange's recent transactions and the word downstairs.
func _fill_crypto(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "CRYPTO"
	if _crypto.is_empty():
		status.text = hood.t("Asking the network...")
		return
	if not bool(_crypto.get("ok", false)):
		status.text = hood.t(String(_crypto.get("reason", "Nobody trades coins here.")))
		return
	status.text = hood.t(_crypto_status) if _crypto_status != "" \
		else hood.t("Cash only. Every coin starts in a miner; every trade moves the price for everyone.")
	_fill_wallet(entry)
	_section(entry, hood.t("COINS"), hood.t("Tap one for its price, last days, supply and trades."))
	for c: Variant in _crypto.get("coins", []):
		if not c is Dictionary:
			continue
		var coin: Dictionary = c
		var change := float(coin.get("change", 0.0)) * 100.0
		_add(entry, &"atm", "%s %s" % [String(coin.get("name", "")), String(coin.get("tag", ""))],
			hood.t("%s%.1f%% today · %s circulating · network %s rigs") % ["+" if change >= 0.0 else "", change,
			_coins(int(coin.get("wallets", 0))), _rigs(float(coin.get("network", 0.0)))],
			_price(float(coin.get("price", 0.0))), UP if change >= 0.0 else DOWN,
			_open_coin.bind(String(coin.get("id", ""))))
	_section(entry, hood.t("THE EXCHANGE"), "")
	var trades: Array = _crypto.get("trades", []) if _crypto.get("trades") is Array else []
	var yours := 0
	for t: Variant in trades:
		if t is Dictionary and bool((t as Dictionary).get("yours", false)):
			yours += 1
	_add(entry, &"cash", hood.t("Recent transactions"), hood.t("%d on the network, %d of them yours") % [trades.size(),
		yours] if not trades.is_empty() else hood.t("Nobody has traded yet"), str(trades.size()), CHIP_HOLD,
		_go.bind("trades"))
	var news: Array = _crypto.get("news", []) if _crypto.get("news") is Array else []
	_add(entry, &"news", hood.t("Word downstairs"), hood.t("What moved the coins"), str(news.size()), CHIP_HOLD,
		_go.bind("news"))


## The wallet, pinned at the top of the crypto screens: a heading with its total, then a row per coin you hold.
func _fill_wallet(entry: Dictionary) -> void:
	var held: Array = []
	for c: Variant in _crypto.get("coins", []):
		if c is Dictionary and int((c as Dictionary).get("held", 0)) > 0:
			held.append(c)
	if held.is_empty():
		_section(entry, hood.t("YOUR WALLET"), hood.t("Empty. Coins come from miners, or from the exchange once someone sells some. Cash on you: %s") \
			% _money(int(_crypto.get("cash", 0))))
		return
	_section(entry, hood.t("YOUR WALLET"), hood.t("Sells for %s now · cash on you %s") % [
		_price(float(_crypto.get("total", 0))), _money(int(_crypto.get("cash", 0)))])
	for coin: Dictionary in held:
		_add(entry, &"cash", "%s %s" % [_coins(int(coin.get("held", 0))), String(coin.get("tag", ""))],
			hood.t("Sells for %s · you paid %s") % [_price(float(coin.get("value", 0))), _money(int(coin.get("paid", 0)))],
			_price(float(coin.get("value", 0))), CHIP_YOURS, _open_coin.bind(String(coin.get("id", ""))))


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


## One coin: your holding, then Price, Last days and Supply (each opens its detail), then Buy and Sell.
func _fill_coin(entry: Dictionary, status: Label) -> void:
	var c := _coin_row(_coin)
	if c.is_empty():
		_view = "crypto"
		_fill_crypto(entry, status)
		return
	var tag := String(c.get("tag", ""))
	(entry["title"] as Label).text = String(c.get("name", "")).to_upper()
	status.text = hood.t(_crypto_status) if _crypto_status != "" else hood.t(String(c.get("about", "")))
	var held := int(c.get("held", 0))
	if held > 0:
		_section(entry, hood.t("YOUR WALLET"), hood.t("%s %s, sells for %s now · you paid %s") % [_coins(held), tag,
			_price(float(c.get("value", 0))), _money(int(c.get("paid", 0)))])
	_section(entry, hood.t("THE COIN"), "")
	var change := float(c.get("change", 0.0)) * 100.0
	_add(entry, &"atm", hood.t("Price"), hood.t("%s%.1f%% since yesterday · what moved it") % [
		"+" if change >= 0.0 else "", change], _price(float(c.get("price", 0.0))), UP if change >= 0.0 else DOWN,
		_open_detail.bind("price", "coin"))
	var days: Array = c.get("history", []) if c.get("history") is Array else []
	_add(entry, &"news", hood.t("Last days"), _days_line(days), hood.t("%d DAYS") % days.size(), CHIP_HOLD,
		_open_detail.bind("days", "coin"))
	_add(entry, &"friends", hood.t("Supply"), hood.t("%s in wallets, %s at the exchange · network %s rigs") % [
		_coins(int(c.get("wallets", 0))), _coins(int(c.get("book", 0))), _rigs(float(c.get("network", 0.0)))],
		_coins(int(c.get("supply", 0))), CHIP_YOURS, _open_detail.bind("supply", "coin"))
	if not bool(_crypto.get("at_counter", false)):
		_section(entry, hood.t("TRADE"), hood.t("Coins trade downstairs at the Lucky 14 only."))
		return
	_section(entry, hood.t("TRADE"), hood.t("Pay or get cash. You see the price effect before you confirm."))
	var book := int(c.get("book", 0))
	if book <= 0:
		_add(entry, &"plus", hood.t("Buy %s") % tag, hood.t("The exchange holds none: nobody has sold it any mined coins yet"),
			hood.t("NONE"), CHIP_OPEN, Callable())
	else:
		_add(entry, &"plus", hood.t("Buy %s") % tag, hood.t("Up to %s from the exchange · type how many") % _coins(book),
			hood.t("BUY"), UP, _open_amount.bind("coin", _coin, "buy"))
	if held > 0:
		_add(entry, &"leave", hood.t("Sell %s") % tag, hood.t("You hold %s · selling shorts the price for everyone") \
			% _coins(held), hood.t("SELL"), DOWN, _open_amount.bind("coin", _coin, "sell"))


## "$2.90, $2.95, $3.10" for the last few days, oldest first.
func _days_line(days: Array) -> String:
	var out := PackedStringArray()
	for h: Variant in days.slice(maxi(0, days.size() - 4)):
		if h is Dictionary:
			out.append(_price(float((h as Dictionary).get("price", 0.0))))
	return ", ".join(out) if not out.is_empty() else hood.t("No days yet")


func _open_detail(view: String, focus: String) -> void:
	_focus = focus
	_view = view
	_refresh()


## The thing a detail screen is about: the coin's or the company's row.
func _focus_row() -> Dictionary:
	return _coin_row(_coin) if _focus == "coin" else _company_row(_company)


## Last days: one row a day, newest first, with the move from the day before.
func _fill_days(entry: Dictionary, status: Label) -> void:
	var c := _focus_row()
	(entry["title"] as Label).text = "LAST DAYS"
	if c.is_empty():
		status.text = hood.t("Nothing to show.")
		return
	status.text = hood.t("%s, day by day, newest first. Prices step once a market day.") % String(c.get("name", ""))
	var days: Array = c.get("history", []) if c.get("history") is Array else []
	for i in range(days.size() - 1, -1, -1):
		if not days[i] is Dictionary:
			continue
		var h: Dictionary = days[i]
		var price := float(h.get("price", 0.0))
		var sub: String = hood.t("The first day shown")
		var colour := CHIP_OPEN
		if bool(h.get("bailout", false)):
			sub = hood.t("Hit the floor at %s and was relaunched") % _price(float(h.get("low", 0.0)))
			colour = CHIP_HOLD
		elif i > 0 and days[i - 1] is Dictionary and float((days[i - 1] as Dictionary).get("price", 0.0)) > 0.0:
			var before := float((days[i - 1] as Dictionary).get("price", 0.0))
			var move := (price - before) / before * 100.0
			sub = hood.t("%s%.1f%% on the day before") % ["+" if move >= 0.0 else "", move]
			colour = UP if move >= 0.0 else DOWN
		_add(entry, &"news", hood.t("Day %d") % int(h.get("day", 0)), sub, _price(price), colour, Callable())


## Price: where it stands (and for a coin how far supply lifts it off the floor and what trading did), then the
## news that moved it.
func _fill_price(entry: Dictionary, status: Label) -> void:
	var c := _focus_row()
	(entry["title"] as Label).text = "PRICE"
	if c.is_empty():
		status.text = hood.t("Nothing to show.")
		return
	var change := float(c.get("change", 0.0)) * 100.0
	status.text = hood.t("%s now %s, %s%.1f%% since yesterday.") % [String(c.get("name", "")),
		_price(float(c.get("price", 0.0))), "+" if change >= 0.0 else "", change]
	var danger := bool(c.get("danger", false))
	if _focus == "coin":
		var adoption := float(c.get("adoption", 1.0))
		_add(entry, &"atm", hood.t("Market price"), hood.t("What it trades at with its full supply out"),
			_price(float(c.get("market_price", c.get("price", 0.0)))), CHIP_YOURS, Callable())
		_add(entry, &"friends", hood.t("Off the floor"), hood.t("%s of %s coins out: mining lifts it to the market price") % [
			_coins(int(c.get("supply", 0))), _coins(int(c.get("full_at", 0)))], "%d%%" % roundi(adoption * 100.0),
			UP if adoption >= 1.0 else CHIP_HOLD, _open_detail.bind("supply", "coin"))
		var pressure := float(c.get("pressure", 0.0)) * 100.0
		if pressure <= -0.5:
			_add(entry, &"crosshair", hood.t("Sold off"), hood.t("%d%% under where mining holds it; mining brings it back") \
				% roundi(-pressure), "%d%%" % roundi(pressure), DOWN, Callable())
		elif pressure >= 0.5:
			_add(entry, &"star", hood.t("Bought up"), hood.t("%d%% over where mining holds it; it eases back") \
				% roundi(pressure), "+%d%%" % roundi(pressure), UP, Callable())
		else:
			_add(entry, &"star", hood.t("Steady"), hood.t("Trades and mining are even"), "0%", CHIP_OPEN, Callable())
		_add(entry, &"lock", hood.t("Floor"), hood.t("Near it: sell while you can") if danger
			else hood.t("At the floor it crashes, relaunched at %s") % _price(float(c.get("base", 0.0))),
			_price(float(c.get("floor", 0.0))), DOWN if danger else CHIP_OPEN, Callable())
	else:
		_add(entry, &"lock", hood.t("Floor"), hood.t("Near it: sell while you can") if danger
			else hood.t("At the floor it goes under; the Kastel prop it back up at %s") % _price(float(c.get("base", 0.0))),
			_price(float(c.get("floor", 0.0))), DOWN if danger else CHIP_OPEN, Callable())
	var source: Dictionary = _crypto if _focus == "coin" else _ks
	var id := String(c.get("id", ""))
	var rows: Array = []
	for n: Variant in source.get("news", []):
		if n is Dictionary and String((n as Dictionary).get("id", "")) == id:
			rows.append(n)
	_section(entry, hood.t("WHAT MOVED IT"), hood.t("Nothing in the news yet.") if rows.is_empty()
		else hood.t("The stories behind the moves, newest first."))
	for row: Dictionary in rows:
		var crash := bool(row.get("bailout", false))
		var up := bool(row.get("up", false))
		_add(entry, &"news", hood.t("Day %d") % int(row.get("day", 0)), String(row.get("text", "")),
			hood.t("CRASH") if crash else (hood.t("UP") if up else hood.t("DOWN")),
			CHIP_HOLD if crash else (UP if up else DOWN), Callable())


## Supply: what it means, with the numbers. Every coin starts in a miner; a trade only moves coins between a wallet
## and the exchange.
func _fill_supply(entry: Dictionary, status: Label) -> void:
	var c := _coin_row(_coin)
	(entry["title"] as Label).text = "SUPPLY"
	if c.is_empty():
		status.text = hood.t("Nothing to show.")
		return
	var tag := String(c.get("tag", ""))
	status.text = hood.t("Every %s starts in a miner. With none mined it sits at its floor and there is nothing to buy. Each coin mined lifts it off the floor, the first ones most, until %s are out and it trades at its market price.") % [
		tag, _coins(int(c.get("full_at", 0)))]
	_add(entry, &"friends", hood.t("Supply"), hood.t("Every coin mined, in wallets or at the exchange"),
		"%s %s" % [_coins(int(c.get("supply", 0))), tag], CHIP_YOURS, Callable())
	_add(entry, &"cash", hood.t("In circulation"), hood.t("Held in wallets: coins sold to the exchange leave it, and the price trickles down with them"),
		_coins(int(c.get("wallets", 0))), CHIP_YOURS, Callable())
	_add(entry, &"atm", hood.t("At the exchange"), hood.t("Sold to it and waiting for a buyer: buys come only from here"),
		_coins(int(c.get("book", 0))), CHIP_YOURS, Callable())
	_add(entry, &"gear", hood.t("Mined"), hood.t("All time · sold to the exchange %s, bought from it %s") % [
		_coins(int(c.get("sold", 0))), _coins(int(c.get("bought", 0)))], _coins(int(c.get("mined", 0))), CHIP_YOURS,
		Callable())
	_add(entry, &"gear", hood.t("Network"), hood.t("Rigs mining it: a big network brings a sold off coin back; it shrinks slowly as rigs stop"),
		_rigs(float(c.get("network", 0.0))), CHIP_YOURS, Callable())
	_add(entry, &"leave", hood.t("Pushed down"), hood.t("Rigs set to push it down: each takes off half of what a mining rig adds"),
		str(int(c.get("devaluing", 0))), DOWN if int(c.get("devaluing", 0)) > 0 else CHIP_HOLD, Callable())
	var adoption := float(c.get("adoption", 1.0))
	_add(entry, &"star", hood.t("Off the floor"), hood.t("%s at its floor, %s at %s coins out") % [
		_price(float(c.get("floor", 0.0))), _price(float(c.get("market_price", 0.0))), _coins(int(c.get("full_at", 0)))],
		"%d%%" % roundi(adoption * 100.0), UP if adoption >= 1.0 else CHIP_HOLD, Callable())


## Recent transactions on the exchange, newest first; names never leave the server, yours are marked.
func _fill_trades(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "RECENT TRADES"
	var trades: Array = _crypto.get("trades", []) if _crypto.get("trades") is Array else []
	status.text = hood.t("Nobody has traded yet.") if trades.is_empty() \
		else hood.t("Newest first. Names stay off the network; yours are marked.")
	for t: Variant in trades:
		if not t is Dictionary:
			continue
		var row: Dictionary = t
		var buy := String(row.get("side", "")) == "buy"
		var amount := "%s %s" % [_coins(int(row.get("u", 0))), String(row.get("tag", ""))]
		var chip: String = hood.t("YOURS") if bool(row.get("yours", false)) \
			else (hood.t("BUY") if buy else hood.t("SELL"))
		_add(entry, &"plus" if buy else &"leave", hood.t("Bought %s") % amount if buy else hood.t("Sold %s") % amount,
			hood.t("Day %d · %s a coin") % [int(row.get("day", 0)), _price(float(row.get("fill", 0.0)))], chip,
			CHIP_YOURS if bool(row.get("yours", false)) else (UP if buy else DOWN),
			_open_coin.bind(String(row.get("id", ""))))


# ------------------------------------------------------------------ typing an amount (parts/phone_keys.gd)

## How many to buy or sell: {kind: "coin" | "stock", id, side, text}. The text is digits, or ALL (sell all).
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


func _fill_amount(entry: Dictionary, status: Label) -> void:
	var coin := String(_amount.get("kind", "")) == "coin"
	var row := _coin_row(String(_amount.get("id", ""))) if coin else _company_row(String(_amount.get("id", "")))
	if row.is_empty():
		_view = "crypto" if coin else "stocks"
		_fill_kastel_view(entry, status)
		return
	var side := String(_amount.get("side", ""))
	var buy := side == "buy" or side == "short"
	var tag := String(row.get("tag", ""))
	var unit: String = hood.t("coins") if coin else hood.t("shares")
	(entry["title"] as Label).text = side.to_upper() + " " + tag
	var note := String(_amount.get("note", ""))
	status.text = hood.t(note) if note != "" \
		else hood.t("Tap the box and type how many %s, or pick one below. Enter checks it.") % unit
	(entry["list"] as VBoxContainer).add_child(_amount_field(entry))
	_drawn.append({"field": String(_amount.get("text", ""))})
	var held := int(row.get("short" if side == "cover" else "held", 0))
	var picks: Array = [1, 10]
	if coin and buy:
		var book := floori(float(row.get("book", 0)) / float(UNIT))
		if book > 10:
			picks.append(mini(book, 1000))
	elif buy:
		picks.append(100)
	for n: int in picks:
		_add(entry, &"plus" if buy else &"leave", "%d %s" % [n, tag], hood.t("Put %d in the box") % n, str(n),
			CHIP_OPEN, _set_amount.bind(str(n)))
	if not buy and held > 0:
		_add(entry, &"leave", hood.t("All of it"), hood.t("%s %s") % [_coins(held) if coin else _shares(held), tag],
			hood.t("ALL"), CHIP_OPEN, _set_amount.bind("ALL"))
	var count_text := String(_amount.get("text", ""))
	_add(entry, &"cash", hood.t("Check the price"), hood.t("%s %s %s, then confirm") % [
		hood.t(side.capitalize()), count_text if count_text != "" else "?", unit],
		hood.t("QUOTE") if coin else hood.t("REVIEW"), UP if buy else DOWN, _submit_amount)


## The amount box: a LineEdit for its look only (as the plate and Records boxes); a tap starts typing.
func _amount_field(entry: Dictionary) -> Control:
	var ui = entry["ui"]
	var field := LineEdit.new()
	field.editable = false
	field.focus_mode = Control.FOCUS_NONE
	field.selecting_enabled = false
	field.context_menu_enabled = false
	field.placeholder_text = hood.t("Tap here: how many")
	field.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_theme_font_override("font", UIThemeLegacy.font_title())
	field.add_theme_font_size_override("font_size", 15)
	field.add_theme_color_override("font_color", PhoneWindow.FG)
	field.add_theme_color_override("font_uneditable_color", PhoneWindow.FG)
	field.add_theme_color_override("font_placeholder_color", PhoneWindow.DIM)
	var typing := _typing()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PhoneWindow.BG
	sb.border_color = KASTEL_RED if typing else PhoneWindow.DIM
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	for state: String in ["normal", "focus", "read_only"]:
		field.add_theme_stylebox_override(state, sb)
	field.text = String(_amount.get("text", "")) + ("_" if typing else "")
	var page: Control = entry["page"]
	field.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_start_typing(page)
			field.accept_event())
	return ui.padded(field, 10, 0, 10, 4)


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


## The box as a count: whole number, 0 = all (sell only), -1 = nothing usable.
func amount_count() -> int:
	var text := String(_amount.get("text", ""))
	if text == "ALL":
		return 0 if String(_amount.get("side", "")) == "sell" else -1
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


## The trade before it happens: what it fills at, the price after, the exchange's coins, the supply. CONFIRM or
## CANCEL.
func _fill_quote(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "CONFIRM"
	if bool(_quote.get("asking", false)) or _quote.is_empty():
		status.text = hood.t("Asking the network...")
		return
	if not bool(_quote.get("ok", false)):
		status.text = hood.t(String(_quote.get("why", "Not now.")))
		_add(entry, &"leave", hood.t("Back"), hood.t("Change the amount"), hood.t("BACK"), CHIP_OPEN, _back_to_amount)
		return
	var c := _coin_row(String(_quote.get("id", _coin)))
	var tag := String(c.get("tag", ""))
	var buy := String(_quote.get("side", "")) == "buy"
	status.text = hood.t("Check it, then confirm. Your trade moves the price for everyone.")
	var amount := "%s %s" % [_coins(int(_quote.get("u", 0))), tag]
	_add(entry, &"cash", hood.t("Buy %s") % amount if buy else hood.t("Sell %s") % amount,
		hood.t("Fills at %s a coin, fee included in the total") % _price(float(_quote.get("fill", 0.0))),
		(hood.t("PAY %s") if buy else hood.t("GET %s")) % _money(int(_quote.get("money", 0))), CHIP_YOURS, Callable())
	var change := float(_quote.get("change", 0.0)) * 100.0
	_add(entry, &"atm", hood.t("Price after"), hood.t("%s now, %s after your trade") % [
		_price(float(_quote.get("price", 0.0))), _price(float(_quote.get("after", 0.0)))],
		"%s%.2f%%" % ["+" if change >= 0.0 else "", change], UP if change >= 0.0 else DOWN, Callable())
	_add(entry, &"friends", hood.t("At the exchange"), hood.t("%s now, %s after: %s") % [
		_coins(int(_quote.get("book", 0))), _coins(int(_quote.get("book_after", 0))),
		hood.t("you buy from it") if buy else hood.t("you sell to it")], _coins(int(_quote.get("book_after", 0))),
		CHIP_YOURS, Callable())
	_add(entry, &"gear", hood.t("Supply"), hood.t("%s, unchanged: only mining adds coins · network %s rigs") % [
		_coins(int(_quote.get("supply", 0))), _rigs(float(_quote.get("network", 0.0)))],
		_coins(int(_quote.get("supply", 0))), CHIP_YOURS, Callable())
	_add(entry, &"plus", hood.t("Confirm"), hood.t("Refused if the price moves against you first"), hood.t("CONFIRM"),
		UP, _confirm_trade)
	_add(entry, &"leave", hood.t("Cancel"), hood.t("Nothing changes"), hood.t("CANCEL"), DOWN, _back_to_coin)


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


func _fill_news(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "WORD DOWNSTAIRS"
	var news: Array = _crypto.get("news", []) if _crypto.get("news") is Array else []
	status.text = hood.t("Nothing yet.") if news.is_empty() else hood.t("Newest first. A story opens its coin.")
	for n: Variant in news:
		if not n is Dictionary:
			continue
		var row: Dictionary = n
		var crash := bool(row.get("bailout", false))
		var up := bool(row.get("up", false))
		_add(entry, &"news", hood.t("Day %d · %s") % [int(row.get("day", 0)), String(row.get("name", ""))],
			String(row.get("text", "")), hood.t("CRASH") if crash else (hood.t("UP") if up else hood.t("DOWN")),
			CHIP_HOLD if crash else (UP if up else DOWN), _open_coin.bind(String(row.get("id", ""))))


# ------------------------------------------------------------------ KASTEL stocks (server modules/kastel_stocks.gd)

func _company_row(id: String) -> Dictionary:
	for c: Variant in _ks.get("companies", []):
		if c is Dictionary and String((c as Dictionary).get("id", "")) == id:
			return c
	return {}


## Stocks (I1): the illegal market. Your shares pinned at the top, then the three companies; a company opens its page.
## The legal market stays at the bank.
func _fill_stocks(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "STOCKS"
	if _ks.is_empty():
		status.text = hood.t("Asking the network...")
		return
	if not bool(_ks.get("ok", false)):
		status.text = hood.t(String(_ks.get("reason", "Not here.")))
		return
	status.text = hood.t(_ks_status) if _ks_status != "" \
		else hood.t("Shares the bank won't list. Pocket cash, downstairs only; prices step once a day and trades push them.")
	var held: Array = []
	for c: Variant in _ks.get("companies", []):
		if c is Dictionary and (int((c as Dictionary).get("held", 0)) > 0 or int((c as Dictionary).get("short", 0)) > 0):
			held.append(c)
	if held.is_empty():
		_section(entry, hood.t("YOUR SHARES"), hood.t("None yet. Cash on you: %s") % _money(int(_ks.get("cash", 0))))
	else:
		_section(entry, hood.t("YOUR SHARES"), hood.t("Close all for %s now · cash on you %s") % [
			_money(int(_ks.get("total", 0))), _money(int(_ks.get("cash", 0)))])
		for co: Dictionary in held:
			var is_short := int(co.get("short", 0)) > 0
			var worth := int(co.get("short_back", 0)) if is_short else int(co.get("value", 0))
			_add(entry, &"cash", ("%s %s short" if is_short else "%s %s") % [_shares(int(co.get("short" if is_short
				else "held", 0))), String(co.get("tag", ""))], (hood.t("Cover gives %s · forced at %s") % [_money(worth),
				_price(float(co.get("forced", 0.0)))]) if is_short else (hood.t("Sell for %s · you paid %s") % [
				_money(worth), _money(int(co.get("paid", 0)))]), _money(worth), CHIP_YOURS,
				_open_company.bind(String(co.get("id", ""))))
	_section(entry, hood.t("COMPANIES"), hood.t("Tap one to trade it, short it or set orders."))
	for c: Variant in _ks.get("companies", []):
		if not c is Dictionary:
			continue
		var co: Dictionary = c
		var change := float(co.get("change", 0.0)) * 100.0
		var mine := ""
		if int(co.get("held", 0)) > 0:
			mine = hood.t(" · you hold %s") % _shares(int(co.get("held", 0)))
		elif int(co.get("short", 0)) > 0:
			mine = hood.t(" · you are short %s") % _shares(int(co.get("short", 0)))
		_add(entry, &"news", "%s %s" % [String(co.get("name", "")), String(co.get("tag", ""))],
			hood.t("%s%.1f%% since yesterday") % ["+" if change >= 0.0 else "", change] + mine,
			_price(float(co.get("price", 0.0))), UP if change >= 0.0 else DOWN,
			_open_company.bind(String(co.get("id", ""))))


func _open_company(id: String) -> void:
	_company = id
	_focus = "company"
	_ks_status = ""
	_view = "company"
	_refresh()


## One company: your shares, Price and Last days (each opens its detail), then Buy and Sell.
func _fill_company(entry: Dictionary, status: Label) -> void:
	var c := _company_row(_company)
	if c.is_empty():
		_view = "stocks"
		_fill_stocks(entry, status)
		return
	var tag := String(c.get("tag", ""))
	(entry["title"] as Label).text = String(c.get("name", "")).to_upper()
	status.text = hood.t(_ks_status) if _ks_status != "" else hood.t(String(c.get("about", "")))
	var held := int(c.get("held", 0))
	var short := int(c.get("short", 0))
	if held > 0:
		_section(entry, hood.t("YOUR SHARES"), hood.t("%s %s, sell for %s now · you paid %s") % [_shares(held), tag,
			_money(int(c.get("value", 0))), _money(int(c.get("paid", 0)))])
	elif short > 0:
		_section(entry, hood.t("YOUR SHORT"), hood.t("%s %s sold at %s · cover gives %s now · forced cover at %s") % [
			_shares(short), tag, _price(float(c.get("short_at", 0.0))), _money(int(c.get("short_back", 0))),
			_price(float(c.get("forced", 0.0)))])
	_section(entry, hood.t("THE COMPANY"), "")
	var change := float(c.get("change", 0.0)) * 100.0
	_add(entry, &"atm", hood.t("Price"), hood.t("%s%.1f%% since yesterday · what moved it") % [
		"+" if change >= 0.0 else "", change], _price(float(c.get("price", 0.0))), UP if change >= 0.0 else DOWN,
		_open_detail.bind("price", "company"))
	var days: Array = c.get("history", []) if c.get("history") is Array else []
	_add(entry, &"news", hood.t("Last days"), _days_line(days), hood.t("%d DAYS") % days.size(), CHIP_HOLD,
		_open_detail.bind("days", "company"))
	if not bool(_ks.get("at_counter", false)):
		_section(entry, hood.t("TRADE"), hood.t("These shares trade downstairs at the Lucky 14 only."))
		return
	_section(entry, hood.t("TRADE"), hood.t("Pocket cash. You see the total before you confirm."))
	if short <= 0:
		_add(entry, &"plus", hood.t("Buy %s") % tag, hood.t("At %s a share · type how many") % _price(float(c.get("price",
			0.0))), hood.t("BUY"), UP, _open_amount.bind("stock", _company, "buy"))
	if held > 0:
		_add(entry, &"leave", hood.t("Sell %s") % tag, hood.t("You hold %s") % _shares(held), hood.t("SELL"), DOWN,
			_open_amount.bind("stock", _company, "sell"))
	else:
		_add(entry, &"leave", hood.t("Short %s") % tag, hood.t("Bet it falls · %d%% of the value held as collateral") %
			roundi(float(_ks.get("margin", 0.5)) * 100.0), hood.t("SHORT"), DOWN, _open_amount.bind("stock", _company,
			"short"))
	if short > 0:
		_add(entry, &"plus", hood.t("Cover %s") % tag, hood.t("Buy back · you are short %s") % _shares(short),
			hood.t("COVER"), UP, _open_amount.bind("stock", _company, "cover"))
	if held > 0 or short > 0:
		var stop := float(c.get("stop", 0.0))
		var take := float(c.get("take", 0.0))
		_add(entry, &"lock", hood.t("Orders"), hood.t("Stop loss %s · take profit %s") % [
			_price(stop) if stop > 0.0 else hood.t("none"), _price(take) if take > 0.0 else hood.t("none")],
			hood.t("SET"), CHIP_HOLD, _open_orders)


## A share trade before it is sent: the shares, the price, the fee and the total. The server works it out again.
func _fill_s_confirm(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "CONFIRM"
	var c := _company_row(String(_amount.get("id", "")))
	var count := amount_count()
	if c.is_empty() or count < 0:
		_view = "amount"
		_fill_amount(entry, status)
		return
	var side := String(_amount.get("side", ""))
	var buy := side == "buy" or side == "short"   # cash leaves the pockets
	var price := float(c.get("price", 0.0))
	var held := int(c.get("short" if side == "cover" else "held", 0))
	var milli := count * 1000 if count > 0 else held
	if not buy:
		milli = mini(milli, held)
	var value := price * float(milli) / 1000.0
	var fee := maxi(int(_ks.get("min_fee", 1)), ceili(value * float(_ks.get("fee", 0.03)) - 0.0001))
	var total := 0
	var note: String = hood.t("At %s a share · fee %s") % [_price(price), _money(fee)]
	match side:
		"buy":
			total = ceili(value - 0.0001) + fee
		"sell":
			total = maxi(0, floori(value + 0.0001) - fee)
		"short":
			var col := ceili(value * float(_ks.get("margin", 0.5)) - 0.0001)
			total = col + fee
			note = hood.t("At %s · collateral %s held + fee %s") % [_price(price), _money(col), _money(fee)]
		_:
			var part := float(milli) / float(maxi(1, held))
			var back := float(c.get("short_col", 0)) * part + float(c.get("short_sold", 0.0)) * part
			total = maxi(0, floori(back - value + 0.0001) - fee)
	var tag := String(c.get("tag", ""))
	status.text = hood.t("Check it, then confirm. Your trade pushes the price a little; it fills about here.")
	_add(entry, &"cash", hood.t("%s %s %s") % [hood.t(side.capitalize()), _shares(milli), tag], note,
		(hood.t("PAY %s") if buy else hood.t("GET %s")) % _money(total), CHIP_YOURS, Callable())
	if buy and total > _cash():
		_add(entry, &"lock", hood.t("Not enough cash"), hood.t("You carry %s") % _money(_cash()), hood.t("TOO LITTLE"),
			DOWN, Callable())
	_add(entry, &"plus", hood.t("Confirm"), hood.t("Cash from your pockets") if buy else hood.t("Cash into your pockets"),
		hood.t("CONFIRM"), UP, _confirm_shares)
	_add(entry, &"leave", hood.t("Cancel"), hood.t("Nothing changes"), hood.t("CANCEL"), DOWN, _back_to_company)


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


func _fill_orders(entry: Dictionary, status: Label) -> void:
	var c := _company_row(_company)
	var held := int(c.get("held", 0))
	var short := int(c.get("short", 0))
	if c.is_empty() or (held <= 0 and short <= 0):
		_view = "company"
		_fill_company(entry, status)
		return
	var tag := String(c.get("tag", ""))
	(entry["title"] as Label).text = "ORDERS " + tag
	var price := float(c.get("price", 0.0))
	var stop := float(c.get("stop", 0.0))
	var take := float(c.get("take", 0.0))
	status.text = hood.t(_ks_status) if _ks_status != "" else (hood.t("Checked every market day, filled at that " +
		"day's price, even while you are away.") if held > 0 else hood.t("On a short the stop goes over the price " +
		"and the take under it. Forced cover at %s regardless.") % _price(float(c.get("forced", 0.0))))
	_section(entry, hood.t("NOW"), hood.t("%s at %s · stop loss %s · take profit %s") % [tag, _price(price),
		_price(stop) if stop > 0.0 else hood.t("none"), _price(take) if take > 0.0 else hood.t("none")])
	var down := 1.0 if held > 0 else -1.0   # a long's stop is under the price, a short's over it
	_section(entry, hood.t("STOP LOSS"), hood.t("Close it if the price goes against you this far"))
	for step: float in ORDER_STEPS:
		var at := snappedf(price * (1.0 - step * down), 0.01)
		_add(entry, &"leave", hood.t("%d%% %s") % [roundi(step * 100.0), hood.t("under") if held > 0 else hood.t("over")],
			hood.t("Stop at %s") % _price(at), _price(at), DOWN, _send_orders.bind(at, take))
	_section(entry, hood.t("TAKE PROFIT"), hood.t("Close it when the price goes your way this far"))
	for step: float in ORDER_STEPS:
		var at := snappedf(price * (1.0 + step * down), 0.01)
		_add(entry, &"plus", hood.t("%d%% %s") % [roundi(step * 100.0), hood.t("over") if held > 0 else hood.t("under")],
			hood.t("Take at %s") % _price(at), _price(at), UP, _send_orders.bind(stop, at))
	if stop > 0.0 or take > 0.0:
		_add(entry, &"lock", hood.t("Clear orders"), hood.t("No stop loss, no take profit"), hood.t("CLEAR"), CHIP_OPEN,
			_send_orders.bind(0.0, 0.0))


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


## The illegal licences: one row each, the price (green if your cash covers it) opens nothing, a tap buys.
func _fill_licences(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "LICENCES"
	if _licences.is_empty():
		status.text = hood.t("Connecting...")
		return
	if not bool(_licences.get("ok", false)):
		status.text = hood.t(String(_licences.get("reason", "Not here.")))
		return
	if _lic_status != "":
		status.text = hood.t(_lic_status)
	elif String(_licences.get("where", "")) == "downstairs" and not bool(_licences.get("here", false)):
		status.text = hood.t("Only sold downstairs at the Lucky 14. The dealer wants to see a face.")
	else:
		status.text = hood.t("Off the record. Tap one to buy it, cash.")
	var cash := _cash()
	for row: Variant in _licences.get("rows", []):
		if not row is Dictionary:
			continue
		var info: Dictionary = row
		var chip: String = hood.t("LOCKED")
		var colour := CHIP_OPEN
		var press := Callable()
		match String(info.get("state", "")):
			"owned":
				chip = hood.t("HELD")
				colour = CHIP_YOURS
			"blocked":
				chip = hood.t("NO")
				colour = CHIP_OUT
			"available":
				chip = _money(int(info.get("price", 0)))
				colour = CHIP_IN if cash >= int(info.get("price", 0)) else CHIP_OUT
				press = _buy_licence.bind(String(info.get("id", "")))
		_add(entry, &"lock", "%d %s" % [int(info.get("level", 0)), hood.t(String(info.get("title", "")))],
			hood.t(String(info.get("reason", ""))), chip, colour, press)


func _buy_licence(licence: String) -> void:
	_lic_status = hood.t("Asking the network...")
	if not net.request("weapon_licence_buy", {"licence": licence}):
		_lic_status = hood.t("Not connected to an RP server.")
	_refresh()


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


## Screen 1: one row per job.
func _fill_jobs(entry: Dictionary, status: Label) -> void:
	var holding: Dictionary = _state.get("holding", {})
	if bool(_state.get("police", false)):
		status.text = hood.t("Police can't sign up here.")
	elif not holding.is_empty():
		var whose: String = hood.t("Your gang's contract") if bool(holding.get("as_gang", false)) else hood.t("Your contract")
		if String(holding.get("start_at", "")) != "":   # server darkweb.gd: not started yet, see Lenny at the old market
			status.text = hood.t("%s: %s. Start it with Lenny at %s.") % [whose, String(holding.get("name", "")),
				String(holding["start_at"])]
		else:
			status.text = hood.t("%s: %s. It's in Jobs.") % [whose, String(holding.get("name", ""))]
	else:
		status.text = hood.t("Put your name in. One taker per draw.")
	for row: Dictionary in _state.get("jobs", []):
		var chip := _chip(row)
		var sub: String = _pool_line(row)
		_add(entry, GLYPHS.get(String(row.get("job", "")), &"globe"), hood.t(String(row.get("name", ""))), sub,
			chip[0], chip[1], _open_job.bind(String(row.get("job", ""))))


## Screen 2: sign up or leave, for yourself and for your gang.
func _fill_job(entry: Dictionary, status: Label, row: Dictionary) -> void:
	var job := String(row.get("job", ""))
	(entry["title"] as Label).text = String(row.get("name", "")).to_upper()
	var glyph: StringName = GLYPHS.get(job, &"globe")
	var holding: Dictionary = _state.get("holding", {})
	var police := bool(_state.get("police", false))
	if String(holding.get("job", "")) == job:
		status.text = hood.t("This contract is yours. Finish it in Jobs.")
	elif police:
		status.text = hood.t("Police can't sign up here.")
	else:
		status.text = hood.t("The draw picks one name. Nobody else gets it.")
	# yourself
	if bool(row.get("mine", false)):
		_add(entry, &"leave", hood.t("Take my name out"), hood.t("You're in this pool"), hood.t("LEAVE"), CHIP_OUT,
			_ask.bind("darkweb_leave", job, false))
	elif not police:
		_add(entry, &"plus", hood.t("Put my name in"), hood.t("Signed up as yourself"), hood.t("SIGN UP"), CHIP_IN,
			_ask.bind("darkweb_join", job, false))
	# your gang
	var gang := String(_state.get("gang_name", _state.get("gang", "")))
	if String(_state.get("gang", "")) != "":
		if bool(row.get("gang", false)):
			_add(entry, &"crew", hood.t("Take my gang out"), hood.t("%s is in this pool") % gang, hood.t("LEAVE"),
				CHIP_OUT, _ask.bind("darkweb_leave", job, true))
		elif not police:
			_add(entry, &"crew", hood.t("Put my gang in"), hood.t("Signed up as %s") % gang, hood.t("SIGN UP"),
				CHIP_IN, _ask.bind("darkweb_join", job, true))
	# facts
	_add(entry, &"friends", hood.t("Pool"), hood.t("Names in for this work"), str(int(row.get("pool", 0))), CHIP_YOURS,
		Callable())
	_add(entry, &"news", hood.t("Next draw"), hood.t("Draws at %s") % _draw_times(), _clock(_next_draw_of(row)),
		CHIP_HOLD, Callable())
	var chip := _chip(row)
	_add(entry, glyph, hood.t("Your status"), hood.t("On hold while you have a contract") if bool(row.get("hold", false))
		else hood.t("Stay in the pool until drawn or you leave"), chip[0], chip[1], Callable())


func _add(entry: Dictionary, glyph: StringName, title: String, sub: String, chip: String, colour: Color,
		on_press: Callable) -> void:
	(entry["list"] as VBoxContainer).add_child(_Row.make(entry["ui"], glyph, title, sub, chip, colour, on_press))
	_drawn.append({"title": title, "sub": sub, "chip": chip, "open": on_press.is_valid()})


## A heading in the list (phone_row.gd section): not a row, nothing to tap.
func _section(entry: Dictionary, title: String, context: String) -> void:
	(entry["list"] as VBoxContainer).add_child(_Row.section(entry["ui"], title, context))
	_drawn.append({"section": title})


## [text, colour] of a job's status chip.
func _chip(row: Dictionary) -> Array:
	var holding: Dictionary = _state.get("holding", {})
	if String(holding.get("job", "")) == String(row.get("job", "")):
		return [hood.t("YOURS"), CHIP_YOURS]
	var signed := bool(row.get("mine", false)) or bool(row.get("gang", false))
	if signed and bool(row.get("hold", false)):
		return [hood.t("ON HOLD"), CHIP_HOLD]
	if bool(row.get("mine", false)):
		return [hood.t("IN"), CHIP_IN]
	if bool(row.get("gang", false)):
		return [hood.t("GANG IN"), CHIP_IN]
	return [hood.t("OPEN"), CHIP_OPEN]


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


## "3 in the pool · next draw 18:00" for a job row.
func _pool_line(row: Dictionary) -> String:
	var line: String = hood.t("%d in the pool · next draw %s")
	return line % [int(row.get("pool", 0)), _clock(_next_draw_of(row))]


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

## [chip, colour, line] of the Heists row on the front page.
func _heists_home_chip() -> Array:
	var run: Dictionary = _heists.get("run", {})
	if not run.is_empty():
		return [hood.t("LIVE"), CHIP_OUT, hood.t("On now: %s") % String(run.get("name", ""))]
	var plan: Dictionary = _heists.get("plan", {})
	if not plan.is_empty():
		return [hood.t("PLAN"), CHIP_HOLD, hood.t("Your gang's plan: %s") % String(plan.get("name", ""))]
	return [hood.t("OPEN"), CHIP_OPEN, hood.t("The city's big jobs, for a gang crew")]


func _fill_heists(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "HEISTS"
	if _heists.is_empty():
		status.text = hood.t("Connecting...")
		return
	if not bool(_heists.get("on", false)):
		status.text = hood.t("Heists are switched off on this server.")
		return
	var row := _heist_row(_heist)
	if row.is_empty():
		_heist = ""
		_fill_heist_list(entry, status)
	else:
		_fill_heist(entry, status, row)


## The list: your crew's run or plan on top, then one row per heist.
func _fill_heist_list(entry: Dictionary, status: Label) -> void:
	var run: Dictionary = _heists.get("run", {})
	var plan: Dictionary = _heists.get("plan", {})
	if bool(_heists.get("police", false)):
		status.text = hood.t("Police can't plan heists.")
	elif String(_heists.get("gang", "")) == "":
		status.text = hood.t("Only gang members plan heists. Join a gang in Contacts.")
	elif run.is_empty() and String(_heists.get("busy", "")) != "":
		status.text = hood.t(String(_heists.get("busy", "")))
	else:
		status.text = hood.t("Plan one, gather your gang near you, set off together.")
	if not run.is_empty():
		_add(entry, &"crosshair", hood.t("On now: %s") % String(run.get("name", "")),
			"%s · %s" % [hood.t(String(run.get("phase", ""))), _run_progress(run)], hood.t("LIVE"), CHIP_OUT,
			_open_heist.bind(String(run.get("heist", ""))))
	elif not plan.is_empty():
		_add(entry, &"crew", hood.t("Plan: %s") % String(plan.get("name", "")),
			hood.t("Crew %d / %d · led by %s") % [int(plan.get("size", 0)), int(plan.get("max", 0)),
			String(plan.get("leader", ""))], hood.t("PLAN"), CHIP_HOLD, _open_heist.bind(String(plan.get("heist", ""))))
	for row: Dictionary in _heists.get("heists", []):
		var chip := _heist_chip(row)
		_add(entry, &"crosshair", hood.t(String(row.get("name", ""))), "%s · %s · %s" % [hood.t(String(row.get("area", ""))),
			String(row.get("stars", "")), _money_range(row)], chip[0], chip[1], _open_heist.bind(String(row.get("id", ""))))


## One heist: the crew's buttons, then what the game's Mission Planner shows.
func _fill_heist(entry: Dictionary, status: Label, row: Dictionary) -> void:
	var id := String(row.get("id", ""))
	(entry["title"] as Label).text = String(row.get("name", "")).to_upper()
	status.text = hood.t(String(row.get("blurb", "")))
	var run: Dictionary = _heists.get("run", {})
	var plan: Dictionary = _heists.get("plan", {})
	var why := String(row.get("why", ""))
	var crew_size: Array = row.get("crew", [2, 4])
	if String(run.get("heist", "")) == id:
		_add(entry, &"crosshair", hood.t(String(run.get("phase", ""))), hood.t("%s · crew paid %s") % [
			_run_progress(run), _money(int(run.get("cash", 0)))], hood.t("LIVE"), CHIP_OUT, Callable())
		if bool(run.get("leader_me", false)):
			_add(entry, &"leave", hood.t("Call off the heist"), hood.t("The site shuts, unbanked bags are lost"),
				hood.t("CALL OFF"), CHIP_OUT, _ask_heist.bind("heists_abort", ""))
	elif String(plan.get("heist", "")) == id:
		var names: Array = plan.get("crew", [])
		_add(entry, &"friends", hood.t("Crew %d / %d") % [int(plan.get("size", 0)), int(plan.get("max", 0))],
			", ".join(PackedStringArray(names)), hood.t("NEED %d") % int(plan.get("min", 0)), CHIP_HOLD, Callable())
		if bool(plan.get("leader_me", false)):
			_add(entry, &"plus", hood.t("Start the heist"), hood.t("Everyone near you · plan runs out in %d min") \
				% maxi(1, ceili(float(plan.get("left_s", 0)) / 60.0)), hood.t("START"), CHIP_IN,
				_ask_heist.bind("heists_start", ""))
			_add(entry, &"leave", hood.t("Call off the plan"), hood.t("The crew is told"), hood.t("CANCEL"), CHIP_OUT,
				_ask_heist.bind("heists_leave", ""))
		elif bool(plan.get("in", false)):
			_add(entry, &"leave", hood.t("Leave the crew"), hood.t("Led by %s") % String(plan.get("leader", "")),
				hood.t("LEAVE"), CHIP_OUT, _ask_heist.bind("heists_leave", ""))
		else:
			_add(entry, &"crew", hood.t("Join the crew"), hood.t("Led by %s · stay near them") % String(plan.get("leader", "")),
				hood.t("JOIN"), CHIP_IN, _ask_heist.bind("heists_join", ""))
	elif not plan.is_empty():
		_add(entry, &"crew", hood.t("Your gang plans %s") % String(plan.get("name", "")), hood.t("One plan at a time"),
			hood.t("PLAN"), CHIP_HOLD, _open_heist.bind(String(plan.get("heist", ""))))
	elif why != "":
		var chip := _heist_chip(row)
		_add(entry, &"leave", hood.t("Can't plan now"), hood.t(why), chip[0], chip[1], Callable())
	else:
		_add(entry, &"plus", hood.t("Plan this heist"), hood.t("Gang members within %d m are told") \
			% int(_heists.get("near", 30)), hood.t("PLAN"), CHIP_IN, _ask_heist.bind("heists_plan", id))
	# what the Mission Planner shows
	_add(entry, &"crosshair", hood.t("Target"), "%s · %s" % [hood.t(String(row.get("name", ""))),
		hood.t(String(row.get("area", "")))], String(row.get("stars", "")), CHIP_HOLD, Callable())
	_add(entry, &"atm", hood.t("Potential profit"), hood.t("%s, split evenly in the crew") % _money_range(row),
		hood.t("CASH"), CHIP_IN, Callable())
	_add(entry, &"news", hood.t("Time"), hood.t(String(row.get("goal", "Bag it and bring it to the Kastel drop-off"))),
		String(row.get("time", "")), CHIP_YOURS, Callable())
	_add(entry, &"friends", hood.t("Crew"), hood.t("Members of one gang, near each other"), "%d-%d" % [
		int(crew_size[0]), int(crew_size[1])], CHIP_YOURS, Callable())
	if int(row.get("bags", 0)) > 0:
		_add(entry, &"bag", hood.t("Bags"), hood.t("At least this many back at the drop-off"),
			str(int(row.get("bags", 0))), CHIP_YOURS, Callable())
	var security := String(row.get("security", ""))
	if security != "" or bool(row.get("alarm", false)):
		var alarm := bool(row.get("alarm", false))
		_add(entry, &"crew", hood.t("Security"), hood.t(security) + (hood.t(" · an alarm calls the police") if alarm
			else ""), hood.t("ALARM") if alarm else hood.t("ARMED"), CHIP_OUT if alarm else CHIP_HOLD, Callable())
	for gear: Dictionary in row.get("gear", []):
		var need := int(gear.get("need", 0))
		var have := int(gear.get("have", 0))
		_add(entry, &"bag", hood.t(String(gear.get("label", ""))), hood.t("The crew carries %d of %d") % [mini(have, need),
			need], "%d/%d" % [mini(have, need), need], CHIP_OUT if have < need else CHIP_IN, Callable())


## [text, colour] of a heist's chip in the list.
func _heist_chip(row: Dictionary) -> Array:
	var id := String(row.get("id", ""))
	if String((_heists.get("run", {}) as Dictionary).get("heist", "")) == id:
		return [hood.t("LIVE"), CHIP_OUT]
	if String((_heists.get("plan", {}) as Dictionary).get("heist", "")) == id:
		return [hood.t("PLAN"), CHIP_HOLD]
	if bool(row.get("hot", false)):
		return [hood.t("HOT"), CHIP_HOLD]
	if String(row.get("why", "")) != "":
		return [hood.t("LOCKED"), CHIP_OPEN]
	return [hood.t("OPEN"), CHIP_IN]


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
