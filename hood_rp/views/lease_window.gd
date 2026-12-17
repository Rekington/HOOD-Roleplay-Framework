extends Node
## Leases app on the in-game phone (cycles 4 to 6; on the phone kit since J55, docs/phone_kit.md). Its screens (`_mode`):
##   kinds      one button per category: "Your places" (if you hold any), one per kind of place found in the server's
##              listings (flats, garages, and any kind added later) with how many are free and the price range, and
##              "Businesses" (the city's shops) once the server has listed them
##   places     the places of one kind: free ones show their price per day, green if your pocket cash covers it and red
##              if not; yours show the time left; places someone else leases say Taken and can't be opened
##   place      one place: Lease or Renew one day at a time (the server takes one payment per 3 s), or 3 or 7 days for
##              less when the server offers it (J31, feature lease_deals), and Lock / Unlock
##   setup      a place you lease (J71, feature lease_setups): Save setup and Load setup. The server remembers what is
##              placed there (lease_setup {op: "save"}) and rebuilds it from your vaults for a price (op "load"); the
##              screen asks lease_setup {op: "info"} and shows what was saved, the price and what your vaults are missing
##   shops      the city's businesses by what they are (SHOP_KINDS); they can't be leased yet, and it says so
##   shop_list  the shops of one kind with their area; a tap marks one on your map
## The phone's back button steps back through these screens (loader api/phone.gd `on_back`).
##
## Requests: `lease` / `renew` {property_id, days} and `door_lock` {property_id, locked}. The server checks
## everything and answers `lease_result` {ok, reason}. Days are in-game days (12 real minutes each); time left is read
## from the game clock the server syncs (game_state.gd `clock()`).
## Shared tables read: `listings`, `leases`, `city_shops` (server modules/leases.gd).
##
## Nothing here names a property: categories come from each listing's `kind`, so new places or kinds the server
## lists appear without changes here. Unknown kinds get their kind as the name.

const APP_ID := "hood_rp_leases"
const MOD := "hood_rp"
## One payment buys one in-game day, or 3 or 7 where the server offers deals (J31, `deals` in a listing); the server
## refuses a second payment within PAY_GAP real seconds.
const PAY_GAP := 3.0
## A lease runs at most this many days ahead (server modules/leases.gd MAX_DAYS).
const MAX_DAYS := 28
## How often the open app looks for something new to show, so time left counts down (real seconds).
const REDRAW_EVERY := 1.0
## Known kinds of places, and of shops. Anything else falls back to the kind itself, or "Other".
const KINDS := {"flat": "Housing", "garage": "Garages"}
const SHOP_KINDS := {"food": "Food and drink", "clothes": "Clothes", "home": "Home and hardware", "fuel": "Fuel",
	"services": "Services"}
## Taxi yellow for a category's price range, pay green for a price your cash covers, red for one it doesn't, white for
## your own.
const CHIP_RANGE := Color(0.98, 0.80, 0.16)
const CHIP_AFFORD := Color(0.36, 0.86, 0.46)
const CHIP_SHORT := Color(0.86, 0.33, 0.30)
const CHIP_MINE := Color(0.93, 0.92, 0.86)
const MINE := "_mine"   # the category key for "Your places"

var _Row: GDScript       # the phone kit (phone_row.gd)
var _Draw: GDScript      # vehicles.gd, for its refill: only a row that changed is made new

var hood
var net: Node
var _pages: Array[Dictionary] = []   # one per built phone: {page, list, head, screen}
var _icons: Array = []               # the app's buttons on built phones
var _status := ""
var _mode := "kinds"                 # the header lists them
var _kind := ""                      # the category shown in "places"
var _pid := ""                       # the place shown in "place" and "setup"
var _shops_of := ""                  # the kind of shop shown in "shop_list"
var _redraw_left := 0.0
var _pay_ready_ms := 0               # Time.get_ticks_msec() when the next payment may be sent
var _setup := {}                     # the last lease_setup_state (J71), for _setup_pid
var _setup_pid := ""
var _setup_asked_ms := -100000


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	_Draw = load((get_script() as Script).resource_path.get_base_dir().path_join("vehicles.gd"))
	var added: bool = hood.phone.add_app({
		"id": APP_ID,
		"label": "Leases",
		"glyph": &"house",
		"build": _build,
		"on_open": _on_open,
		"on_back": _on_back,
	}, MOD)
	if not added:
		hood.log_info("the phone can't take apps in this game version: no Leases app", MOD)
		return
	hood.phone.on_built(_on_phone_built)
	net.active_changed.connect(_on_active_changed)
	net.shared_changed.connect(_on_shared_changed)
	net.on("lease_result", _on_result)
	net.on("lease_setup_state", _on_setup_state)
	net.on("lease_setup_result", _on_setup_result)
	_add_to_search.call_deferred()   # views/phone_search.gd loads after this view


