extends Node
## The phone's Economy app on HOOD RP servers, on the phone kit (J55: docs/phone_kit.md, docs/phone_redesign.md section 2).
## Copyright (c) 2026 Rekington. MIT licence. Design and test lists: docs/vault_bank.md "The Economy app",
## docs/market.md, docs/stocks.md "On the phone".
## On an RP server the vanilla Bank icon is hidden (views/phone_layout.gd HIDDEN_ON_RP) and this app takes its place,
## with the vanilla Bank glyph, so the phone keeps nine icons. Off RP the Bank icon and its vanilla page are back.
##
## Screens (`_mode`), and where Back goes:
## - "home": four buttons, Banking (your vault cash), Market, Stock market (what your shares are worth) and Agreements
##   (what you owe), then Business management: views/businesses.gd
##   draws it (mode "business") while the feature `businesses` is on, else it is plain text, coming soon.
## - "banking" (home): Nearest ATM and Mark the bank on top, vault cash, pocket cash, shares and bills owed, then the
##   Vault and Transaction history buttons. Read only: money moves at an ATM or the bank counter.
## - "history" (banking): vault cash as a line graph, then the last moves as thin rows, a heading per in-game day.
## - "vault" (banking): what is in the vault, read only. More than VAULT_FLAT slots: a button per kind of item first.
## - "market" (home): the legal market; views/market.gd draws its screens and takes its own steps back.
## - "auctions" (market, J54, docs/auctions.md): views/auctions.gd draws its screens and takes its own steps back.
## - "stocks" (home): your shares, the companies, then the news, one row per company per day.
##   F10.3 (switch `exchanges`): the two exchanges in place of the companies, each with its index; one is "exchange".
## - "exchange" (stocks): an exchange, its index as a graph (key "co:ix_<id>", in points) and its companies. A company
##   opened here goes back here.
## - "stock" (stocks): a company: its graph (1D, 3D, 7D, ALL), your shares or short, then one row per day.
## - "day" (stock): one day of a company: the price, the move, about what made it (news, buying and selling, market
##   drift: the server's by_* figures, the running week only) and that day's stories.
## - "agreements" (home): one button per kind the server has: Bills, Deposits, Leases, Courier contracts, Insurance,
##   Car finance.
## - "invoices" (agreements): the bills. A press asks "Pay $80?", a second press within CONFIRM_SECONDS pays through the
##   module that owns the bill, from pocket cash. Rows the server sends without a `pay` don't press.
## - "leases", "deposits", "contracts" (agreements): read only.
## - "insurance" (agreements, J51, docs/insurance.md): four buttons, "ins_cover" (your policies; one is "ins_policy": pay,
##   cancel), "ins_claims" (your losses; one is "ins_claim": send the claim), "ins_cars" and "ins_homes" (what can be
##   insured; one is "ins_car" or "ins_home": take it out). Every step that does something asks for a second press.
## - "finance" (agreements, J53, docs/car_finance.md): the cars you pay off; one is "fin_deal": pay once or pay it all off,
##   each asked twice. A car is only bought on finance at the dealer (views/car_finance.gd).
## - "credit" (agreements, J52, docs/credit.md): Loans, drawn by views/credit.gd with screens of its own.
## Opening the app always starts on "home". Texts opened from the market come back here, on the market
## (phone_layout.gd came_from). The phone's home screen line "BANK $..." shows the vault cash.
##
## Messages (hood_rp_server/modules/economy.gd, stocks.gd, vault.gd):
## - bank_open {} -> bank_state {ok, pocket, vault, where: "bank" | "atm" | "", bank: [x, y, z],
##   history: [{amount, what, game, at}]} or {ok: false, reason}. history is newest first; amount is signed
##   (+ into the vault); game is game seconds (GameState.clock() * 86400).
## - bank_move is never sent from here: only the game's ATM screen moves money (parts/atm.gd).
## - invoices_open {} -> invoices_state {ok, reason?, total, rows: [{kind, id, title, sub, owed, left, warrant,
##   pay: {channel, data} | {}}]}. Asked when the app opens, when Bills, Deposits or Agreements opens, every POLL while
##   one is on screen, and shortly after a payment. The owning modules' refusals come back as their own toasts.
## - stocks_open {} -> stocks_state (modules/stocks.gd send_state). Only today and the past: the server never sends the
##   week ahead and nothing here works one out. Asked when the app opens and every STOCKS_POLL on a stock screen.
## - insurance {op: state | take {kind, ref, premium} | pay {id} | cancel {id} | claim {id}} -> insurance_state and
##   insurance_result {ok, op} (modules/insurance.gd; the server's own alert says what happened).
## - car_finance {op: state | pay {id, amount} | all {id, amount}} -> car_finance_state (modules/car_finance.gd).
## - vault_view {} -> vault_list {ok, slots, rows: [{index, id, name, count, missing, wear, bag?}]}.
## - market_open {market: "legal"}; the market's own messages belong to views/market.gd.
## - Courier contracts come from views/cases.gd contracts("") (courier_hire_state); leases from the shared `leases` and
##   `listings` tables.
##
## Game and loader pieces used: hood.phone.add_app, override_app(&"bank", cb), on_built; PhoneWindow._home_bank (the
## home screen's "BANK  $0" line), FG and DIM; GameState.money_changed, bank_changed, format_money, clock;
## MapWindow.set_marker(at); ItemDB.get_item, ItemData.category; world ATMs in group "atm" (props/atm.gd is_broken).
## Tester: parts/selftest_phone_economy.gd, selftest_economy.gd, selftest_stocks.gd, selftest_numbers.gd.

const APP_ID := "hood_rp_economy"
const MOD := "hood_rp"
const MARKET := "legal"
const MARKET_META := &"hood_rp_market"
const BUSINESS_META := &"hood_rp_businesses"   # views/businesses.gd draws the mode "business"
const CASES_META := &"hood_rp_cases"
const INVOICES_FEATURE := "invoices"
const STOCKS_FEATURE := "stocks"
const HIRES_FEATURE := "courier_hire"
const INSURANCE_FEATURE := "insurance"
const INSURANCE_MODES := ["insurance", "ins_cover", "ins_policy", "ins_claims", "ins_claim", "ins_cars", "ins_car",
	"ins_homes", "ins_home"]
const FINANCE_FEATURE := "car_finance"
const FINANCE_MODES := ["finance", "fin_deal"]
const STOCKS_POLL := 5.0        # a market day is minutes long
const POLL := 2.0
const REDRAW_EVERY := 0.5       # the distance to the nearest ATM
const MARKET_EVERY := 1.0       # the market's timers
const CONFIRM_SECONDS := 4.0    # "Pay $80?" waits this long for the second press
const AFTER_PAY := 0.8          # the owning module has answered by then
const SENT_WAIT := 6.0          # seconds "Sent..." waits for that answer at most
const ANSWER_WAIT_MS := 5000    # after that long without an answer a screen says Information unavailable
const STOCK_NEWS_SHOWN := 6     # company days under News on the Stock market screen
const VAULT_FLAT := 6           # more slots in use than this: a button per kind first
## Channels a bill may name: the owning modules' existing pay messages. Anything else is not sent.
const PAY_CHANNELS := ["police", "vehicles", "renew", "medical", "insurance", "car_finance", "car_sale", "credit"]
## economy.gd ATM_REACH and ATM_GROUP (props/atm.gd Atm.REACH).
const ATM_REACH := 4.5
const ATM_GROUP := &"atm"
const GOOD := Color(0.36, 0.86, 0.46)
const BAD := Color(0.93, 0.36, 0.30)
const OWED := Color(0.98, 0.80, 0.16)
const PLAIN := Color(0.92, 0.92, 0.86)
const DAY := 86400   # game seconds in an in-game day
## The moves by the server's `what`.
const WHAT := {"deposit": "Deposit", "withdraw": "Withdrawal", "pay": "Pay, pockets full", "eviction": "From a lost lease",
	"added": "Added to your vault", "taken": "Taken from your vault", "bodycam": "Bodycam fine",
	"shares": "Stocks and Shares", "pawnbroker": "Pawnbroker sale", "insurance": "Insurance payout",
	"car": "Car between players", "auction": "Auction",
	"loan": "Loan"}
const TITLES := {"home": "Economy", "banking": "Banking", "history": "Transaction history", "vault": "Vault",
	"market": "Market", "stocks": "Stock market", "stock": "Stock market", "day": "Stock market", "exchange": "Stock market",
	"agreements": "Agreements", "invoices": "Bills", "leases": "Leases", "deposits": "Deposits",
	"contracts": "Courier contracts", "insurance": "Insurance", "ins_cover": "Your cover", "ins_policy": "Your cover",
	"ins_claims": "Claims", "ins_claim": "Claim", "ins_cars": "Insure a car", "ins_car": "Insure a car",
	"ins_homes": "Insure a home", "ins_home": "Insure a home", "finance": "Car finance", "fin_deal": "Car finance",
	"auctions": "Auctions",
	"credit": "Loans"}
const BACK_TO := {"banking": "home", "history": "banking", "vault": "banking", "market": "home", "stocks": "home",
	"stock": "stocks", "exchange": "stocks", "day": "stock", "agreements": "home", "invoices": "agreements", "leases": "agreements",
	"deposits": "agreements", "contracts": "agreements", "insurance": "agreements", "ins_cover": "insurance",
	"ins_policy": "ins_cover", "ins_claims": "insurance", "ins_claim": "ins_claims", "ins_cars": "insurance",
	"ins_car": "ins_cars", "ins_homes": "insurance", "ins_home": "ins_homes",
	"finance": "agreements", "fin_deal": "finance", "auctions": "market", "credit": "agreements"}
## What a policy of each kind covers and what it doesn't, in a line.
const COVERED := {"car": "Theft and wrecks. Not water, dents or what's in the trunk.",
	"home": "What a burglar takes while you're out. Not cash or illegal goods."}
## A claim's state in a word or two, and its colour.
const CLAIM_STATES := {"report": ["Report it", OWED], "wait": ["Waiting", OWED], "ready": ["Claim now", GOOD],
	"checking": ["Being checked", OWED], "paid": ["Paid", GOOD], "refused": ["Closed", PLAIN], "back": ["It came back", PLAIN],
	"lapsed": ["Too late", PLAIN]}
## car_finance.gd stage(): what the list says, its colour, and the line for the minutes.
const DEAL_STAGES := {"ok": ["On time", GOOD, "Next payment in %d min"], "due": ["Payment due", OWED, "Pay within %d min"],
	"late": ["Late", BAD, "Pay within %d min"], "take": ["Pay now", BAD, "The bank is coming for it"],
	"held": ["At the pound", BAD, "The bank sells it in %d min"], "old": ["Car gone", PLAIN, "Pay it to borrow again"]}
