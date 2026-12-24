extends Node
## Tester checks for knocking on doors and the jobs of Locals (docs/door_knocks.md), run by parts/selftest.gd. MIT, by
## Rekington. Covers views/door_knock.gd, and the server's modules/door_knocks.gd, modules/local_jobs.gd,
## data/local_jobs.gd and data/persuade.gd.
##
## Inert for players: it only answers run_check(), and only in a --hood-rp-selftest run. The server's checks use made up
## facts and change nothing, so they also run while the switches are off. The window is drawn from made up answers.
##
##   knock_engine    door_knocks_selftest: an informant's days, the hints, what somebody saw near their home.
##   knock_jobs      local_jobs_selftest: every job has words, places, time and money; the one chance of a yes.
##   knock_refused   a door that is none, and a choice nobody offered: no answer.
##   knock_window    the talk with two and with eight choices: every line and button is there, has a size, on the screen.
##   knock_bar       the bar shows while something runs and goes after.
##   knock_thread    a Local's thread has its actions as buttons and no box to write in.

const CHECKS := ["knock_engine", "knock_jobs", "knock_refused", "knock_window", "knock_bar", "knock_thread"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0
const WINDOW := &"hood_rp_door_talk"

var hood
var net: Node
var _on := false
var _answers: Array = []
var _talks := 0


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if not _on:
		return
	for channel: String in ["door_knocks_selftest_result", "local_jobs_selftest_result"]:
		net.on(channel, func(d: Variant) -> void:
			if d is Dictionary:
				_answers.append((d as Dictionary).duplicate(true)))
	net.on("door_talk", func(d: Variant) -> void:
		if d is Dictionary and bool((d as Dictionary).get("on", false)):
			_talks += 1)


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _out("skip", "not a selftest run")
	match check:
		"knock_engine":
			return await _server("door_knocks_selftest", ["informant", "hints", "saw"])
		"knock_jobs":
			return await _server("local_jobs_selftest", ["local_jobs", "persuade", "local_two"])
		"knock_refused":
			return await _refused()
	var view := _meta(&"hood_rp_door_knock")
	if view == null:
		return _out("fail", "views/door_knock.gd is not running")
	match check:
		"knock_window":
			return await _window(view)
		"knock_bar":
			return await _bar(view)
		"knock_thread":
			return _thread()
	return _out("fail", "no door check named " + check)


func _server(ask: String, wanted: Array) -> Dictionary:
	var since := _answers.size()
	if not net.request(ask, {}):
		return _out("fail", "could not ask %s (RP not active)" % ask)
	var waited := 0.0
	while _answers.size() <= since and waited < WAIT:
		await _wait(0.2)
		waited += 0.2
	if _answers.size() <= since:
		return _out("fail", "no %s_result within %.0f s" % [ask, WAIT])
	var seen: Array = []
	for row: Dictionary in _answers[since].get("results", []):
		seen.append(String(row["name"]))
		if not bool(row["ok"]):
			return _out("fail", "%s: %s" % [row["name"], row["detail"]])
	for want: String in wanted:
		if not seen.has(want):
			return _out("fail", "the server did not run " + want)
	return _out("pass", "passed on the server: " + ", ".join(PackedStringArray(seen)))


func _refused() -> Dictionary:
	if not net.active:
		return _out("skip", "RP is not active")
	var since := _talks
	for ask: Dictionary in [{"op": "knock", "door": "/root"}, {"op": "knock", "door": "no_such_door"}, {"op": "knock"}, {"op": "say", "id": "tip"}, {"op": "leave"}]:
		net.request("door_knock", ask)
	await _wait(1.5)
	return _out("pass" if _talks == since else "fail", "nobody answers a door that is none" if _talks == since else "a talk opened")


func _window(view: Object) -> Dictionary:
	var bad: Array[String] = []
	for count: int in [2, 8]:
		var options: Array = []
		for i in count - 1:
			options.append({"id": "t%d" % i, "label": "Choice number %d" % i})
		options.append({"id": "leave", "label": "Leave"})
		view.call(&"_on_talk", {"on": true, "who": "Ada Berg", "line": "I would have given you a job if you had Lockwork at level 2. "
			+ "Shame really... Needed someone to help me with something.", "options": options, "through": count == 2})
		await _wait(0.5)
		var window := UIManager.find_window(WINDOW) as Control
		if window == null or not bool(window.get(&"is_open")):
			return _out("fail", "the window does not open")
		var screen := window.get_viewport_rect().grow(1.0)
		var buttons := 0
		for node: Node in (view.get(&"_box") as Node).find_children("*", "Control", true, false):
			if not (node is Button or node is Label):
				continue
			var rect := (node as Control).get_global_rect()
			var text := String(node.get(&"text"))
			buttons += 1 if node is Button else 0
			if not (node as Control).is_visible_in_tree() or rect.size.x < 8.0 or rect.size.y < 8.0 or not screen.encloses(rect):
				bad.append("%d choices: '%s' is at %s" % [count, text.left(24), rect])
		if buttons != count:
			bad.append("%d buttons for %d choices" % [buttons, count])
	view.call(&"_on_talk", {"on": false})
	await _wait(0.4)
	if bool(UIManager.find_window(WINDOW).get(&"is_open")):
		bad.append("it stays open when the talk is over")
	return _out("pass", "every line and choice is on the screen") if bad.is_empty() else _out("fail", "; ".join(PackedStringArray(bad.slice(0, 8))))


func _bar(view: Object) -> Dictionary:
	view.call(&"_on_step", {"on": true, "seconds": 5.0, "label": "Knocking"})
	await _wait(0.6)
	var hud := view.get(&"_hud") as Control
	if hud == null:
		return _out("fail", "there is no bar")
	var back := (view.get(&"_hud_back") as Control).get_global_rect()
	var fill := (view.get(&"_hud_fill") as Control).get_global_rect()
	var shown: bool = hud.visible and back.size.x > 100.0 and fill.size.x > 5.0 and fill.size.x < back.size.x * 0.5 \
		and hud.get_viewport_rect().encloses(back) and String((view.get(&"_hud_label") as Label).text) != ""
	view.call(&"_on_step", {"on": false})
	if not shown or hud.visible:
		return _out("fail", "the bar is at %s, filled %s, gone after: %s" % [back, fill, not hud.visible])
	return _out("pass", "the bar fills and goes")


func _thread() -> Dictionary:
	var texts := _meta(&"hood_rp_texts")
	if texts == null:
		return _out("fail", "views/texts.gd is not running")
	var held := {}
	for key: StringName in [&"_thread", &"_mode"]:
		held[key] = texts.get(key)
	var boxes: Array = []
	for local: bool in [true, false]:
		texts.set(&"_thread", {"with": "555-0142", "name": "Ada Berg", "msgs": [], "asks": ["Any work for me?"], "set_only": local})
		texts.set(&"_mode", "thread")
		boxes.append(bool(texts.call(&"_has_box")))
	for key: StringName in held:
		texts.set(key, held[key])
	return _out("pass" if boxes == [false, true] else "fail", "the box to write in: Local %s, player %s" % boxes)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


static func _out(status: String, detail: String) -> Dictionary:
	return {"status": status, "detail": detail, "data": {}}