func _process(delta: float) -> void:
	_redraw_left -= delta
	if _redraw_left > 0.0:
		return
	_redraw_left = REDRAW_EVERY
	for entry: Dictionary in _pages:
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			_fill(entry)


# ------------------------------------------------------------------ phone hooks

func _build(page: VBoxContainer, ui) -> void:
	var head: Control = _Row.header(hood.t("Leases"))
	page.add_child(head)
	var list: VBoxContainer = _Row.column(_Row.list(ui, page))
	var entry := {"page": page, "list": list, "head": head, "screen": ""}
	_pages.append(entry)
	_fill(entry)


func _on_open(_page: Control, _phone) -> void:
	_status = ""
	_mode = "kinds"
	_refresh()


## Back steps out one screen; on the first screen the phone goes back to its menu.
func _on_back(_page: Control, _phone) -> bool:
	match _mode:
		"setup":
			_mode = "place"
		"place":
			_mode = "places" if _kind != "" else "kinds"
		"shop_list":
			_mode = "shops"
		"places", "shops":
			_mode = "kinds"
		_:
			return false
	_status = ""
	_refresh()
	return true


## The phone builds its app grid once; show or hide our icon there as RP turns on and off. With phone_layout.gd
## loaded its `_apply` owns every icon (ours is in its RP_APPS: shown exactly while RP is on, and hidden under the
## police-on-duty restriction, on every rebuild), so we leave the icon alone; setting it here could undo that
## restriction. Only without the layout do we look the icon up by its "App_<id>" name and show it ourselves.
func _on_phone_built(phone, _root: Control) -> void:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout != null and is_instance_valid(layout) and layout.has_method(&"icon_of"):
		return
	var grid: Node = phone.get(&"_apps_box")
	var icon: Node = grid.get_node_or_null(NodePath("App_" + APP_ID)) if grid != null else null
	if icon is CanvasItem:
		_icons.append(icon)
		(icon as CanvasItem).visible = net.active


func _on_active_changed(_on: bool) -> void:
	_icons = _icons.filter(func(icon) -> bool: return is_instance_valid(icon))
	for icon: CanvasItem in _icons:
		icon.visible = net.active
	_status = ""
	_mode = "kinds"
	_refresh()


func _on_shared_changed(key: String, _value: Variant) -> void:
	if key == "leases" or key == "listings" or key == "city_shops" or key == "features":
		_refresh()


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var ok := bool((data as Dictionary).get("ok", false))
	_status = String((data as Dictionary).get("reason", ""))
	hood.ui.toast(_status, 1 if ok else 2)   # 1 good, 2 warn
	_refresh()


# ------------------------------------------------------------------ drawing

func _refresh() -> void:
	_pages = _pages.filter(func(entry: Dictionary) -> bool: return is_instance_valid(entry["page"]))
	for entry: Dictionary in _pages:
		_fill(entry)


func _fill(entry: Dictionary) -> void:
	var rows := _rows()   # first: a place that is gone puts the mode back
	var list: VBoxContainer = entry["list"]
	_Draw.refill(list, rows)
	_Row.set_header(entry["head"], _title())
	var screen := "%s/%s/%s/%s" % [_mode, _kind, _pid, _shops_of]
	if screen != String(entry["screen"]):
		entry["screen"] = screen
		var scroll := list.get_parent().get_parent() as ScrollContainer
		if scroll != null:
			scroll.scroll_vertical = 0