const CAUSES := {"theft": "Stolen", "wreck": "Wrecked", "break_in": "Break-in"}
## ItemData.Category (scripts/items/item_data.gd), in its order, then ours.
const KINDS := ["Materials", "Components", "Food", "Tools", "Furniture", "Valuables", "Weapons", "Clothing and armour"]
const KIND_BAGS := "Bags"
const KIND_OTHER := "Other"

var hood
var net: Node
var _Row: GDScript
var _pages: Array[Dictionary] = []   # per built phone: {page, ui, list, head, shown, screen}
var _phones: Array = []              # built PhoneWindows: the home screen's BANK line
var _state := {}
var _invoices := {}
var _invoices_ms := -1               # Time.get_ticks_msec() of the last answer, -1 = never (the tester reads these)
var _vault_list := {}
var _vault_ms := -1
var _stocks := {}
var _stocks_ms := -1
var _insurance := {}                 # the last insurance_state
var _ins_id := ""                    # the policy, claim, car or home open on an "ins_" screen
var _finance := {}                   # the last car_finance_state
var _fin_id := ""                    # the agreement open on "fin_deal"
var _stock_id := ""                  # the company on "stock" and "day"
var _stock_day := 0                  # the day on "day"
var _exchange_id := ""               # F10.3: the exchange on "exchange", and where "stock" goes back to ("" = the market)
var _vault_kind := ""                # the kind open on "vault", "" = the kinds
var _stocks_poll := 0.0
var _mode := "home"
var _confirm := ""                   # the bill waiting for its second press ("kind:id"), "" = none
var _confirm_left := 0.0
var _reask_left := -1.0              # seconds to a re-ask after a payment, < 0 = none
var _sent := ""                      # the bill or button that was sent and has no new state yet: nothing else is sent
var _sent_channel := ""              # which state ends it: insurance, car_finance, else the bills
var _sent_left := 0.0
var _hires_ms := -1                  # when the courier contracts were first asked for, -1 = not since they last answered
var _poll := 0.0
var _redraw_left := 0.0
var _market_left := 0.0
var _held := false                   # the tester's made-up answers are on show: the server's are left out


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
	net.on("insurance_state", _on_insurance)
	net.on("insurance_result", _on_insurance_result)
	net.on("car_finance_state", _on_finance)
	net.active_changed.connect(func(on: bool) -> void:
		_forget()
		_mode = "home"
		_refresh(true)
		if on:
			net.request("bank_open", {})
			_ask_invoices())
	GameState.money_changed.connect(func(_cash) -> void: _home_line.call_deferred())
	GameState.bank_changed.connect(func() -> void: _home_line.call_deferred())
	_add_to_search.call_deferred()   # views/phone_search.gd loads after this view


func _forget() -> void:
	_state = {}
	_invoices = {}
	_vault_list = {}
	_stocks = {}
	_insurance = {}
	_ins_id = ""
	_finance = {}
	_fin_id = ""
	_stock_id = ""
	_exchange_id = ""
	_vault_kind = ""
	_confirm = ""
	_sent = ""
	_sent_channel = ""
	_reask_left = -1.0
	_hires_ms = -1


## The vanilla Bank icon (hidden on RP): Economy while RP is on, the game's own page otherwise.
func _open_bank(phone) -> void:
	if net.active and hood.phone.apps.has(APP_ID) and _open_app(phone):
		return
	phone._show_bank()


func _open_app(phone) -> bool:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout == null or not layout.has_method(&"open_app"):
		return false
	layout.call(&"open_app", phone, APP_ID)
	return true


# ------------------------------------------------------------------ quick search

func _add_to_search() -> void:
	var search: Variant = Engine.get_meta(&"hood_rp_phone_search") if Engine.has_meta(&"hood_rp_phone_search") else null
	if search is Object and is_instance_valid(search):
		(search as Object).call(&"add_source", "economy", _search_rows)


## The app's pages for the quick search.
func _search_rows() -> Array:
	var out: Array = []
	var pages: Array = [["bank_banking", "Banking", "banking", "bank account balance money vault cash"],
		["bank_history", "Transaction history", "history", "last moves bank statement"],
		["bank_vault", "Vault", "vault", "bank items"]]
	if _market() != null and _shown("economy_market"):
		pages.append(["bank_market", "Market", "market", "buy sell trade"])
	if _auctions() != null and net.feature_on("auctions"):
		pages.append(["bank_auctions", "Auctions", "auctions", "auction bid lot sell car seized"])
	if net.feature_on(STOCKS_FEATURE) and _shown("economy_stocks"):
		pages.append(["bank_stocks", "Stock market", "stocks", "shares prices news"])
	pages.append(["bank_agreements", "Agreements", "agreements", "contracts deposits"])
	if net.feature_on(INVOICES_FEATURE):
		pages.append(["bank_invoices", "Bills", "invoices", "invoices pay fines tickets"])
	if net.feature_on(INSURANCE_FEATURE):
		pages.append(["bank_insurance", "Insurance", "insurance", "cover policy premium claim stolen wreck burglary"])
	if net.feature_on(FINANCE_FEATURE):
		pages.append(["bank_finance", "Car finance", "finance", "car loan payment instalment owed bank dealer"])
	if _business() != null and _shown("economy_business"):
		pages.append(["bank_business", "Business", "business", "shop owner till staff stock contracts company"])
	if _credit() != null:
		pages.append(["bank_loans", "Loans", "credit", "loan borrow lend credit owe debt record bank"])
	for row: Array in pages:
		out.append({"id": row[0], "title": hood.t(String(row[1])), "app": APP_ID, "words": row[3],
			"go": _open_page.bind(String(row[2]))})
	out.append({"id": "bank_atm", "title": hood.t("Nearest ATM"), "app": APP_ID, "words": "cash machine map withdraw",
		"go": _find_atm})
	return out


func _open_page(phone, mode: String) -> void:
	_open_app(phone)
	if mode == "market":
		_open_market()
	elif mode == "business":
		_open_business()
	else:
		_go(mode)


func _find_atm(phone) -> void:
	_open_page(phone, "banking")
	_mark_atm()


# ------------------------------------------------------------------ phone hooks

func _build(page: VBoxContainer, ui) -> void:
	var head: Control = _Row.header(hood.t("Economy"))
	page.add_child(head)
	var list: VBoxContainer = _Row.list(ui, page)
	_Row.column(list)
	page.add_child(_Row.back_hint(ui))
	var entry := {"page": page, "ui": ui, "list": list, "head": head, "shown": [], "screen": ""}
	_pages.append(entry)
	_fill(entry)


func _on_open(_page: Control, _phone) -> void:
	_mode = "home"
	_confirm = ""
	_vault_kind = ""
	if net.active:
		_ask()
		_ask_invoices()
		_ask_vault()
		_ask_stocks()
		_ask_contracts()
		_ask_insurance()
		_ask_finance()
		if _business() != null:
			_business().open()
		if not _held:
			net.request("market_open", {"market": MARKET})
	_refresh(true)


func _on_back(_page: Control, _phone) -> bool:
	_confirm = ""
	if _mode == "home":
		return false
	if _mode == "market":
		var market = _market()
		if market != null and market.back(MARKET):
			_refresh(true)
			return true
	if _mode == "auctions" and _auctions() != null and _auctions().back():
		_refresh(true)
		return true
	if _mode == "business" and _business() != null and _business().back():
		return true
	if _mode == "credit" and _credit() != null and _credit().back():
		_refresh(true)
		return true
	if _mode == "vault" and _vault_kind != "":
		_vault_kind = ""
	else:
		_mode = "exchange" if _mode == "stock" and _exchange_id != "" else String(BACK_TO.get(_mode, "home"))
	if _mode == "home":
		_ask()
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
			if _sent_channel == "insurance":
				_ask_insurance()
			elif _sent_channel == "car_finance":
				_ask_finance()
	if _sent != "":
		_sent_left -= delta
		if _sent_left <= 0.0:
			_sent = ""
			_refresh()
	if _market_left <= 0.0:
		_market_left = MARKET_EVERY
		var market = _market()
		if market != null and _mode == "market" and _on_screen() and not market.tick(MARKET):
			_refresh(true)   # a timer ran out: another screen
		if _mode == "business" and _business() != null and _on_screen() and not _business().tick():
			_refresh(true)
	if _redraw_left > 0.0:
		return
	_redraw_left = REDRAW_EVERY
	if _mode == "market" or _mode == "business" or not _on_screen():
		return
	if _poll >= POLL:
		_ask()
		match _mode:
			"invoices", "deposits", "agreements":
				_ask_invoices()
			"vault":
				_ask_vault()
			"contracts":
				if _cases() != null and (_cases().call(&"hires_state") as Dictionary).is_empty():
					_ask_contracts()
		if INSURANCE_MODES.has(_mode):
			_ask_insurance()
		if FINANCE_MODES.has(_mode):
			_ask_finance()
	if ["stocks", "exchange", "stock", "day"].has(_mode) and _stocks_poll >= STOCKS_POLL:
		_ask_stocks()
	if _mode == "banking":
		_update_atm()
	else:
		_refresh()   # drawn again only when something changed: _fill's key


## Is an Economy page on screen?
func _on_screen() -> bool:
	return not _shown_entry().is_empty()


func _shown_entry() -> Dictionary:
	for entry: Dictionary in _pages:
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return entry
	return {}


# ------------------------------------------------------------------ asking

func _ask() -> void:
	_poll = 0.0
	if not _held:
		net.request("bank_open", {})


func _ask_invoices() -> void:
	if not _held and net.feature_on(INVOICES_FEATURE):
		net.request("invoices_open", {})


func _ask_vault() -> void:
	if not _held:
		net.request("vault_view", {})


func _ask_stocks() -> void:
	_stocks_poll = 0.0
	if not _held and net.feature_on(STOCKS_FEATURE):
		net.request("stocks_open", {})


func _ask_insurance() -> void:
	if not _held and net.feature_on(INSURANCE_FEATURE):
		net.request("insurance", {"op": "state"})


func _on_insurance(data: Variant) -> void:
	if _held or not data is Dictionary:
		return
	_insurance = data
	_answered("insurance")
	_refresh()


## The state asked for after a payment is here: the buttons work again. One sent before the payment doesn't count.
func _answered(channel: String) -> void:
	if _reask_left < 0.0 and _sent != "" and channel == (_sent_channel if ["insurance", "car_finance"].has(_sent_channel) else ""):
		_sent = ""


## A payment or a choice leaves: "Sent..." until the new state, and no second press.
func _send(key: String, channel: String, data: Dictionary) -> void:
	if _sent != "":
		return
	if not _held:
		if not net.request(channel, data):
			return
		_reask_left = AFTER_PAY
	_sent = key
	_sent_channel = "" if key.begins_with("bill:") else channel
	_sent_left = SENT_WAIT


