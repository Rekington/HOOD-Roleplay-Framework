extends Node
## Police app on the in-game phone (feature switch `police`; server: hood_rp_server modules/police.gd, design in
## docs/police.md), built from the phone kit (J55, docs/phone_kit.md). It only shows and asks; the server checks every
## request (who, on duty, distance between bodies, fines in range, cash).
##
## Every screen is data: screen() gives {title, status, rows} for the open `_mode`, draw() puts the rows on the kit, and
## _fill draws again only when something in it changed. Screens (`_mode`):
##   home     the duty button, calls for service (a hook of views/stats.gd), Reports (Ticket, Arrest, Search, Incident
##            log), Lookups (Plate lookup, People and records, Warrants, Missing radios), Department (one
##            button per category, DRILL_SECTIONS), Your own (My tickets, My record, Join), and at the bottom the
##            Station: the police car, the gear and the bank on the map. home_plan() is the same as data. A player who
##            is not an officer sees only Your own.
##   section  one category's page (_section_id: dispatch, bodycam, jobs, career, record or a hook id). Back: home
##   desk_kind, desk_who  a dispatcher (Sergeant and up, dispatch mode on) sends officers to a caller: what it is, then who
##   join     how long you sign up for, then the button
##   warrants, radios  the lookups' lists; a list over LIST_MAX opens by category first (_grouped, `_group`).
##            radios has Kill on each (op radio_kill), Report my radio (radio_lost) and New radio frequency with a second tap to confirm (radio_freq)
##   ticket, arrest, search, incident  players near the officer; pick one. ticket goes on to offence, then fine. search
##            needs cause (the server says) and opens found; incident goes on to incident_text (type it, Log it)
##   found    what the search turned up: Seize on each (op seize {search, row}). Nothing is taken unless the officer taps
##            it; a seizure may pay a city reward (police_result says)
##   incident_logs, jobs_done, bodycam  the officer's logs, completed jobs, and one bodycam incident
##   mine     my unpaid tickets and warrants; pick one to pay from pocket cash
##   check    the phone checking its owner (police_phone from the server): big words, game sounds, then home
##   ranks, roster, promote, promos, promo  the ladder, every officer (by rank when many; the Chief changes ranks), and the
##            promotion applications (Approve or Deny with a reason). Back: My career
##   teams, team, team_pick  fireteams (Captains and the Chief). Back: Job listings
##   orders*, ems*  made by views/police_jobs.gd and views/ems.gd (screen / back)
##   plates*  Plate lookup (on duty): drawn by views/plates.gd (fill_police / back), feature car_keys
## The phone's back button steps back through these one at a time (loader api/phone.gd `on_back`).
##
## On duty (v0.2.105) every app stays on the grid, but only work apps open: the rest are greyed out and a tap says
## "Off duty only." (`Engine.get_meta(&"hood_rp_phone").restrict(ON_DUTY_APPS, "police", ...)`, views/phone_layout.gd).
## The Police icon sits where citizens have the Dark web (`put_in_slot(APP_ID, DARKWEB_APP, "police")`, nine icons)
## and the home screen takes the police look (`set_look("police", true)`). Off duty the lock and the look are taken
## back: an off-duty officer's phone is a citizen's phone without the illegal parts (the police device, below).
##
## Police device (2026-12-08, 2026-12-11): it's a criminal's phone. When its owner joins the force (and on every join
## while in it) the server sends `police_phone` {verdict: "cop" | "cop_again"}: the phone opens on the Police app,
## scans its owner, is disappointed in big red words and switches its criminal features off. Asked 2026-12-11 ("they
## shouldn't even see anything illegal, on or off duty, it just looks like a civ phone without any of the illegal
## gubbins"): that is phone_layout.gd `set_police_phone(true)`, on duty and off. The Dark web (CRIMINAL_APPS) is gone
## from the grid, not greyed, and the Police app holds its slot (nine icons; off duty too, since they are still
## police); Contacts, Coming soon, Services and the Market drop their illegal rows, and the server sends
## no Kastel texts, Dark web or heist content to police. When the owner is a civilian again ({verdict: "civilian"})
## it is
## overjoyed, plays the game's objective sound and switches them back on. Labels and colours only, the game's sounds
## (the ids alerts.gd allows).
##
## Ranks (2026-12-08): the server decides; the app shows the officer's rank, the ladder with its gear, a "Department
## gear" row (op gear, on duty) and the Officers list (op roster). Only the Chief gets rank buttons (op rank).
##
## Requests: `police` {op: state | join | leave | duty {on} | nearby | ticket {target, offence, fine} |
## arrest {target} | pay {id} | car | gear | roster | rank {card, rank} | promo_apply {service} | promo_decide {key,
## approve, reason} | team_make {cards} | team_name {id} | team_set {id, cards} | team_disband {id} | dispatch_mode {on} |
## dispatch_send {kind, cards, teams} | dispatch_done}. Replies: `police_state`, `police_nearby`,
## `police_roster`, `police_result` {ok, reason}, `police_phone` {verdict}.

const APP_ID := "hood_rp_police"
const RECORDS_APP := "hood_rp_records"
const MOD := "hood_rp"
const FEATURE := "police"
## Apps an officer on duty keeps. Ids not installed are ignored.
const ON_DUTY_APPS := ["jobs", "bank", "hood_rp_economy", "hood_rp_stats", "map", APP_ID, RECORDS_APP, "hood_rp_contacts",
	"hood_rp_texts",
	"hood_rp_leases", "hood_rp_careers", "hood_rp_vehicles"]
## Game seconds per real second (game_state.gd DAY_LENGTH_SECONDS 720 for 86400).
const GAME_PER_REAL := 120
## How often an open nearby list asks again (real seconds), and the open app redraws timers.
const NEARBY_EVERY := 3.0
const REDRAW_EVERY := 2.0
## How many fines the fine screen offers between the offence's min and max.
const FINE_STEPS := 5
## Apps a police device takes off the grid (the Dark web): phone_layout.gd ILLEGAL_APPS. Everything else stays.
const CRIMINAL_APPS := ["hood_rp_darkweb"]
## The app whose slot the Police icon takes on duty (the grid keeps nine icons).
const DARKWEB_APP := "hood_rp_darkweb"
## What a tap on a locked icon says.
const OFF_DUTY_ONLY := "Off duty only."
## Seconds after `police_phone` before the phone opens (the player may still be loading in on join).
const CHECK_DELAY := 2.5
## Officer status changed: the phone keeps showing the old apps this long while the server's `police_phone` is on its
## way (it comes after `police_state`), so the apps switch at the check's flip step, not before it starts.
const AWAIT_CHECK := 6.0
## Toasts that come during a check wait for its end (the player backs out or it finishes), then show this much later.
const TOAST_AFTER := 1.0
## The phone checking its owner, per verdict: steps {at (seconds), big, line, colour, size, sound, flip}. `flip`
## is where the criminal features switch (off for a cop, on for a civilian); `at` of the last entry ends it.
const CHECKS := {
	"cop": [
		{"at": 0.0, "big": "SCANNING OWNER...", "line": "Hold still.", "colour": "white", "size": 24, "sound": &"phone_dial"},
		{"at": 2.0, "big": "BADGE DETECTED.", "line": "Checking that again...", "colour": "yellow", "size": 26, "sound": &"ui_error"},
		{"at": 4.0, "big": "...really?\nA COP?", "line": "After everything we've been through.", "colour": "red", "size": 32, "sound": &"ui_error"},
		{"at": 6.5, "big": "POLICE DEVICE", "line": "Criminal features disabled. Dark web: gone. Don't talk to me.", "colour": "red", "size": 36, "sound": &"phone_ring", "flip": true},
		{"at": 11.0},
	],
	"cop_again": [
		{"at": 0.0, "big": "SCANNING OWNER...", "line": "Hold still.", "colour": "white", "size": 24, "sound": &"phone_dial"},
		{"at": 1.8, "big": "STILL A COP.", "line": "Sigh.", "colour": "red", "size": 32, "sound": &"ui_error"},
		{"at": 3.8, "big": "POLICE DEVICE", "line": "Criminal features stay disabled.", "colour": "red", "size": 36, "sound": &"ui_error", "flip": true},
		{"at": 7.5},
	],
	"civilian": [
		{"at": 0.0, "big": "SCANNING OWNER...", "line": "Hold still.", "colour": "white", "size": 24, "sound": &"phone_dial"},
		{"at": 2.0, "big": "NO BADGE?", "line": "Wait. Wait wait wait.", "colour": "yellow", "size": 30, "sound": &"ui_click"},
		{"at": 3.6, "big": "YOU'RE BACK!", "line": "Criminal features back on. I knew you'd come home.", "colour": "green", "size": 36, "sound": &"objective_done", "flip": true},
		{"at": 6.6, "big": "WELCOME HOME", "line": "The Dark web missed you. So did I.", "colour": "green", "size": 32, "sound": &"money"},
		{"at": 10.0},
	],
}
## Kastel network lore (feature `kastel_network`, docs/kastel_network.md): the Kastel run every SIM in the city, so the
## check reads as the network checking its own line. Same steps, timings, colours, sizes and sounds as CHECKS: only
## `big` and `line` of the step at that index change. The check screen's title reads CHECK_TITLE_KASTEL.
const CHECK_TITLE := "DEVICE CHECK"
const CHECK_TITLE_KASTEL := "KASTEL NETWORK"
const CHECKS_KASTEL := {
	"cop": {
		0: {"big": "SCANNING OWNER...", "line": "The Kastel network checks every line. Hold still."},
		2: {"big": "...really?\nA COP?", "line": "On our network. After everything."},
		3: {"big": "POLICE DEVICE", "line": "The Kastel don't carry cops. Dark web: gone."},
	},
	"cop_again": {
		0: {"big": "SCANNING OWNER...", "line": "The Kastel network checks every line. Hold still."},
		2: {"big": "POLICE DEVICE", "line": "The Kastel still don't carry cops."},
	},
	"civilian": {
		0: {"big": "SCANNING OWNER...", "line": "The Kastel network checks every line. Hold still."},
		2: {"big": "YOU'RE BACK!", "line": "Criminal features back on. The network knew you'd come home."},
		3: {"big": "WELCOME HOME", "line": "The network missed you."},
	},
}
## Chips, as in the Leases app.
const CHIP_GOOD := Color(0.36, 0.86, 0.46)
const CHIP_BAD := Color(0.86, 0.33, 0.30)
const CHIP_YELLOW := Color(0.98, 0.80, 0.16)
const CHIP_WHITE := Color(0.93, 0.92, 0.86)
const FREQ_CONFIRM_MS := 6000
const LIST_WAIT_MS := 5000   # after that long without an answer a list says Information unavailable
## The home screen's sections, in order: [id]. Other views add theirs with add_section (below).
const SECTIONS := [["report"], ["database"], ["dispatch"], ["jobs"], ["bodycam"], ["career"], ["ems"]]
## The id of the Services app's "Calls for service" section (views/stats.gd calls add_section with it).
const CALLS_SECTION := "calls_for_service"
## Sections (of SECTIONS) that show as one button on home and open their own page (Rekington 2026-12-11:
## "drilldowns where possible but only for logical reasons"). Reports and Lookups stay open: short and used at once.
const DRILL_SECTIONS := ["dispatch", "jobs", "bodycam", "career", "ems"]
## A hooked section with more rows than this opens its own page too.
const HOOK_INLINE_MAX := 3
## A list longer than this opens by category (_grouped).
const LIST_MAX := 6
## The room for text in the incident log's box.
const FIELD_W := 272.0
## Incident log: longest text (the server cuts at 200 too) and quick texts an officer can tap and then edit.
## A force bigger than this shows the Officers page as one category row per rank (highest first) that opens its officers.
const ROSTER_INLINE_MAX := 6
const INCIDENT_MAX := 200
const INCIDENT_PRESETS := ["Stopped and searched, nothing found", "Warned and let go", "Vehicle pursuit",
	"Shots fired, scene secured", "Used force to detain"]

