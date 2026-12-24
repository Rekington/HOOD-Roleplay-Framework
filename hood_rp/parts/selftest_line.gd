extends Node
## Tester checks for the line box (switches `line_box`, `line_cutting`; server modules/line_box.gd, this client's
## parts/line_box.gd and views/line_box.gd), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. No box is opened, nobody is paid.
##
## Checks:
##   line_engine   line_box_selftest: the server's rules all pass on made-up numbers (tags, clips, timing, the aerial, the
##                 needle, bars, limits, places, XP, the chart, the lamp, the relay, settings, items, hooks, boxes), on the
##                 floors, the hand over of the street boxes, every home of this city and a power fault (data/power_boxes.gd).
##   line_state    the shared `line_boxes` has the right shape; the part shows one box for each row while the switch is on.
##   line_items    the six items are registered here with the server's names, and the dealer's four are illegal.
##   line_menu     the menu at a power box on made-up homes: yours with its power and its line, a stranger's only by name.
##   line_window   the window with a made-up screws puzzle and a made-up Satchel: visible, a size, on the screen.
##   line_hud      the bar of a stage: visible, a size, on the screen, about half full half way; gone after.

const CHECKS := ["line_engine", "line_state", "line_items", "line_menu", "line_window", "line_hud"]
const ENGINE_CHECKS := ["line_tags", "line_grey", "line_clips", "line_timing", "line_aerial", "line_needle", "line_bars",
	"line_limits", "line_place", "line_xp", "line_chart", "line_lamp", "line_relay", "line_numbers", "line_items", "line_hooks",
	"line_boxes", "line_walls", "line_floors", "line_carry", "line_homes", "line_power"]
