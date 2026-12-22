extends Node
## Tester checks for the Harbour Boy Invasion (J41; server modules/invasion.gd, docs/invasion.md), run by
## parts/selftest.gd. MIT, by Rekington. Same shape as parts/selftest_patrols.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The server's checks use made up districts and a clock of their own: nobody is spawned or told, so they also run while
## `invasion` is off.
##
## Checks:
##   invade_rules    how many districts, how a post falls and is freed, who won, when it may come by itself, the words.
##   invade_money    the shock on the markets: no trade does better for it, whoever knew what before.
##   invade_course   a lost and a won fight from the warning to the end, called off in every phase, an empty city, a
##                   restart in the middle.
##   invade_bribe    who is asked, that nobody else hears of it, that a yes alone is not the money.
##   invade_game     the pieces of the game and of our modules it leans on.
##   invade_horde    the horde: warning, calm, hunt, the ways it ends, who is left alone, where the groups go.
##   invade_staff    the INVASION part of the F9 panel: its lines, and that START and CALL OFF show, have a size, are on the
##                   screen and wait for a second press.
##   invade_refused  START and CALL OFF are refused for a mod.

const CHECKS := ["invade_rules", "invade_money", "invade_course", "invade_bribe", "invade_game", "invade_horde", "invade_staff", "invade_refused"]
const SERVER_CHECKS := {
	"invade_rules": ["size", "post", "outcome", "auto", "words"],
	"invade_money": ["money"],
	"invade_course": ["lost", "won", "called_off", "empty", "restart"],
	"invade_bribe": ["bribe"],
	"invade_game": ["game"],
	"invade_horde": ["horde", "horde_rules"],
}
const SELFTEST_ARG := "--hood-rp-selftest="
const ADMIN_WINDOW := &"hood_rp_admin"
const WAIT := 8.0
const GAP := 3.2   # the server answers one ask per 3 s
const LINES := ["Fight, 31 min left. Started by staff.", "Harbour Yard Warehouse, Deck Street: open. Falls in 320 s, free in 240 s. Wave 1, 5 of them left.",
	"Bribe: nobody was asked.", "Sent so far: 18 of them, 0 officers."]

var hood
var net: Node
var _on := false
var _answers: Array = []
var _admin: Array = []
var _asked_ms := -100000


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("invasion_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))
	net.on("admin_result", func(d: Variant) -> void:
		if d is Dictionary and String((d as Dictionary).get("op", "")).begins_with("invasion"):
			_admin.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if SERVER_CHECKS.has(check):
		return await _server(SERVER_CHECKS[check])
	match check:
		"invade_staff":
			return await _staff()
		"invade_refused":
			return await _refused()
	return _fail("no invasion check named " + check)


func _server(wanted: Array) -> Dictionary:
	var rest := GAP - (Time.get_ticks_msec() - _asked_ms) / 1000.0
	if rest > 0.0:
		await _pause(rest)
	_asked_ms = Time.get_ticks_msec()
	var since := _answers.size()
	if not net.request("invasion_selftest", {}):
		return _fail("could not ask invasion_selftest (RP not active)")
	if not await _wait_for(_answers, since):
		return _fail("no invasion_selftest_result within %.0f s (server without modules/invasion.gd?)" % WAIT)
	var d: Dictionary = _answers[since]
	var found := {}
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			found[String((r as Dictionary).get("name", ""))] = r
	for want: String in wanted:
		if not found.has(want):
			return _fail("the server did not run %s" % want, d)
		if not bool((found[want] as Dictionary).get("ok", false)):
			return _fail("%s: %s" % [want, (found[want] as Dictionary).get("detail", "")], d)
	return _pass("the server's invasion checks all pass: %s" % ", ".join(PackedStringArray(wanted)), d)


func _staff() -> Dictionary:
	var view: Object = Engine.get_meta(&"hood_rp_admin") if Engine.has_meta(&"hood_rp_admin") else null
	if view == null:
		return _fail("views/admin.gd is not loaded")
	var was := [view.get(&"role"), view.get(&"ops"), view.get(&"_invasion"), view.get(&"page"), view.get(&"_invasion_sure")]
	view.set(&"held", true)
	hood.ui.open(ADMIN_WINDOW)
	await _pause(0.5)
	view.set(&"role", "admin")
	view.set(&"ops", ["announce", "invasion", "invasion_start", "invasion_stop"])
	view.set(&"_invasion", LINES.duplicate())
	view.call(&"show_page", "server")
	await _pause(0.3)
	var bad: Array[String] = []
	var window: Object = UIManager.find_window(ADMIN_WINDOW)
	if window == null or not bool(window.get(&"is_open")):
		bad.append("the F9 window did not open")
	else:
		for want: String in ["REFRESH", "START", "CALL OFF"]:
			_button(view, want, bad)
		for line: String in LINES:
			_label(view, line, bad)
		var sent := _admin.size()
		var start := _find(view, "START")
		if start != null:
			start.pressed.emit()
			await _pause(0.5)
			_button(view, "SURE? START", bad)
			if _admin.size() > sent:
				bad.append("the first press already asked the server")
	view.set(&"role", was[0])
	view.set(&"ops", was[1])
	view.set(&"_invasion", was[2])
	view.set(&"page", was[3])
	view.set(&"_invasion_sure", was[4])
	hood.ui.close(ADMIN_WINDOW)
	view.set(&"held", false)
	return _pass("the invasion shows in the F9 panel, and START waits for a second press") if bad.is_empty() else _fail("; ".join(PackedStringArray(bad)))


## The tester's account is a mod at most: never an admin.
func _refused() -> Dictionary:
	for op: String in ["invasion_start", "invasion_stop"]:
		var since := _admin.size()
		net.request("admin", {"op": op})
		if not await _wait_for(_admin, since):
			return _fail("no answer to %s" % op)
		if bool((_admin[since] as Dictionary).get("ok", false)):
			net.request("admin", {"op": "invasion_stop"})
			return _fail("%s went through" % op, _admin[since])
		await _pause(1.0)
	return _pass("the server refuses START and CALL OFF")


func _find(view: Object, text: String) -> Button:
	for node: Node in (view.get(&"_box") as Node).find_children("*", "Button", true, false):
		if (node as Button).text == text:
			return node
	return null


func _button(view: Object, text: String, bad: Array[String]) -> void:
	var found := _find(view, text)
	if found == null:
		bad.append("no %s button" % text)
	elif found.disabled or not _shows(found, 30.0):
		bad.append("%s is %s at %s" % [text, found.size, found.global_position])


func _label(view: Object, text: String, bad: Array[String]) -> void:
	for node: Node in (view.get(&"_box") as Node).find_children("*", "Label", true, false):
		if (node as Label).text == text:
			if not node.is_visible_in_tree() or (node as Label).size.x < 100.0 or (node as Label).size.y < 8.0:
				bad.append("'%s' is %s" % [text.left(30), (node as Label).size])
			return
	bad.append("'%s' is missing" % text.left(30))


func _shows(control: Control, wide: float) -> bool:
	return control.is_visible_in_tree() and control.size.x >= wide and control.size.y >= 8.0 \
			and control.get_viewport_rect().encloses(control.get_global_rect())


func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _wait_for(list: Array, since: int) -> bool:
	var waited := 0.0
	while list.size() <= since and waited < WAIT:
		await _pause(0.2)
		waited += 0.2
	return list.size() > since


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
