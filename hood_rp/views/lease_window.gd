extends Node
## Leases app on the in-game phone (cycles 4 to 6, restyled 2026-12-07). Three screens, drawn like the phone's own
## Taxi and Jobs lists (phone_window.gd `_make_taxi_row`, `_make_job_row`): a glyph on the left, a title with a dim
## line under it, and a coloured chip on the right.
##   1. Categories: "Owned" (if you hold any), then one row per kind of place found in the server's listings
##      (flats, garages, and any kind added later), with how many are free and the price range in the taxi yellow.
##   2. Places of one kind: free ones show their price per day, green if your pocket cash covers it and red if not;
##      yours show the time left (white); places someone else leases show TAKEN (grey) and can't be opened.
##   3. One place: Lease or Renew one day at a time (the server takes one payment per 3 s), and Lock / Unlock.
##      On a place you lease (J71, feature lease_setups): SAVE SETUP and LOAD SETUP. The server remembers what is
##      placed there (lease_setup {op: "save"}) and rebuilds it from your vaults for a price (op "load"); the screen
##      asks lease_setup {op: "info"} and shows what was saved, the price and what your vaults are missing.
## The phone's back button steps back through these screens (loader api/phone.gd `on_back`).
##
## Requests: `lease` / `renew` {property_id, days} and `door_lock` {property_id, locked}. The server checks
## everything and answers `lease_result` {ok, reason}. Days are in-game days (12 real minutes each); time left is read
## from the game clock the server syncs (game_state.gd `clock()`).
##
## Nothing here names a property: categories come from each listing's `kind`, so new places or kinds the server
## lists appear without changes here. Unknown kinds get a generic glyph and their kind as the name.

const APP_ID := "hood_rp_leases"
const MOD := "hood_rp"
## One payment buys one in-game day; the server refuses a second payment within PAY_GAP real seconds.
const PAY_GAP := 3.0
## How often the open app redraws, so time left counts down (real seconds).
const REDRAW_EVERY := 2.0
## Known kinds: name and glyph (the phone's own GlyphIcon names). Anything else falls back to KIND_FALLBACK.
const KINDS := {
	"flat": {"name": "Housing", "glyph": &"house"},
	"garage": {"name": "Garages", "glyph": &"garage"},
}
const KIND_FALLBACK_GLYPH := &"buildings"
const MINE_GLYPH := &"key"
## The chips: taxi yellow for a category's price range, pay green for a price your cash covers, red for one it
## doesn't, white for the time left on your own, grey for taken.
const CHIP_RANGE := Color(0.98, 0.80, 0.16)
const CHIP_AFFORD := Color(0.36, 0.86, 0.46)
const CHIP_SHORT := Color(0.86, 0.33, 0.30)
const CHIP_MINE := Color(0.93, 0.92, 0.86)
const CHIP_TAKEN := Color(0.45, 0.45, 0.42)
const MINE := "_mine"   # the category key for "Owned"

## The shared row style (phone_row.gd), next to this file.
var _Row: GDScript

var hood
var net: Node
var _pages: Array[Dictionary] = []   # one per built phone: {page, ui, list, status, title}
var _icons: Array = []               # the app's buttons on built phones
var _status := ""
var _mode := "kinds"                 # "kinds", "places" or "place"
var _kind := ""                      # the category shown in "places"
var _pid := ""                       # the place shown in "place"
var _redraw_left := 0.0
var _pay_ready_ms := 0               # Time.get_ticks_msec() when the next payment may be sent
var _setup := {}                     # the last lease_setup_state (J71), for _setup_pid
var _setup_pid := ""
var _setup_asked_ms := -100000


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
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
	var title: Control = ui.title("LEASES")
	page.add_child(title)
	# the vanilla header: the app name dim, then one white line ("Where to?" in Taxi, "Pick a contact." in Messages)
	var status: Label = ui.phone._mono_label("", 13, PhoneWindow.FG)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(ui.padded(status, 10, 0, 10, 6))
	var list: VBoxContainer = _Row.list(ui, page)
	page.add_child(_Row.back_hint(ui))
	var entry := {"page": page, "ui": ui, "list": list, "status": status, "title": title.get_child(0)}
	_pages.append(entry)
	_fill(entry)


