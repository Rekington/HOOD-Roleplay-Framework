extends Node
## Police and EMS jobs in the service apps (client). Copyright (c) 2026 Rekington. All rights reserved (private test build, see LICENSE). Server: hood_rp_server
## modules/police_jobs.gd; design and test list: docs/police_jobs.md.
##
## Not an app of its own: views/police.gd puts these rows in its Job listings section while the officer is on duty, by
## calling rows("police", false) on this node (Engine meta `hood_rp_police_jobs_view`) and history_rows("police")
## behind its "List completed jobs" row (2026-12-10); views/ems.gd does the same with "ems". The rows are in the shape
## of views/police.gd screen(), which draws them on the phone kit (J55).
## Rows: the task being done (crew, step, time left, Drop), the breaching hammer and the requests for one, the dispatch
## switch (only while an admin has automatic dispatch on, state "auto"), "Give orders" for officers above the lowest
## rank, then one row per kind with what the city pays (or Wait with the time left, or Busy while on a task).
## Orders (2026-12-08): screens inside the Police app (views/police.gd hands modes "orders*" to screen / back): orders
## (pick a kind) and orders_pick (officers and fireteams below you, at most state orders max officers, a fireteam counting
## as its members on duty), then Send: op "assign" {job, cards, teams}. The task itself is a normal game job, so the
## phone's own Jobs app, tracker, map waypoint and markers show it.
##
## Requests: `police_jobs` {op: "state", service} | {op: "take", job} | {op: "drop"} | {op: "calls", service, on} |
## {op: "assign", job, cards, teams} | {op: "hammer"} | {op: "hammer_answer", id, approve} | {op: "breach"}.
## Breaching hammer (2026-12-11): on a house job (current.door) a row Request / Waiting / Breach (current.hammer);
## superiors on duty get Approve and Deny rows for each open request (hammer_asks).
## Replies: `police_jobs_state` {service, on, on_duty, calls, auto, orders, done, current, kinds, history, hammer_asks}
## (real seconds),
## `police_jobs_result` {ok, reason}.

const FEATURE := "police"
const STATE_EVERY_MS := 4000      # an open app asks again this often (it redraws every 2 s)
## Apps that draw these rows: service -> Engine meta of their view (refreshed when new state arrives).
const VIEWS := {"police": &"hood_rp_police_view", "ems": &"hood_rp_ems_view"}
const RESULTS := {"done": "Done", "lapsed": "Lapsed", "called_off": "Called off", "closed": "Closed",
	"left": "Left", "off_duty": "Off duty", "job_dropped": "Dropped", "down": "Went down", "wrecked": "Wrecked",
	"hurt": "Hurt"}
## Chips, as in the Police app.
const CHIP_GOOD := Color(0.36, 0.86, 0.46)
const CHIP_BAD := Color(0.86, 0.33, 0.30)
const CHIP_YELLOW := Color(0.98, 0.80, 0.16)

var hood
var net: Node
var _state := {}                   # service -> last state
var _state_ms := {}                # service -> ticks ms it came
var _asked_ms := {}                # service -> ticks ms we last asked
var _order_kind := {}              # orders: the kind picked
var _order_cards: Array = []       # orders: ID card numbers picked
var _order_teams: Array = []       # orders: fireteam ids picked


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_police_jobs_view", self)
	net.on("police_jobs_state", _on_state)
	net.on("police_jobs_result", _on_result)
	net.active_changed.connect(func(_on: bool) -> void:
		_state = {}
		_state_ms = {}
		_asked_ms = {})


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_police_jobs_view") and Engine.get_meta(&"hood_rp_police_jobs_view") == self:
		Engine.remove_meta(&"hood_rp_police_jobs_view")


func _on_state(data: Variant) -> void:
	if not data is Dictionary:
		return
	var service := String((data as Dictionary).get("service", "police"))
	_state[service] = data
	_state_ms[service] = Time.get_ticks_msec()
	_redraw(service)


func _on_result(data: Variant) -> void:
	if not data is Dictionary:
		return
	var reason := String((data as Dictionary).get("reason", ""))
	if reason != "":
		hood.ui.toast(hood.t(reason), 1 if bool((data as Dictionary).get("ok", false)) else 2)