var _Row: GDScript
var hood
var net: Node
var _pages: Array[Dictionary] = []   # {page, ui, list, head, status, status_box, title, key, sig} per built phone
var _icons: Array = []
var _state := {}                     # last police_state
var _state_ms := 0                   # Time.get_ticks_msec() when it came, to count timers down
var _nearby: Array = []              # last police_nearby players
var _ranges := {"ticket_range": 5.0, "arrest_range": 3.0}   # metres, from police_nearby
var _mode := "home"
var _target := {}                    # the player picked for a ticket or arrest
var _found := {}                     # the last police_search: {id, kind, who, rows: [{row, item, name, count, where, why, kind, seized, serial (guns)}], left}
var _offence := {}                   # the offence picked
var _status := ""
var _restricted := false
var _device_locked := false          # a police phone right now (phone_layout.gd set_police_phone)
var _device_hold: Variant = null     # while a check runs: the lock it shows so far (null: follow the state)
var _check := {}                     # the running check: {verdict, started (ticks msec), step}
var _await_until := 0                # ticks msec: until then a police_phone check is expected (device held)
var _held_toasts: Array = []         # [text, kind] shown after the check ends
var _roster: Array = []              # last police_roster officers
var _roster_chief := false           # police_roster says we may change ranks
var _picked := {}                    # the officer picked on the roster
var _roster_rank := ""               # the rank category open on the Officers page ("" = the categories or the whole list)
var _roster_teams: Array = []        # police_roster teams
var _roster_lead := false            # police_roster says we organise fireteams
var _team_max := 4
var _team := {}                      # the fireteam picked ({} while making a new one)
var _team_cards: Array = []          # ID card numbers picked for the fireteam being made or changed
var _promo := {}                     # the application picked
## Short reasons a signer may give with a denial ("" = none).
const DENY_REASONS := ["", "Needs more time on duty", "Conduct on duty", "Not ready yet"]
var _nearby_left := 0.0
var _redraw_left := 0.0
var _hooks: Array = []                # add_section: {id, title, rows_fn, after}
var _warrant_rows: Array = []         # last police_warrants rows
var _list_ms := -1                    # when the warrants or radios on show were asked for, -1 = answered
var _list_why := ""                   # why the server gave no list
var _radio_rows: Array = []           # last police_radios rows (radios reported lost)
var _freq_armed_ms := -100000         # the first tap on New radio frequency (the second within FREQ_CONFIRM_MS sends it)
var _incident_target := {}            # the player picked for an incident log ({} = nobody)
var _incident_text := ""
var _bodycam_key := ""                # the bodycam incident open on the "bodycam" page (_fine_key)
var _section_id := ""                 # the category open on the "section" page
var _group := ""                      # the category open in a long list (_grouped), "" = the list of categories
var _desk_kind := {}                  # dispatch: what it is ({id, name})
var _desk_cards: Array = []           # dispatch: ID card numbers picked
var _desk_teams: Array = []           # dispatch: fireteam ids picked
## The server's note on a bodycam fine, in words (others, such as a crash's speed, are not shown).
const BODYCAM_HOW := {"car": "With a car", "on foot": "On foot", "shot": "A weapon"}
## What the bodycam watches for, per kind (server modules/police.gd BODYCAM_TEXT keys), for an incident's page.
const BODYCAM_ABOUT := {
	"prop": "Your car knocked over street furniture while on duty.",
	"police_car": "A police car you drove took a hard hit.",
	"civilian_hurt": "A civilian was hurt by you while you were on duty.",
	"civilian_killed": "A civilian died by your hand while you were on duty.",
	"player_hurt": "You hurt a player who had no warrant and wasn't caught at a crime.",
	"player_killed": "You took down a player who had no warrant and wasn't caught at a crime.",
}


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(&"hood_rp_police_view", self)
	var added: bool = hood.phone.add_app({
		"id": APP_ID,
		"label": "Police",
		"glyph": &"vest",
		"build": _build,
		"on_open": _on_open,
		"on_back": _on_back,
	}, MOD)
	if not added:
		hood.log_info("the phone can't take apps in this game version: no Police app", MOD)
		return
	hood.phone.on_built(_on_phone_built)
	net.active_changed.connect(func(_on: bool) -> void: _on_rp_changed())
	net.shared_changed.connect(func(key: String, _v: Variant) -> void:
		if key == "features":
			_on_rp_changed())
	net.on("police_state", _on_state)
	net.on("police_nearby", _on_nearby)
	net.on("police_search", _on_found)
	net.on("police_result", _on_result)
	net.on("police_phone", _on_phone_check)
	net.on("police_roster", _on_roster)
	net.on("police_warrants", _on_warrants)
	net.on("police_radios", _on_radios)


func _process(delta: float) -> void:
	if _await_until > 0 and _check.is_empty() and Time.get_ticks_msec() >= _await_until:
		_end_check()   # no check came: show the real state and any held toasts
	_run_check()
	if not _open_somewhere():
		return
	_redraw_left -= delta
	_nearby_left -= delta
	if _nearby_left <= 0.0 and _mode in ["ticket", "arrest", "search", "incident"]:
		_nearby_left = NEARBY_EVERY
		net.request("police", {"op": "nearby"})
	if _redraw_left <= 0.0:
		_redraw_left = REDRAW_EVERY
		_refresh()


# ------------------------------------------------------------------ phone hooks

func _build(page: VBoxContainer, ui) -> void:
	var head: Control = _Row.header(hood.t("Police"))
	page.add_child(head)
	var status: Label = _Row.para("", PhoneWindow.FG, true)
	var status_box: Control = ui.padded(status, _Row.MARGIN, 6, _Row.MARGIN, 0)
	page.add_child(status_box)
	var list: VBoxContainer = _Row.column(_Row.list(ui, page))
	page.add_child(_Row.back_hint(ui))
	# views/plates.gd writes its own title and status line through `title` and `status`
	var entry := {"page": page, "ui": ui, "list": list, "head": head, "status": status, "status_box": status_box,
		"title": head.get_node(^"Pad/Title")}
	_pages.append(entry)
	_fill(entry)


func _on_open(_page: Control, _phone) -> void:
	_status = ""
	_mode = "check" if not _check.is_empty() else "home"
	_group = ""
	net.request("police", {"op": "state"})
	_refresh()


func _on_back(_page: Control, _phone) -> bool:
	if _group != "":   # one category of a long list: back to the categories
		_open_group("")
		return true
	match _mode:
		"check":
			_end_check()
		"fine":
			_mode = "offence"
		"offence":
			_go_nearby("ticket")
			return true
		"ticket", "arrest", "search", "mine", "warrants", "radios", "incident", "found", "section", "join":
			_mode = "home"
		"desk_who":
			_mode = "desk_kind"
		"desk_kind":
			_open_section("dispatch")
			return true
		"bodycam":
			_open_section("bodycam")
			return true
		"jobs_done", "teams":
			_open_section("jobs")
			return true
		"ranks", "roster", "promos":
			if _mode == "roster" and _roster_rank != "":   # one rank's officers: back to the rank categories
				_roster_rank = ""
				_status = ""
				_refresh()
				return true
			_open_section("career")
			return true
		"incident_logs":
			_go_nearby("incident")
			return true
		"promote":   # back to the same list (the roster is already here)
			_mode = "roster"
			_status = ""
			_refresh()
			return true
		"promo":
			_mode = "promos"
		"incident_text":
			_stop_typing()
			_go_nearby("incident")
			return true
		"team", "team_pick":
			_open_teams()
			return true
		_:
			if _mode.begins_with("orders") and _jobs_view() != null:
				_mode = String(_jobs_view().call(&"back", _mode))
				if _mode == "home":   # Give orders lives on the Job listings page
					_mode = "section"
					_section_id = "jobs"
				_status = ""
				_refresh()
				return true
			if _mode.begins_with("invest") and _invest_view() != null:   # J39 (views/investigations.gd)
				_mode = String(_invest_view().call(&"back", _mode))
				_status = ""
				_refresh()
				return true
			if _mode.begins_with("ems") and _ems_view() != null:
				_mode = String(_ems_view().call(&"back", _mode))
				_status = ""
				_refresh()
				return true
			if _mode.begins_with("plates") and _plates_view() != null:   # Plate lookup (views/plates.gd)
				_mode = String(_plates_view().call(&"back", _mode))
				_status = ""
				_refresh()
				return true
			return false
	_status = ""
	_refresh()
	return true


func _on_phone_built(phone, _root: Control) -> void:
	var icon: Node = _icon_of(phone, APP_ID)
	if icon is CanvasItem:
		_icons.append(icon)
	_show_icons.call_deferred()


## The live icon on this phone's grid that opens app `id`: by id through phone_layout.gd `icon_of` (right after a
## rebuild the icons can still carry generated names), else by its "App_<id>" name.
func _icon_of(phone, id: String) -> Node:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout != null and is_instance_valid(layout) and layout.has_method(&"icon_of"):
		return layout.call(&"icon_of", phone, id)
	var grid: Variant = phone.get(&"_apps_box") if phone != null else null
	return (grid as Node).get_node_or_null(NodePath("App_" + id)) if grid is Node else null


## RP or the feature switch changed: show the icon only where the police exist, and give the phone back if needed.
func _on_rp_changed() -> void:
	if not _on():
		_state = {}
		_check = {}
		_await_until = 0
		_held_toasts.clear()
		_device_hold = null
		_apply_duty()
		_apply_device()
	else:
		net.request("police", {"op": "state"})
	_mode = "home"
	_status = ""
	_show_icons.call_deferred()
	_refresh()


## After phone_layout.gd has set every icon (it shows apps it doesn't know), hide ours where there are no police.
func _show_icons() -> void:
	return   # phone_layout.gd owns every icon now (nine-icon phone, NESTED apps); kept for the call sites
	_icons = _icons.filter(func(icon) -> bool: return is_instance_valid(icon))
	for icon: CanvasItem in _icons:
		icon.visible = _on()


func _on() -> bool:
	return net.active and net.feature_on(FEATURE)


# ------------------------------------------------------------------ server messages

func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var was_officer := bool(_state.get("officer", false))
	_state = data
	_state_ms = Time.get_ticks_msec()
	if _on() and _check.is_empty() and bool(_state.get("officer", false)) != was_officer \
			and bool(_state.get("officer", false)) != _device_locked:
		_device_hold = _device_locked   # a check is coming: switch apps at its flip step, not now
		_await_until = Time.get_ticks_msec() + int(AWAIT_CHECK * 1000.0)
	var officer_only: bool = _mode in ["ticket", "offence", "fine", "arrest", "search", "found", "ranks", "roster",
			"promote", "promos", "promo", "teams", "team", "team_pick", "warrants", "radios", "incident", "incident_text",
			"incident_logs", "jobs_done", "bodycam", "desk_kind", "desk_who"] or _mode.begins_with("ems") or _mode.begins_with("orders") or _mode.begins_with("invest") \
			or (_mode == "section" and _section_id != "record")
	if not bool(_state.get("officer", false)) and officer_only:
		_mode = "home"
		_group = ""
	if _mode in ["desk_kind", "desk_who"] and (_desk().get("call", {}) as Dictionary).is_empty():
		_mode = "section"   # dispatch mode ended, or the caller is gone: nobody to send officers to
		_section_id = "dispatch"
		_group = ""
	_apply_duty()
	_apply_device()
	_refresh()


## A search's finds (server police.gd _search / _search_car / _seize): opens the FOUND screen.
func _on_found(data: Variant) -> void:
	if not data is Dictionary or (data as Dictionary).is_empty():
		return
	_found = data
	_mode = "found"
	_group = ""
	_refresh()


func _on_nearby(data: Variant) -> void:
	if data is Dictionary and (data as Dictionary).get("players") is Array:
		_nearby = data["players"]
		for key: String in _ranges:
			_ranges[key] = float((data as Dictionary).get(key, _ranges[key]))
		_refresh()


func _on_roster(data: Variant) -> void:
	if not data is Dictionary or not (data as Dictionary).get("officers") is Array:
		return
	_roster = data["officers"]
	_roster_chief = bool((data as Dictionary).get("chief", false))
	_roster_lead = bool((data as Dictionary).get("lead", false))
	_team_max = int((data as Dictionary).get("team_max", 4))
	var teams_v: Variant = (data as Dictionary).get("teams", [])
	_roster_teams = teams_v if teams_v is Array else []
	if not _team.is_empty():   # the picked team, fresh
		var found := {}
		for t: Dictionary in _roster_teams:
			if String(t.get("id", "")) == String(_team.get("id", "")):
				found = t
		_team = found
		if found.is_empty() and _mode == "team":
			_mode = "teams"
	if _mode in ["teams", "team", "team_pick"] and not _roster_lead:
		_mode = "home"
	if _mode == "promote" and not _roster_chief:
		_mode = "roster"
	_refresh()


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	_status = String((data as Dictionary).get("reason", ""))
	if _status != "":
		_toast(_status, 1 if bool((data as Dictionary).get("ok", false)) else 2)
		if _list_ms >= 0 and ["warrants", "radios"].has(_mode) and not bool((data as Dictionary).get("ok", false)):
			_list_why = _status   # stays in place of the list
			_list_ms = -1
			_status = ""
	_refresh()


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_police_view") and Engine.get_meta(&"hood_rp_police_view") == self:
		Engine.remove_meta(&"hood_rp_police_view")


## A toast now, or after the phone check if one is running or on its way.
func _toast(text: String, kind: int, sound := "") -> void:
	if not hold_alert(text, kind, sound):
		hood.ui.toast(text, kind)
		_play(sound)


