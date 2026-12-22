extends Node
## Services app on the in-game phone (v0.2.104; it was the Statistics app and keeps its id `hood_rp_stats` and icon
## slot, so the phone keeps nine icons). MIT, by Rekington. Design: docs/services.md and docs/phone_redesign.md section
## 3. Drawn with the phone kit (phone_row.gd, docs/phone_kit.md). It only asks and shows; the server decides everything.
##
## The first page, in order:
## 1. The panic button, full width (feature `service_calls`, server modules/service_calls.gd): one press sends an
##    emergency call with your position to police on duty. Under it "Call a dispatch" while an officer has dispatch mode
##    on (shared value `police_dispatch` {on}; request `police` {op: call_dispatch}), and what is going on now: your open
##    call with Cancel, the last call's closing reason, your taxi.
## 2. One summon button per service in a grid, most used first (summons()): Taxi (views/taxi_app.gd rider_rows), Police
##    (a typed report, sent with your position), Courier (feature `courier_hire`: how to book a bag to your bank, and
##    your bookings). Past nine the least used go behind More.
## 3. Careers (views/careers.gd, drawn in this page through `embed`; the Jobs app's licence row opens it here),
##    Statistics and Achievements (feature `statistics`, server modules/statistics.gd; your own, never shown on another
##    phone), and your Medical record (J50, feature `medical`, parts/medical.gd: your own, with what you owe).
## Police officers on duty see open calls in the Police app under "Calls for service" (views/police.gd add_section);
## tapping one opens this app on that call (open_call): Accept (become the lead), Join, show on map, and End the case
## with a reason (presets or typed) for the lead. Back returns to the Police app.
##
## Requests: `service_call` {op: state | panic | report {text} | cancel | accept {id} | join {id} | end {id, reason}}
## -> `service_state`; `courier_hire` {op: state | withdraw {id}} -> `courier_hire_state`; `stats_get` {}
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
const REPORT_MIN := 10
const REPORT_MAX := 400
const REASON_MAX := 80
## Short reasons the lead can end a case with (or type their own).
const END_REASONS := ["Resolved on scene", "Arrest made", "False alarm", "Caller not found", "Handed to EMS"]
const GREEN := Color(0.36, 0.86, 0.46)
const PLAIN := Color(0.92, 0.92, 0.86)
const RED := Color(0.86, 0.33, 0.30)
const YELLOW := Color(0.98, 0.80, 0.16)
## Summon buttons on the first page: past this the least used go behind More.
const SUMMON_MAX := 9
## Locked achievements with a goal up to this show "3/10"; bigger goals (money, time, distance) a percentage.
const SMALL_GOAL := 20
## The numbers with a line over time (J89, views/phone_chart.gd), on the Statistics page itself: the ones the server
## keeps one for (modules/number_history.gd STATS). The rest is behind GROUPS.
const CHARTED := ["money_earned", "money_spent", "jobs_done"]
const GROUPS := [["life", "Your life"], ["work", "Work"], ["money", "Money"], ["homes", "Homes"], ["travel", "Travel"],
	["law", "The law"], ["crime", "Crime"], ["other", "Other"]]
## Every number, in order: stat, label, group, and whether it shows at 0 too (the others once they are above 0). A stat
## the server sends that isn't here is in "other" under its own name.
const ROWS := [
	["money_earned", "Money earned", "", true],
	["money_spent", "Money spent", "", true],
	["jobs_done", "Jobs done", "", true],
	["playtime", "Playtime", "life", true],
	["sessions", "Visits", "life", true],
	["deaths", "Times down", "life", false],
	["cards_shown", "ID shown", "life", false],
	["messages_sent", "Texts sent", "life", false],
	["messages_received", "Texts received", "life", false],
	["job_earnings", "Earned from jobs", "work", false],
	["job_level_ups", "Job levels gained", "work", false],
	["taxi_fares", "Taxi fares driven", "work", false],
	["licences_bought", "Licences bought", "work", false],
	["licence_spend", "Spent on licences", "work", false],
	["items_sold", "Items sold", "money", false],
	["sales_earnings", "Earned from sales", "money", false],
	["bank_deposits", "Deposits", "money", false],
	["cash_deposited", "Cash deposited", "money", false],
	["bank_withdrawals", "Withdrawals", "money", false],
	["cash_withdrawn", "Cash withdrawn", "money", false],
	["rent_paid", "Rent paid", "homes", true],
	["places_leased", "Places leased", "homes", true],
	["lease_renewals", "Lease renewals", "homes", false],
	["leases_ended", "Leases ended", "homes", false],
	["doors_locked", "Doors locked", "homes", false],
	["distance_driven", "Distance driven", "travel", true],
	["distance_walked", "Distance on foot", "travel", true],
	["taxi_rides", "Taxi rides", "travel", false],
	["parking_tickets", "Parking tickets", "travel", false],
	["impounds", "Cars towed", "travel", false],
	["impound_fees_paid", "Pound fees", "travel", false],
	["tickets_received", "Tickets received", "law", false],
	["fines_paid", "Fines paid", "law", false],
	["times_arrested", "Times arrested", "law", false],
	["arrests", "Times arrested", "law", false],
	["felonies", "Felonies", "law", false],
	["tickets_written", "Tickets written", "law", false],
	["tickets_given", "Tickets written", "law", false],
	["arrests_made", "Arrests made", "law", false],
	["parking_tickets_given", "Parking tickets written", "law", false],
	["impounds_made", "Cars impounded", "law", false],
	["crimes_done", "Crimes done", "crime", false],
	["darkweb_signups", "Dark web sign-ups", "crime", false],
	["darkweb_contracts", "Dark web contracts", "crime", false],
	["darkweb_jobs", "Dark web jobs", "crime", false],
	["gangs_joined", "Gangs joined", "crime", false],
	["gangs_left", "Gangs left", "crime", false],
]


