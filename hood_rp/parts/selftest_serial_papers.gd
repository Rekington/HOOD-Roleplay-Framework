extends Node
## Tester checks for a player's guns and phones (feature `serial_papers`; server modules/serial_papers.gd, the screens
## views/serial_papers.gd inside views/careers.gd, docs/serial_papers.md), run by parts/selftest.gd through its has_check
## and run_check (prefix papers_). MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Nothing is reported or sold: the server's checks run on a scratch owner, the screens show made-up things.
##
## Checks (CHECKS), in this order:
##   papers_engine    the server's own checks (serial_papers_selftest, ENGINE lists them)
##   papers_screens   every screen on a scratch page of the phone's size: texts whole, every control visible and on screen
##   papers_price     the price box keeps digits only and a price out of bounds goes nowhere

const CHECKS := ["papers_engine", "papers_screens", "papers_price"]
const ENGINE := ["report_rules", "sale_rules", "slots", "flow", "settings"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0
const SCREEN := Vector2(320, 362)
const LONG := "Maximiliana Featherstonehaugh"
const KEEP := [&"_state", &"_screen", &"_kind", &"_serial", &"_to", &"_to_name", &"_text", &"_note", &"_until", &"_offer_seen", &"_poll"]

var hood
var net: Node
var _on := false
var _engine: Array = []   # every serial_papers_selftest_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("serial_papers_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"papers_engine":
			return await _check_engine()
		"papers_screens":
			return await _check_screens()
		"papers_price":
			return _check_price()
	return _fail("no serial papers check named " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("serial_papers_selftest", {}):
		return _fail("could not ask serial_papers_selftest (RP not active)")
	var end := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while _engine.size() <= since:
		if Time.get_ticks_msec() > end:
			return _fail("no serial_papers_selftest_result within %.0f s" % WAIT)
		await get_tree().create_timer(0.1).timeout
	var d: Dictionary = _engine[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			seen.append(String((r as Dictionary).get("name", "")))
			if not bool((r as Dictionary).get("ok", false)):
				return _fail("%s: %s" % [r.get("name", "?"), r.get("detail", "")], d)
	for want: String in ENGINE:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("reports and sales follow the rules", d)


func _made_up() -> Dictionary:
	return {"ok": true, "price_min": 1, "price_max": 50000, "work": {}, "offer": {},
		"people": [{"peer": 7, "name": LONG}, {"peer": 8, "name": "Somebody tall"}],
		"things": [{"kind": "gun", "serial": 300001, "item": "pistol", "name": "Pistol", "state": "registered", "here": true},
			{"kind": "gun", "serial": 300002, "item": "shotgun", "name": "Shotgun", "state": "registered", "here": false},
			{"kind": "gun", "serial": 300003, "item": "rifle", "name": "Rifle", "state": "reported stolen", "here": true},
			{"kind": "phone", "serial": 400001, "item": "hood_rp_phone", "name": "Phone 555-0142", "state": "registered", "here": false}]}


func _check_screens() -> Dictionary:
	var view := _meta(&"hood_rp_serial_papers")
	var careers := _meta(&"hood_rp_careers_view")
	var kit: Variant = _kit(careers)
	if view == null or careers == null:
		return _fail("views/serial_papers.gd or views/careers.gd is not running")
	if not bool(view.call(&"is_on")):
		return _skip("serial papers are off on this server")
	if kit == null:
		return _fail("views/careers.gd has no page")
	var kept := {}
	for n: StringName in KEEP:
		kept[n] = view.get(n)
	var layer := CanvasLayer.new()
	add_child(layer)
	var page := VBoxContainer.new()
	layer.add_child(page)
	page.size = SCREEN
	var list := VBoxContainer.new()
	page.add_child(list)
	kit.call(&"column", list)
	list.custom_minimum_size = Vector2(SCREEN.x, 0)
	var offer := {"id": 3, "mine": false, "name": "Pistol", "serial": 300001, "price": 50000, "by": LONG, "signing": false, "left": 40}
	var bad: Array[String] = []
	# [screen, kind, serial, changes to the state, texts it must say, buttons it must have]
	for step: Array in [
			["list", "", 0, {}, ["Guns", "Phones", "Pistol", "Registered", "Reported stolen", "Serial 300001", "Phone 555-0142"], 4],
			["list", "", 0, {"work": {"op": "report", "name": "Shotgun", "left": 5}, "offer": offer}, ["Filling in a form", "Stop", "Gun offer"], 6],
			["list", "", 0, {"things": []}, ["Nothing in your name yet."], 0],
			["thing", "gun", 300001, {}, ["Sell it on", "Yes"], 1],
			["thing", "gun", 300002, {}, ["Report stolen", "No"], 1],
			["thing", "gun", 300003, {}, ["I have it back"], 1],
			["report", "gun", 300002, {}, ["ARE YOU SURE?", "YES", "NO"], 2],
			["report", "phone", 400001, {}, ["ARE YOU SURE?", "YES", "NO"], 2],
			["found", "gun", 300003, {}, ["ARE YOU SURE?", "YES", "NO"], 2],
			["buyer", "gun", 300001, {}, [LONG, "Somebody tall"], 2],
			["buyer", "gun", 300001, {"people": []}, ["Nobody close by."], 0],
			["price", "gun", 300001, {}, ["Buyer", "Next"], 1],
			["sure", "gun", 300001, {}, ["ARE YOU SURE?", "YES", "NO", LONG], 2],
			["offer", "", 0, {"offer": offer}, ["Buy it", "No", "300001", LONG], 2],
			["offer", "", 0, {"offer": offer.merged({"mine": true}, true)}, ["Waiting for an answer", "Call it off"], 1],
			["offer", "", 0, {"offer": offer.merged({"signing": true}, true)}, ["Signing. Stay close.", "Call it off"], 1]]:
		for old: Node in list.get_children():
			list.remove_child(old)
			old.queue_free()
		for pair: Array in [[&"_state", _made_up().merged(step[3], true)], [&"_screen", step[0]], [&"_kind", step[1]], [&"_serial", step[2]],
				[&"_to", 7], [&"_to_name", LONG], [&"_text", "50000"], [&"_note", ""]]:
			view.set(pair[0], pair[1])
		view.call(&"fill", list, page)
		for i in 3:
			await get_tree().process_frame
		_look(list, "%s %s" % [step[0], step[2]], String(view.call(&"title")), step[4], step[5], bad)
	layer.free()
	for n: StringName in KEEP:
		view.set(n, kept[n])
	view.call(&"_redraw")
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)))
	return _pass("the list, a thing, both questions, the buyer, the price and the offer fit and say what they must")


