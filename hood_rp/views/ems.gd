extends Node
## EMS screens inside the Police app (feature switch `ems`; server: hood_rp_server modules/ems.gd, design in
## docs/ems.md). By Rekington. All rights reserved (private test build, see LICENSE). Not an app of its own: the phone keeps its nine icons and Police lives inside
## Contacts, so views/police.gd draws an "EMS" row on its home screen (add_rows) and hands its screen to this view
## whenever its mode starts with "ems" (fill, back). Engine meta `hood_rp_ems_view`.
##
## Screens: ems (duty on/off, the downed calls on duty, EMS car, rank and what the next one needs, Medics, the last
## revives and shifts, join or leave), ems_ranks (the ladder), ems_roster (every medic). Rows are the shared phone row
## (phone_row.gd): green ON / red OFF chips, as everywhere in the RP apps.
##
## On EMS duty only work apps open, like police duty: the rest stay on the grid, greyed out, and a tap says "Off duty
## only." (`restrict(<views/police.gd ON_DUTY_APPS>, "ems", ...)`).
##
## Requests: `ems` {op: state | join | leave | duty {on} | car | roster}. Replies: `ems_state`, `ems_roster`,
## `ems_result` {ok, reason}. Police mini-job rows for EMS come from views/police_jobs.gd add_rows(ui, list, "ems").

const FEATURE := "ems"
const MOD := "hood_rp"
const STATE_EVERY_MS := 4000
const CHIP_GOOD := Color(0.36, 0.86, 0.46)
const CHIP_BAD := Color(0.86, 0.33, 0.30)
const CHIP_YELLOW := Color(0.98, 0.80, 0.16)
const CHIP_WHITE := Color(0.93, 0.92, 0.86)
const CHIP_GREY := Color(0.45, 0.45, 0.42)
## Game seconds per real second (game_state.gd DAY_LENGTH_SECONDS 720 for 86400).
const GAME_PER_REAL := 120

var _Row: GDScript
var hood
var net: Node
var _state := {}
var _roster: Array = []
var _asked_ms := -100000
var _restricted := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	_Row = load((get_script() as Script).resource_path.get_base_dir().path_join("phone_row.gd"))
	Engine.set_meta(&"hood_rp_ems_view", self)
	net.on("ems_state", _on_state)
	net.on("ems_roster", _on_roster)
	net.on("ems_result", _on_result)
	net.active_changed.connect(func(_on: bool) -> void:
		_state = {}
		_roster = []
		_apply_duty())
	net.shared_changed.connect(func(key: String, _v: Variant) -> void:
		if key == "features":
			_apply_duty())


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_ems_view") and Engine.get_meta(&"hood_rp_ems_view") == self:
		Engine.remove_meta(&"hood_rp_ems_view")


func _on() -> bool:
	return net.active and net.feature_on(FEATURE)


# ------------------------------------------------------------------ server messages

func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	_state = data
	_apply_duty()
	_refresh()


func _on_roster(data: Variant) -> void:
	if data is Dictionary and (data as Dictionary).get("medics") is Array:
		_roster = data["medics"]
		_refresh()


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var reason := String((data as Dictionary).get("reason", ""))
	if reason != "":
		hood.ui.toast(hood.t(reason), 1 if bool((data as Dictionary).get("ok", false)) else 2)
	_refresh()


## views/police_jobs.gd calls this when its EMS rows change; the Police app redraws.
func _refresh() -> void:
	var police := _police()
	if police != null and police.has_method(&"refresh"):
		police.call(&"refresh")


## On EMS duty: work apps only, the same list as police duty.
func _apply_duty() -> void:
	var want := _on() and bool(_state.get("on_duty", false))
	if want == _restricted or not Engine.has_meta(&"hood_rp_phone"):
		return
	var layout: Object = Engine.get_meta(&"hood_rp_phone")
	if layout == null or not layout.has_method(&"restrict"):
		return
	var police := _police()
	var apps: Array = []
	if police != null:
		apps = (police.get_script() as Script).get_script_constant_map().get("ON_DUTY_APPS", ["jobs", "map"])
	layout.restrict(apps if want else [], "ems", hood.t("Off duty only."))
	_restricted = want