func _title() -> String:
	match _mode:
		"places":
			return _kind_name(_kind)
		"place":
			return String((_listings().get(_pid, {}) as Dictionary).get("name", hood.t("Leases")))
		"setup":
			return hood.t("Setup")
		"shops":
			return hood.t("Businesses")
		"shop_list":
			return _shop_kind_name(_shops_of)
	return hood.t("Leases")


## The rows of the screen that shows.
func _rows() -> Array:
	if not net.active:
		return [_Row.para(hood.t("Leases work on HOOD RP servers only."))]
	var listings := _listings()
	if (_mode == "place" or _mode == "setup") and not listings.has(_pid):
		_mode = "kinds"
	if _mode == "setup" and not (net.is_mine(_holder(_pid)) and net.feature_on("lease_setups")):
		_mode = "place"   # the lease ended while its setup was open
	var out: Array = []
	if _status != "":
		out.append(_Row.para(_status, CHIP_RANGE))
	match _mode:
		"places":
			out.append_array(_fill_places(listings))
		"place":
			out.append_array(_fill_place(listings))
		"setup":
			out.append_array(_fill_setup())
		"shops":
			out.append_array(_fill_shops())
		"shop_list":
			out.append_array(_fill_shop_list())
		_:
			out.append_array(_fill_kinds(listings))
	return out


## Screen 1: one button per category: yours if any, each kind of place with how many are free and its price range, and
## the city's businesses.
func _fill_kinds(listings: Dictionary) -> Array:
	var out: Array = []
	var entries: Array = []
	var mine := _mine_ids(listings)
	if not mine.is_empty():   # your cars are in the Vehicles app (its own icon since J3)
		var soonest := -1
		for pid: String in mine:
			var left := _left(pid)
			soonest = left if soonest < 0 else mini(soonest, left)
		out.append(_Row.row(hood.t("Next lease ends in"), _short_time(soonest)))
		entries.append({"id": "Mine", "title": _kind_name(MINE), "press": _open_kind.bind(MINE),
			"parts": [[hood.t("%d leased") % mine.size(), CHIP_MINE]]})
	var kinds := _kinds(listings)
	for kind: String in kinds:
		var k: Dictionary = kinds[kind]
		var low := _money(int(k["lo"]))
		entries.append({"id": "Kind_" + kind, "title": _kind_name(kind), "press": _open_kind.bind(kind), "parts": [
			[hood.t("%d free") % int(k["free"]), CHIP_AFFORD if int(k["free"]) > 0 else PhoneWindow.DIM],
			[low if int(k["lo"]) == int(k["hi"]) else "%s-%d" % [low, int(k["hi"])], CHIP_RANGE]]})
	var shops := _shops()
	if not shops.is_empty():
		entries.append({"id": "Businesses", "title": hood.t("Businesses"), "press": _open_shops,
			"parts": [[str(shops.size()), CHIP_MINE]]})
	if kinds.is_empty():
		out.append(_Row.para(hood.t("No places to lease on this server.")))
	else:
		out.append(_Row.para(hood.t("Prices are per in-game day, paid up front.")))
	if not entries.is_empty():
		out.append(_Row.grid(entries, {"columns": 2}))
	return out


## Every kind of place the server lists, the cheapest first: kind -> {free, lo, hi}.
func _kinds(listings: Dictionary) -> Dictionary:
	var kinds := {}
	for pid: String in listings:
		var row: Dictionary = listings[pid]
		var kind := String(row.get("kind", ""))
		var price := int(row.get("price_per_day", 0))
		var k: Dictionary = kinds.get(kind, {"free": 0, "lo": price, "hi": price})
		if _holder(pid) == "":
			k["free"] = int(k["free"]) + 1
		k["lo"] = mini(int(k["lo"]), price)
		k["hi"] = maxi(int(k["hi"]), price)
		kinds[kind] = k
	var order: Array = kinds.keys()
	order.sort_custom(func(a, b) -> bool: return int(kinds[a]["lo"]) < int(kinds[b]["lo"]))
	var out := {}
	for kind: String in order:
		out[kind] = kinds[kind]
	return out