var hood
var net: Node
var _Row: GDScript
var _pages: Array[Dictionary] = []   # one per built phone: {page, ui, own, list, head, careers, key, wait}
var _answer := {}                    # the last `stats` answer
var _svc := {}                       # the last `service_state`
var _svc_ms := 0                     # when it came: the panic button's wait counts down from there
var _hires := {}                     # the last `courier_hire_state`
## "" the first page; "taxi", "report" (Police), "couriers", "more", "careers", "achievements", "numbers",
## "numbers/<group>", "medical", "medical/older"; officers: "call", "end".
var _view := ""
var _pending := ""                   # the view to show when the app opens next (open_careers, open_call, search)
var _opened := false                 # _on_open ran since the search asked for this app
var _from_other := false             # this view was opened from another app (Jobs, Police): Back returns there
var _call_id := ""                   # the call open on the "call" page
var _report := ""                    # the report being typed
var _reason := ""                    # the end reason being typed
var _locked_tab := false             # Achievements shows the locked ones
var _waiting := false
var _to_top := false                 # the next drawing starts at the top of the list
var _ask_left := 0.0
var _svc_left := 0.0
var _svc_asked_ms := -100000
var _taxi_hooked := false
var _via_settings := false           # Statistics or Achievements was opened from SETTINGS AND STATISTICS: Back goes there
var _computing_hooked := false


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
		if key == "features" or key == "police_dispatch":
			_refresh())
	net.active_changed.connect(func(_on: bool) -> void:
		_answer = {}
		_svc = {}
		_hires = {}
		_waiting = false
		_view = ""
		_stop_typing()
		_refresh())
	var medical := _medical()
	if medical != null:
		medical.connect(&"changed", _refresh)
	_hook_police.call_deferred()
	_add_to_search.call_deferred()
	var prefs := _prefs()   # parts/phone_settings.gd (F12.1), loaded before the views
	if prefs != null:
		prefs.connect(&"changed", _refresh)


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
	for entry: Dictionary in _pages:
		var wait: Variant = entry.get("wait")
		if not is_instance_valid(wait) or not wait is Label:
			continue
		var left := _panic_wait()
		if left <= 0:
			_refresh()
			return
		(wait as Label).text = _wait_text(left)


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


# ------------------------------------------------------------------ quick search

func _add_to_search() -> void:
	var search: Variant = Engine.get_meta(&"hood_rp_phone_search") if Engine.has_meta(&"hood_rp_phone_search") else null
	if search is Object and is_instance_valid(search):
		(search as Object).call(&"add_source", "services", _search_rows)


## The app's pages for the quick search: only what this player can open now. They open a page, nothing is sent.
func _search_rows() -> Array:
	var rows: Array = []   # [id, title, words, view]
	if _calls_on():
		rows.append(["services_panic", "Panic button", "police help call emergency", ""])
		rows.append(["services_report", "Report a problem", "police help call", "report"])
	if _dispatch_on():
		rows.append(["services_dispatch", "Call a dispatch", "police officer help", ""])
	if net.feature_on("taxi") and _taxi() != null and _shown("services_taxi"):
		rows.append(["services_taxi", "Call a taxi", "cab lift ride", "taxi"])
	if net.feature_on("courier_hire") and _shown("services_couriers"):
		rows.append(["services_couriers", "Hire a courier", "courier hires send a bag bank", "couriers"])
	if _computing() != null and bool(_computing().call(&"live")):
		rows.append(["services_computing", "Computing Services", "lssmd computer network printer tech help", "computing"])
	if net.feature_on("careers") and _careers_view() != null and _shown("services_careers"):
		rows.append(["services_careers", "Careers", "licence licences police", "careers"])
	if _medical_on() and _shown("services_medical"):
		rows.append(["services_medical", "Medical record", "doctor medic injury ems bill", "medical"])
	if _settings_on():
		rows.append(["services_settings", "Settings and statistics", "settings phone hide show stats", "settings"])
		rows.append(["services_phone", "Your phone", "settings hide show parts apps", "settings/phone"])
	if net.feature_on(FEATURE):
		rows.append(["services_numbers", "Statistics", "stats numbers", "numbers"])
		rows.append(["services_achievements", "Achievements", "earned locked", "achievements"])
	var out: Array = []
	for r: Array in rows:
		out.append({"id": r[0], "title": hood.t(r[1]), "words": r[2], "app": APP_ID,
			"go": _go_from_search.bind(String(r[3]))})
	return out


func _go_from_search(phone, view: String) -> void:
	_opened = false
	_open_from(phone, "", view, Callable())
	if not _opened:   # the app was already in front: nothing opened it again
		_pending = ""
		_show(view)


# ------------------------------------------------------------------ phone hooks