## parts/alerts.gd: a `police.*` alert (joined, left) during a phone check waits for its end. True: held here.
func hold_alert(text: String, kind: int, sound: String) -> bool:
	if _check.is_empty() and _await_until == 0:
		return false
	_held_toasts.append([text, kind, sound])
	return true


func _play(sound: String) -> void:
	if sound != "" and Sfx != null:
		Sfx.play_ui(StringName(sound))


func _flush_toasts() -> void:
	if _held_toasts.is_empty():
		return
	var toasts := _held_toasts.duplicate()
	_held_toasts.clear()
	get_tree().create_timer(TOAST_AFTER).timeout.connect(func() -> void:
		for t: Array in toasts:
			hood.ui.toast(String(t[0]), int(t[1]))
			_play(String(t[2])))


## On duty: only work apps open (the rest greyed out and locked), Police in the Dark web's slot, the police look.
## Anything else: the whole phone, but only if we were the ones who changed it.
func _apply_duty() -> void:
	var want := _on() and bool(_state.get("on_duty", false))
	if want == _restricted or not Engine.has_meta(&"hood_rp_phone"):
		return
	var layout: Object = Engine.get_meta(&"hood_rp_phone")
	if layout == null or not layout.has_method(&"restrict"):
		return
	layout.restrict(ON_DUTY_APPS if want else [], "police", hood.t(OFF_DUTY_ONLY))
	if layout.has_method(&"put_in_slot"):
		layout.put_in_slot(APP_ID if want else "", DARKWEB_APP, "police")
	if layout.has_method(&"set_look"):
		layout.set_look("police", want)
	_restricted = want
	_show_icons.call_deferred()


## In the force: a police phone, on duty and off (unless a running check holds the old setting until its flip step).
## The illegal apps leave the grid, the Police app takes the Dark web's slot and every view drops its illegal rows.
func _apply_device() -> void:
	var want: bool = _on() and bool(_state.get("officer", false))
	if _device_hold != null:
		want = bool(_device_hold)
	if want == _device_locked or not Engine.has_meta(&"hood_rp_phone"):
		return
	var layout: Object = Engine.get_meta(&"hood_rp_phone")
	if layout == null or not layout.has_method(&"set_police_phone"):
		return
	layout.set_police_phone(want)
	_device_locked = want
	hood.log_info("police device: criminal features %s" % ("off" if want else "on"), MOD)


# ------------------------------------------------------------------ actions

func _go_nearby(mode: String) -> void:
	_mode = mode
	_status = ""
	_group = ""
	_nearby = []
	_nearby_left = NEARBY_EVERY
	net.request("police", {"op": "nearby"})
	_refresh()


func _pick_target(player: Dictionary) -> void:
	if _mode == "incident":
		_pick_incident_target(player)
		return
	_target = player
	_status = ""
	if _mode == "arrest" or _mode == "search":
		net.request("police", {"op": _mode, "target": int(player.get("peer", 0))})
		_mode = "home"
	else:
		_mode = "offence"
	_refresh()


func _pick_offence(offence: Dictionary) -> void:
	_offence = offence
	_show("fine")


func _give_ticket(fine: int) -> void:
	net.request("police", {"op": "ticket", "target": int(_target.get("peer", 0)),
		"offence": String(_offence.get("id", "")), "fine": fine})
	_mode = "home"
	_status = ""
	_refresh()


func _ask(op: String, extra := {}) -> void:
	var data := {"op": op}
	data.merge(extra)
	net.request("police", data)


func _open_mine() -> void:
	_show("mine")


## Records lives inside Police (phone_layout.gd NESTED): Back there comes back here (phone_layout.gd open_from).
func _open_records(phone = null) -> void:
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if layout != null and layout.has_method(&"open_from"):
		layout.call(&"open_from", phone, APP_ID, RECORDS_APP)
	else:
		hood.phone.open(RECORDS_APP)


# ------------------------------------------------------------------ the phone checks its owner

func _on_phone_check(data: Variant) -> void:
	if not data is Dictionary or not CHECKS.has(String((data as Dictionary).get("verdict", ""))):
		return
	var verdict := String((data as Dictionary)["verdict"])
	_check = {"verdict": verdict, "started": Time.get_ticks_msec() + int(CHECK_DELAY * 1000.0), "step": -1}
	if _await_until == 0:
		_device_hold = _device_locked   # keep what the phone shows now until the check's flip step
	_await_until = 0
	hood.log_info("police device: check %s" % verdict, MOD)


## Steps the running check along: opens the phone on the Police app, shows each step, plays its sound, flips the
## criminal features and goes home at the end.
func _run_check() -> void:
	if _check.is_empty():
		return
	var elapsed := (Time.get_ticks_msec() - int(_check["started"])) / 1000.0
	if elapsed < 0.0:
		return
	var steps: Array = _check_steps(String(_check["verdict"]))
	var step := int(_check["step"])
	var reached := step
	while reached + 1 < steps.size() and elapsed >= float((steps[reached + 1] as Dictionary)["at"]):
		reached += 1
	if reached == step:
		return
	if step < 0:
		_mode = "check"
		_status = ""
		hood.phone.open(APP_ID)
		_mode = "check"   # opening runs _on_open, which keeps "check" while one runs
	_check["step"] = reached
	for i in range(step + 1, reached + 1):
		if bool((steps[i] as Dictionary).get("flip", false)):
			_device_hold = String(_check["verdict"]) != "civilian"
			_apply_device()
	if reached >= steps.size() - 1:
		_end_check()
		return
	var s: Dictionary = steps[reached]
	var sound: StringName = s.get("sound", &"")
	if sound != &"" and Sfx != null:
		Sfx.play_ui(sound)
	if bool(s.get("flip", false)):
		# also as a toast once the check ends, so a player whose phone couldn't open still hears it
		_toast("%s %s" % [hood.t(String(s.get("big", ""))).replace("\n", " "), hood.t(String(s.get("line", "")))],
			1 if String(_check["verdict"]) == "civilian" else 3)
	_refresh()


## The Kastel network lore is on (server feature `kastel_network`).
func _kastel_lore() -> bool:
	return net != null and net.feature_on("kastel_network")


## The check's steps for a verdict: CHECKS, with the Kastel network's words over `big` and `line` while the lore is on.
func _check_steps(verdict: String) -> Array:
	var base: Array = CHECKS.get(verdict, [])
	if not _kastel_lore() or not CHECKS_KASTEL.has(verdict):
		return base
	var words: Dictionary = CHECKS_KASTEL[verdict]
	var out: Array = []
	for i: int in base.size():
		var s: Dictionary = (base[i] as Dictionary).duplicate()
		if words.has(i):
			var w: Dictionary = words[i]
			s["big"] = String(w.get("big", s.get("big", "")))
			s["line"] = String(w.get("line", s.get("line", "")))
		out.append(s)
	return out


func _end_check() -> void:
	_check = {}
	_await_until = 0
	_device_hold = null
	_apply_device()
	_flush_toasts()
	if _mode == "check":
		_mode = "home"
	_refresh()


func _ask_car() -> void:
	_ask("car")


func _open_ranks() -> void:
	_show("ranks")


func _open_roster() -> void:
	_roster_rank = ""
	net.request("police", {"op": "roster"})
	_show("roster")


func _open_roster_rank(rank: String) -> void:
	_roster_rank = rank
	_status = ""
	_refresh()


func _pick_officer(officer: Dictionary) -> void:
	_picked = officer
	_show("promote")


func _jobs_view() -> Object:
	return Engine.get_meta(&"hood_rp_police_jobs_view") if Engine.has_meta(&"hood_rp_police_jobs_view") else null


func _open_promos() -> void:
	_show("promos")


func _pick_promo(row: Dictionary) -> void:
	_promo = row
	_show("promo")


func _decide(approve: bool, reason: String) -> void:
	net.request("police", {"op": "promo_decide", "key": String(_promo.get("key", "")), "approve": approve,
		"reason": reason})
	_show("promos")


func _open_teams() -> void:
	net.request("police", {"op": "roster"})
	_show("teams")


func _pick_team(team: Dictionary) -> void:
	_team = team
	_show("team")


## Pick members: a new fireteam (team {}) or the picked one's members.
func _edit_team(team: Dictionary) -> void:
	_team = team
	_team_cards = []
	for m: Dictionary in (team.get("members", []) as Array):
		_team_cards.append(String(m.get("card", "")))
	_show("team_pick")


func _toggle_member(card: String) -> void:
	if _team_cards.has(card):
		_team_cards.erase(card)
	elif _team_cards.size() < _team_max:
		_team_cards.append(card)
	else:
		_status = hood.t("A fireteam is at most %d officers.") % _team_max
	_refresh()


func _save_team() -> void:
	if _team.is_empty():
		net.request("police", {"op": "team_make", "cards": _team_cards})
	else:
		net.request("police", {"op": "team_set", "id": String(_team.get("id", "")), "cards": _team_cards})
	_open_teams()


func _team_op(op: String) -> void:
	net.request("police", {"op": op, "id": String(_team.get("id", ""))})
	if op == "team_disband":
		_team = {}
		_open_teams()


func _set_rank(rank: String) -> void:
	net.request("police", {"op": "rank", "card": String(_picked.get("card", "")), "rank": rank})
	_roster_rank = ""
	_show("roster")


# ------------------------------------------------------------------ drawing

func _open_somewhere() -> bool:
	for entry: Dictionary in _pages:
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return true
	return false


func _refresh() -> void:
	_pages = _pages.filter(func(entry: Dictionary) -> bool: return is_instance_valid(entry["page"]))
	for entry: Dictionary in _pages:
		_fill(entry)


## Draws the screen that shows, only when something on it changed. A new screen starts at the top.
func _fill(entry: Dictionary) -> void:
	var foreign: bool = _on() and not _state.is_empty() and (_mode == "check" and not _check.is_empty()
		or _mode.begins_with("plates") and _plates_view() != null)
	var page := {} if foreign else screen()
	var key := "%s|%s|%s|%s|%s" % [_mode, _section_id, _group, _roster_rank, _bodycam_key]
	var sig := "" if foreign else _sig(page)
	if sig != "" and sig == String(entry.get("sig", "")) and key == String(entry.get("key", "")):
		return
	var list: VBoxContainer = entry["list"]
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	if foreign:
		if _mode == "check":
			_fill_check(entry)
		else:
			_plates_view().call(&"fill_police", entry, _mode)
			_Row.set_header(entry["head"], hood.t("Plate lookup"))
	else:
		_Row.set_header(entry["head"], String(page.get("title", "")))
		(entry["status"] as Label).text = String(page.get("status", ""))
		draw(entry["ui"], list, page.get("rows", []))
	(entry["status_box"] as Control).visible = (entry["status"] as Label).text != ""
	if key != String(entry.get("key", "")):
		var scroll := list.get_parent().get_parent() as ScrollContainer
		if scroll != null:
			scroll.scroll_vertical = 0
	entry["key"] = key
	entry["sig"] = sig


## What a screen looks like as text, to tell whether it changed. "" = always draw (another view draws a part of it).
func _sig(page: Dictionary) -> String:
	var out := PackedStringArray([String(page.get("title", "")), String(page.get("status", ""))])
	for r: Dictionary in page.get("rows", []):
		if r.has("render") and not r.has("sig"):
			return ""
		out.append(_row_sig(r))
		for e: Dictionary in r.get("grid", []):
			out.append(_row_sig(e))
	return "\n".join(out)


func _row_sig(r: Dictionary) -> String:
	var parts := PackedStringArray()
	for key: String in ["style", "id", "title", "value", "detail", "colour", "selected", "parts", "sig", "sub", "chip"]:
		parts.append(str(r.get(key, "")))
	var press: Callable = r.get("action", r.get("press", Callable()))
	if press.is_valid():
		parts.append("%s%s" % [press.get_method(), str(press.get_bound_arguments())])
	return "|".join(parts)


