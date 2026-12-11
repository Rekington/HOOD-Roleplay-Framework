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
##     The black market dealer at the old market downstairs sells those goods only to holders. Requests `weapon_licences_get` {}
##     and `weapon_licence_buy` {licence}; answers `weapon_licences` and `weapon_licence_result`.
##
## KASTEL Network (G1, Rekington 2026-12-11): downstairs at the Lucky 14 (the server's underground_state says inside
## and not jammed) this app becomes the KASTEL Network app: its icon reads "KASTEL Network" (phone_layout.gd
## set_app_label), its page and the home screen take the criminal look, red with a darker red accent
## (phone_layout.gd set_look "kastel", like the police phone's blue and red), and its front page opens with the
## network's own drilldowns before the Dark web rows:
##   - Illegal banking: the Lucky 14 stash (views/stash_window.gd ask_open(true), stash_open {app: true}), usable
##     anywhere downstairs without the cashier; the server (modules/underground.gd) checks downstairs again.
##   - Crypto: the wallet, the three coins (price, change, last days, circulating supply, network, the exchange's
##     push) and news. A coin's BUY / SELL rows ask crypto_quote first and show the trade's numbers (fill, the price
##     after, supply before and after, network); CONFIRM sends crypto_trade with the quoted fill. Server
##     modules/crypto.gd, docs/crypto.md.
##   - Stocks and Shares: the legal market's prices and your shares, read only (stocks_open): there is no illegal
##     stock market yet, so trading stays at the bank clerk and the page says so.
##   - Licences: the illegal line, bought here now (careers.gd illegal_where "downstairs"). Above ground the Dark web
##     only points there.
## Back walks up one level. Leaving downstairs turns it back into the Dark web (on its front page). A police phone
## never has this app (phone_layout.gd ILLEGAL_APPS) and never turns KASTEL.
## Hooks (tester): Engine.get_meta(&"hood_rp_darkweb") is this node: kastel() -> bool, kastel_rows() -> Array of
## the drilldown ids the KASTEL front page shows now, app_label() -> String.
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
const KASTEL_VIEWS := ["bank", "crypto", "coin", "quote", "news", "stocks", "licences"]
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
	net.active_changed.connect(func(_on: bool) -> void:
		_state = {}
		_heists = {}
		_job = ""
		_heist = ""
		_view = "home"
		_inside = false
		_crypto = {}
		_stocks = {}
		_stash = {}
		_quote = {}
		_check_kastel()
		_refresh())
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
	if _kastel:
		_ask_kastel()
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
				_view = "coin"
				_quote = {}
			"coin", "news":
				_view = "crypto"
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
		_add(entry, &"lock", hood.t("Licences"), hood.t("Explosives, terror, safecracking: KASTEL Network, downstairs"),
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


func _layout():
	var layout = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return layout if layout != null and is_instance_valid(layout) else null


## KASTEL Network or the Dark web: downstairs (and not jammed) and not a police phone. Renames the icon, sets the
## home screen's look and leaves the Kastel screens when it turns back.
func _check_kastel() -> void:
	var layout = _layout()
	var police: bool = layout != null and layout.has_method(&"police_phone") and bool(layout.police_phone())
	var on: bool = net.active and _inside and not police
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
	_crypto_status = ""
	if on:
		_ask_kastel()
	_refresh()


func _ask_kastel() -> void:
	if net.feature_on("crypto"):
		net.request("crypto_open", {})
	if net.feature_on("stocks"):
		net.request("stocks_open", {})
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
	match view:
		"crypto":
			net.request("crypto_open", {})
		"stocks":
			net.request("stocks_open", {})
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
				_add(entry, &"news", hood.t("Stocks and Shares"), hood.t("Prices, read only: trade at the bank"),
					hood.t("READ"), KASTEL_DEEP, _go.bind("stocks"))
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


## Illegal banking: the stash from the phone, anywhere downstairs.
func _fill_bank(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "ILLEGAL BANKING"
	if not net.feature_on("underground"):
		status.text = hood.t("The casino stash is off on this server.")
		return
	status.text = hood.t("The Lucky 14 stash, from your phone. No cashier, no questions. It closes when you leave.")
	_add(entry, &"bag", hood.t("Open the stash"), hood.t("Guns, ammo, drugs, contraband: what the bank refuses"),
		hood.t("OPEN"), UP, _open_stash)
	if _stash.get("rows") is Array:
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


## Crypto: the wallet and the three coins; a coin opens its own page.
func _fill_crypto(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "CRYPTO"
	if _crypto.is_empty():
		status.text = hood.t("Asking the network...")
		return
	if not bool(_crypto.get("ok", false)):
		status.text = hood.t(String(_crypto.get("reason", "Nobody trades coins here.")))
		return
	status.text = hood.t(_crypto_status) if _crypto_status != "" \
		else hood.t("Cash only. Prices step once a day; every trade moves them for everyone.")
	_add(entry, &"cash", hood.t("Your wallet"), hood.t("Sells for %s now · cash on you %s") % [
		_price(float(_crypto.get("total", 0))), _money(int(_crypto.get("cash", 0)))],
		_price(float(_crypto.get("total", 0))), CHIP_YOURS, Callable())
	for c: Variant in _crypto.get("coins", []):
		if not c is Dictionary:
			continue
		var coin: Dictionary = c
		var change := float(coin.get("change", 0.0)) * 100.0
		_add(entry, &"atm", "%s %s" % [String(coin.get("name", "")), String(coin.get("tag", ""))],
			hood.t("%s%.1f%% · supply %s · network %s") % ["+" if change >= 0.0 else "", change,
			_coins(int(coin.get("supply", 0))), _rigs(float(coin.get("network", 0.0)))],
			_price(float(coin.get("price", 0.0))), UP if change >= 0.0 else DOWN,
			_open_coin.bind(String(coin.get("id", ""))))
	var news: Array = _crypto.get("news", []) if _crypto.get("news") is Array else []
	_add(entry, &"news", hood.t("Word downstairs"), hood.t("What moved the coins"), str(news.size()), CHIP_HOLD,
		_go.bind("news"))


func _open_coin(id: String) -> void:
	_coin = id
	_quote = {}
	_crypto_status = ""
	_view = "coin"
	_refresh()


func _coin_row(id: String) -> Dictionary:
	for c: Variant in _crypto.get("coins", []):
		if c is Dictionary and String((c as Dictionary).get("id", "")) == id:
			return c
	return {}


## One coin: price, last days, supply, network, the exchange's push, the floor, your wallet, then the trade rows.
func _fill_coin(entry: Dictionary, status: Label) -> void:
	var c := _coin_row(_coin)
	if c.is_empty():
		_view = "crypto"
		_fill_crypto(entry, status)
		return
	var tag := String(c.get("tag", ""))
	(entry["title"] as Label).text = String(c.get("name", "")).to_upper()
	status.text = hood.t(_crypto_status) if _crypto_status != "" else hood.t(String(c.get("about", "")))
	var change := float(c.get("change", 0.0)) * 100.0
	_add(entry, &"atm", hood.t("Price"), hood.t("%s%.1f%% since yesterday") % ["+" if change >= 0.0 else "", change],
		_price(float(c.get("price", 0.0))), UP if change >= 0.0 else DOWN, Callable())
	var days: Array[String] = []
	for h: Variant in c.get("history", []):
		if h is Dictionary:
			days.append(_price(float((h as Dictionary).get("price", 0.0))))
	_add(entry, &"news", hood.t("Last days"), ", ".join(PackedStringArray(days)), str(days.size()), CHIP_HOLD,
		Callable())
	_add(entry, &"friends", hood.t("Supply"), hood.t("In wallets · mined %s, sold back %s, bought %s") % [
		_coins(int(c.get("mined", 0))), _coins(int(c.get("sold", 0))), _coins(int(c.get("bought", 0)))],
		_coins(int(c.get("supply", 0))), CHIP_YOURS, Callable())
	_add(entry, &"gear", hood.t("Network"), hood.t("Rigs mining it · grows fast, fades slowly"),
		_rigs(float(c.get("network", 0.0))), CHIP_YOURS, Callable())
	var pressure := float(c.get("pressure", 0.0)) * 100.0
	if pressure <= -0.5:
		_add(entry, &"crosshair", hood.t("Sold off"), hood.t("%d%% under where mining holds it; mining brings it back") \
			% roundi(-pressure), "%d%%" % roundi(pressure), DOWN, Callable())
	elif pressure >= 0.5:
		_add(entry, &"star", hood.t("Bought up"), hood.t("%d%% over where mining holds it; it eases back") \
			% roundi(pressure), "+%d%%" % roundi(pressure), UP, Callable())
	else:
		_add(entry, &"star", hood.t("Steady"), hood.t("Trades and mining are even"), "0%", CHIP_OPEN, Callable())
	var danger := bool(c.get("danger", false))
	_add(entry, &"lock", hood.t("Floor"), hood.t("Near it: sell while you can") if danger
		else hood.t("At the floor it crashes, relaunched at %s") % _price(float(c.get("base", 0.0))),
		_price(float(c.get("floor", 0.0))), DOWN if danger else CHIP_OPEN, Callable())
	var held := int(c.get("held", 0))
	if held > 0:
		_add(entry, &"cash", hood.t("Your wallet"), hood.t("Sells for %s now · you paid %s") % [
			_price(float(c.get("value", 0))), _money(int(c.get("paid", 0)))], "%s %s" % [_coins(held), tag],
			CHIP_YOURS, Callable())
	if not bool(_crypto.get("at_counter", false)):
		return
	_add(entry, &"plus", hood.t("Buy 1 %s") % tag, hood.t("See the price effect first"), hood.t("QUOTE"), UP,
		_ask_quote.bind(_coin, "buy", 1))
	_add(entry, &"plus", hood.t("Buy 10 %s") % tag, hood.t("See the price effect first"), hood.t("QUOTE"), UP,
		_ask_quote.bind(_coin, "buy", 10))
	if held > 0:
		_add(entry, &"leave", hood.t("Sell 1 %s") % tag, hood.t("Selling shorts the price for everyone"),
			hood.t("QUOTE"), DOWN, _ask_quote.bind(_coin, "sell", 1))
		_add(entry, &"leave", hood.t("Sell all"), hood.t("%s %s: a big sell off drops it hard") % [_coins(held), tag],
			hood.t("QUOTE"), DOWN, _ask_quote.bind(_coin, "sell", 0))


func _ask_quote(id: String, side: String, coins: int) -> void:
	_coin = id
	_quote = {"asking": true, "id": id, "side": side, "coins": coins}
	_view = "quote"
	if not net.request("crypto_quote", {"id": id, "side": side, "coins": coins}):
		_quote = {"ok": false, "why": "Not connected to an RP server."}
	_refresh()


## The trade before it happens: what it fills at, the price after, the supply, the network. CONFIRM or CANCEL.
func _fill_quote(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "CONFIRM"
	if bool(_quote.get("asking", false)) or _quote.is_empty():
		status.text = hood.t("Asking the network...")
		return
	if not bool(_quote.get("ok", false)):
		status.text = hood.t(String(_quote.get("why", "Not now.")))
		_add(entry, &"leave", hood.t("Back"), hood.t("To the coin"), hood.t("BACK"), CHIP_OPEN, _back_to_coin)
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
		"%s%.1f%%" % ["+" if change >= 0.0 else "", change], UP if change >= 0.0 else DOWN, Callable())
	_add(entry, &"friends", hood.t("Supply"), hood.t("%s now, %s after") % [_coins(int(_quote.get("supply", 0))),
		_coins(int(_quote.get("supply_after", 0)))], _coins(int(_quote.get("supply_after", 0))), CHIP_YOURS, Callable())
	_add(entry, &"gear", hood.t("Network"), hood.t("Rigs mining it: they bring a sold off coin back"),
		_rigs(float(_quote.get("network", 0.0))), CHIP_YOURS, Callable())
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
	if clear_status:
		_crypto_status = ""
	_view = "coin"
	_refresh()


func _fill_news(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "WORD DOWNSTAIRS"
	var news: Array = _crypto.get("news", []) if _crypto.get("news") is Array else []
	status.text = hood.t("Nothing yet.") if news.is_empty() else hood.t("Newest first.")
	for n: Variant in news:
		if not n is Dictionary:
			continue
		var row: Dictionary = n
		var crash := bool(row.get("bailout", false))
		var up := bool(row.get("up", false))
		_add(entry, &"news", hood.t("Day %d · %s") % [int(row.get("day", 0)), String(row.get("name", ""))],
			String(row.get("text", "")), hood.t("CRASH") if crash else (hood.t("UP") if up else hood.t("DOWN")),
			CHIP_HOLD if crash else (UP if up else DOWN), Callable())


## Stocks and Shares, read only: there is no illegal stock market yet; trading stays at the bank clerk.
func _fill_stocks(entry: Dictionary, status: Label) -> void:
	(entry["title"] as Label).text = "STOCKS"
	if _stocks.is_empty():
		status.text = hood.t("Asking the network...")
		return
	if not bool(_stocks.get("ok", false)):
		status.text = hood.t(String(_stocks.get("reason", "Not here.")))
		return
	status.text = hood.t("Read only down here: no illegal market yet. Buy and sell with the bank clerk.")
	for c: Variant in _stocks.get("companies", []):
		if not c is Dictionary:
			continue
		var co: Dictionary = c
		var change := float(co.get("change", 0.0)) * 100.0
		var held := int(co.get("held", 0))
		var sub: String = hood.t("%s%.1f%% since yesterday") % ["+" if change >= 0.0 else "", change]
		if held > 0:
			sub += hood.t(" · yours: %s") % _shares(held)
		_add(entry, &"news", "%s %s" % [String(co.get("name", "")), String(co.get("tag", ""))], sub,
			_price(float(co.get("price", 0.0))), UP if change >= 0.0 else DOWN, Callable())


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
