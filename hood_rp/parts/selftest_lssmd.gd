extends Node
## Tester checks for the LSSMD certificate and Computing Services (F11.2; server modules/lssmd.gd, client
## views/computing.gd, the Computing page of views/stats.gd), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. Nothing is sat, listed or paid.
##
## Checks:
##   lssmd_engine  lssmd_selftest: the server's own checks all pass (refusals, the exam and its marking, the numbers).
##   lssmd_hud     the course's bar and its line: visible, a size, on the screen, about half full at half; gone after.
##   lssmd_page    the Computing page drawn from made-up states (the course, a tech on the list, a call to you, your
##                 call at the fee, the exam): every button is there, visible, has a size and is on the screen; the
##                 Services app offers Computing exactly while the switch is on. M29: Careers (views/careers.gd
##                 _cert_rows) draws a certificate row, held and not held, visible, with a size and on the screen.

const CHECKS := ["lssmd_engine", "lssmd_hud", "lssmd_page"]
const ENGINE_CHECKS := ["lssmd_refusals", "lssmd_exam", "lssmd_numbers"]
const HUD_FIELDS: Array[StringName] = [&"_step", &"_hud", &"_label", &"_back", &"_fill"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0
const WHAT := {"computer": "A computer", "network": "A network", "printer": "A printer", "other": "Something else"}
const BASE := {"on": true, "fee": 1200, "pass": 4, "size": 5, "course": 180.0, "fee_min": 25, "fee_max": 750, "what": WHAT,
	"cert": {}, "wait": 0, "step": false, "exam": {}, "listed": false, "my_fee": 150, "techs": [], "mine": {}, "jobs": []}

var net: Node
var _on := false
var _engine: Array = []


func setup(_hood, net_in: Node) -> void:
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("lssmd_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"lssmd_engine":
			return await _check_engine()
		"lssmd_hud":
			return await _check_hud()
		"lssmd_page":
			return await _check_page()
	return _done(["no such check"], "")


## views/computing.gd
func _view() -> Node:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	return (views as Dictionary).get("computing") if views is Dictionary else null


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("lssmd_selftest", {}):
		return _done(["could not ask (RP not active)"], "")
	var waited := 0.0
	while _engine.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.size() <= since:
		return _done(["no answer within %.0f s" % WAIT], "")
	var bad: Array = []
	var seen: Array = []
	for r: Dictionary in _engine[since].get("results", []):
		seen.append(String(r["name"]))
		if not bool(r["ok"]):
			bad.append("%s: %s" % [r["name"], r["detail"]])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks" % seen.size())


func _check_hud() -> Dictionary:
	var view := _view()
	if view == null:
		return _done(["views/computing.gd is not there"], "")
	var held := {}
	for field: StringName in HUD_FIELDS:
		held[field] = view.get(field)
	var root: Control = view.call(&"_make_hud")   # a scratch one: the player's own may be hidden with the rest of the screen
	var layer := CanvasLayer.new()
	layer.add_child(root)
	get_tree().root.add_child(layer)
	view.call(&"_on_step", {"on": true, "seconds": 20.0, "done": 0.5, "label": "LSSMD course", "stop": "walk out to stop"})
	await get_tree().process_frame
	await get_tree().process_frame
	var bad: Array = []
	var screen := root.get_viewport_rect()
	for name_of: String in ["_label", "_back", "_fill"]:
		var control: Control = view.get(StringName(name_of))
		if not control.is_visible_in_tree():
			bad.append("%s is not visible" % name_of)
		elif control.size.x < 4.0 or control.size.y < 4.0:
			bad.append("%s has the size %s" % [name_of, control.size])
		elif not screen.encloses(control.get_global_rect()):
			bad.append("%s is off the screen: %s" % [name_of, control.get_global_rect()])
	var back: Control = view.get(&"_back")
	var fill: Control = view.get(&"_fill")
	if fill.size.x < back.size.x * 0.45 or fill.size.x > back.size.x * 0.7:
		bad.append("half done shows %.0f of %.0f" % [fill.size.x, back.size.x])
	if not String((view.get(&"_label") as Label).text).contains("LSSMD"):
		bad.append("the line reads %s" % (view.get(&"_label") as Label).text)
	view.call(&"_on_step", {"on": false})
	if root.visible:
		bad.append("it stays on the screen")
	layer.queue_free()
	for field: StringName in HUD_FIELDS:
		view.set(field, held[field])
	view.call(&"_show")
	return _done(bad, "the course and its bar")


func _check_page() -> Dictionary:
	var view := _view()
	if view == null:
		return _done(["views/computing.gd is not there"], "")
	var bad: Array = []
	var held: Dictionary = view.get(&"_state")
	var held_ms: int = view.get(&"_got_ms")
	var cases := [
		[{}, ["StartCourse"]],
		[{"cert": {"at": 1}, "techs": [{"peer": 7, "name": "Ann Lee", "fee": 150, "far": "40 m", "busy": false}],
			"jobs": [{"id": 3, "state": "waiting", "caller": "Bob Ray", "what": "network", "fee": 150, "far": "90 m", "at": [0, 0, 0]}]},
			["ListOn", "FeeUp", "FeeDown", "Tech7", "Accept3", "Pass3", "What_computer"]],
		[{"cert": {"at": 1}, "listed": true, "jobs": [{"id": 4, "state": "coming", "caller": "Bob Ray", "what": "printer", "fee": 150,
			"far": "9 m", "at": [1, 2, 3]}]}, ["ListOff", "Map4", "Done4", "GiveUp4"]],
		[{"mine": {"id": 5, "state": "paying", "tech": "Ann Lee", "fee": 150, "what": "computer", "far": "2 m"}}, ["Pay", "Refuse"]],
		[{"exam": {"n": 1, "of": 5, "text": "What does ping tell you?", "picks": ["a", "b", "c"], "left": 240}},
			["Answer0", "Answer1", "Answer2", "LeaveExam"]],
	]
	var layer := CanvasLayer.new()
	get_tree().root.add_child(layer)
	for c: Array in cases:
		var state: Dictionary = BASE.duplicate(true)
		state.merge(c[0], true)
		view.set(&"_state", state)
		view.set(&"_got_ms", Time.get_ticks_msec())
		var box := VBoxContainer.new()
		box.position = Vector2(20, 20)
		box.custom_minimum_size = Vector2(340, 0)
		layer.add_child(box)
		if bool(view.call(&"live")):
			for node: Variant in view.call(&"rows", null):
				if node is Control:
					box.add_child(node)
		await get_tree().process_frame
		await get_tree().process_frame
		var screen := box.get_viewport_rect()
		for want: String in c[1]:
			var found: Control = box.find_child(want, true, false) as Control
			if not bool(view.call(&"live")):
				break
			if found == null:
				bad.append("%s is missing" % want)
			elif not found.is_visible_in_tree() or found.size.x < 4.0 or found.size.y < 4.0:
				bad.append("%s: visible %s, size %s" % [want, found.is_visible_in_tree(), found.size])
			elif found.get_global_rect().position.x < screen.position.x or found.get_global_rect().end.x > screen.end.x:
				bad.append("%s runs off the side of the screen" % want)   # a long page scrolls on the phone: only the sides count
		box.queue_free()
	bad.append_array(await _careers_rows(layer))
	layer.queue_free()
	view.set(&"_state", held)
	view.set(&"_got_ms", held_ms)
	var services: Variant = Engine.get_meta(&"hood_rp_services") if Engine.has_meta(&"hood_rp_services") else null
	if services is Object and (services as Object).has_method(&"summons"):
		var ids: Array = ((services as Object).call(&"summons") as Array).map(func(e: Dictionary) -> String: return String(e.get("id", "")))
		if ids.has("Computing") != bool(view.call(&"live")):
			bad.append("Services offers Computing %s with the switch %s" % [ids.has("Computing"), net.feature_on("lssmd_cert")])
	return _done(bad, "%d pages drawn" % cases.size() if bool(view.call(&"live")) else "switched off: the page says so")


## M29: the Careers list's certificate row (views/careers.gd _cert_rows), drawn held and not held from made-up rows.
func _careers_rows(layer: CanvasLayer) -> Array:
	var bad: Array = []
	var careers: Variant = Engine.get_meta(&"hood_rp_careers_view") if Engine.has_meta(&"hood_rp_careers_view") else null
	if not careers is Object or not (careers as Object).has_method(&"_cert_rows"):
		return ["views/careers.gd has no _cert_rows"]
	var kept: Variant = (careers as Object).get(&"_state")
	for cert: Dictionary in [{"id": "lssmd", "title": "LSSMD certificate", "held": true, "at": 1, "score": 4, "of": 5, "how": ""},
			{"id": "lssmd", "title": "LSSMD certificate", "held": false, "at": 0, "score": 0, "of": 5,
				"how": "Course and exam at the hardware store."}]:
		(careers as Object).set(&"_state", {"certificates": [cert]})
		var box := VBoxContainer.new()
		box.position = Vector2(20, 20)
		box.custom_minimum_size = Vector2(340, 0)
		layer.add_child(box)
		(careers as Object).call(&"_cert_rows", box)
		await get_tree().process_frame
		await get_tree().process_frame
		var row: Control = box.get_child(0) as Control if box.get_child_count() > 0 else null
		var screen := box.get_viewport_rect()
		if row == null:
			bad.append("Careers draws no certificate row (held %s)" % cert["held"])
		elif not row.is_visible_in_tree() or row.size.x < 4.0 or row.size.y < 4.0 \
				or row.get_global_rect().position.x < screen.position.x or row.get_global_rect().end.x > screen.end.x:
			bad.append("the Careers certificate row: visible %s, size %s" % [row.is_visible_in_tree(), row.size])
		box.queue_free()
	(careers as Object).set(&"_state", kept)
	return bad


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