func _build(page: VBoxContainer, ui) -> void:
	# Our own column (header, list) and Careers' column (views/careers.gd embed): one shows at a time.
	var own := VBoxContainer.new()
	own.size_flags_vertical = Control.SIZE_EXPAND_FILL
	own.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(own)
	var head: Control = _Row.header(hood.t("Services"))
	own.add_child(head)
	var list: VBoxContainer = _Row.column(_Row.list(ui, own))
	var careers_box := VBoxContainer.new()
	careers_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	careers_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	careers_box.visible = false
	page.add_child(careers_box)
	var careers: Object = _careers_view()
	if careers != null and careers.has_method(&"embed"):
		careers.call(&"embed", careers_box, ui)
	page.add_child(_Row.back_hint(ui))
	var entry := {"page": page, "ui": ui, "own": own, "list": list, "head": head, "careers": careers_box, "key": 0,
		"wait": null}
	_pages.append(entry)
	_fill(entry)


func _on_open(_page: Control, _phone) -> void:
	_stop_typing()
	_opened = true
	_via_settings = false
	_view = _pending
	_from_other = _pending != ""
	_pending = ""
	_to_top = true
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
	if _view.begins_with("numbers/"):
		_show("numbers")
		return true
	if _view.begins_with("settings/"):   # F12.1: one screen back
		_show(_view.get_slice("/", 0) if _view.count("/") == 1 else "settings/phone")
		return true
	if _view in ["numbers", "achievements"] and _via_settings and _settings_on():
		_via_settings = false
		_show("settings")
		return true
	if _view == "medical/older":
		_show("medical")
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
	_to_top = true
	match view:
		"careers":
			_open_careers_section()
		"couriers":
			net.request("courier_hire", {"op": "state"})
		"taxi":
			if _taxi() != null:
				_taxi().call(&"ask")
		"computing":
			if _computing() != null:
				_computing().call(&"ask")
		"medical":
			if _medical_on():
				_medical().call(&"open_mine")
	_refresh()


func _open_careers_section() -> void:
	var careers: Object = _careers_view()
	if careers != null and careers.has_method(&"open_careers"):
		careers.call(&"open_careers")


## views/taxi_app.gd (the rider's rows), or null. Its `changed` redraws this app.
func _taxi() -> Object:
	var v: Variant = Engine.get_meta(&"hood_rp_taxi") if Engine.has_meta(&"hood_rp_taxi") else null
	if not is_instance_valid(v) or not v is Object:
		return null
	if not _taxi_hooked and (v as Object).has_signal(&"changed"):
		(v as Object).connect(&"changed", func() -> void:
			if _view == "" or _view == "taxi":
				_refresh())
		_taxi_hooked = true
	return v


## views/computing.gd (F11.2, Computing Services and the LSSMD), or null. Its `changed` redraws this app.
func _computing() -> Object:
	var v: Variant = Engine.get_meta(&"hood_rp_computing") if Engine.has_meta(&"hood_rp_computing") else null
	if not is_instance_valid(v) or not v is Object:
		return null
	if not _computing_hooked and (v as Object).has_signal(&"changed"):
		(v as Object).connect(&"changed", func() -> void:
			if _view == "" or _view == "computing":
				_refresh())
		_computing_hooked = true
	return v


## parts/medical.gd (loaded before the views), or null.
func _medical() -> Object:
	return Engine.get_meta(&"hood_rp_medical") if Engine.has_meta(&"hood_rp_medical") else null


func _medical_on() -> bool:
	return _medical() != null and bool(_medical().call(&"on"))


func _careers_view() -> Object:
	return Engine.get_meta(&"hood_rp_careers_view") if Engine.has_meta(&"hood_rp_careers_view") else null


# ------------------------------------------------------------------ server

## Calls to the police work on this server.
func _calls_on() -> bool:
	return net.feature_on("service_calls") and net.feature_on("police")


## An officer has dispatch mode on (shared value `police_dispatch` {on}, owner: the server's police).
func _dispatch_on() -> bool:
	var value: Variant = net.shared("police_dispatch", {})
	return value is Dictionary and bool((value as Dictionary).get("on", false))


func _call_dispatch() -> void:
	if not net.request("police", {"op": "call_dispatch"}):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)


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
		taxi.call(&"ask")   # the Taxi page (throttled there)
	if net.feature_on("courier_hire"):
		net.request("courier_hire", {"op": "state"})
	if _computing() != null:
		_computing().call(&"ask")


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
	_svc_ms = Time.get_ticks_msec()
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
	if _view == "couriers" or _view == "":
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
	_to_top = false


## What the page shows, as a number: it is drawn again only when this changes. Ages count in minutes, as they show.
func _key() -> int:
	var parts: Array = [net.active, _view, _typing(), net.shared("features", {}), _prefs_key()]
	match _view:
		"":
			parts.append_array([_calls_key(), _panic_wait() > 0, _dispatch_on(), _taxi_line(), _live_hires(), _earned(),
				_achievements().size(), _medical_on()])
			if _computing() != null:
				parts.append_array([_computing().call(&"live"), _computing().call(&"chip")])
		"taxi":
			parts.append(String(_taxi().call(&"key")) if _taxi() != null else "")
		"report":
			parts.append(_report)
		"medical", "medical/older":
			if _medical_on():
				parts.append_array([_medical().call(&"patient_note"), _medical().call(&"patient_rows", _view != "medical"),
					_medical().call(&"older_count")])
		"couriers":
			parts.append(_hires)
		"computing":
			parts.append(String(_computing().call(&"key")) if _computing() != null else "")
		"call", "end":
			parts.append_array([_calls_key(), _call_id, _reason])
		"settings":
			parts.append_array([_answer.get("achievements", []), _police_phone()])
		_:
			parts.append_array([_answer, _waiting, _locked_tab, _police_phone()])
	return str(parts).hash()