func _ask_finance() -> void:
	if not _held and net.feature_on(FINANCE_FEATURE):
		net.request("car_finance", {"op": "state"})


func _on_finance(data: Variant) -> void:
	if _held or not data is Dictionary:
		return
	_finance = data
	_answered("car_finance")
	_refresh()


## Taken out or cancelled: back to the list of policies. The server's alert has said how it went.
func _on_insurance_result(data: Variant) -> void:
	if _held or not data is Dictionary or not bool((data as Dictionary).get("ok", false)):
		return
	var op := str((data as Dictionary).get("op", ""))
	if (op == "take" and ["ins_car", "ins_home"].has(_mode)) or (op == "cancel" and _mode == "ins_policy"):
		_go("ins_cover")


func _ask_contracts() -> void:
	var cases := _cases()
	if cases != null and not _held:
		if _hires_ms < 0:
			_hires_ms = Time.get_ticks_msec()
		cases.call(&"ask_hires")


func _on_stocks(data: Variant) -> void:
	if _held or not data is Dictionary:
		return
	_stocks = data
	_stocks_ms = Time.get_ticks_msec()
	_refresh()


func _on_vault_list(data: Variant) -> void:
	if _held or not data is Dictionary:
		return
	_vault_list = data
	_vault_ms = Time.get_ticks_msec()
	_refresh()


func _on_state(data: Variant) -> void:
	if _held or not data is Dictionary:
		return
	_state = data
	_refresh()


func _on_invoices(data: Variant) -> void:
	if _held or not data is Dictionary:
		return
	_invoices = data
	_invoices_ms = Time.get_ticks_msec()
	_answered("")
	_refresh()


# ------------------------------------------------------------------ for the tester

## The screen on show (`_mode`).
func current_mode() -> String:
	return _mode


## The buttons of the Economy page on screen, in order (a grid's too, not a graph's periods); [] when none is on screen.
func screen_rows() -> Array:
	var out: Array = []
	var list := shown_list()
	if list != null:
		for btn: Node in list.find_children("*", "Button", true, false):
			if not btn.is_queued_for_deletion() and not btn.has_meta(&"period"):
				out.append(btn)
	return out


## The list on screen, null when none is.
func shown_list() -> VBoxContainer:
	return _shown_entry().get("list") as VBoxContainer


## The title over the page on screen, "" when none is.
func shown_title() -> String:
	var entry := _shown_entry()
	return ((entry["head"] as Node).get_node(^"Pad/Title") as Label).text if not entry.is_empty() else ""


## Vault slots the Vault screen accounts for: its rows, and what its kind buttons say they hold.
func vault_drawn() -> int:
	var n := 0
	var list := shown_list()
	if list != null and _mode == "vault":
		for child: Node in list.get_children():
			n += int(child.get_meta(&"vault_rows", 0))
	return n


## Show made-up answers instead of the server's: {bank, invoices, vault, stocks, insurance, finance}. {} ends it
## and asks the server again.
func show_made_up(answers: Dictionary) -> void:
	_held = not answers.is_empty()
	_forget()
	if _held:
		_state = answers.get("bank", {})
		_invoices = answers.get("invoices", {})
		_vault_list = answers.get("vault", {})
		_stocks = answers.get("stocks", {})
		_insurance = answers.get("insurance", {})
		_finance = answers.get("finance", {})
	else:
		_ask()
		_ask_invoices()
		_ask_vault()
		_ask_stocks()
	_refresh(true)


func invoices_info() -> Dictionary:
	return {"state": _invoices.duplicate(true), "ms": _invoices_ms}


func stocks_info() -> Dictionary:
	return {"state": _stocks.duplicate(true), "ms": _stocks_ms}


func vault_info() -> Dictionary:
	return {"list": _vault_list.duplicate(true), "ms": _vault_ms}


# ------------------------------------------------------------------ drawing

## force: draw again even if nothing the screen shows changed (a market redraw, a new screen).
func _refresh(force := false) -> void:
	_pages = _pages.filter(func(e: Dictionary) -> bool: return is_instance_valid(e["page"]) and is_instance_valid(e["list"]))
	for entry: Dictionary in _pages:
		if force:
			entry["shown"] = []
		_fill(entry)
	_home_line()


func _fill(entry: Dictionary) -> void:
	var key: Array = [_mode, net.active, _confirm, _sent, _stock_id, _stock_day, _exchange_id, _vault_kind, net.feature_on(INVOICES_FEATURE),
		net.feature_on(STOCKS_FEATURE), _state.duplicate(), _bills_key(), _stocks.duplicate()]
	match _mode:
		"home":
			key.append_array([_market_part(), _business_text(), _shown_key()])
		"vault":
			key.append(_vault_list.duplicate())
		"agreements", "leases", "contracts":
			key.append_array([_my_leases(), _contracts().duplicate(true), _contracts_wait_text()])
	if _mode == "agreements" or INSURANCE_MODES.has(_mode):
		key.append_array([_insurance.duplicate(true), _ins_id, net.feature_on(INSURANCE_FEATURE)])
	if _mode == "agreements" or FINANCE_MODES.has(_mode):
		key.append_array([_finance.duplicate(true), _fin_id, net.feature_on(FINANCE_FEATURE)])
	if _mode == "auctions" and _auctions() != null:
		key.append(_auctions().key())
	var credit = _credit()
	if credit != null and (_mode == "agreements" or _mode == "credit"):
		key.append(credit.key())
	if entry["shown"] == key:
		return   # drawing again resets the rows' hover, so only when something changed
	entry["shown"] = key
	var list: VBoxContainer = entry["list"]
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	_Row.set_header(entry["head"], hood.t(String(TITLES.get(_mode, "Economy"))))
	if not net.active:
		list.add_child(_Row.para(hood.t("Economy works on HOOD RP servers only.")))
		return
	var market = _market()
	match _mode:
		"market":
			if market == null:
				list.add_child(_Row.para(hood.t("The market isn't loaded.")))
			else:
				market.attach(MARKET, _refresh.bind(true), _back_to_market)
				market.fill(MARKET, entry)
				var sales: Array = _auctions().button(_open_auctions) if _auctions() != null else []
				if not sales.is_empty() and String(market.screen_of(MARKET)).begins_with("front/"):
					var top: Control = _Row.grid(sales)
					list.add_child(top)
					list.move_child(top, 0)
		"auctions":
			if _auctions() != null:
				_auctions().fill(entry, _refresh.bind(true))
		"business":
			if _business() != null:
				_business().attach(_refresh.bind(true))
				_business().fill(entry)
			else:
				list.add_child(_Row.para(hood.t("No businesses on this server yet.")))
		"banking":
			_fill_banking(list)
		"history":
			_fill_history(list)
		"vault":
			_fill_vault(entry)
		"agreements":
			_fill_agreements(list)
		"invoices":
			_fill_invoices(list)
		"leases":
			_fill_leases(list)
		"deposits":
			_fill_deposits(list)
		"contracts":
			_fill_contracts(list)
		"insurance", "ins_cover", "ins_policy", "ins_claims", "ins_claim", "ins_cars", "ins_car", "ins_homes", "ins_home":
			_fill_insurance(entry)
		"finance", "fin_deal":
			_fill_finance(entry)
		"credit":
			if credit != null:
				credit.fill(entry, _refresh.bind(true))
			else:
				list.add_child(_Row.para(hood.t("No loans on this server yet.")))
		"stocks":
			_fill_stocks(list)
		"exchange":
			_fill_exchange(entry)
		"stock":
			_fill_stock(entry)
		"day":
			_fill_day(entry)
		_:
			_fill_home(list)
	var inside := ""
	if _mode == "market" and market != null:
		inside = String(market.screen_of(MARKET))
	elif _mode == "auctions" and _auctions() != null:
		inside = String(_auctions().screen_of())
	elif _mode == "business" and _business() != null:
		inside = String(_business().screen_of())
	var screen := "%s/%s/%d/%s/%s/%s/%s/%s" % [_mode, _stock_id, _stock_day, _vault_kind, inside, _ins_id, _fin_id, _exchange_id]
	if String(entry["screen"]) != screen:
		entry["screen"] = screen
		_to_top(list)


## The bills as they are shown: without `left`, which counts down in every answer.
func _bills_key() -> Array:
	var rows := _invoice_rows() + _invoice_rows("deposit")
	for row: Dictionary in rows:
		row.erase("left")
	return [_invoices.get("ok"), _invoices.get("reason"), _invoices.get("total"), rows]


func _to_top(list: Control) -> void:
	var at: Node = list.get_parent()
	while at != null and not at is ScrollContainer:
		at = at.get_parent()
	if at != null:
		(at as ScrollContainer).scroll_vertical = 0


func _money(amount: int) -> String:
	return GameState.format_money(amount)


# ------------------------------------------------------------------ the front

func _fill_home(list: VBoxContainer) -> void:
	list.add_child(_Row.grid([
		{"id": "Banking", "title": hood.t("Banking"), "press": _go.bind("banking"),
			"parts": [[_vault_text(), GOOD if _bank_ok() else PhoneWindow.DIM]]},
		{"id": "Market", "title": hood.t("Market"), "press": _open_market, "parts": _market_part()},
		{"id": "Stocks", "title": hood.t("Stock market"), "press": _go.bind("stocks"), "parts": [_shares_part()]},
		{"id": "Agreements", "title": hood.t("Agreements"), "press": _go.bind("agreements"), "parts": _owed_parts()},
	].filter(func(e: Dictionary) -> bool: return _shown({"Market": "economy_market", "Stocks": "economy_stocks"}.get(e["id"], ""))),
		{"columns": 2}))
	if not _shown("economy_business"):   # F12.1: the player hid it (Services, Settings and statistics)
		pass
	elif _business() == null:
		list.add_child(_Row.row(hood.t("Business management"), hood.t("Coming soon"), PhoneWindow.DIM))
	else:
		var row: Control = _Row.row(hood.t("Business management"), _business_text(), GOOD, _open_business)
		row.name = "Business"
		list.add_child(row)


## F12.1: does this part of the app show (parts/phone_settings.gd)? Always while the switch is off.
func _shown(id: String) -> bool:
	var prefs: Variant = Engine.get_meta(&"hood_rp_phone_settings") if Engine.has_meta(&"hood_rp_phone_settings") else null
	return id == "" or not prefs is Object or bool((prefs as Object).call(&"shown", id))


func _shown_key() -> String:
	var prefs: Variant = Engine.get_meta(&"hood_rp_phone_settings") if Engine.has_meta(&"hood_rp_phone_settings") else null
	return String((prefs as Object).call(&"key")) if prefs is Object else ""


func _bank_ok() -> bool:
	return bool(_state.get("ok", false))


func _vault_text() -> String:
	return _money(int(_state.get("vault", 0))) if _bank_ok() else "..."


