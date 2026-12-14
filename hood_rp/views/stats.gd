extends Node
## Services app on the in-game phone (v0.2.104; it was the Statistics app and keeps its id `hood_rp_stats` and icon
## slot, so the phone keeps nine icons). By Rekington. All rights reserved (private test build, see LICENSE). Design: docs/services.md. Drawn like the Leases app
## (phone_row.gd: a glyph, a title over a dim line, a chip). It only asks and shows; the server decides everything.
##
## The first page has four sections:
## 1. Police (feature `service_calls`, server modules/service_calls.gd): a big PANIC BUTTON row (one press sends an
##    emergency call with your position to police on duty), Report a problem (a typed description, sent with your
##    position), your open call (waiting, or who is on the way) with CANCEL, and the last call's closing reason.
## 2. Taxi (feature `taxi`, 2026-12-11, a government service now): asking for a lift moved here from the Taxi app,
##    which is gone: call any taxi or a listed driver by name, who is coming, the fare, Pay / Refuse, and the free
##    rides of new players. Rows and data are views/taxi_app.gd's (Engine meta hood_rp_taxi: rider_rows, signal
##    `changed`); the driver's side is on the Taxi job's page in Jobs.
## 3. Careers (feature `careers`): the Careers screens of views/careers.gd, drawn in this page (careers.gd `embed`).
##    Careers is no longer an app of its own. The Jobs app's licence row opens it here (open_careers).
## 4. Courier hires (feature `courier_hire`, server modules/courier_hire.gd, ops unchanged): the customer side,
##    how to hire, your offers (WITHDRAW) and contracts (DONE). The courier's own side is in the Jobs app.
## 5. Stats and achievements (feature `statistics`, server modules/statistics.gd): the Achievements page (your own,
##    never shown on another phone) and the Statistics page (ROWS).
## Every section has a short line of context under its title (presentation pass 2026-12-11, phone_row.gd section).
## Police officers on duty see open calls in the Police app under "Calls for service" (views/police.gd add_section);
## tapping one opens this app on that call (open_call): ACCEPT (become the lead), JOIN, show on map, and END CASE
## with a reason (presets or typed) for the lead. Back returns to the Police app.
##
## Requests: `service_call` {op: state | panic | report {text} | cancel | accept {id} | join {id} | end {id, reason}}
## -> `service_state`; `courier_hire` {op: state | cancel {id} | done {id}} -> `courier_hire_state`; `stats_get` {}
## -> `stats` {ok, values, units, since, name, achievements [{id, name, how, earned, at, have, goal}]}.
## Typing (report, reason) goes through parts/phone_keys.gd, as in Records and Texts.
## For other views: Engine.get_meta(&"hood_rp_services") is this node: open_careers(phone, from_app, restore),
## open_call(phone, id).