const HUD_FIELDS: Array[StringName] = [&"_step", &"_watch", &"_hud", &"_label", &"_back", &"_fill", &"_watch_label"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "line_box"
const WINDOW := &"hood_rp_line_box"
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _engine: Array = []


func setup(hood_in, net_in: Node) -> void:
	hood = hood_in
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("line_box_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return {"status": "skip", "data": {}, "detail": "not a selftest run"}
	match check:
		"line_engine":
			return await _check_engine()
		"line_state":
			return _check_state()
		"line_items":
			return await _check_items()
		"line_menu":
			return await _check_menu()
		"line_window":
			return await _check_window()
		"line_hud":
			return await _check_hud()
	return _done(["no such check"], "")


## parts/line_box.gd (has report) and views/line_box.gd (has open_box).
func _part() -> Node:
	for node: Node in get_parent().get_children():
		if node.has_method(&"report") and node.has_method(&"lamp_words"):
			return node
	return null


func _view() -> Node:
	return Engine.get_meta(&"hood_rp_line_box") if Engine.has_meta(&"hood_rp_line_box") else null


func _wait(list: Array, since: int) -> bool:
	var waited := 0.0
	while list.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	return list.size() > since


func _ask_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("line_box_selftest", {}):
		return {}
	if not await _wait(_engine, since):
		return {}
	return _engine[since]


func _check_engine() -> Dictionary:
	var answer: Dictionary = await _ask_engine()
	if answer.is_empty():
		return _done(["no answer within %.0f s (or RP not active)" % WAIT], "")
	var bad: Array = []
	var seen: Array = []
	var boxes := ""
	for r: Dictionary in answer.get("results", []):
		seen.append(String(r["name"]))
		if String(r["name"]) == "line_boxes":
			boxes = String(r["detail"])
		if not bool(r["ok"]):
			bad.append("%s: %s" % [r["name"], r["detail"]])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks, %s" % [seen.size(), boxes])


func _check_state() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/line_box.gd is not there"], "")
	var shared: Variant = net.shared("line_boxes", {})
	var bad: Array = []
	if not shared is Dictionary:
		return _done(["line_boxes is not a dictionary"], "")
	var on: bool = net.feature_on(FEATURE)
	if (shared as Dictionary).has("on") and bool((shared as Dictionary)["on"]) != (on and bool(net.feature_on("home_network"))):
		bad.append("on says %s, the switches %s" % [(shared as Dictionary)["on"], on])
	var rows: Array = (shared as Dictionary).get("rows", []) if (shared as Dictionary).get("rows") is Array else []
	for r: Variant in rows.slice(0, 40):
		if not r is Dictionary or not (r as Dictionary).has_all(["id", "kind", "at", "yaw", "lamp", "open", "lock", "own", "storey"]):
			bad.append("a row without its fields: %s" % [r])
			break
		if not ["green", "amber", "red", "blink", "out"].has(str((r as Dictionary)["lamp"])):
			bad.append("a lamp %s" % (r as Dictionary)["lamp"])
			break
	var seen: Dictionary = part.call(&"report")
	if int(seen["listed"]) != rows.size() and bool((shared as Dictionary).get("on", false)):
		bad.append("%d rows shared, %d listed here" % [rows.size(), int(seen["listed"])])
	return _done(bad, "%d boxes, %d in the world here" % [rows.size(), int(seen["spots"])])


func _check_items() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/line_box.gd is not there"], "")
	var items: Dictionary = (part.get_script() as Script).get_script_constant_map().get("ITEMS", {})
	var bad: Array = []
	for id: String in items:
		var item: ItemData = ItemDB.get_item(StringName(id))
		var fields: Dictionary = items[id]["fields"]
		if item == null:
			bad.append("%s is not registered" % id)
		elif item.display_name != String(fields["display_name"]) or item.illegal != bool(fields["illegal"]):
			bad.append("%s has other fields" % id)
	var answer: Dictionary = await _ask_engine()
	if answer.get("items") is Dictionary:
		for id: String in answer["items"]:
			if not items.has(id):
				bad.append("the server has %s, this client not" % id)
			elif String(((answer["items"] as Dictionary)[id] as Dictionary)["fields"]["display_name"]) != String(items[id]["fields"]["display_name"]):
				bad.append("%s is named otherwise on the server" % id)
	for id: String in ["hood_rp_field_kit", "hood_rp_satchel", "hood_rp_listen_box", "hood_rp_radio_relay"]:
		if not items.has(id) or not bool(items[id]["fields"]["illegal"]):
			bad.append("%s is not illegal" % id)
	return _done(bad, "%d items" % items.size())


func _check_menu() -> Dictionary:
	var view := _view()
	if view == null:
		return _done(["views/line_box.gd is not there"], "")
	var bad: Array = []
	var yours: PackedStringArray = view.call(&"home_lines", {"label": "Flat 1, A", "mine": true, "fuse": true, "live": true, "used": 120, "peak": 900, "line": "down"})
	if yours.size() != 3 or not yours[1].contains("120") or not yours[1].contains("900") or yours[2] != str(hood.t("Internet line: down.")):
		bad.append("your own home says %s" % [yours])
	var other: PackedStringArray = view.call(&"home_lines", {"label": "Flat 2, B", "mine": false, "used": 5000, "line": "up"})
	if other != PackedStringArray(["Flat 2, B"]):
		bad.append("a stranger's home says %s" % [other])
	view.call(&"_on_menu", {"box": "x", "label": "Power box, floor 1, The Square", "kind": "home", "lamp": "out", "open": true, "lock": true,
		"mine_lock": false, "out": true, "notes": ["No power in this box."], "inside": ["Rows of posts with tags, a cable bundle."],
		"homes": [{"label": "Flat 1, A", "mine": true, "fuse": false, "line": "none"}, {"label": "Flat 2, B", "mine": false}],
		"actions": [{"id": "find", "label": "FIND A LINE"}, {"id": "listen", "label": "LISTEN"}, {"id": "borrow", "label": "BORROW LINE"},
			{"id": "cut", "label": "CUT LINE"}, {"id": "close", "label": "CLOSE THE BOX"}],
		"places": [{"pid": "a", "label": "A", "found": true, "job": false}, {"pid": "b", "label": "B", "found": false, "job": true}], "cut": true})
	await get_tree().process_frame
	await get_tree().process_frame
	bad.append_array(_on_screen("the menu at a power box"))
	view.set(&"_menu", {})
	view.set(&"_face", "")
	hood.ui.close(WINDOW)
	return _done(bad, "your home with its power, a stranger's by name only")


func _check_window() -> Dictionary:
	var view := _view()
	if view == null:
		return _done(["views/line_box.gd is not there"], "")
	var bad: Array = []
	view.call(&"_on_puzzle", {"kind": "screws", "act": "open", "box": "x", "screws": 4, "misses": 3})
	await get_tree().process_frame
	await get_tree().process_frame
	bad.append_array(_on_screen("the screws puzzle"))
	var track: Variant = view.get(&"_track")
	if not track is Control or not (track as Control).is_visible_in_tree():
		bad.append("no track for the screws")
	view.set(&"_puzzle", {})   # no stop is sent for a made-up puzzle
	view.set(&"_play", {})
	view.call(&"_on_satchel", {"on": true, "has": true, "down": 0, "wiped": "", "lines": [{"box": "x", "pid": "p", "label": "A flat",
		"where": "Power box", "left": 90, "relay": true, "device": true}], "chart": [{"label": "A flat", "cells": [-1, 0, 1, 2, 3]}],
		"block_minutes": 10, "log": [{"t": "21:14", "p": "A flat", "w": "listened"}], "borrow": {}, "job": {}, "jobs": [], "cut": true, "now": "21:15"})
	view.set(&"_tab", "chart")
	view.call(&"_draw")
	await get_tree().process_frame
	await get_tree().process_frame
	bad.append_array(_on_screen("the Satchel's chart"))
	view.set(&"_tab", "start")
	view.set(&"_face", "")
	hood.ui.close(WINDOW)
	return _done(bad, "a puzzle and the Satchel")


func _on_screen(what: String) -> Array:
	var w = UIManager.find_window(WINDOW)
	if w == null or not w.is_open:
		return ["%s: the window is not open" % what]
	var control := w as Control
	if control == null:
		return []
	var screen := control.get_viewport_rect()
	if control.size.x < 40.0 or control.size.y < 40.0:
		return ["%s: the window has the size %s" % [what, control.size]]
	if not screen.encloses(control.get_global_rect()):
		return ["%s: the window is off the screen: %s" % [what, control.get_global_rect()]]
	return []


func _check_hud() -> Dictionary:
	var part := _part()
	if part == null:
		return _done(["parts/line_box.gd is not there"], "")
	var held := {}
	for field: StringName in HUD_FIELDS:
		held[field] = part.get(field)
	var root: Control = part.call(&"_make_hud")
	var layer := CanvasLayer.new()
	layer.add_child(root)
	get_tree().root.add_child(layer)
	part.call(&"_on_step", {"on": true, "seconds": 40.0, "done": 0.5, "label": "Opening the power box", "stop": "walk off to stop"})
	part.call(&"_on_watch", {"on": true, "near": 2, "closest": 12, "partner": false})
	await get_tree().process_frame
	await get_tree().process_frame
	var bad: Array = []
	var screen := root.get_viewport_rect()
	for name_of: String in ["_label", "_back", "_fill", "_watch_label"]:
		var control: Control = part.get(StringName(name_of))
		if not control.is_visible_in_tree():
			bad.append("%s is not visible" % name_of)
		elif control.size.x < 4.0 or control.size.y < 4.0:
			bad.append("%s has the size %s" % [name_of, control.size])
		elif not screen.encloses(control.get_global_rect()):
			bad.append("%s is off the screen: %s" % [name_of, control.get_global_rect()])
	var back: Control = part.get(&"_back")
	var fill: Control = part.get(&"_fill")
	if fill.size.x < back.size.x * 0.4 or fill.size.x > back.size.x * 0.65:
		bad.append("half way shows %.0f of %.0f" % [fill.size.x, back.size.x])
	part.call(&"_on_step", {"on": false})
	part.call(&"_on_watch", {"on": false})
	if root.visible:
		bad.append("it stays on the screen")
	layer.queue_free()
	for field: StringName in HUD_FIELDS:
		part.set(field, held[field])
	part.call(&"_show")
	return _done(bad, "a stage half done, two people near")


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
