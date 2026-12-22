extends Node
## EMS screens inside the Police app (feature switch `ems`; server: hood_rp_server modules/ems.gd, design in
## docs/ems.md). MIT, by Rekington. Not an app of its own: the phone keeps its nine icons and Police lives inside
## Contacts, so views/police.gd shows an "EMS" button on its home screen (mark) and asks this view for its screen
## whenever its mode starts with "ems" (screen, back), drawn on the phone kit (J55). Engine meta `hood_rp_ems_view`.
##
## Screens: ems (the duty button, who is down, EMS jobs, promotion, ranks, medics, past work, the radio frequency, leaving,
## and the EMS car at the bottom; or joining), ems_ranks (the ladder), ems_roster (every medic), ems_done (past revives,
## shifts and jobs).
##
## On EMS duty only work apps open, like police duty: the rest stay on the grid, greyed out, and a tap says "Off duty
## only." (`restrict(<views/police.gd ON_DUTY_APPS>, "ems", ...)`).
##
## Patients (their record, treatment) and Past calls are parts/medical.gd (J50, feature `medical`): its rows and screens.
##
## Requests: `ems` {op: state | join | leave | duty {on} | car | roster | radio_freq | radio_lost}. Replies: `ems_state`, `ems_roster`,
## `ems_result` {ok, reason}. Police mini-job rows for EMS come from views/police_jobs.gd rows("ems").

const FEATURE := "ems"
const MOD := "hood_rp"
const STATE_EVERY_MS := 4000
const CONFIRM_MS := 6000
const CHIP_GOOD := Color(0.36, 0.86, 0.46)
const CHIP_BAD := Color(0.86, 0.33, 0.30)
const CHIP_YELLOW := Color(0.98, 0.80, 0.16)
## Game seconds per real second (game_state.gd DAY_LENGTH_SECONDS 720 for 86400).
const GAME_PER_REAL := 120

var hood
var net: Node
var _state := {}
var _roster: Array = []
var _asked_ms := -100000
var _restricted := false
var _freq_armed_ms := -100000   # the first tap on New radio frequency (the second within CONFIRM_MS sends it)


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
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

## The EMS button on the Police app's home screen (officers only: EMS takes police officers): what needs you at a glance.
func mark(r: Dictionary) -> void:
	_ask_state()
	var down := (_state.get("calls", []) as Array).size()
	if bool(_state.get("on_duty", false)):
		r["value"] = hood.t("%d calls") % down if down > 0 else hood.t("On duty")
		r["colour"] = CHIP_BAD if down > 0 else CHIP_GOOD
	elif bool(_state.get("member", false)):
		r["value"] = hood.t("Off duty")
		r["colour"] = PhoneWindow.DIM


## The phone's back button on one of our screens: where to go.
func back(mode: String) -> String:
	var medical := _medical()
	if medical != null and bool(medical.call(&"handles", mode)):
		return String(medical.call(&"back", mode))
	return "home" if mode == "ems" else "ems"


## parts/medical.gd, or null.
func _medical() -> Object:
	return Engine.get_meta(&"hood_rp_medical") if Engine.has_meta(&"hood_rp_medical") else null


## The Police app's "ems*" screens, in the shape of its own screen().
func screen(mode: String) -> Dictionary:
	if not _on():
		return _page("EMS", [_para("There is no EMS on this server.")])
	if _state.is_empty():
		_ask_state()
		return _page("EMS", [_para("Calling the station...")])
	var medical := _medical()
	if medical != null and bool(medical.call(&"handles", mode)):
		return medical.call(&"ems_screen", mode)
	match mode:
		"ems_ranks":
			return _ranks_page()
		"ems_roster":
			return _roster_page()
		"ems_done":
			return _done_page()
	return _home_page()


func _page(title: String, rows: Array) -> Dictionary:
	return {"title": hood.t(title), "rows": rows}


func _para(text: String) -> Dictionary:
	return {"style": "para", "title": hood.t(text)}


func _head(text: String) -> Dictionary:
	return {"style": "head", "title": hood.t(text)}


func _row(title: String, value := "", colour := PhoneWindow.FG, action := Callable(), detail := "") -> Dictionary:
	return {"title": title, "value": value, "colour": colour, "action": action, "detail": detail}