func _police() -> Object:
	return Engine.get_meta(&"hood_rp_police_view") if Engine.has_meta(&"hood_rp_police_view") else null


func _ask(op: String, extra := {}) -> void:
	var data := {"op": op}
	data.merge(extra)
	net.request("ems", data)


func _ask_state() -> void:
	var now := Time.get_ticks_msec()
	if now - _asked_ms >= STATE_EVERY_MS:
		_asked_ms = now
		_ask("state")


func _go(mode: String) -> void:
	var police := _police()
	if police != null:
		police.call(&"go", mode)
	if mode == "ems_roster":
		_ask("roster")
	_asked_ms = -100000
	_ask_state()


# ------------------------------------------------------------------ called by views/police.gd

## The EMS row on the Police app's home screen (officers only: EMS takes police officers).
func add_rows(ui, list: VBoxContainer) -> void:
	if not _on():
		return
	_ask_state()
	var member := bool(_state.get("member", false))
	var on_duty := bool(_state.get("on_duty", false))
	var sub: String = hood.t("Medics revive the downed")
	var chip: String = hood.t("OPEN")
	var colour := CHIP_WHITE
	if on_duty:
		sub = hood.t("On EMS duty")
		chip = hood.t("ON")
		colour = CHIP_GOOD
	elif member:
		sub = hood.t("%s, off EMS duty") % hood.t(String(_state.get("rank_name", "")))
	list.add_child(_Row.make(ui, &"plus", hood.t("EMS"), sub, chip, colour, _go.bind("ems")))


## The phone's back button on one of our screens: where to go.
func back(mode: String) -> String:
	if mode == "ems_ranks" or mode == "ems_roster":
		return "ems"
	return "home"


func fill(entry: Dictionary, mode: String) -> void:
	var ui = entry["ui"]
	var list: VBoxContainer = entry["list"]
	var status: Label = entry["status"]
	(entry["title"] as Label).text = "EMS"
	if not _on():
		status.text = hood.t("There is no EMS on this server.")
		return
	if _state.is_empty():
		_ask_state()
		status.text = hood.t("Calling the station...")
		return
	match mode:
		"ems_ranks":
			_fill_ranks(entry, ui, list, status)
		"ems_roster":
			_fill_roster(entry, ui, list, status)
		_:
			_fill_home(ui, list, status)