## The Market button's line. Nothing that counts down: the screen would be drawn again every second.
func _market_part() -> Array:
	var market = _market()
	if market == null:
		return []
	var info: Dictionary = market.summary(MARKET)
	var short := String(info.get("short", ""))
	return [[short, info.get("ink", PLAIN)]] if short != "" else []


func _shares_part() -> Array:
	if not net.feature_on(STOCKS_FEATURE):
		return [hood.t("Closed"), PhoneWindow.DIM]
	if not bool(_stocks.get("ok", false)):
		return ["...", PhoneWindow.DIM]
	if not _holds_any():
		return [hood.t("No shares"), PhoneWindow.DIM]
	return [_money(int(_stocks.get("total", 0))), GOOD]


## What you owe, in a word: a warrant comes before the amount. Nothing while bills are off.
func _owed_parts() -> Array:
	if not net.feature_on(INVOICES_FEATURE):
		return []
	if not bool(_invoices.get("ok", false)):
		return [["...", PhoneWindow.DIM]]
	for row: Dictionary in _invoice_rows():
		if bool(row.get("warrant", false)):
			return [[hood.t("Warrant"), BAD]]
	var total := int(_invoices.get("total", 0))
	if total > 0:
		return [[hood.t("%s owed") % _money(total), OWED]]
	return [[hood.t("Nothing owed"), PhoneWindow.DIM]]


# ------------------------------------------------------------------ Banking

## The bank's own refusal or a wait text, "" when the bank answered ok.
func _bank_wait_text() -> String:
	if _state.is_empty():
		return hood.t("Asking the bank...")
	if not _bank_ok():
		return String(_state.get("reason", hood.t("The bank is closed on this server.")))
	return ""


func _fill_banking(list: VBoxContainer) -> void:
	var wait := _bank_wait_text()
	if wait != "":
		list.add_child(_Row.para(wait))
		return
	list.add_child(_Row.grid([
		{"id": "Atm", "title": hood.t("Nearest ATM"), "press": _mark_atm, "parts": [[_atm_text(), OWED]]},
		{"id": "Bank", "title": hood.t("Mark the bank"), "press": _mark_bank},
	], {"columns": 2}))
	list.add_child(_Row.row(hood.t("Vault cash"), _vault_text(), GOOD))
	list.add_child(_Row.row(hood.t("Pocket cash"), _money(int(_state.get("pocket", 0)))))
	var shares := "..."
	if not net.feature_on(STOCKS_FEATURE):
		shares = hood.t("Closed")
	elif bool(_stocks.get("ok", false)):
		shares = _money(int(_stocks.get("total", 0)))
	list.add_child(_Row.row(hood.t("Shares"), shares))
	if net.feature_on(INVOICES_FEATURE):
		var total := int(_invoices.get("total", 0))
		var owed := _money(total) if bool(_invoices.get("ok", false)) else "..."
		list.add_child(_Row.row(hood.t("Bills owed"), owed, OWED if total > 0 else PLAIN))
	list.add_child(_Row.grid([
		{"id": "Vault", "title": hood.t("Vault"), "press": _go.bind("vault")},
		{"id": "History", "title": hood.t("Transaction history"), "press": _go.bind("history")},
	], {"columns": 2}))
	list.add_child(_Row.para(hood.t("Deposit and withdraw at any ATM or the bank counter."), PhoneWindow.DIM))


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


## "Here" within ATM_REACH, else the distance in whole metres.
func _atm_text() -> String:
	var atm := _nearest_atm()
	if atm == null:
		return hood.t("None near")
	var d := (UIManager.local_player as Node3D).global_position.distance_to(atm.global_position)
	return hood.t("Here") if d <= ATM_REACH else "%d m" % floori(d)


## The distance as you walk, in the button that is there.
func _update_atm() -> void:
	for entry: Dictionary in _pages:
		if not is_instance_valid(entry["list"]):
			continue
		var btn := (entry["list"] as Node).find_child("Atm", true, false)
		var parts: Node = btn.find_child("Parts", true, false) if btn != null else null
		if parts != null and parts.get_child_count() > 0:
			(parts.get_child(0) as Label).text = _atm_text()


func _mark_atm() -> void:
	var atm := _nearest_atm()
	if atm == null:
		hood.ui.toast(hood.t("No working ATM found."), 2)
		return
	MapWindow.set_marker(atm.global_position)
	hood.ui.toast(hood.t("The nearest ATM is marked on your map."), 1)


## The bank on the map (the server's bank point).
func _mark_bank() -> void:
	var at: Variant = _state.get("bank")
	var point := Vector3.ZERO
	if at is Array and (at as Array).size() == 3:
		point = Vector3(float(at[0]), float(at[1]), float(at[2]))
	if point == Vector3.ZERO:
		hood.ui.toast(hood.t("This server has no bank on the map."), 2)
		return
	MapWindow.set_marker(point)
	hood.ui.toast(hood.t("The bank is marked on your map."), 1)


## Vault cash over time, then its moves as the server lists them (newest first), a heading per in-game day.
func _fill_history(list: VBoxContainer) -> void:
	var wait := _bank_wait_text()
	if wait != "":
		list.add_child(_Row.para(wait))
		return
	list.add_child(_Row.chart("vault", {"title": hood.t("Vault cash"), "value": int(_state.get("vault", 0))}))
	var rows: Array = []
	if _state.get("history") is Array:
		rows = (_state["history"] as Array).filter(func(r: Variant) -> bool: return r is Dictionary)
	if rows.is_empty():
		list.add_child(_Row.para(hood.t("No moves of your vault cash yet.")))
		return
	var day := -1
	for row: Dictionary in rows:
		var at := maxi(int(row.get("game", 0)), 0)
		var its_day := at / DAY + 1   # day 1 is the first in-game day, as GameState.clock() counts
		if its_day != day:
			day = its_day
			list.add_child(_Row.head(_cdate().day(day, hood.t("Day %d") % day)))
		var minutes := (at % DAY) / 60
		var amount := int(row.get("amount", 0))
		var line: Control = _Row.row("%02d:%02d  %s" % [minutes / 60, minutes % 60,
			hood.t(String(WHAT.get(str(row.get("what", "")), "Vault cash")))],
			("+" if amount > 0 else "") + _money(amount), GOOD if amount > 0 else PLAIN)
		line.set_meta(&"rp_row", "move")
		list.add_child(line)


# ------------------------------------------------------------------ the vault