## Screen 2: the places of one kind (or yours), cheapest first: the price or your time left on the right, the area (and
## what you are short) under the name. Someone else's says Taken and doesn't open.
func _fill_places(listings: Dictionary) -> Array:
	var out: Array = []
	var ids: Array = _mine_ids(listings) if _kind == MINE else \
		listings.keys().filter(func(pid) -> bool: return String((listings[pid] as Dictionary).get("kind", "")) == _kind)
	ids.sort_custom(func(a, b) -> bool:
		return int((listings[a] as Dictionary).get("price_per_day", 0)) < int((listings[b] as Dictionary).get("price_per_day", 0)))
	for pid: String in ids:
		var row: Dictionary = listings[pid]
		var name := String(row.get("name", pid))
		var price := int(row.get("price_per_day", 0))
		var holder := _holder(pid)
		var under := PackedStringArray()
		if String(row.get("area", "")) != "":
			under.append(String(row["area"]))
		if holder == "":
			var cash := _cash()
			if cash < price:
				under.append(hood.t("you need %s more") % _money(price - cash))
			out.append(_Row.row(name, hood.t("%s/day") % _money(price), CHIP_AFFORD if cash >= price else CHIP_SHORT,
				_open_place.bind(pid), ", ".join(under)))
		elif net.is_mine(holder):
			under.append(_door_text(pid))
			out.append(_Row.row(name, _short_time(_left(pid)), CHIP_MINE, _open_place.bind(pid), ", ".join(under)))
		else:
			out.append(_Row.row(name, hood.t("Taken"), PhoneWindow.DIM, Callable(), ", ".join(under)))
	if ids.is_empty():
		out.append(_Row.para(hood.t("Nothing here.")))
	return out


## Screen 3: one place: what you can do on top (doors and renewing, or leasing it), then the facts.
func _fill_place(listings: Dictionary) -> Array:
	var out: Array = []
	var row: Dictionary = listings[_pid]
	var price := int(row.get("price_per_day", 0))
	var holder := _holder(_pid)
	var mine: bool = holder != "" and net.is_mine(holder)
	var pay_colour := CHIP_AFFORD if _cash() >= price else CHIP_SHORT
	if holder == "" or mine:
		var buttons: Array = []
		if mine:
			var locked := bool(_lease(_pid).get("locked", true))
			buttons.append({"id": "Doors", "title": hood.t("Unlock doors") if locked else hood.t("Lock doors"),
				"press": _lock.bind(_pid, not locked)})
		var deals := _deals(row)
		for deal: Dictionary in deals:
			buttons.append(_pay_button(deal, mine))
		out.append(_Row.grid(buttons, {"columns": 2 if mine or deals.size() < 3 else 3}))
	else:
		out.append(_Row.para(hood.t("Someone else leases this.")))
	if mine:
		out.append(_Row.row(hood.t("Ends in"), _duration(_left(_pid))))
		out.append(_Row.row(hood.t("Door"), _door_text(_pid)))
		if net.feature_on("lease_setups"):
			out.append(_Row.row(hood.t("Saved setup"), _setup_text(), CHIP_MINE, _open_setup))
	out.append(_Row.row(hood.t("Type"), _kind_name(String(row.get("kind", "")))))
	if String(row.get("area", "")) != "":
		out.append(_Row.row(hood.t("Area"), String(row["area"])))
	out.append(_Row.row(hood.t("Price a day"), _money(price), pay_colour))
	out.append(_Row.row(hood.t("Your cash"), _money(_cash())))
	if holder == "" or mine:
		out.append(_Row.para(hood.t("A day is 12 real minutes. Pay again to add more days, up to 28."), PhoneWindow.DIM))
	return out


## What can be paid for at this place: [{days, off, price}] from the server (J31, feature lease_deals), else one day.
func _deals(row: Dictionary) -> Array:
	var out: Array = []
	var sent: Variant = row.get("deals")
	if sent is Array and net.feature_on("lease_deals"):
		for deal: Variant in sent:
			if deal is Dictionary and int((deal as Dictionary).get("days", 0)) > 0:
				out.append(deal)
	if out.is_empty():
		out.append({"days": 1, "off": 0, "price": int(row.get("price_per_day", 0))})
	return out