func _redraw(service: String) -> void:
	var meta: StringName = VIEWS.get(service, &"")
	if meta == &"" or not Engine.has_meta(meta):
		return
	var view: Object = Engine.get_meta(meta)
	if view != null and is_instance_valid(view) and view.has_method(&"_refresh"):
		view.call(&"_refresh")


func _ask(op: String, extra := {}) -> void:
	var data := {"op": op}
	data.merge(extra)
	net.request("police_jobs", data)


## The rows as data, for the Police app's Job listings, the EMS page and the tester: [{title, value, detail, colour,
## action: Callable, kind: "status" | "current" | "hammer" | "hammer_ask" | "calls" | "orders" | "open" | "history"}]. Open
## jobs first (the task being done, the dispatch switch, Give orders, one row per kind); with `with_history`, the last few
## completed tasks after them (kind "history"). Asks the server for fresh state when it is older than STATE_EVERY_MS.
func rows(service: String = "police", with_history: bool = true) -> Array:
	var out: Array = []
	if service == "police" and not net.feature_on(FEATURE):
		return out
	var now := Time.get_ticks_msec()
	if now - int(_asked_ms.get(service, -100000)) >= STATE_EVERY_MS:
		_asked_ms[service] = now
		_ask("state", {"service": service})
	var state: Dictionary = _state.get(service, {})
	if state.is_empty():
		out.append(_r(hood.t("Calling dispatch..."), "", "", PhoneWindow.DIM, Callable(), "status"))
		return out
	if not bool(state.get("on", false)):
		return out
	var gone := int((now - int(_state_ms.get(service, now))) / 1000)
	var current: Dictionary = state.get("current", {})
	var busy := not current.is_empty()
	if busy:
		var left := maxi(int(current.get("left", 0)) - gone, 0)
		var title: String = hood.t(String(current.get("name", "Job")))
		if String(current.get("how", "")) == "dispatch":
			title = hood.t("Dispatch: %s") % title
		elif String(current.get("how", "")) == "assigned":
			title = hood.t("Orders: %s") % title
		var line: String = hood.t(String(current.get("step", "")))
		var crew := String(current.get("crew", ""))
		if crew.contains(","):
			line = hood.t("%s. Crew: %s") % [line, crew]
		out.append(_r(title, hood.t("%s. %s left. Tap to call it off") % [line, _time(left)], hood.t("Drop"), CHIP_BAD,
			_ask.bind("drop"), "current"))
		if bool(current.get("door", false)):   # a house job: the breaching hammer (2026-12-11)
			match String(current.get("hammer", "none")):
				"granted":
					out.append(_r(hood.t("Breaching hammer"), hood.t("Stand at the house door, then tap"), hood.t("Breach"),
						CHIP_BAD, _ask.bind("breach"), "hammer"))
				"pending":
					out.append(_r(hood.t("Breaching hammer"), hood.t("Your superiors on duty have the request"),
						hood.t("Waiting"), CHIP_YELLOW, Callable(), "hammer"))
				_:
					out.append(_r(hood.t("Breaching hammer"), hood.t("For a locked door. A superior on duty decides"),
						hood.t("Request"), CHIP_YELLOW, _ask.bind("hammer"), "hammer"))
	for raw: Variant in state.get("hammer_asks", []):   # requests a superior answers
		if not raw is Dictionary:
			continue
		var ask: Dictionary = raw
		var where := String(ask.get("where", ""))
		var job: String = hood.t(String(ask.get("job", "")))
		if where != "":
			job = hood.t("%s in %s") % [job, where]
		out.append(_r(hood.t("Breach request: %s") % String(ask.get("name", "")), job, hood.t("Approve"), CHIP_GOOD,
			_ask.bind("hammer_answer", {"id": int(ask.get("id", 0)), "approve": true}), "hammer_ask"))
		out.append(_r(hood.t("No hammer for %s") % String(ask.get("name", "")), "", hood.t("Deny"), CHIP_BAD,
			_ask.bind("hammer_answer", {"id": int(ask.get("id", 0)), "approve": false}), "hammer_ask"))
	if bool(state.get("auto", false)):   # automatic dispatch is off unless an admin turns it on
		var calls := bool(state.get("calls", true))
		out.append(_r(hood.t("Dispatch calls"), hood.t("Jobs done: %d") % int(state.get("done", 0)),
			hood.t("On") if calls else hood.t("Off"), CHIP_GOOD if calls else CHIP_BAD,
			_ask.bind("calls", {"service": service, "on": not calls}), "calls"))
	var orders: Dictionary = state.get("orders", {})
	if service == "police" and not orders.is_empty():
		out.append(_r(hood.t("Give orders"), hood.t("Send officers below you on a job"), "", PhoneWindow.FG, _go.bind("orders"),
			"orders"))
	for row: Variant in state.get("kinds", []):
		if not row is Dictionary:
			continue
		var kind: Dictionary = row
		var id := String(kind.get("id", ""))
		var title: String = hood.t(String(kind.get("name", id)))
		var blurb: String = hood.t(String(kind.get("blurb", "")))
		if busy:
			out.append(_r(title, hood.t("Finish the job you're on first"), hood.t("Busy"), PhoneWindow.DIM, Callable(), "open"))
			continue
		var wait := maxi(int(kind.get("wait", 0)) - gone, 0)
		if wait > 0:
			out.append(_r(title, blurb, hood.t("Wait %s") % _time(wait), PhoneWindow.DIM, Callable(), "open"))
		else:
			out.append(_r(title, blurb, GameState.format_money(int(kind.get("pay", 0))), CHIP_GOOD,
				_ask.bind("take", {"job": id}), "open"))
	if with_history:
		out.append_array(history_rows(service))
	return out