## The screen that shows, as data: {title, status, rows}. The tester reads it too.
## A row is {title, value, colour, action: Callable, detail}; `style` "head", "para" or "button" makes it a heading, a
## sentence or a full width button (`selected`); {grid: [entries of the kit's grid], columns} is a set of buttons;
## {render: Callable(ui, list)} draws itself (with `sig`, only when that text changes).
func screen() -> Dictionary:
	if not _on():
		return _page("Police", [_para(hood.t("There is no police force on this server."))])
	if _state.is_empty():
		return _page("Police", [_para(hood.t("Calling the station..."))])
	match _mode:
		"ticket", "arrest", "search", "incident":
			return _nearby_page()
		"join":
			return _join_page()
		"offence":
			return _offence_page()
		"fine":
			return _fine_page()
		"mine":
			return _mine_page()
		"ranks":
			return _ranks_page()
		"roster":
			return _roster_page()
		"promote":
			return _promote_page()
		"promos":
			return _promos_page()
		"promo":
			return _promo_page()
		"teams":
			return _teams_page()
		"team":
			return _team_page()
		"team_pick":
			return _team_pick_page()
		"warrants":
			return _warrants_page()
		"radios":
			return _radios_page()
		"incident_text":
			return _incident_text_page()
		"incident_logs":
			return _incident_logs_page()
		"jobs_done":
			return _jobs_done_page()
		"bodycam":
			return _bodycam_page()
		"found":
			return _found_page()
		"desk_kind":
			return _desk_kind_page()
		"desk_who":
			return _desk_who_page()
		"section":
			return _section_page()
	if _mode.begins_with("orders") and _jobs_view() != null:
		return _with_status(_jobs_view().call(&"screen", _mode))
	if _mode.begins_with("ems") and _ems_view() != null:
		return _with_status(_ems_view().call(&"screen", _mode))
	if _mode.begins_with("invest") and _invest_view() != null:
		return _with_status(_invest_view().call(&"screen", _mode))
	return _home_page()


## A screen. `title` is translated here; the last answer of the server shows over the rows.
func _page(title: String, rows: Array) -> Dictionary:
	return {"title": hood.t(title), "status": _status, "rows": rows}


func _with_status(page: Dictionary) -> Dictionary:
	if String(page.get("status", "")) == "":
		page["status"] = _status
	return page


## Rows as screen() gives them, on the phone kit. EMS and the police jobs make their rows in this shape too.
func draw(ui, list: VBoxContainer, rows: Array) -> void:
	for r: Dictionary in rows:
		if r.has("render"):
			(r["render"] as Callable).call(ui, list)
		elif r.has("grid"):
			var entries: Array = []
			for e: Dictionary in r["grid"]:
				var entry := e.duplicate()
				entry["press"] = _press_of(e, ui)
				entries.append(entry)
			list.add_child(_Row.grid(entries, {"columns": int(r.get("columns", 2))}))
		else:
			list.add_child(_draw_row(ui, r))


func _draw_row(ui, r: Dictionary) -> Control:
	var title := String(r.get("title", ""))
	var colour: Color = r.get("colour", PhoneWindow.FG)
	match String(r.get("style", "")):
		"head":
			return _Row.head(title)
		"para":
			return _Row.para(title, colour)
		"button":
			var btn: Button = _Row.action(title, _press_of(r, ui), colour, bool(r.get("selected", false)))
			if r.has("id"):
				btn.name = String(r["id"]).validate_node_name()
			return btn
	# a section another view added (add_section) may still name its texts sub and chip
	return _Row.row(title, String(r.get("value", r.get("chip", ""))), colour, _press_of(r, ui),
		String(r.get("detail", r.get("sub", ""))))


## What a row or button does. `phone`: it needs the phone it was pressed on.
func _press_of(r: Dictionary, ui) -> Callable:
	var press: Callable = r.get("action", r.get("press", Callable()))
	return press.bind(ui.phone) if bool(r.get("phone", false)) and press.is_valid() else press


func _row(title: String, value := "", colour := PhoneWindow.FG, action := Callable(), detail := "") -> Dictionary:
	return {"title": title, "value": value, "colour": colour, "action": action, "detail": detail}


func _head(text: String) -> Dictionary:
	return {"style": "head", "title": hood.t(text)}


func _para(text: String, colour := PhoneWindow.FG) -> Dictionary:
	return {"style": "para", "title": text, "colour": colour}


func _button(id: String, text: String, action: Callable, selected := false, colour := PhoneWindow.FG) -> Dictionary:
	return {"style": "button", "id": id, "title": text, "action": action, "selected": selected, "colour": colour}


## Rows as one set of buttons: the title, with the row's value as short coloured text under it.
func _as_grid(rows: Array) -> Dictionary:
	var entries: Array = []
	for r: Dictionary in rows:
		var e := r.duplicate()
		var value := String(r.get("value", ""))
		e["parts"] = [[value, r.get("colour", PhoneWindow.FG)]] if value != "" else []
		e.erase("colour")   # the title keeps the phone's own colour
		entries.append(e)
	return {"grid": entries, "columns": 2}


## A long list opens by category: rows carry `group`, and over LIST_MAX of them show one button per group with how many are
## in it (_group: the open one). Short lists, and lists of one group, stay as they are.
func _grouped(rows: Array) -> Array:
	var groups := {}
	for r: Dictionary in rows:
		var name_ := String(r.get("group", ""))
		groups[name_] = int(groups.get(name_, 0)) + 1
	if rows.size() <= LIST_MAX or groups.size() < 2:
		return rows
	if groups.has(_group):
		return rows.filter(func(r: Dictionary) -> bool: return String(r.get("group", "")) == _group)
	return [_as_grid(groups.keys().map(func(g: String) -> Dictionary:
		return _with_id(_row(g, str(groups[g]), PhoneWindow.DIM, _open_group.bind(g)), "Group " + g)))]


func _with_id(r: Dictionary, id: String) -> Dictionary:
	r["id"] = id
	return r


func _open_group(group: String) -> void:
	_group = group
	_status = ""
	_refresh()


## Go to a screen.
func _show(mode: String) -> void:
	_mode = mode
	_status = ""
	_group = ""
	_refresh()


# ------------------------------------------------------------------ home

## Duty on top, the calls for service, what officers do most, the lookups, the categories, your own tickets and record,
## and the station (the car, the gear and where the bank is) at the bottom.
func _home_page() -> Dictionary:
	var rows: Array = []
	var drills: Array = []
	for section: Dictionary in home_plan():
		if bool(section.get("drill", false)):
			drills.append(_with_id((section["rows"] as Array)[0], "Section_" + String(section["id"])))
			continue
		if not drills.is_empty():   # the run of categories before this section is one set of buttons
			rows.append(_head("Department"))
			rows.append(_as_grid(drills))
			drills = []
		if String(section.get("title", "")) != "":
			rows.append(_head(String(section["title"])))
		if bool(section.get("grid", false)):
			rows.append(_as_grid(section["rows"]))
		else:
			rows.append_array(section["rows"])
	var page := _page("Police", rows)
	if _status == "":
		page["status"] = _home_line()
	return page


func _home_line() -> String:
	var jail_left := _left("jail_left")
	if jail_left > 0:
		return hood.t("In jail: %s left.") % _time(jail_left)
	if not bool(_state.get("officer", false)):
		return ""
	return (hood.t("%s, on duty") if bool(_state.get("on_duty", false)) else hood.t("%s, off duty")) \
		% hood.t(String(_state.get("rank_name", "Officer")))


## Hooks another view (views/stats.gd, Calls for service) uses to put a section of its own on the Police app's home
## screen (2026-12-10). Returns true when added (an existing hook with that id is replaced).
##   id        short id, e.g. "calls_for_service" (CALLS_SECTION); not one of SECTIONS
##   title     the section title as shown
##   rows_fn   Callable() -> Array of rows as in screen() ({title, value, colour, action, detail}, or {title, render:
##             Callable(ui, list)} to add its own Controls). Called on every redraw (every REDRAW_EVERY seconds while the
##             app is open), officers only. An empty Array hides the whole section, title included.
##   after     the id of the section it follows (one of SECTIONS or another hook); "" puts it after the last section,
##             and the calls for service right under the duty button: someone is waiting.
## The section draws on duty and off duty alike: rows_fn decides what an officer off duty sees.
##   public    also shown to a player who is not an officer, above Your own (F12.3: the service record)
func add_section(id: String, title: String, rows_fn: Callable, after: String = "", public: bool = false) -> bool:
	if id == "" or not rows_fn.is_valid() or SECTIONS.any(func(s: Array) -> bool: return s[0] == id):
		return false
	remove_section(id)
	_hooks.append({"id": id, "title": _sentence(title), "rows_fn": rows_fn, "after": after, "public": public})
	_refresh()
	return true


## "CALLS FOR SERVICE" as "Calls for service"; a title with small letters in it stays as it is.
func _sentence(title: String) -> String:
	return title.left(1) + title.substr(1).to_lower() if title == title.to_upper() else title


## Takes a hooked section off the home screen.
func remove_section(id: String) -> void:
	_hooks = _hooks.filter(func(h: Dictionary) -> bool: return String(h["id"]) != id)
	_refresh()


## The home screen as data, in drawing order: [{id, title, rows, drill, grid}] ("" title: rows without a heading; `grid`:
## its rows are one set of buttons). A `drill` section is one category button (its row's `drill` key names the section)
## that opens the section's page; section_rows(id) gives that page's rows. The quick search (views/phone_search.gd) lists
## the drill sections and opens them with _open_section; the tester reads both.
func home_plan() -> Array:
	var out: Array = []
	var officer := bool(_state.get("officer", false))
	if officer:
		out.append({"id": "duty", "title": "", "rows": _duty_rows()})
		var placed := {}
		var order: Array = []
		for s: Array in SECTIONS:
			order.append(String(s[0]))
		for h: Dictionary in _hooks:   # hooked sections go after the section they name, else last
			var id := String(h["id"])
			var at := order.find(String(h["after"]))
			if id == CALLS_SECTION and String(h["after"]) == "":
				order.insert(0, id)
			else:
				order.insert(at + 1 if at >= 0 else order.size(), id)
		for id: String in order:
			if placed.has(id):
				continue
			placed[id] = true
			var section := _section(id)
			if section.is_empty() or (section["rows"] as Array).is_empty():
				continue
			if _drills(id, section["rows"]):
				out.append({"id": id, "title": "", "drill": true, "rows": [_category_row(section)]})
			else:
				out.append(section)
	if not officer:   # public sections for everybody else (F12.3)
		for h: Dictionary in _hooks:
			if not bool(h.get("public", false)):
				continue
			var shown := _section(String(h["id"]))
			if shown.is_empty() or (shown["rows"] as Array).is_empty():
				continue
			if _drills(String(h["id"]), shown["rows"]):
				out.append({"id": shown["id"], "title": "", "drill": true, "rows": [_category_row(shown)]})
			else:
				out.append(shown)
	out.append({"id": "mine", "title": "Your own", "grid": true, "rows": _own_rows()})
	if officer:
		out.append({"id": "station", "title": "Station", "rows": _station_rows()})
	return out


## Section ids of the officer's home screen in drawing order (titled and category sections), for the tester.
func home_sections() -> Array:
	var ids: Array = []
	for section: Dictionary in home_plan():
		if String(section.get("title", "")) != "" or bool(section.get("drill", false)):
			ids.append(String(section["id"]))
	return ids


## The rows of a category's own page (dispatch, jobs, career, bodycam, record or a hook id); [] for anything else. EMS
## draws its own page (views/ems.gd screen).
func section_rows(id: String) -> Array:
	if id == "record":
		return _record_rows()
	if id == "ems" and _ems_view() != null:
		return (_ems_view().call(&"screen", "ems") as Dictionary).get("rows", [])
	var section := _section(id)
	return section.get("rows", []) if not section.is_empty() else []


## Does this section show as a category on home? DRILL_SECTIONS always, a hook when it is long.
func _drills(id: String, rows: Array) -> bool:
	if DRILL_SECTIONS.has(id):
		return true
	return _hooks.any(func(h: Dictionary) -> bool: return String(h["id"]) == id) and rows.size() > HOOK_INLINE_MAX


func _open_section(id: String) -> void:
	_section_id = id
	if id == "ems":   # its pages are views/ems.gd's, with their own modes
		_show("ems")
		return
	if id == "dispatch":
		_ask("state")   # who is on duty, and the caller
	_show("section")


func _section(id: String) -> Dictionary:
	var on_duty := bool(_state.get("on_duty", false))
	match id:
		"report":
			return {"id": id, "title": "Reports", "grid": true, "rows": _report_rows() if on_duty else []}
		"database":
			return {"id": id, "title": "Lookups", "grid": true, "rows": _database_rows() if on_duty else []}
		"dispatch":
			return {"id": id, "title": "Dispatch", "rows": _desk_rows() if on_duty and bool(_desk().get("can", false)) else []}
		"jobs":
			return {"id": id, "title": "Job listings", "rows": _jobs_rows()}
		"ems":
			return {"id": id, "title": "EMS", "rows": [_row("EMS")] if _ems_view() != null and net.feature_on("ems") else []}
		"career":
			return {"id": id, "title": "My career", "rows": _career_rows()}
		"bodycam":
			return {"id": id, "title": "Bodycam", "rows": _bodycam_rows()}
	for h: Dictionary in _hooks:
		if String(h["id"]) == id:
			var rows_v: Variant = (h["rows_fn"] as Callable).call() if (h["rows_fn"] as Callable).is_valid() else []
			return {"id": id, "title": String(h["title"]), "rows": rows_v if rows_v is Array else []}
	return {}