func _jobs_view() -> Object:
	return Engine.get_meta(&"hood_rp_police_jobs_view") if Engine.has_meta(&"hood_rp_police_jobs_view") else null


func _home_page() -> Dictionary:
	_ask_state()
	var on_duty := bool(_state.get("on_duty", false))
	if not bool(_state.get("member", false)):
		return _join_page()
	var rows: Array = [{"style": "button", "id": "EmsDuty", "title": hood.t("Go off EMS duty") if on_duty else hood.t("Go on EMS duty"),
		"action": _ask.bind("duty", {"on": not on_duty}), "selected": on_duty}]
	if on_duty:
		rows.append(_head("Calls"))
		var calls: Array = _state.get("calls", [])
		if calls.is_empty():
			rows.append(_para("Nobody is down."))
		for c: Dictionary in calls:
			var distance := float(c.get("distance", -1.0))
			var title: String = hood.t("%s is down") % String(c.get("name", "?"))
			match String(c.get("kind", "")):
				"bag":
					title = hood.t("Body bag to collect")
				"hurt":
					title = hood.t("Somebody is hurt")
			rows.append(_row(title, hood.t("%.0f m") % distance if distance >= 0.0 else hood.t("On your map"), CHIP_BAD, Callable(),
				hood.t("%ds ago") % int(c.get("ago", 0))))
		var medical := _medical()   # Patients and Past calls
		if medical != null:
			rows.append_array(medical.call(&"ems_rows"))
		var jobs := _jobs_view()   # EMS mini-jobs (views/police_jobs.gd)
		var open_jobs: Array = jobs.call(&"rows", "ems", false) if jobs != null else []
		if not open_jobs.is_empty():
			rows.append(_head("Jobs"))
			rows.append_array(open_jobs)
	rows.append(_head("You"))
	var promo := _promotion_row()
	if not promo.is_empty():
		rows.append(promo)
	var next: Dictionary = _state.get("next", {})
	var line: String = hood.t("%s h on duty, %d revives") % [str(_state.get("hours", 0.0)), int(_state.get("revives", 0))]
	if not next.is_empty():
		var missing := String(next.get("missing", ""))
		if bool(next.get("admin", false)):
			line += hood.t(". Next: an admin's call")
		elif missing != "":
			line = hood.t("%s: %s") % [hood.t(String(next.get("name", ""))), hood.t(missing)]
	rows.append(_row(hood.t("Ranks"), hood.t(String(_state.get("rank_name", ""))), CHIP_YELLOW, _go.bind("ems_ranks"), line))
	rows.append(_row(hood.t("Medics"), "", PhoneWindow.FG, _go.bind("ems_roster")))
	rows.append(_row(hood.t("Past work"), "", PhoneWindow.FG, _go.bind("ems_done")))
	var pay := int(_state.get("revive_pay", 0))
	if pay > 0:
		rows.append(_row(hood.t("Revive pay"), GameState.format_money(pay), CHIP_GOOD, Callable(),
			hood.t("Once per patient every %d min") % int(_state.get("pay_gap_minutes", 10))))
	if on_duty and net.feature_on("voice_radio"):
		var armed := Time.get_ticks_msec() - _freq_armed_ms < CONFIRM_MS
		rows.append(_row(hood.t("New radio frequency"), hood.t("Sure?") if armed else "", CHIP_BAD, _new_frequency,
			hood.t("Tap again to confirm") if armed else hood.t("Cuts off lost EMS radios")))
		rows.append(_row(hood.t("Report my radio"), "", PhoneWindow.FG, _ask.bind("radio_lost"), hood.t("Lost or robbed")))
	rows.append(_row(hood.t("Leave EMS"), "", PhoneWindow.FG, _ask.bind("leave"), hood.t("You stay in the police")))
	rows.append(_head("Station"))
	var price := int(_state.get("car_price", 0))
	rows.append(_row(hood.t("EMS car"), hood.t("Free") if price <= 0 else GameState.format_money(price), CHIP_GOOD,
		_ask.bind("car"), hood.t("A new one replaces yours") if bool(_state.get("has_car", false)) else hood.t("At the car dealer's counter")))
	var page := _page("EMS", rows)
	page["status"] = (hood.t("%s, on EMS duty") if on_duty else hood.t("%s, off EMS duty")) \
		% hood.t(String(_state.get("rank_name", "")))
	return page