const APP_ID := "hood_rp_stats"
const MOD := "hood_rp"
const FEATURE := "statistics"
const POLICE_APP := "hood_rp_police"
const ASK_EVERY := 15.0
const SERVICE_ASK_EVERY := 10.0
const REPORT_MAX := 400
const REASON_MAX := 80
## Short reasons the lead can end a case with (or type their own).
const END_REASONS := ["Resolved on scene", "Arrest made", "False alarm", "Caller not found", "Handed to EMS"]
## Chip colours, as in the Leases app: money green, everything else white.
const CHIP_MONEY := Color(0.36, 0.86, 0.46)
const CHIP_PLAIN := Color(0.93, 0.92, 0.86)
const CHIP_ZERO := Color(0.45, 0.45, 0.42)
const CHIP_BAD := Color(0.86, 0.33, 0.30)
const CHIP_YELLOW := Color(0.98, 0.80, 0.16)
## Locked achievements with a goal up to this show "3/10"; bigger goals (money, time, distance) a percentage.
const SMALL_GOAL := 20
## The Statistics page rows, in this order: label, the dim line, glyph (the phone's own GlyphIcon names), and `always` for the
## numbers this server always keeps (shown at 0 too). Others show once they are above 0. A stat the server sends
## that isn't here is listed at the end under its own name.
const ROWS := [
	["playtime", "Playtime", "Time spent in the city", &"star", true],
	["sessions", "Visits", "Times you joined the server", &"person", true],
	["money_earned", "Money earned", "Cash that came into your pockets", &"cash", true],
	["money_spent", "Money spent", "Cash you paid out of your pockets", &"shop", true],
	["job_earnings", "Earned from jobs", "Your share of job pay", &"jobs", false],
	["jobs_done", "Jobs done", "Legal jobs finished", &"jobs", true],
	["job_level_ups", "Job levels gained", "Promotions in legal work", &"rank", false],
	["rent_paid", "Rent paid", "All lease payments", &"house", true],
	["places_leased", "Places leased", "New leases signed", &"key", true],
	["lease_renewals", "Lease renewals", "Days added to a lease", &"key", false],
	["leases_ended", "Leases ended", "Leases that ran out or were ended", &"house", false],
	["doors_locked", "Doors locked", "Times you locked a place of yours", &"lock", false],
	["distance_driven", "Distance driven", "Behind the wheel", &"car", true],
	["distance_walked", "Distance on foot", "Walking and running", &"person", true],
	["deaths", "Times down", "Times you died", &"crosshair", false],
	["cards_shown", "ID shown", "Times you showed your ID card", &"card", false],
	["messages_sent", "Texts sent", "Messages to other players", &"messages", false],
	["messages_received", "Texts received", "Messages from other players", &"messages", false],
	["items_sold", "Items sold", "Goods sold to buyers", &"bag", false],
	["sales_earnings", "Sales", "Money from buyers", &"cash", false],
	["crimes_done", "Crimes done", "Criminal jobs finished", &"bomb", false],
	["darkweb_signups", "Dark web sign-ups", "Contracts you put your name in for", &"globe", false],
	["darkweb_contracts", "Dark web contracts", "Contracts you were given", &"globe", false],
	["gangs_joined", "Gangs joined", "Crews you joined", &"crew", false],
	["gangs_left", "Gangs left", "Crews you left", &"crew", false],
	["tickets_written", "Tickets written", "Fines you handed out", &"vest", false],
	["arrests_made", "Arrests made", "People you arrested", &"vest", false],
	["tickets_received", "Tickets received", "Fines you were given", &"news", false],
	["fines_paid", "Fines paid", "Money paid in fines", &"cash", false],
	["times_arrested", "Times arrested", "Nights in a cell", &"lock", false],
	["felonies", "Felonies", "Serious crimes on your record", &"news", false],
	["licences_bought", "Licences bought", "Career licences", &"card", false],
	["licence_spend", "Spent on licences", "Money paid for licences", &"card", false],
	# the names other systems send today (docs/statistics.md)
	["darkweb_jobs", "Dark web jobs", "Dark web contracts finished", &"globe", false],
	["tickets_given", "Tickets written", "Fines you handed out", &"vest", false],
	["arrests", "Times arrested", "Nights in a cell", &"lock", false],
	["parking_tickets_given", "Parking tickets written", "Cars you ticketed", &"vest", false],
	["parking_tickets", "Parking tickets", "Tickets on your cars", &"car", false],
	["impounds_made", "Cars impounded", "Cars you had towed", &"vest", false],
	["impounds", "Cars towed", "Your cars taken to the pound", &"car", false],
	["impound_fees_paid", "Pound fees", "Paid to get your cars back", &"cash", false],
	["taxi_rides", "Taxi rides", "Rides you paid for", &"car", false],
	["taxi_fares", "Taxi fares", "Fares you drove", &"car", false],
	["bank_deposits", "Deposits", "Cash put in your vault", &"cash", false],
	["cash_deposited", "Cash deposited", "Into your vault", &"cash", false],
	["bank_withdrawals", "Withdrawals", "Cash taken from your vault", &"cash", false],
	["cash_withdrawn", "Cash withdrawn", "Out of your vault", &"cash", false],
]


var hood
var net: Node
var _Row: GDScript
var _pages: Array[Dictionary] = []   # one per built phone: {page, ui, own, list, status, title, careers}
var _answer := {}                    # the last `stats` answer
var _svc := {}                       # the last `service_state`
var _hires := {}                     # the last `courier_hire_state`
## "" the first page; "report", "careers", "couriers", "achievements", "numbers"; officers: "call", "end".
var _view := ""
var _pending := ""                   # the view to show when the app opens next (open_careers / open_call)
var _from_other := false             # this view was opened from another app (Jobs, Police): Back returns there
var _call_id := ""                   # the call open on the "call" page
var _report := ""                    # the report being typed
var _reason := ""                    # the end reason being typed
var _waiting := false
var _ask_left := 0.0
var _svc_left := 0.0
var _svc_asked_ms := -100000
var _taxi_hooked := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	var added: bool = hood.phone.add_app({
		"id": APP_ID,
		"label": "Services",
		"glyph": &"rank",
		"build": _build,
		"on_open": _on_open,
		"on_back": _on_back,
	}, MOD)
	if not added:
		hood.log_info("the phone can't take apps in this game version: no Services app", MOD)
		return
	Engine.set_meta(&"hood_rp_services", self)
	net.on("stats", _on_stats)
	net.on("service_state", _on_service_state)
	net.on("courier_hire_state", _on_hire_state)
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features":
			_refresh())
	net.active_changed.connect(func(_on: bool) -> void:
		_answer = {}
		_svc = {}
		_hires = {}
		_waiting = false
		_view = ""
		_stop_typing()
		_refresh())
	_hook_police.call_deferred()


func _exit_tree() -> void:
	_stop_typing()
	if Engine.has_meta(&"hood_rp_services") and Engine.get_meta(&"hood_rp_services") == self:
		Engine.remove_meta(&"hood_rp_services")


## The Police app's "Calls for service" section (views/police.gd add_section), once every view has loaded.
func _hook_police() -> void:
	var police: Object = _police_view()
	if police != null and police.has_method(&"add_section"):
		police.call(&"add_section", "calls_for_service", "CALLS FOR SERVICE", _police_section)
	else:
		hood.log_info("no Police app section hook: calls for service show in Services only", MOD)


func _police_view() -> Object:
	return Engine.get_meta(&"hood_rp_police_view") if Engine.has_meta(&"hood_rp_police_view") else null


func _process(delta: float) -> void:
	if not _open():
		return
	_ask_left -= delta
	_svc_left -= delta
	if _ask_left <= 0.0:
		_ask()
	if _svc_left <= 0.0:
		_ask_services()


