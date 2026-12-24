extends Node
## The phone's own Jobs app, one job at a time (feature `job_levels`; servers modules/job_levels.gd and
## modules/job_depots.gd; docs/job_levels.md, docs/job_depots.md).
##
## Jobs and Skills on the phone kit (J55, docs/phone_redesign.md section 1, docs/phone_kit.md). While the feature is on,
## the game's Jobs list shows our screens, under the kit's header:
##   1. Two blocks, Jobs and Skills, each with its five things side by side: the glyph over the letters and the level (CR MT
##      TC DL TD, EN SC LW DR LG). Under them the job you are on duty in, or the one closest to a level up.
##   2. Jobs: one row per legal job with its glyph, your level, title, XP and a thin bar to the next level; a cooldown is
##      plain text under it. Tap to open the job.
##   3. A job's page: "All jobs" and the job's own button (what it is and how it runs: _about_page) on top, then duty or
##      shift, performance (level, next level, this shift's time and XP, the XP graph), the licence (opens Careers), the
##      missions, cases and hires or crafting, the vehicle, and the depot at the bottom.
##      Missions are the three levels (job_kinds.gd LEGAL: Simple / Advanced / High Value Courier) with their pay and
##      their state. Tapping one that is open asks the server to take a job of it (`job_levels_take`; the server checks
##      everything; the game shows its own "Job taken" toast and job card, or an alert says why not). Tapping a locked
##      one only explains what its missions are and how to unlock it (_why_page); nothing is asked.
##      With job depots on: for the jobs that issue a vehicle which one you drive: the depot's (every level; level 1
##      must), your own from level 2 only where the server's `own` lists the job (taxi: your own car; Courier: your own
##      delivery van, with its pay bonus), the taxi's V.I.P car (level 3: Coming soon) (`job_depots_vehicle`).
##      `van_deposit` {job, amount, held, can_pay, first_free, first_out}: a line over the Courier's missions, before one is taken.
##      LOOKS is the one table of glyph, letters and name per job and skill; the map's depot pins and Careers ask look().
##   4. Skills (J36): one row per skill; its page says how it is earned, with its XP graph and its job.
## Back (the right mouse button, the pad's B, the bottom bar) goes one screen back inside the app, then leaves it: _arm
## says how, without changing a game file. Leaving the app resets it to its first screen; the quick search doesn't.
## "This shift" is the server's (`stint` {started, xp, duty, paused, seconds} per job): from going on duty, or from joining for
## a job without a duty ("This session"). It survives a restart of the game; this phone only counts the minutes on.
##
## The game's own offer rows (phone_window.gd `_make_job_row`, named "Job_<uid>") are hidden while this shows: the
## same offers are reached through their tier. The active job card, the job detail, crew and calling screens stay the
## game's. Everything is drawn with the phone's own row (views/phone_row.gd), id lines and game glyphs.
##
## The game rebuilds the list on every change (phone_window.gd `_refresh_jobs` frees all its children), so our block
## is put back, deferred, whenever the list's children change (`child_order_changed`), only in `_jobs_mode` "list".
##
## Messages: asks `job_levels_get` {} (and `job_depots_get` {} while depots are on) when RP turns on and whenever the
## list is drawn (at most every ASK_GAP s). Answers: `job_levels` {levels: {job: {level, title, xp, next_xp,
## next_title, done, licences, stint, tiers: [{..., opens, jobs_left, jobs_to, extras}]}}, careers} ({levels: {}} while the feature is
## off: the block goes) and `job_depots_state` {on, depots, choices, own_from, vip_from, own, fuel_paid_from}.
##
## Jobs rework (2026-12-09, docs/research/jobs_rework/7-build-contract.md), rows on three job pages, each only while
## its feature is on:
## - Maintenance (J15, was the Electrician; job id `scrap`, feature `power_grid`, server modules/power_grid.gd): a duty
##   row. Press: `power_grid` {op: "duty", on}. The page asks `power_grid` {op: "state"} while it shows; the answer
##   `power_grid_state` {on, pins, bags, text} (also read: on_duty, outages [{id, district, metres}], repairing) gives
##   the chip (ON DUTY / OFF), the line (text, else the lines down), a "Fixing the power line" row with CANCEL while a
##   fix runs, and up to OUTAGES_SHOWN outages. J14: the fix itself starts at the pole with the interact key
##   (parts/power_lines.gd), no longer from a row here. With power_grid on the vanilla Scrap
##   Haul tiers are off the board, so the page shows no TIERS for this job.
##   Always (grid on or off) the page shows BLURBS["scrap"] in place of the game's Scrap Haul blurb and a CRAFTING
##   section (CRAFT_TIPS): buy junk, break it down at the Recycler, build from the parts. No dumpsters (G8).
## - Trash Collector (job id `trash`, feature `trash_shift`, server modules/trash_shift.gd): a SHIFT row. Press:
##   `trash_shift` {op: "shift", on}; asks `trash_shift` {op: "state"}; answer `trash_shift_state` {on, pins, bags,
##   text} (also read: earned, street, cap).
## - Courier (job id `courier`, features `cargo_cases` and `courier_hire`): a CASES AND HIRES section with two rows,
##   each opening a page of its own inside the Jobs list (2026-12-10: these were game windows; docs/cases.md):
##     "My cases" (feature `cargo_cases`): page "cases": your cases (tap: REPORT STOLEN, or FOUND for a stolen one),
##       J22: DELIVER (to your bank, by a courier) under each case out in the world, your booked deliveries
##       (WITHDRAW while no courier took it), cases lost on a failed delivery, and BUY a case (three sizes, at a
##       hardware store). Every action asks for a second tap (the chip turns "Sure?").
##     "Hires" (feature `courier_hire`): page "hires": bank deliveries waiting for a courier, each with its fee, how it
##       is paid, the bond held from your bank and the bonus (Take, sent with the bond shown), and the ones you
##       carry (CANCEL, second tap).
##   The data and the requests are views/cases.gd's (Engine meta hood_rp_cases: cases_state, hires_state, jobs,
##   contracts, lost, deliver, withdraw, take_job, report_stolen, buy, hire_cancel); its signal `changed` redraws. A page asks the server
##   when it opens. While `job_levels` is off there is no Courier page: a COURIER section with the same two rows
##   is added under the game's own list instead.
##     "Shop deliveries" (feature `business_couriers`, J21): page "shops": views/business_couriers.gd draws it.
##   Each row carries the meta `rp_row` ("my_cases", "courier_hires", "courier_shops"; the pages' back rows "page_cases",
##   "page_hires", "page_shops") for the self-test. case_rows() lists the rows, page() says what shows.
## - Taxi Driver (job id `taxi`, feature `taxi`, 2026-12-11): the driver's side of player taxis moved here from the
##   Taxi app, which is gone: taxi duty and ride share, calls to take, the ride, the price level, the shift's NPC
##   fares and the depot cab. The rows and their data are views/taxi_app.gd's (Engine meta hood_rp_taxi:
##   driver_rows, key, signal `changed`). While `job_levels` is off they sit under the game's own list, as the
##   courier's rows do. Asking for a lift is in the Services app.
## For other views: Engine.get_meta(&"hood_rp_jobs") is this node: open_page(job, sub) opens the phone on a job's
## page ("courier") or one of its pages (sub "cases", "hires"); views/cases.gd open_cases / open_hires use it.
## The job names on RP: `scrap` is Maintenance (J15) and `trash` the Trash Collector (LOOKS); ids, XP and licences keep
## their ids.

const MOD := "hood_rp"
const FEATURE := "job_levels"
const DEPOTS_FEATURE := "job_depots"
const GRID_FEATURE := "power_grid"
const TRASH_FEATURE := "trash_shift"
const HIRE_FEATURE := "courier_hire"
const CASES_FEATURE := "cargo_cases"
## How every job and skill looks, everywhere it shows (look()): one of the game's own glyphs (ui/hub_tile.gd GLYPHS), each
## used once, and its letters (Rekington, 2026-12-15). `name` only where it isn't the game's own job name (internal ids
## stay). `job`: the job a skill belongs to; a skill has that job's colour.
const LOOKS := {
	"courier": {"glyph": &"truck", "code": "CR"},
	"scrap": {"glyph": &"wrench", "code": "MT", "name": "Maintenance"},
	"trash": {"glyph": &"trash", "code": "TC", "name": "Trash Collector"},
	"locksmith": {"glyph": &"key", "code": "DL"},
	"taxi": {"glyph": &"taxi", "code": "TD"},
	"engineering": {"glyph": &"gear", "code": "EN", "name": "Engineering", "job": "scrap"},
	"scavenging": {"glyph": &"backpack", "code": "SC", "name": "Scavenging", "job": "trash"},
	"lockwork": {"glyph": &"lock", "code": "LW", "name": "Lockwork", "job": "locksmith"},
	"driving": {"glyph": &"engine", "code": "DR", "name": "Driving", "job": "taxi"},   # drawn as a speed gauge
	"logistics": {"glyph": &"box", "code": "LG", "name": "Logistics", "job": "courier"},
	# step 5 (skills_two): no legal job earns these two; `job` is the Dark web job whose colour they take
	"persuasion": {"glyph": &"person", "code": "PS", "name": "Persuasion", "job": "weed_round"},
	"guns": {"glyph": &"crosshair", "code": "GP", "name": "Gun Proficiency", "job": "hitman"},
}
## Outage rows listed under the Maintenance duty row.
const OUTAGES_SHOWN := 5
## The cases and hires data (views/cases.gd).
const CASES_META := &"hood_rp_cases"
## Player taxis: the driver's rows on the Taxi job's page (views/taxi_app.gd).
const TAXI_META := &"hood_rp_taxi"
const TAXI_FEATURE := "taxi"
## The courier's pages inside the Jobs list.
const SUBS := ["cases", "hires", "shops", "send"]
const SHOPS_META := &"hood_rp_business_couriers"
## The legal jobs in the order shown (hood_rp_server/data/job_kinds.gd LEGAL; the server's message has the titles).
const JOBS := ["courier", "scrap", "trash", "locksmith", "taxi"]
## The RP blurb in place of the game's own on a job's page, where the game's says the wrong thing. The game's Scrap
## Haul blurb ("Search dumpsters, haul the metal...") is not Maintenance: dumpsters are the Trash Collector's
## (job_tools), and Maintenance is the city's crafter (G8, 2026-12-11; kept by J36).
const BLURBS := {
	"scrap": "The city's crafter and repairer. Buy junk, break it into parts at the Recycler, and build new things "
		+ "from the parts.",
}
## Maintenance's crafting tips, on the job's page whatever the power grid does. Only what the game allows
## (game 0.14.36 decompile: npc/npc.gd PAWN_STOCK, HARDWARE_STOCK, props/furniture_catalog.gd, props/
## recycler_catalog.gd RECIPES, resources/recipes; docs/research/crafting_vendors.md and recycler.md).
const CRAFT_TIPS := [
	"Buy junk: the pawn shop and the furniture shop sell radios, microwaves, lamps, coffee machines, fridges, "
		+ "ovens and more, and players list theirs on the Market app. The hardware store sells parts new.",
	"Break it down: throw it in the Recycler (salvage yard or Trash Facility), free for you. A microwave gives "
		+ "sheet metal, an electrical part and a glass pane; glass comes only from the Recycler.",
	"Build: at a crafting table, 4 scrap metal and 2 screw bags make sheet metal, 3 scrap and a plastic shard make "
		+ "2 wire, a sheet and 2 electrical parts make a circuit board, glass and wire make lamps. The hardware "
		+ "store sells the crafting table kit; the electronics bench kit you build yourself.",
]
## How each job runs on RP, under the blurb on the job's page.
const HOW := {
	"courier": "Tier 1: two drops. Tier 2: three. Tier 3: four, the best pay.",
	"scrap": "Side jobs for your crafting: bring sheet metal you made or recycled to the salvage yard. Tier 1: one "
		+ "sheet. Tiers 2 and 3: two sheets.",
	"trash": "Tier 1: 6-7 bags. Tier 2: 8-10 bags. Tier 3: 11-12 bags.",
	"locksmith": "Tier 1: one door. Tier 2: two doors. Tier 3: three doors.",
	"taxi": "Tier 1: two fares. Tier 2: three fares. Tier 3: four fares.",
}
## The same, while the job's rework feature is on (GRID_FEATURE for scrap, TRASH_FEATURE for trash).
const HOW_REWORK := {
	"scrap": "Go on duty here. Every broken power line is marked on your HUD until it is fixed. Walk up to the pole "
		+ "and press interact to fix it for pay and XP. "
		+ "Faults at power stations, power boxes and pylons ring your phone and are marked too. On duty you also run the Recycler for other players, for a fee.",
	"trash": "Clock on here. On shift you can open dumpsters for supplies, and every bag you drop in the chute at the "
		+ "Trash Facility pays at once. Bags build up on the streets while collectors are on shift.",
}
## Our nodes in the Jobs list are named with this prefix, so they can be found and replaced.
const PREFIX := "RPLevels"
## The game's own offer rows (phone_window.gd `_make_job_row`).
const VANILLA_ROW := "Job_"
const JOBS_APP := "jobs"   # the game's own Jobs app (its icon "App_jobs")
const CHIP_READY := Color(0.36, 0.86, 0.46)     # the phone's PAY_GREEN
const CHIP_COOLING := Color(0.98, 0.80, 0.16)   # taxi yellow, as the Leases app
const CHIP_LOCKED := Color(0.45, 0.45, 0.42)
const CHIP_INFO := Color(0.93, 0.92, 0.86)
## How each skill is earned (docs/job_skills.md "XP sources").
const SKILL_HOW := {
	"engineering": "Fix power lines on Maintenance duty, or bring sheet metal to the salvage yard.",
	"scavenging": "Drop trash bags in the chute at the Trash Facility.",
	"lockwork": "Pick doors on Locksmith jobs.",
	"driving": "Finish taxi fares.",
	"logistics": "Finish courier drops, and deliver cases for other players.",
	"persuasion": "Deal with people: talk at their doors, do jobs for Locals, serve guests at a bar, talk shopkeepers round. "
		+ "Police: get witnesses to talk. Corner rounds too.",
	"guns": "Fire guns and hit what you aim at. It counts over your whole life. Assassinations too.",
}
## What a skill no job earns does (step 5), on its page.
const SKILL_DOES := {
	"persuasion": "People say yes a little more often, open their door to you sooner, and talking them round takes less "
		+ "time. Witnesses tell police more.",
	"guns": "Your hands sway less when you hold a gun.",
}
## The game's own status lines in its Jobs list: the header says it, so they stay away. Anything else it says shows.
const STATUS_QUIET := ["", "No work posted right now.", "Pick a job."]
## The phone's job number while one of our screens under the first shows (see _arm).
const OUR_UID := -1
const SEARCH_PAGE := "mod:hood_rp_search"
## Seconds between two asks for our levels, and between two countdown updates.
const ASK_GAP := 3.0
const TICK := 0.5
const GAME_DAY := 86400.0
const REAL_DAY := 720.0   # an in-game day is 12 real minutes

