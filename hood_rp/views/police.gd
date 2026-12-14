extends Node
## Police app on the in-game phone (feature switch `police`; server: hood_rp_server modules/police.gd, design in
## docs/police.md). Drawn like the Leases app with the shared row (phone_row.gd). It only shows and asks; the server
## checks every request (who, on duty, distance between bodies, fines in range, cash).
##
## Screens (`_mode`):
##   home     (2026-12-10, drilldowns 2026-12-11) the duty block (Duty, EMS, Police car, Department gear), then for
##            officers these sections, in this order, each item in one place only (SECTIONS, home_plan()):
##              POLICE DATABASE          Plate lookup, People and records (Records app), Warrants      (inline)
##              FILE POLICE REPORT       Ticket, Arrest, Search, Incident log                          (inline)
##            then, under DEPARTMENT, one category row each that opens its own page (DRILL_SECTIONS, mode "section"):
##              Bodycam                  the officer's own bodycam fines, each a button to its own page
##              Job listings             open police jobs (views/police_jobs.gd rows without history), dispatch
##                                       calls, the fireteam, Fireteams (Captain and up), "List completed jobs"
##              My career and promotions Rank (the ladder), promotion application, Promotions pool, Wage, Officers,
##                                       Leave the police
##            hooked sections (add_section, e.g. Calls for service) stay inline up to HOOK_INLINE_MAX rows, else they
##            become a category row too. Then My tickets, Join (not an officer) and a "My record" row (everyone).
##            A player who is not an officer sees only that last block.
##   section  one category's page (_section_id: bodycam, jobs, career, record or a hook id). Back: home
##   warrants open warrants (op warrants -> police_warrants)
##   bank_leads (J38) the bank's deposit leads (op bank_leads -> police_bank_leads): who, why and the figures on file;
##            no place. The server refuses below its lead rank (the reason shows on the page)
##   incident players near the officer plus "Nobody / don't know" and a "Your incident logs" row; pick one;
##            incident_text: type what happened (or tap a preset), then LOG IT (op incident {target, text})
##   incident_logs the officer's last logs. Back: incident
##   jobs_done completed police jobs (views/police_jobs.gd history_rows). Back: the Job listings page
##   bodycam  (2026-12-11) one bodycam incident: what happened, the fine, what was taken from the bank and what the
##            bank was short, when, and what the bodycam watches for (BODYCAM_ABOUT). Back: the Bodycam page
##   ticket   players near the officer (from the server); pick one
##   offence  the offence list; pick one
##   fine     a few fines inside that offence's range; pick one to give the ticket
##   arrest   players near the officer with WARRANT / CAUGHT chips; pick one to arrest
##   search   (2026-12-11) "The nearest vehicle" (op search_car) then players near the officer; pick one (op search
##            {target}). The server needs cause (cuffed, wanted, caught) and answers police_search
##   found    what the search turned up (police_search rows): SEIZE on each (op seize {search, row}), SEIZED once taken.
##            Nothing is taken unless the officer taps it; a seizure may pay a city reward (police_result says)
##   mine     my unpaid tickets and warrants; pick one to pay from pocket cash
##   check    the phone checking its owner (police_phone from the server): big words, game sounds, then home
##   ranks    the rank ladder and what each rank unlocks at the armoury (officers). Back: the career page
##            (roster and promos too; teams goes back to the Job listings page)
##   roster   every officer and their rank (police_roster); the Chief taps one below Chief to change their rank. A force
##            over ROSTER_INLINE_MAX shows one category row per rank (roster_groups) that opens that rank's officers
##   promote  the ranks below Chief for the officer picked; pick one to promote or demote them (Chief only)
##   promos   promotion applications (police and EMS) this officer may see; promo: one of them, APPROVE or DENY
##   teams    fireteams (Captains and the Chief); team: one of them; team_pick: its members (green ON / red OFF)
##   orders*  giving a task to lower-ranked officers: drawn by views/police_jobs.gd (fill / back)
##   plates*  Plate lookup (on duty): drawn by views/plates.gd (fill_police / back), feature car_keys
## 2026-12-08: home also shows the wage, the officer's fireteam and the newest bodycam fines (police_state fines,
## wage, team, promos). Promotion: APPLY FOR PROMOTION when eligible (op promo_apply {service}); signers use op
## promo_decide {key, approve, reason}. Fireteams: ops team_make {cards}, team_name {id}, team_set {id, cards},
## team_disband {id}.
## The phone's back button steps back through these (loader api/phone.gd `on_back`).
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
## arrest {target} | pay {id} | car | gear | roster | rank {card, rank}}. Replies: `police_state`, `police_nearby`,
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
const CHIP_GREY := Color(0.45, 0.45, 0.42)
## The home screen's sections, in order: [id, title]. Other views add theirs with add_section (below).
const SECTIONS := [["database", "POLICE DATABASE"], ["report", "FILE POLICE REPORT"], ["bodycam", "BODYCAM INCIDENTS"],
	["jobs", "JOB LISTINGS"], ["career", "MY CAREER AND PROMOTIONS"]]
## The id the Services app's "Calls for service" section is meant to use with add_section. Nothing is registered under
## it here: the hook stays empty until that view calls add_section(CALLS_SECTION, "CALLS FOR SERVICE", rows_fn, after).
const CALLS_SECTION := "calls_for_service"
## Sections (of SECTIONS) that show as one category row on home and open their own page (Rekington 2026-12-11:
## "drilldowns where possible but only for logical reasons"). Database and report stay inline: short and used at once.
const DRILL_SECTIONS := ["bodycam", "jobs", "career"]
## A hooked section with more rows than this opens its own page too.
const HOOK_INLINE_MAX := 3
## The header over the category rows on home.
const DEPARTMENT := "DEPARTMENT"
## Page titles of the category pages ("section" mode); a hook's page uses its own title.
const SECTION_PAGES := {"bodycam": "BODYCAM", "jobs": "JOB LISTINGS", "career": "MY CAREER", "record": "MY RECORD"}
## Incident log: longest text (the server cuts at 200 too) and quick texts an officer can tap and then edit.
## A force bigger than this shows the Officers page as one category row per rank (highest first) that opens its officers.
const ROSTER_INLINE_MAX := 6
const INCIDENT_MAX := 200
const INCIDENT_PRESETS := ["Stopped and searched, nothing found", "Warned and let go", "Vehicle pursuit",
	"Shots fired, scene secured", "Used force to detain"]

var _Row: GDScript
var hood
var net: Node
var _pages: Array[Dictionary] = []   # {page, ui, list, status, title} per built phone
var _icons: Array = []
var _state := {}                     # last police_state
var _state_ms := 0                   # Time.get_ticks_msec() when it came, to count timers down
var _nearby: Array = []              # last police_nearby players
var _ranges := {"ticket_range": 5.0, "arrest_range": 3.0}   # metres, from police_nearby
var _mode := "home"
var _target := {}                    # the player picked for a ticket or arrest
var _found := {}                     # the last police_search: {id, kind, who, rows: [{row, item, name, count, where, why, kind, seized}], left}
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
var _lead_rows: Array = []            # last police_bank_leads rows
var _incident_target := {}            # the player picked for an incident log ({} = nobody)
var _incident_text := ""
var _bodycam_key := ""                # the bodycam incident open on the "bodycam" page (_fine_key)
var _section_id := ""                 # the category open on the "section" page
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
	net.on("police_bank_leads", _on_bank_leads)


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
	var title: Control = ui.title("POLICE")
	page.add_child(title)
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
	_mode = "check" if not _check.is_empty() else "home"
	net.request("police", {"op": "state"})
	_refresh()


func _on_back(_page: Control, _phone) -> bool:
	match _mode:
		"check":
			_end_check()
		"fine":
			_mode = "offence"
		"offence":
			_go_nearby("ticket")
			return true
		"ticket", "arrest", "search", "mine", "warrants", "bank_leads", "incident", "found", "section":
			_mode = "home"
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
	if _on() and _check.is_empty() and bool(_state.get("officer", false)) != was_officer 			and bool(_state.get("officer", false)) != _device_locked:
		_device_hold = _device_locked   # a check is coming: switch apps at its flip step, not now
		_await_until = Time.get_ticks_msec() + int(AWAIT_CHECK * 1000.0)
	var officer_only: bool = _mode in ["ticket", "offence", "fine", "arrest", "search", "found", "ranks", "roster",
			"promote", "promos", "promo", "teams", "team", "team_pick", "warrants", "bank_leads", "incident", "incident_text",
			"incident_logs", "jobs_done", "bodycam"] or _mode.begins_with("ems") or _mode.begins_with("orders") \
			or (_mode == "section" and _section_id != "record")
	if not bool(_state.get("officer", false)) and officer_only:
		_mode = "home"
	_apply_duty()
	_apply_device()
	_refresh()