func _calls_key() -> Dictionary:
	var out: Dictionary = _svc.duplicate(true)
	out.erase("cooldown")
	var all: Array = [out.get("mine"), out.get("ended")]
	if out.get("calls") is Array:
		all.append_array(out["calls"])
	for c: Variant in all:
		if c is Dictionary and (c as Dictionary).has("ago"):
			(c as Dictionary)["ago"] = int((c as Dictionary)["ago"]) / 60
	return out


func _fill(entry: Dictionary) -> void:
	var careers: bool = _view == "careers" and _careers_view() != null
	(entry["own"] as Control).visible = not careers
	(entry["careers"] as Control).visible = careers
	var list: VBoxContainer = entry["list"]
	if _to_top:
		var scroll := list.get_parent().get_parent() as ScrollContainer
		if scroll != null:
			scroll.scroll_vertical = 0
	var key := _key()
	if int(entry["key"]) == key:
		return
	entry["key"] = key
	entry["wait"] = null
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	if careers:
		return
	_Row.set_header(entry["head"], hood.t(_title()))
	if not net.active:
		_note(list, "Services work on HOOD RP servers only.")
		return
	match _view:
		"":
			_fill_front(entry, list)
		"more":
			list.add_child(_Row.grid(_split(summons())[1]))
		"taxi":
			_fill_taxi(entry["ui"], list)
		"report":
			_fill_report(entry)
		"couriers":
			_fill_couriers(list)
		"computing":
			_fill_computing(entry["ui"], list)
		"medical", "medical/older":
			_fill_medical(list)
		"call":
			_fill_call(list)
		"end":
			_fill_end(entry)
		"settings":
			_fill_settings(list)
		_:
			if _view.begins_with("settings/"):
				_fill_phone(list)
			else:
				_fill_stats(list)


func _title() -> String:
	match _view:
		"more":
			return "More services"
		"taxi":
			return "Taxi"
		"report":
			return "Police"
		"couriers":
			return "Courier"
		"computing":
			return "Computing"
		"medical", "medical/older":
			return "Medical record"
		"call":
			return "Call for service"
		"end":
			return "End the case"
		"achievements":
			return "Achievements"
		"numbers":
			return "Statistics"
		"settings":
			return "SETTINGS AND STATISTICS"
		"settings/phone":
			return "Your phone"
	if _view.begins_with("settings/phone/"):
		return _app_name(_view.trim_prefix("settings/phone/"))
	for group: Array in GROUPS:
		if _view == "numbers/" + String(group[0]):
			return String(group[1])
	return "Services"


func _note(list: VBoxContainer, text: String) -> void:
	list.add_child(_Row.para(hood.t(text)))


# ------------------------------------------------------------------ the first page

func _fill_front(entry: Dictionary, list: VBoxContainer) -> void:
	if _calls_on():
		var panic: Button = _Row.action(hood.t("Panic button"), func() -> void: _send("panic"), RED, true)
		panic.name = "Panic"
		list.add_child(panic)
		_fill_wait(entry, list)
	if _dispatch_on():
		var dispatch: Button = _Row.action(hood.t("Call a dispatch"), _call_dispatch)
		dispatch.name = "Dispatch"
		list.add_child(dispatch)
	if _calls_on():
		_fill_mine(list)
	var line := _taxi_line()
	if not line.is_empty():
		var ride: Button = _Row.row(String(line["title"]), String(line["value"]), line["colour"], _show.bind("taxi"))
		ride.name = "Ride"
		list.add_child(ride)
	var front: Array = _split(summons())[0]
	if not front.is_empty():
		var grid: Control = _Row.grid(front)
		grid.name = "Summons"
		list.add_child(grid)
	var rows: Array = []   # [view, title, value]
	if net.feature_on("careers") and _careers_view() != null and _shown("services_careers"):
		rows.append(["careers", "Careers", ""])
	if _settings_on():
		rows.append(["settings", "Settings and statistics", ""])   # F12.1: Statistics and Achievements are inside
	elif net.feature_on(FEATURE):
		var all := _achievements().size()
		rows.append(["numbers", "Statistics", ""])
		rows.append(["achievements", "Achievements", "%d/%d" % [_earned(), all] if all > 0 else ""])
	if _medical_on() and _shown("services_medical"):
		rows.append(["medical", "Medical record", ""])
	if rows.is_empty():
		return
	list.add_child(_Row.head(hood.t("Your record")))
	for r: Array in rows:
		var btn: Button = _Row.row(hood.t(r[1]), String(r[2]), PLAIN, _show.bind(String(r[0])))
		btn.name = "Open_" + String(r[0])
		list.add_child(btn)


## Your own medical record, newest first; past the first few the rest is behind Older.
func _fill_medical(list: VBoxContainer) -> void:
	var medical := _medical()
	if not _medical_on():
		_note(list, "There are no medical records on this server.")
		return
	var older := _view != "medical"
	var note := String(medical.call(&"patient_note"))
	if note != "":
		_note(list, note)
	for r: Dictionary in medical.call(&"patient_rows", older):
		list.add_child(_Row.row(String(r["title"]), String(r["value"]), r["colour"], Callable(), String(r["detail"])))
	if not older and int(medical.call(&"older_count")) > 0:
		var more: Button = _Row.row(hood.t("Older"), str(medical.call(&"older_count")), PLAIN, _show.bind("medical/older"))
		more.name = "Older"
		list.add_child(more)