## The one thing phone_row.make needs from the loader's PhoneUI: the phone.
class RowUI:
	var phone
	func _init(phone_in) -> void:
		phone = phone_in

var hood
var net: Node
var _Row: GDScript
var _phones: Array = []        # built PhoneWindows
var _levels := {}              # the server's last `job_levels` levels
var _skills: Array = []        # the server's last `job_levels` skills (J36)
var _careers := false          # careers on (licences asked for)
var _depots := {}              # the server's last `job_depots_state`
var _open := ""                # the job whose page shows, "" = the list
var _sub := ""                 # one of SUBS while a courier page shows, else ""
var _tab := ""                 # "" the two categories, "jobs" or "skills"
var _skill := ""               # the skill whose page shows
var _about := false            # the open job's explanation shows
var _why := 0                  # the locked level whose explanation shows, 0 = none
var _armed := {}               # phone instance id -> true: the game's Back comes to us first (_arm)
var _hid_for_search := false   # quick search lies over us: the screen stays as it was
var _to_top := false           # the next drawing starts at the top of the list
var _stints := {}              # job -> {duty, paused, ms, xp}: this shift, as the server last told (ms: this phone's clock at its start)
var _pay_cash := {}            # case uid -> true: its delivery is booked as cash in hand (card otherwise)
var _direct := false           # the courier page was opened from elsewhere: Back leads there, not to the Courier job
var _return := Callable()      # where Back leads then; none: the home screen
var _confirm := ""             # the row waiting for its second tap ("stolen:<uid>", "cancel:<id>")
var _cases_hooked := false
var _taxi_hooked := false
var _queued := {}              # phone instance id -> true while a redraw is queued
var _asked_ms := -100000
var _ticking: Array = []       # {label, until, phone, head, tail}: cooldown lines on screen
var _grid := {}                # the server's last power_grid_state
var _trash := {}               # the server's last trash_shift_state
var _duty_asked_ms := -100000
var _tick_left := 0.0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_jobs", self)
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	if hood.get("phone") == null:
		hood.log_info("no phone kit in this loader: job levels show only in the board titles", MOD)
		return
	hood.phone.on_built(_on_phone_built)
	_add_to_search.call_deferred()   # views/phone_search.gd loads after this view
	net.on("job_levels", _on_levels)
	net.on("job_depots_state", _on_depots)
	net.on("power_grid_state", _on_grid)
	net.on("trash_shift_state", _on_trash)
	net.active_changed.connect(_on_active_changed)
	net.shared_changed.connect(func(key: String, _value: Variant) -> void:
		if key == "features":
			_asked_ms = -100000
			_ask()
			_redraw_all())


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_jobs") and Engine.get_meta(&"hood_rp_jobs") == self:
		Engine.remove_meta(&"hood_rp_jobs")


func _on_phone_built(phone, _root: Control) -> void:
	var list: Node = phone.get(&"_jobs_list")
	if not list is Container:
		hood.log_info("the phone has no Jobs list in this game version: no job levels block", MOD)
		return
	_phones.append(phone)
	list.child_order_changed.connect(_queue.bind(phone))
	(list as CanvasItem).visibility_changed.connect(_on_list_shown.bind(phone, list))
	var jobs: Variant = phone.get(&"_jobs")
	if jobs is VBoxContainer:
		var head: Control = _Row.header("Jobs and Skills")
		head.visible = false
		(jobs as VBoxContainer).add_child(head)
		(jobs as VBoxContainer).move_child(head, 0)
	_queue(phone)


## The Jobs app opened or went away. It opens on its first screen, or on the job you are on duty in (J17; Back still
## shows the list). Under the quick search (views/phone_search.gd) it only lies covered and keeps its screen.
func _on_list_shown(phone, list: CanvasItem) -> void:
	if not is_instance_valid(phone):
		return
	if String(phone.get(&"_page")) == SEARCH_PAGE:
		_hid_for_search = not list.is_visible_in_tree()
		return
	if list.is_visible_in_tree():
		if _hid_for_search:
			_hid_for_search = false   # the phone left for elsewhere from the search
			_to_front()
		if not _deep():
			var duty := duty_job()
			if duty != "":
				_open = duty
				_duty_asked_ms = -100000
				_ask_duty()
		_queue(phone)
	else:
		_disarm(phone)
		if _deep():
			_to_front()
			_queue(phone)


## The game's Back (the right mouse button, the pad's B, the bottom bar) leaves the Jobs app from any screen of it, except
## from its own job detail, where it goes back to the list. So while a screen of ours under the first shows, the phone's
## list says it is in a job detail of a job that doesn't exist (OUR_UID): Back then puts the list back with job number 0,
## which _draw reads as "one screen back". Anything else that rebuilds the list leaves our number alone.
func _arm(phone) -> void:
	_armed[phone.get_instance_id()] = true
	phone.set(&"_jobs_uid", OUR_UID)
	phone.set(&"_jobs_mode", &"detail")


func _disarm(phone) -> void:
	_armed.erase(phone.get_instance_id())
	if int(phone.get(&"_jobs_uid")) == OUR_UID:
		phone.set(&"_jobs_uid", 0)
		if StringName(phone.get(&"_jobs_mode")) == &"detail":
			phone.set(&"_jobs_mode", &"list")


func _on_active_changed(_on: bool) -> void:
	if not net.active:
		_levels = {}
		_skills = []
		_depots = {}
		_sync_depot_pins()
		_grid = {}
		_trash = {}
		_stints = {}
		_to_front()
	_asked_ms = -100000
	_ask()
	_redraw_all()


func _on_levels(data: Variant) -> void:
	if data is Dictionary and (data as Dictionary).get("levels") is Dictionary:
		_levels = ((data as Dictionary)["levels"] as Dictionary).duplicate(true)
		_take_stints()
		var skills: Variant = (data as Dictionary).get("skills")
		_skills = skills if skills is Array else []
		_careers = bool((data as Dictionary).get("careers", false))
		_redraw_all()


func _on_depots(data: Variant) -> void:
	if data is Dictionary:
		_depots = data if bool((data as Dictionary).get("on", false)) else {}
		_sync_depot_pins()
		_redraw_all()


# ------------------------------------------------------------------ depot pins on the map (2026-12-10)

## Every job depot gets a pin on the map and compass while depots are on: a Node3D at the depot (job_depots_state
## depots[job].at) in a CompassCatalog.register source per job, like a shop. Gone when depots go off or RP ends.
var _depot_pins := {}   # job -> Node3D


func _sync_depot_pins() -> void:
	var want := {}
	var all: Variant = _depots.get("depots") if net.active and net.feature_on(DEPOTS_FEATURE) else null
	if all is Dictionary:
		for job: String in all:
			var d: Variant = (all as Dictionary)[job]
			if d is Dictionary and (d as Dictionary).get("at") is Array and ((d as Dictionary)["at"] as Array).size() == 3:
				var xyz: Array = d["at"]
				want[job] = [Vector3(float(xyz[0]), float(xyz[1]), float(xyz[2])), String((d as Dictionary).get("name", job))]
	for job: String in _depot_pins.keys():
		if not want.has(job):
			if is_instance_valid(_depot_pins[job]):
				(_depot_pins[job] as Node).queue_free()
			_depot_pins.erase(job)
	for job: String in want:
		var id := StringName("hood_rp_depot_" + job)
		var known := false
		for src: Dictionary in CompassCatalog.all_sources():
			if StringName(src.get("id", &"")) == id:
				known = true
				break
		if not known:
			CompassCatalog.register({"id": id, "group": id, "color": Color(0.98, 0.80, 0.16),
				"glyph": look(job)["glyph"], "title": want[job][1], "label": "Job depot", "far": 60.0})
		var node: Node3D = _depot_pins.get(job)
		if node == null or not is_instance_valid(node):
			node = Node3D.new()
			node.name = "HoodRpDepot_" + job
			node.add_to_group(id)
			add_child(node)
			_depot_pins[job] = node
		node.global_position = want[job][0]


func _on_grid(data: Variant) -> void:
	if data is Dictionary:
		_grid = data
		_redraw_all()


func _on_trash(data: Variant) -> void:
	if data is Dictionary:
		_trash = data
		_redraw_all()