## A search's finds (server police.gd _search / _search_car / _seize): opens the FOUND screen.
func _on_found(data: Variant) -> void:
	if not data is Dictionary or (data as Dictionary).is_empty():
		return
	_found = data
	_mode = "found"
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
	_mode = "fine"
	_status = ""
	_refresh()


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
	_mode = "mine"
	_status = ""
	_refresh()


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
	_mode = "ranks"
	_status = ""
	_refresh()


func _open_roster() -> void:
	_mode = "roster"
	_roster_rank = ""
	_status = ""
	net.request("police", {"op": "roster"})
	_refresh()


func _open_roster_rank(rank: String) -> void:
	_roster_rank = rank
	_status = ""
	_refresh()


func _pick_officer(officer: Dictionary) -> void:
	_picked = officer
	_mode = "promote"
	_status = ""
	_refresh()


func _jobs_view() -> Object:
	return Engine.get_meta(&"hood_rp_police_jobs_view") if Engine.has_meta(&"hood_rp_police_jobs_view") else null


func _open_promos() -> void:
	_mode = "promos"
	_status = ""
	_refresh()


func _pick_promo(row: Dictionary) -> void:
	_promo = row
	_mode = "promo"
	_status = ""
	_refresh()


func _decide(approve: bool, reason: String) -> void:
	net.request("police", {"op": "promo_decide", "key": String(_promo.get("key", "")), "approve": approve,
		"reason": reason})
	_mode = "promos"
	_status = ""
	_refresh()


func _open_teams() -> void:
	_mode = "teams"
	_status = ""
	net.request("police", {"op": "roster"})
	_refresh()


func _pick_team(team: Dictionary) -> void:
	_team = team
	_mode = "team"
	_status = ""
	_refresh()


## Pick members: a new fireteam (team {}) or the picked one's members.
func _edit_team(team: Dictionary) -> void:
	_team = team
	_team_cards = []
	for m: Dictionary in (team.get("members", []) as Array):
		_team_cards.append(String(m.get("card", "")))
	_mode = "team_pick"
	_status = ""
	_refresh()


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
	_mode = "roster"
	_roster_rank = ""
	_status = ""
	_refresh()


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


func _fill(entry: Dictionary) -> void:
	var list: VBoxContainer = entry["list"]
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()
	var status: Label = entry["status"]
	(entry["title"] as Label).text = "POLICE"
	if not _on():
		status.text = hood.t("There is no police force on this server.")
		return
	if _state.is_empty():
		status.text = hood.t("Calling the station...")
		return
	if _mode == "check" and not _check.is_empty():
		_fill_check(entry)
		return
	match _mode:
		"ticket", "arrest", "search":
			_fill_nearby(entry)
		"offence":
			_fill_offences(entry)
		"fine":
			_fill_fines(entry)
		"mine":
			_fill_mine(entry)
		"ranks":
			_fill_ranks(entry)
		"roster":
			_fill_roster(entry)
		"promote":
			_fill_promote(entry)
		"promos":
			_fill_promos(entry)
		"promo":
			_fill_promo(entry)
		"teams":
			_fill_teams(entry)
		"team":
			_fill_team(entry)
		"team_pick":
			_fill_team_pick(entry)
		"warrants":
			_fill_warrants(entry)
		"bank_leads":
			_fill_bank_leads(entry)
		"incident":
			_fill_nearby(entry)
		"incident_text":
			_fill_incident_text(entry)
		"jobs_done":
			_fill_jobs_done(entry)
		"bodycam":
			_fill_bodycam(entry)
		"section":
			_fill_section(entry)
		"incident_logs":
			_fill_incident_logs(entry)
		"found":
			_fill_found(entry)
		_:
			if _mode.begins_with("orders") and _jobs_view() != null:
				_jobs_view().call(&"fill", entry, _mode)
			elif _mode.begins_with("ems") and _ems_view() != null:
				_ems_view().call(&"fill", entry, _mode)
			elif _mode.begins_with("plates") and _plates_view() != null:
				_plates_view().call(&"fill_police", entry, _mode)
			else:
				_fill_home(entry)