## The one button a category shows on home: its name and, under it, what needs you at a glance.
func _category_row(section: Dictionary) -> Dictionary:
	var id := String(section["id"])
	var rows: Array = section["rows"]
	var r := _row(hood.t(String(section.get("title", id))))
	match id:
		"dispatch":
			var call: Dictionary = _desk().get("call", {})
			if bool(call.get("live", false)):
				_mark(r, hood.t("Caller"), CHIP_YELLOW)
			else:
				_mark(r, hood.t("On") if bool(_desk().get("on", false)) else hood.t("Off"),
					CHIP_GOOD if bool(_desk().get("on", false)) else PhoneWindow.DIM)
		"bodycam":
			var fines: Array = _state.get("fines", [])
			_mark(r, hood.t("Clean") if fines.is_empty() else hood.t("%d fines") % fines.size(),
				CHIP_GOOD if fines.is_empty() else CHIP_BAD)
		"jobs":
			_jobs_mark(r, rows)
		"career":
			_career_mark(r)
		"ems":
			_ems_view().call(&"mark", r)
		_:
			_mark(r, str(rows.size()), CHIP_YELLOW)
	r["action"] = _open_section.bind(id)
	r["drill"] = id
	return r


func _mark(r: Dictionary, value: String, colour: Color) -> void:
	r["value"] = value
	r["colour"] = colour


func _jobs_mark(r: Dictionary, rows: Array) -> void:
	if not bool(_state.get("on_duty", false)):
		return
	var kinds: Array = rows.map(func(row: Dictionary) -> String: return String(row.get("kind", "")))
	var calls := (_state.get("dispatch", []) as Array).size()
	if kinds.has("hammer_ask"):
		_mark(r, hood.t("Answer"), CHIP_YELLOW)
	elif kinds.has("current"):
		_mark(r, hood.t("On a job"), CHIP_YELLOW)
	elif calls > 0:
		_mark(r, hood.t("%d calls") % calls, CHIP_BAD)


func _career_mark(r: Dictionary) -> void:
	var mine: Dictionary = (_state.get("promos", {}) as Dictionary).get("police", {})
	var pool: Array = (_state.get("promos", {}) as Dictionary).get("pool", [])
	if String(mine.get("state", "none")) == "none" and bool(mine.get("eligible", false)) \
			and String(mine.get("next_name", "")) != "":
		_mark(r, hood.t("Apply"), CHIP_GOOD)
	elif not pool.is_empty():
		_mark(r, hood.t("%d to sign") % pool.size(), CHIP_YELLOW)


## A category's page.
func _section_page() -> Dictionary:
	var title := "My record" if _section_id == "record" else String(_section(_section_id).get("title", "Police"))
	var rows := section_rows(_section_id)
	if _group != "" and _section_id == "record":
		title = _group
	if rows.is_empty():
		rows = [_para(hood.t("Nothing here right now."))]
	return _page(title, rows)


## The duty button.
func _duty_rows() -> Array:
	var on_duty := bool(_state.get("on_duty", false))
	var out: Array = [_button("Duty", hood.t("Go off duty") if on_duty else hood.t("Go on duty"),
		_ask.bind("duty", {"on": not on_duty}), on_duty)]
	if not on_duty:
		out.append(_para(hood.t("Reports, lookups and jobs open on duty."), PhoneWindow.DIM))
	return out


## Ticket, Arrest, Search, Incident log. On duty only.
func _report_rows() -> Array:
	return [
		_with_id(_row(hood.t("Ticket"), "", PhoneWindow.FG, _go_nearby.bind("ticket")), "Ticket"),
		_with_id(_row(hood.t("Arrest"), "", PhoneWindow.FG, _go_nearby.bind("arrest")), "Arrest"),
		_with_id(_row(hood.t("Search"), "", PhoneWindow.FG, _go_nearby.bind("search")), "Search"),
		_with_id(_row(hood.t("Incident log"), "", PhoneWindow.FG, _open_incident), "Incident"),
	]


## Lookups: plates, people and their records, open warrants, lost radios, the bank's leads. On duty only.
func _database_rows() -> Array:
	var out: Array = []
	var plates := _plates_view()
	if plates != null and bool(plates.call(&"_enabled")):   # Plate lookup (views/plates.gd)
		out.append(_with_id(_row(hood.t("Plate lookup"), "", PhoneWindow.FG, Callable(plates, &"_police_go").bind("plates")), "Plates"))
	if hood.phone.apps.has(RECORDS_APP):
		var records := _with_id(_row(hood.t("People and records"), "", PhoneWindow.FG, _open_records), "Records")
		records["phone"] = true
		out.append(records)
	if _invest_view() != null and bool(_invest_view().call(&"enabled")):   # case files (views/investigations.gd)
		out.append(_with_id(_row(hood.t("Investigations"), "", PhoneWindow.FG, Callable(_invest_view(), &"open")), "Investigations"))
	out.append(_with_id(_row(hood.t("Warrants"), "", PhoneWindow.FG, _open_warrants), "Warrants"))
	out.append(_with_id(_row(hood.t("Missing radios"), "", PhoneWindow.FG, _open_radios), "Radios"))
	return out


## Everyone: their own tickets, joining (not an officer), their own record.
func _own_rows() -> Array:
	var out: Array = []
	var tickets: Array = _state.get("tickets", [])
	var warrants := tickets.filter(func(t: Dictionary) -> bool: return String(t.get("state", "")) == "warrant").size()
	var mine := _with_id(_row(hood.t("My tickets"), "", PhoneWindow.FG, _open_mine), "MyTickets")
	if not tickets.is_empty():
		_mark(mine, hood.t("Warrant") if warrants > 0 else hood.t("%d to pay") % tickets.size(),
			CHIP_BAD if warrants > 0 else CHIP_YELLOW)
	out.append(mine)
	var history: Array = _state.get("history", [])
	var record := _with_id(_row(hood.t("My record"), hood.t("Clean") if history.is_empty() else str(history.size()),
		CHIP_GOOD if history.is_empty() else PhoneWindow.DIM, _open_section.bind("record")), "MyRecord")
	record["drill"] = "record"
	out.append(record)
	if not bool(_state.get("officer", false)):
		out.append(_with_id(_row(hood.t("Join the police"), "", PhoneWindow.FG, _show.bind("join")), "Join"))
	return out


## The player's own record (police_state history), on the "My record" page.
func _record_rows() -> Array:
	var out: Array = []
	for h: Dictionary in (_state.get("history", []) as Array):
		var arrest := String(h.get("kind", "")) == "arrest"
		var r := _row(hood.t(String(h.get("what", ""))), hood.t(String(h.get("state", "")).capitalize()), PhoneWindow.DIM,
			Callable(), hood.t("%s ago") % _time(int(h.get("ago", 0))))
		r["group"] = hood.t("Arrests") if arrest else hood.t("Tickets")
		out.append(r)
	return _grouped(out)


## The bottom of home: the car and the gear, and where duty changes hands.
func _station_rows() -> Array:
	var out: Array = []
	var price := int(_state.get("car_price", 0))
	out.append(_row(hood.t("Police car"), hood.t("Free") if price <= 0 else GameState.format_money(price), CHIP_GOOD, _ask_car,
		hood.t("A new one replaces yours") if bool(_state.get("has_car", false)) else hood.t("At the bank or the car dealer")))
	if bool(_state.get("on_duty", false)):
		out.append(_row(hood.t("Department gear"), hood.t("Collect"), CHIP_GOOD, _ask.bind("gear")))
	var at: Variant = _state.get("duty_at", [])
	var has_at: bool = at is Array and (at as Array).size() >= 3
	out.append(_row(hood.t("The bank"), hood.t("Map") if has_at else "", CHIP_YELLOW, _mark_station if has_at else Callable(),
		hood.t("Go on and off duty here")))
	return out


## The bank on the game's own map marker, as views/jobs_levels.gd marks a depot.
func _mark_station() -> void:
	var at: Array = _state.get("duty_at", [])
	if at.size() < 3:
		return
	MapWindow.set_marker(Vector3(float(at[0]), float(at[1]), float(at[2])))
	hood.ui.toast(hood.t("The bank is marked on your map."), 1)


## Joining: how long you sign up for, then the button.
func _join_page() -> Dictionary:
	if not bool(_state.get("can_join", false)):
		return _page("Join the police", [_para(hood.t("Ask an admin on this server."))])
	return _page("Join the police", [_para(hood.t("You can't leave for %d in-game days.") % int(_state.get("lock_days", 7))),
		_button("JoinNow", hood.t("Join the police"), _ask.bind("join"))])


# ------------------------------------------------------------------ dispatch mode (server police.gd "Dispatch mode")

func _desk() -> Dictionary:
	return _state.get("desk", {})


## The Dispatch page: the switch, then the caller and what was sent.
func _desk_rows() -> Array:
	var desk := _desk()
	var on := bool(desk.get("on", false))
	var out: Array = [_button("DispatchMode", hood.t("Turn dispatch mode off") if on else hood.t("Turn dispatch mode on"),
		_ask.bind("dispatch_mode", {"on": not on}), on)]
	if not on:
		out.append(_para(hood.t("People who call dispatch ring your phone.")))
		return out
	out.append(_head("Caller"))
	var call: Dictionary = desk.get("call", {})
	if call.is_empty():
		out.append(_para(hood.t("Nobody has called yet.")))
		return out
	var live := bool(call.get("live", false))
	var ago := _real_time(int(call.get("ago", 0)) + (Time.get_ticks_msec() - _state_ms) / 1000)
	var area := String(call.get("area", ""))
	out.append(_row(String(call.get("name", "?")), hood.t("On the line") if live else hood.t("Hung up"),
		CHIP_GOOD if live else PhoneWindow.DIM, Callable(), "%s, %s" % [area, ago] if area != "" else ago))
	var sent := String(call.get("sent", ""))
	if sent != "":
		out.append(_row(hood.t("Officers sent"), hood.t(sent), CHIP_YELLOW))
	out.append(_button("SendOfficers", hood.t("Send officers") if sent == "" else hood.t("Send others instead"), _open_desk_kind))
	if not live:
		out.append(_button("CallDone", hood.t("Done with this caller"), _ask.bind("dispatch_done")))
	return out


func _open_desk_kind() -> void:
	_desk_kind = {}
	_desk_cards = []
	_desk_teams = []
	_ask("state")   # who is on duty now
	_show("desk_kind")


## What it is. Fixed choices: nothing a dispatcher sends can name anyone.
func _desk_kind_page() -> Dictionary:
	var entries: Array = []
	for kind: Dictionary in _desk().get("kinds", []):
		entries.append({"id": String(kind.get("id", "")), "title": hood.t(String(kind.get("name", ""))), "press": _pick_desk_kind.bind(kind)})
	return _page("What is it?", [{"grid": entries, "columns": 2}])


func _pick_desk_kind(kind: Dictionary) -> void:
	_desk_kind = kind
	_show("desk_who")


## Who goes: everyone on duty, or the fireteams and officers picked.
func _desk_who_page() -> Dictionary:
	var count := _desk_cards.size() + _desk_teams.size()
	var rows: Array = [_button("SendNow", hood.t("Send everyone on duty") if count == 0 else hood.t("Send those picked (%d)") % count,
		_send_desk)]
	var who: Array = []
	for t: Dictionary in _desk().get("teams", []):
		var id := String(t.get("id", ""))
		var on := _desk_teams.has(id)
		var r := _row(hood.t("Fireteam %s") % String(t.get("name", "")), hood.t("Picked") if on else hood.t("%d on duty") % int(t.get("size", 0)),
			CHIP_GOOD if on else PhoneWindow.DIM, _toggle_desk.bind(_desk_teams, id))
		r["group"] = hood.t("Fireteams")
		who.append(r)
	for u: Dictionary in _desk().get("units", []):
		var card := String(u.get("card", ""))
		var on := _desk_cards.has(card)
		var rank: String = hood.t(String(u.get("rank_name", "")))
		var r := _row(String(u.get("name", "?")), hood.t("Picked") if on else rank, CHIP_GOOD if on else PhoneWindow.DIM,
			_toggle_desk.bind(_desk_cards, card))
		r["group"] = rank
		who.append(r)
	if who.is_empty():
		rows.append(_para(hood.t("Only you are on duty.")))
	else:
		rows.append(_head("Or pick who goes"))
		rows.append_array(_grouped(who))
	return _page(String(_desk_kind.get("name", "Send officers")), rows)


func _toggle_desk(picked: Array, id: String) -> void:
	if picked.has(id):
		picked.erase(id)
	else:
		picked.append(id)
	_refresh()