## The duty or shift state of the job whose page shows (at most every ASK_GAP s).
func _ask_duty() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _duty_asked_ms < int(ASK_GAP * 1000.0):
		return
	if _open == "scrap" and net.feature_on(GRID_FEATURE):
		_duty_asked_ms = now
		net.request("power_grid", {"op": "state"})
	elif _open == "trash" and net.feature_on(TRASH_FEATURE):
		_duty_asked_ms = now
		net.request("trash_shift", {"op": "state"})
	elif (_open == "taxi" or not net.feature_on(FEATURE)) and _taxi_on():
		_duty_asked_ms = now
		_taxi().call(&"ask")


func _ask() -> void:
	var now: int = Time.get_ticks_msec()
	if now - _asked_ms < int(ASK_GAP * 1000.0) or not net.feature_on(FEATURE):
		return
	_asked_ms = now
	net.request("job_levels_get", {})
	if net.feature_on(DEPOTS_FEATURE):
		net.request("job_depots_get", {})


## Counts the cooldown lines down; a cooldown that ends redraws the block (the tier turns ready).
func _process(delta: float) -> void:
	_tick_left -= delta
	if _tick_left > 0.0 or _ticking.is_empty():
		return
	_tick_left = TICK
	_ticking = _ticking.filter(func(entry: Dictionary) -> bool: return is_instance_valid(entry["label"]))
	var now := _now()
	var ended := false
	for entry: Dictionary in _ticking:
		var label: Label = entry["label"]
		if not label.is_visible_in_tree():
			continue
		if entry.has("stint"):
			label.text = _stint_text(String(entry["stint"]))
			continue
		var left: float = float(entry["until"]) - now
		if left <= 0.0:
			ended = true
		else:
			label.text = _sub_text(String(entry["head"]), "Cooldown %s" % _real_time(left), String(entry["tail"]))
	if ended:
		_redraw_all()


func _redraw_all(to_top := false) -> void:
	_to_top = _to_top or to_top
	_phones = _phones.filter(func(phone) -> bool: return is_instance_valid(phone))
	for phone: Variant in _phones:
		_queue(phone)


func _queue(phone) -> void:
	if not is_instance_valid(phone) or _queued.has(phone.get_instance_id()):
		return
	_queued[phone.get_instance_id()] = true
	_draw.call_deferred(phone)


# ------------------------------------------------------------------ drawing

## Puts our block at the end of the Jobs list (hiding the game's offer rows), or takes it away. Does nothing when the
## block there is already the current one, so our own changes to the list (which fire child_order_changed again) end
## the loop.
func _draw(phone) -> void:
	if not is_instance_valid(phone):
		return
	_queued.erase(phone.get_instance_id())
	var list: Node = phone.get(&"_jobs_list")
	if not is_instance_valid(list):
		return
	var mode_raw: Variant = phone.get(&"_jobs_mode")
	var mode: StringName = StringName(String(mode_raw)) if mode_raw is StringName or mode_raw is String else &""
	var uid := int(phone.get(&"_jobs_uid"))
	if _armed.has(phone.get_instance_id()) and mode == &"list" and uid == 0 and (list as CanvasItem).is_visible_in_tree():
		_armed.erase(phone.get_instance_id())   # the game's Back
		_step_back()
		_to_top = true
	if mode == &"detail" and uid == OUR_UID:
		mode = &"list"
	var wanted: bool = net.feature_on(FEATURE) and mode == &"list"
	if wanted and (list as CanvasItem).is_visible_in_tree():
		_ask()   # the list is on screen: keep levels, ranges and cooldowns fresh (the answer redraws if changed)
		_ask_duty()
	elif mode == &"list" and (list as CanvasItem).is_visible_in_tree() and _taxi_on():
		_ask_duty()   # job levels off: the cabbie's rows under the game's list
	var levels_shown: bool = wanted and not _levels.is_empty()
	var cases_shown: bool = mode == &"list" and _cases_on()
	var taxi_shown: bool = mode == &"list" and _taxi_on() and not levels_shown
	var show: bool = levels_shown or cases_shown or taxi_shown
	if _open != "" and not _levels.get(_open) is Dictionary:
		_to_front()   # also covers a feature-off answer ({levels: {}}): back to the first screen
	if _sub != "" and not (cases_shown and _sub_on(_sub)):
		_sub = ""
	if _open == "" or _tier_of(_open, _why).is_empty():
		_why = 0
	if _open == "":
		_about = false
	if _skill != "" and not _skill_rows().any(func(k: Dictionary) -> bool: return String(k.get("id", "")) == _skill):
		_skill = ""
	var now := _now()
	_frame(phone, list, show, levels_shown)
	var sig: String = ("%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [page(), _sub, str(_levels.hash()), str(_depots.hash()),
			str(_careers), _states_key(now), _rework_key(), str(levels_shown), _cases_key(), _taxi_key(),
			str(_skills.hash()) + _stints_key() + "|" + duty_job() + _illegal_key()]) if show else ""
	var ours: Array[Node] = []
	for child: Node in list.get_children():
		if String(child.name).begins_with(PREFIX) and not child.is_queued_for_deletion():
			ours.append(child)
		elif String(child.name).begins_with(VANILLA_ROW) and child is CanvasItem:
			(child as CanvasItem).visible = not levels_shown and _sub == ""
	var last: Node = list.get_child(list.get_child_count() - 1) if list.get_child_count() > 0 else null
	if show and not ours.is_empty() and last == ours[-1] and String(ours[0].get_meta(&"rp_sig", "")) == sig:
		_settle(phone, list)
		return   # already there, at the end, and up to date
	if not show and ours.is_empty():
		return
	for node: Node in ours:
		list.remove_child(node)
		node.queue_free()
	_ticking = _ticking.filter(func(entry: Dictionary) -> bool:
		return is_instance_valid(entry["label"]) and entry["phone"] != phone)
	if not show:
		_disarm(phone)
		return
	var ui := RowUI.new(phone)
	var nodes: Array[Control] = []
	if _sub != "":
		match _sub:
			"cases":
				nodes = _cases_page()
			"shops":
				nodes = _shops_page()
			"send":
				nodes = _send_page()
			_:
				nodes = _hires_page()
	elif levels_shown:
		nodes = _screen(ui, phone, now)
	else:
		# job levels off: no job pages, the courier's and the cabbie's rows sit under the game's list
		if cases_shown:
			nodes.append_array(_courier_rows("Courier"))
		if taxi_shown:
			nodes.append_array(_taxi_rows(ui))
	for i in nodes.size():
		var node: Control = nodes[i]
		node.name = "%s_%d" % [PREFIX, i]
		if i == 0:
			node.set_meta(&"rp_sig", sig)
		list.add_child(node)
	_settle(phone, list)


## The screen that shows, as rows.
func _screen(ui: RowUI, phone, now: float) -> Array[Control]:
	if _open != "":
		if _why > 0:
			return _why_page(phone, _open, _tier_of(_open, _why))
		return _about_page(_open) if _about else _job_page(ui, phone, _open, now)
	if _skill != "":
		for skill: Dictionary in _skill_rows():
			if String(skill.get("id", "")) == _skill:
				return _skill_page(skill)
	match _tab:
		"jobs":
			return _job_list(phone, now)
		"skills":
			return _skill_list()
		"other":
			return _other_page()
	return _front()


## After drawing: the game's Back comes to us first while there is a screen to go back to, and a new screen starts at
## the top.
func _settle(phone, list: Node) -> void:
	if not (list as CanvasItem).is_visible_in_tree():
		return
	if _deep():
		_arm(phone)
	else:
		_disarm(phone)
	if _to_top:
		_to_top = false
		var scroll := list.get_parent().get_parent() as ScrollContainer
		if scroll != null:
			scroll.scroll_vertical = 0


## The kit's header and margins while our rows show, the game's own title, status line and margins when they don't.
func _frame(phone, list: Node, show: bool, levels_shown: bool) -> void:
	var jobs: Variant = phone.get(&"_jobs")
	if not jobs is VBoxContainer:
		return
	var head := (jobs as VBoxContainer).get_node_or_null(^"KitHeader") as Control
	var ours: bool = show and (levels_shown or _sub != "")
	if head != null:
		head.visible = ours
		var of := _shown_thing()
		if of.is_empty():
			_Row.set_header(head, _title_now())
		else:
			_Row.set_header(head, _title_now(), look(String(of["id"]))["glyph"], of["colour"])
		var title := (jobs as VBoxContainer).get_child(head.get_index() + 1) as Control   # the game's "JOBS"
		if title is MarginContainer:
			title.visible = not ours
	var status: Variant = phone.get(&"_jobs_status")
	if status is Label and (status as Label).get_parent() is Control:
		((status as Label).get_parent() as Control).visible = not ours or not STATUS_QUIET.has((status as Label).text)
	var pad := list.get_parent() as MarginContainer
	if pad == null:
		return
	if ours:
		_Row.column(list as VBoxContainer)
	else:   # as phone_window.gd _build_jobs made it
		(list as VBoxContainer).add_theme_constant_override("separation", 6)
		for side: Array in [["margin_left", 6], ["margin_top", 2], ["margin_right", 4], ["margin_bottom", 8]]:
			pad.add_theme_constant_override(side[0], side[1])


## Screen 1: the two categories, each a block with its things: every job or skill as its glyph over its letters and its
## level, in the colour of that job (dim at level 0). Under them one job to go on with.
func _front() -> Array[Control]:
	var jobs: Array = []
	for job: String in JOBS:
		if _levels.get(job) is Dictionary:
			jobs.append(_cell(job, job, int((_levels[job] as Dictionary).get("level", 0))))
	var skills: Array = []
	for skill: Dictionary in _skill_rows():
		skills.append(_cell(String(skill.get("id", "")), _skill_key(skill), int(skill.get("level", 0))))
	var blocks := VBoxContainer.new()
	blocks.add_theme_constant_override("separation", _Row.GAP)
	blocks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	blocks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for block: Array in [["Jobs", jobs], ["Skills", skills]]:
		if (block[1] as Array).is_empty():
			continue
		var btn: Button = _Row.board(block[0], block[1], _go_tab.bind(String(block[0]).to_lower()))
		btn.name = block[0]
		btn.set_meta(&"rp_id", String(block[0]).to_lower())
		blocks.add_child(btn)
	var out: Array[Control] = [blocks]
	out.append_array(_next_up())
	out.append_array(_other_rows())
	return out


## One thing of a block: its glyph, its letters and its level.
func _cell(id: String, job: String, level: int) -> Dictionary:
	var of := look(id)
	return {"id": id, "glyph": of["glyph"], "text": "%s %d" % [of["code"], level], "colour": _level_colour(job, level)}


## Under the blocks: the job you are on duty in, else the one with the least XP to go to its next level. A tap opens it.
## Before the first finished job: what starts a level. Nothing when every job is at the top.
func _next_up() -> Array[Control]:
	var out: Array[Control] = []
	var job := duty_job()
	var title := "On duty"
	if job == "":
		title = "Closest level up"
		var least := -1
		var open := false   # is there a level left to reach?
		for id: String in JOBS:
			var raw: Variant = _levels.get(id)
			if not raw is Dictionary or int((raw as Dictionary).get("next_xp", -1)) < 0:
				continue
			open = true
			var left := int((raw as Dictionary)["next_xp"]) - int((raw as Dictionary).get("xp", 0))
			if int((raw as Dictionary).get("level", 0)) > 0 and (least < 0 or left < least):
				least = left
				job = id
		if job == "":
			if open:
				out.append(_Row.para("Finish a job to get your first level.", PhoneWindow.DIM, true))
			return out
	var row: Dictionary = _levels[job]
	var level := int(row.get("level", 0))
	var next_xp := int(row.get("next_xp", -1))
	var words := "Top level"
	if level <= 0:
		words = "Not started"
	elif next_xp >= 0:
		words = "%d XP to level %d" % [maxi(next_xp - int(row.get("xp", 0)), 0), level + 1]
	out.append(_Row.head(title))
	var btn := _line(_job_name(job), words, "LV %d" % level, _level_colour(job, level), _open_job.bind(job),
		_mark(job, job, level, _share(row)))
	btn.set_meta(&"rp_id", "next_up")
	out.append(btn)
	return out