## The home screen: the duty block, then (officers) the sections of SECTIONS in that order with any hooked section
## (add_section) at its place, then the player's own tickets and record. Each item appears once in the whole app.
func _fill_home(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var officer := bool(_state.get("officer", false))
	var on_duty := bool(_state.get("on_duty", false))
	var jail_left := _left("jail_left")
	var line := ""
	if jail_left > 0:
		line = hood.t("In jail: %s left.") % _time(jail_left)
	elif officer:
		var rank_name: String = hood.t(String(_state.get("rank_name", "Officer")))
		line = (hood.t("%s, on duty.") if on_duty else hood.t("%s, off duty.")) % rank_name
	else:
		line = hood.t("City police.")
	(entry["status"] as Label).text = _status if _status != "" else line
	var in_department := false
	for section: Dictionary in home_plan():
		var drill := bool(section.get("drill", false))
		if drill and not in_department:   # one header over a run of category rows
			list.add_child(_section_header(ui, "department", DEPARTMENT))
		in_department = drill
		if String(section.get("title", "")) != "":
			list.add_child(_section_header(ui, String(section["id"]), String(section["title"])))
		_draw_rows(ui, list, section.get("rows", []))


## Rows as home_plan gives them: {render} draws itself, the rest go through the shared row.
func _draw_rows(ui, list: VBoxContainer, rows: Array) -> void:
	for r: Dictionary in rows:
		if r.has("render"):
			(r["render"] as Callable).call(ui, list)
		else:
			list.add_child(_Row.make(ui, r.get("glyph", &"news"), String(r.get("title", "")),
				String(r.get("sub", "")), String(r.get("chip", "")), r.get("colour", CHIP_GREY),
				r.get("action", Callable())))


## A section title in the phone's own font and dim colour (no new art). Named Section_<id> for the tester.
func _section_header(ui, id: String, title: String) -> Control:
	var label: Label = ui.phone._mono_label(hood.t(title), 12, PhoneWindow.DIM)
	label.name = "Section_" + id
	return ui.padded(label, 12, 10, 12, 2)


## Hooks another view (views/services.gd, Calls for service) uses to put a section of its own on the Police app's home
## screen (2026-12-10). Returns true when added (an existing hook with that id is replaced).
##   id        short id, e.g. "calls_for_service" (CALLS_SECTION); not one of SECTIONS
##   title     the section title as shown, e.g. "CALLS FOR SERVICE"
##   rows_fn   Callable() -> Array of rows, each {glyph: StringName, title, sub, chip: String, colour: Color,
##             action: Callable} (an empty Callable makes a plain row), or {title, render: Callable(ui, list)} to add
##             its own Controls. Called on every redraw (every REDRAW_EVERY seconds while the app is open), officers
##             only. An empty Array hides the whole section, title included.
##   after     the id of the section it follows (one of SECTIONS or another hook); "" puts it after the last section.
## The section draws on duty and off duty alike: rows_fn decides what an officer off duty sees.
func add_section(id: String, title: String, rows_fn: Callable, after: String = "") -> bool:
	if id == "" or not rows_fn.is_valid() or SECTIONS.any(func(s: Array) -> bool: return s[0] == id):
		return false
	remove_section(id)
	_hooks.append({"id": id, "title": title, "rows_fn": rows_fn, "after": after})
	_refresh()
	return true


## Takes a hooked section off the home screen.
func remove_section(id: String) -> void:
	_hooks = _hooks.filter(func(h: Dictionary) -> bool: return String(h["id"]) != id)
	_refresh()


## The home screen as data, in drawing order: [{id, title, rows, drill}] ("" title: rows without a header). A `drill`
## section is one category row (its `drill` key names the section) that opens the section's page; section_rows(id)
## gives that page's rows. The tester reads both (parts/selftest_police.gd); _fill_home draws it.
func home_plan() -> Array:
	var out: Array = []
	var officer := bool(_state.get("officer", false))
	out.append({"id": "duty", "title": "", "rows": _duty_rows()})
	if officer:
		var placed := {}
		var order: Array = []
		for s: Array in SECTIONS:
			order.append(String(s[0]))
		for h: Dictionary in _hooks:   # hooked sections go after the section they name, else last
			var at := order.find(String(h["after"]))
			order.insert(at + 1 if at >= 0 else order.size(), String(h["id"]))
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
	out.append({"id": "mine", "title": "", "rows": _own_rows()})
	return out


## Section ids of the officer's home screen in drawing order (titled and category sections), for the tester.
func home_sections() -> Array:
	var ids: Array = []
	for section: Dictionary in home_plan():
		if String(section.get("title", "")) != "" or bool(section.get("drill", false)):
			ids.append(String(section["id"]))
	return ids


## The rows of a category's own page (bodycam, jobs, career, record or a hook id); [] for anything else.
func section_rows(id: String) -> Array:
	if id == "record":
		return _record_rows()
	var section := _section(id)
	return section.get("rows", []) if not section.is_empty() else []


## Does this section show as a category row on home? DRILL_SECTIONS always, a hook when it is long.
func _drills(id: String, rows: Array) -> bool:
	if DRILL_SECTIONS.has(id):
		return true
	return _hooks.any(func(h: Dictionary) -> bool: return String(h["id"]) == id) and rows.size() > HOOK_INLINE_MAX


func _open_section(id: String) -> void:
	_section_id = id
	_mode = "section"
	_status = ""
	_refresh()


## The one row a drilldown section shows on home: what is inside at a glance, tap to open.
func _category_row(section: Dictionary) -> Dictionary:
	var id := String(section["id"])
	var rows: Array = section["rows"]
	var r: Dictionary
	match id:
		"bodycam":
			r = _bodycam_category()
		"jobs":
			r = _jobs_category(rows)
		"career":
			r = _career_category()
		_:
			var title := String(section.get("title", id)).to_lower()
			title = title.left(1).to_upper() + title.substr(1)
			r = _row(&"news", hood.t(title), hood.t("%d to look at") % rows.size(), str(rows.size()), CHIP_WHITE)
	r["action"] = _open_section.bind(id)
	r["drill"] = id
	return r


func _bodycam_category() -> Dictionary:
	var fines: Array = _state.get("fines", [])
	if fines.is_empty():
		return _row(&"vest", hood.t("Bodycam"), hood.t("No incidents on your bodycam"), hood.t("CLEAN"), CHIP_GOOD)
	var newest: Dictionary = fines[0]
	return _row(&"vest", hood.t("Bodycam"), hood.t("%d incident(s). Newest: %s, %s ago") % [fines.size(),
		hood.t(String(newest.get("what", ""))), _time(int(newest.get("ago", 0)))], str(fines.size()), CHIP_BAD)


func _jobs_category(rows: Array) -> Dictionary:
	var title: String = hood.t("Job listings")
	if not bool(_state.get("on_duty", false)):
		return _row(&"jobs", title, hood.t("Go on duty at the bank first. Fireteams inside"), hood.t("OFF DUTY"),
			CHIP_GREY)
	var asks := 0
	var current := ""
	var open := 0
	for r: Dictionary in rows:
		match String(r.get("kind", "")):
			"hammer_ask":
				asks += 1
			"current":
				current = String(r.get("title", ""))
			"open":
				if (r.get("action", Callable()) as Callable).is_valid():
					open += 1
			"status":
				return _row(&"jobs", title, String(r.get("sub", "")), hood.t("OPEN"), CHIP_GREY)
	var calls := (_state.get("dispatch", []) as Array).size()
	if asks > 0:
		return _row(&"jobs", title, hood.t("A breach request waits for your answer"), hood.t("ANSWER"), CHIP_YELLOW)
	if current != "":
		return _row(&"jobs", title, hood.t("On: %s. Tap for the job") % current, hood.t("ON JOB"), CHIP_YELLOW)
	var sub: String = hood.t("%d job(s) to apply for") % open
	if calls > 0:
		sub += hood.t(", %d dispatch call(s)") % calls
	return _row(&"jobs", title, sub, hood.t("OPEN"), CHIP_GOOD if open > 0 or calls > 0 else CHIP_WHITE)


func _career_category() -> Dictionary:
	var title: String = hood.t("My career and promotions")
	var rank_name: String = hood.t(String(_state.get("rank_name", "")))
	var mine: Dictionary = (_state.get("promos", {}) as Dictionary).get("police", {})
	var pool: Array = (_state.get("promos", {}) as Dictionary).get("pool", [])
	if String(mine.get("state", "none")) == "none" and bool(mine.get("eligible", false)) \
			and String(mine.get("next_name", "")) != "":
		return _row(&"star", title, hood.t("Eligible for %s: apply inside") % hood.t(String(mine.get("next_name", ""))),
			hood.t("APPLY"), CHIP_GOOD)
	if not pool.is_empty():
		return _row(&"star", title, hood.t("%d application(s) waiting for a signature") % pool.size(), hood.t("SIGN"),
			CHIP_YELLOW)
	return _row(&"star", title, hood.t("%s. Ranks, wage, officers, leaving") % rank_name, hood.t("VIEW"), CHIP_WHITE)


## A category's page: its rows, drawn like home.
func _fill_section(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var title := String(SECTION_PAGES.get(_section_id, ""))
	var line: String = hood.t("Tap one to open it.")
	match _section_id:
		"bodycam":
			line = hood.t("Bodycam fines, newest first. Tap one for its page.")
		"jobs":
			line = hood.t("Open jobs, dispatch and your fireteam.")
		"career":
			line = hood.t("Rank, promotions, wage and the force.")
		"record":
			line = hood.t("Your tickets and arrests, newest first.")
	if title == "":
		for h: Dictionary in _hooks:
			if String(h["id"]) == _section_id:
				title = String(h["title"])
	(entry["title"] as Label).text = title if title != "" else "POLICE"
	var rows := section_rows(_section_id)
	if rows.is_empty():
		line = hood.t("Nothing here right now.")
	(entry["status"] as Label).text = _status if _status != "" else line
	_draw_rows(ui, list, rows)


func _section(id: String) -> Dictionary:
	match id:
		"database":
			return {"id": id, "title": "POLICE DATABASE", "rows": _database_rows()}
		"report":
			return {"id": id, "title": "FILE POLICE REPORT", "rows": _report_rows()}
		"bodycam":
			return {"id": id, "title": "BODYCAM INCIDENTS", "rows": _bodycam_rows()}
		"jobs":
			return {"id": id, "title": "JOB LISTINGS", "rows": _jobs_rows()}
		"career":
			return {"id": id, "title": "MY CAREER AND PROMOTIONS", "rows": _career_rows()}
	for h: Dictionary in _hooks:
		if String(h["id"]) == id:
			var rows_v: Variant = (h["rows_fn"] as Callable).call() if (h["rows_fn"] as Callable).is_valid() else []
			return {"id": id, "title": String(h["title"]), "rows": rows_v if rows_v is Array else []}
	return {}


func _row(glyph: StringName, title: String, sub: String, chip: String, colour: Color, action := Callable()) -> Dictionary:
	return {"glyph": glyph, "title": title, "sub": sub, "chip": chip, "colour": colour, "action": action}


func _off_duty_row(what: String) -> Dictionary:
	return _row(&"vest", hood.t(what), hood.t("Go on duty at the bank first"), hood.t("OFF DUTY"), CHIP_GREY)


## Duty, EMS, the service car and the armoury (officers); nothing for anyone else.
func _duty_rows() -> Array:
	var out: Array = []
	if not bool(_state.get("officer", false)):
		return out
	var on_duty := bool(_state.get("on_duty", false))
	out.append(_row(&"vest", hood.t("Duty"),
		hood.t("At the bank: tap to go off duty") if on_duty else hood.t("At the bank: tap to go on duty, work apps only"),
		hood.t("ON") if on_duty else hood.t("OFF"), CHIP_GOOD if on_duty else CHIP_BAD,
		_ask.bind("duty", {"on": not on_duty})))
	if _ems_view() != null:   # EMS lives inside the Police app (views/ems.gd)
		out.append({"title": "EMS", "render": _render_ems})
	var price := int(_state.get("car_price", 0))
	var car_line: String = hood.t("A new one at the car dealer or the bank") if bool(_state.get("has_car", false)) \
		else hood.t("Ask at the car dealer's counter or the bank")
	car_line += ", " + (hood.t("free") if price <= 0 else GameState.format_money(price))
	out.append(_row(&"car", hood.t("Police car"), car_line, hood.t("GET"), CHIP_WHITE, _ask_car))
	if on_duty:
		out.append(_row(&"vest", hood.t("Department gear"), hood.t("What your rank unlocks, from the armoury"),
			hood.t("GET"), CHIP_GOOD, _ask.bind("gear")))
	return out


## Lookups: plates, people and their records, open warrants. On duty only.
func _database_rows() -> Array:
	if not bool(_state.get("on_duty", false)):
		return [_off_duty_row("Lookups")]
	var out: Array = []
	if _plates_view() != null:   # Plate lookup (views/plates.gd)
		out.append({"title": "Plate lookup", "render": _render_plates})
	if hood.phone.apps.has(RECORDS_APP):
		out.append({"title": "People and records", "render": _render_records})
	out.append(_row(&"news", hood.t("Warrants"), hood.t("Everyone with an unpaid ticket gone to warrant"),
		hood.t("LIST"), CHIP_BAD, _open_warrants))
	out.append(_row(&"news", hood.t("Bank leads"), hood.t("Unusual deposits the bank has on file"),
		hood.t("REQUEST"), CHIP_YELLOW, _open_bank_leads))
	return out


## Ticket, Arrest, Search, Incident log. On duty only.
func _report_rows() -> Array:
	if not bool(_state.get("on_duty", false)):
		return [_off_duty_row("Reports")]
	return [
		_row(&"news", hood.t("Ticket"), hood.t("A player near you"), hood.t("FINE"), CHIP_YELLOW, _go_nearby.bind("ticket")),
		_row(&"lock", hood.t("Arrest"), hood.t("Warrant, or caught at a crime"), hood.t("JAIL"), CHIP_BAD,
			_go_nearby.bind("arrest")),
		_row(&"person", hood.t("Search"), hood.t("A person or the nearest vehicle: cuffed, wanted or caught; seize what you find"),
			hood.t("SEARCH"), CHIP_YELLOW, _go_nearby.bind("search")),
		_row(&"news", hood.t("Incident log"), hood.t("Log what you did, against someone or nobody"), hood.t("LOG"),
			CHIP_WHITE, _open_incident),
	]


## The officer's own bodycam fines (server police_state fines, newest first). Each opens its own page.
func _bodycam_rows() -> Array:
	var out: Array = []
	for f: Dictionary in (_state.get("fines", []) as Array):
		var taken := int(f.get("taken", 0))
		out.append(_row(&"cash", hood.t(String(f.get("what", ""))),
			hood.t("%s taken from your bank, %s ago. Tap for details") % [GameState.format_money(taken),
				_time(int(f.get("ago", 0)))],
			"-" + GameState.format_money(int(f.get("fine", 0))), CHIP_BAD, _open_bodycam.bind(_fine_key(f))))
	if out.is_empty():
		out.append(_row(&"vest", hood.t("Clean bodycam"), hood.t("No incidents on your bodycam"), hood.t("CLEAN"),
			CHIP_GOOD))
	return out


## Open police jobs (views/police_jobs.gd, completed ones left out), the dispatch calls, the fireteam, then the row
## that lists completed jobs.
func _jobs_rows() -> Array:
	var out: Array = []
	var on_duty := bool(_state.get("on_duty", false))
	var jobs := _jobs_view()
	if not on_duty:
		out.append(_off_duty_row("Police jobs"))
	elif jobs != null and jobs.has_method(&"rows"):
		out.append_array(jobs.call(&"rows", "police", false))
		for d: Dictionary in (_state.get("dispatch", []) as Array).slice(0, 3):   # server police.gd `dispatch`
			out.append(_row(&"news", hood.t(String(d.get("text", ""))), hood.t("%s ago") % _time(int(d.get("ago", 0))),
				hood.t("CALL"), CHIP_BAD))
	var team: Dictionary = _state.get("team", {})
	if not team.is_empty():
		var mates := PackedStringArray()
		for m: Dictionary in (team.get("mates", []) as Array):
			mates.append("%s%s" % [String(m.get("name", "?")), hood.t(" (on duty)") if bool(m.get("on_duty", false)) else ""])
		out.append(_row(&"person", hood.t("Fireteam %s") % String(team.get("name", "")),
			", ".join(mates) if not mates.is_empty() else hood.t("Just you for now"), hood.t("TEAM"), CHIP_WHITE))
	if _rank_index(String(_state.get("rank", ""))) >= _rank_index("captain"):
		out.append(_row(&"person", hood.t("Fireteams"), hood.t("Make, change and disband teams"), hood.t("LEAD"),
			CHIP_YELLOW, _open_teams))
	if on_duty and jobs != null and jobs.has_method(&"history_rows"):
		var done: Array = jobs.call(&"history_rows", "police")
		out.append(_row(&"jobs", hood.t("List completed jobs"),
			hood.t("%d completed lately") % done.size() if not done.is_empty() else hood.t("None yet"),
			hood.t("LIST"), CHIP_WHITE if not done.is_empty() else CHIP_GREY, _open_jobs_done))
	return out


## Rank and the ladder, the officer's own application, the promotion pool, wage, the force, leaving.
func _career_rows() -> Array:
	var out: Array = []
	var chief := bool(_state.get("chief", false))
	var next: Dictionary = _state.get("next", {})
	var rank_sub: String = hood.t("Every rank, what it expects and where you stand")
	if not next.is_empty():
		var missing := String(next.get("missing", ""))
		if bool(next.get("gang", false)):
			rank_sub = hood.t("Gang history: you stay a cadet")
		elif missing == "":
			rank_sub = hood.t("Eligible for %s: apply") % hood.t(String(next.get("name", "")))
		else:
			rank_sub = hood.t("%s: %s") % [hood.t(String(next.get("name", ""))), hood.t(missing)]
	out.append(_row(&"star", hood.t("Rank: %s") % hood.t(String(_state.get("rank_name", ""))), rank_sub,
		hood.t("RANKS"), CHIP_YELLOW, _open_ranks))
	var promo := _promotion_row()
	if not promo.is_empty():
		out.append(promo)
	var pool: Array = (_state.get("promos", {}) as Dictionary).get("pool", [])
	if not pool.is_empty():
		out.append(_row(&"star", hood.t("Promotions"), hood.t("%d application(s) waiting for a signature") % pool.size(),
			hood.t("SIGN"), CHIP_YELLOW, _open_promos))
	var wage: Dictionary = _state.get("wage", {})
	if not wage.is_empty() and int(wage.get("pay", 0)) > 0:
		var on_duty := bool(_state.get("on_duty", false))
		var wage_sub: String = hood.t("Every %d in-game hours on duty, into your bank") % int(wage.get("hours", 6))
		if on_duty:
			wage_sub = hood.t("Next in %s on duty, into your bank") % _time(int(wage.get("left", 0)))
		out.append(_row(&"cash", hood.t("Wage"), wage_sub, GameState.format_money(int(wage.get("pay", 0))),
			CHIP_GOOD if on_duty else CHIP_GREY))
	out.append(_row(&"person", hood.t("Officers"), hood.t("Promote and demote") if chief else hood.t("Who's on the force"),
		hood.t("CHIEF") if chief else hood.t("LIST"), CHIP_YELLOW if chief else CHIP_WHITE, _open_roster))
	var lock_left := _left("lock_left")
	out.append(_row(&"key", hood.t("Leave the police"),
		hood.t("Signed up: %s left") % _time(lock_left) if lock_left > 0 else hood.t("Hand in your badge"),
		hood.t("LOCKED") if lock_left > 0 else hood.t("LEAVE"), CHIP_GREY if lock_left > 0 else CHIP_WHITE,
		_ask.bind("leave")))
	return out


## Everyone: their own tickets, joining (not an officer), their own record.
func _own_rows() -> Array:
	var out: Array = []
	var tickets: Array = _state.get("tickets", [])
	var warrants := tickets.filter(func(t: Dictionary) -> bool: return String(t.get("state", "")) == "warrant").size()
	out.append(_row(&"cash", hood.t("My tickets"),
		hood.t("Nothing to pay") if tickets.is_empty() else hood.t("%d to pay") % tickets.size(),
		hood.t("WARRANT") if warrants > 0 else str(tickets.size()),
		CHIP_BAD if warrants > 0 else (CHIP_YELLOW if not tickets.is_empty() else CHIP_GREY), _open_mine))
	if not bool(_state.get("officer", false)):
		if bool(_state.get("can_join", false)):
			out.append(_row(&"vest", hood.t("Join the police"),
				hood.t("You can't leave for %d in-game days") % int(_state.get("lock_days", 7)),
				hood.t("JOIN"), CHIP_GOOD, _ask.bind("join")))
		else:
			out.append(_row(&"vest", hood.t("Join the police"), hood.t("Ask an admin on this server"), hood.t("ADMIN"),
				CHIP_GREY))
	var history: Array = _state.get("history", [])
	var record := _row(&"news", hood.t("My record"),
		hood.t("Nothing on your record") if history.is_empty() else hood.t("%d recent ticket(s) and arrest(s)") % history.size(),
		hood.t("CLEAN") if history.is_empty() else str(history.size()), CHIP_GOOD if history.is_empty() else CHIP_GREY,
		_open_section.bind("record"))
	record["drill"] = "record"
	out.append(record)
	return out


## The player's own record (police_state history), on the "My record" page.
func _record_rows() -> Array:
	var out: Array = []
	for h: Dictionary in (_state.get("history", []) as Array):
		out.append(_row(&"lock" if String(h.get("kind", "")) == "arrest" else &"news",
			hood.t(String(h.get("what", ""))), hood.t("%s ago") % _time(int(h.get("ago", 0))),
			hood.t(String(h.get("state", "")).to_upper()), CHIP_GREY))
	return out


## Rows other views draw themselves ({render: Callable(ui, list)} in home_plan).
func _render_ems(ui, list: VBoxContainer) -> void:
	if _ems_view() != null:
		_ems_view().call(&"add_rows", ui, list)


func _render_plates(ui, list: VBoxContainer) -> void:
	if _plates_view() != null:
		_plates_view().call(&"add_rows", ui, list)


## Records (careers' app, nested in Police) needs the phone it opens on.
func _render_records(ui, list: VBoxContainer) -> void:
	list.add_child(_Row.make(ui, &"person", hood.t("People and records"), hood.t("Look someone up: ID, licences, record"),
		hood.t("OPEN"), CHIP_WHITE, _open_records.bind(ui.phone)))


## Every rank, highest first: what it expects (hours on police and EMS duty, police jobs) next to where the officer
## stands, the gear it adds, and YOU / DONE / READY / chip by rank.
func _fill_ranks(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "RANKS"
	var have: Dictionary = _state.get("progress", {})
	var line: String = hood.t("You: %sh police, %sh EMS, %d police jobs. Gear goes back when you go off duty.") % [
		_num(float(have.get("hours", 0.0))), _num(float(have.get("ems_hours", 0.0))), int(have.get("jobs", 0))]
	(entry["status"] as Label).text = _status if _status != "" else line
	var ranks: Array = _state.get("ranks", [])
	var mine := String(_state.get("rank", ""))
	var mine_at := _rank_index(mine)
	var eligible_at := _rank_index(String(_state.get("eligible", mine)))
	for i in range(ranks.size() - 1, -1, -1):
		var r: Dictionary = ranks[i]
		var parts := PackedStringArray()
		for g: Variant in (r.get("gear", []) as Array):
			parts.append(hood.t(String(g)))
		var gear: String = ("+ " + ", ".join(parts)) if not parts.is_empty() else hood.t("No new gear")
		var needs: Dictionary = r.get("needs", {})
		var sub := gear
		if float(needs.get("hours", 0.0)) > 0.0 or int(needs.get("jobs", 0)) > 0:
			sub = hood.t("Needs %sh police (%s), %sh EMS (%s), %d jobs (%d). %s") % [
				_num(float(needs.get("hours", 0.0))), _num(float(have.get("hours", 0.0))),
				_num(float(needs.get("ems_hours", 0.0))), _num(float(have.get("ems_hours", 0.0))),
				int(needs.get("jobs", 0)), int(have.get("jobs", 0)), gear]
		var chip: String = str(i + 1)
		var colour := CHIP_GREY
		if i == mine_at:
			chip = hood.t("YOU")
			colour = CHIP_GOOD
		elif i < mine_at:
			chip = hood.t("DONE")
		elif i <= eligible_at:
			chip = hood.t("READY")
			colour = CHIP_YELLOW
		list.add_child(_Row.make(ui, &"star", hood.t(String(r.get("name", ""))), sub, chip, colour, Callable()))


## Every officer with their rank. The Chief taps one below Chief to change their rank.
func _fill_roster(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "OFFICERS"
	var line: String = hood.t("Tap an officer to change their rank.") if _roster_chief else hood.t("The force, highest rank first.")
	(entry["status"] as Label).text = _status if _status != "" else line
	if _roster.is_empty():
		var empty: Label = ui.phone._mono_label(hood.t("Calling the station..."), 13, PhoneWindow.DIM)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(ui.padded(empty, 14, 10, 14, 0))
		return
	var shown: Array = _roster
	if _roster.size() > ROSTER_INLINE_MAX:   # a big force: one category row per rank, each opens its officers
		var groups := roster_groups()
		if _roster_rank == "" or not groups.any(func(g: Dictionary) -> bool: return String(g["rank"]) == _roster_rank):
			_roster_rank = ""
			for g: Dictionary in groups:
				list.add_child(_Row.make(ui, &"star" if String(g["rank"]) == "chief" else &"person", String(g["name"]),
					String(g["sub"]), str(g["count"]), CHIP_YELLOW if String(g["rank"]) == "chief" else CHIP_WHITE,
					_open_roster_rank.bind(String(g["rank"]))))
			return
		(entry["title"] as Label).text = String((groups.filter(func(g: Dictionary) -> bool: return String(g["rank"]) == _roster_rank)[0])["name"]).to_upper()
		shown = _roster.filter(func(o: Dictionary) -> bool: return String(o.get("rank", "")) == _roster_rank)
	for o: Dictionary in shown:
		var me := bool(o.get("me", false))
		var sub: String = hood.t("offline")
		if bool(o.get("on_duty", false)):
			sub = hood.t("on duty")
		elif bool(o.get("online", false)):
			sub = hood.t("online")
		if bool(o.get("capped", false)):
			sub += hood.t(", gang history: stays a cadet")
		var chief_row := String(o.get("rank", "")) == "chief"
		var can_tap := _roster_chief and not me and not chief_row
		var chip_colour := CHIP_GREY
		if chief_row:
			chip_colour = CHIP_YELLOW
		elif can_tap:
			chip_colour = CHIP_WHITE
		var title: String = String(o.get("name", "?")) + (hood.t(" (you)") if me else "")
		list.add_child(_Row.make(ui, &"star" if chief_row else &"person", title, sub,
			hood.t(String(o.get("rank_name", ""))).to_upper(), chip_colour,
			_pick_officer.bind(o) if can_tap else Callable()))


## The officers grouped by rank, highest first: [{rank, name, count, sub}] (the Officers page's category rows; the
## tester reads it).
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
			"sub": hood.t("%d on duty") % on if on > 0 else hood.t("Nobody on duty")})
	return out


## The Chief picks a new rank (below Chief) for the officer picked on the roster.
func _fill_promote(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "RANK"
	(entry["status"] as Label).text = _status if _status != "" else hood.t("New rank for %s?") % String(_picked.get("name", "?"))
	var now := String(_picked.get("rank", ""))
	var capped := bool(_picked.get("capped", false))
	var ranks: Array = _state.get("ranks", [])
	for i in range(ranks.size() - 1, -1, -1):
		var r: Dictionary = ranks[i]
		var id := String(r.get("id", ""))
		if id == "chief":
			continue
		var is_now := id == now
		var barred := capped and i > 0
		var eligible := String(_picked.get("eligible", "cadet"))
		var not_yet := i > _rank_index(eligible) and i > _rank_index(now)
		var chip: String = hood.t("SET")
		if is_now:
			chip = hood.t("NOW")
		elif barred:
			chip = hood.t("GANG")
		elif not_yet:
			chip = hood.t("NOT YET")
		var sub: String = hood.t("Gang history: cadet only") if barred else hood.t("Rank %d of %d") % [i + 1, ranks.size()]
		if not_yet and not barred:
			sub = hood.t("Needs more hours or police jobs")
		var off := is_now or barred or not_yet
		list.add_child(_Row.make(ui, &"star", hood.t(String(r.get("name", ""))), sub, chip,
			CHIP_GREY if off else CHIP_GOOD, Callable() if off else _set_rank.bind(id)))


## The officer's own promotion: APPLY FOR PROMOTION when eligible, else where the application stands ({} if
## nothing to show).
func _promotion_row() -> Dictionary:
	var mine: Dictionary = (_state.get("promos", {}) as Dictionary).get("police", {})
	if mine.is_empty() or String(mine.get("next_name", "")) == "":
		return {}
	var next_name: String = hood.t(String(mine.get("next_name", "")))
	match String(mine.get("state", "none")):
		"open":
			return _row(&"star", hood.t("Promotion"), hood.t("Your application for %s is in the pool") % next_name,
				hood.t("FILED"), CHIP_GREY)
		"wait":
			var minutes := maxi(ceili(int(mine.get("wait_left", 0)) / 60.0), 1)
			return _row(&"star", hood.t("Promotion"), hood.t("Turned down: apply again in %d min") % minutes,
				hood.t("WAIT"), CHIP_GREY)
		_:
			if bool(mine.get("eligible", false)):
				return _row(&"star", hood.t("APPLY FOR PROMOTION"), hood.t("Eligible for %s") % next_name,
					hood.t("APPLY"), CHIP_GOOD, _ask.bind("promo_apply", {"service": "police"}))
	return {}


## Applications this officer may see (police and EMS), oldest first.
func _fill_promos(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "PROMOTIONS"
	var pool: Array = (_state.get("promos", {}) as Dictionary).get("pool", [])
	(entry["status"] as Label).text = _status if _status != "" else (hood.t("No applications.") if pool.is_empty() \
		else hood.t("Tap one to approve or deny it."))
	for p: Dictionary in pool:
		var service: String = hood.t("EMS") if String(p.get("service", "")) == "ems" else hood.t("Police")
		var jobs_word: String = hood.t("revives") if String(p.get("service", "")) == "ems" else hood.t("jobs")
		var can := bool(p.get("can_sign", false))
		list.add_child(_Row.make(ui, &"star", "%s: %s > %s" % [String(p.get("name", "?")),
			hood.t(String(p.get("from_name", ""))), hood.t(String(p.get("to_name", "")))],
			hood.t("%s. %s h on duty, %d %s. Filed %s ago") % [service, str(p.get("hours", 0)), int(p.get("jobs", 0)),
				jobs_word, _real_time(int(p.get("ago", 0)))], hood.t("SIGN") if can else hood.t("VIEW"),
			CHIP_YELLOW if can else CHIP_GREY, _pick_promo.bind(p)))


func _fill_promo(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "PROMOTION"
	var line: String = hood.t("Promote %s to %s?") % [String(_promo.get("name", "?")), hood.t(String(_promo.get("to_name", "")))]
	if not bool(_promo.get("can_sign", false)):
		line = hood.t(String(_promo.get("why", "You can't sign this one.")))
	(entry["status"] as Label).text = _status if _status != "" else line
	if not bool(_promo.get("can_sign", false)):
		return
	list.add_child(_Row.make(ui, &"star", hood.t("Approve"), hood.t("Promote them now"), hood.t("APPROVE"), CHIP_GOOD,
		_decide.bind(true, "")))
	for reason: String in DENY_REASONS:
		list.add_child(_Row.make(ui, &"key", hood.t("Deny"), hood.t(reason) if reason != "" else hood.t("No reason given"),
			hood.t("DENY"), CHIP_BAD, _decide.bind(false, reason)))


## Fireteams (Captains and the Chief): each team, and a row to make a new one.
func _fill_teams(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "FIRETEAMS"
	(entry["status"] as Label).text = _status if _status != "" else hood.t("Up to %d officers below Captain each.") % _team_max
	list.add_child(_Row.make(ui, &"person", hood.t("New fireteam"), hood.t("Pick its officers"), hood.t("NEW"), CHIP_GOOD,
		_edit_team.bind({})))
	for t: Dictionary in _roster_teams:
		var names := PackedStringArray()
		for m: Dictionary in (t.get("members", []) as Array):
			names.append(String(m.get("name", "?")))
		list.add_child(_Row.make(ui, &"person", hood.t("Fireteam %s") % String(t.get("name", "")),
			", ".join(names) if not names.is_empty() else hood.t("Nobody left"), str(names.size()), CHIP_WHITE,
			_pick_team.bind(t)))


func _fill_team(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "FIRETEAM"
	(entry["status"] as Label).text = _status if _status != "" else hood.t("Fireteam %s") % String(_team.get("name", ""))
	for m: Dictionary in (_team.get("members", []) as Array):
		var sub: String = hood.t("on duty") if bool(m.get("on_duty", false)) else (hood.t("online") \
			if bool(m.get("online", false)) else hood.t("offline"))
		list.add_child(_Row.make(ui, &"person", String(m.get("name", "?")), sub,
			hood.t(String(m.get("rank_name", ""))).to_upper(), CHIP_GREY, Callable()))
	list.add_child(_Row.make(ui, &"person", hood.t("Change members"), hood.t("Pick its officers again"), hood.t("EDIT"),
		CHIP_WHITE, _edit_team.bind(_team)))
	list.add_child(_Row.make(ui, &"news", hood.t("Rename"), hood.t("Next free call sign"), hood.t("NAME"), CHIP_WHITE,
		_team_op.bind("team_name")))
	list.add_child(_Row.make(ui, &"key", hood.t("Disband"), hood.t("Everyone is out of the team"), hood.t("DISBAND"),
		CHIP_BAD, _team_op.bind("team_disband")))


## Officers below Captain, green ON / red OFF for this team; SAVE sends the pick.
func _fill_team_pick(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "FIRETEAM"
	(entry["status"] as Label).text = _status if _status != "" else hood.t("Pick 1 to %d officers. %d picked.") % [
		_team_max, _team_cards.size()]
	list.add_child(_Row.make(ui, &"person", hood.t("Save"), hood.t("Make the fireteam") if _team.is_empty() \
		else hood.t("Change the members"), hood.t("SAVE"), CHIP_GOOD if not _team_cards.is_empty() else CHIP_GREY,
		_save_team if not _team_cards.is_empty() else Callable()))
	var own := String(_team.get("name", ""))
	for o: Dictionary in _roster:
		if _rank_index(String(o.get("rank", ""))) >= _rank_index("captain"):
			continue
		var card := String(o.get("card", ""))
		var other := String(o.get("team", ""))
		if other != "" and other != own:
			list.add_child(_Row.make(ui, &"person", String(o.get("name", "?")), hood.t("In fireteam %s") % other,
				hood.t("TAKEN"), CHIP_GREY, Callable()))
			continue
		var on := _team_cards.has(card)
		list.add_child(_Row.make(ui, &"person", String(o.get("name", "?")), hood.t(String(o.get("rank_name", ""))),
			hood.t("ON") if on else hood.t("OFF"), CHIP_GOOD if on else CHIP_BAD, _toggle_member.bind(card)))


## Real seconds as "5 min" or "2 h".
func _real_time(seconds: int) -> String:
	if seconds >= 3600:
		return "%d h" % (seconds / 3600)
	return "%d min" % maxi(seconds / 60, 1)


## The check screen: a title, one big line in the step's colour, a smaller line under it. Labels and colours only.
func _fill_check(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = CHECK_TITLE_KASTEL if _kastel_lore() else CHECK_TITLE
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
	var line: Label = ui.phone._mono_label(hood.t(String(s.get("line", ""))), 15,
		colour if colour != CHIP_WHITE else PhoneWindow.DIM)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(ui.padded(line, 12, 0, 12, 0))


func _fill_nearby(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var search := _mode == "search"
	var arrest: bool = _mode == "arrest" or search
	var incident := _mode == "incident"
	(entry["title"] as Label).text = "INCIDENT" if incident else ("SEARCH" if search else ("ARREST" if arrest else "TICKET"))
	var line: String = hood.t("Who? Get within %.0f m.") % float(_ranges["arrest_range" if arrest else "ticket_range"])
	if search:
		list.add_child(_Row.make(ui, &"lock", hood.t("The nearest vehicle"),
			hood.t("Trunk and cargo bay, within 6 m: see what is illegal, seize what you choose"), hood.t("SEARCH"), CHIP_YELLOW,
			func() -> void:
				_status = ""
				net.request("police", {"op": "search_car"})
				_mode = "home"
				_refresh()))
	if incident:
		line = hood.t("Against whom? Pick nobody if you don't know who.")
		list.add_child(_Row.make(ui, &"person", hood.t("Nobody / don't know"), hood.t("Log it against no one"),
			hood.t("PICK"), CHIP_WHITE, _pick_incident_target.bind({})))
		var logged := (_state.get("incidents", []) as Array).size()
		list.add_child(_Row.make(ui, &"news", hood.t("Your incident logs"),
			hood.t("%d logged lately") % logged if logged > 0 else hood.t("None logged yet"), hood.t("LIST"),
			CHIP_WHITE if logged > 0 else CHIP_GREY, _open_incident_logs))
	(entry["status"] as Label).text = _status if _status != "" else line
	if _nearby.is_empty():
		var empty: Label = ui.phone._mono_label(hood.t("Nobody near you."), 13, PhoneWindow.DIM)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(ui.padded(empty, 14, 10, 14, 0))
		return
	for p: Dictionary in _nearby:
		var warrants := int(p.get("warrants", 0))
		var caught := bool(p.get("caught", false))
		var sub: String = hood.t("%.0f m away") % float(p.get("distance", 0.0))
		if bool(p.get("officer", false)):
			sub += hood.t(", officer on duty")
		var chip: String = hood.t("CLEAN")
		var colour := CHIP_GREY
		if bool(p.get("jailed", false)):
			chip = hood.t("JAILED")
		elif caught:
			chip = hood.t("CAUGHT")
			colour = CHIP_BAD
		elif warrants > 0:
			chip = hood.t("WARRANT")
			colour = CHIP_BAD
		list.add_child(_Row.make(ui, &"person", String(p.get("name", "?")), sub, chip, colour, _pick_target.bind(p)))


## FOUND: what a search turned up, each with SEIZE (op seize {search, row}) or SEIZED. Nothing is taken unless the
## officer taps it; the server pays any city reward and says so in police_result.
func _fill_found(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "FOUND"
	var rows: Array = _found.get("rows", [])
	var who := String(_found.get("who", "?"))
	(entry["status"] as Label).text = _status if _status != "" else (hood.t("Nothing illegal on %s.") % who
		if rows.is_empty() else hood.t("On %s. Seize what you choose; leaving it is fine too.") % who)
	for raw: Variant in rows:
		if not raw is Dictionary:
			continue
		var r: Dictionary = raw
		var n := int(r.get("count", 1))
		var title := String(r.get("name", "?")) if n == 1 else "%d %s" % [n, String(r.get("name", "?"))]
		var sub := "%s, %s" % [hood.t(String(r.get("where", ""))), hood.t(String(r.get("why", "")))]
		if bool(r.get("seized", false)):
			list.add_child(_Row.make(ui, &"lock", title, sub, hood.t("SEIZED"), CHIP_GREY, Callable()))
		else:
			list.add_child(_Row.make(ui, &"lock", title, sub, hood.t("SEIZE"), CHIP_YELLOW,
				_seize.bind(int(_found.get("id", 0)), int(r.get("row", -1)))))


func _seize(search_id: int, row: int) -> void:
	_status = ""
	net.request("police", {"op": "seize", "search": search_id, "row": row})


func _open_incident_logs() -> void:
	_mode = "incident_logs"
	_status = ""
	_refresh()


## The officer's newest logs, on their own page (a row on the incident picker opens it).
func _fill_incident_logs(entry: Dictionary) -> void:
	var logged: Array = _state.get("incidents", [])
	(entry["title"] as Label).text = "INCIDENT LOGS"
	(entry["status"] as Label).text = _status if _status != "" else (hood.t("Nothing logged yet.") \
		if logged.is_empty() else hood.t("Your last logs, newest first."))
	_add_logged_rows(entry["ui"], entry["list"])


## The officer's newest incident logs (server police_state incidents).
func _add_logged_rows(ui, list: VBoxContainer) -> void:
	for r: Dictionary in (_state.get("incidents", []) as Array):
		var who := String(r.get("name", ""))
		var where := String(r.get("where", ""))
		var sub: String = hood.t("Logged %s ago") % _time(int(r.get("ago", 0)))
		if who != "":
			sub += hood.t(", against %s") % who
		if where != "":
			sub += ", " + where
		list.add_child(_Row.make(ui, &"news", String(r.get("text", "")), sub, hood.t("LOGGED"), CHIP_GREY, Callable()))


# ------------------------------------------------------------------ police database, incident log, completed jobs

func _open_warrants() -> void:
	_mode = "warrants"
	_status = ""
	_warrant_rows = []
	net.request("police", {"op": "warrants"})
	_refresh()


func _on_warrants(data: Variant) -> void:
	if data is Dictionary and (data as Dictionary).get("rows") is Array:
		_warrant_rows = data["rows"]
		_refresh()


func _fill_warrants(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "WARRANTS"
	(entry["status"] as Label).text = _status if _status != "" else (hood.t("No open warrants.") \
		if _warrant_rows.is_empty() else hood.t("Unpaid tickets gone to warrant. Arrest them on sight."))
	for w: Dictionary in _warrant_rows:
		var sub: String = hood.t("%s, %s owed, warrant for %s") % [hood.t(String(w.get("offence", ""))),
			GameState.format_money(int(w.get("owed", 0))), _time(int(w.get("ago", 0)))]
		if bool(w.get("online", false)):
			sub += hood.t(", in the city now")
		list.add_child(_Row.make(ui, &"person", String(w.get("name", "?")), sub, hood.t("WARRANT"), CHIP_BAD,
			Callable()))


func _open_bank_leads() -> void:
	_mode = "bank_leads"
	_status = ""
	_lead_rows = []
	net.request("police", {"op": "bank_leads"})
	_refresh()


func _on_bank_leads(data: Variant) -> void:
	if data is Dictionary and (data as Dictionary).get("rows") is Array:
		_lead_rows = data["rows"]
		_refresh()


func _fill_bank_leads(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "BANK LEADS"
	(entry["status"] as Label).text = _status if _status != "" else (hood.t("No open leads.") \
		if _lead_rows.is_empty() else hood.t("Leads, not proof. Investigate before you act."))
	for l: Dictionary in _lead_rows:
		var sub: String = hood.t("%s. %s unexplained this week, %s known income, %d flags, last %s ago") % [
			hood.t(String(l.get("why", ""))), GameState.format_money(int(l.get("unexplained_week", 0))),
			GameState.format_money(int(l.get("income_week", 0))), int(l.get("flags", 0)), _time(int(l.get("ago", 0)))]
		list.add_child(_Row.make(ui, &"person", String(l.get("name", "?")), sub, hood.t("LEAD"), CHIP_YELLOW, Callable()))


## One bodycam fine's key: its time and kind (the server sends `at` and `kind` since 2026-12-11), else what and how
## long ago (an older server).
func _fine_key(f: Dictionary) -> String:
	if f.has("at"):
		return "%d|%s" % [int(f.get("at", 0)), String(f.get("kind", f.get("what", "")))]
	return "%s|%d" % [String(f.get("what", "")), int(f.get("fine", 0))]


func _open_bodycam(key: String) -> void:
	_bodycam_key = key
	_mode = "bodycam"
	_status = ""
	_refresh()


## One bodycam incident, laid out like a file: what, the fine, the bank, when, and what the bodycam watches for.
func _fill_bodycam(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var phone = ui.phone
	(entry["title"] as Label).text = "INCIDENT"
	var fine_row := {}
	for f: Dictionary in (_state.get("fines", []) as Array):
		if _fine_key(f) == _bodycam_key:
			fine_row = f
			break
	if fine_row.is_empty():
		(entry["status"] as Label).text = hood.t("That incident is no longer on your bodycam.")
		list.add_child(_Row.make(ui, &"leave", hood.t("Bodycam"), hood.t("Back to the incidents"), hood.t("BACK"),
			CHIP_WHITE, _open_section.bind("bodycam")))
		return
	var fine := int(fine_row.get("fine", 0))
	var taken := int(fine_row.get("taken", 0))
	var kind := String(fine_row.get("kind", ""))
	(entry["status"] as Label).text = _status if _status != "" else hood.t("Bodycam footage, filed by the department.")
	list.add_child(_Row.section(ui, hood.t("WHAT HAPPENED"), hood.t(String(BODYCAM_ABOUT.get(kind,
		"The bodycam flagged this while you were on duty.")))))
	list.add_child(_Row.make(ui, &"vest", hood.t(String(fine_row.get("what", ""))), hood.t("%s ago, in game time") %
		_time(int(fine_row.get("ago", 0))), hood.t("BODYCAM"), CHIP_BAD, Callable()))
	list.add_child(_Row.section(ui, hood.t("THE FINE"), hood.t("Taken from your bank (vault cash), never below zero.")))
	list.add_child(phone._make_id_line(hood.t("Fine"), GameState.format_money(fine)))
	list.add_child(phone._make_id_line(hood.t("Taken"), GameState.format_money(taken)))
	if taken < fine:
		list.add_child(phone._make_id_line(hood.t("Short"), hood.t("%s (your bank ran dry)") %
			GameState.format_money(fine - taken)))
	var at := int(fine_row.get("at", 0))
	if at > 0:
		list.add_child(phone._make_id_line(hood.t("Filed"), Time.get_datetime_string_from_unix_time(at, true).left(16)))
	var detail := String(BODYCAM_HOW.get(String(fine_row.get("detail", "")), ""))
	if detail != "":
		list.add_child(phone._make_id_line(hood.t("How"), hood.t(detail)))
	list.add_child(_Row.section(ui, hood.t("AVOIDING IT"),
		hood.t("Drive with care and only use force on warrants or people caught at a crime.")))


func _open_incident() -> void:
	_incident_target = {}
	_incident_text = ""
	_go_nearby("incident")


func _pick_incident_target(player: Dictionary) -> void:
	_incident_target = player
	_mode = "incident_text"
	_status = ""
	_refresh()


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
	_mode = "home"
	_status = ""
	_refresh()


## Who it is against, the text box (tap to type, Enter logs it), LOG IT, quick texts.
func _fill_incident_text(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "INCIDENT"
	var who: String = String(_incident_target.get("name", "")) if not _incident_target.is_empty() else hood.t("nobody")
	(entry["status"] as Label).text = _status if _status != "" else hood.t("Against %s. What happened?") % who
	list.add_child(_incident_field(ui, entry["page"]))
	list.add_child(_Row.make(ui, &"news", hood.t("Log it"), hood.t("Saved with you, the time and this place"),
		hood.t("LOG IT"), CHIP_GOOD if _incident_text.strip_edges().length() >= 3 else CHIP_GREY, _file_incident))
	for preset: String in INCIDENT_PRESETS:
		list.add_child(_Row.make(ui, &"news", hood.t(preset), hood.t("Tap to use, then add to it"), hood.t("USE"),
			CHIP_WHITE, _set_incident_text.bind(hood.t(preset))))


## A text box like the Plates app's (views/plates.gd _field): typing through parts/phone_keys.gd.
func _incident_field(ui, page: Control) -> Control:
	var field := LineEdit.new()
	field.editable = false
	field.focus_mode = Control.FOCUS_NONE
	field.selecting_enabled = false
	field.context_menu_enabled = false
	field.placeholder_text = hood.t("Tap here: what happened")
	field.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	field.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_theme_font_override("font", UIThemeLegacy.font_title())
	field.add_theme_font_size_override("font_size", 13)
	field.add_theme_color_override("font_color", PhoneWindow.FG)
	field.add_theme_color_override("font_uneditable_color", PhoneWindow.FG)
	field.add_theme_color_override("font_placeholder_color", PhoneWindow.DIM)
	var typing := _typing()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PhoneWindow.BG
	sb.border_color = PhoneWindow.OUTLINE if typing else PhoneWindow.DIM
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	for state: String in ["normal", "focus", "read_only"]:
		field.add_theme_stylebox_override(state, sb)
	field.text = _incident_text + ("_" if typing else "")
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
	_mode = "jobs_done"
	_status = ""
	_refresh()


## Completed police jobs, newest first (views/police_jobs.gd history_rows).
func _fill_jobs_done(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "COMPLETED JOBS"
	var jobs := _jobs_view()
	var done: Array = jobs.call(&"history_rows", "police") if jobs != null and jobs.has_method(&"history_rows") else []
	(entry["status"] as Label).text = _status if _status != "" else (hood.t("No completed jobs yet.") \
		if done.is_empty() else hood.t("Your service's last jobs."))
	for r: Dictionary in done:
		list.add_child(_Row.make(ui, r["glyph"], r["title"], r["sub"], r["chip"], r["colour"], r["action"]))


func _fill_offences(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "TICKET"
	(entry["status"] as Label).text = _status if _status != "" else hood.t("%s: what for?") % _target.get("name", "?")
	for o: Dictionary in _state.get("offences", []):
		list.add_child(_Row.make(ui, &"news", hood.t(String(o.get("name", ""))),
			"%s - %s" % [GameState.format_money(int(o.get("min", 0))), GameState.format_money(int(o.get("max", 0)))],
			hood.t("PICK"), CHIP_YELLOW, _pick_offence.bind(o)))


func _fill_fines(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "TICKET"
	(entry["status"] as Label).text = _status if _status != "" else hood.t("%s, %s. How much?") % [
		_target.get("name", "?"), hood.t(String(_offence.get("name", "")))]
	var lo := int(_offence.get("min", 0))
	var hi := int(_offence.get("max", 0))
	var seen := {}
	for i in FINE_STEPS:
		var fine := lo + int(round(float(hi - lo) * i / float(FINE_STEPS - 1) / 10.0)) * 10
		fine = clampi(fine, lo, hi)
		if seen.has(fine):
			continue
		seen[fine] = true
		list.add_child(_Row.make(ui, &"cash", GameState.format_money(fine), hood.t("Give the ticket"),
			hood.t("GIVE"), CHIP_YELLOW, _give_ticket.bind(fine)))


func _fill_mine(entry: Dictionary) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	(entry["title"] as Label).text = "MY TICKETS"
	var tickets: Array = _state.get("tickets", [])
	(entry["status"] as Label).text = _status if _status != "" else (hood.t("Nothing to pay.") if tickets.is_empty() \
		else hood.t("Tap one to pay it in cash."))
	var cash := GameState.cash_count() if GameState != null else 0
	for t: Dictionary in tickets:
		var owed := int(t.get("owed", 0))
		var warrant := String(t.get("state", "")) == "warrant"
		var left := maxi(int(t.get("left", 0)) - _elapsed_game(), 0)
		var sub: String = hood.t("WARRANT: pay or be arrested") if warrant else hood.t("Due in %s, then a warrant") % _time(left)
		list.add_child(_Row.make(ui, &"news", "%s  %s" % [hood.t(String(t.get("offence", ""))),
			GameState.format_money(owed)], sub, hood.t("PAY"), CHIP_GOOD if cash >= owed else CHIP_BAD,
			_ask.bind("pay", {"id": String(t.get("id", ""))})))


# ------------------------------------------------------------------ EMS (views/ems.gd draws its screens in this app)

## views/plates.gd (car keys and plates), or null when it isn't loaded.
func _plates_view() -> Object:
	var v: Object = Engine.get_meta(&"hood_rp_plates") if Engine.has_meta(&"hood_rp_plates") else null
	return v if v != null and is_instance_valid(v) else null


func _ems_view() -> Object:
	return Engine.get_meta(&"hood_rp_ems_view") if Engine.has_meta(&"hood_rp_ems_view") else null


## views/ems.gd: show one of its screens ("ems", "ems_ranks", "ems_roster") or go home.
func go(mode: String) -> void:
	_mode = mode
	_status = ""
	_refresh()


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