# ------------------------------------------------------------------ for other views

## The Jobs app's licence row: open Services on Careers, remembering where the player came from (Back returns there).
## from_app "": opened from outside the phone (the bank clerk's SHOW THE LICENCES, views/banker.gd): Back goes home.
func open_careers(phone, from_app: String, restore := Callable()) -> void:
	_open_from(phone, from_app, "careers", restore)


## The Police app's Calls for service rows: open Services on that call. Back returns to the Police app.
func open_call(phone, id: String) -> void:
	_call_id = id
	_open_from(phone, POLICE_APP, "call", Callable())


func _open_from(phone, from_app: String, view: String, restore: Callable) -> void:
	_pending = view
	var layout: Object = _layout()
	if from_app != "" and layout != null and layout.has_method(&"open_from"):
		layout.call(&"open_from", phone, from_app, APP_ID, restore)
	elif layout != null and layout.has_method(&"open_app"):
		layout.call(&"open_app", phone, APP_ID)
	else:
		hood.phone.open(APP_ID)


func _layout() -> Object:
	return Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null


# ------------------------------------------------------------------ phone hooks

func _build(page: VBoxContainer, ui) -> void:
	# Our own column (title, status, list) and Careers' column (views/careers.gd embed): one shows at a time.
	var own := VBoxContainer.new()
	own.size_flags_vertical = Control.SIZE_EXPAND_FILL
	own.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(own)
	var title: Control = ui.title("SERVICES")
	own.add_child(title)
	var status: Label = ui.phone._mono_label("", 13, PhoneWindow.FG)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	own.add_child(ui.padded(status, 10, 0, 10, 6))
	var list: VBoxContainer = _Row.list(ui, own)
	var careers_box := VBoxContainer.new()
	careers_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	careers_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	careers_box.visible = false
	page.add_child(careers_box)
	var careers: Object = _careers_view()
	if careers != null and careers.has_method(&"embed"):
		careers.call(&"embed", careers_box, ui)
	page.add_child(_Row.back_hint(ui))
	var entry := {"page": page, "ui": ui, "own": own, "list": list, "status": status, "title": title.get_child(0),
		"careers": careers_box}
	_pages.append(entry)
	_fill(entry)


func _on_open(_page: Control, _phone) -> void:
	_stop_typing()
	_view = _pending
	_from_other = _pending != ""
	_pending = ""
	if _view == "careers":
		_open_careers_section()
	_ask()
	_ask_services()
	_refresh()


func _on_back(_page: Control, phone) -> bool:
	_stop_typing()
	match _view:
		"":
			return false   # the home screen (phone_layout.gd)
		"careers":
			var careers: Object = _careers_view()
			if careers != null and bool(careers.call(&"careers_back")):
				return true
		"end":
			_show("call")
			return true
	if _from_other and _back_to_other(phone):
		return true
	_show("")
	return true


## Back from a view another app opened: that app again (phone_layout.gd came-from stack).
func _back_to_other(phone) -> bool:
	_from_other = false
	var layout: Object = _layout()
	if layout != null and layout.has_method(&"_back_to_came_from"):
		return bool(layout.call(&"_back_to_came_from", phone, APP_ID))
	return false


## Show one page of the app (see _view).
func _show(view: String) -> void:
	_stop_typing()
	_view = view
	if view == "careers":
		_open_careers_section()
	elif view == "couriers":
		net.request("courier_hire", {"op": "state"})
	_refresh()


func _open_careers_section() -> void:
	var careers: Object = _careers_view()
	if careers != null and careers.has_method(&"open_careers"):
		careers.call(&"open_careers")


## views/taxi_app.gd (the rider's rows), or null. Its `changed` redraws this app.
func _taxi() -> Object:
	var v: Variant = Engine.get_meta(&"hood_rp_taxi") if Engine.has_meta(&"hood_rp_taxi") else null
	if not v is Object or not is_instance_valid(v):
		return null
	if not _taxi_hooked and (v as Object).has_signal(&"changed"):
		(v as Object).connect(&"changed", func() -> void:
			if _view == "":
				_refresh())
		_taxi_hooked = true
	return v


func _careers_view() -> Object:
	return Engine.get_meta(&"hood_rp_careers_view") if Engine.has_meta(&"hood_rp_careers_view") else null


# ------------------------------------------------------------------ server

func _ask() -> void:
	_ask_left = ASK_EVERY
	if net.feature_on(FEATURE) and net.request("stats_get", {}):
		_waiting = _answer.is_empty()


func _ask_services() -> void:
	_svc_left = SERVICE_ASK_EVERY
	_svc_asked_ms = Time.get_ticks_msec()
	net.request("service_call", {"op": "state"})
	var taxi := _taxi()
	if taxi != null:
		taxi.call(&"ask")   # the Taxi section (throttled there)
	if net.feature_on("courier_hire"):
		net.request("courier_hire", {"op": "state"})


func _on_stats(data: Variant) -> void:
	if not data is Dictionary:
		return
	_answer = data
	_waiting = false
	_refresh()


func _on_service_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	_svc = data
	if _view in ["call", "end"] and _call(_call_id).is_empty():
		_view = "call"   # the call closed: its page says so
		_stop_typing()
	_refresh()
	var police: Object = _police_view()
	if police != null and police.has_method(&"refresh"):
		police.call(&"refresh")