## F9.1: the illegal job held, drawn by parts/illegal_jobs.gd (Engine meta hood_rp_illegal_jobs). Only while one is held:
## a row under the blocks that opens "Other work", its page with what to do and Drop.
func _illegal() -> Object:
	var part: Variant = Engine.get_meta(&"hood_rp_illegal_jobs") if Engine.has_meta(&"hood_rp_illegal_jobs") else null
	return part as Object if part is Object and is_instance_valid(part) else null


func _other_rows() -> Array[Control]:
	var out: Array[Control] = []
	if _illegal() != null:
		out.append_array(_illegal().call(&"front_rows", _go_tab.bind("other")))
	return out


func _other_page() -> Array[Control]:
	var out: Array[Control] = []
	if _illegal() != null:
		out.append_array(_illegal().call(&"page"))
	return out


func _illegal_key() -> String:
	return "|" + String(_illegal().call(&"key")) if _illegal() != null else ""


## The glyph and the progress bar of a job's or skill's row (phone_row.gd row `extra`).
func _mark(id: String, job: String, level: int, share: float) -> Dictionary:
	return {"glyph": look(id)["glyph"], "ink": _level_colour(job, level), "bar": share}


## How far a job or skill is to its next level, as its "140/500 XP" says: 0 not started, 1 at the top.
static func _share(row: Dictionary) -> float:
	var next_xp := int(row.get("next_xp", -1))
	if next_xp < 0:
		return 1.0
	if int(row.get("level", 0)) <= 0 or next_xp == 0:
		return 0.0
	return clampf(float(row.get("xp", 0)) / float(next_xp), 0.0, 1.0)


## Screen 2: one row per job with its level. A cooldown shows as plain text under it.
func _job_list(phone, now: float) -> Array[Control]:
	var out: Array[Control] = []
	for job: String in JOBS:
		var raw: Variant = _levels.get(job)
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var level := int(row.get("level", 0))
		var next_xp := int(row.get("next_xp", -1))
		var words := "Not started"
		if level > 0:
			words = "%s, %s" % [String(row.get("title", "")), "top level" if next_xp < 0
				else "%d/%d XP" % [int(row.get("xp", 0)), next_xp]]
		var until := 0.0   # the cooldown that ends last, of the levels the player may work
		for tier: Variant in (row.get("tiers") if row.get("tiers") is Array else []):
			if tier is Dictionary and _tier_state(tier, now) == "cooling":
				until = maxf(until, float((tier as Dictionary).get("cooldown_until", 0)))
		var text := words if until <= 0.0 else _sub_text(words, "Cooldown %s" % _real_time(until - now), "")
		var btn := _line(_job_name(job), text, "LV %d" % level, _level_colour(job, level), _open_job.bind(job),
			_mark(job, job, level, _share(row)))
		btn.set_meta(&"rp_id", job)
		if until > 0.0:
			_tick_label(btn, until, phone, words, "")
		out.append(btn)
	return out


## The skills the server sent (J36), dictionaries only. Nothing from an older server.
func _skill_rows() -> Array:
	return _skills.filter(func(s: Variant) -> bool: return s is Dictionary)


## Screen 2 of Skills: one row per skill. They stay when you change jobs.
func _skill_list() -> Array[Control]:
	var out: Array[Control] = [_Row.para("Skills stay with you, whatever job you do.")]
	for skill: Dictionary in _skill_rows():
		var level := int(skill.get("level", 0))
		var id := String(skill.get("id", ""))
		var job := _skill_key(skill)
		var btn := _line(String(skill.get("name", "")), _xp_words(skill), "LV %d" % level, _level_colour(job, level),
			_open_skill.bind(id), _mark(id, job, level, _share(skill)))
		btn.set_meta(&"rp_id", id)
		out.append(btn)
	return out


static func _xp_words(row: Dictionary) -> String:
	if int(row.get("level", 0)) <= 0:
		return "Not started"
	var next_xp := int(row.get("next_xp", -1))
	return "%d XP, top level" % int(row.get("xp", 0)) if next_xp < 0 else "%d/%d XP" % [int(row.get("xp", 0)), next_xp]


## A skill's job, or its own id for a skill no job earns (Persuasion, Gun Proficiency): its colour and its XP line.
static func _skill_key(skill: Dictionary) -> String:
	var job := String(skill.get("job", ""))
	return job if job != "" else String(skill.get("id", ""))


## One skill: its level, how it is earned and the job it opens.
func _skill_page(skill: Dictionary) -> Array[Control]:
	var out: Array[Control] = []
	var job := String(skill.get("job", ""))
	var key := _skill_key(skill)
	var level := int(skill.get("level", 0))
	out.append(_Row.row("Level", str(level), _level_colour(key, level)))
	out.append(_Row.row("XP", _xp_words(skill)))
	if int(skill.get("xp", 0)) > 0:
		out.append(_Row.chart("xp:" + key, {"unit": "xp", "value": int(skill["xp"])}))
	if SKILL_DOES.has(String(skill.get("id", ""))):
		out.append(_Row.head("What it does"))
		out.append(_Row.para(String(SKILL_DOES[String(skill.get("id", ""))])))
	var perks: Array = skill.get("perks") if skill.get("perks") is Array else []
	if not perks.is_empty():
		out.append(_Row.head("Perks"))
	for perk: Variant in perks:
		if perk is Dictionary:
			var held := bool((perk as Dictionary).get("held", false))
			out.append(_Row.row(String(perk.get("name", "")), "Held" if held else "LV %d" % int(perk.get("level", 0)),
				CHIP_READY if held else PhoneWindow.DIM, Callable(), String(perk.get("text", ""))))
	out.append(_Row.head("How you earn it"))
	out.append(_Row.para(String(SKILL_HOW.get(String(skill.get("id", "")), "Work the job below."))))
	if _levels.get(job) is Dictionary:
		out.append(_line(_job_name(job), "", "Job", CHIP_INFO, _open_job.bind(job),
			{"glyph": look(job)["glyph"], "ink": _level_colour(job, level)}))
	return out


## A job's page: the way back and what the job is on top, duty first, then how you are doing, your licence, the work,
## your vehicle, and the depot at the bottom.
func _job_page(ui: RowUI, phone, job: String, now: float) -> Array[Control]:
	var row: Dictionary = _levels[job]
	var level := int(row.get("level", 0))
	var out: Array[Control] = []
	out.append(_Row.grid([
		{"id": "AllJobs", "title": "All jobs", "press": _open_job.bind("")},
		{"id": "About", "title": String(row.get("title", "")) if level > 0 else _job_name(job),
			"parts": [["LV %d" % level, _level_colour(job, level)]], "press": _open_about},
	], {"columns": 2}))
	# Duty or shift: the first thing a player comes here for. Each only while its feature is on.
	match job:
		"scrap":
			if net.feature_on(GRID_FEATURE):
				out.append_array(_grid_rows())
		"trash":
			if net.feature_on(TRASH_FEATURE):
				out.append_array(_trash_rows())
		"taxi":
			if _taxi_on():
				out.append_array(_taxi_rows(ui))
	out.append_array(_performance(phone, job, row, level))
	if _careers:
		out.append(_licence_row(phone, row))
	# The work (none for Maintenance while the power grid runs: the vanilla Scrap Haul jobs are off the board).
	var tiers: Array = row.get("tiers") if row.get("tiers") is Array else []
	if job == "taxi" and _taxi_on() and bool(_taxi().call(&"one_duty")):
		out.append(_Row.head("Fares"))
		out.append(_Row.para("Going on duty hands you fares at the levels you unlocked."))
		for tier: Variant in tiers:
			if tier is Dictionary:
				var locked := bool((tier as Dictionary).get("needs_level", false))
				var lv := int((tier as Dictionary).get("level", 1))
				out.append(_line(String(tier.get("title", "")), String(tier.get("opens", "")), "Locked" if locked else "LV %d" % lv,
					CHIP_LOCKED if locked else CHIP_READY, _open_why.bind(lv) if locked else Callable()))
	elif not (job == "scrap" and net.feature_on(GRID_FEATURE)):
		out.append(_Row.head("Missions"))
		out.append_array(_deposit_lines(job))
		for tier: Variant in tiers:
			if tier is Dictionary:
				out.append(_make_tier_row(phone, job, tier, now))
	match job:
		"scrap":
			out.append(_Row.head("Crafting"))
			for tip: String in CRAFT_TIPS:
				out.append(_Row.para(tip))
		"courier":
			if _cases_on():
				out.append_array(_courier_rows("Cases and hires"))
	var depot := _depot(job)
	if depot.is_empty():
		return out
	if bool(depot.get("vehicle", false)):
		out.append_array(_vehicle_rows(job, depot, level))
	out.append(_Row.head("Depot"))
	var at: Variant = depot.get("at")
	var has_at: bool = at is Array and (at as Array).size() >= 3
	out.append(_line(String(depot.get("name", "Depot")), "Keys out, keys in, pay here" if has_at
		else "Not set up on this server yet", "Map" if has_at else "", CHIP_INFO,
		_mark_depot.bind(job) if has_at else Callable()))
	return out


## Job performance: your level, what the next one needs, this shift, and the XP graph.
func _performance(phone, job: String, row: Dictionary, level: int) -> Array[Control]:
	var out: Array[Control] = [_Row.head("Performance")]
	var next_xp := int(row.get("next_xp", -1))
	var xp := int(row.get("xp", 0))
	out.append(_Row.row("Level", "%d, %s" % [level, String(row.get("title", ""))] if level > 0 else "Not started",
		_level_colour(job, level)))
	if next_xp < 0:
		out.append(_Row.row("XP", "%d, top level" % xp))
	elif level == 0:
		out.append(_Row.row("Next level", "%s, finish a job to start" % String(row.get("next_title", ""))))
	else:
		out.append(_Row.row("XP", "%d / %d" % [xp, next_xp]))
		out.append(_Row.row("Next level", "%s, %d XP to go" % [String(row.get("next_title", "")), maxi(next_xp - xp, 0)]))
	var skill: Variant = row.get("skill")
	if skill is Dictionary and String((skill as Dictionary).get("name", "")) != "":
		out.append(_Row.row("Skill", "%s, level %d" % [String((skill as Dictionary)["name"]), level]))
	out.append(_Row.row("Jobs done", str(int(row.get("done", 0)))))
	var stint: Dictionary = _stints.get(job, {})
	if not stint.is_empty():
		var what := "Paused shift" if bool(stint["paused"]) else ("This shift" if bool(stint["duty"]) else "This session")
		var line: Control = _Row.row(what, _stint_text(job) + "      ", CHIP_COOLING if bool(stint["paused"]) else CHIP_READY,
			Callable(), "Go back on duty to carry on" if bool(stint["paused"]) else "")
		line.set_meta(&"rp_row", "stint")
		out.append(line)
		var value := line.find_child("Value", true, false) as Label
		if value != null:
			value.text = _stint_text(job)
			_ticking.append({"label": value, "stint": job, "phone": phone})
	if level > 0 or xp > 0:
		out.append(_Row.chart("xp:" + job, {"unit": "xp", "value": xp}))
	return out


