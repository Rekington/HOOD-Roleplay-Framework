extends Node
## The two phone markets' screens, drawn inside other apps. Copyright (c) 2026 Rekington. All rights reserved (private test build, see LICENSE).
## Server: hood_rp_server/modules/market.gd (it decides everything); design and test list: docs/market.md.
##   - "legal": the Market, Economy > Market (views/bank_app.gd; it was in Contacts until 2026-12-08).
##   - "black": the Black Market, Dark web > Black Market (views/darkweb.gd, feature `darkweb`).
## The two are separate: own screens, own state, own NPC-calls switch. Only the NPC call is shared (one at a time).
## Not a phone app of its own: it registers itself as Engine meta `hood_rp_market` and the two apps call
##   attach(market, redraw, reopen)
##                            the app's redraw, called when this market's screens change; reopen (optional) puts
##                            the app back on the market screen after Back from Texts (phone_layout.gd came_from)
##   open(market)             back to the market's front screen, asks the server
##   back(market) -> bool     one screen back; false on the front screen (the app steps back itself)
##   fill(market, entry)      draws into the app's page entry {ui, list, status, title}
##   summary(market) -> {sub, chip, colour}   for the app's own row that leads here
##   ticking(market) -> bool  timers are running: the app redraws every second
## It owns the net handlers `market_state` and `market_result` (one handler per channel).
##
## Screens per market: front (call, drop-off, the NPC calls switch, my listings, for sale), sell (only what you carry
## that THIS market takes: anything it refuses, and the phone and cash always, is not shown at all), item (count, then list it), mine (renew, take down),
## theirs (I want it: the server swaps phone numbers and opens a text thread), offer (an NPC call: accept or
## decline), deal (the drop-off or pickup: time left, call it off), local (a listing For sale by locals: Buy). Accepting
## a call or buying from a local closes the phone: the drop-off or pickup is a game job, in the phone's Jobs with the
## game's own waypoint and door marker (E to hand over or to pick up and pay), all made by the server.
## The item screen's count (2026-12-12, Rekington: "I should also be able to type the amount just like everything
## else"): - and + step it, and the box between them takes a typed number: tap it, type digits (parts/phone_keys.gd,
## the same typing as Contacts and Texts), Enter or Esc stops; the count follows every key, held between 1 and what
## you can list. The box is a LineEdit only for its look (never focused).
## For sale by locals is one pool per market shared by the whole server: a bought listing is gone for everyone.
## Which market an item belongs to is the server's rule (modules/market.gd `classify`), copied here only to draw the
## rows: ItemDB.is_contraband (illegal flag, guns, their ammo, money printers) plus the DRUGS list is black market;
## the rest the pawn shop buys (Npc.pawn_buys) is the Market's. Keep both copies equal.
##
## Game pieces read on the client: UIManager.local_player inventory slots and Inventory.unpaid_of(row)
## (gameplay/inventory.gd), ItemDB.get_item / display_name / is_contraband / is_ammo (autoload/item_db.gd),
## ItemData.is_gun / illegal / sell_value, Npc.pawn_buys (npc/npc.gd), GameState.is_cash, WeedDeals.JAR_ITEM,
## WeedClients.JARS_MAX, UIManager.close(&"phone") (as the game's own phone does after taking a job). Sounds:
## Sfx.play_ui phone_ring on a call.

const META := &"hood_rp_market"
const LEGAL := "legal"
const BLACK := "black"
const DRUGS := ["canabis_jar_full", "weed_pack", "canabis_dry", "canabis_grown"]
const NOT_SOLD := ["hood_rp_phone"]
const MAX_COUNT := 20
const LABEL := {"legal": "Market", "black": "Black Market"}
## The phone app each market is drawn in.
const HOST := {"legal": "hood_rp_economy", "black": "hood_rp_darkweb"}
const TITLE := {"legal": "MARKET", "black": "BLACK MARKET"}
const CHIP_GOOD := Color(0.36, 0.86, 0.46)
const CHIP_RANGE := Color(0.98, 0.80, 0.16)
const CHIP_BAD := Color(0.86, 0.33, 0.30)
const CHIP_WHITE := Color(0.93, 0.92, 0.86)
const CHIP_GREY := Color(0.45, 0.45, 0.42)