## Completed tasks of the service (the Police app lists them behind "List completed jobs").
func history_rows(service: String = "police") -> Array:
	var out: Array = []
	var state: Dictionary = _state.get(service, {})
	var gone := int((Time.get_ticks_msec() - int(_state_ms.get(service, Time.get_ticks_msec()))) / 1000)
	for row: Variant in state.get("history", []):
		if not row is Dictionary:
			continue
		var h: Dictionary = row
		var result := String(h.get("result", ""))
		var where := String(h.get("where", ""))
		var title: String = hood.t(String(h.get("name", "")))
		if where != "":
			title = hood.t("%s in %s") % [title, where]
		out.append(_r(title, hood.t("%s, %s ago") % [String(h.get("crew", "")), _time(int(h.get("ago", 0)) + gone)],
			hood.t(String(RESULTS.get(result, result))), CHIP_GOOD if result == "done" else PhoneWindow.DIM, Callable(), "history"))
	return out


func _r(title: String, detail: String, value: String, colour: Color, action: Callable, kind: String) -> Dictionary:
	return {"title": title, "detail": detail, "value": value, "colour": colour, "action": action, "kind": kind}


# ------------------------------------------------------------------ orders (inside the Police app)

func _police() -> Object:
	return Engine.get_meta(&"hood_rp_police_view") if Engine.has_meta(&"hood_rp_police_view") else null


func _go(mode: String) -> void:
	if mode == "orders":
		_order_kind = {}
		_order_cards = []
		_order_teams = []
	var police := _police()
	if police != null:
		police.call(&"go", mode)
	_asked_ms["police"] = -100000


## The Police app's back button on an orders screen: where to go.
func back(mode: String) -> String:
	return "orders" if mode == "orders_pick" else "home"


## The Police app's "orders*" screens, in the shape of its own screen().
func screen(mode: String) -> Dictionary:
	var now := Time.get_ticks_msec()
	if now - int(_asked_ms.get("police", -100000)) >= STATE_EVERY_MS:
		_asked_ms["police"] = now
		_ask("state", {"service": "police"})
	var state: Dictionary = _state.get("police", {})
	var orders: Dictionary = state.get("orders", {})
	if orders.is_empty():
		return {"title": hood.t("Give orders"), "rows": [{"style": "para",
			"title": hood.t("Go on duty to give orders. Only ranks above the lowest give them.")}]}
	if mode == "orders_pick" and not _order_kind.is_empty():
		return _pick_screen(orders)
	var entries: Array = []
	for row: Variant in state.get("kinds", []):
		if row is Dictionary:
			var id := String((row as Dictionary).get("id", ""))
			entries.append({"id": id, "title": hood.t(String((row as Dictionary).get("name", id))), "press": _pick_kind.bind(row)})
	return {"title": hood.t("Give orders"), "rows": [{"style": "para", "title": hood.t("Which job?")},
		{"grid": entries, "columns": 2}]}