## The licence: how many of the job's three you hold, and the next one. Opens Careers.
func _licence_row(phone, row: Dictionary) -> Control:
	var held := 0
	var licences: Variant = row.get("licences")
	if licences is Array:
		for i in (licences as Array).size():
			if bool((licences as Array)[i]):
				held = i + 1
	var held_title := ""
	var next_title := ""
	var tiers: Variant = row.get("tiers")
	if tiers is Array:
		for tier: Variant in tiers:
			if tier is Dictionary and int((tier as Dictionary).get("level", 0)) == held:
				held_title = String((tier as Dictionary).get("title", ""))
			if tier is Dictionary and int((tier as Dictionary).get("level", 0)) == held + 1:
				next_title = String((tier as Dictionary).get("title", ""))
	var detail := "Held: %s" % held_title if held > 0 else "None yet. Your first licence is free"
	if held > 0 and held < 3 and next_title != "":
		detail += "\nNext: %s" % next_title
	var btn := _line("Licence", detail, "%d/3" % held, CHIP_READY if held > 0 else CHIP_LOCKED, _open_careers.bind(phone))
	btn.set_meta(&"rp_id", "licence")
	return btn


## What the job is and how it runs (the job's own button at the top of its page).
func _about_page(job: String) -> Array[Control]:
	var template: Dictionary = JobsCatalog.template(StringName(job))
	var out: Array[Control] = [_Row.para(String(BLURBS.get(job, template.get("blurb", ""))))]
	var rework := _rework_on(job)
	if HOW.has(job) and not (job == "scrap" and rework):   # no Scrap Haul tiers while the grid runs
		out.append(_Row.head("The work"))
		out.append(_Row.para(String(HOW[job])))
	if HOW_REWORK.has(job) and rework:
		out.append(_Row.head("On duty"))
		out.append(_Row.para(String(HOW_REWORK[job])))
	var depot := _depot(job)
	if not depot.is_empty():
		out.append(_Row.head("Start and pay"))
		out.append(_Row.para("Start: collect %s at the %s. Pay: hand %s back there." % [depot.get("keys", "the keys"),
			depot.get("name", "depot"), "the keys" if bool(depot.get("vehicle", false)) else "it"]))
	return out


## A locked level's page: what its missions are and how to open them. It only explains: nothing is asked of the server.
func _why_page(phone, job: String, tier: Dictionary) -> Array[Control]:
	var out: Array[Control] = []
	var level := int(tier.get("level", 1))
	out.append(_Row.head("The missions"))
	out.append(_Row.para(_gives(tier)))
	var pay := _pay_text(tier)
	if pay != "":
		out.append(_Row.row("Pay", pay, CHIP_READY))
	if String(tier.get("extras", "")) != "":   # what luck or finds these jobs really have (job_levels.gd _extras)
		var extras: Control = _Row.row("Extras", String(tier["extras"]))
		extras.set_meta(&"rp_row", "extras")
		out.append(extras)
	out.append(_Row.head("How to unlock"))
	var needs_level := bool(tier.get("needs_level", false))
	var needs_licence := bool(tier.get("needs_licence", false))
	if needs_level:
		out.append(_Row.para("Reach level %d in %s." % [level, _job_name(job)]))
		var left := int(tier.get("jobs_left", -1))
		if left > 0:
			out.append(_Row.row("Jobs to go", str(left)))
	if needs_licence:
		out.append(_Row.para("Get the %s licence in Careers." % String(tier.get("title", ""))))
		out.append(_Row.action("Open Careers", _open_careers.bind(phone)))
	if not needs_level and not needs_licence:
		out.append(_Row.para("This is open to you now. Go back to take a job."))
	return out


## What the level gives, without the "Level 2: " the server puts before it.
static func _gives(tier: Dictionary) -> String:
	var text := String(tier.get("opens", ""))
	var cut := text.find(": ")
	if cut >= 0:
		text = text.substr(cut + 2)
	return text.left(1).to_upper() + text.substr(1) + "." if text != "" else "Better work and better pay."


func _tier_of(job: String, level: int) -> Dictionary:
	var row: Variant = _levels.get(job)
	var tiers: Variant = (row as Dictionary).get("tiers") if row is Dictionary else null
	if tiers is Array:
		for tier: Variant in tiers:
			if tier is Dictionary and int((tier as Dictionary).get("level", 0)) == level:
				return tier
	return {}


## What the depot's van costs to take out (job_depots_state.van_deposit {job, amount, held, can_pay}), before a mission
## is taken. Nothing while you drive your own van. A character's first Courier Run is free (`first_free`), and its van may
## be out (`first_out`).
func _deposit_lines(job: String) -> Array[Control]:
	var out: Array[Control] = []
	var raw: Variant = _depots.get("van_deposit") if net.feature_on(DEPOTS_FEATURE) else null
	if not raw is Dictionary or String((raw as Dictionary).get("job", "")) != job or int((raw as Dictionary).get("amount", 0)) <= 0:
		return out
	var dep: Dictionary = raw
	var held := bool(dep.get("held", false))
	var choices: Variant = _depots.get("choices")
	if not held and choices is Dictionary and String((choices as Dictionary).get(job, "issued")) == "own":
		return out
	var amount := int(dep["amount"])
	if bool(dep.get("first_free", false)) or bool(dep.get("first_out", false)):
		var first: Control = _Row.row("Van deposit", "Free", CHIP_READY, Callable(),
			("Your first Courier Run is free. Used up once you collect the keys, then it is $%d" % amount)
				if bool(dep.get("first_free", false)) else "This first van is free. The next one needs $%d" % amount)
		first.set_meta(&"rp_row", "van_deposit")
		out.append(first)
		return out
	var can_pay := bool(dep.get("can_pay", true))
	var row: Control = _Row.row("Van deposit", "$%d" % amount, CHIP_READY if held else CHIP_COOLING, Callable(),
		"Held now. Bring the van back to get it" if held else ("Back when you return the van. Lost if it is wrecked or kept" if can_pay
			else "You can't cover it yet, in the bank or on you"))
	row.set_meta(&"rp_row", "van_deposit")
	out.append(row)
	return out


## What you drive: the depot's vehicle, your own where the server allows it, and the taxi's V.I.P car.
func _vehicle_rows(job: String, depot: Dictionary, level: int) -> Array[Control]:
	var out: Array[Control] = [_Row.head("Vehicle")]
	var choices: Dictionary = _depots.get("choices", {}) if _depots.get("choices") is Dictionary else {}
	var choice := String(choices.get(job, "issued"))
	var own_from := int(_depots.get("own_from", 2))
	var vip_from := int(_depots.get("vip_from", 3))
	if job == "taxi" and _taxi_on() and bool(_taxi().call(&"one_duty")):   # on duty the tick box above picks the car
		out.append(_line("V.I.P car or limo", "Level %d" % vip_from, "Coming soon", CHIP_COOLING, _choose.bind(job, "vip")))
		return out
	var noun := String(depot.get("noun", "van"))
	# Which jobs may use their own vehicle, and which one, is the server's (`own`); an older server sent none.
	var own_rules: Dictionary = _depots.get("own") if _depots.get("own") is Dictionary \
			else {"courier": {"what": "delivery van", "line": "A van you bought"}, "taxi": {"what": "car",
				"line": "A car you bought, with a seat for a fare"}}
	var fuel_from: Dictionary = _depots.get("fuel_paid_from") if _depots.get("fuel_paid_from") is Dictionary else {}
	var has_own := own_rules.get(job) is Dictionary
	if not has_own:
		choice = "issued"
	var issued_sub := "Every level. Level 1 must use it" if has_own else "Every level"
	if fuel_from.has(job):
		var fuel_lv := int(fuel_from[job])
		issued_sub = "The depot pays its fuel" if level >= fuel_lv else "From level %d the depot pays its fuel" % fuel_lv
	out.append(_line("The depot's %s" % noun, issued_sub, "Using" if choice != "own" else "Use",
			CHIP_READY if choice != "own" else CHIP_INFO, _choose.bind(job, "issued")))
	if has_own:
		var rule: Dictionary = own_rules[job]
		var own_ok := bool(rule.get("ok", level >= own_from))   # the server's word: a level, and for some jobs a licence
		var own_sub := String(rule.get("line", ""))
		if level < own_from:
			own_sub = "From level %d. %s" % [own_from, own_sub]
		out.append(_line("Your own %s" % String(rule.get("what", "car")), own_sub,
				"Using" if choice == "own" else ("Use" if own_ok else "Locked"),
				CHIP_READY if choice == "own" else (CHIP_INFO if own_ok else CHIP_LOCKED), _choose.bind(job, "own")))
	if job == "taxi":
		out.append(_line("V.I.P car or limo", "Level %d" % vip_from, "Coming soon", CHIP_COOLING, _choose.bind(job, "vip")))
	return out


func _job_name(job: String) -> String:
	return String(look(job)["name"])


## A job or skill as it looks everywhere: {glyph, code, name, colour}, from LOOKS and the game's own job data. Other views
## ask it through Engine.get_meta(&"hood_rp_jobs") (views/careers.gd).
func look(id: String) -> Dictionary:
	var row: Dictionary = LOOKS.get(id, {})
	var template: Dictionary = JobsCatalog.template(StringName(String(row.get("job", id))))
	return {"glyph": StringName(String(row.get("glyph", "jobs"))), "code": String(row.get("code", "?")),
		"name": String(row.get("name", template.get("title", id.capitalize()))),
		"colour": JobsCatalog.tag_color(String(template.get("tag", "")))}


## A level's colour: the job's own, dim before it is started.
func _level_colour(job: String, level: int) -> Color:
	return look(job)["colour"] if level > 0 else PhoneWindow.DIM


## One mission level: its name, its pay and its state. Tapping one that is ready asks the server for a job of it; tapping
## a locked one only explains how to unlock it.
func _make_tier_row(phone, job: String, tier: Dictionary, now: float) -> Control:
	var level := int(tier.get("level", 1))
	var state := _tier_state(tier, now)
	var head := _gives(tier)
	var tail := _jobs_text(tier)
	var what := ""
	var color := CHIP_READY
	var press := _take.bind(job, level)
	match state:
		"locked":
			what = "Locked"
			color = CHIP_LOCKED
			press = _open_why.bind(level)
		"licence":
			what = "Needs the licence"
			tail = ""   # the licence, not jobs, is what's missing
			color = CHIP_LOCKED
			press = _open_why.bind(level)
		"cooling":
			what = "Cooldown %s" % _real_time(float(tier.get("cooldown_until", 0)) - now)
			color = CHIP_COOLING
		_:
			what = "Ready, tap to take a job"
	var btn := _line(String(tier.get("title", "")), _sub_text(head, what, tail), _pay_text(tier), color, press)
	btn.set_meta(&"rp_id", "level%d" % level)
	if state == "cooling":
		_tick_label(btn, float(tier.get("cooldown_until", 0)), phone, head, tail)
	return btn


func _tick_label(btn: Control, until: float, phone, head: String, tail: String) -> void:
	var label := btn.find_child("Detail", true, false) as Label
	if label != null:
		_ticking.append({"label": label, "until": until, "phone": phone, "head": head, "tail": tail})


## A row's lines: what it gives over its state and the jobs to go ("3 drops, pay +15%" over "Locked, 5 jobs to LV 2").
## Without the first it is the state line alone.
static func _sub_text(head: String, what: String, tail: String) -> String:
	var line: String = what if tail == "" else "%s, %s" % [what, tail]
	return line if head == "" else "%s\n%s" % [head, line]


## "5 jobs to LV 2", "1 job to LV 3", "top level"; "" when the server sent no count (an older server).
static func _jobs_text(tier: Dictionary) -> String:
	if not tier.has("jobs_left"):
		return ""
	var left := int(tier.get("jobs_left", -1))
	if left < 0:
		return "top level"
	return "%d %s to LV %d" % [left, "job" if left == 1 else "jobs", int(tier.get("jobs_to", 0))]