var _Row: GDScript
var hood
var net: Node
var _state := {}        # market -> the last market_state
var _at := {}           # market -> ticks ms when it came
var _screen := {}       # market -> "front", "sell", "item", "mine", "theirs", "offer", "deal", "local"
var _pick := {}         # market -> the item id (item screen) or listing id (mine, theirs, local)
var _count := {}        # market -> the count on the item screen
var _status := {}       # market -> a line from the last result
var _redraw := {}       # market -> Callable
var _reopen := {}       # market -> Callable: puts the app back on this market (Back from Texts, phone_layout.gd)
var _numbers := {}      # listing id -> the seller's number, after "I want it"
var _seen_offer := {}   # market -> the last offer id that rang
var _seen_deal := {}    # market -> the last deal id shown
var _confirm := ""      # "<market>|<what>" waiting for a second tap
var _typing := ""       # the market whose count is being typed, "" = none
var _typed := ""        # the digits typed so far
var _cap := {}          # market -> the most the item screen lets you list (from its last draw)


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(META, self)
	for market: String in [LEGAL, BLACK]:
		_screen[market] = "front"
		_count[market] = 1
		_status[market] = ""
	net.on("market_state", _on_state)
	net.on("market_result", _on_result)
	net.active_changed.connect(func(_on: bool) -> void:
		_state = {}
		_numbers = {})


func _exit_tree() -> void:
	if Engine.has_meta(META) and Engine.get_meta(META) == self:
		Engine.remove_meta(META)


# ------------------------------------------------------------------ for the apps

func attach(market: String, redraw: Callable, reopen := Callable()) -> void:
	_redraw[market] = redraw
	if reopen.is_valid():
		_reopen[market] = reopen


func open(market: String) -> void:
	if _typing != "":
		_stop_typing()
	_screen[market] = "offer" if not _offer(market).is_empty() else "front"
	_status[market] = ""
	_confirm = ""
	net.request("market_open", {"market": market})


func back(market: String) -> bool:
	if _typing != "":
		_stop_typing()
	match String(_screen.get(market, "front")):
		"front":
			return false
		"item":
			_go(market, "sell")
		"offer":
			_answer(market, false)
			_go(market, "front")
		_:
			_go(market, "front")
	return true


func summary(market: String) -> Dictionary:
	var s: Dictionary = _state.get(market, {})
	if s.is_empty():
		return {"sub": hood.t("Buy and sell with players"), "chip": hood.t("OPEN"), "colour": CHIP_WHITE}
	if not _offer(market).is_empty():
		return {"sub": hood.t("A buyer is on the line"), "chip": "$%d" % int(_offer(market).get("price", 0)),
			"colour": CHIP_GOOD}
	if not _deal(market).is_empty():
		var sub: String = hood.t("Pickup waiting at a door") if bool(_deal(market).get("pickup", false)) \
			else hood.t("Drop-off waiting at a door")
		return {"sub": sub, "chip": _clock(_left(market, _deal(market))), "colour": CHIP_RANGE}
	var mine := (s.get("mine", []) as Array).size()
	var board := (s.get("board", []) as Array).size() + (s.get("locals", []) as Array).size()
	return {"sub": hood.t("%d listed by you, %d for sale") % [mine, board], "chip": "%d" % board,
		"colour": CHIP_RANGE if board > 0 else CHIP_GREY}


func ticking(market: String) -> bool:
	var s: Dictionary = _state.get(market, {})
	return not s.is_empty() and (not (s.get("mine", []) as Array).is_empty() or not _offer(market).is_empty()
		or not _deal(market).is_empty() or String(_screen.get(market, "front")) != "front")


# ------------------------------------------------------------------ server news

func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var market := String((data as Dictionary).get("market", ""))
	if not LABEL.has(market):
		return
	_state[market] = data
	_at[market] = Time.get_ticks_msec()
	var offer := _offer(market)
	if not offer.is_empty() and int(offer.get("offer", 0)) != int(_seen_offer.get(market, 0)):
		_seen_offer[market] = int(offer.get("offer", 0))
		Sfx.play_ui(&"phone_ring", -8.0)
		if String(_screen[market]) in ["front", "sell", "mine", "theirs", "local"]:
			_screen[market] = "offer"
	if offer.is_empty() and String(_screen[market]) == "offer":
		_screen[market] = "front"
	var deal := _deal(market)
	if not deal.is_empty():
		if int(deal.get("deal", 0)) != int(_seen_deal.get(market, 0)):
			_seen_deal[market] = int(deal.get("deal", 0))
			_screen[market] = "deal"
	elif String(_screen[market]) == "deal":
		_screen[market] = "front"
	_redraw_market(market)


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var d: Dictionary = data
	var market := String(d.get("market", ""))
	if not LABEL.has(market):
		return
	var ok := bool(d.get("ok", false))
	var reason := String(d.get("reason", ""))
	if reason != "" and not bool(d.get("quiet", false)):
		hood.ui.toast(reason, 1 if ok else 2)
	if ok and d.has("number") and int(d.get("listing", 0)) > 0:
		_numbers[int(d["listing"])] = String(d["number"])
	_confirm = ""
	_status[market] = reason
	if ok and String(_screen[market]) == "item":
		_screen[market] = "front"
	if ok and bool(d.get("accepted", false)):
		_screen[market] = "deal"
		UIManager.close(&"phone")   # the drop-off is in Jobs now, with its marker: go
	_redraw_market(market)