## One button per service a player can summon here, most used first: [{id, title, press}]. A service the server has no
## way to summon (an electrician, a medic) has no button.
func summons() -> Array:
	var out: Array = []
	if net.feature_on("taxi") and _taxi() != null and _shown("services_taxi"):
		out.append({"id": "Taxi", "title": hood.t("Taxi"), "press": _show.bind("taxi")})
	if _calls_on():
		out.append({"id": "Police", "title": hood.t("Police"), "press": _show.bind("report")})
	if net.feature_on("courier_hire") and (_shown("services_couriers") or _live_hires() > 0):
		var entry := {"id": "Courier", "title": hood.t("Courier"), "press": _show.bind("couriers")}
		if _live_hires() > 0:
			entry["parts"] = [[hood.t("%d booked") % _live_hires(), YELLOW]]
		out.append(entry)
	if _computing() != null and bool(_computing().call(&"live")):
		var computing := {"id": "Computing", "title": hood.t("Computing"), "press": _show.bind("computing")}
		var chip: Array = _computing().call(&"chip")
		if chip.size() == 2:
			computing["parts"] = [chip]
		out.append(computing)
	return out


## [the first page's buttons, what is behind More]: up to SUMMON_MAX all show, past that the last one is More.
func _split(entries: Array) -> Array:
	if entries.size() <= SUMMON_MAX:
		return [entries, []]
	var front := entries.slice(0, SUMMON_MAX - 1)
	front.append({"id": "More", "title": hood.t("More"), "press": _show.bind("more")})
	return [front, entries.slice(SUMMON_MAX - 1)]


func _taxi_line() -> Dictionary:
	if not net.feature_on("taxi") or _taxi() == null:
		return {}
	return _taxi().call(&"rider_line")


## Seconds before the panic button works again, 0 = now.
func _panic_wait() -> int:
	if _svc.get("mine") is Dictionary:
		return 0   # your open call shows instead
	return maxi(int(_svc.get("cooldown", 0)) - (Time.get_ticks_msec() - _svc_ms) / 1000, 0)


func _wait_text(left: int) -> String:
	return hood.t("Panic button ready in %d s") % left


func _fill_wait(entry: Dictionary, list: VBoxContainer) -> void:
	var left := _panic_wait()
	if left <= 0:
		return
	var label: Label = _Row.para(_wait_text(left), PhoneWindow.DIM)
	entry["wait"] = label
	list.add_child(label)


## Your open call to the police with Cancel, or how the last one closed.
func _fill_mine(list: VBoxContainer) -> void:
	var mine: Dictionary = _svc.get("mine", {}) if _svc.get("mine") is Dictionary else {}
	var ended: Dictionary = _svc.get("ended", {}) if _svc.get("ended") is Dictionary else {}
	if not mine.is_empty():
		var accepted := String(mine.get("state", "")) == "accepted"
		var detail: String = _ago(int(mine.get("ago", 0)))
		if accepted:
			detail = hood.t("%s is on the way") % String(mine.get("lead", ""))
			if int(mine.get("officers", 0)) > 1:
				detail += ", " + hood.t("%d officers") % int(mine.get("officers", 0))
		list.add_child(_Row.row(hood.t("Your panic call") if String(mine.get("kind", "")) == "panic" else hood.t("Your report"),
			hood.t("Answered") if accepted else hood.t("Waiting"), GREEN if accepted else YELLOW, Callable(), detail))
		list.add_child(_Row.action(hood.t("Cancel the call"), func() -> void: _send("cancel")))
	elif not ended.is_empty():
		list.add_child(_Row.row(hood.t("Last call closed"), "", PLAIN, Callable(), String(ended.get("reason", ""))))


func _fill_taxi(ui, list: VBoxContainer) -> void:
	var taxi := _taxi()
	if taxi == null or not net.feature_on("taxi"):
		_note(list, "Player taxis are switched off on this server.")
		return
	for node: Variant in taxi.call(&"rider_rows", ui):
		if node is Control:
			list.add_child(node)


## The Computing page: views/computing.gd draws it (F11.2).
func _fill_computing(ui, list: VBoxContainer) -> void:
	var computing := _computing()
	if computing == null or not bool(computing.call(&"live")):
		_note(list, "Computing Services are switched off on this server.")
		return
	for node: Variant in computing.call(&"rows", ui):
		if node is Control:
			list.add_child(node)


# ------------------------------------------------------------------ police: caller side