## One way to pay: the days, the whole price (green if your cash covers it) and the percent off. A renewal that would run
## past MAX_DAYS can't be pressed when the server offers several.
func _pay_button(deal: Dictionary, mine: bool) -> Dictionary:
	var days := int(deal.get("days", 1))
	var price := int(deal.get("price", 0))
	var off := int(deal.get("off", 0))
	var title: String = hood.t("Renew 1 day") if mine else hood.t("Lease 1 day")
	if days > 1:
		title = (hood.t("Renew %d days") if mine else hood.t("Lease %d days")) % days
	var wait := _pay_wait()
	if wait > 0:
		title = hood.t("Wait %d s") % wait
	var full := mine and days > 1 and _left(_pid) + days * 86400 > MAX_DAYS * 86400
	var parts: Array = [[_money(price), PhoneWindow.DIM if full else (CHIP_AFFORD if _cash() >= price else CHIP_SHORT)]]
	if off > 0:
		parts.append(["-%d%%" % off, PhoneWindow.DIM if full else CHIP_RANGE])
	return {"id": "Pay" if days == 1 else "Pay%d" % days, "title": title, "disabled": full, "parts": parts,
		"press": _ask.bind("renew" if mine else "lease", _pid, days)}


## J71: what the server has saved for the open place, for its row ("..." until it answers).
func _setup_text() -> String:
	if _setup_pid != _pid:
		_ask_setup()
		return "..."
	return hood.t("%d items") % int(_setup.get("items", 0)) if bool(_setup.get("saved", false)) else hood.t("None")


## J71, the screen of a place's setup: save it or load it, what was saved, the price and what the vaults lack. The
## server checks it all again.
func _fill_setup() -> Array:
	if _setup_pid != _pid:
		_ask_setup()
		return [_Row.para(hood.t("Loading..."))]
	var saved := bool(_setup.get("saved", false))
	var buttons: Array = [{"id": "Save", "title": hood.t("Save setup"), "press": _setup_op.bind("save")}]
	if saved:
		var price := int(_setup.get("price", 0))
		buttons.append({"id": "Load", "title": hood.t("Load setup"), "press": _setup_op.bind("load"),
			"parts": [[_money(price), CHIP_AFFORD if _cash() >= price else CHIP_SHORT]] if price > 0 else []})
	var out: Array = [_Row.grid(buttons, {"columns": 2})]
	if not saved:
		out.append(_Row.para(hood.t("Nothing saved yet. Saving remembers what stands here now.")))
		return out
	out.append(_Row.row(hood.t("Saved"), hood.t("%d items") % int(_setup.get("items", 0))))
	out.append(_Row.row(hood.t("In place"), str(int(_setup.get("standing", 0)))))
	out.append(_Row.row(hood.t("In your vaults"), str(int(_setup.get("have", 0)))))
	var missing: Array = _setup.get("missing", []) if _setup.get("missing") is Array else []
	var parts := PackedStringArray()
	for row: Variant in missing:
		if row is Dictionary:
			parts.append("%dx %s" % [int(row.get("count", 0)), String(row.get("name", ""))])
	if not parts.is_empty():
		out.append(_Row.row(hood.t("Missing"), ", ".join(parts), CHIP_SHORT))
	out.append(_Row.para(hood.t("Loading takes the items from your vault and stash. Nothing missing is made up."), PhoneWindow.DIM))
	return out


## The city's businesses, by what they are. The server lists them (shared `city_shops`); none can be leased yet.
func _fill_shops() -> Array:
	var shops := _shops()
	var out: Array = [_Row.para(hood.t("The city's shops. Not for lease yet."))]
	var entries: Array = []
	for kind: String in _shop_kinds(shops):
		var count := shops.values().filter(func(s: Dictionary) -> bool: return String(s.get("kind", "")) == kind).size()
		entries.append({"id": "Shops_" + kind, "title": _shop_kind_name(kind), "press": _open_shop_list.bind(kind),
			"parts": [[str(count), CHIP_MINE]]})
	if not entries.is_empty():
		out.append(_Row.grid(entries, {"columns": 2}))
	return out


## The shops of one kind with their area. A tap marks one on the map, as a job's depot does.
func _fill_shop_list() -> Array:
	var shops := _shops()
	var out: Array = []
	for id: String in shops:
		var shop: Dictionary = shops[id]
		if String(shop.get("kind", "")) == _shops_of:
			out.append(_Row.row(String(shop.get("name", id)), hood.t("Map"), CHIP_MINE, _mark_shop.bind(id),
				String(shop.get("area", ""))))
	if out.is_empty():
		out.append(_Row.para(hood.t("Nothing here.")))
	return out