func _redraw_market(market: String) -> void:
	var redraw: Callable = _redraw.get(market, Callable())
	if redraw.is_valid():
		redraw.call()


# ------------------------------------------------------------------ drawing

## A police phone (phone_layout.gd police_phone, asked 2026-12-11): the Market says nothing about the Black Market.
func _police_phone() -> bool:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return layout != null and layout.has_method(&"police_phone") and bool(layout.call(&"police_phone"))


func fill(market: String, entry: Dictionary) -> void:
	var status: Label = entry["status"]
	(entry["title"] as Label).text = String(TITLE[market])
	var s: Dictionary = _state.get(market, {})
	if s.is_empty():
		status.text = hood.t("Connecting...")
		return
	if not bool(s.get("on", false)):
		status.text = hood.t("The %s is switched off on this server.") % hood.t(String(LABEL[market]))
		return
	if market == BLACK and bool(s.get("police", false)):
		status.text = hood.t("Police can't use the Black Market.")
		return
	var line := String(_status.get(market, ""))
	match String(_screen[market]):
		"sell":
			status.text = line if line != "" else hood.t("What do you want to list?")
			_fill_sell(market, entry)
		"item":
			status.text = line if line != "" else hood.t("List it.")
			_fill_item(market, entry)
		"mine":
			status.text = line if line != "" else hood.t("Your listing.")
			_fill_mine(market, entry)
		"theirs":
			status.text = line if line != "" else hood.t("For sale.")
			_fill_theirs(market, entry)
		"offer":
			status.text = hood.t("Answer before they hang up.")
			_fill_offer(market, entry)
		"deal":
			status.text = hood.t("It's in your Jobs: follow the marker to the door.")
			_fill_deal(market, entry)
		"local":
			status.text = line if line != "" else hood.t("Sold by a local. Cash on hand-over.")
			_fill_local(market, entry)
		_:
			if line != "":
				status.text = line
			elif market == LEGAL:
				status.text = hood.t("Legal goods only.") if _police_phone() 					else hood.t("Legal goods only. Drugs, guns and contraband go on the Black Market (Dark web).")
			else:
				status.text = hood.t("ILLEGAL goods: drugs, guns, contraband. Sellers stay anonymous.")
			_fill_front(market, entry)