func _fill_report(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	if not _calls_on():
		_note(list, "Calls to the police are switched off on this server.")
		return
	_note(list, "Say what happened. Your position is sent with it.")
	list.add_child(_text_box(entry["page"], _report, "Tap here: what, who, where", _report_key))
	list.add_child(_Row.row(hood.t("Letters"), "%d/%d" % [_report.length(), REPORT_MAX], PhoneWindow.DIM))
	var enough := _report.strip_edges().length() >= REPORT_MIN
	list.add_child(_Row.action(hood.t("Send to the police"), _send_report, GREEN if enough else PhoneWindow.DIM))
	if _report != "":
		list.add_child(_Row.action(hood.t("Clear"), _clear_report))


func _clear_report() -> void:
	_report = ""
	_refresh()


func _send_report() -> void:
	_stop_typing()
	if _report.strip_edges().length() < REPORT_MIN:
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
		var detail := _where(call) + ", " + _ago(int(call.get("ago", 0)))
		detail += ", " + (hood.t("lead: %s") % lead if lead != "" else hood.t("nobody on it"))
		var state := "New"
		var colour := RED
		if bool(call.get("lead_me", false)):
			state = "Lead"
			colour = GREEN
		elif bool(call.get("joined_me", false)):
			state = "Joined"
			colour = PLAIN
		elif lead != "" and not bool(call.get("lead_gone", false)):
			state = "Join"
			colour = YELLOW
		var id := String(call.get("id", ""))
		out.append(_Row.row((hood.t("Panic: %s") if panic else hood.t("Report: %s")) % String(call.get("caller", "")),
			hood.t(state), colour, func() -> void: open_call(ui.phone, id), detail))
	return out


func _call(id: String) -> Dictionary:
	for c: Variant in (_svc.get("calls", []) as Array):
		if c is Dictionary and String((c as Dictionary).get("id", "")) == id:
			return c
	return {}


func _fill_call(list: VBoxContainer) -> void:
	var call := _call(_call_id)
	if call.is_empty():
		_note(list, "This call is closed." if bool(_svc.get("officer", false)) else "Only police on duty see calls.")
		return
	var panic := String(call.get("kind", "")) == "panic"
	var lead := String(call.get("lead", ""))
	list.add_child(_Row.row(String(call.get("caller", "")), hood.t("Panic") if panic else hood.t("Report"),
		RED if panic else YELLOW, Callable(), _ago(int(call.get("ago", 0)))))
	if String(call.get("text", "")) != "":
		list.add_child(_Row.para(String(call["text"])))
	list.add_child(_Row.row(hood.t("Where"), hood.t("Map"), PLAIN, _mark.bind(call.get("at", [])), _where(call)))
	list.add_child(_Row.row(hood.t("Officers on it"), str(int(call.get("officers", 0))), PLAIN, Callable(),
		hood.t("Lead: %s") % lead if lead != "" else ""))
	var id := String(call.get("id", ""))
	if bool(call.get("lead_me", false)):
		list.add_child(_Row.action(hood.t("End the case"), _start_end, RED))
	elif lead == "" or bool(call.get("lead_gone", false)):
		list.add_child(_Row.action(hood.t("Accept"), _send.bind("accept", {"id": id}), GREEN))
	elif not bool(call.get("joined_me", false)):
		list.add_child(_Row.action(hood.t("Join %s") % lead, _send.bind("join", {"id": id}), YELLOW))
	else:
		_note(list, "You are on this call. The lead ends it.")


func _start_end() -> void:
	_reason = ""
	_show("end")


func _fill_end(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	var call := _call(_call_id)
	if call.is_empty() or not bool(call.get("lead_me", false)):
		_note(list, "This call is closed.")
		return
	_note(list, "Why is it done?")
	for r: String in END_REASONS:
		list.add_child(_Row.row(hood.t(r), "", PLAIN, _end_case.bind(r)))
	list.add_child(_text_box(entry["page"], _reason, "Tap here: type a reason", _reason_key))
	if _reason.strip_edges().length() >= 3:
		list.add_child(_Row.action(hood.t("End with my reason"), func() -> void: _end_case(_reason.strip_edges()), RED))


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


func _send_key() -> String:
	var view: Variant = Engine.get_meta(&"hood_rp_cases") if Engine.has_meta(&"hood_rp_cases") else null
	return String((view as Object).call(&"send_key_text")) if is_instance_valid(view) else "U"


func _live_hires() -> int:
	return _customer_rows().filter(func(c: Dictionary) -> bool:
		return String(c.get("state", "")) in ["posted", "active"]).size()


func _fill_couriers(list: VBoxContainer) -> void:
	if _hires.is_empty():
		_note(list, "Loading...")
		return
	if not bool(_hires.get("on", false)):
		_note(list, "Courier hires are off on this server.")
		return
	_note(list, "A courier takes your case to the bank. The fee is held until it arrives.")
	_note(list, "To book one, go to your case and press %s. The price comes up first." % _send_key())
	if net.feature_on("cargo_cases") and Engine.has_meta(&"hood_rp_jobs"):
		list.add_child(_Row.action(hood.t("My cases"), _open_my_cases))
	list.add_child(_Row.head(hood.t("Your bookings")))
	var rows := _customer_rows()
	if rows.is_empty():
		_note(list, "No bookings yet.")
	for c: Dictionary in rows:
		var state := String(c.get("state", ""))
		var posted := state == "posted"
		var detail: String = "$%d, %s, " % [int(c.get("fee", 0)), hood.t(String(c.get("pays", "")))]
		detail += _hire_words(state, bool(c.get("moved", false)), int(c.get("minutes_left", 0)))
		list.add_child(_Row.row(hood.t("%s to the bank") % String(c.get("name", "Case")),
			hood.t("Withdraw") if posted else hood.t(state.capitalize()), YELLOW if posted else PhoneWindow.DIM,
			_withdraw.bind(String(c.get("id", ""))) if posted else Callable(), detail))


func _withdraw(id: String) -> void:
	net.request("courier_hire", {"op": "withdraw", "id": id})


## The Courier's My cases page in Jobs (views/jobs_levels.gd open_page), where a delivery is booked.
func _open_my_cases() -> void:
	var jobs: Variant = Engine.get_meta(&"hood_rp_jobs") if Engine.has_meta(&"hood_rp_jobs") else null
	if is_instance_valid(jobs) and (jobs as Object).has_method(&"open_page"):
		(jobs as Object).call(&"open_page", "courier", "cases", true, _back_to_couriers)


## Back from My cases: this app again, on the page it was opened from.
func _back_to_couriers() -> void:
	_open_from(UIManager.find_window(&"phone"), "", "couriers", Callable())


## views/cases.gd state_words, so the Jobs app and this page say the same.
func _hire_words(state: String, moved: bool, minutes: int) -> String:
	var view: Variant = Engine.get_meta(&"hood_rp_cases") if Engine.has_meta(&"hood_rp_cases") else null
	if is_instance_valid(view) and (view as Object).has_method(&"state_words"):
		return String((view as Object).call(&"state_words", state, moved, minutes))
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
func _text_box(page: Control, text: String, placeholder: String, on_key: Callable) -> Control:
	var typing := _typing()
	var box := PanelContainer.new()
	box.name = "TextBox"
	box.add_theme_stylebox_override("panel", _Row.frame_box(PhoneWindow.BG, PhoneWindow.FG if typing else PhoneWindow.OUTLINE,
		_Row.BORDER_KEY if typing else _Row.BORDER))
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	var shown := text + ("_" if typing else "")
	var label: Label = _Row.para(shown if shown != "" else hood.t(placeholder), PhoneWindow.FG if shown != "" else PhoneWindow.DIM)
	label.custom_minimum_size = Vector2(0, 54)
	box.add_child(label)
	box.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			box.accept_event()
			_start_typing(page, on_key))
	return box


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


# ------------------------------------------------------------------ statistics and achievements

func _achievements() -> Array:
	return _answer.get("achievements", []) if _answer.get("achievements") is Array else []


func _earned() -> int:
	return _achievements().filter(func(a) -> bool: return a is Dictionary and bool(a.get("earned", false))).size()


func _fill_stats(list: VBoxContainer) -> void:
	if not net.feature_on(FEATURE):
		_note(list, "Statistics are off on this server.")
	elif _answer.is_empty():
		_note(list, "Loading..." if _waiting else "No numbers yet.")
	elif not bool(_answer.get("ok", false)):
		_note(list, String(_answer.get("reason", "No numbers yet.")))
	elif _view == "achievements":
		_fill_achievements(list)
	elif _view == "numbers":
		_fill_numbers(list)
	else:
		for row: Dictionary in _numbers(_view.trim_prefix("numbers/")):
			list.add_child(_number_row(row))


## Two lists: the earned ones, newest first, and the locked ones in catalogue order with how to earn them.
func _fill_achievements(list: VBoxContainer) -> void:
	var all: Array = _achievements().filter(func(a) -> bool: return a is Dictionary)
	var earned: Array = all.filter(func(a: Dictionary) -> bool: return bool(a.get("earned", false)))
	var locked: Array = all.filter(func(a: Dictionary) -> bool: return not bool(a.get("earned", false)))
	earned.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("at", 0)) > int(b.get("at", 0)))
	list.add_child(_Row.grid([
		{"id": "Earned", "title": hood.t("Earned"), "parts": [[str(earned.size()), GREEN]], "selected": not _locked_tab,
			"press": _pick_tab.bind(false)},
		{"id": "Locked", "title": hood.t("Locked"), "parts": [[str(locked.size()), PhoneWindow.DIM]], "selected": _locked_tab,
			"press": _pick_tab.bind(true)}], {"columns": 2}))
	if _locked_tab:
		for a: Dictionary in locked:
			list.add_child(_Row.row(hood.t(String(a.get("name", ""))), _progress(a), YELLOW, Callable(),
				hood.t(String(a.get("how", "")))))
		return
	if earned.is_empty():
		_note(list, "Nothing earned yet. Locked says how.")
	for a: Dictionary in earned:
		var when := int(a.get("at", 0))
		list.add_child(_Row.row(hood.t(String(a.get("name", ""))), _date(when) if when > 0 else "", GREEN, Callable(),
			hood.t(String(a.get("how", "")))))