# ------------------------------------------------------------------ actions

func _open_kind(kind: String) -> void:
	_kind = kind
	_mode = "places"
	_status = ""
	_refresh()


func _open_place(pid: String) -> void:
	_pid = pid
	_setup_pid = ""
	_mode = "place"
	_status = ""
	_refresh()


func _open_setup() -> void:
	_mode = "setup"
	_status = ""
	_refresh()


func _open_shops() -> void:
	_mode = "shops"
	_status = ""
	_refresh()


func _open_shop_list(kind: String) -> void:
	_shops_of = kind
	_mode = "shop_list"
	_status = ""
	_refresh()


func _mark_shop(id: String) -> void:
	var shop: Dictionary = _shops().get(id, {})
	var at: Variant = shop.get("at")
	if not at is Array or (at as Array).size() < 3:
		return
	MapWindow.set_marker(Vector3(float(at[0]), float(at[1]), float(at[2])))
	hood.ui.toast(hood.t("%s marked on your map.") % String(shop.get("name", "")), 1)


## The app's screens for the quick search (views/phone_search.gd): the categories there are right now.
func _add_to_search() -> void:
	var search: Variant = Engine.get_meta(&"hood_rp_phone_search") if Engine.has_meta(&"hood_rp_phone_search") else null
	if search is Object and is_instance_valid(search):
		(search as Object).call(&"add_source", "leases", _search_rows)


func _search_rows() -> Array:
	var out: Array = []
	if not net.active:
		return out
	var listings := _listings()
	if not _mine_ids(listings).is_empty():
		out.append({"id": "leases_mine", "title": _kind_name(MINE), "app": APP_ID, "words": "owned renew lock door lease setup",
			"go": _open_on.bind(_open_kind.bind(MINE))})
	for kind: String in _kinds(listings):
		out.append({"id": "leases_" + kind, "title": _kind_name(kind), "app": APP_ID, "words": "lease rent free place " + kind,
			"go": _open_on.bind(_open_kind.bind(kind))})
	if not _shops().is_empty():
		out.append({"id": "leases_businesses", "title": hood.t("Businesses"), "app": APP_ID, "words": "shops stores map",
			"go": _open_on.bind(_open_shops)})
	return out


## `phone` comes first: the search calls it with the phone, the rest is bound.
func _open_on(phone, screen: Callable) -> void:
	var layout: Variant = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout is Object and is_instance_valid(layout):
		(layout as Object).call(&"open_app", phone, APP_ID)
		screen.call()


func _lock(pid: String, locked: bool) -> void:
	_status = hood.t("Asking the landlord...")
	if not net.request("door_lock", {"property_id": pid, "locked": locked}):
		_status = hood.t("Not connected to an RP server.")
	_refresh()


## channel: "lease" or "renew", for this many days. The server checks it all (and the 3 s gap) and answers lease_result.
func _ask(channel: String, pid: String, days := 1) -> void:
	var wait := _pay_wait()
	if wait > 0:
		_status = hood.t("Wait %d s before paying again.") % wait
		_refresh()
		return
	_status = hood.t("Asking the landlord...")
	if net.request(channel, {"property_id": pid, "days": days}):
		_pay_ready_ms = Time.get_ticks_msec() + int(PAY_GAP * 1000.0)
		get_tree().create_timer(PAY_GAP + 0.05).timeout.connect(_refresh)
	else:
		_status = hood.t("Not connected to an RP server.")
	_refresh()


## J71: asks the server what is saved for the open place (at most once a second; the server answers one a second).
func _ask_setup() -> void:
	var now := Time.get_ticks_msec()
	if now - _setup_asked_ms < 1200:
		return
	_setup_asked_ms = now
	net.request("lease_setup", {"op": "info", "property_id": _pid})


func _setup_op(op: String) -> void:
	_status = hood.t("Asking the landlord...")
	if not net.request("lease_setup", {"op": op, "property_id": _pid}):
		_status = hood.t("Not connected to an RP server.")
	_refresh()