func _on_open(_page: Control, _phone) -> void:
	_status = ""
	_mode = "kinds"
	_refresh()


## Back steps out one screen; on the first screen the phone goes back to its menu.
func _on_back(_page: Control, _phone) -> bool:
	if _mode == "place":
		_mode = "places" if _kind != "" else "kinds"
	elif _mode == "places":
		_mode = "kinds"
	else:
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
	if key == "leases" or key == "listings":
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
	var list: VBoxContainer = entry["list"]
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var status: Label = entry["status"]
	var title: Label = entry["title"]
	title.text = "LEASES"
	if not net.active:
		status.text = hood.t("Leases work on HOOD RP servers only.")
		return
	var listings := _listings()
	if listings.is_empty():
		status.text = hood.t("No places to lease on this server.")
		return
	if _mode == "place" and not listings.has(_pid):
		_mode = "kinds"
	match _mode:
		"places":
			title.text = _kind_name(_kind).to_upper()
			status.text = _status if _status != "" else hood.t("Pick a place.")
			_fill_places(entry, listings)
		"place":
			status.text = _status if _status != "" else hood.t("File.")
			_fill_place(entry, listings)
		_:
			status.text = _status if _status != "" else hood.t("Pick a category.")
			_fill_kinds(entry, listings)


## Screen 1: "Owned" if any, then one row per kind with the free count and the price range.
func _fill_kinds(entry: Dictionary, listings: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var mine := _mine_ids(listings)
	if not mine.is_empty():   # your cars are in the Vehicles app (its own icon since J3)
		list.add_child(_Row.section(ui, hood.t("YOURS"), hood.t("Places you lease.")))
		var soonest := -1
		for pid: String in mine:
			var left := _left(pid)
			soonest = left if soonest < 0 else mini(soonest, left)
		list.add_child(_Row.make(ui, MINE_GLYPH, hood.t("Owned"),
			hood.t("%d leased, next ends in %s") % [mine.size(), _duration(soonest)],
			_short_time(soonest), CHIP_MINE, _open_kind.bind(MINE)))
	var kinds := {}   # kind -> {count, free, lo, hi}
	for pid: String in listings:
		var row: Dictionary = listings[pid]
		var kind := String(row.get("kind", ""))
		var price := int(row.get("price_per_day", 0))
		var k: Dictionary = kinds.get(kind, {"count": 0, "free": 0, "lo": price, "hi": price})
		k["count"] = int(k["count"]) + 1
		if _holder(pid) == "":
			k["free"] = int(k["free"]) + 1
		k["lo"] = mini(int(k["lo"]), price)
		k["hi"] = maxi(int(k["hi"]), price)
		kinds[kind] = k
	var order: Array = kinds.keys()
	order.sort_custom(func(a, b) -> bool: return int(kinds[a]["lo"]) < int(kinds[b]["lo"]))
	if not order.is_empty():
		list.add_child(_Row.section(ui, hood.t("TO LEASE"),
			hood.t("Pick a kind of place. Prices are per in-game day, paid up front.")))
	for kind: String in order:
		var k: Dictionary = kinds[kind]
		var range_text := _money(int(k["lo"])) if int(k["lo"]) == int(k["hi"]) \
			else "%s-%s" % [_money(int(k["lo"])), _money(int(k["hi"]))]
		list.add_child(_Row.make(ui, _kind_glyph(kind), _kind_name(kind),
			hood.t("%d places, %d free, per day") % [int(k["count"]), int(k["free"])],
			range_text, CHIP_RANGE, _open_kind.bind(kind)))


## Screen 2: the places of one kind (or yours), cheapest first.
func _fill_places(entry: Dictionary, listings: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var ids: Array = _mine_ids(listings) if _kind == MINE else \
		listings.keys().filter(func(pid) -> bool: return String((listings[pid] as Dictionary).get("kind", "")) == _kind)
	ids.sort_custom(func(a, b) -> bool:
		return int((listings[a] as Dictionary).get("price_per_day", 0)) < int((listings[b] as Dictionary).get("price_per_day", 0)))
	for pid: String in ids:
		var row: Dictionary = listings[pid]
		var name := String(row.get("name", pid))
		var glyph := _kind_glyph(String(row.get("kind", "")))
		var price := int(row.get("price_per_day", 0))
		var holder := _holder(pid)
		if holder == "":
			var cash := _cash()
			var sub: String = hood.t("Free, you can pay for a day") if cash >= price \
				else hood.t("Free, you need %s more cash") % _money(price - cash)
			list.add_child(_Row.make(ui, glyph, name, sub, "%s/day" % _money(price),
				CHIP_AFFORD if cash >= price else CHIP_SHORT, _open_place.bind(pid)))
		elif net.is_mine(holder):
			list.add_child(_Row.make(ui, glyph, name, "%s, %s" % [hood.t("Yours"), _door_text(pid)],
				_short_time(_left(pid)), CHIP_MINE, _open_place.bind(pid)))
		else:
			list.add_child(_Row.make(ui, glyph, name, hood.t("Someone else leases this."), hood.t("TAKEN"), CHIP_TAKEN, Callable()))
	if ids.is_empty():
		list.add_child(ui.label(hood.t("Nothing here."), 14, true))


## Screen 3: one place, laid out like the phone's contact file (phone_window.gd `_make_dossier`): the name, a rule,
## label and value lines (`_make_id_line`), the price large with "per day" under it, then the buttons.
func _fill_place(entry: Dictionary, listings: Dictionary) -> void:
	var ui = entry["ui"]
	var phone = ui.phone
	var list: VBoxContainer = entry["list"]
	var row: Dictionary = listings[_pid]
	var kind := String(row.get("kind", ""))
	var price := int(row.get("price_per_day", 0))
	var holder := _holder(_pid)
	var name_l: Label = phone._mono_label(String(row.get("name", _pid)).to_upper(), 16, PhoneWindow.FG)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	list.add_child(name_l)
	var rule := ColorRect.new()
	rule.color = PhoneWindow.OUTLINE
	rule.custom_minimum_size = Vector2(0, 1)
	list.add_child(rule)
	list.add_child(phone._make_id_line(hood.t("Type"), _kind_name(kind)))
	var verb := ""
	if holder == "":
		list.add_child(phone._make_id_line(hood.t("Status"), hood.t("Free")))
		verb = "Lease"
	elif net.is_mine(holder):
		list.add_child(phone._make_id_line(hood.t("Status"), hood.t("Yours")))
		list.add_child(phone._make_id_line(hood.t("Ends in"), _duration(_left(_pid))))
		list.add_child(phone._make_id_line(hood.t("Door"), _door_text(_pid)))
		verb = "Renew"
	else:
		list.add_child(phone._make_id_line(hood.t("Status"), hood.t("Taken")))
	var price_l: Label = phone._mono_label(_money(price), 22, CHIP_AFFORD if _cash() >= price else CHIP_SHORT)
	price_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(phone._padded(price_l, 0, 8, 0, 0))
	var per: Label = phone._mono_label(hood.t("per in-game day (12 real minutes)"), 11, PhoneWindow.DIM)
	per.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	list.add_child(per)
	list.add_child(phone._make_id_line(hood.t("Your cash"), _money(_cash())))
	if verb == "":
		var none: Label = phone._mono_label(hood.t("Someone else leases this."), 14, PhoneWindow.DIM)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(phone._padded(none, 0, 10, 0, 0))
		return
	if verb == "Renew":
		var locked := bool(_lease(_pid).get("locked", true))
		list.add_child(ui.button(hood.t("Unlock doors") if locked else hood.t("Lock doors"), _lock.bind(_pid, not locked)))
	var wait := _pay_wait()
	var label: String = "%s 1 day (%s)" % [verb, _money(price)] if wait <= 0 else hood.t("Wait %d s") % wait
	list.add_child(ui.button(label, _ask.bind(verb.to_lower(), _pid)))
	var note: Label = phone._mono_label(hood.t("One day per payment. Pay again to add more days, up to 28."), 11, PhoneWindow.DIM)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(note)
	if verb == "Renew" and net.feature_on("lease_setups"):
		_fill_setup(ui, phone, list)


## J71: the setup part of a place you lease. Saved: what and when, the price and what the vaults lack; then the
## two buttons. The server checks it all again.
func _fill_setup(ui, phone, list: VBoxContainer) -> void:
	var rule := ColorRect.new()
	rule.color = PhoneWindow.OUTLINE
	rule.custom_minimum_size = Vector2(0, 1)
	list.add_child(phone._padded(rule, 0, 10, 0, 4))
	if _setup_pid != _pid:
		_ask_setup()
		list.add_child(phone._make_id_line(hood.t("Setup"), hood.t("...")))
		return
	if not bool(_setup.get("saved", false)):
		list.add_child(phone._make_id_line(hood.t("Setup"), hood.t("None saved")))
	else:
		list.add_child(phone._make_id_line(hood.t("Setup"), hood.t("%d items") % int(_setup.get("items", 0))))
		list.add_child(phone._make_id_line(hood.t("In place"), str(int(_setup.get("standing", 0)))))
		list.add_child(phone._make_id_line(hood.t("In your vaults"), str(int(_setup.get("have", 0)))))
		var missing: Array = _setup.get("missing", [])
		if not missing.is_empty():
			var parts: Array = []
			for row: Variant in missing:
				if row is Dictionary:
					parts.append("%dx %s" % [int(row.get("count", 0)), String(row.get("name", ""))])
			var miss: Label = phone._mono_label(hood.t("Missing: %s") % ", ".join(parts), 11, CHIP_SHORT)
			miss.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			miss.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			list.add_child(miss)
	list.add_child(ui.button(hood.t("Save setup"), _setup_op.bind("save")))
	if bool(_setup.get("saved", false)):
		var price := int(_setup.get("price", 0))
		list.add_child(ui.button(hood.t("Load setup (%s)") % _money(price) if price > 0 else hood.t("Load setup"),
			_setup_op.bind("load")))
	var note: Label = phone._mono_label(hood.t("Loading takes the items from your vault and stash. Nothing missing is made up."), 11, PhoneWindow.DIM)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(note)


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


func _lock(pid: String, locked: bool) -> void:
	_status = hood.t("Asking the landlord...")
	if not net.request("door_lock", {"property_id": pid, "locked": locked}):
		_status = hood.t("Not connected to an RP server.")
	_refresh()


## channel: "lease" or "renew", one day. The server checks it all (and the 3 s gap) and answers lease_result.
func _ask(channel: String, pid: String) -> void:
	var wait := _pay_wait()
	if wait > 0:
		_status = hood.t("Wait %d s before paying again.") % wait
		_refresh()
		return
	_status = hood.t("Asking the landlord...")
	if net.request(channel, {"property_id": pid, "days": 1}):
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
		return hood.t("Owned")
	if KINDS.has(kind):
		return hood.t(String(KINDS[kind]["name"]))
	return kind.capitalize() if kind != "" else hood.t("Other")


func _kind_glyph(kind: String) -> StringName:
	return StringName(KINDS[kind]["glyph"]) if KINDS.has(kind) else KIND_FALLBACK_GLYPH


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


## Game seconds -> "7d 23h" or "5h 12m", for the chip.
func _short_time(seconds: int) -> String:
	seconds = maxi(seconds, 0)
	if seconds >= 86400:
		return "%dd %dh" % [seconds / 86400, (seconds % 86400) / 3600]
	return "%dh %dm" % [seconds / 3600, (seconds % 3600) / 60]