func _fill_home(ui, list: VBoxContainer, status: Label) -> void:
	_ask_state()
	var member := bool(_state.get("member", false))
	var on_duty := bool(_state.get("on_duty", false))
	if not member:
		var block := String(_state.get("join_block", ""))
		status.text = hood.t("City EMS: police officers with a clean record.")
		if block != "" and not bool(_state.get("can_join", false)):
			status.text = hood.t(block)   # the row's subtitle is cut short, so the reason goes here in full
		if bool(_state.get("can_join", false)):
			list.add_child(_Row.make(ui, &"plus", hood.t("Join EMS"), hood.t("Revive the downed, paid per revive"),
				hood.t("JOIN"), CHIP_GOOD, _ask.bind("join")))
		else:
			list.add_child(_Row.make(ui, &"plus", hood.t("Join EMS"), hood.t(block) if block != "" \
				else hood.t("Ask an admin on this server"), hood.t("NO"), CHIP_GREY, Callable()))
		return
	status.text = (hood.t("%s, on EMS duty.") if on_duty else hood.t("%s, off EMS duty.")) \
		% hood.t(String(_state.get("rank_name", "")))
	list.add_child(_Row.make(ui, &"plus", hood.t("EMS duty"),
		hood.t("At the bank: tap to go off duty") if on_duty else hood.t("At the bank: tap to go on duty, whites, calls, work apps only"),
		hood.t("ON") if on_duty else hood.t("OFF"), CHIP_GOOD if on_duty else CHIP_BAD,
		_ask.bind("duty", {"on": not on_duty})))
	if on_duty:
		var calls: Array = _state.get("calls", [])
		if calls.is_empty():
			list.add_child(_Row.make(ui, &"news", hood.t("No one is down"), hood.t("Calls ring your phone"),
				hood.t("QUIET"), CHIP_GREY, Callable()))
		for c: Dictionary in calls:
			var distance := float(c.get("distance", -1.0))
			var where: String = hood.t("%.0f m away") % distance if distance >= 0.0 else hood.t("on your map")
			var title: String = hood.t("Body bag to collect") if String(c.get("kind", "")) == "bag" 				else hood.t("%s is down") % String(c.get("name", "?"))
			list.add_child(_Row.make(ui, &"person", title,
				"%s, %s" % [where, hood.t("%ds ago") % int(c.get("ago", 0))], hood.t("CALL"), CHIP_BAD, Callable()))
		if Engine.has_meta(&"hood_rp_police_jobs_view"):   # EMS mini-jobs (views/police_jobs.gd)
			Engine.get_meta(&"hood_rp_police_jobs_view").add_rows(ui, list, "ems")
	var price := int(_state.get("car_price", 0))
	var car_line: String = hood.t("Get a new one at the car dealer") if bool(_state.get("has_car", false)) \
		else hood.t("Collect it at the car dealer's counter")
	car_line += ", " + (hood.t("free") if price <= 0 else GameState.format_money(price))
	list.add_child(_Row.make(ui, &"car", hood.t("EMS car"), car_line, hood.t("GET"), CHIP_WHITE, _ask.bind("car")))
	var next: Dictionary = _state.get("next", {})
	var rank_sub: String = hood.t("%s h on duty, %d revives") % [str(_state.get("hours", 0.0)), int(_state.get("revives", 0))]
	if not next.is_empty():
		var missing := String(next.get("missing", ""))
		if bool(next.get("admin", false)):
			rank_sub += hood.t(". Next: an admin's call")
		elif missing == "":
			rank_sub += hood.t(". Eligible for %s: apply") % hood.t(String(next.get("name", "")))
		else:
			rank_sub = hood.t("%s: %s") % [hood.t(String(next.get("name", ""))), hood.t(missing)]
	list.add_child(_Row.make(ui, &"star", hood.t("Rank: %s") % hood.t(String(_state.get("rank_name", ""))), rank_sub,
		hood.t("RANKS"), CHIP_YELLOW, _go.bind("ems_ranks")))
	_add_promotion_row(ui, list)
	list.add_child(_Row.make(ui, &"person", hood.t("Medics"), hood.t("Who's in EMS"), hood.t("LIST"), CHIP_WHITE,
		_go.bind("ems_roster")))
	var pay := int(_state.get("revive_pay", 0))
	if pay > 0:
		list.add_child(_Row.make(ui, &"cash", hood.t("Revive pay"),
			hood.t("Once per patient every %d min") % int(_state.get("pay_gap_minutes", 10)),
			GameState.format_money(pay), CHIP_GOOD, Callable()))
	list.add_child(_Row.make(ui, &"key", hood.t("Leave EMS"), hood.t("You stay in the police"), hood.t("LEAVE"),
		CHIP_WHITE, _ask.bind("leave")))
	var history: Array = _state.get("history", [])
	for h: Dictionary in history.slice(0, 6):
		var revive := String(h.get("kind", "")) == "revive"
		var paid := int(h.get("paid", 0))
		list.add_child(_Row.make(ui, &"plus" if revive else &"news", hood.t(String(h.get("what", ""))),
			hood.t("%s ago") % _time(int(h.get("ago", 0))),
			GameState.format_money(paid) if paid > 0 else (hood.t("REVIVE") if revive else hood.t("SHIFT")),
			CHIP_GREY, Callable()))