func _send_desk() -> void:
	_ask("dispatch_send", {"kind": String(_desk_kind.get("id", "")), "cards": _desk_cards.duplicate(), "teams": _desk_teams.duplicate()})
	_section_id = "dispatch"
	_show("section")


# ------------------------------------------------------------------ job listings

## Open police jobs (views/police_jobs.gd, completed ones left out), the dispatch calls, the fireteam, then the row
## that lists completed jobs.
func _jobs_rows() -> Array:
	var out: Array = []
	var on_duty := bool(_state.get("on_duty", false))
	var jobs := _jobs_view()
	if not on_duty:
		out.append(_para(hood.t("Go on duty at the bank for police jobs.")))
	elif jobs != null and jobs.has_method(&"rows"):
		out.append_array(jobs.call(&"rows", "police", false))
		var calls: Array = (_state.get("dispatch", []) as Array).slice(0, 3)   # server police.gd `dispatch`
		if not calls.is_empty():
			out.append(_head("Dispatch calls"))
		for d: Dictionary in calls:
			out.append(_row(hood.t(String(d.get("text", ""))), "", CHIP_BAD, Callable(), hood.t("%s ago") % _time(int(d.get("ago", 0)))))
	var team: Dictionary = _state.get("team", {})
	var lead := _rank_index(String(_state.get("rank", ""))) >= _rank_index("captain")
	if not team.is_empty() or lead:
		out.append(_head("Your fireteam"))
	if not team.is_empty():
		var mates := PackedStringArray()
		for m: Dictionary in (team.get("mates", []) as Array):
			mates.append("%s%s" % [String(m.get("name", "?")), hood.t(" (on duty)") if bool(m.get("on_duty", false)) else ""])
		out.append(_row(hood.t("Fireteam %s") % String(team.get("name", "")), "", PhoneWindow.FG, Callable(),
			", ".join(mates) if not mates.is_empty() else hood.t("Just you for now")))
	if lead:
		out.append(_row(hood.t("Fireteams"), "", PhoneWindow.FG, _open_teams))
	if on_duty and jobs != null and jobs.has_method(&"history_rows"):
		var done: Array = jobs.call(&"history_rows", "police")
		out.append(_head("Done"))
		out.append(_row(hood.t("List completed jobs"), str(done.size()), PhoneWindow.DIM, _open_jobs_done))
	return out


# ------------------------------------------------------------------ career

## Rank and the ladder, the officer's own application, the promotion pool, wage, the force, leaving.
func _career_rows() -> Array:
	var out: Array = []
	var next: Dictionary = _state.get("next", {})
	var rank_line := ""
	if not next.is_empty():
		var missing := String(next.get("missing", ""))
		if bool(next.get("gang", false)):
			rank_line = hood.t("Gang history: you stay a cadet")
		elif missing == "":
			rank_line = hood.t("Eligible for %s") % hood.t(String(next.get("name", "")))
		else:
			rank_line = hood.t("%s: %s") % [hood.t(String(next.get("name", ""))), hood.t(missing)]
	var promo := _promotion_row()
	if not promo.is_empty():
		out.append(promo)
	out.append(_row(hood.t("Ranks"), hood.t(String(_state.get("rank_name", ""))), CHIP_YELLOW, _open_ranks, rank_line))
	var pool: Array = (_state.get("promos", {}) as Dictionary).get("pool", [])
	if not pool.is_empty():
		out.append(_row(hood.t("Promotions"), hood.t("%d to sign") % pool.size(), CHIP_YELLOW, _open_promos))
	out.append(_row(hood.t("Officers"), "", PhoneWindow.FG, _open_roster))
	var wage: Dictionary = _state.get("wage", {})
	if not wage.is_empty() and int(wage.get("pay", 0)) > 0:
		var on_duty := bool(_state.get("on_duty", false))
		var line: String = hood.t("Every %d in-game hours on duty, into your bank") % int(wage.get("hours", 6))
		if on_duty:
			line = hood.t("Next in %s on duty, into your bank") % _time(int(wage.get("left", 0)))
		out.append(_row(hood.t("Wage"), GameState.format_money(int(wage.get("pay", 0))),
			CHIP_GOOD if on_duty else PhoneWindow.DIM, Callable(), line))
	var lock_left := _left("lock_left")
	out.append(_row(hood.t("Leave the police"), hood.t("Locked") if lock_left > 0 else "", PhoneWindow.DIM, _ask.bind("leave"),
		hood.t("Signed up: %s left") % _time(lock_left) if lock_left > 0 else ""))
	return out


## The officer's own promotion: a button when eligible, else where the application stands ({} if nothing to show).
func _promotion_row() -> Dictionary:
	return promotion_row("police")


## The same for EMS (views/ems.gd): the server keeps both services' applications.
func promotion_row(service: String) -> Dictionary:
	var mine: Dictionary = (_state.get("promos", {}) as Dictionary).get(service, {})
	if mine.is_empty() or String(mine.get("next_name", "")) == "":
		return {}
	var next_name: String = hood.t(String(mine.get("next_name", "")))
	match String(mine.get("state", "none")):
		"open":
			return _row(hood.t("Promotion"), hood.t("Waiting"), CHIP_YELLOW, Callable(),
				hood.t("Your application for %s waits for a signature") % next_name)
		"wait":
			var minutes := maxi(ceili(int(mine.get("wait_left", 0)) / 60.0), 1)
			return _row(hood.t("Promotion"), hood.t("Turned down"), CHIP_BAD, Callable(), hood.t("Apply again in %d min") % minutes)
	if bool(mine.get("eligible", false)):
		return _button("Apply", hood.t("Apply for %s") % next_name, _ask.bind("promo_apply", {"service": service}), false, CHIP_GOOD)
	return {}


## Every rank, highest first: what it expects (hours on police and EMS duty, police jobs) next to where the officer
## stands, and the gear it adds.
func _ranks_page() -> Dictionary:
	var have: Dictionary = _state.get("progress", {})
	var rows: Array = [
		_row(hood.t("Hours on duty"), _num(float(have.get("hours", 0.0)))),
		_row(hood.t("EMS hours"), _num(float(have.get("ems_hours", 0.0)))),
		_row(hood.t("Police jobs done"), str(int(have.get("jobs", 0)))),
		_head("Ranks and their gear"),
	]
	var ranks: Array = _state.get("ranks", [])
	var mine := String(_state.get("rank", ""))
	var mine_at := _rank_index(mine)
	var eligible_at := _rank_index(String(_state.get("eligible", mine)))
	for i in range(ranks.size() - 1, -1, -1):
		var r: Dictionary = ranks[i]
		var parts := PackedStringArray()
		for g: Variant in (r.get("gear", []) as Array):
			parts.append(hood.t(String(g)))
		var needs: Dictionary = r.get("needs", {})
		var line := ""
		if float(needs.get("hours", 0.0)) > 0.0 or int(needs.get("jobs", 0)) > 0:
			line = hood.t("%s h police, %s h EMS, %d jobs. ") % [_num(float(needs.get("hours", 0.0))),
				_num(float(needs.get("ems_hours", 0.0))), int(needs.get("jobs", 0))]
		if not parts.is_empty():
			line += ", ".join(parts)
		var value := ""
		var colour := PhoneWindow.DIM
		if i == mine_at:
			value = hood.t("You")
			colour = CHIP_GOOD
		elif i < mine_at:
			value = hood.t("Done")
		elif i <= eligible_at:
			value = hood.t("Ready")
			colour = CHIP_YELLOW
		rows.append(_row(hood.t(String(r.get("name", ""))), value, colour, Callable(), line.strip_edges()))
	rows.append(_para(hood.t("Gear goes back when you go off duty."), PhoneWindow.DIM))
	return _page("Ranks", rows)


## Every officer with their rank. The Chief taps one below Chief to change their rank.
func _roster_page() -> Dictionary:
	if _roster.is_empty():
		return _page("Officers", [_para(hood.t("Calling the station..."))])
	var title := "Officers"
	var shown: Array = _roster
	if _roster.size() > ROSTER_INLINE_MAX:   # a big force: one button per rank, each opens its officers
		var groups := roster_groups()
		var open := groups.filter(func(g: Dictionary) -> bool: return String(g["rank"]) == _roster_rank)
		if open.is_empty():
			_roster_rank = ""
			return _page(title, [_as_grid(groups.map(func(g: Dictionary) -> Dictionary:
				return _with_id(_row(String(g["name"]), String(g["sub"]), PhoneWindow.DIM, _open_roster_rank.bind(String(g["rank"]))),
					"Rank_" + String(g["rank"]))))])
		title = String((open[0] as Dictionary)["name"])
		shown = _roster.filter(func(o: Dictionary) -> bool: return String(o.get("rank", "")) == _roster_rank)
	var rows: Array = []
	if _roster_chief:
		rows.append(_para(hood.t("Tap an officer to change their rank."), PhoneWindow.DIM))
	for o: Dictionary in shown:
		var me := bool(o.get("me", false))
		var line: String = hood.t("Offline")
		if bool(o.get("on_duty", false)) and bool(o.get("online", false)):
			line = hood.t("On duty")
		elif bool(o.get("online", false)):
			line = hood.t("Off duty")
		if bool(o.get("capped", false)):
			line += hood.t(", gang history: stays a cadet")
		var chief_row := String(o.get("rank", "")) == "chief"
		var can_tap := _roster_chief and not me and not chief_row
		rows.append(_row(String(o.get("name", "?")) + (hood.t(" (you)") if me else ""), hood.t(String(o.get("rank_name", ""))),
			CHIP_YELLOW if chief_row else PhoneWindow.DIM, _pick_officer.bind(o) if can_tap else Callable(), line))
	return _page(title, rows)


## The officers grouped by rank, highest first: [{rank, name, count, sub}] (the Officers page's categories; the tester
## reads it).
func roster_groups() -> Array:
	var out: Array = []
	var ranks: Array = _state.get("ranks", [])
	var order: Array = []
	for i in range(ranks.size() - 1, -1, -1):
		order.append(String((ranks[i] as Dictionary).get("id", "")))
	for o: Dictionary in _roster:   # a rank the ladder does not know goes last
		var id := String(o.get("rank", ""))
		if not order.has(id):
			order.append(id)
	for id: String in order:
		var here: Array = _roster.filter(func(o: Dictionary) -> bool: return String(o.get("rank", "")) == id)
		if here.is_empty():
			continue
		var on := here.filter(func(o: Dictionary) -> bool: return bool(o.get("on_duty", false))).size()
		out.append({"rank": id, "name": hood.t(String((here[0] as Dictionary).get("rank_name", id))), "count": here.size(),
			"sub": hood.t("%d, %d on duty") % [here.size(), on]})
	return out


## The Chief picks a new rank (below Chief) for the officer picked on the roster.
func _promote_page() -> Dictionary:
	var rows: Array = [_para(hood.t("New rank for %s?") % String(_picked.get("name", "?")))]
	var now := String(_picked.get("rank", ""))
	var capped := bool(_picked.get("capped", false))
	var ranks: Array = _state.get("ranks", [])
	for i in range(ranks.size() - 1, -1, -1):
		var r: Dictionary = ranks[i]
		var id := String(r.get("id", ""))
		if id == "chief":
			continue
		var barred := capped and i > 0
		var not_yet := i > _rank_index(String(_picked.get("eligible", "cadet"))) and i > _rank_index(now)
		var value := ""
		var why := ""
		if id == now:
			value = hood.t("Now")
		elif barred:
			why = hood.t("Gang history: cadet only")
		elif not_yet:
			why = hood.t("Needs more hours or police jobs")
		var off := id == now or barred or not_yet
		rows.append(_row(hood.t(String(r.get("name", ""))), value, CHIP_GOOD, Callable() if off else _set_rank.bind(id), why))
	return _page("Change rank", rows)


## Applications this officer may see (police and EMS), oldest first.
func _promos_page() -> Dictionary:
	var rows: Array = []
	for p: Dictionary in (_state.get("promos", {}) as Dictionary).get("pool", []):
		var ems := String(p.get("service", "")) == "ems"
		var can := bool(p.get("can_sign", false))
		var r := _row(String(p.get("name", "?")), hood.t("Sign") if can else "", CHIP_YELLOW, _pick_promo.bind(p),
			hood.t("%s to %s, %s h on duty, %d %s, %s ago") % [hood.t(String(p.get("from_name", ""))), hood.t(String(p.get("to_name", ""))),
				str(p.get("hours", 0)), int(p.get("jobs", 0)), hood.t("revives") if ems else hood.t("jobs"),
				_real_time(int(p.get("ago", 0)))])
		r["group"] = hood.t("EMS") if ems else hood.t("Police")
		rows.append(r)
	return _page("Promotions", _grouped(rows) if not rows.is_empty() else [_para(hood.t("No applications."))])