## A row of this app: name, what the player needs to know under it, and its state or price on the right. extra: a glyph and a
## progress bar (_mark).
func _line(title: String, detail: String, value: String, colour: Color, press: Callable, extra := {}) -> Control:
	return _Row.row(title, value, colour if colour != CHIP_LOCKED else PhoneWindow.DIM, press, detail, extra)


# ------------------------------------------------------------------ this shift (the server keeps it)

## Takes each job's stint out of the levels (its clock would redraw the page at every answer) and sets this phone's clock.
func _take_stints() -> void:
	_stints = {}
	for job: String in JOBS:
		var row: Variant = _levels.get(job)
		var stint: Variant = (row as Dictionary).get("stint") if row is Dictionary else null
		if not stint is Dictionary:
			continue
		var told: Dictionary = stint
		(row as Dictionary).erase("stint")
		_stints[job] = {"duty": bool(told.get("duty", false)), "paused": bool(told.get("paused", false)),
			"ms": Time.get_ticks_msec() - int(told.get("seconds", 0)) * 1000, "xp": int(told.get("xp", 0)),
			"seconds": int(told.get("seconds", 0))}


## Redraws when a shift starts, pauses or ends, not for every minute of it.
func _stints_key() -> String:
	var key := ""
	for job: String in _stints:
		key += "|%s%s%s" % [job, _stints[job]["duty"], _stints[job]["paused"]]
	return key


func _stint_text(job: String) -> String:
	var stint: Dictionary = _stints.get(job, {})
	if stint.is_empty():
		return ""
	var seconds := float(stint["seconds"]) if bool(stint["paused"]) else float(Time.get_ticks_msec() - int(stint["ms"])) / 1000.0
	var minutes := floori(seconds / 60.0)
	var time := "%d min" % minutes if minutes < 60 else "%d h %d min" % [floori(minutes / 60.0), minutes % 60]
	return "%s, +%d XP" % [time, int(stint["xp"])]


# ------------------------------------------------------------------ where the player is in the app

func _go_tab(tab: String) -> void:
	_open = ""
	_about = false
	_why = 0
	_skill = ""
	_tab = tab
	_redraw_all(true)


func _open_skill(id: String) -> void:
	_tab = "skills"
	_skill = id
	_redraw_all(true)


func _open_about() -> void:
	_about = true
	_redraw_all(true)


func _open_why(level: int) -> void:
	_why = level
	_redraw_all(true)


## Back on the app's first screen, not a step back (views/phone_search.gd, when the player picks the app itself).
func to_front(phone) -> void:
	_disarm(phone)
	_to_front()
	_redraw_all(true)


func _add_to_search() -> void:
	var search: Variant = Engine.get_meta(&"hood_rp_phone_search") if Engine.has_meta(&"hood_rp_phone_search") else null
	if search is Object and is_instance_valid(search):
		(search as Object).call(&"add_source", "jobs", _search_rows)


## The app's pages for the quick search.
func _search_rows() -> Array:
	var out: Array = []
	if not net.feature_on(FEATURE) or _levels.is_empty():
		return out
	for job: String in JOBS:
		if _levels.get(job) is Dictionary:
			out.append({"id": "job_" + job, "title": _job_name(job), "app": JOBS_APP, "words": "duty shift depot missions",
				"go": func(_phone) -> void: open_page(job)})
	if not _skill_rows().is_empty():
		out.append({"id": "jobs_skills", "title": "Skills", "app": JOBS_APP, "words": "level xp " + " ".join(SKILL_HOW.keys()),
			"go": func(_phone) -> void: _open_tab_from("skills")})
	for sub: Array in [["cases", "My cases", "cargo case stolen"], ["hires", "Hires", "courier deliveries"]]:
		if _sub_on(String(sub[0])) and _cases() != null:
			out.append({"id": "job_" + String(sub[0]), "title": sub[1], "app": JOBS_APP, "words": sub[2],
				"go": func(_phone) -> void: open_page("courier", String(sub[0]))})
	if _sub_on("shops"):
		out.append({"id": "job_shops", "title": "Shop deliveries", "app": JOBS_APP, "words": "courier duty business boxes",
			"go": func(_phone) -> void: open_page("courier", "shops")})
	return out


func _open_tab_from(tab: String) -> void:
	open_page("")
	_tab = tab


## One screen back inside the app. False on its first screen.
func _step_back() -> bool:
	if _sub != "" and _direct:
		_leave.call_deferred()
	elif _sub != "":
		_sub = ""
		_confirm = ""
	elif _about or _why > 0:
		_about = false
		_why = 0
	elif _open != "":
		_open = ""
		_tab = "jobs"
	elif _skill != "":
		_skill = ""
	elif _tab != "":
		_tab = ""
	else:
		return false
	return true


func _deep() -> bool:
	return _sub != "" or _about or _why > 0 or _open != "" or _skill != "" or _tab != ""


## Out of a courier page that was opened from elsewhere, back to there. From a case the phone goes away again.
func _leave() -> void:
	var back := _return
	var sent := _sub == "send"
	_to_front()
	_redraw_all(true)
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	if phone == null:
		return
	_disarm(phone)
	if sent:
		if _cases() != null:
			_cases().call(&"drop_quote")
		UIManager.close(&"phone")
	elif back.is_valid():
		back.call()
	else:
		phone.call(&"show_page", &"menu")


func _to_front() -> void:
	_direct = false
	_return = Callable()
	_open = ""
	_sub = ""
	_confirm = ""
	_tab = ""
	_skill = ""
	_about = false
	_why = 0


## The job or skill the screen is about: {id, colour}; {} on the lists and the courier's own pages.
func _shown_thing() -> Dictionary:
	if _sub != "":
		return {}
	if _open != "":
		var row: Dictionary = _levels[_open] if _levels.get(_open) is Dictionary else {}
		return {"id": _open, "colour": _level_colour(_open, int(row.get("level", 0)))}
	for skill: Dictionary in _skill_rows():
		if _skill != "" and String(skill.get("id", "")) == _skill:
			return {"id": _skill, "colour": _level_colour(String(skill.get("job", "")), int(skill.get("level", 0)))}
	return {}


## The header's text for the screen that shows.
func _title_now() -> String:
	if _sub != "":
		return String({"cases": "My cases", "shops": "Shop deliveries", "send": "Send to the bank"}.get(_sub, "Hires"))
	if _open != "":
		if _why > 0:
			return String(_tier_of(_open, _why).get("title", _job_name(_open)))
		return _job_name(_open)
	if _skill != "":
		for skill: Dictionary in _skill_rows():
			if String(skill.get("id", "")) == _skill:
				return String(skill.get("name", "Skills"))
	if _tab != "":
		return String({"jobs": "Jobs", "other": "Other work"}.get(_tab, "Skills"))
	return "Jobs and Skills"


# ------------------------------------------------------------------ actions

func _open_job(job: String) -> void:
	_to_front()
	_tab = "jobs"
	_open = job
	_duty_asked_ms = -100000
	_ask_duty()
	_redraw_all(true)


## Maintenance duty on or off (the server checks the licence, other duties and everything else).
func _set_grid_duty(on: bool) -> void:
	net.request("power_grid", {"op": "duty", "on": on})


## Stops a repair in progress.
func _cancel_repair() -> void:
	net.request("power_grid", {"op": "cancel"})


## Trash shift on or off.
func _set_trash_shift(on: bool) -> void:
	net.request("trash_shift", {"op": "shift", "on": on})


func _take(job: String, level: int) -> void:
	net.request("job_levels_take", {"job": job, "level": level})


func _choose(job: String, choice: String) -> void:
	net.request("job_depots_vehicle", {"job": job, "choice": choice})


## The depot on the game's own map marker (ui/map_window.gd MapWindow.set_marker: the marker the player sets on the
## map, shown on the map and the compass).
func _mark_depot(job: String) -> void:
	var at: Variant = _depot(job).get("at")
	if not at is Array or (at as Array).size() < 3:
		return
	MapWindow.set_marker(Vector3(float(at[0]), float(at[1]), float(at[2])))
	hood.ui.toast("%s marked on your map." % String(_depot(job).get("name", "Depot")), 1)


## Careers is a section of the Services app (views/stats.gd `open_careers`): it opens Services on that section and
## remembers that we came from this job's page, so Back in Careers comes back here (phone_layout.gd open_from).
func _open_careers(phone) -> void:
	var services: Object = Engine.get_meta(&"hood_rp_services") if Engine.has_meta(&"hood_rp_services") else null
	if services != null and services.has_method(&"open_careers"):
		services.call(&"open_careers", phone, JOBS_APP, _back_to_job.bind(_open))
	else:
		hood.ui.toast("Licences are in Careers, in Services.", 0)


## Back from Careers: the Jobs app is open again (on its list); show the job's page the player left.
func _back_to_job(job: String) -> void:
	_tab = "jobs"
	_open = job
	_redraw_all()


# ------------------------------------------------------------------ helpers

## Is the rework feature of this job on (power grid for scrap, trash shift for trash)?
func _rework_on(job: String) -> bool:
	match job:
		"scrap":
			return net.feature_on(GRID_FEATURE)
		"trash":
			return net.feature_on(TRASH_FEATURE)
		"courier":
			return net.feature_on(HIRE_FEATURE) or net.feature_on(CASES_FEATURE)
	return false


## Everything the rework rows show, so the block redraws when it changes.
func _rework_key() -> String:
	return "%s|%s|%s|%s|%s" % [str(_grid.hash()), str(_trash.hash()), str(_rework_on("scrap")),
		str(_rework_on("trash")), str(_rework_on("courier"))]


## Maintenance's DUTY section: the duty row, the fix in progress (with CANCEL), the outages. J14: a line is fixed at
## the pole with the interact key (parts/power_lines.gd), not from here.
func _grid_rows() -> Array[Control]:
	var out: Array[Control] = []
	if _grid.is_empty():
		out.append(_line("Maintenance duty", "Asking the city...", "...", CHIP_LOCKED, Callable()))
		return out
	var on := bool(_grid.get("on", _grid.get("on_duty", false)))
	var outages: Array = _grid.get("outages") if _grid.get("outages") is Array else []
	var pins := int(_grid.get("pins", outages.size()))
	var sub := String(_grid.get("text", ""))
	if sub == "":
		if on:
			sub = "No street lights down" if pins <= 0 else ("1 street light down" if pins == 1
				else "%d street lights down" % pins)
		else:
			sub = "Go on duty to see broken power lines"
	out.append(_line("Go off duty" if on else "Go on duty", sub, "On duty" if on else "Off",
		CHIP_READY if on else CHIP_LOCKED, _set_grid_duty.bind(not on)))
	var repairing_v: Variant = _grid.get("repairing", {})
	if on and repairing_v is Dictionary and not (repairing_v as Dictionary).is_empty():
		var left: int = int((repairing_v as Dictionary).get("left", 0))
		out.append(_line("Fixing the power line", "Stay close and on foot: %d s left" % left, "Cancel",
			CHIP_LOCKED, _cancel_repair))
	if on:
		var shown := 0
		for outage: Variant in outages:
			if not outage is Dictionary or shown >= OUTAGES_SHOWN:
				continue
			shown += 1
			var district := String((outage as Dictionary).get("district", ""))
			var metres := int((outage as Dictionary).get("metres", -1))
			out.append(_line("Power line down", district if district != "" else "Somewhere in the city",
				"%d M" % metres if metres >= 0 else "?", CHIP_COOLING, Callable()))
	return out


