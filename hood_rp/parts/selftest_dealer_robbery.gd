extends Node
## Tester checks for robbing the black market gun dealer (server modules/dealer_robbery.gd, docs/dealer_robbery.md), run by
## parts/selftest.gd. MIT, by Rekington. Same shape as parts/selftest_invasion.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The server's checks use made up gangs and a clock of their own: nobody is robbed, told or given anything, so they also
## run while `dealer_robbery` is off. The horde after it is checked by invade_horde.
##
## Checks:
##   drob_start     who can start it, and when not.
##   drob_steps     he opens the back, then bag by bag; what stops it.
##   drob_after     what it costs the crew, a try that brought nothing, a restart in the middle, staff take it back.
##   drob_money     what the goods bring at every buyer, odd settings, the words.
##   drob_game      the pieces of the game and of our modules it leans on.
##   drob_staff     UNDO ROBBERY in the F9 panel shows, has a size, is on the screen and waits for a second press; while the
##                  switch is off it isn't there.
##   drob_refused   UNDO ROBBERY is refused for a mod.

const CHECKS := ["drob_start", "drob_steps", "drob_after", "drob_money", "drob_game", "drob_staff", "drob_refused"]
const SERVER_CHECKS := {
	"drob_start": ["start"],
	"drob_steps": ["steps"],
	"drob_after": ["cost", "try", "restart", "undo"],
	"drob_money": ["money", "config", "words"],
	"drob_game": ["game"],
}
const SELFTEST_ARG := "--hood-rp-selftest="
const ADMIN_WINDOW := &"hood_rp_admin"
const WAIT := 8.0
const GAP := 3.2   # the server answers one ask per 3 s
const LINES := ["The horde, hunt: 12 min left. Started by dealer_robbery.", "Robbing the dealer: again in 71 hours.",
	"Last robbed 20 min ago, 4 people, 4 bags."]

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
	net.on("dealer_robbery_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))
	net.on("admin_result", func(d: Variant) -> void:
		if d is Dictionary and String((d as Dictionary).get("op", ""))== "dealer_undo":
			_admin.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if SERVER_CHECKS.has(check):
		return await _server(SERVER_CHECKS[check])
	match check:
		"drob_staff":
			return await _staff()
		"drob_refused":
			return await _refused()
	return _fail("no dealer robbery check named " + check)


func _server(wanted: Array) -> Dictionary:
	var rest := GAP - (Time.get_ticks_msec() - _asked_ms) / 1000.0
	if rest > 0.0:
		await _pause(rest)
	_asked_ms = Time.get_ticks_msec()
	var since := _answers.size()
	if not net.request("dealer_robbery_selftest", {}):
		return _fail("could not ask dealer_robbery_selftest (RP not active)")
	if not await _wait_for(_answers, since):
		return _fail("no dealer_robbery_selftest_result within %.0f s (server without modules/dealer_robbery.gd?)" % WAIT)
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
	return _pass("the server's dealer robbery checks all pass: %s" % ", ".join(PackedStringArray(wanted)), d)


func _staff() -> Dictionary:
	var view: Object = Engine.get_meta(&"hood_rp_admin") if Engine.has_meta(&"hood_rp_admin") else null
	if view == null:
		return _fail("views/admin.gd is not loaded")
	var was := [view.get(&"role"), view.get(&"ops"), view.get(&"_invasion"), view.get(&"page"), view.get(&"_invasion_sure")]
	view.set(&"held", true)
	hood.ui.open(ADMIN_WINDOW)
	await _pause(0.5)
	view.set(&"role", "admin")
	view.set(&"ops", ["announce", "invasion", "invasion_start", "invasion_stop", "dealer_undo"])
	view.set(&"_invasion", LINES.duplicate())
	view.call(&"show_page", "server")
	await _pause(0.3)
	var bad: Array[String] = []
	var window: Object = UIManager.find_window(ADMIN_WINDOW)
	if window == null or not bool(window.get(&"is_open")):
		bad.append("the F9 window did not open")
	else:
		for line: String in LINES:
			_label(view, line, bad)
		var sent := _admin.size()
		var undo := _find(view, "UNDO ROBBERY")
		if not net.feature_on("dealer_robbery"):
			if undo != null:
				bad.append("UNDO ROBBERY shows while dealer_robbery is off")
		elif undo == null:
			bad.append("no UNDO ROBBERY button")
		else:
			_button(view, "UNDO ROBBERY", bad)
			undo.pressed.emit()
			await _pause(0.5)
			_button(view, "SURE? UNDO ROBBERY", bad)
			if _admin.size() > sent:
				bad.append("the first press already asked the server")
	view.set(&"role", was[0])
	view.set(&"ops", was[1])
	view.set(&"_invasion", was[2])
	view.set(&"page", was[3])
	view.set(&"_invasion_sure", was[4])
	hood.ui.close(ADMIN_WINDOW)
	view.set(&"held", false)
	return _pass("the robbery shows in the F9 panel, and UNDO ROBBERY waits for a second press (or is not there while it is off)") if bad.is_empty() else _fail("; ".join(PackedStringArray(bad)))


## The tester's account is a mod at most: never an admin.
func _refused() -> Dictionary:
	var since := _admin.size()
	net.request("admin", {"op": "dealer_undo"})
	if not await _wait_for(_admin, since):
		return _fail("no answer to dealer_undo")
	if bool((_admin[since] as Dictionary).get("ok", false)):
		return _fail("dealer_undo went through", _admin[since])
	return _pass("the server refuses UNDO ROBBERY")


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