## Who gets the job: fireteams and officers, then Send.
func _pick_screen(orders: Dictionary) -> Dictionary:
	var most := int(orders.get("max", 4))
	var count := _order_count(orders)
	var out: Array = [{"style": "button", "id": "SendOrders", "title": hood.t("Send orders (%d of %d)") % [count, most], "action": _send}
		if count > 0 else {"style": "para", "title": hood.t("Pick up to %d officers.") % most}]
	var who: Array = []
	for t: Dictionary in (orders.get("teams", []) as Array):
		var id := String(t.get("id", ""))
		var on := _order_teams.has(id)
		var line: String = hood.t("%d on duty: %s") % [int(t.get("size", 0)), String(t.get("names", ""))]
		if not bool(t.get("free", true)):
			line = hood.t("Not all free. %s") % line
		var r := _r(hood.t("Fireteam %s") % String(t.get("name", "")), line, hood.t("Picked") if on else "", CHIP_GOOD,
			_toggle_team.bind(id), "team")
		r["group"] = hood.t("Fireteams")
		who.append(r)
	for o: Dictionary in (orders.get("officers", []) as Array):
		var card := String(o.get("card", ""))
		var rank: String = hood.t(String(o.get("rank_name", "")))
		var free := bool(o.get("free", false))
		var on := free and _order_cards.has(card)
		var value: String = hood.t("Picked") if on else (rank if free else hood.t("Busy"))
		var r := _r(String(o.get("name", "?")), "" if free else rank, value, CHIP_GOOD if on else PhoneWindow.DIM,
			_toggle_card.bind(card) if free else Callable(), "officer")
		r["group"] = rank
		who.append(r)
	var police := _police()
	if who.is_empty():
		out.append({"style": "para", "title": hood.t("Nobody below you is on duty.")})
	else:
		out.append_array(police.call(&"_grouped", who) if police != null else who)
	return {"title": hood.t(String(_order_kind.get("name", "Give orders"))), "rows": out}


## Officers picked, a fireteam counting as its members on duty.
func _order_count(orders: Dictionary) -> int:
	var count := _order_cards.size()
	for t: Dictionary in (orders.get("teams", []) as Array):
		if _order_teams.has(String(t.get("id", ""))):
			count += int(t.get("size", 0))
	return count


func _pick_kind(kind: Dictionary) -> void:
	_order_kind = kind
	_order_cards = []
	_order_teams = []
	var police := _police()
	if police != null:
		police.call(&"go", "orders_pick")


func _toggle_card(card: String) -> void:
	var orders: Dictionary = (_state.get("police", {}) as Dictionary).get("orders", {})
	if _order_cards.has(card):
		_order_cards.erase(card)
	elif _order_count(orders) < int(orders.get("max", 4)):
		_order_cards.append(card)
	else:
		hood.ui.toast(hood.t("At most %d officers on one job.") % int(orders.get("max", 4)), 2)
	_redraw("police")


func _toggle_team(id: String) -> void:
	if _order_teams.has(id):
		_order_teams.erase(id)
	else:
		_order_teams.append(id)   # the server fills the crew with its members, up to the maximum
	_redraw("police")


func _send() -> void:
	_ask("assign", {"job": String(_order_kind.get("id", "")), "cards": _order_cards.duplicate(),
		"teams": _order_teams.duplicate()})
	var police := _police()
	if police != null:
		police.call(&"go", "home")


## Real seconds as "4m 10s" or "40s" (an hour or more: "2h 05m").
static func _time(seconds: int) -> String:
	seconds = maxi(seconds, 0)
	if seconds >= 3600:
		return "%dh %02dm" % [seconds / 3600, (seconds % 3600) / 60]
	if seconds >= 60:
		return "%dm %02ds" % [seconds / 60, seconds % 60]
	return "%ds" % seconds