func _fill_front(market: String, entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var s: Dictionary = _state[market]
	var offer := _offer(market)
	if not offer.is_empty():
		_add(entry, &"messages", hood.t("Incoming call"), String(offer.get("contact", "")),
			"$%d" % int(offer.get("price", 0)), CHIP_GOOD, _go.bind(market, "offer"))
	var deal := _deal(market)
	if not deal.is_empty():
		var what := [int(deal.get("count", 0)), String(deal.get("item_name", "")), String(deal.get("contact", ""))]
		var deal_title: String = hood.t("Drop-off")
		var deal_sub: String = hood.t("%d x %s for %s") % what
		if bool(deal.get("pickup", false)):
			deal_title = hood.t("Pickup")
			deal_sub = hood.t("%d x %s from %s") % what
		_add(entry, &"pin", deal_title, deal_sub, _clock(_left(market, deal)), CHIP_RANGE, _go.bind(market, "deal"))
	var busy := String(s.get("busy", ""))
	if busy != "":
		list.add_child(_dim(ui, hood.t("A buyer's call or drop-off is running on the %s: no other NPC calls until it's done.") % busy))
	# the NPC calls switch: a green ON or red OFF chip, tap to flip
	var npc := bool(s.get("npc_calls", true))
	var gap := int(s.get("call_secs", 30))
	var switch_sub: String = hood.t("Only players see your listings here")
	if npc:
		switch_sub = hood.t("A call %d s after you list, then every %d s") % [gap, gap]
	_add(entry, &"cash", hood.t("NPC buyers call me"), switch_sub, hood.t("ON") if npc else hood.t("OFF"),
		CHIP_GOOD if npc else CHIP_BAD, func() -> void: net.request("market_npc", {"market": market, "on": not npc}))
	var next_call := _left(market, {"left": s.get("next_call", 0)})
	if npc and next_call > 0 and offer.is_empty() and deal.is_empty() and busy == "" \
			and not (s.get("mine", []) as Array).is_empty():
		list.add_child(ui.phone._make_id_line(hood.t("Next NPC call in"), _clock(next_call)))
	# mine
	var mine: Array = s.get("mine", [])
	list.add_child(_head(ui, hood.t("Your listings (%d of %d)") % [mine.size(), int(s.get("max_listings", 3))]))
	for row: Dictionary in mine:
		var sub: String = hood.t("%d x · %d asked") % [int(row.get("count", 0)), int(row.get("wanted", 0))]
		_add(entry, _glyph(String(row.get("item", ""))), String(row.get("name", "")), sub,
			_clock(_left(market, row)), CHIP_RANGE, _open_pick.bind(market, "mine", int(row.get("listing", 0))))
	var stock := _stock(market)
	var listable := stock.filter(func(r: Dictionary) -> bool: return String(r["market"]) == market).size()
	_add(entry, &"plus", hood.t("List an item"), hood.t("%d things you carry can go here") % listable,
		"%d" % listable, CHIP_RANGE if listable > 0 else CHIP_GREY, _go.bind(market, "sell"))
	# locals: one pool for the whole server
	var locals: Array = s.get("locals", [])
	if int(s.get("locals_size", 0)) > 0 or not locals.is_empty():
		list.add_child(_head(ui, hood.t("For sale by locals (%d)") % locals.size()))
		for row: Dictionary in locals:
			var sub: String = hood.t("%d x · %s") % [int(row.get("count", 0)), String(row.get("seller", ""))]
			_add(entry, _glyph(String(row.get("item", ""))), String(row.get("name", "")), sub,
				"$%d" % int(row.get("price", 0)), CHIP_RANGE, _open_pick.bind(market, "local", int(row.get("local", 0))))
		var next_local := _left(market, {"left": s.get("next_local", -1)})
		if locals.is_empty():
			list.add_child(_dim(ui, hood.t("Nobody local is selling right now.")))
		if int(s.get("next_local", -1)) >= 0:
			list.add_child(ui.phone._make_id_line(hood.t("Next local listing in"), _span(next_local)))
	# theirs
	var board: Array = s.get("board", [])
	list.add_child(_head(ui, hood.t("For sale by players (%d)") % board.size()))
	if board.is_empty():
		list.add_child(_dim(ui, hood.t("Nobody is selling here right now.")))
	for row: Dictionary in board:
		var sub: String = hood.t("%d x · %s") % [int(row.get("count", 0)), String(row.get("seller", ""))]
		var asked := bool(row.get("asked", false))
		_add(entry, _glyph(String(row.get("item", ""))), String(row.get("name", "")), sub,
			hood.t("ASKED") if asked else hood.t("WANT"), CHIP_GOOD if asked else CHIP_WHITE,
			_open_pick.bind(market, "theirs", int(row.get("listing", 0))))


## What you carry that this market takes, and nothing else: items it refuses (the other market's goods, things
## nobody buys, the phone, cash) are left out, not greyed out. The server checks again on market_list.
func _fill_sell(market: String, entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var stock := _stock(market).filter(func(r: Dictionary) -> bool: return String(r["market"]) == market)
	if stock.is_empty():
		if market == LEGAL:
			list.add_child(_dim(ui, hood.t("You carry nothing the Market takes.") if _police_phone()
				else hood.t("You carry nothing the Market takes. Drugs, guns and contraband go on the Black Market (Dark web).")))
		else:
			list.add_child(_dim(ui, hood.t("You carry nothing the Black Market takes: only drugs, guns and contraband sell here. A money printer or crypto miner lists while you hold it in your hands.")))
		return
	for row: Dictionary in stock:
		var id := String(row["id"])
		_add(entry, _glyph(id), ItemDB.display_name(StringName(id)), hood.t("You have %d. Lists here") % int(row["count"]),
			hood.t("LIST"), CHIP_GOOD, _open_item.bind(market, id))


func _fill_item(market: String, entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var id := String(_pick.get(market, ""))
	var held := _held(id)
	if held <= 0 or _market_of(StringName(id)) != market:
		_screen[market] = "sell"
		_fill_sell(market, entry)
		return
	var cap := mini(held, WeedClients.JARS_MAX if StringName(id) == WeedDeals.JAR_ITEM else MAX_COUNT)
	var n := clampi(int(_count.get(market, 1)), 1, cap)
	_count[market] = n
	_cap[market] = cap
	_file_head(phone, list, ItemDB.display_name(StringName(id)))
	list.add_child(phone._make_id_line(hood.t("Market"), hood.t(String(LABEL[market]))))
	list.add_child(phone._make_id_line(hood.t("You have"), str(held)))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	row.add_child(ui.button("-", func() -> void:
		_stop_typing()
		_count[market] = maxi(int(_count[market]) - 1, 1)
		_redraw_market(market)))
	row.add_child(_count_box(market, n, entry.get("page")))
	row.add_child(ui.button("+", func() -> void:
		_stop_typing()
		_count[market] = mini(int(_count[market]) + 1, cap)
		_redraw_market(market)))
	list.add_child(phone._padded(row, 0, 8, 0, 4))
	list.add_child(ui.button(hood.t("List %d here") % n, func() -> void:
		_stop_typing()
		_status[market] = hood.t("Listing...")
		net.request("market_list", {"market": market, "item": id, "count": int(_count[market])})
		_redraw_market(market)))
	var secs := int((_state[market] as Dictionary).get("listing_secs", 600))
	list.add_child(_note(phone, hood.t("Up for %d min while it stays with you: in your pockets, or a printer or miner in your hands or close by (your van parked near counts). Players who want it get your number by text: meet and trade in person. NPC buyers call with offers while NPC calls are ON.") % (secs / 60)))


## The count box on the item screen: the count, or the digits being typed with a "_" caret. A tap starts typing.
func _count_box(market: String, n: int, page: Variant) -> Control:
	var typing: bool = _typing == market and _keys_for_me()
	var field := LineEdit.new()
	field.editable = false
	field.focus_mode = Control.FOCUS_NONE
	field.selecting_enabled = false
	field.context_menu_enabled = false
	field.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.custom_minimum_size = Vector2(72, 40)
	field.add_theme_font_override("font", UIThemeClassic.font_body())
	field.add_theme_font_size_override("font_size", 22)
	field.add_theme_color_override("font_color", PhoneWindow.FG)
	field.add_theme_color_override("font_uneditable_color", PhoneWindow.FG)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.border_color = PhoneWindow.OUTLINE if typing else PhoneWindow.DIM
	box.set_border_width_all(1)
	field.add_theme_stylebox_override("normal", box)
	field.add_theme_stylebox_override("read_only", box)
	field.text = (_typed + "_") if typing else "%d" % n
	field.tooltip_text = hood.t("Tap and type a number")
	var on_page: Control = page if page is Control and is_instance_valid(page) else null
	field.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_start_typing(market, on_page)
			field.accept_event())
	return field


func _keys():
	return Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null


func _keys_for_me() -> bool:
	var keys = _keys()
	return keys != null and is_instance_valid(keys) and bool(keys.typing_for(self))


func _start_typing(market: String, page: Control) -> void:
	var keys = _keys()
	if keys == null or not is_instance_valid(keys):
		_status[market] = hood.t("Typing isn't available: the HOOD RP client is incomplete.")
		_redraw_market(market)
		return
	if not keys.stopped.is_connected(_on_keys_stopped):
		keys.stopped.connect(_on_keys_stopped)
	_typing = market
	_typed = ""
	keys.begin(self, _count_key, page)
	_redraw_market(market)


func _stop_typing() -> void:
	var keys = _keys()
	if keys != null and is_instance_valid(keys):
		keys.end(self)   # nothing if someone else is typing


func _on_keys_stopped(who: Object) -> void:
	if who != self:
		return
	var market := _typing
	_typing = ""
	_typed = ""
	if market != "":
		_redraw_market(market)


## One key on the count box: Enter or Esc stops, digits edit (anything else is dropped); the count follows each key,
## held between 1 and the screen's cap.
func _count_key(event: InputEventKey) -> void:
	var keys = _keys()
	var market := _typing
	if market == "" or String(_screen.get(market, "")) != "item" or keys == null or not is_instance_valid(keys):
		_stop_typing()
		return
	if event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
		_stop_typing()
		return
	var typed: String = keys.edit(_typed, event, 3)
	var digits := ""
	for ch: String in typed:
		if ch >= "0" and ch <= "9":
			digits += ch
	_typed = digits
	if digits != "":
		_count[market] = clampi(digits.to_int(), 1, maxi(int(_cap.get(market, 1)), 1))
	_redraw_market(market)


func _fill_mine(market: String, entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var row := _row(market, "mine", int(_pick.get(market, 0)))
	if row.is_empty():
		_screen[market] = "front"
		_fill_front(market, entry)
		return
	var id := int(row.get("listing", 0))
	_file_head(phone, list, String(row.get("name", "")))
	list.add_child(phone._make_id_line(hood.t("Market"), hood.t(String(LABEL[market]))))
	list.add_child(phone._make_id_line(hood.t("Count"), str(int(row.get("count", 0)))))
	list.add_child(phone._make_id_line(hood.t("Up for"), _clock(_left(market, row))))
	list.add_child(phone._make_id_line(hood.t("Players who asked"), str(int(row.get("wanted", 0)))))
	list.add_child(ui.button(hood.t("Renew"), func() -> void:
		net.request("market_renew", {"market": market, "listing": id})))
	var key := "%s|down" % market
	list.add_child(ui.button(hood.t("Tap again: take it down") if _confirm == key else hood.t("Take it down"),
		func() -> void:
			if _confirm == key:
				_confirm = ""
				net.request("market_unlist", {"market": market, "listing": id})
				_go(market, "front")
			else:
				_confirm = key
				_redraw_market(market)))
	list.add_child(_note(phone, hood.t("Players who asked are in your texts. If the goods leave you the listing comes down.")))


func _fill_theirs(market: String, entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var s: Dictionary = _state[market]
	var row := _row(market, "board", int(_pick.get(market, 0)))
	if row.is_empty():
		_status[market] = hood.t("That listing came down.")
		_screen[market] = "front"
		_fill_front(market, entry)
		return
	var id := int(row.get("listing", 0))
	_file_head(phone, list, String(row.get("name", "")))
	list.add_child(phone._make_id_line(hood.t("Market"), hood.t(String(LABEL[market]))))
	list.add_child(phone._make_id_line(hood.t("Count"), str(int(row.get("count", 0)))))
	list.add_child(phone._make_id_line(hood.t("Seller"), String(row.get("seller", ""))))
	var lo := int(row.get("lo", 0))
	var hi := int(row.get("hi", 0))
	list.add_child(phone._make_id_line(hood.t("NPCs pay, each"), "$%d" % lo if lo == hi else "$%d-%d" % [lo, hi]))
	list.add_child(phone._make_id_line(hood.t("Up for"), _clock(_left(market, row))))
	var texts = _texts()
	if not bool(s.get("texts", false)):
		list.add_child(_note(phone, hood.t("Player deals go by text, and texts are off on this server.")))
	elif bool(row.get("asked", false)):
		var number := String(_numbers.get(id, ""))
		if texts != null and number != "":
			list.add_child(ui.button(hood.t("Text the seller"), func() -> void:
				_came_from(market, true)
				texts.open_thread(ui.phone, number)))
		elif texts != null:
			list.add_child(ui.button(hood.t("Open my texts"), func() -> void:
				_came_from(market, false)
				texts.open_inbox(ui.phone)))
		list.add_child(_note(phone, hood.t("You asked. The seller has your number: agree on a place and trade in person.")))
	else:
		list.add_child(ui.button(hood.t("I want it"), func() -> void:
			_status[market] = hood.t("Getting in touch...")
			net.request("market_want", {"market": market, "listing": id})
			_redraw_market(market)))
		list.add_child(_note(phone, hood.t("You swap phone numbers by text. Meet up and trade in person: nothing is paid through the phone.")))


## As the vanilla Messages caller's file (phone_window.gd `_make_dossier`).
func _fill_offer(market: String, entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var offer := _offer(market)
	var left := _left(market, offer)
	if offer.is_empty() or left <= 0:
		_screen[market] = "front"
		_fill_front(market, entry)
		return
	var count := int(offer.get("count", 1))
	var price := int(offer.get("price", 0))
	_file_head(phone, list, String(offer.get("contact", "")))
	list.add_child(phone._make_id_line(hood.t("Wants"), "%d x %s" % [count, String(offer.get("item_name", ""))]))
	var price_l: Label = phone._mono_label("$%d" % price, 22, CHIP_GOOD)
	price_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(phone._padded(price_l, 0, 8, 0, 0))
	var per: Label = phone._mono_label(hood.t("$%d each, cash on hand-over") % roundi(float(price) / maxi(count, 1)),
		11, PhoneWindow.DIM)
	per.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(per)
	list.add_child(phone._make_id_line(hood.t("Hangs up in"), "%d s" % left))
	list.add_child(ui.button(hood.t("Accept: meet at a door"), _answer.bind(market, true)))
	list.add_child(ui.button(hood.t("Decline"), func() -> void:
		_answer(market, false)
		_go(market, "front")))
	var secs := int((_state[market] as Dictionary).get("deliver_secs", 240))
	list.add_child(_note(phone, hood.t("Accept and it becomes a job in your phone's Jobs. Take the goods to the marked door within %d min and press F: you're paid on hand-over.") % maxi(secs / 60, 1)))


func _fill_deal(market: String, entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var deal := _deal(market)
	if deal.is_empty():
		_screen[market] = "front"
		_fill_front(market, entry)
		return
	var pickup := bool(deal.get("pickup", false))
	_file_head(phone, list, String(deal.get("contact", "")))
	list.add_child(phone._make_id_line(hood.t("Collect") if pickup else hood.t("Bring"), "%d x %s" % [
		int(deal.get("count", 0)), String(deal.get("item_name", ""))]))
	list.add_child(phone._make_id_line(hood.t("You pay, cash") if pickup else hood.t("Pays"),
		"$%d" % int(deal.get("price", 0))))
	list.add_child(phone._make_id_line(hood.t("Time left"), _clock(_left(market, deal))))
	var key := "%s|drop" % market
	list.add_child(ui.button(hood.t("Tap again: call it off") if _confirm == key else hood.t("Call it off"),
		func() -> void:
			if _confirm == key:
				_confirm = ""
				net.request("market_drop_cancel", {"market": market})
			else:
				_confirm = key
				_redraw_market(market)))
	if pickup:
		list.add_child(_note(phone, hood.t("The pickup is in your phone's Jobs. Follow the yellow marker to the door, on foot with the cash on you, and press F: you pay there and take the goods. Nothing is paid until then; if you don't make it, the listing goes back up.")))
	else:
		list.add_child(_note(phone, hood.t("The drop-off is in your phone's Jobs. Follow the yellow marker to the door, on foot with the goods on you, and press F to hand them over. You're paid there.")))


## A listing For sale by locals: what it is, the price, and Buy (a pickup job; the cash goes at the door).
func _fill_local(market: String, entry: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var s: Dictionary = _state[market]
	var row := _row(market, "locals", int(_pick.get(market, 0)), "local")
	if row.is_empty():
		_status[market] = hood.t("That listing is gone: someone bought it.")
		_screen[market] = "front"
		_fill_front(market, entry)
		return
	var id := int(row.get("local", 0))
	var price := int(row.get("price", 0))
	_file_head(phone, list, String(row.get("name", "")))
	list.add_child(phone._make_id_line(hood.t("Market"), hood.t(String(LABEL[market]))))
	list.add_child(phone._make_id_line(hood.t("Count"), str(int(row.get("count", 0)))))
	list.add_child(phone._make_id_line(hood.t("Seller"), String(row.get("seller", ""))))
	var price_l: Label = phone._mono_label("$%d" % price, 22, CHIP_RANGE)
	price_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(phone._padded(price_l, 0, 8, 0, 0))
	list.add_child(phone._make_id_line(hood.t("Up for"), _span(_left(market, row))))
	var busy: bool = not _deal(market).is_empty() or not _offer(market).is_empty() \
		or String(s.get("busy", "")) != ""
	if busy:
		list.add_child(_note(phone, hood.t("Finish your call, drop-off or pickup first.")))
	else:
		list.add_child(ui.button(hood.t("Buy: meet at a door"), func() -> void:
			_status[market] = hood.t("Agreeing on a place...")
			net.request("market_local_buy", {"market": market, "local": id})
			_redraw_market(market)))
	var secs := int(s.get("pickup_secs", 300))
	list.add_child(_note(phone, hood.t("Only locals sell this. Nothing is paid now: it becomes a job in your phone's Jobs. Go to the marked door within %d min with $%d cash on you and press F to pay and take it. Once you buy, it's gone for everyone; if you don't make it, nothing is lost and it goes back up.") % [maxi(secs / 60, 1), price]))


# ------------------------------------------------------------------ actions

func _go(market: String, screen: String) -> void:
	_screen[market] = screen
	_status[market] = ""
	_confirm = ""
	if screen == "front" or screen == "sell":
		net.request("market_open", {"market": market})
	_redraw_market(market)


func _open_pick(market: String, screen: String, id: int) -> void:
	_pick[market] = id
	_go(market, screen)


func _open_item(market: String, id: String) -> void:
	_pick[market] = id
	_count[market] = 1
	_go(market, "item")


func _answer(market: String, accept: bool) -> void:
	var offer := _offer(market)
	if offer.is_empty():
		return
	net.request("market_answer", {"market": market, "offer": int(offer.get("offer", 0)), "accept": accept})
	if accept:
		_status[market] = hood.t("Agreeing on a place...")
		_redraw_market(market)


# ------------------------------------------------------------------ data

func _offer(market: String) -> Dictionary:
	var v: Variant = (_state.get(market, {}) as Dictionary).get("offer", {})
	return v if v is Dictionary else {}


func _deal(market: String) -> Dictionary:
	var v: Variant = (_state.get(market, {}) as Dictionary).get("deal", {})
	return v if v is Dictionary else {}


## A row of the server's "mine", "board" or "locals" list by its id (`id_key`: "listing", or "local"), or {}.
func _row(market: String, key: String, id: int, id_key := "listing") -> Dictionary:
	for row: Variant in (_state.get(market, {}) as Dictionary).get(key, []):
		if row is Dictionary and int((row as Dictionary).get(id_key, 0)) == id:
			return row
	return {}


## Real seconds left on a row's `left`, counted down since the state came.
func _left(market: String, row: Dictionary) -> int:
	var since := (Time.get_ticks_msec() - int(_at.get(market, 0))) / 1000.0
	return maxi(ceili(float(row.get("left", 0)) - since), 0)


## [{id, count, market, why}] of what the local player carries (paid goods only), sorted: this market's first.
## Carry-only goods (a money printer, a crypto miner, a cash safe) are world props, never in the inventory: the one in
## the player's hands counts (server modules/market.gd goods_count does the same).
## `market` is "" for what no market takes (the phone, cash, things nobody buys); _fill_sell shows only one market's.
func _stock(market: String) -> Array:
	var counts := {}
	var player = UIManager.local_player
	if player == null or player.get(&"inventory") == null:
		return []
	for row: Dictionary in player.inventory.slots:
		if row.is_empty() or not Inventory.unpaid_of(row).is_empty():
			continue
		var id := String(row.get("id", ""))
		if id != "":
			counts[id] = int(counts.get(id, 0)) + int(row.get("count", 0))
	var carry: Variant = player.get(&"carry")
	if carry is Object and is_instance_valid(carry):
		var holding: Variant = (carry as Object).get(&"holding")
		if is_instance_valid(holding) and holding is ItemPickup:
			var pickup: ItemPickup = holding
			if not pickup.is_hand_proxy() and pickup.unpaid == "" and pickup.item_id != &"":
				var held := String(pickup.item_id)
				counts[held] = int(counts.get(held, 0)) + maxi(pickup.count, 1)
	var out: Array = []
	for id: String in counts:
		var sort := _classify(StringName(id))
		out.append({"id": id, "count": int(counts[id]), "market": sort["market"], "why": sort["why"]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := 0 if String(a["market"]) == market else (1 if String(a["market"]) != "" else 2)
		var rb := 0 if String(b["market"]) == market else (1 if String(b["market"]) != "" else 2)
		if ra != rb:
			return ra < rb
		return String(a["id"]) < String(b["id"]))
	return out


func _held(id: String) -> int:
	for row: Dictionary in _stock(LEGAL):
		if String(row["id"]) == id:
			return int(row["count"])
	return 0


func _market_of(id: StringName) -> String:
	return String(_classify(id)["market"])


## The server's rule (modules/market.gd `classify`), short reasons. {market: "legal" | "black" | "", why}.
func _classify(id: StringName) -> Dictionary:
	var item = ItemDB.get_item(id)
	if item == null or GameState.is_cash(item.id) or NOT_SOLD.has(String(item.id)):
		return {"market": "", "why": "Not for sale"}
	var sid := String(item.id)
	var jar := StringName(sid) == WeedDeals.JAR_ITEM
	var why := ""
	if DRUGS.has(sid) or jar:
		why = "Drugs are illegal"
	elif item.is_gun():
		why = "Guns are illegal"
	elif ItemDB.is_contraband(item.id):
		if bool(item.illegal):
			why = "Marked illegal: police take it"
		elif ItemDB.is_ammo(item.id):
			why = "Ammo for illegal guns"
		else:
			why = "Contraband: police take it"
	if why != "":
		if int(item.sell_value) <= 0 and not jar:
			return {"market": "", "why": "Nobody pays for this"}
		return {"market": BLACK, "why": why}
	if not Npc.pawn_buys(item):
		return {"market": "", "why": "Nobody buys this"}
	return {"market": LEGAL, "why": ""}


# ------------------------------------------------------------------ helpers

func _add(entry: Dictionary, glyph: StringName, title: String, sub: String, chip: String, colour: Color,
		on_press: Callable) -> void:
	(entry["list"] as VBoxContainer).add_child(_Row.make(entry["ui"], glyph, title, sub, chip, colour, on_press))


func _glyph(id: String) -> StringName:
	return &"leaf" if DRUGS.has(id) or StringName(id) == WeedDeals.JAR_ITEM else &"bag"


## Before opening Texts from a market screen: Back there comes back to this market, in the app that shows it
## (phone_layout.gd came_from). `first`: one conversation opened from here, so Back returns here at once.
func _came_from(market: String, first: bool) -> void:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout == null or not layout.has_method(&"came_from"):
		return
	var host := String(HOST.get(market, ""))
	if host == "":
		return
	var reopen: Callable = _reopen.get(market, Callable())
	layout.call(&"came_from", host, "hood_rp_texts", reopen, first)


## The texts app (views/texts.gd), or null.
func _texts():
	if not net.feature_on("messages") or not Engine.has_meta(&"hood_rp_texts"):
		return null
	var texts = Engine.get_meta(&"hood_rp_texts")
	return texts if is_instance_valid(texts) else null


## "2:05" from real seconds.
static func _clock(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]


## "2 h 05 min", "45 min" or "2:05" (under 10 minutes) from real seconds: for the locals' long timers.
static func _span(seconds: int) -> String:
	if seconds < 600:
		return _clock(seconds)
	var minutes := seconds / 60
	if minutes < 60:
		return "%d min" % minutes
	return "%d h %02d min" % [minutes / 60, minutes % 60]


func _file_head(phone, list: VBoxContainer, text: String) -> void:
	var name_l: Label = phone._mono_label(text.to_upper(), 16, PhoneWindow.FG)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	list.add_child(name_l)
	var rule := ColorRect.new()
	rule.color = PhoneWindow.OUTLINE
	rule.custom_minimum_size = Vector2(0, 1)
	list.add_child(rule)


## A section line in the list, dim capitals.
func _head(ui, text: String) -> Control:
	var l: Label = ui.phone._mono_label(text.to_upper(), 12, PhoneWindow.DIM)
	return ui.phone._padded(l, 10, 10, 10, 2)


func _dim(ui, text: String) -> Control:
	var l: Label = ui.phone._mono_label(text, 14, PhoneWindow.DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return ui.phone._padded(l, 4, 8, 4, 4)


func _note(phone, text: String) -> Control:
	var l: Label = phone._mono_label(text, 11, PhoneWindow.DIM)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return phone._padded(l, 4, 6, 4, 4)