func _pick_tab(locked: bool) -> void:
	_locked_tab = locked
	_to_top = true
	_refresh()


## The three numbers with a graph, then a button per group that has something in it.
func _fill_numbers(list: VBoxContainer) -> void:
	list.add_child(_Row.para(_header(String(_answer.get("name", "")), int(_answer.get("since", 0))), PhoneWindow.DIM))
	for row: Dictionary in _numbers(""):
		list.add_child(_number_row(row))
		var stat := String(row["id"])
		if CHARTED.has(stat):
			list.add_child(_Row.chart("stat:" + stat, {"unit": "money" if String(row["unit"]) == "money" else "count",
				"neutral": stat == "money_spent", "value": float(row["value"]), "height": 64}))
	var groups: Array = []
	for group: Array in GROUPS:
		if not _numbers(String(group[0])).is_empty():
			groups.append({"id": "Group_" + String(group[0]), "title": hood.t(String(group[1])),
				"press": _show.bind("numbers/" + String(group[0]))})
	if not groups.is_empty():
		list.add_child(_Row.grid(groups))


## The numbers of one group that show now: [{id, title, value, unit}]. A police phone has no crime, Dark web or gang
## numbers (the server leaves them out too).
func _numbers(group: String) -> Array:
	var values: Dictionary = _answer.get("values", {}) if _answer.get("values") is Dictionary else {}
	var units: Dictionary = _answer.get("units", {}) if _answer.get("units") is Dictionary else {}
	var police := _police_phone()
	var known := {}
	var out: Array = []
	for row: Array in ROWS:
		var stat := String(row[0])
		known[stat] = true
		var value := float(values.get(stat, 0))
		if String(row[2]) != group or (value <= 0.0 and not bool(row[3])) or (police and _illegal_stat(stat)):
			continue
		out.append({"id": stat, "title": hood.t(String(row[1])), "value": value, "unit": String(units.get(stat, "count"))})
	if group != "other":
		return out
	var extra: Array = values.keys().filter(func(k) -> bool: return not known.has(String(k)))
	extra.sort()
	for k: Variant in extra:
		var stat := String(k)
		if float(values[k]) > 0.0 and not (police and _illegal_stat(stat)):
			out.append({"id": stat, "title": stat.replace("_", " ").capitalize(), "value": float(values[k]),
				"unit": String(units.get(k, "count"))})
	return out