## Read only: nothing moves from the phone.
func _fill_vault(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	if _vault_list.is_empty():
		list.add_child(_Row.para(hood.t("Asking the bank...")))
		return
	if not bool(_vault_list.get("ok", false)):
		list.add_child(_Row.para(String(_vault_list.get("reason", hood.t("The vault is closed on this server.")))))
		return
	var rows: Array = []
	var raw: Variant = _vault_list.get("rows", [])
	if raw is Array:
		rows = (raw as Array).filter(func(r: Variant) -> bool: return r is Dictionary)
	var kinds := {}
	for row: Dictionary in rows:
		var kind := _kind_of(row)
		if not kinds.has(kind):
			kinds[kind] = []
		(kinds[kind] as Array).append(row)
	if _vault_kind != "" and not kinds.has(_vault_kind):
		_vault_kind = ""   # its last item was taken out
	if _vault_kind != "":
		_Row.set_header(entry["head"], hood.t(_vault_kind))
		_vault_rows(list, kinds[_vault_kind])
		return
	list.add_child(_Row.row(hood.t("Slots in use"), "%d / %d" % [rows.size(), int(_vault_list.get("slots", 48))]))
	if rows.is_empty():
		list.add_child(_Row.para(hood.t("Your vault is empty.")))
	elif rows.size() <= VAULT_FLAT:
		_vault_rows(list, rows)
	else:
		var buttons: Array = []
		for kind: String in KINDS + [KIND_BAGS, KIND_OTHER]:
			if kinds.has(kind):
				buttons.append({"id": kind, "title": hood.t(kind), "press": _open_kind.bind(kind),
					"parts": [[str((kinds[kind] as Array).size()), PLAIN]]})
		var grid: Control = _Row.grid(buttons, {"columns": 2})
		grid.set_meta(&"vault_rows", rows.size())
		list.add_child(grid)
	list.add_child(_Row.para(hood.t("To put in or take out, talk to the clerk at the bank counter."), PhoneWindow.DIM))


func _open_kind(kind: String) -> void:
	_vault_kind = kind
	_refresh(true)


func _vault_rows(list: VBoxContainer, rows: Array) -> void:
	for row: Dictionary in rows:
		var line := _vault_row(row)
		line.set_meta(&"vault_rows", 1)
		list.add_child(line)


func _kind_of(row: Dictionary) -> String:
	if row.get("bag") is Dictionary:
		return KIND_BAGS
	if bool(row.get("missing", false)):
		return KIND_OTHER
	var item = ItemDB.get_item(StringName(String(row.get("id", ""))))
	var at := int(item.category) if item != null else -1
	return String(KINDS[at]) if at >= 0 and at < KINDS.size() else KIND_OTHER


## One vault slot: an item (its condition when worn) or a bag (what is inside), and how many.
func _vault_row(row: Dictionary) -> Control:
	var item_name := String(row.get("name", row.get("id", "?")))
	var detail := ""
	var bag: Variant = row.get("bag")
	if bag is Dictionary:
		item_name = String((bag as Dictionary).get("label", "Bag"))
		var items := int((bag as Dictionary).get("items", 0))
		if items <= 0:
			detail = hood.t("Empty")
		else:
			detail = hood.t("1 item inside") if items == 1 else hood.t("%d items inside") % items
	elif bool(row.get("missing", false)):
		item_name = "?"
		detail = hood.t("From a mod this server no longer runs")
	elif row.get("wear") != null and float(row.get("wear")) >= 0.0 and float(row.get("wear")) < 1.0:
		detail = hood.t("Condition %d%%") % int(round(float(row.get("wear")) * 100.0))   # 1.0 is new (Inventory.wear_of)
	return _Row.row(item_name, "x%d" % int(row.get("count", 0)), PLAIN, Callable(), detail)


# ------------------------------------------------------------------ Agreements

func _fill_agreements(list: VBoxContainer) -> void:
	var buttons: Array = []
	if net.feature_on(INVOICES_FEATURE):
		buttons.append({"id": "Bills", "title": hood.t("Bills"), "press": _go.bind("invoices"), "parts": _owed_parts()})
		var held := 0
		for row: Dictionary in _invoice_rows("deposit"):
			held += int(row.get("owed", 0))
		buttons.append({"id": "Deposits", "title": hood.t("Deposits"), "press": _go.bind("deposits"),
			"parts": [[_money(held) if held > 0 else ("..." if _invoices.is_empty() else hood.t("None held")),
				PLAIN if held > 0 else PhoneWindow.DIM]]})
	var leases := _my_leases().size()
	buttons.append({"id": "Leases", "title": hood.t("Leases"), "press": _go.bind("leases"),
		"parts": [[str(leases) if leases > 0 else hood.t("None"), PLAIN if leases > 0 else PhoneWindow.DIM]]})
	if net.feature_on(HIRES_FEATURE) and _cases() != null:
		var running := _contracts().filter(func(c: Dictionary) -> bool:
			return ["posted", "active"].has(String(c.get("state", "")))).size()
		buttons.append({"id": "Contracts", "title": hood.t("Courier contracts"), "press": _go.bind("contracts"),
			"parts": [[hood.t("%d running") % running if running > 0 else ("..." if _contracts_wait_text() != "" else hood.t("None")),
				PLAIN if running > 0 else PhoneWindow.DIM]]})
	if net.feature_on(INSURANCE_FEATURE):
		buttons.append({"id": "Insurance", "title": hood.t("Insurance"), "press": _go.bind("insurance"),
			"parts": [_insurance_part()]})
	if net.feature_on(FINANCE_FEATURE):
		buttons.append({"id": "Finance", "title": hood.t("Car finance"), "press": _go.bind("finance"),
			"parts": [_finance_part()]})
	if _credit() != null:
		buttons.append({"id": "Loans", "title": hood.t("Loans"), "press": _go.bind("credit"), "parts": [_credit().part()]})
	list.add_child(_Row.grid(buttons, {"columns": 2}))


## The server's bill rows that are dictionaries, each with a `pay` dictionary. kind: "" the bills, "deposit" what is held.
func _invoice_rows(kind := "") -> Array:
	var out: Array = []
	var rows: Variant = _invoices.get("rows", [])
	if not rows is Array:
		return out
	for row: Variant in rows:
		if row is Dictionary and (String((row as Dictionary).get("kind", "")) == "deposit") == (kind == "deposit"):
			var copy: Dictionary = (row as Dictionary).duplicate()
			if not copy.get("pay") is Dictionary:
				copy["pay"] = {}
			out.append(copy)
	return out


func _invoices_wait_text() -> String:
	if not net.feature_on(INVOICES_FEATURE):
		return hood.t("Bills are off on this server.")
	if _invoices.is_empty():
		return hood.t("Asking...")
	if not bool(_invoices.get("ok", false)):
		return String(_invoices.get("reason", hood.t("Bills are off on this server.")))
	return ""


func _fill_invoices(list: VBoxContainer) -> void:
	var wait := _invoices_wait_text()
	if wait != "":
		list.add_child(_Row.para(wait))
		return
	var rows := _invoice_rows()
	if rows.is_empty():
		list.add_child(_Row.para(hood.t("Nothing to pay.")))
		return
	var total := int(_invoices.get("total", 0))
	if total > 0:
		list.add_child(_Row.row(hood.t("Total"), _money(total), OWED))
	for row: Dictionary in rows:
		list.add_child(_invoice_row(row))
	if total > 0:
		list.add_child(_Row.para(hood.t("Paid from the cash on you."), PhoneWindow.DIM))


## One bill: its title and line, the amount on the right. Press twice to pay; a row without `pay` is plain text.
func _invoice_row(row: Dictionary) -> Control:
	var key := "%s:%s" % [String(row.get("kind", "")), String(row.get("id", ""))]
	var pay: Dictionary = row["pay"]
	var owed := int(row.get("owed", 0))
	var value := _money(owed) if owed > 0 else ""
	var colour := BAD if bool(row.get("warrant", false)) else OWED
	var press := Callable()
	if _sent == "bill:" + key:
		value = hood.t("Sent...")
		colour = PhoneWindow.DIM
	elif not pay.is_empty() and _sent == "":
		press = _press_invoice.bind(key, pay)
		if _confirm == key:
			value = hood.t("Pay %s?") % _money(owed)
			colour = GOOD
	var line: Control = _Row.row(String(row.get("title", "")), value, colour, press, String(row.get("sub", "")))
	line.set_meta(&"rp_row", "bill")
	return line


## First press: "Pay $80?". Second press within CONFIRM_SECONDS: the owning module's own message.
func _press_invoice(key: String, pay: Dictionary) -> void:
	if _sent != "":
		return
	if _confirm != key:
		_confirm = key
		_confirm_left = CONFIRM_SECONDS
		_refresh()
		return
	_confirm = ""
	var channel := String(pay.get("channel", ""))
	var data: Variant = pay.get("data", {})
	if PAY_CHANNELS.has(channel) and data is Dictionary:
		_send("bill:" + key, channel, data)
	_refresh()


func _fill_deposits(list: VBoxContainer) -> void:
	var wait := _invoices_wait_text()
	if wait != "":
		list.add_child(_Row.para(wait))
		return
	var rows := _invoice_rows("deposit")
	if rows.is_empty():
		list.add_child(_Row.para(hood.t("No deposits held.")))
	for row: Dictionary in rows:
		list.add_child(_invoice_row(row))


## Your leases from the shared tables, the soonest end first: [{name, price, hours}].
func _my_leases() -> Array:
	var out: Array = []
	var leases: Variant = net.shared("leases")
	var listings: Variant = net.shared("listings")
	if not leases is Dictionary:
		return out
	var now := int(GameState.clock() * DAY)
	for pid: Variant in leases:
		var lease: Variant = (leases as Dictionary)[pid]
		if not lease is Dictionary or not net.is_mine(String((lease as Dictionary).get("holder", ""))):
			continue
		var listing: Variant = (listings as Dictionary).get(pid) if listings is Dictionary else null
		var d: Dictionary = listing if listing is Dictionary else {}
		out.append({"name": String(d.get("name", pid)), "price": int(d.get("price_per_day", 0)),
			"hours": maxi(int((lease as Dictionary).get("ends_at", 0)) - now, 0) / 3600})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["hours"]) < int(b["hours"]))
	return out


func _fill_leases(list: VBoxContainer) -> void:
	var rows := _my_leases()
	if rows.is_empty():
		list.add_child(_Row.para(hood.t("You lease nothing.")))
		return
	for row: Dictionary in rows:
		var hours := int(row["hours"])
		var left: String = hood.t("Ends in %d h") % hours if hours > 0 else hood.t("Ends within the hour")
		if hours >= 48:
			left = hood.t("Ends in %d days") % int(hours / 24.0)
		list.add_child(_Row.row(String(row["name"]), hood.t("%s a day") % _money(int(row["price"])), PLAIN, Callable(), left))


func _cases() -> Object:
	var v: Variant = Engine.get_meta(CASES_META) if Engine.has_meta(CASES_META) else null
	return v as Object if v is Object and is_instance_valid(v) and (v as Object).has_method(&"contracts") else null


func _contracts() -> Array:
	var cases := _cases()
	if cases == null or not net.feature_on(HIRES_FEATURE):
		return []
	var rows: Variant = cases.call(&"contracts", "")
	return (rows as Array).filter(func(c: Variant) -> bool: return c is Dictionary) if rows is Array else []


## Why there is no list of contracts yet, "" once the server has answered: "none" is only said after an answer.
func _contracts_wait_text() -> String:
	if _cases() == null or not net.feature_on(HIRES_FEATURE):
		return hood.t("Courier deliveries are off on this server.")
	var state: Dictionary = _cases().call(&"hires_state")
	if not state.is_empty():
		_hires_ms = -1
		return "" if bool(state.get("on", true)) else hood.t("Courier deliveries are off on this server.")
	if _hires_ms >= 0 and Time.get_ticks_msec() - _hires_ms > ANSWER_WAIT_MS:
		return hood.t("Information unavailable.")
	return hood.t("Asking...")


## Bank deliveries of cases, yours or the ones you carry. Booking and cancelling stay where they are.
func _fill_contracts(list: VBoxContainer) -> void:
	var wait := _contracts_wait_text()
	if wait != "":
		list.add_child(_Row.para(wait))
		return
	var rows := _contracts()
	if rows.is_empty():
		list.add_child(_Row.para(hood.t("No courier contracts.")))
		return
	for role: Array in [["customer", "Booked by you"], ["courier", "You carry"]]:
		var mine := rows.filter(func(c: Dictionary) -> bool: return String(c.get("role", "")) == String(role[0]))
		if mine.is_empty():
			continue
		list.add_child(_Row.head(hood.t(String(role[1]))))
		for c: Dictionary in mine:
			list.add_child(_contract_row(c))


func _contract_row(c: Dictionary) -> Control:
	var state := String(_cases().call(&"state_words", String(c.get("state", "")), bool(c.get("moved", false)),
		int(c.get("minutes_left", 0))))
	var words: Array = [state.left(1).to_upper() + state.substr(1)]
	if String(c.get("other", "")) != "":
		words.append(String(c["other"]))
	if int(c.get("bond", 0)) > 0:
		words.append(hood.t("Bond %s") % _money(int(c["bond"])))
	return _Row.row(String(c.get("name", "")), _money(int(c.get("fee", 0))), PLAIN, Callable(), "\n".join(words))


# ------------------------------------------------------------------ insurance (J51)

## The server's rows under `key` that are dictionaries.
func _ins_rows(key: String) -> Array:
	var rows: Variant = _insurance.get(key, [])
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _ins_row(key: String, field: String) -> Dictionary:
	for row: Dictionary in _ins_rows(key):
		if str(row.get(field, "")) == _ins_id:
			return row
	return {}


## Claims that want something from you, or are being checked.
func _open_claims() -> int:
	return _ins_rows("claims").filter(func(c: Dictionary) -> bool:
		return ["report", "wait", "ready", "checking"].has(str(c.get("state", "")))).size()


func _insurance_part() -> Array:
	if not bool(_insurance.get("ok", false)):
		return ["...", PhoneWindow.DIM]
	for row: Dictionary in _ins_rows("claims"):
		if str(row.get("state", "")) == "ready":
			return [hood.t("Claim now"), GOOD]
	for row: Dictionary in _ins_rows("cover"):
		if bool(row.get("due", false)):
			return [hood.t("Payment due"), OWED]
	var n := _ins_rows("cover").size()
	return [hood.t("%d insured") % n if n > 0 else hood.t("None"), PLAIN if n > 0 else PhoneWindow.DIM]


## In-game hours as days, or as hours with the real minutes they are.
func _hours_text(hours: int) -> String:
	if hours >= 48:
		return hood.t("%d days") % int(hours / 24.0)
	return hood.t("%d h (%d real min)") % [hours, ceili(hours / 2.0)]


func _open_ins(mode: String, id: String) -> void:
	_ins_id = id
	_go(mode)