## Its texts, its buttons, and every control visible, with a size, inside the screen and uncut.
func _look(list: Control, what: String, title: String, wants: Array, buttons: int, bad: Array[String]) -> void:
	if title == "":
		bad.append("%s has no header" % what)
	var words := ""
	for l: Node in list.find_children("*", "Label", true, false):
		var label := l as Label
		words += label.text + "\n"
		if label.autowrap_mode != TextServer.AUTOWRAP_OFF and label.get_line_count() > label.get_visible_line_count():
			bad.append("%s: '%s' is cut" % [what, label.text])
	for want: String in wants:
		if not words.contains(want):
			bad.append("%s doesn't say '%s'" % [what, want])
	var found := list.find_children("*", "Button", true, false)
	if found.size() != buttons:
		bad.append("%s has %d buttons, want %d" % [what, found.size(), buttons])
	var all: Array = found + list.find_children("*", "LineEdit", true, false) + list.get_children()
	for c: Control in all:
		var box := c.get_global_rect()
		if not c.is_visible_in_tree() or box.size.x < 40.0 or box.size.y < 10.0 or box.position.x < -0.5 or box.end.x > SCREEN.x + 0.5:
			bad.append("%s: %s is at %s" % [what, c.name, box])
		elif c is Button and box.end.y > SCREEN.y + 0.5 and what.begins_with("offer"):
			bad.append("%s: %s is under the edge" % [what, c.name])


func _check_price() -> Dictionary:
	var view := _meta(&"hood_rp_serial_papers")
	if view == null:
		return _fail("views/serial_papers.gd is not running")
	var kept := {}
	for n: StringName in KEEP:
		kept[n] = view.get(n)
	var bad: Array[String] = []
	view.set(&"_state", _made_up())
	view.set(&"_kind", "gun")
	view.set(&"_serial", 300001)
	view.set(&"_screen", "price")
	for pair: Array in [["12a5", "125"], ["-7", "7"], ["000", ""], ["123456789", "1234567"], ["", ""]]:
		if String(view.call(&"type_price", pair[0])) != pair[1]:
			bad.append("'%s' became '%s'" % [pair[0], view.get(&"_text")])
	for text: String in ["", "50001"]:
		view.set(&"_text", text)
		view.call(&"_submit")
		if String(view.get(&"_screen")) != "price" or String(view.get(&"_note")) == "":
			bad.append("'%s' went on" % text)
	view.set(&"_text", "50000")
	view.call(&"_submit")
	if String(view.get(&"_screen")) != "sure":
		bad.append("a good price does not go on")
	for n: StringName in KEEP:
		view.set(n, kept[n])
	view.call(&"_redraw")
	return _pass("digits only, within the limits") if bad.is_empty() else _fail("; ".join(PackedStringArray(bad)))


# ------------------------------------------------------------------ helpers

## views/phone_row.gd, as careers.gd loaded it.
func _kit(careers: Object) -> Variant:
	return careers.get(&"_Row") if careers != null else null


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