## The Trash Collector's SHIFT section: the clock on / clock off row.
func _trash_rows() -> Array[Control]:
	var out: Array[Control] = []
	if _trash.is_empty():
		out.append(_line("Trash shift", "Asking the depot...", "...", CHIP_LOCKED, Callable()))
		return out
	var on := bool(_trash.get("on", false))
	var bags := int(_trash.get("bags", 0))
	var sub := String(_trash.get("text", ""))
	if sub == "":
		if on:
			sub = "This shift: %d %s" % [bags, "bag" if bags == 1 else "bags"]
			if _trash.has("earned"):
				sub += ", $%d" % int(_trash.get("earned", 0))
		else:
			sub = "Clock on to open dumpsters and get paid per bag"
	if _trash.has("street") and _trash.has("cap"):
		sub += "\nBags on the street: %d of %d" % [int(_trash.get("street", 0)), int(_trash.get("cap", 0))]
	out.append(_line("Clock off" if on else "Clock on", sub, "On shift" if on else "Off",
		CHIP_READY if on else CHIP_LOCKED, _set_trash_shift.bind(not on)))
	return out


## Player taxis on (the driver's rows show on the Taxi job's page) and their view loaded.
func _taxi_on() -> bool:
	return net.active and net.feature_on(TAXI_FEATURE) and _taxi() != null


## views/taxi_app.gd, or null. Its `changed` redraws the Jobs list.
func _taxi() -> Object:
	var v: Variant = Engine.get_meta(TAXI_META) if Engine.has_meta(TAXI_META) else null
	if not v is Object or not is_instance_valid(v):
		return null
	if not _taxi_hooked and (v as Object).has_signal(&"changed"):
		(v as Object).connect(&"changed", _on_taxi)
		_taxi_hooked = true
	return v


func _on_taxi() -> void:
	_redraw_all()


func _taxi_key() -> String:
	var taxi := _taxi()
	return String(taxi.call(&"key")) if taxi != null \
		and (_open == "taxi" or _levels.is_empty() or not net.feature_on(FEATURE)) else ""


## The cabbie's rows (views/taxi_app.gd driver_rows): duty, calls, the ride, prices, the depot cab.
func _taxi_rows(ui: RowUI) -> Array[Control]:
	var out: Array[Control] = []
	var taxi := _taxi()
	if taxi == null:
		return out
	for node: Variant in taxi.call(&"driver_rows", ui):
		if node is Control:
			out.append(node)
	return out


## Cases and hires: either feature on.
func _cases_on() -> bool:
	return net.active and (net.feature_on(CASES_FEATURE) or net.feature_on(HIRE_FEATURE) or _sub_on("shops"))


## Is this courier page's feature on?
func _sub_on(sub: String) -> bool:
	if sub == "shops":
		return _shops() != null and bool(_shops().call(&"is_on"))
	return net.active and net.feature_on(CASES_FEATURE if sub == "cases" else HIRE_FEATURE)


## views/business_couriers.gd, or null.
func _shops() -> Object:
	var v: Variant = Engine.get_meta(SHOPS_META) if Engine.has_meta(SHOPS_META) else null
	if not v is Object or not is_instance_valid(v):
		return null
	if not (v as Object).is_connected(&"changed", _redraw_all):
		(v as Object).connect(&"changed", _redraw_all)
	return v


## views/cases.gd, or null.
func _cases() -> Object:
	var v: Variant = Engine.get_meta(CASES_META) if Engine.has_meta(CASES_META) else null
	if not v is Object or not is_instance_valid(v):
		return null
	if not _cases_hooked and (v as Object).has_signal(&"changed"):
		(v as Object).connect(&"changed", _redraw_all)
		_cases_hooked = true
	return v


func _cases_data(method: StringName, fallback: Variant) -> Variant:
	var cases := _cases()
	return cases.call(method) if cases != null and cases.has_method(method) else fallback


func _cases_key() -> String:
	var key := "%s|%s|%s|%s" % [str(net.feature_on(CASES_FEATURE)), str(net.feature_on(HIRE_FEATURE)),
		str(_cases() != null), _confirm + str(_pay_cash)]
	if _sub == "cases":
		key += "|%s|%s" % [str((_cases_data(&"cases_state", {}) as Dictionary).hash()),
			str((_cases_data(&"hires_state", {}) as Dictionary).hash())]
	elif _sub == "send":
		key += "|%s|%s" % [str((_cases_data(&"quote", {}) as Dictionary).hash()),
			str((_cases_data(&"hires_state", {}) as Dictionary).hash())]
	elif _sub == "hires":
		key += "|%s" % str((_cases_data(&"hires_state", {}) as Dictionary).hash())
	if _sub_on("shops"):
		key += "|" + (String(_shops().call(&"key")) if _sub == "shops" else String(_shops().call(&"waiting")))
	return key


## The courier's CASES AND HIRES rows: My cases and Hires, each while its feature is on, each opening its page.
func _courier_rows(title: String) -> Array[Control]:
	var out: Array[Control] = [_Row.head(title)]
	var loaded := _cases() != null
	if net.feature_on(CASES_FEATURE):
		var row: Control = _line("My cases", "Where your cases are, report stolen"
			if loaded else "Cases aren't on this phone yet", "" if loaded else "Not yet",
			CHIP_INFO if loaded else CHIP_LOCKED, _open_sub.bind("cases") if loaded else Callable())
		row.set_meta(&"rp_row", "my_cases")
		out.append(row)
	if net.feature_on(HIRE_FEATURE):
		var waiting: bool = loaded and not (_cases_data(&"jobs", []) as Array).is_empty()
		var row: Control = _line("Hires", ("A bank delivery is waiting" if waiting
			else "Cases to deliver to the bank") if loaded else "Hires aren't on this phone yet",
			("Waiting" if waiting else "") if loaded else "Not yet",
			(CHIP_COOLING if waiting else CHIP_INFO) if loaded else CHIP_LOCKED,
			_open_sub.bind("hires") if loaded else Callable())
		row.set_meta(&"rp_row", "courier_hires")
		out.append(row)
	if _sub_on("shops"):
		var row: Control = _line("Shop deliveries", "Bring a shop's goods to another shop", String(_shops().call(&"waiting")),
			CHIP_COOLING, _open_sub.bind("shops"))
		row.set_meta(&"rp_row", "courier_shops")
		out.append(row)
	return out


## The ids of the CASES AND HIRES rows the courier page shows now (self-test).
func case_rows() -> Array:
	var out: Array = []
	if net.feature_on(CASES_FEATURE):
		out.append("my_cases")
	if net.feature_on(HIRE_FEATURE):
		out.append("courier_hires")
	if _sub_on("shops"):
		out.append("courier_shops")
	return out


## The job the player is on duty in now ("scrap", "trash" or "taxi"), from the last state the server sent, or "".
## The Jobs app opens on that job's page (J17).
func duty_job() -> String:
	if not net.active or not net.feature_on(FEATURE):
		return ""
	if _levels.get("scrap") is Dictionary and net.feature_on(GRID_FEATURE) \
			and bool(_grid.get("on", _grid.get("on_duty", false))):
		return "scrap"
	if _levels.get("trash") is Dictionary and net.feature_on(TRASH_FEATURE) and bool(_trash.get("on", false)):
		return "trash"
	if _levels.get("taxi") is Dictionary and _taxi_on() and bool(_taxi().call(&"on_duty")):
		return "taxi"
	return ""


## What the Jobs app shows: "" (the two categories), "jobs", "skills", "skills/<id>", "<job>" (its page), "<job>/about",
## "<job>/why<level>" or "courier/<sub>" (self-test).
func page() -> String:
	if _sub != "":
		return "courier/" + _sub
	if _open != "":
		return _open + ("/about" if _about else ("/why%d" % _why if _why > 0 else ""))
	return "skills/" + _skill if _skill != "" else _tab


## Opens the phone on a job's page, or on one of the courier's pages (sub "cases" or "hires"). For views/cases.gd
## (open_cases, open_hires, a hire offer) and the self-test. The phone opens only if nothing else blocks it;
## open_phone false only sets the page (the self-test opens the Jobs app itself).
## A courier page opened like this remembers it: Back runs `back`, or goes to the home screen (_leave).
func open_page(job: String, sub := "", open_phone := true, back := Callable()) -> void:
	_to_front()
	_open = job if _levels.get(job) is Dictionary else ""
	_sub = sub if SUBS.has(sub) else ""
	_direct = _sub != "" and open_phone
	_return = back
	_ask_sub()
	if not open_phone:
		_redraw_all(true)
		return
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	var layout: Object = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	if phone == null or layout == null or not layout.has_method(&"open_app"):
		hood.ui.toast("Open the Jobs app on your phone.", 0)
		return
	if not bool(phone.get(&"is_open")):
		if not UIManager.gameplay_active or UIManager.has_blocking_window():
			return
		UIManager.open(&"phone")
	_open_app.call_deferred(layout, phone)
	_redraw_all(true)


## Opening the app again puts the phone's list back by itself: not a Back (_arm).
func _open_app(layout: Object, phone: Object) -> void:
	if is_instance_valid(layout) and is_instance_valid(phone):
		_disarm(phone)
		layout.call(&"open_app", phone, JOBS_APP)


func _open_sub(sub: String) -> void:
	_sub = sub
	_confirm = ""
	_ask_sub()
	_redraw_all(true)


## The open courier page asks the server for its data.
func _ask_sub() -> void:
	if _sub == "shops" and _shops() != null:
		_shops().call(&"ask")
	var cases := _cases()
	if cases == null:
		return
	if _sub == "cases" and cases.has_method(&"ask_list"):
		cases.call(&"ask_list")
		if cases.has_method(&"ask_hires"):
			cases.call(&"ask_hires")   # the page shows your booked and lost deliveries too
	elif _sub == "hires" and cases.has_method(&"ask_hires"):
		cases.call(&"ask_hires")


## A row that needs a second tap: the first sets _confirm (the chip says SURE?), the second runs it.
func _twice(key: String, run: Callable) -> void:
	if _confirm == key:
		_confirm = ""
		run.call()
	else:
		_confirm = key
	_redraw_all()


func _back_row(which: String) -> Control:
	var row: Control = _Row.action("Back", _leave) if _direct else _Row.action(
		_job_name("courier") if _levels.get("courier") is Dictionary else "All jobs", _open_sub.bind(""))
	row.set_meta(&"rp_row", "page_" + which)
	return row


## Page "shops" (J21): shop deliveries, drawn by views/business_couriers.gd.
func _shops_page() -> Array[Control]:
	var out: Array[Control] = [_back_row("shops")]
	out.append_array(_shops().call(&"page"))
	return out