func _promo_page() -> Dictionary:
	if not bool(_promo.get("can_sign", false)):
		return _page("Promotion", [_para(hood.t(String(_promo.get("why", "You can't sign this one."))))])
	var rows: Array = [_para(hood.t("Promote %s to %s?") % [String(_promo.get("name", "?")), hood.t(String(_promo.get("to_name", "")))]),
		_button("Approve", hood.t("Approve"), _decide.bind(true, ""), false, CHIP_GOOD), _head("Or deny it")]
	for reason: String in DENY_REASONS:
		rows.append(_row(hood.t(reason) if reason != "" else hood.t("No reason given"), hood.t("Deny"), CHIP_BAD, _decide.bind(false, reason)))
	return _page("Promotion", rows)


# ------------------------------------------------------------------ fireteams (Captains and the Chief)

func _teams_page() -> Dictionary:
	var rows: Array = [_button("NewTeam", hood.t("New fireteam"), _edit_team.bind({})),
		_para(hood.t("Up to %d officers below Captain each.") % _team_max, PhoneWindow.DIM)]
	for t: Dictionary in _roster_teams:
		var names := PackedStringArray()
		for m: Dictionary in (t.get("members", []) as Array):
			names.append(String(m.get("name", "?")))
		rows.append(_row(hood.t("Fireteam %s") % String(t.get("name", "")), str(names.size()), PhoneWindow.DIM, _pick_team.bind(t),
			", ".join(names) if not names.is_empty() else hood.t("Nobody left")))
	return _page("Fireteams", rows)


func _team_page() -> Dictionary:
	var rows: Array = []
	for m: Dictionary in (_team.get("members", []) as Array):
		var line: String = hood.t("On duty") if bool(m.get("on_duty", false)) else (hood.t("Off duty") \
			if bool(m.get("online", false)) else hood.t("Offline"))
		rows.append(_row(String(m.get("name", "?")), hood.t(String(m.get("rank_name", ""))), PhoneWindow.DIM, Callable(), line))
	rows.append({"columns": 2, "grid": [
		{"id": "Members", "title": hood.t("Change members"), "press": _edit_team.bind(_team)},
		{"id": "Rename", "title": hood.t("Next call sign"), "press": _team_op.bind("team_name")},
		{"id": "Disband", "title": hood.t("Disband"), "press": _team_op.bind("team_disband")},
	]})
	return _page(hood.t("Fireteam %s") % String(_team.get("name", "")), rows)


## Officers below Captain, picked or not for this team; Save sends the pick.
func _team_pick_page() -> Dictionary:
	var picked := _team_cards.size()
	var rows: Array = [_button("Save", hood.t("Save (%d of %d)") % [picked, _team_max], _save_team) if picked > 0
		else _para(hood.t("Pick 1 to %d officers.") % _team_max)]
	var own := String(_team.get("name", ""))
	var who: Array = []
	for o: Dictionary in _roster:
		if _rank_index(String(o.get("rank", ""))) >= _rank_index("captain"):
			continue
		var card := String(o.get("card", ""))
		var other := String(o.get("team", ""))
		var rank: String = hood.t(String(o.get("rank_name", "")))
		var r := {}
		if other != "" and other != own:
			r = _row(String(o.get("name", "?")), "", PhoneWindow.DIM, Callable(), hood.t("In fireteam %s") % other)
		else:
			var on := _team_cards.has(card)
			r = _row(String(o.get("name", "?")), hood.t("Picked") if on else rank, CHIP_GOOD if on else PhoneWindow.DIM,
				_toggle_member.bind(card))
		r["group"] = rank
		who.append(r)
	rows.append_array(_grouped(who))
	return _page("Pick officers", rows)


## Real seconds as "5 min" or "2 h".
func _real_time(seconds: int) -> String:
	if seconds >= 3600:
		return "%d h" % (seconds / 3600)
	return "%d min" % maxi(seconds / 60, 1)