func _on_hire_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	_hires = data
	if _view == "couriers":
		_refresh()


func _send(op: String, extra := {}) -> void:
	var data := {"op": op}
	data.merge(extra)
	if not net.request("service_call", data):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)


# ------------------------------------------------------------------ drawing

func _open() -> bool:
	for entry: Dictionary in _pages:
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return true
	return false


func _refresh() -> void:
	_pages = _pages.filter(func(e: Dictionary) -> bool: return is_instance_valid(e["list"]))
	for entry: Dictionary in _pages:
		_fill(entry)


func _fill(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	var status: Label = entry["status"]
	var ui = entry["ui"]
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var careers := _view == "careers" and _careers_view() != null
	(entry["own"] as Control).visible = not careers
	(entry["careers"] as Control).visible = careers
	(entry["title"] as Label).text = "SERVICES"
	if careers:
		return
	if not net.active:
		status.text = hood.t("Services work on HOOD RP servers only.")
		return
	match _view:
		"report":
			_fill_report(entry)
		"couriers":
			(entry["title"] as Label).text = "COURIER HIRES"
			_fill_couriers(ui, list, status)
		"call":
			(entry["title"] as Label).text = "CALL FOR SERVICE"
			_fill_call(ui, list, status)
		"end":
			(entry["title"] as Label).text = "END CASE"
			_fill_end(entry)
		"achievements", "numbers":
			(entry["title"] as Label).text = "ACHIEVEMENTS" if _view == "achievements" else "STATISTICS"
			_fill_stats_page(ui, list, status)
		_:
			_fill_menu(ui, list, status)


## A section title with a short line of context under it (phone_row.gd section).
func _heading(ui, list: VBoxContainer, text: String, context := "") -> void:
	list.add_child(_Row.section(ui, hood.t(text), hood.t(context) if context != "" else ""))


func _note(ui, list: VBoxContainer, text: String) -> void:
	var label: Label = ui.phone._mono_label(hood.t(text), 13, PhoneWindow.DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(ui.padded(label, 10, 2, 10, 2))


## The first page: Police, Taxi, Careers, Courier hires, Stats and achievements.
func _fill_menu(ui, list: VBoxContainer, status: Label) -> void:
	status.text = hood.t("City services: help, a lift, work and your record.")
	# 1. Police
	_heading(ui, list, "POLICE", "Officers on duty get your call with your position.")
	if _svc.is_empty():
		_note(ui, list, "Calling the station...")
	elif not bool(_svc.get("on", false)):
		_note(ui, list, "There is no police force on this server." if not bool(_svc.get("police", false))
			else "Calls to the police are switched off on this server.")
	else:
		var mine: Dictionary = _svc.get("mine", {}) if _svc.get("mine") is Dictionary else {}
		var cooldown := int(_svc.get("cooldown", 0))
		var panic_sub: String = hood.t("One press: police on duty get your position")
		if not mine.is_empty():
			panic_sub = hood.t("You have an open call")
		elif cooldown > 0:
			panic_sub = hood.t("Ready again in %d s") % cooldown
		var panic: Control = _Row.make(ui, &"crosshair", hood.t("PANIC BUTTON"), panic_sub, hood.t("PANIC"), CHIP_BAD,
			func() -> void: _send("panic"))
		panic.custom_minimum_size = Vector2(0, 84)
		list.add_child(panic)
		list.add_child(_Row.make(ui, &"news", hood.t("Report a problem"), hood.t("Describe it; your position is sent too"),
			hood.t("WRITE"), CHIP_YELLOW, _show.bind("report")))
		if not mine.is_empty():
			var accepted := String(mine.get("state", "")) == "accepted"
			var sub: String = hood.t("Waiting for an officer, %s") % _ago(int(mine.get("ago", 0)))
			if accepted:
				sub = hood.t("%s is on the way") % String(mine.get("lead", ""))
				if int(mine.get("officers", 0)) > 1:
					sub += ", " + hood.t("%d officers") % int(mine.get("officers", 0))
			list.add_child(_Row.make(ui, &"vest",
				hood.t("Your panic call") if String(mine.get("kind", "")) == "panic" else hood.t("Your report"), sub,
				hood.t("CANCEL"), CHIP_MONEY if accepted else CHIP_YELLOW, func() -> void: _send("cancel")))
		var ended: Dictionary = _svc.get("ended", {}) if _svc.get("ended") is Dictionary else {}
		if mine.is_empty() and not ended.is_empty():
			list.add_child(_Row.make(ui, &"vest", hood.t("Last call closed"), String(ended.get("reason", "")),
				hood.t("CLOSED"), CHIP_ZERO, Callable()))
	# 2. Taxi (asking for a lift; the driver's side is in Jobs)
	var taxi := _taxi()
	if taxi != null and net.feature_on("taxi"):
		for node: Variant in taxi.call(&"rider_rows", ui):
			if node is Control:
				list.add_child(node)
	# 3. Careers
	if net.feature_on("careers") and _careers_view() != null:
		_heading(ui, list, "CAREERS", "Licences open the better tiers of each job.")
		list.add_child(_Row.make(ui, &"card", hood.t("Careers"), hood.t("Your career and licences"), hood.t("OPEN"),
			CHIP_PLAIN, _show.bind("careers")))
	# 4. Courier hires (customer side)
	if net.feature_on("courier_hire"):
		_heading(ui, list, "COURIER HIRES", "Pay a courier to move your cargo cases for you.")
		var rows: Array = _customer_rows()
		var live := rows.filter(func(c: Dictionary) -> bool: return String(c.get("state", "")) in ["offered", "active"])
		list.add_child(_Row.make(ui, &"truck", hood.t("Courier hires"),
			hood.t("%d under way") % live.size() if not live.is_empty() else hood.t("Hire a courier to move your cases"),
			hood.t("OPEN"), CHIP_PLAIN, _show.bind("couriers")))
	# 5. Stats and achievements
	_heading(ui, list, "STATS AND ACHIEVEMENTS", "Your character in numbers. Only you see these.")
	if not net.feature_on(FEATURE):
		_note(ui, list, "Coming soon: achievements to earn, and your character in numbers.")
		return
	if _answer.is_empty():
		_note(ui, list, "Loading..." if _waiting else "No numbers yet.")
		return
	if not bool(_answer.get("ok", false)):
		_note(ui, list, String(_answer.get("reason", "No numbers yet.")))
		return
	var achievements: Array = _achievements()
	var earned := achievements.filter(func(a) -> bool: return a is Dictionary and bool(a.get("earned", false))).size()
	list.add_child(_Row.make(ui, &"star", hood.t("Achievements"),
		hood.t("%d of %d earned") % [earned, achievements.size()], hood.t("OPEN"), CHIP_PLAIN, _show.bind("achievements")))
	list.add_child(_Row.make(ui, &"rank", hood.t("Statistics"), _header(String(_answer.get("name", "")),
		int(_answer.get("since", 0))), hood.t("OPEN"), CHIP_PLAIN, _show.bind("numbers")))


func _achievements() -> Array:
	return _answer.get("achievements", []) if _answer.get("achievements") is Array else []


func _fill_stats_page(ui, list: VBoxContainer, status: Label) -> void:
	if not net.feature_on(FEATURE) or _answer.is_empty() or not bool(_answer.get("ok", false)):
		status.text = hood.t("Loading..." if _waiting else "No numbers yet.")
		return
	if _view == "achievements":
		_fill_achievements(ui, list, status, _achievements())
	else:
		_fill_numbers(ui, list, status)


# ------------------------------------------------------------------ police: caller side

func _fill_report(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "REPORT A PROBLEM"
	(entry["status"] as Label).text = hood.t("Tap the box and type what happened. Your position is sent with it.")
	list.add_child(_text_box(ui, entry["page"], _report, "Tap here: what is going on, who, where", _report_key))
	_note(ui, list, "%d / %d" % [_report.length(), REPORT_MAX])
	list.add_child(_Row.make(ui, &"news", hood.t("Send to the police"), hood.t("Officers on duty see it with your position"),
		hood.t("SEND"), CHIP_MONEY if _report.strip_edges().length() >= 10 else CHIP_ZERO, _send_report))
	if _report != "":
		list.add_child(_Row.make(ui, &"news", hood.t("Clear"), hood.t("Start again"), hood.t("CLEAR"), CHIP_ZERO,
			func() -> void:
				_report = ""
				_refresh()))


func _send_report() -> void:
	_stop_typing()
	if _report.strip_edges().length() < 10:
		hood.ui.toast(hood.t("Say a little more (at least 10 characters)."), 2)
		return
	_send("report", {"text": _report.strip_edges()})
	_report = ""
	_show("")


func _report_key(event: InputEventKey) -> void:
	var keys = _keys()
	if keys == null or _view != "report":
		_stop_typing()
		return
	match event.keycode:
		KEY_ESCAPE:
			_stop_typing()
		KEY_ENTER, KEY_KP_ENTER:
			_stop_typing()
		_:
			var typed: String = keys.edit(_report, event, REPORT_MAX)
			if typed != _report:
				_report = typed
				_refresh()


# ------------------------------------------------------------------ police: officer side

## The Police app's "Calls for service" section (police.gd add_section rows_fn): one render entry that adds our rows,
## or nothing (section hidden) while there are no calls or we are not an officer. Asks for fresh calls while drawn.
func _police_section() -> Array:
	if net.active and Time.get_ticks_msec() - _svc_asked_ms > int(SERVICE_ASK_EVERY * 1000):
		_svc_asked_ms = Time.get_ticks_msec()
		net.request("service_call", {"op": "state"})
	if not bool(_svc.get("officer", false)) or (_svc.get("calls", []) as Array).is_empty():
		return []
	return [{"title": "", "render": func(ui, list: VBoxContainer) -> void:
		for row: Control in _police_rows(ui):
			list.add_child(row)}]


## Rows for the Police app's "Calls for service" section (police.gd add_section): every open call, panic first.
func _police_rows(ui) -> Array:
	var out: Array = []
	if net.active and Time.get_ticks_msec() - _svc_asked_ms > int(SERVICE_ASK_EVERY * 1000):
		_svc_asked_ms = Time.get_ticks_msec()   # the Police app is open: keep the calls fresh
		net.request("service_call", {"op": "state"})
	if not bool(_svc.get("officer", false)):
		return out
	for c: Variant in (_svc.get("calls", []) as Array):
		if not c is Dictionary:
			continue
		var call: Dictionary = c
		var panic := String(call.get("kind", "")) == "panic"
		var lead := String(call.get("lead", ""))
		var sub := _where(call) + ", " + _ago(int(call.get("ago", 0)))
		sub += ", " + (hood.t("lead: %s") % lead if lead != "" else hood.t("nobody on it"))
		var chip := "NEW"
		var colour := CHIP_BAD
		if bool(call.get("lead_me", false)):
			chip = "LEAD"
			colour = CHIP_MONEY
		elif bool(call.get("joined_me", false)):
			chip = "JOINED"
			colour = CHIP_PLAIN
		elif lead != "" and not bool(call.get("lead_gone", false)):
			chip = "JOIN"
			colour = CHIP_YELLOW
		var id := String(call.get("id", ""))
		out.append(_Row.make(ui, &"crosshair" if panic else &"news",
			(hood.t("PANIC: %s") if panic else hood.t("Report: %s")) % String(call.get("caller", "")), sub, hood.t(chip),
			colour, func() -> void: open_call(ui.phone, id)))
	return out


func _call(id: String) -> Dictionary:
	for c: Variant in (_svc.get("calls", []) as Array):
		if c is Dictionary and String((c as Dictionary).get("id", "")) == id:
			return c
	return {}


func _fill_call(ui, list: VBoxContainer, status: Label) -> void:
	var call := _call(_call_id)
	if call.is_empty():
		status.text = hood.t("This call is closed.") if bool(_svc.get("officer", false)) \
			else hood.t("Only police on duty see calls.")
		return
	var panic := String(call.get("kind", "")) == "panic"
	var lead := String(call.get("lead", ""))
	status.text = (hood.t("PANIC BUTTON from %s") if panic else hood.t("Report from %s")) % String(call.get("caller", ""))
	if String(call.get("text", "")) != "":
		var text: Label = ui.phone._mono_label(String(call["text"]), 14, PhoneWindow.FG)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(ui.padded(text, 10, 4, 10, 6))
	list.add_child(_Row.make(ui, &"map", hood.t("Where"), _where(call) + ", " + _ago(int(call.get("ago", 0))),
		hood.t("MAP"), CHIP_PLAIN, _mark.bind(call.get("at", []))))
	list.add_child(_Row.make(ui, &"vest", hood.t("Officers"),
		(hood.t("Lead: %s") % lead if lead != "" else hood.t("Nobody has taken it yet"))
			+ (", " + hood.t("%d on it") % int(call.get("officers", 0)) if int(call.get("officers", 0)) > 1 else ""),
		str(int(call.get("officers", 0))), CHIP_PLAIN, Callable()))
	var id := String(call.get("id", ""))
	if bool(call.get("lead_me", false)):
		list.add_child(_Row.make(ui, &"lock", hood.t("End the case"), hood.t("Give a short reason; it goes in the log"),
			hood.t("END"), CHIP_BAD, func() -> void:
				_reason = ""
				_show("end")))
	elif lead == "" or bool(call.get("lead_gone", false)):
		list.add_child(_Row.make(ui, &"vest", hood.t("Accept"), hood.t("You lead it; the caller is told you are coming"),
			hood.t("ACCEPT"), CHIP_MONEY, func() -> void: _send("accept", {"id": id})))
	elif not bool(call.get("joined_me", false)):
		list.add_child(_Row.make(ui, &"vest", hood.t("Join"), hood.t("Help %s on this call") % lead,
			hood.t("JOIN"), CHIP_YELLOW, func() -> void: _send("join", {"id": id})))
	else:
		_note(ui, list, "You are on this call. The lead ends it.")


func _fill_end(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var call := _call(_call_id)
	if call.is_empty() or not bool(call.get("lead_me", false)):
		(entry["status"] as Label).text = hood.t("This call is closed.")
		return
	(entry["status"] as Label).text = hood.t("Why is it done? Pick a reason or type your own.")
	for r: String in END_REASONS:
		list.add_child(_Row.make(ui, &"lock", hood.t(r), hood.t("End the case with this reason"), hood.t("END"),
			CHIP_PLAIN, _end_case.bind(r)))
	list.add_child(_text_box(ui, entry["page"], _reason, "Tap here: type a reason", _reason_key))
	if _reason.strip_edges().length() >= 3:
		list.add_child(_Row.make(ui, &"lock", hood.t("End with my reason"), _reason, hood.t("END"), CHIP_BAD,
			func() -> void: _end_case(_reason.strip_edges())))


func _end_case(reason: String) -> void:
	_stop_typing()
	_send("end", {"id": _call_id, "reason": reason})
	_reason = ""
	_show("call")


func _reason_key(event: InputEventKey) -> void:
	var keys = _keys()
	if keys == null or _view != "end":
		_stop_typing()
		return
	match event.keycode:
		KEY_ESCAPE:
			_stop_typing()
		KEY_ENTER, KEY_KP_ENTER:
			_stop_typing()
		_:
			var typed: String = keys.edit(_reason, event, REASON_MAX)
			if typed != _reason:
				_reason = typed
				_refresh()


func _mark(at: Variant) -> void:
	if at is Array and (at as Array).size() == 3:
		MapWindow.set_marker(Vector3(float(at[0]), float(at[1]), float(at[2])))
		hood.ui.toast(hood.t("Marked on your map."), 1)


func _where(call: Dictionary) -> String:
	var area := String(call.get("area", ""))
	return hood.t("near %s") % area if area != "" else hood.t("position on the map")


func _ago(seconds: int) -> String:
	if seconds < 60:
		return hood.t("just now")
	return hood.t("%d min ago") % (seconds / 60)


# ------------------------------------------------------------------ courier hires (customer side)

func _customer_rows() -> Array:
	var rows: Array = _hires.get("contracts", []) if _hires.get("contracts") is Array else []
	return rows.filter(func(c) -> bool: return c is Dictionary and String(c.get("role", "")) == "customer")


func _fill_couriers(ui, list: VBoxContainer, status: Label) -> void:
	if _hires.is_empty():
		status.text = hood.t("Loading...")
		return
	if not bool(_hires.get("on", false)):
		status.text = hood.t("Courier hires are off on this server.")
		return
	status.text = hood.t("Couriers move your cargo cases; the price is held until they arrive.")
	_note(ui, list, "To hire: set your cases down, set a marker on your map, stand next to a courier, hold Z, INTERACT, and pick HIRE TO MOVE. Your cases and buying one: Jobs, Courier, My cases.")
	var rows := _customer_rows()
	if rows.is_empty():
		_note(ui, list, "No hires yet.")
	for c: Dictionary in rows:
		var id := String(c.get("id", ""))
		var state := String(c.get("state", ""))
		var where := String(c.get("dest_area", ""))
		var sub: String = hood.t("%d case(s), $%d") % [int(c.get("cases", 0)), int(c.get("price", 0))]
		if where != "":
			sub += ", " + hood.t("to %s") % where
		sub += ", " + _hire_words(state, bool(c.get("at_dest", false)), int(c.get("minutes_left", 0)))
		var chip := state.to_upper()
		var colour := CHIP_ZERO
		var press := Callable()
		if state == "offered":
			chip = "WITHDRAW"
			colour = CHIP_YELLOW
			press = func() -> void: net.request("courier_hire", {"op": "cancel", "id": id})
		elif state == "active":
			chip = "DONE"
			colour = CHIP_MONEY if bool(c.get("at_dest", false)) else CHIP_PLAIN
			press = func() -> void: net.request("courier_hire", {"op": "done", "id": id})
		list.add_child(_Row.make(ui, &"truck", String(c.get("other", "")), sub, hood.t(chip), colour, press))


func _hire_words(state: String, at_dest: bool, minutes: int) -> String:
	match state:
		"offered":
			return hood.t("waiting for an answer")
		"active":
			return hood.t("at the destination") if at_dest else hood.t("on the way, %d min left") % minutes
		"done", "auto_done":
			return hood.t("delivered")
		"cancelled":
			return hood.t("cancelled")
		"expired":
			return hood.t("ran out of time")
	return state


# ------------------------------------------------------------------ typing

func _keys():
	return Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null


func _typing() -> bool:
	var keys = _keys()
	return keys != null and is_instance_valid(keys) and bool(keys.typing_for(self))


func _stop_typing() -> void:
	var keys = _keys()
	if keys != null and is_instance_valid(keys) and bool(keys.typing_for(self)):
		keys.end(self)


## A text box in the phone's look: the text wrapped, "_" while typing, a brighter outline. A tap starts typing.
func _text_box(ui, page: Control, text: String, placeholder: String, on_key: Callable) -> Control:
	var typing := _typing()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PhoneWindow.BG
	sb.border_color = PhoneWindow.OUTLINE if typing else PhoneWindow.DIM
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", sb)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	var shown := text + ("_" if typing else "")
	var label: Label = ui.phone._mono_label(shown if shown != "" else hood.t(placeholder), 14,
		PhoneWindow.FG if shown != "" else PhoneWindow.DIM)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(0, 54)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(label)
	box.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			box.accept_event()
			_start_typing(page, on_key))
	return ui.padded(box, 10, 2, 10, 4)


func _start_typing(page: Control, on_key: Callable) -> void:
	var keys = _keys()
	if keys == null or not is_instance_valid(keys):
		hood.ui.toast(hood.t("Typing isn't available: the HOOD RP client is incomplete."), 2)
		return
	if not keys.stopped.is_connected(_on_keys_stopped):
		keys.stopped.connect(_on_keys_stopped)
	keys.begin(self, on_key, page)
	_refresh()


func _on_keys_stopped(who: Object) -> void:
	if who == self:
		_refresh()


# ------------------------------------------------------------------ stats and achievements

## Earned achievements (newest first), then the locked ones in catalogue order with how to earn them.
func _fill_achievements(ui, list: VBoxContainer, status: Label, achievements: Array) -> void:
	var earned: Array = achievements.filter(func(a) -> bool: return a is Dictionary and bool(a.get("earned", false)))
	var locked: Array = achievements.filter(func(a) -> bool: return a is Dictionary and not bool(a.get("earned", false)))
	earned.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("at", 0)) > int(b.get("at", 0)))
	status.text = hood.t("Achievements: %d of %d earned.") % [earned.size(), achievements.size()]
	var phone = ui.phone
	if not earned.is_empty():
		list.add_child(phone._padded(phone._mono_label(hood.t("EARNED"), 13, CHIP_MONEY), 0, 4, 0, 2))
		for a: Dictionary in earned:
			var when := int(a.get("at", 0))
			var line: String = (hood.t("Earned") + " " + _date(when)) if when > 0 else hood.t(String(a.get("how", "")))
			list.add_child(_Row.make(ui, &"star", hood.t(String(a.get("name", ""))), line, hood.t("EARNED"),
				CHIP_MONEY, Callable()))
	if not locked.is_empty():
		list.add_child(phone._padded(phone._mono_label(hood.t("LOCKED"), 13, PhoneWindow.DIM), 0, 10, 0, 2))
		for a: Dictionary in locked:
			list.add_child(_Row.make(ui, &"lock", hood.t(String(a.get("name", ""))), hood.t(String(a.get("how", ""))),
				_progress(a), CHIP_ZERO, Callable()))


## The numbers: ROWS in order, then any stat the server sends that ROWS doesn't know.
func _fill_numbers(ui, list: VBoxContainer, status: Label) -> void:
	var values: Dictionary = _answer.get("values", {}) if _answer.get("values") is Dictionary else {}
	var units: Dictionary = _answer.get("units", {}) if _answer.get("units") is Dictionary else {}
	status.text = _header(String(_answer.get("name", "")), int(_answer.get("since", 0)))
	var shown := {}
	var police := _police_phone()
	for row: Array in ROWS:
		var stat: String = row[0]
		shown[stat] = true
		if police and _illegal_stat(stat):
			continue   # a police phone: no crime, Dark web or gang numbers (the server leaves them out too)
		var value := float(values.get(stat, 0))
		if value <= 0.0 and not bool(row[4]):
			continue
		list.add_child(_row(ui, row[3], hood.t(row[1]), hood.t(row[2]), value, String(units.get(stat, "count"))))
	var extra: Array = values.keys().filter(func(k) -> bool: return not shown.has(String(k)))
	extra.sort()
	for stat: Variant in extra:
		var value := float(values[stat])
		if value > 0.0 and not (police and _illegal_stat(String(stat))):
			list.add_child(_row(ui, &"grid", String(stat).replace("_", " ").capitalize(), hood.t("From this server"),
				value, String(units.get(stat, "count"))))


## Words in a stat key that make it illegal content for a police phone (server modules/statistics.gd
## ILLEGAL_STAT_WORDS, asked 2026-12-11).
const ILLEGAL_STAT_WORDS := ["crime", "darkweb", "dark_web", "gang", "heist", "kastel", "robber", "black", "underground"]


static func _illegal_stat(key: String) -> bool:
	var k := key.to_lower()
	for word: String in ILLEGAL_STAT_WORDS:
		if k.contains(word):
			return true
	return false


func _police_phone() -> bool:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	return layout != null and layout.has_method(&"police_phone") and bool(layout.call(&"police_phone"))


## How far along a locked achievement is: "3/10" for small goals, "42%" for big ones (money, time, distance).
static func _progress(a: Dictionary) -> String:
	var goal := maxi(int(a.get("goal", 1)), 1)
	var have := clampi(int(a.get("have", 0)), 0, goal)
	if goal <= SMALL_GOAL:
		return "%d/%d" % [mini(have, goal - 1), goal]   # not earned yet: never shows as complete
	return "%d%%" % clampi(floori(have * 100.0 / goal), 0, 99)


func _row(ui, glyph: StringName, title: String, sub: String, value: float, unit: String) -> Control:
	var colour := CHIP_ZERO if value <= 0.0 else (CHIP_MONEY if unit == "money" else CHIP_PLAIN)
	return _Row.make(ui, glyph, title, sub, _format(value, unit), colour, Callable())


## "First Last, since 7 Dec 2026" (the row's start: the character's first counted moment).
func _header(char_name: String, since: int) -> String:
	if since <= 0:
		return char_name if char_name != "" else hood.t("Your character in numbers.")
	return ("%s, " % char_name if char_name != "" else "") + hood.t("since") + " " + _date(since)


## "7 Dec 2026" (UTC, as the server stores it).
static func _date(unix: int) -> String:
	var d := Time.get_date_dict_from_unix_time(unix)
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%d %s %d" % [int(d["day"]), months[clampi(int(d["month"]) - 1, 0, 11)], int(d["year"])]


## Numbers as a player reads them: $1,250 / 3h 12m / 4.2 km / 1,024.
static func _format(value: float, unit: String) -> String:
	match unit:
		"money":
			return "$" + _thousands(roundi(value))
		"seconds":
			var s := roundi(value)
			if s < 60:
				return "%ds" % s
			var h := s / 3600
			var m := (s % 3600) / 60
			return "%dh %02dm" % [h, m] if h > 0 else "%dm" % m
		"metres":
			if value < 1000.0:
				return "%d m" % roundi(value)
			return ("%.1f km" % (value / 1000.0)) if value < 100000.0 else ("%s km" % _thousands(roundi(value / 1000.0)))
	if value != floorf(value):
		return "%.1f" % value
	return _thousands(roundi(value))


static func _thousands(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out