func _fill_ranks(entry: Dictionary, ui, list: VBoxContainer, status: Label) -> void:
	(entry["title"] as Label).text = "EMS RANKS"
	status.text = hood.t("Hours on EMS duty and revives make you eligible. Then apply, and a medic of that rank or above signs.")
	_add_promotion_row(ui, list)
	var ranks: Array = _state.get("ranks", [])
	var mine := String(_state.get("rank", ""))
	for i in range(ranks.size() - 1, -1, -1):
		var r: Dictionary = ranks[i]
		var sub: String = hood.t("%s h on duty, %d revives") % [str(r.get("hours", 0.0)), int(r.get("revives", 0))]
		if bool(r.get("admin", false)):
			sub += hood.t(", named by an admin")
		var is_mine := String(r.get("id", "")) == mine
		list.add_child(_Row.make(ui, &"star", hood.t(String(r.get("name", ""))), sub,
			hood.t("YOU") if is_mine else str(i + 1), CHIP_GOOD if is_mine else CHIP_GREY, Callable()))


## Promotion applications (server: modules/police.gd, on the `police` channel; our part of the Police app's
## police_state "promos" is "ems"): APPLY FOR PROMOTION when eligible, else where the application stands. Medics who
## may sign see the pool in the Police app's Promotions screen.
func _add_promotion_row(ui, list: VBoxContainer) -> void:
	var police := _police()
	if police == null:
		return
	var pstate: Variant = police.get(&"_state")
	if not pstate is Dictionary:
		return
	var promos: Dictionary = (pstate as Dictionary).get("promos", {})
	var mine: Dictionary = promos.get("ems", {})
	if mine.is_empty() or String(mine.get("next_name", "")) == "":
		return
	var next_name: String = hood.t(String(mine.get("next_name", "")))
	match String(mine.get("state", "none")):
		"open":
			list.add_child(_Row.make(ui, &"star", hood.t("Promotion"),
				hood.t("Your application for %s is in the pool") % next_name, hood.t("FILED"), CHIP_GREY, Callable()))
		"wait":
			var minutes := maxi(ceili(int(mine.get("wait_left", 0)) / 60.0), 1)
			list.add_child(_Row.make(ui, &"star", hood.t("Promotion"),
				hood.t("Turned down: apply again in %d min") % minutes, hood.t("WAIT"), CHIP_GREY, Callable()))
		_:
			if bool(mine.get("eligible", false)):
				list.add_child(_Row.make(ui, &"star", hood.t("APPLY FOR PROMOTION"),
					hood.t("Eligible for %s") % next_name, hood.t("APPLY"), CHIP_GOOD, _apply_promotion))


func _apply_promotion() -> void:
	net.request("police", {"op": "promo_apply", "service": "ems"})


func _fill_roster(entry: Dictionary, ui, list: VBoxContainer, status: Label) -> void:
	(entry["title"] as Label).text = "MEDICS"
	status.text = hood.t("EMS, highest rank first.")
	if _roster.is_empty():
		var empty: Label = ui.phone._mono_label(hood.t("Calling the station..."), 13, PhoneWindow.DIM)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		list.add_child(ui.padded(empty, 14, 10, 14, 0))
		return
	for m: Dictionary in _roster:
		var sub: String = hood.t("offline")
		if bool(m.get("on_duty", false)):
			sub = hood.t("on EMS duty")
		elif bool(m.get("online", false)):
			sub = hood.t("online")
		sub += hood.t(", %d revives") % int(m.get("revives", 0))
		var title: String = String(m.get("name", "?")) + (hood.t(" (you)") if bool(m.get("me", false)) else "")
		list.add_child(_Row.make(ui, &"plus", title, sub, hood.t(String(m.get("rank_name", ""))).to_upper(),
			CHIP_GOOD if bool(m.get("on_duty", false)) else CHIP_WHITE, Callable()))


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