func _number_row(row: Dictionary) -> Control:
	var value := float(row["value"])
	var unit := String(row["unit"])
	var colour: Color = PhoneWindow.DIM if value <= 0.0 else (GREEN if unit == "money" else PLAIN)
	return _Row.row(String(row["title"]), _format(value, unit), colour)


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


## "First Last, since 7 Dec 2026" (the row's start: the character's first counted moment).
func _header(char_name: String, since: int) -> String:
	if since <= 0:
		return char_name if char_name != "" else hood.t("Your character in numbers.")
	return ("%s, " % char_name if char_name != "" else "") + hood.t("since") + " " + _date(since)


## "7 Dec 2026" (UTC, as the server stores it).
static func _date(unix: int) -> String:
	var d: Dictionary = Time.get_date_dict_from_unix_time(unix)
	var city: Variant = Engine.get_meta(&"hood_rp_city_date", null)   # ../city_date.gd, put there by parts/city_date.gd
	if city != null and bool(city.on()):
		d = city.unix_dict(unix, d)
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


# ------------------------------------------------------------------ settings and statistics (F12.1)

## The apps whose parts a player can hide, in the order the page lists them: [app, name].
const SETTING_APPS := [["economy", "Economy"], ["contacts", "Contacts"], ["services", "Services"]]


## parts/phone_settings.gd, or null.
func _prefs() -> Object:
	return Engine.get_meta(&"hood_rp_phone_settings") if Engine.has_meta(&"hood_rp_phone_settings") else null


func _prefs_key() -> String:
	return String(_prefs().call(&"key")) if _prefs() != null else ""


## Does this part of the phone show (always while the switch is off)?
func _shown(id: String) -> bool:
	return _prefs() == null or bool(_prefs().call(&"shown", id))


func _settings_on() -> bool:
	return net.feature_on("phone_settings") and _prefs() != null


func _app_name(app: String) -> String:
	for a: Array in SETTING_APPS:
		if String(a[0]) == app:
			return String(a[1])
	return "Your phone"


## SETTINGS AND STATISTICS: your phone, then your numbers and achievements.
func _fill_settings(list: VBoxContainer) -> void:
	if not _settings_on():
		_note(list, "Phone settings are off on this server.")
		return
	var rows: Array = []   # [view, title, value]
	var hidden := int(_prefs().call(&"hidden_count", "", _police_phone()))
	rows.append(["settings/phone", "Your phone", hood.t("%d hidden") % hidden if hidden > 0 else ""])
	if net.feature_on(FEATURE):
		var all := _achievements().size()
		rows.append(["numbers", "Statistics", ""])
		rows.append(["achievements", "Achievements", "%d/%d" % [_earned(), all] if all > 0 else ""])
	for r: Array in rows:
		var btn: Button = _Row.row(hood.t(r[1]), String(r[2]), PLAIN, _show_from_settings.bind(String(r[0])))
		btn.name = "Open_" + String(r[0]).replace("/", "_")
		list.add_child(btn)


func _show_from_settings(view: String) -> void:
	_via_settings = view in ["numbers", "achievements"]
	_show(view)


## Your phone: the apps, then one app's parts. A tap hides or shows a part; it is sent once and waits for the answer.
func _fill_phone(list: VBoxContainer) -> void:
	var prefs := _prefs()
	if not _settings_on():
		_note(list, "Phone settings are off on this server.")
		return
	if not bool(prefs.call(&"answered")):
		prefs.call(&"ask")
		_note(list, "Asking...")
		return
	var why := String(prefs.call(&"reason"))
	var police := _police_phone()
	if _view == "settings/phone":
		if why != "":
			_note(list, why)
		for a: Array in SETTING_APPS:
			var app := String(a[0])
			if (prefs.call(&"parts_of", app, police) as Array).is_empty():
				continue
			var n := int(prefs.call(&"hidden_count", app, police))
			var btn: Button = _Row.row(hood.t(String(a[1])), hood.t("%d hidden") % n if n > 0 else "", PLAIN,
				_show.bind("settings/phone/" + app))
			btn.name = "App_" + app
			list.add_child(btn)
		_note(list, "A hidden part leaves its app and the search. Calls, texts and police help always show.")
		return
	if why != "":
		_note(list, why)
	var waiting := String(prefs.call(&"sending"))
	for p: Dictionary in prefs.call(&"parts_of", _view.trim_prefix("settings/phone/"), police):
		var id := String(p.get("id", ""))
		var on := bool(prefs.call(&"shown", id))
		var value: String = hood.t("Sent...") if waiting == id else (hood.t("Shown") if on else hood.t("Hidden"))
		var press: Callable = Callable() if waiting != "" else _toggle.bind(id, not on)
		var btn: Button = _Row.row(hood.t(String(p.get("title", id))), value, GREEN if on else PhoneWindow.DIM, press)
		btn.name = "Part_" + id
		list.add_child(btn)


func _toggle(id: String, show: bool) -> void:
	var prefs := _prefs()
	if prefs != null and not bool(prefs.call(&"set_shown", id, show)):
		hood.ui.toast(hood.t("Not connected to an RP server."), 2)