func _on_setup_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	_setup = (data as Dictionary).duplicate(true)
	_setup_pid = String(_setup.get("property_id", ""))
	_refresh()


func _on_setup_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var ok := bool((data as Dictionary).get("ok", false))
	_status = String((data as Dictionary).get("text", ""))
	hood.ui.toast(_status, 1 if ok else 2)
	_refresh()


## Whole seconds until the next payment may be sent, 0 if now.
func _pay_wait() -> int:
	return maxi(ceili((_pay_ready_ms - Time.get_ticks_msec()) / 1000.0), 0)


## The local player's pocket cash (game_state.gd `cash_count`, which reads the local player's inventory).
func _cash() -> int:
	return GameState.cash_count()


# ------------------------------------------------------------------ data

func _listings() -> Dictionary:
	var listings: Variant = net.shared("listings", {})
	if not listings is Dictionary:
		return {}
	var out := {}
	for pid: Variant in listings:
		if (listings as Dictionary)[pid] is Dictionary:
			out[String(pid)] = (listings as Dictionary)[pid]
	return out


## The city's shops (shared `city_shops`, server modules/leases.gd): id -> {name, kind, area, at}.
func _shops() -> Dictionary:
	var shops: Variant = net.shared("city_shops", {})
	var out := {}
	if shops is Dictionary:
		for id: Variant in shops:
			if (shops as Dictionary)[id] is Dictionary:
				out[String(id)] = (shops as Dictionary)[id]
	return out


## The kinds of shops there are, in SHOP_KINDS' order, any other kind last.
func _shop_kinds(shops: Dictionary) -> Array:
	var there := {}
	for shop: Dictionary in shops.values():
		there[String(shop.get("kind", ""))] = true
	var out: Array = SHOP_KINDS.keys().filter(func(k: String) -> bool: return there.has(k))
	out.append_array(there.keys().filter(func(k: String) -> bool: return not SHOP_KINDS.has(k)))
	return out


func _shop_kind_name(kind: String) -> String:
	return hood.t(String(SHOP_KINDS.get(kind, "Other")))


func _lease(pid: String) -> Dictionary:
	var leases: Variant = net.shared("leases", {})
	if not leases is Dictionary or not (leases as Dictionary).get(pid) is Dictionary:
		return {}
	return (leases as Dictionary)[pid]


func _holder(pid: String) -> String:
	return String(_lease(pid).get("holder", ""))


func _mine_ids(listings: Dictionary) -> Array:
	return listings.keys().filter(func(pid) -> bool:
		var holder := _holder(String(pid))
		return holder != "" and net.is_mine(holder))


## Game seconds left on a lease.
func _left(pid: String) -> int:
	return maxi(int(_lease(pid).get("ends_at", 0)) - int(GameState.clock() * 86400.0), 0)


func _door_text(pid: String) -> String:
	var lease := _lease(pid)
	return "%s, %s" % [hood.t("open") if bool(lease.get("open", false)) else hood.t("closed"),
		hood.t("locked") if bool(lease.get("locked", true)) else hood.t("unlocked")]


func _kind_name(kind: String) -> String:
	if kind == MINE:
		return hood.t("Your places")
	if KINDS.has(kind):
		return hood.t(String(KINDS[kind]))
	return kind.capitalize() if kind != "" else hood.t("Other")


func _money(amount: int) -> String:
	return "$%d" % amount


## Game seconds -> "1d 23h (24 min)": in-game time, then real minutes.
func _duration(seconds: int) -> String:
	seconds = maxi(seconds, 0)
	var game := ""
	if seconds >= 86400:
		game = "%dd %dh" % [seconds / 86400, (seconds % 86400) / 3600]
	else:
		game = "%dh %dm" % [seconds / 3600, (seconds % 3600) / 60]
	return "%s (%d min)" % [game, ceili(seconds / 120.0 / 60.0)]


## Game seconds -> "7d 23h" or "5h 12m", for a row's value.
func _short_time(seconds: int) -> String:
	seconds = maxi(seconds, 0)
	if seconds >= 86400:
		return "%dd %dh" % [seconds / 86400, (seconds % 86400) / 3600]
	return "%dh %dm" % [seconds / 3600, (seconds % 3600) / 60]