## The check screen: a title, one big line in the step's colour, a smaller line under it. Labels and colours only.
func _fill_check(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	_Row.set_header(entry["head"], CHECK_TITLE_KASTEL if _kastel_lore() else CHECK_TITLE)
	(entry["status"] as Label).text = ""
	var steps: Array = _check_steps(String(_check["verdict"]))
	var step := int(_check.get("step", -1))
	if step < 0 or step >= steps.size() - 1:
		return
	var s: Dictionary = steps[step]
	var colour: Color = CHIP_WHITE
	match String(s.get("colour", "")):
		"red":
			colour = CHIP_BAD
		"yellow":
			colour = CHIP_YELLOW
		"green":
			colour = CHIP_GOOD
	var big: Label = ui.phone._mono_label(hood.t(String(s.get("big", ""))), int(s.get("size", 28)), colour)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(ui.padded(big, 6, 40, 6, 10))
	list.add_child(_Row.para(hood.t(String(s.get("line", ""))), colour if colour != CHIP_WHITE else PhoneWindow.DIM, true))


# ------------------------------------------------------------------ tickets, arrests, searches

func _nearby_page() -> Dictionary:
	var title: String = {"ticket": "Ticket", "arrest": "Arrest", "search": "Search", "incident": "Incident log"}[_mode]
	var rows: Array = []
	match _mode:
		"search":
			rows.append(_button("SearchCar", hood.t("Search the nearest vehicle"), _search_car))
			rows.append(_para(hood.t("They must be cuffed, wanted or caught. A search only shows things: you choose what to seize."),
				PhoneWindow.DIM))
		"incident":
			rows.append(_button("Nobody", hood.t("Nobody, or don't know"), _pick_incident_target.bind({})))
			var logged := (_state.get("incidents", []) as Array).size()
			rows.append(_row(hood.t("Your incident logs"), str(logged), PhoneWindow.DIM, _open_incident_logs))
	rows.append(_head("Players near you"))
	if _nearby.is_empty():
		rows.append(_para(hood.t("Nobody near you.") if _mode == "incident" else hood.t("Nobody near you. Get within %.0f m.")
			% float(_ranges["ticket_range" if _mode == "ticket" else "arrest_range"])))
	for p: Dictionary in _nearby:
		var line: String = hood.t("%.0f m away") % float(p.get("distance", 0.0))
		if bool(p.get("officer", false)):
			line += hood.t(", officer on duty")
		var value := ""
		var colour := PhoneWindow.DIM
		if bool(p.get("jailed", false)):
			value = hood.t("Jailed")
		elif int(p.get("warrants", 0)) > 0:
			value = hood.t("Warrant")
			colour = CHIP_BAD
		rows.append(_row(String(p.get("name", "?")), value, colour, _pick_target.bind(p), line))
	return _page(title, rows)


func _search_car() -> void:
	net.request("police", {"op": "search_car"})
	_show("home")


## What a search turned up, each with Seize (op seize {search, row}) or Seized. Nothing is taken unless the officer taps
## it; the server pays any city reward and says so in police_result.
func _found_page() -> Dictionary:
	var finds: Array = _found.get("rows", [])
	var who := String(_found.get("who", "?"))
	var rows: Array = [_para(hood.t("Nothing illegal on %s.") % who if finds.is_empty()
		else hood.t("On %s. Seize what you choose; leaving it is fine too.") % who)]
	for raw: Variant in finds:
		if not raw is Dictionary:
			continue
		var r: Dictionary = raw
		var n := int(r.get("count", 1))
		var title := String(r.get("name", "?")) if n == 1 else "%d %s" % [n, String(r.get("name", "?"))]
		var line := "%s, %s" % [hood.t(String(r.get("where", ""))), hood.t(String(r.get("why", "")))]
		if r.get("serial") is String and String(r["serial"]) != "":
			line += ", " + hood.t(String(r["serial"]))   # M13: a gun's serial, as the server reads it
		if bool(r.get("seized", false)):
			rows.append(_row(title, hood.t("Seized"), PhoneWindow.DIM, Callable(), line))
		elif not bool(r.get("can_seize", true)):   # legal kit: shown, never taken
			rows.append(_row(title, hood.t("Legal"), PhoneWindow.DIM, Callable(), line))
		else:
			rows.append(_row(title, hood.t("Seize"), CHIP_YELLOW, _seize.bind(int(_found.get("id", 0)), int(r.get("row", -1))), line))
	return _page("Found", rows)


func _seize(search_id: int, row: int) -> void:
	_status = ""
	net.request("police", {"op": "seize", "search": search_id, "row": row})


func _offence_page() -> Dictionary:
	var rows: Array = [_para(hood.t("%s: what for?") % String(_target.get("name", "?")))]
	for o: Dictionary in _state.get("offences", []):
		rows.append(_row(hood.t(String(o.get("name", ""))), "%s to %s" % [GameState.format_money(int(o.get("min", 0))),
			GameState.format_money(int(o.get("max", 0)))], PhoneWindow.DIM, _pick_offence.bind(o)))
	return _page("Ticket", rows)


func _fine_page() -> Dictionary:
	var lo := int(_offence.get("min", 0))
	var hi := int(_offence.get("max", 0))
	var entries: Array = []
	var seen := {}
	for i in FINE_STEPS:
		var fine := lo + int(round(float(hi - lo) * i / float(FINE_STEPS - 1) / 10.0)) * 10
		fine = clampi(fine, lo, hi)
		if seen.has(fine):
			continue
		seen[fine] = true
		entries.append({"id": "Fine%d" % fine, "title": GameState.format_money(fine), "press": _give_ticket.bind(fine)})
	return _page("Ticket", [_row(String(_target.get("name", "?")), hood.t(String(_offence.get("name", "")))),
		_head("Give a ticket of"), {"grid": entries, "columns": 2}])


func _mine_page() -> Dictionary:
	var tickets: Array = _state.get("tickets", [])
	if tickets.is_empty():
		return _page("My tickets", [_para(hood.t("Nothing to pay."))])
	var rows: Array = [_para(hood.t("Tap one to pay it in cash."), PhoneWindow.DIM)]
	var cash := GameState.cash_count() if GameState != null else 0
	for t: Dictionary in tickets:
		var owed := int(t.get("owed", 0))
		var warrant := String(t.get("state", "")) == "warrant"
		var left := maxi(int(t.get("left", 0)) - _elapsed_game(), 0)
		rows.append(_row(hood.t(String(t.get("offence", ""))), GameState.format_money(owed), CHIP_GOOD if cash >= owed else CHIP_BAD,
			_ask.bind("pay", {"id": String(t.get("id", ""))}),
			hood.t("Warrant: pay or be arrested") if warrant else hood.t("Due in %s, then a warrant") % _time(left)))
	return _page("My tickets", rows)


# ------------------------------------------------------------------ lookups

func _ask_list() -> void:
	_list_ms = Time.get_ticks_msec()
	_list_why = ""


func _list_answered() -> void:
	_list_ms = -1
	_list_why = ""


## What an empty list says: "none" (`empty`) only after the server's answer.
func _list_words(empty: String) -> String:
	if _list_why != "":
		return hood.t(_list_why)
	if _list_ms < 0:
		return hood.t(empty)
	return hood.t("Asking...") if Time.get_ticks_msec() - _list_ms < LIST_WAIT_MS else hood.t("Information unavailable.")


func _open_warrants() -> void:
	_ask_list()
	_warrant_rows = []
	net.request("police", {"op": "warrants"})
	_show("warrants")


func _on_warrants(data: Variant) -> void:
	if data is Dictionary and (data as Dictionary).get("rows") is Array:
		_warrant_rows = data["rows"]
		_list_answered()
		_refresh()


func _warrants_page() -> Dictionary:
	var rows: Array = []
	for w: Dictionary in _warrant_rows:
		var online := bool(w.get("online", false))
		var r := _row(String(w.get("name", "?")), GameState.format_money(int(w.get("owed", 0))), CHIP_BAD, Callable(),
			hood.t("%s, %s ago") % [hood.t(String(w.get("offence", ""))), _time(int(w.get("ago", 0)))]
			+ (hood.t(", in the city now") if online else ""))
		if w.has("left"):   # a case file's, signed: nothing is owed, it runs out
			r["value"] = hood.t("%s left") % _real_time(int(w["left"]))
			r["detail"] = hood.t(String(w.get("offence", ""))) + (hood.t(", in the city now") if online else "")
		r["group"] = hood.t("In the city now") if online else hood.t("Not in the city")
		rows.append(r)
	return _page(_group if _group != "" else "Warrants", _grouped(rows) if not rows.is_empty() else [_para(_list_words("No open warrants."))])


func _open_radios() -> void:
	_ask_list()
	_radio_rows = []
	_freq_armed_ms = -100000
	net.request("police", {"op": "radios"})
	_show("radios")


func _on_radios(data: Variant) -> void:
	if data is Dictionary and (data as Dictionary).get("rows") is Array:
		_radio_rows = data["rows"]
		_list_answered()
		_refresh()


func _radios_page() -> Dictionary:
	var armed := Time.get_ticks_msec() - _freq_armed_ms < FREQ_CONFIRM_MS
	var out: Array = [_row(hood.t("New radio frequency"), hood.t("Sure?") if armed else "", CHIP_BAD, _new_frequency,
		hood.t("Tap again to confirm") if armed else hood.t("Cuts off all lost police radios")),
		_row(hood.t("Report my radio"), "", PhoneWindow.FG, _report_radio, hood.t("Lost or robbed"))]
	if _radio_rows.is_empty():
		out.append(_para(_list_words("No radio is reported.")))
		return _page("Missing radios", out)
	out.append(_para(hood.t("Someone may listen in. Kill one, or change the frequency."), PhoneWindow.DIM))
	var rows: Array = []
	for r: Dictionary in _radio_rows:
		var serial := int(r.get("serial", 0))
		var ems := String(r.get("kind", "")) == "ems"
		var title: String = hood.t("EMS radio #%d") if ems else hood.t("Police radio #%d")
		var line: String = hood.t("Issued to %s, reported %s ago") % [String(r.get("name", "?")), _real_time(int(r.get("ago", 0)))]
		if bool(r.get("cut", false)):
			line = hood.t("No signal. ") + line
		var row := _row(title % serial, hood.t("Kill"), CHIP_BAD, _kill_radio.bind(serial), line)
		row["group"] = hood.t("EMS radios") if ems else hood.t("Police radios")
		rows.append(row)
	out.append_array(_grouped(rows))
	return _page("Missing radios", out)


func _new_frequency() -> void:
	_status = ""
	if Time.get_ticks_msec() - _freq_armed_ms < FREQ_CONFIRM_MS:
		_freq_armed_ms = -100000
		net.request("police", {"op": "radio_freq"})
	else:
		_freq_armed_ms = Time.get_ticks_msec()
	_refresh()


## Our own radio is gone: only now is it on this list.
func _report_radio() -> void:
	_status = ""
	net.request("police", {"op": "radio_lost"})


func _kill_radio(serial: int) -> void:
	_status = ""
	net.request("police", {"op": "radio_kill", "serial": serial})


# ------------------------------------------------------------------ bodycam

## The officer's own bodycam fines (server police_state fines, newest first). Each opens its own page.
func _bodycam_rows() -> Array:
	var out: Array = []
	for f: Dictionary in (_state.get("fines", []) as Array):
		out.append(_row(hood.t(String(f.get("what", ""))), "-" + GameState.format_money(int(f.get("fine", 0))), CHIP_BAD,
			_open_bodycam.bind(_fine_key(f)), hood.t("%s ago") % _time(int(f.get("ago", 0)))))
	if out.is_empty():
		out.append(_para(hood.t("No incidents on your bodycam.")))
	return out


## One bodycam fine's key: its time and kind (the server sends `at` and `kind` since 2026-12-11), else what and how
## long ago (an older server).
func _fine_key(f: Dictionary) -> String:
	if f.has("at"):
		return "%d|%s" % [int(f.get("at", 0)), String(f.get("kind", f.get("what", "")))]
	return "%s|%d" % [String(f.get("what", "")), int(f.get("fine", 0))]


func _open_bodycam(key: String) -> void:
	_bodycam_key = key
	_show("bodycam")


## One bodycam incident, laid out like a file: what, the fine, the bank, when, and what the bodycam watches for.
func _bodycam_page() -> Dictionary:
	var fine_row := {}
	for f: Dictionary in (_state.get("fines", []) as Array):
		if _fine_key(f) == _bodycam_key:
			fine_row = f
			break
	if fine_row.is_empty():
		return _page("Incident", [_para(hood.t("That incident is no longer on your bodycam."))])
	var fine := int(fine_row.get("fine", 0))
	var taken := int(fine_row.get("taken", 0))
	var rows: Array = [_row(hood.t(String(fine_row.get("what", ""))), "", PhoneWindow.FG, Callable(),
			hood.t("%s ago, in game time") % _time(int(fine_row.get("ago", 0)))),
		_para(hood.t(String(BODYCAM_ABOUT.get(String(fine_row.get("kind", "")), "The bodycam flagged this while you were on duty.")))),
		_head("The fine"), _row(hood.t("Fine"), GameState.format_money(fine), CHIP_BAD),
		_row(hood.t("Taken from your bank"), GameState.format_money(taken))]
	if taken < fine:
		rows.append(_row(hood.t("Your bank ran dry"), GameState.format_money(fine - taken)))
	var at := int(fine_row.get("at", 0))
	if at > 0:
		rows.append(_row(hood.t("Filed"), _cdate().unix_day(at, Time.get_datetime_string_from_unix_time(at, true).left(16))))
	var how := String(BODYCAM_HOW.get(String(fine_row.get("detail", "")), ""))
	if how != "":
		rows.append(_row(hood.t("How"), hood.t(how)))
	rows.append(_head("Avoiding it"))
	rows.append(_para(hood.t("Drive with care and only use force on warrants or people caught at a crime.")))
	return _page("Incident", rows)


# ------------------------------------------------------------------ incident log, completed jobs

func _open_incident() -> void:
	_incident_target = {}
	_incident_text = ""
	_go_nearby("incident")


func _open_incident_logs() -> void:
	_show("incident_logs")


## The officer's newest logs (server police_state incidents), on their own page (a row on the incident picker opens it).
func _incident_logs_page() -> Dictionary:
	var rows: Array = []
	for r: Dictionary in (_state.get("incidents", []) as Array):
		var who := String(r.get("name", ""))
		var where := String(r.get("where", ""))
		var line: String = hood.t("%s ago") % _time(int(r.get("ago", 0)))
		if who != "":
			line += hood.t(", against %s") % who
		if where != "":
			line += ", " + where
		rows.append(_row(String(r.get("text", "")), "", PhoneWindow.FG, Callable(), line))
	return _page("Incident logs", rows if not rows.is_empty() else [_para(hood.t("Nothing logged yet."))])


func _pick_incident_target(player: Dictionary) -> void:
	_incident_target = player
	_show("incident_text")


func _set_incident_text(text: String) -> void:
	_incident_text = text.substr(0, INCIDENT_MAX)
	_refresh()


func _file_incident() -> void:
	if _incident_text.strip_edges().length() < 3:
		_status = hood.t("Write what happened first.")
		_refresh()
		return
	_stop_typing()
	net.request("police", {"op": "incident", "target": int(_incident_target.get("peer", 0)), "text": _incident_text})
	_incident_text = ""
	_show("home")


## Who it is against, the text box (tap to type, Enter logs it), Log it, quick texts.
func _incident_text_page() -> Dictionary:
	var who: String = String(_incident_target.get("name", "")) if not _incident_target.is_empty() else hood.t("nobody")
	var rows: Array = [_para(hood.t("Against %s. What happened?") % who),
		{"title": "", "render": _add_incident_field, "sig": "%s|%s" % [_incident_text, _typing()]}]
	if _Row.text_width(_incident_text, _Row.TEXT) > FIELD_W:   # the box shows one line: the whole text under it
		rows.append(_para(_incident_text))
	rows.append(_button("LogIt", hood.t("Log it"), _file_incident, false,
		PhoneWindow.FG if _incident_text.strip_edges().length() >= 3 else PhoneWindow.DIM))
	rows.append(_head("Or start from"))
	for preset: String in INCIDENT_PRESETS:
		rows.append(_row(hood.t(preset), "", PhoneWindow.FG, _set_incident_text.bind(hood.t(preset))))
	return _page("Incident log", rows)


func _add_incident_field(_ui, list: VBoxContainer) -> void:
	var page: Control = null
	for entry: Dictionary in _pages:
		if entry["list"] == list:
			page = entry["page"]
	list.add_child(_incident_field(page))


## A text box like the Plates app's (views/plates.gd _field): typing through parts/phone_keys.gd.
func _incident_field(page: Control) -> Control:
	var field := LineEdit.new()
	field.name = "IncidentText"
	field.editable = false
	field.focus_mode = Control.FOCUS_NONE
	field.selecting_enabled = false
	field.context_menu_enabled = false
	field.placeholder_text = hood.t("Tap here: what happened")
	field.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.custom_minimum_size = Vector2(0, _Row.ROW_H)
	field.add_theme_font_override("font", _Row.font())
	field.add_theme_font_size_override("font_size", _Row.TEXT)
	field.add_theme_color_override("font_color", PhoneWindow.FG)
	field.add_theme_color_override("font_uneditable_color", PhoneWindow.FG)
	field.add_theme_color_override("font_placeholder_color", PhoneWindow.DIM)
	var typing := _typing()
	var sb: StyleBoxFlat = _Row.frame_box(PhoneWindow.BG, PhoneWindow.FG if typing else PhoneWindow.OUTLINE, _Row.BORDER)
	for state: String in ["normal", "focus", "read_only"]:
		field.add_theme_stylebox_override(state, sb)
	field.text = _incident_text + ("_" if typing else "")
	field.gui_input.connect(func(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_start_typing(page)
			field.accept_event())
	return field


func _phone_keys():
	return Engine.get_meta(&"hood_rp_phone_keys") if Engine.has_meta(&"hood_rp_phone_keys") else null


func _typing() -> bool:
	var keys = _phone_keys()
	return keys != null and is_instance_valid(keys) and bool(keys.typing_for(self))


func _start_typing(page: Control) -> void:
	var keys = _phone_keys()
	if keys == null or not is_instance_valid(keys):
		_status = hood.t("Typing isn't available: the HOOD RP client is incomplete. Tap a quick text instead.")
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


## One key typed: Enter logs it, Esc stops typing, the rest edits the text.
func _on_key(event: InputEventKey) -> void:
	var keys = _phone_keys()
	if keys == null or not is_instance_valid(keys):
		return
	match event.keycode:
		KEY_ESCAPE:
			_stop_typing()
			return
		KEY_ENTER, KEY_KP_ENTER:
			_file_incident()
			return
	var typed: String = keys.edit(_incident_text, event, INCIDENT_MAX)
	if typed != _incident_text:
		_incident_text = typed
		_refresh()


func _open_jobs_done() -> void:
	_show("jobs_done")


## Completed police jobs, newest first (views/police_jobs.gd history_rows).
func _jobs_done_page() -> Dictionary:
	var jobs := _jobs_view()
	var done: Array = jobs.call(&"history_rows", "police") if jobs != null and jobs.has_method(&"history_rows") else []
	return _page("Completed jobs", done if not done.is_empty() else [_para(hood.t("No completed jobs yet."))])


# ------------------------------------------------------------------ EMS (views/ems.gd makes its screens in this app)

## views/plates.gd (car keys and plates), or null when it isn't loaded.
func _plates_view() -> Object:
	var v: Object = Engine.get_meta(&"hood_rp_plates") if Engine.has_meta(&"hood_rp_plates") else null
	return v if v != null and is_instance_valid(v) else null


## views/investigations.gd (J39), or null.
func _invest_view() -> Object:
	return Engine.get_meta(&"hood_rp_investigations_view") if Engine.has_meta(&"hood_rp_investigations_view") else null


func _ems_view() -> Object:
	return Engine.get_meta(&"hood_rp_ems_view") if Engine.has_meta(&"hood_rp_ems_view") else null


## views/ems.gd, plates.gd and police_jobs.gd: show one of their screens, or go home.
func go(mode: String) -> void:
	_show(mode)


## views/ems.gd: its state changed; redraw if open.
func refresh() -> void:
	_refresh()


func _rank_index(rank: String) -> int:
	var ranks: Array = _state.get("ranks", [])
	for i in ranks.size():
		if String((ranks[i] as Dictionary).get("id", "")) == rank:
			return i
	return 0


func _num(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, round(value)) else "%.1f" % value


# ------------------------------------------------------------------ time

## Game seconds since the state came, so timers count down between updates.
func _elapsed_game() -> int:
	return int((Time.get_ticks_msec() - _state_ms) / 1000.0 * GAME_PER_REAL)


func _left(key: String) -> int:
	return maxi(int(_state.get(key, 0)) - _elapsed_game(), 0) if int(_state.get(key, 0)) > 0 else 0


## Game seconds as in-game time: "3d 4h", "2h", "40m".
func _time(seconds: int) -> String:
	seconds = maxi(seconds, 0)
	var d := seconds / 86400
	var h := (seconds % 86400) / 3600
	if d > 0:
		return "%dd %dh" % [d, h]
	if h > 0:
		return "%dh" % h
	return "%dm" % maxi(seconds / 60, 1)


## ../city_date.gd: the city's date while `city_date` is on (docs/city_date.md).
func _cdate() -> GDScript:
	return load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("city_date.gd"))