func _join_page() -> Dictionary:
	var rows: Array = [_para("Medics revive the downed. For police officers with a clean record.")]
	var block := String(_state.get("join_block", ""))
	if bool(_state.get("can_join", false)):
		rows.append({"style": "button", "id": "JoinEms", "title": hood.t("Join EMS"), "action": _ask.bind("join")})
	else:
		rows.append({"style": "para", "title": hood.t(block) if block != "" else hood.t("Ask an admin on this server."),
			"colour": CHIP_BAD})
	return _page("EMS", rows)


## The last revives and shifts, then the EMS jobs done.
func _done_page() -> Dictionary:
	var rows: Array = []
	for h: Dictionary in _state.get("history", []):
		var paid := int(h.get("paid", 0))
		var r := _row(hood.t(String(h.get("what", ""))), GameState.format_money(paid) if paid > 0 else "", CHIP_GOOD, Callable(),
			hood.t("%s ago") % _time(int(h.get("ago", 0))))
		r["group"] = hood.t("Revives") if String(h.get("kind", "")) == "revive" else hood.t("Shifts")
		rows.append(r)
	var jobs := _jobs_view()
	for r: Dictionary in (jobs.call(&"history_rows", "ems") if jobs != null else []):
		r["group"] = hood.t("Jobs")
		rows.append(r)
	if rows.is_empty():
		return _page("Past work", [_para("Nothing yet.")])
	var police := _police()
	return _page("Past work", police.call(&"_grouped", rows) if police != null else rows)


func _new_frequency() -> void:
	if Time.get_ticks_msec() - _freq_armed_ms < CONFIRM_MS:
		_freq_armed_ms = -100000
		_ask("radio_freq")
	else:
		_freq_armed_ms = Time.get_ticks_msec()
	_refresh()


func _ranks_page() -> Dictionary:
	var rows: Array = [_para("Apply when you are ready. A medic of that rank or above signs.")]
	var promo := _promotion_row()
	if not promo.is_empty():
		rows.append(promo)
	var ranks: Array = _state.get("ranks", [])
	var mine := String(_state.get("rank", ""))
	for i in range(ranks.size() - 1, -1, -1):
		var r: Dictionary = ranks[i]
		var line: String = hood.t("%s h on duty, %d revives") % [str(r.get("hours", 0.0)), int(r.get("revives", 0))]
		if bool(r.get("admin", false)):
			line += hood.t(", named by an admin")
		rows.append(_row(hood.t(String(r.get("name", ""))), hood.t("You") if String(r.get("id", "")) == mine else "", CHIP_GOOD,
			Callable(), line))
	return _page("EMS ranks", rows)


## Promotion applications (server: modules/police.gd, on the `police` channel; our part of the Police app's
## police_state "promos" is "ems"): a button when eligible, else where the application stands. Medics who may sign see
## the pool in the Police app's Promotions screen.
func _promotion_row() -> Dictionary:
	var police := _police()
	return police.call(&"promotion_row", "ems") if police != null else {}


func _roster_page() -> Dictionary:
	if _roster.is_empty():
		return _page("Medics", [_para("Calling the station...")])
	var rows: Array = []
	for m: Dictionary in _roster:
		var on := bool(m.get("on_duty", false))
		var line: String = hood.t("On duty") if on else (hood.t("Online") if bool(m.get("online", false)) else hood.t("Offline"))
		var rank: String = hood.t(String(m.get("rank_name", "")))
		var r := _row(String(m.get("name", "?")) + (hood.t(" (you)") if bool(m.get("me", false)) else ""), rank,
			CHIP_GOOD if on else PhoneWindow.DIM, Callable(), line + hood.t(", %d revives") % int(m.get("revives", 0)))
		r["group"] = rank
		rows.append(r)
	var police := _police()
	return _page("Medics", police.call(&"_grouped", rows) if police != null else rows)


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