func _fill_insurance(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	if not bool(_insurance.get("ok", false)):
		list.add_child(_Row.para(str(_insurance.get("reason", hood.t("Asking...") if net.feature_on(INSURANCE_FEATURE)
			else hood.t("No insurer on this server yet.")))))
		return
	match _mode:
		"ins_cover":
			_fill_cover(list)
		"ins_policy":
			_fill_policy(entry)
		"ins_claims":
			_fill_claims(list)
		"ins_claim":
			_fill_claim(entry)
		"ins_cars":
			_fill_offers(list, "cars", "ins_car")
		"ins_homes":
			_fill_offers(list, "homes", "ins_home")
		"ins_car":
			_fill_offer(entry, "cars", "car")
		"ins_home":
			_fill_offer(entry, "homes", "home")
		_:
			_fill_insurance_front(list)


func _fill_insurance_front(list: VBoxContainer) -> void:
	var cover := _ins_rows("cover").size()
	var claims := _open_claims()
	var buttons: Array = []
	for b: Array in [["Cover", "Your cover", "ins_cover", cover, "%d insured"], ["Claims", "Claims", "ins_claims", claims, "%d open"],
			["InsureCar", "Insure a car", "ins_cars", _ins_rows("cars").size(), "%d owned"],
			["InsureHome", "Insure a home", "ins_homes", _ins_rows("homes").size(), "%d leased"]]:
		buttons.append({"id": b[0], "title": hood.t(String(b[1])), "press": _go.bind(String(b[2])),
			"parts": [[hood.t(String(b[4])) % int(b[3]) if int(b[3]) > 0 else hood.t("None"),
				PLAIN if int(b[3]) > 0 else PhoneWindow.DIM]]})
	list.add_child(_Row.grid(buttons, {"columns": 2}))
	list.add_child(_Row.row(hood.t("Claims left"), str(int(_insurance.get("claims_left", 0))), PLAIN, Callable(),
		hood.t("Up to %s in %d real days") % [_money(int(_insurance.get("money_left", 0))), int(_insurance.get("cap_days", 7))]))


func _fill_cover(list: VBoxContainer) -> void:
	var rows := _ins_rows("cover")
	if rows.is_empty():
		list.add_child(_Row.para(hood.t("Nothing is insured.")))
	for p: Dictionary in rows:
		var value: String = hood.t("Covered")
		var colour := GOOD
		if bool(p.get("due", false)):
			value = hood.t("Payment due")
			colour = OWED
		elif int(p.get("starts", 0)) > 0:
			value = hood.t("Starts in %d min") % int(p["starts"])
			colour = PLAIN
		var line: Control = _Row.row(str(p.get("name", "")), value, colour, _open_ins.bind("ins_policy", str(p.get("id", ""))),
			str(p.get("detail", "")))
		line.set_meta(&"rp_row", "policy")
		list.add_child(line)


## The terms every policy and offer shows the same way.
func _terms(list: VBoxContainer, row: Dictionary) -> void:
	list.add_child(_Row.row(hood.t("Covers up to"), _money(int(row.get("cover", 0)))))
	list.add_child(_Row.row(hood.t("You pay first"), _money(int(row.get("excess", 0)))))
	list.add_child(_Row.row(hood.t("Every %d days") % int(_insurance.get("period", 7)), _money(int(row.get("premium", 0)))))


func _fill_policy(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	var p := _ins_row("cover", "id")
	if p.is_empty():
		list.add_child(_Row.para(hood.t("That cover has ended.")))
		return
	_Row.set_header(entry["head"], str(p.get("name", "")))
	var kind := str(p.get("kind", ""))
	_terms(list, p)
	list.add_child(_Row.row(hood.t("Next payment"), _hours_text(int(p.get("hours", 0))),
		OWED if bool(p.get("due", false)) else PLAIN))
	if int(p.get("starts", 0)) > 0:
		list.add_child(_Row.row(hood.t("Cover starts in"), hood.t("%d min") % int(p["starts"])))
	list.add_child(_Row.para(hood.t(String(COVERED.get(kind, "")))))
	if bool(p.get("can_pay", false)):
		_ins_action(list, "pay", hood.t("Pay the next %d days") % int(_insurance.get("period", 7)),
			hood.t("Pay %s?") % _money(int(p.get("premium", 0))), {"op": "pay", "id": _ins_id})
	else:
		list.add_child(_Row.para(hood.t("Paid far enough ahead."), PhoneWindow.DIM))
	_ins_action(list, "cancel", hood.t("Cancel cover"), hood.t("Sure? No money back"), {"op": "cancel", "id": _ins_id})


func _fill_claims(list: VBoxContainer) -> void:
	var rows := _ins_rows("claims")
	if rows.is_empty():
		list.add_child(_Row.para(hood.t("No losses on record.")))
	for c: Dictionary in rows:
		var state: Array = CLAIM_STATES.get(str(c.get("state", "")), ["Closed", PLAIN])
		var line: Control = _Row.row(str(c.get("name", "")), hood.t(String(state[0])), state[1],
			_open_ins.bind("ins_claim", str(c.get("id", ""))), hood.t(String(CAUSES.get(str(c.get("cause", "")), "Loss"))))
		line.set_meta(&"rp_row", "claim")
		list.add_child(line)


func _fill_claim(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	var c := _ins_row("claims", "id")
	if c.is_empty():
		list.add_child(_Row.para(hood.t("That claim is closed.")))
		return
	_Row.set_header(entry["head"], str(c.get("name", "")))
	var state := str(c.get("state", ""))
	var word: Array = CLAIM_STATES.get(state, ["Closed", PLAIN])
	list.add_child(_Row.row(hood.t(String(CAUSES.get(str(c.get("cause", "")), "Loss"))), hood.t(String(word[0])), word[1]))
	var amount := int(c.get("amount", 0))
	if amount > 0 and ["report", "wait", "ready", "checking", "paid"].has(state):
		list.add_child(_Row.row(hood.t("Paid") if state == "paid" else hood.t("Pays"), _money(amount), GOOD))
	var items: Variant = c.get("items", [])
	for item: Variant in (items if items is Array else []):
		if item is Dictionary:
			list.add_child(_Row.row(str((item as Dictionary).get("name", "")), "x%d" % int((item as Dictionary).get("count", 0))))
	match state:
		"report":
			list.add_child(_Row.para(hood.t("Report it stolen in Vehicles first.")))
		"wait":
			list.add_child(_Row.row(hood.t("Claim in"), hood.t("%d min") % int(c.get("minutes", 0))))
			list.add_child(_Row.para(hood.t("It may still turn up."), PhoneWindow.DIM))
		"checking":
			list.add_child(_Row.row(hood.t("Done in"), hood.t("%d min") % int(c.get("minutes", 0))))
			list.add_child(_Row.para(hood.t("The money goes into your bank."), PhoneWindow.DIM))
		"ready":
			list.add_child(_Row.row(hood.t("Claim within"), hood.t("%d real days") % maxi(int(c.get("days", 0)), 1)))
			if str(c.get("why", "")) != "":
				list.add_child(_Row.para(hood.t(str(c["why"])), BAD))
			else:
				list.add_child(_Row.para(hood.t("A false claim is fraud. Police can look it up."), PhoneWindow.DIM))
				_ins_action(list, "claim", hood.t("Send the claim"), hood.t("Sure? Send it"), {"op": "claim", "id": _ins_id})
		"paid":
			if int(c.get("lender", 0)) > 0:   # J53
				list.add_child(_Row.row(hood.t("Off its finance"), _money(int(c["lender"])), PLAIN, Callable(),
					hood.t("The rest went into your bank")))
			if int(c.get("back_for", 0)) > 0:
				list.add_child(_Row.para(hood.t("If it turns up, the pound keeps it until you pay back %s.") % _money(int(c["back_for"]))))


func _fill_offers(list: VBoxContainer, key: String, mode: String) -> void:
	var rows := _ins_rows(key)
	if rows.is_empty():
		list.add_child(_Row.para(hood.t("You have no car to insure.") if key == "cars" else hood.t("You have no home to insure.")))
	for o: Dictionary in rows:
		var why := str(o.get("why", ""))
		var press: Callable = _open_ins.bind(mode, str(o.get("ref", ""))) if why == "" else Callable()
		var line: Control = _Row.row(str(o.get("name", "")), _money(int(o.get("premium", 0))) if why == "" else "", OWED, press,
			hood.t(why) if why != "" else str(o.get("detail", "")))
		line.set_meta(&"rp_row", "offer" if why == "" else "")
		list.add_child(line)
	if not rows.is_empty():
		list.add_child(_Row.para(hood.t("Prices are for %d days.") % int(_insurance.get("period", 7)), PhoneWindow.DIM))


func _fill_offer(entry: Dictionary, key: String, kind: String) -> void:
	var list: VBoxContainer = entry["list"]
	var o := _ins_row(key, "ref")
	if o.is_empty() or str(o.get("why", "")) != "":
		list.add_child(_Row.para(hood.t(str(o.get("why", "That isn't yours to insure.")))))
		return
	_Row.set_header(entry["head"], str(o.get("name", "")))
	_terms(list, o)
	list.add_child(_Row.row(hood.t("Cover starts in"), hood.t("%d min") % int(_insurance.get("wait", 0))))
	list.add_child(_Row.para(hood.t(String(COVERED.get(kind, "")))))
	if kind == "home":
		list.add_child(_Row.para(hood.t("Home claims share a fund. It holds %s now.") % _money(int(_insurance.get("fund", 0))),
			PhoneWindow.DIM))
	var premium := int(o.get("premium", 0))
	_ins_action(list, "take", hood.t("Insure it for %s") % _money(premium), hood.t("Pay %s?") % _money(premium),
		{"op": "take", "kind": kind, "ref": _ins_id, "premium": premium})


## A button that asks first: a second press within CONFIRM_SECONDS sends `data`.
func _ins_action(list: VBoxContainer, what: String, text: String, ask: String, data: Dictionary) -> void:
	var key := "ins:%s:%s" % [what, _ins_id]
	if _sent != "":
		list.add_child(_sent_row(text, key))
		return
	var btn: Button = _Row.action(ask if _confirm == key else text, _press_ins.bind(key, data),
		GOOD if _confirm == key else PLAIN)
	btn.name = "Ins_" + what
	list.add_child(btn)


## In place of a button while something is on its way: which one was sent, and nothing to press.
func _sent_row(text: String, key: String) -> Control:
	return _Row.row(text, hood.t("Sent...") if _sent == key else "", PhoneWindow.DIM)


func _press_ins(key: String, data: Dictionary, channel := "insurance") -> void:
	if _sent != "":
		return
	if _confirm != key:
		_confirm = key
		_confirm_left = CONFIRM_SECONDS
	else:
		_confirm = ""
		_send(key, channel, data)
	_refresh()


# ------------------------------------------------------------------ car finance (J53)

## The agreements of the last answer that are dictionaries.
func _deals() -> Array:
	var rows: Variant = _finance.get("deals", [])
	return (rows as Array).filter(func(r: Variant) -> bool: return r is Dictionary) if rows is Array else []


func _finance_part() -> Array:
	if not bool(_finance.get("ok", false)):
		return ["...", PhoneWindow.DIM]
	var owed := 0
	for d: Dictionary in _deals():
		owed += int(d.get("owed", 0))
		if ["due", "late", "take", "held"].has(str(d.get("stage", ""))):
			var state: Array = DEAL_STAGES[str(d["stage"])]
			return [hood.t(String(state[0])), state[1]]
	return [hood.t("%s left") % _money(owed) if owed > 0 else hood.t("None"), PLAIN if owed > 0 else PhoneWindow.DIM]


func _open_deal(id: String) -> void:
	_fin_id = id
	_go("fin_deal")


func _fill_finance(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	if not bool(_finance.get("ok", false)):
		list.add_child(_Row.para(str(_finance.get("reason", hood.t("Asking...") if net.feature_on(FINANCE_FEATURE)
			else hood.t("No car finance on this server yet.")))))
		return
	if _mode == "fin_deal":
		_fill_deal(entry)
		return
	if _deals().is_empty():
		list.add_child(_Row.para(hood.t("No car on finance. Ask at the car dealer.")))
	for d: Dictionary in _deals():
		var state: Array = DEAL_STAGES.get(str(d.get("stage", "")), DEAL_STAGES["ok"])
		var line: Control = _Row.row(str(d.get("name", "")), _money(int(d.get("owed", 0))), state[1],
			_open_deal.bind(str(d.get("id", ""))), hood.t(String(state[0])))
		line.set_meta(&"rp_row", "deal")
		list.add_child(line)
	if str(_finance.get("why", "")) != "":
		list.add_child(_Row.para(hood.t("New finance: %s") % hood.t(str(_finance["why"])), PhoneWindow.DIM))


func _fill_deal(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	var d: Dictionary = {}
	for row: Dictionary in _deals():
		if str(row.get("id", "")) == _fin_id:
			d = row
	if d.is_empty():
		list.add_child(_Row.para(hood.t("Nothing is owed on that car.")))
		return
	_Row.set_header(entry["head"], str(d.get("name", "")))
	var stage := str(d.get("stage", ""))
	var state: Array = DEAL_STAGES.get(stage, DEAL_STAGES["ok"])
	var next_step: String = hood.t(String(state[2]))
	list.add_child(_Row.row(hood.t("Payments"), hood.t(String(state[0])), state[1], Callable(),
		next_step % int(d.get("minutes", 0)) if next_step.contains("%d") else next_step))
	var owed := int(d.get("owed", 0))
	var next := int(d.get("next", 0))
	list.add_child(_Row.row(hood.t("Still owed"), _money(owed), OWED, Callable(),
		hood.t("%d of %d payments left") % [int(d.get("payments", 0)), int(d.get("count", 0))]))
	list.add_child(_Row.row(hood.t("In all"), _money(int(d.get("total", 0))), PLAIN, Callable(),
		hood.t("Price %s, deposit %s") % [_money(int(d.get("price", 0))), _money(int(d.get("deposit", 0)))]))
	if stage == "held":
		list.add_child(_Row.para(hood.t("Pay it all at the pound, in Vehicles.")))
		return
	if owed > next:
		_fin_action(list, "pay", hood.t("Pay %s now") % _money(next), next)
	_fin_action(list, "all", hood.t("Pay it all off"), owed)
	list.add_child(_Row.para(hood.t("From your pocket cash.") if stage == "old"
		else hood.t("From your pocket cash. Time counts only while you're in the city."), PhoneWindow.DIM))


## Pay once, or all of it: the first press asks, the second sends the amount that was shown.
func _fin_action(list: VBoxContainer, op: String, text: String, amount: int) -> void:
	var key := "fin:%s:%s:%d" % [op, _fin_id, amount]
	if _sent != "":
		list.add_child(_sent_row(text, key))
		return
	var btn: Button = _Row.action(hood.t("Pay %s?") % _money(amount) if _confirm == key else text,
		_press_ins.bind(key, {"op": op, "id": _fin_id, "amount": amount}, "car_finance"), GOOD if _confirm == key else PLAIN)
	btn.name = "Fin_" + op
	list.add_child(btn)


# ------------------------------------------------------------------ the stock market

## The server's company rows (dictionaries only), in its order.
func _companies() -> Array:
	var rows: Variant = _stocks.get("companies", [])
	return (rows as Array).filter(func(c: Variant) -> bool: return c is Dictionary) if rows is Array else []


func _company_of(id: String) -> Dictionary:
	for c: Dictionary in _companies():
		if String(c.get("id", "")) == id:
			return c
	return {}


func _holds_any() -> bool:
	for c: Dictionary in _companies():
		if int(c.get("held", 0)) > 0 or int(c.get("short", 0)) > 0:
			return true
	return false


## The text of the stock screens while the server has not answered ok, "" once it has.
func _stocks_wait_text() -> String:
	if not net.feature_on(STOCKS_FEATURE):
		return hood.t("Stocks and Shares is closed on this server.")
	if _stocks.is_empty():
		return hood.t("Asking the bank for today's prices...")
	if not bool(_stocks.get("ok", false)):
		return String(_stocks.get("reason", hood.t("Stocks and Shares is closed on this server.")))
	return ""


func _fill_stocks(list: VBoxContainer) -> void:
	var wait := _stocks_wait_text()
	if wait != "":
		list.add_child(_Row.para(wait))
		return
	if _holds_any():
		list.add_child(_Row.chart("shares", {"title": hood.t("Your shares"), "value": int(_stocks.get("total", 0))}))
	list.add_child(_Row.head(_cdate().today(hood.t("Market day %d") % int(_stocks.get("day", 0)))))
	if not _exchanges().is_empty():
		for ex: Dictionary in _exchanges():   # F10.3: the two exchanges, each opens to its companies
			var change := float(ex.get("change", 0.0))
			var detail: String = hood.t("%s today, %d companies") % [_move_text(change), (ex.get("companies", []) as Array).size()]
			var held := _held_in(String(ex.get("id", "")))
			if held > 0:
				detail += hood.t(", you hold shares in %d") % held
			var row: Control = _Row.row(String(ex.get("name", "")), _points(float(ex.get("index", 0.0))), _move_colour(change),
				_open_exchange.bind(String(ex.get("id", ""))), detail)
			row.set_meta(&"rp_row", "exchange")
			list.add_child(row)
	else:
		for c: Dictionary in _companies():
			list.add_child(_company_row(c))
	list.add_child(_Row.head(hood.t("News")))
	var days := _news_days()
	if days.is_empty():
		list.add_child(_Row.para(hood.t("No news yet.")))
	for d: Array in days.slice(0, STOCK_NEWS_SHOWN):
		var line := _day_row(hood.t("%s, %s") % [String(d[2]), _market_day(int(d[1]), hood.t("day %d") % int(d[1]))], _day_of(String(d[0]), int(d[1])), String(d[0]))
		line.set_meta(&"rp_row", "news")
		list.add_child(line)
	list.add_child(_Row.para(hood.t("Buy and sell with the clerk at the bank counter."), PhoneWindow.DIM))


## A company as a row of the market or of an exchange: its price, the day's move and your position.
func _company_row(c: Dictionary) -> Control:
	var id := String(c.get("id", ""))
	var change := float(c.get("change", 0.0))
	var detail: String = hood.t("%s today") % _move_text(change)
	if int(c.get("held", 0)) > 0:
		detail += hood.t(", you hold %s") % _shares_text(int(c["held"]))
	elif int(c.get("short", 0)) > 0:
		detail += hood.t(", you are short %s") % _shares_text(int(c["short"]))
	if bool(c.get("danger", false)):
		detail += hood.t(", near its floor")
	var row: Control = _Row.row(String(c.get("name", id)), _price(float(c.get("price", 0.0))), _move_colour(change),
		_open_stock.bind(id), detail)
	row.set_meta(&"rp_row", "company")
	return row


## F10.3: the server's exchanges (dictionaries only), [] while it has none.
func _exchanges() -> Array:
	var rows: Variant = _stocks.get("exchanges", [])
	return (rows as Array).filter(func(e: Variant) -> bool: return e is Dictionary) if rows is Array else []


func _exchange_of(id: String) -> Dictionary:
	for ex: Dictionary in _exchanges():
		if String(ex.get("id", "")) == id:
			return ex
	return {}


## How many companies of an exchange you hold shares in or are short.
func _held_in(ex: String) -> int:
	var n := 0
	for c: Dictionary in _companies():
		if String(c.get("exchange", "")) == ex and (int(c.get("held", 0)) > 0 or int(c.get("short", 0)) > 0):
			n += 1
	return n


## One exchange: its index as a graph, then its companies.
func _fill_exchange(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	var wait := _stocks_wait_text()
	var ex := _exchange_of(_exchange_id)
	if wait == "" and ex.is_empty():
		wait = hood.t("This exchange is not open.")
	if wait != "":
		list.add_child(_Row.para(wait))
		return
	_Row.set_header(entry["head"], String(ex.get("name", "")))
	var change := float(ex.get("change", 0.0))
	list.add_child(_Row.chart("co:ix_" + _exchange_id, {"title": hood.t("%s index, %s today") % [String(ex.get("tag", "")),
		_move_text(change)], "unit": "points", "value": float(ex.get("index", 0.0))}))
	list.add_child(_Row.head(hood.t("Companies")))
	for c: Dictionary in _companies():
		if String(c.get("exchange", "")) == _exchange_id:
			list.add_child(_company_row(c))
	if String(ex.get("about", "")) != "":
		list.add_child(_Row.head(hood.t("About")))
		list.add_child(_Row.para(String(ex["about"])))
	list.add_child(_Row.para(hood.t("The index is 100 when every company stands at its usual price."), PhoneWindow.DIM))


## An index in points: "103.4".
static func _points(value: float) -> String:
	return "%.1f" % value


func _news() -> Array:
	var raw: Variant = _stocks.get("news", [])
	return (raw as Array).filter(func(n: Variant) -> bool: return n is Dictionary) if raw is Array else []


## The company days that had news, newest first as the server lists them: [[id, day, name]].
func _news_days() -> Array:
	var out: Array = []
	for n: Dictionary in _news():
		var one := [String(n.get("id", "")), int(n.get("day", 0)), String(n.get("name", ""))]
		if not out.has(one):
			out.append(one)
	return out


## A company's days, newest first: the days with a price, then older ones the news still knows. Each: {day, price (-1
## when not kept), move (null when not known), bailout, stories: [news rows], by_news, by_trades, by_drift (when sent)}.
func _days_of(id: String) -> Array:
	var out: Array = []
	var known := {}
	var c := _company_of(id)
	var before := -1.0
	if c.get("history") is Array:
		for h: Variant in c["history"]:
			if not h is Dictionary:
				continue
			var row: Dictionary = (h as Dictionary).duplicate()
			var price := float(row.get("price", 0.0))
			row["move"] = null
			if before > 0.0:
				row["move"] = (price - before) / before
			row["stories"] = []
			before = price
			known[int(row.get("day", 0))] = row
			out.push_front(row)
	if not out.is_empty() and out[0]["move"] != null:   # today trades on: its price and move are the company's
		out[0]["price"] = float(c.get("price", 0.0))
		out[0]["move"] = float(c.get("change", 0.0))
	for n: Dictionary in _news():
		if String(n.get("id", "")) != id:
			continue
		var day := int(n.get("day", 0))
		if not known.has(day):
			known[day] = {"day": day, "price": -1.0, "move": null, "bailout": bool(n.get("bailout", false)), "stories": []}
			out.append(known[day])
		(known[day]["stories"] as Array).append(n)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("day", 0)) > int(b.get("day", 0)))
	return out


func _day_of(id: String, day: int) -> Dictionary:
	for d: Dictionary in _days_of(id):
		if int(d.get("day", 0)) == day:
			return d
	return {}


func _day_row(title_text: String, day: Dictionary, id: String) -> Control:
	var value := ""
	var colour := PLAIN
	if bool(day.get("bailout", false)):
		value = hood.t("Bailout")
		colour = OWED
	elif day.get("move") != null:
		value = _move_text(float(day["move"]))
		colour = _move_colour(float(day["move"]))
	elif float(day.get("price", -1.0)) >= 0.0:
		value = _price(float(day["price"]))
	return _Row.row(title_text, value, colour, _open_day.bind(id, int(day.get("day", 0))))


## One company: its graph, your shares in it, then its days.
func _fill_stock(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	var wait := _stocks_wait_text()
	var c := _company_of(_stock_id)
	if wait == "" and c.is_empty():
		wait = hood.t("This company is not on the market.")
	if wait != "":
		list.add_child(_Row.para(wait))
		return
	_Row.set_header(entry["head"], String(c.get("name", "")))
	var change := float(c.get("change", 0.0))
	list.add_child(_Row.chart("co:" + _stock_id, {"title": hood.t("%s, %s today") % [String(c.get("tag", "")),
		_move_text(change)], "unit": "price", "value": float(c.get("price", 0.0))}))
	var held := int(c.get("held", 0))
	var short := int(c.get("short", 0))
	if held > 0:
		list.add_child(_Row.row(hood.t("Your shares"), _money(int(c.get("value", 0))), GOOD, Callable(),
			hood.t("%s shares, you paid %s") % [_shares_text(held), _money(int(c.get("paid", 0)))]))
	elif short > 0:
		list.add_child(_Row.row(hood.t("Your short"), _money(int(c.get("short_back", 0))), GOOD, Callable(),
			hood.t("%s shares sold short") % _shares_text(short)))
	else:
		list.add_child(_Row.row(hood.t("Your shares"), hood.t("None"), PhoneWindow.DIM))
	if bool(c.get("danger", false)):
		list.add_child(_Row.para(hood.t("Close to its floor. At %s it goes bankrupt and holdings are cut.") %
			_price(float(c.get("floor", 0.0))), BAD))
	list.add_child(_Row.head(hood.t("Day by day")))
	var days := _days_of(_stock_id)
	if days.is_empty():
		list.add_child(_Row.para(hood.t("No past days yet.")))
	for d: Dictionary in days:
		var title: String = _market_day(int(d.get("day", 0)), hood.t("Day %d") % int(d.get("day", 0)))
		if not (d["stories"] as Array).is_empty():
			title = (_market_day(int(d.get("day", 0)), "") + hood.t(", news")) if bool(_cdate().on()) else hood.t("Day %d, news") % int(d.get("day", 0))
		var row := _day_row(title, d, _stock_id)
		row.set_meta(&"rp_row", "day")
		list.add_child(row)
	if String(c.get("about", "")) != "":
		list.add_child(_Row.head(hood.t("About")))
		list.add_child(_Row.para(String(c["about"])))


## One day of a company: the move, about what made it, and the stories.
func _fill_day(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	var wait := _stocks_wait_text()
	var c := _company_of(_stock_id)
	var d := _day_of(_stock_id, _stock_day)
	if wait == "" and (c.is_empty() or d.is_empty()):
		wait = hood.t("That day is no longer kept.")
	if wait != "":
		list.add_child(_Row.para(wait))
		return
	_Row.set_header(entry["head"], hood.t("%s, %s") % [String(c.get("name", "")), _market_day(_stock_day, hood.t("day %d") % _stock_day)])
	if float(d.get("price", -1.0)) >= 0.0:
		list.add_child(_Row.row(hood.t("Price"), _price(float(d["price"]))))
	if bool(d.get("bailout", false)):
		list.add_child(_Row.para(hood.t("It hit its floor and went bankrupt. The city bailed it out."), OWED))
	elif d.get("move") != null:
		var move := float(d["move"])
		list.add_child(_Row.row(hood.t("Move that day"), _move_text(move), _move_colour(move)))
		list.add_child(_Row.head(hood.t("Why it moved, estimated")))
		if d.has("by_trades"):
			for part: Array in [["News", "by_news"], ["Buying and selling", "by_trades"], ["Market drift", "by_drift"]]:
				var by := float(d.get(part[1], 0.0))
				list.add_child(_Row.row(hood.t(String(part[0])), _move_text(by), _move_colour(by)))
		else:
			list.add_child(_Row.para(hood.t("No estimate kept for this day.")))
	list.add_child(_Row.head(hood.t("Stories")))
	if (d["stories"] as Array).is_empty():
		list.add_child(_Row.para(hood.t("No stories that day.")))
	for n: Dictionary in d["stories"]:
		var ink := GOOD if bool(n.get("up", false)) else BAD
		list.add_child(_Row.para(String(n.get("text", "")), OWED if bool(n.get("bailout", false)) else ink))


static func _move_text(change: float) -> String:
	return "%s%.1f%%" % ["+" if change >= 0.0 else "", change * 100.0]


static func _move_colour(change: float) -> Color:
	if absf(change) < 0.0005:
		return PLAIN
	return GOOD if change > 0.0 else BAD


## A share price: whole dollars as the game writes money, else two decimals.
func _price(amount: float) -> String:
	if is_equal_approx(amount, floorf(amount)):
		return _money(int(amount))
	return "$%.2f" % amount


## Shares from thousandths (modules/stocks.gd `held`).
static func _shares_text(milli: int) -> String:
	if milli % 1000 == 0:
		return str(int(milli / 1000.0))
	return String.num(float(milli) / 1000.0, 3)


func _open_stock(id: String) -> void:
	if _mode == "stocks":
		_exchange_id = ""   # opened from the market itself: back goes there
	_stock_id = id
	_mode = "stock"
	_refresh(true)


## F10.3: one exchange and its companies.
func _open_exchange(id: String) -> void:
	_exchange_id = id
	_mode = "exchange"
	_refresh(true)


func _open_day(id: String, day: int) -> void:
	if _mode == "stocks":
		_exchange_id = ""   # a news row of the market itself
	_stock_id = id
	_stock_day = day
	_mode = "day"
	_refresh(true)


## The Loans screens (views/credit.gd, J52), or null while the server has none.
func _credit():
	var credit: Variant = Engine.get_meta(&"hood_rp_credit") if Engine.has_meta(&"hood_rp_credit") else null
	return credit if is_instance_valid(credit) and credit.on() else null


# ------------------------------------------------------------------ the market (views/market.gd)

## The market screens, or null while they are missing.
func _market():
	if not Engine.has_meta(MARKET_META):
		return null
	var market = Engine.get_meta(MARKET_META)
	return market if is_instance_valid(market) else null


## The auction screens (J54, views/auctions.gd), or null while they are missing.
func _auctions() -> Variant:
	var view: Variant = Engine.get_meta(&"hood_rp_auctions") if Engine.has_meta(&"hood_rp_auctions") else null
	return view if view is Object and is_instance_valid(view) else null


func _open_auctions() -> void:
	_auctions().open()
	_go("auctions")


func _open_market() -> void:
	var market = _market()
	_mode = "market"
	if market != null:
		market.attach(MARKET, _refresh.bind(true), _back_to_market)
		market.open(MARKET)
	_refresh(true)


## Back from Texts opened on the Market (market.gd _came_from, phone_layout.gd came_from): Economy is open again on
## its front; show the market screen the player left (the market keeps its own screen).
func _back_to_market() -> void:
	_mode = "market"
	_refresh(true)


# ------------------------------------------------------------------ businesses (views/businesses.gd)

## The business screens, or null while the switch is off: then the front says Coming soon.
func _business():
	var view = Engine.get_meta(BUSINESS_META) if Engine.has_meta(BUSINESS_META) else null
	return view if is_instance_valid(view) and view.is_on() else null


func _business_text() -> String:
	return String(_business().summary()) if _business() != null else ""


func _open_business() -> void:
	_mode = "business"
	if _business() != null:
		_business().attach(_refresh.bind(true))
		_business().open()
	_refresh(true)


## The computer in a shop: the phone, on the screen views/businesses.gd has ready.
func open_business() -> void:
	UIManager.open(&"phone")
	for phone: Variant in _phones:
		if is_instance_valid(phone):
			_open_app(phone)
	_mode = "business"
	_refresh(true)


# ------------------------------------------------------------------ going

## Open a screen and ask for what it shows.
func _go(mode: String) -> void:
	_mode = mode
	_confirm = ""
	_vault_kind = ""
	if net.active:
		_ask()
		match mode:
			"invoices", "deposits", "agreements":
				_ask_invoices()
				_ask_contracts()
				_ask_insurance()
				_ask_finance()
			"finance", "fin_deal":
				_ask_finance()
			"credit":
				if _credit() != null:
					_credit().open()
			"insurance", "ins_cover", "ins_claims", "ins_cars", "ins_homes":
				_ask_insurance()
			"contracts":
				_ask_contracts()
			"vault":
				_ask_vault()
			"stocks":
				_ask_stocks()
	_refresh(true)


## The home screen's "BANK  $..." line shows the vault cash on RP servers.
func _home_line() -> void:
	if not net.active or _held or not _bank_ok():
		return
	var text := "BANK  %s" % _money(int(_state.get("vault", 0)))
	_phones = _phones.filter(func(p) -> bool: return is_instance_valid(p))
	for phone in _phones:
		var line: Variant = phone.get(&"_home_bank")
		if line is Label:
			(line as Label).text = text


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))


## A market day as the city's date: a market day is a game day (stocks.gd's default), counted back from today's.
func _market_day(market_day: int, off: String) -> String:
	return _cdate().day(int(GameState.day) - (int(_stocks.get("day", 0)) - market_day), off)