## Page "cases": your cases (REPORT STOLEN / FOUND) and the deliveries you booked.
func _cases_page() -> Array[Control]:
	var out: Array[Control] = [_back_row("cases")]
	var cases := _cases()
	var data: Dictionary = _cases_data(&"cases_state", {})
	if cases == null:
		out.append(_Row.para("Cases aren't on this phone yet."))
		return out
	if data.is_empty():
		out.append(_Row.para("Loading your cases..."))
		return out
	if not bool(data.get("on", false)):
		out.append(_Row.para("Cargo cases are off on this server."))
		return out
	var list: Array = data.get("cases") if data.get("cases") is Array else []
	if list.is_empty():
		out.append(_Row.para("You have no cases yet."))
	for c: Variant in list:
		if not c is Dictionary:
			continue
		var uid := String((c as Dictionary).get("uid", ""))
		var sub := "%d of %d" % [int((c as Dictionary).get("used", 0)), int((c as Dictionary).get("max", 0))]
		if String((c as Dictionary).get("where", "")) != "":
			sub += "  ·  near %s" % String(c["where"])
		if bool((c as Dictionary).get("contract", false)):
			sub += "  ·  with a courier"
		var stolen := bool((c as Dictionary).get("stolen", false))
		var key := ("found:" if stolen else "stolen:") + uid
		var sure := _confirm == key
		if stolen:
			sub += "\nReported stolen. Tap when you have it back"
		else:
			sub += "\nTap to report it stolen (on-duty police are told)"
		var run: Callable = (func() -> void: cases.call(&"report_found", uid)) if stolen \
			else (func() -> void: cases.call(&"report_stolen", uid))
		out.append(_line(String((c as Dictionary).get("name", "Case")), sub,
			"Sure?" if sure else ("Found" if stolen else "Report"),
			CHIP_COOLING if sure or not stolen else CHIP_READY, _twice.bind(key, run)))
	if net.feature_on(HIRE_FEATURE):
		for d: Variant in cases.call(&"contracts", "customer"):
			if not d is Dictionary or not ["posted", "active"].has(String((d as Dictionary).get("state", ""))):
				continue
			var id := String((d as Dictionary).get("id", ""))
			var posted := String(d["state"]) == "posted"
			var wkey := "withdraw:" + id
			var wsure := _confirm == wkey
			out.append(_line("%s to the bank" % String(d.get("name", "Case")),
				"%s\n%s" % [_fee_words(d), String(cases.call(&"state_words", String(d["state"]),
					bool(d.get("moved", false)), int(d.get("minutes_left", 0))))] + ("\nTap twice to withdraw it" if posted else ""),
				("Sure?" if wsure else "Withdraw") if posted else "Booked", CHIP_COOLING if posted else CHIP_LOCKED,
				_twice.bind(wkey, func() -> void: cases.call(&"withdraw", id)) if posted else Callable()))
		for l: Variant in cases.call(&"lost"):
			if l is Dictionary:
				out.append(_line("Lost: %s" % String(l.get("name", "Case")),
					"Lost on a delivery. %s" % ("Someone texted you about it" if String(l.get("state", "")) != "lost"
						else "It may turn up"), "Lost", CHIP_LOCKED, Callable()))
	out.append(_Row.para("Buy one from the clerk at a hardware store. F picks it up, G sets it down, %s opens it (in your hands: a look inside). Press %s at your case to send it to your bank with a courier. To let someone else open it: tell them the code, or hold Z on them, INTERACT, GIVE CASE ACCESS."
		% [String(cases.call(&"open_key_text")), String(cases.call(&"send_key_text"))]))
	return out


## Page "hires" (J22): bank deliveries waiting for a courier (TAKE) and the ones you carry (CANCEL).
func _hires_page() -> Array[Control]:
	var out: Array[Control] = [_back_row("hires")]
	var cases := _cases()
	var data: Dictionary = _cases_data(&"hires_state", {})
	if cases == null:
		out.append(_Row.para("Hires aren't on this phone yet."))
		return out
	if data.is_empty():
		out.append(_Row.para("Loading..."))
		return out
	if not bool(data.get("on", false)):
		out.append(_Row.para("Courier deliveries are off on this server."))
		return out
	out.append(_Row.head("Waiting for a courier"))
	var jobs: Array = cases.call(&"jobs")
	if not bool(data.get("courier", false)):
		out.append(_Row.para("Only couriers take deliveries."))
	elif jobs.is_empty():
		out.append(_Row.para("No deliveries right now. When someone books one, it shows here."))
	for j: Variant in jobs:
		if not j is Dictionary:
			continue
		var id := String((j as Dictionary).get("id", ""))
		out.append(_hire_row(cases, j, id))
	out.append(_Row.head("Your deliveries"))
	var rows: Array = cases.call(&"contracts", "courier")
	if rows.is_empty():
		out.append(_Row.para("You are not carrying anything for anyone."))
	for c: Variant in rows:
		if not c is Dictionary:
			continue
		var id := String((c as Dictionary).get("id", ""))
		var state := String((c as Dictionary).get("state", ""))
		var words := String(cases.call(&"state_words", state, bool((c as Dictionary).get("moved", false)),
			int((c as Dictionary).get("minutes_left", 0))))
		var title := "%s for %s" % [String(c.get("name", "Case")), String((c as Dictionary).get("other", ""))]
		var fee := _fee_words(c)
		if state == "active" and not bool((c as Dictionary).get("fee_paid", true)):
			fee += "\nNot paid yet: Z on the customer, CHIP AND PIN"
		if state == "active":
			var key := "cancel:" + id
			var sure := _confirm == key
			var where := String((c as Dictionary).get("where", ""))
			out.append(_line(title, "%s\n%s%s\nOnce it has moved, cancelling loses it" % [fee, words,
				(", near " + where) if where != "" else ""],
				"Sure?" if sure else "Cancel", CHIP_COOLING if sure else CHIP_LOCKED,
				_twice.bind(key, func() -> void: cases.call(&"hire_cancel", id))))
		else:
			out.append(_line(title, "%s\n%s" % [fee, words],
				String({"done": "Done", "returned": "Returned", "failed": "Failed"}.get(state, "Over")),
				CHIP_READY if state == "done" else CHIP_LOCKED, Callable()))
	return out


## Page "send": the case you pressed the key at, what a courier to the bank costs from there, YES or NO. Once it is
## booked the same page says so. Nothing is taken now: the fee is paid when the courier picks the case up (J100).
func _send_page() -> Array[Control]:
	var out: Array[Control] = []
	var cases := _cases()
	var ask: Dictionary = _cases_data(&"quote", {})
	if cases == null or ask.is_empty():
		out.append(_back_row("send"))
		out.append(_Row.para("Stand at your case to send it."))
		return out
	var uid := String(ask.get("uid", ""))
	out.append(_Row.row(String(ask.get("name", "Case")), "$%d" % int(ask.get("fee", 0)), CHIP_READY, Callable(),
		"%s to First Midtown Bank" % (String(ask.get("where", "")) if String(ask.get("where", "")) != "" else "From here")))
	var why := String(ask.get("why", ""))
	if _delivery_of(uid):
		out.append(_Row.para("Listed. A courier who takes it meets you at the case, and you pay there."))
	elif why != "":
		out.append(_Row.para(why))
	else:
		var cash := bool(_pay_cash.get(uid, false))
		var pay: Control = _Row.grid([
			{"id": "Card", "title": "Card", "selected": not cash, "press": _pay_with.bind(uid, false)},
			{"id": "Cash", "title": "Cash", "selected": cash, "press": _pay_with.bind(uid, true)},
		], {"columns": 2})
		pay.set_meta(&"rp_row", "deliver_pay")
		var short := String(ask.get("why_cash" if cash else "why_card", ""))
		out.append(_Row.para("A courier takes it to your vault for $%d. You pay when they collect it, %s." % [int(ask.get("fee", 0)),
			"cash in hand" if cash else "by card"]))
		out.append(pay)
		if short != "":
			out.append(_Row.para(short))
		else:
			var answer: Control = _Row.grid([
				{"id": "Yes", "title": "Yes", "colour": CHIP_READY, "press": _send_yes.bind(uid, cash, int(ask.get("fee", 0)))},
				{"id": "No", "title": "No", "colour": CHIP_COOLING, "press": _leave},
			], {"columns": 2})
			answer.set_meta(&"rp_row", "send_answer")
			out.append(answer)
			return out
	out.append(_back_row("send"))
	return out


func _send_yes(uid: String, cash: bool, fee: int) -> void:
	_cases().call(&"deliver", uid, cash, fee)


func _pay_with(uid: String, cash: bool) -> void:
	_pay_cash[uid] = cash
	_confirm = ""
	_redraw_all()


## A delivery waiting for a courier: the fee, how it is paid, the bond held from your bank and the city's bonus, all
## before you take it. A bond you can't cover says why and can't be taken.
func _hire_row(cases: Object, job: Dictionary, id: String) -> Control:
	var where := String(job.get("where", ""))
	var bond := int(job.get("bond", 0))
	var why := String(job.get("bond_why", ""))
	var bonus := int(job.get("bonus", 0))
	var lines: Array[String] = ["Fee $%d" % int(job.get("fee", 0)) + (", up to $%d bonus" % bonus if bonus > 0 else "")]
	if String(job.get("pays", "")) != "":
		lines.append(String(job["pays"]))
	if bond > 0:
		lines.append("Bond $%d, back when delivered" % bond)
	if where != "":
		lines.append("From %s to the bank" % where)
	if why != "":
		lines.append(why)
	var key := "take:%s:%d" % [id, bond]   # a bond that changed asks again
	var sure := _confirm == key
	var row: Control = _line("%s for %s" % [String(job.get("name", "Case")), String(job.get("other", ""))],
		"\n".join(PackedStringArray(lines)), "Can't take" if why != "" else ("Sure?" if sure else "Take"),
		CHIP_LOCKED if why != "" else (CHIP_COOLING if sure else CHIP_READY),
		Callable() if why != "" else _twice.bind(key, func() -> void: cases.call(&"take_job", id, bond)))
	row.set_meta(&"rp_row", "hire_job")
	return row


## A booked delivery's fee, how it is paid, and the bond on it: "$120, Card at pick up, bond $300".
static func _fee_words(job: Dictionary) -> String:
	var out := "$%d" % int(job.get("fee", 0))
	if String(job.get("pays", "")) != "":
		out += ", " + String(job["pays"])
	if int(job.get("bond", 0)) > 0:
		out += ", bond $%d" % int(job["bond"])
	return out


## Is this case booked for a bank delivery (ours, waiting or on its way)?
func _delivery_of(uid: String) -> bool:
	var cases := _cases()
	if cases == null:
		return false
	for d: Variant in cases.call(&"contracts", "customer"):
		if d is Dictionary and ["posted", "active"].has(String((d as Dictionary).get("state", ""))) \
				and String((d as Dictionary).get("uid", "")) == uid:
			return true
	return false


func _depot(job: String) -> Dictionary:
	if _depots.is_empty() or not net.feature_on(DEPOTS_FEATURE):
		return {}
	var all: Variant = _depots.get("depots")
	var one: Variant = (all as Dictionary).get(job) if all is Dictionary else null
	return one if one is Dictionary else {}


## "ready", "cooling", "locked" (level too low) or "licence" (careers licence missing).
func _tier_state(tier: Dictionary, now: float) -> String:
	if bool(tier.get("needs_level", false)):
		return "locked"
	if bool(tier.get("needs_licence", false)):
		return "licence"
	if float(tier.get("cooldown_until", 0)) > now:
		return "cooling"
	return "ready"


## Every tier's state in one string, so the block redraws when one changes (a cooldown ending).
func _states_key(now: float) -> String:
	var key := ""
	for job: String in JOBS:
		var row: Variant = _levels.get(job)
		var tiers: Variant = (row as Dictionary).get("tiers") if row is Dictionary else null
		if tiers is Array:
			for tier: Variant in tiers:
				if tier is Dictionary:
					key += _tier_state(tier, now).left(1)
	return key


static func _pay_text(tier: Dictionary) -> String:
	var low := int(tier.get("pay_min", 0))
	var high := int(tier.get("pay_max", 0))
	if high <= 0:
		return ""
	if low == high:
		return "$%d" % low
	return "$%d-%d" % [low, high]


## Game seconds as the real time they take: "25 s", "1 min 40 s".
static func _real_time(game_seconds: float) -> String:
	var real := ceili(game_seconds * REAL_DAY / GAME_DAY)
	if real < 60:
		return "%d s" % maxi(real, 0)
	return "%d min %d s" % [real / 60, real % 60] if real % 60 > 0 else "%d min" % (real / 60)


static func _now() -> float:
	return GameState.clock() * GAME_DAY
