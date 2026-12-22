extends Node
## Tester checks for the talk window's reply list (parts/talk_menu.gd), run by parts/selftest.gd. MIT License, Copyright
## (c) 2026 Rekington. Docs: docs/talk_menu.md.
##
## Inert for players: nothing runs until the tester asks. The window is the game's own, with made up replies and no NPC
## behind it, so nothing is sent; it is closed again afterwards.
##
##   talkmenu_rows     the pure rules: nothing dropped, groups only past four replies, one left in a group stays a plain reply.
##   talkmenu_window   0, 1, 5, 10, 20 and 50 replies, with a short and a long line: Leave is on the sheet, outside the
##                     list, can be clicked; every reply is in the list and the last can be scrolled into view; the
##                     wheel and a click on Leave reach it through the sheet.
##   talkmenu_groups   a click on a group shows its replies and its line, Back comes back to the same list, a reply added
##                     by the game stays.
##   talkmenu_trees    the real bank and Lucky 14 replies (from the server): at most four rows each, every reply in a row
##                     or a group, Leave under them.

const CHECKS := ["talkmenu_rows", "talkmenu_window", "talkmenu_groups", "talkmenu_trees"]
const SHORT := "Morning. What can I do for you?"
const LONG := "Before you can open that account I'll need to check the identification you've brought with you, then read you " \
	+ "what the bank will and won't hold, and after that you sign here, here and here. It takes a minute, no more."

var hood
var net: Node
var _menu: Node
var _made: Node


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	_menu = Engine.get_meta(&"hood_rp_talk_menu") if Engine.has_meta(&"hood_rp_talk_menu") else null
	if _menu == null:
		return _fail("parts/talk_menu.gd is not loaded")
	if check == "talkmenu_rows":
		return _rows()
	if check == "talkmenu_trees":
		return await _trees()
	_menu.set(&"_test", true)
	var window := _window()
	var out := _fail("no talk window") if window == null else \
		(await _many(window) if check == "talkmenu_window" else await _groups(window))
	if window != null and bool(window.get(&"is_open")):
		window.call(&"close")
	if _made != null:
		_made.queue_free()
		_made = null
	_menu.set(&"_test", false)
	return out


func _window() -> Control:
	var window: Control = UIManager.find_window(&"dialogue")
	if window == null:
		window = (load("res://scenes/ui/dialogue_window.tscn") as PackedScene).instantiate()
		_made = window
		get_tree().root.add_child(window)
	return window


func _options(count: int, leave := true) -> Array:
	var out: Array = []
	for i in count:
		out.append({"id": StringName("t%d" % i), "label": "REPLY NUMBER %d" % i})
	if leave:
		out.append({"id": &"leave", "label": "Leave"})
	return out


func _grouped() -> Array:
	var out: Array = [{"id": &"rob", "label": "[ROB 45%]"}]
	for i in 7:
		var o := {"id": StringName("t%d" % i), "label": "REPLY NUMBER %d" % i}
		if i >= 2:
			o["group"] = "FIRST" if i < 5 else "SECOND"
			o["group_line"] = "The first lot." if i < 5 else "The second lot."
		out.append(o)
	out.append({"id": &"leave", "label": "Leave"})
	return out


func _rows() -> Dictionary:
	var bad: Array[String] = []
	for count: int in [0, 1, 5, 6, 50]:
		var l: Dictionary = _menu.layout(_options(count), "")
		if (l["rows"] as Array).size() != count or (l["foot"] as Array).size() != 1:
			bad.append("%d replies became %d rows, %d under them" % [count, l["rows"].size(), l["foot"].size()])
	var g: Array = _ids(_menu.layout(_grouped(), "")["rows"])
	if g != ["rob", "t0", "t1", "rp_talk_group:FIRST", "rp_talk_group:SECOND"]:
		bad.append("groups: %s" % [g])
	if _ids(_menu.layout(_grouped(), "SECOND")["rows"]) != ["t5", "t6"]:
		bad.append("SECOND holds %s" % [_ids(_menu.layout(_grouped(), "SECOND")["rows"])])
	var few := _grouped().slice(0, 4)   # rob, two plain, one of FIRST: four, no group needed
	if _ids(_menu.layout(few, "")["rows"]) != _ids(few):
		bad.append("four replies were folded")
	var lone := _options(6) + [{"id": &"x", "label": "X", "group": "ALONE"}]
	if not _ids(_menu.layout(lone, "")["rows"]).has("x"):
		bad.append("a group of one was folded")
	var backs: Dictionary = _menu.layout([{"id": &"a_back", "label": "BACK"}, {"id": &"b_back", "label": "BACK"}] + _options(1), "")
	if _ids(backs["foot"]) != ["a_back", "leave"] or _ids(backs["rows"]) != ["b_back", "t0"]:
		bad.append("two Back replies: %s" % [backs])
	return _fail("; ".join(bad)) if not bad.is_empty() else _pass("0 to 50 replies, groups, one left, two Backs")


static func _ids(rows: Array) -> Array:
	return rows.map(func(o: Dictionary) -> String: return String(o["id"]))


func _present(window: Control, line: String, options: Array) -> void:
	window.call(&"present", {"speaker": "Teller", "speaker_context": "", "text": line, "options": options, "path": ^""})
	if not bool(window.get(&"is_open")):
		window.call(&"open")
	window.call(&"_finish_typing")
	await _wait()


func _wait() -> void:
	for i in 4:
		await get_tree().process_frame


func _list(window: Control) -> ScrollContainer:
	return (window.get(&"options_box") as Node).get_parent() as ScrollContainer


func _foot(window: Control) -> Array:
	var foot := _list(window).get_parent().get_node_or_null(^"RpTalkFoot") if _list(window) != null else null
	return foot.get_children() if foot != null else []


func _shown(window: Control) -> Array:
	return (window.get(&"options_box") as Node).get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())


## What is wrong with the sheet, "" when all is well.
func _wrong(window: Control, rows: int, under: int) -> String:
	if _list(window) == null:
		return "the patch is not live: no scrolling list"
	var sheet := Rect2(Vector2.ZERO, Vector2(window.get(&"sheet_pixel_size") as Vector2i))
	var foot := _foot(window)
	if foot.size() != under or _shown(window).size() != rows:
		return "%d rows and %d under them, expected %d and %d" % [_shown(window).size(), foot.size(), rows, under]
	for row: Control in foot:
		var r := row.get_global_rect()
		if not row.is_visible_in_tree() or r.size.x < 40.0 or r.size.y < 30.0 or not sheet.encloses(r):
			return "a row under the list is off the sheet: %s" % r
		if r.intersects(_list(window).get_global_rect()):
			return "the list covers the row under it: %s, %s" % [_list(window).get_global_rect(), r]
	if rows == 0:
		return ""
	if _list(window).size.y < 30.0:
		return "no room for one reply: %s" % _list(window).size
	_list(window).ensure_control_visible(_shown(window)[-1])
	return ""


func _many(window: Control) -> Dictionary:
	var seen: Array[String] = []
	for line: String in [SHORT, LONG]:
		for count: int in [0, 1, 5, 10, 20, 50]:
			await _present(window, line, _options(count))
			var why := _wrong(window, count, 1)
			await _wait()
			if why == "" and count > 0:
				var last: Rect2 = (_shown(window)[-1] as Control).get_global_rect()
				if not _list(window).get_global_rect().grow(1.0).encloses(last):
					why = "the last reply cannot be scrolled to: %s in %s" % [last, _list(window).get_global_rect()]
			if why != "":
				return _fail("%d replies, %s line: %s" % [count, "long" if line == LONG else "short", why])
			if count == 50:
				seen.append("%s line: %.1f rows" % ["long" if line == LONG else "short", (_list(window).size.y + 6.0) / 40.0])
	var view := window.get_node(^"%SheetView") as SubViewport
	_list(window).scroll_vertical = 0
	await _wait()
	_mouse(view, _list(window).get_global_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	await _wait()
	if _list(window).scroll_vertical <= 0:
		return _fail("the mouse wheel does not scroll the list")
	_mouse(view, (_foot(window)[-1] as Control).get_global_rect().get_center(), MOUSE_BUTTON_LEFT)
	await _wait()
	if bool(window.get(&"is_open")):
		return _fail("a click on Leave did not close the talk")
	return _pass("Leave on the sheet with 0 to 50 replies (%s); wheel and Leave work" % ", ".join(seen))


func _mouse(view: SubViewport, at: Vector2, button: MouseButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = at
		e.global_position = at
		e.factor = 1.0
		e.pressed = down
		view.push_input(e, true)


func _groups(window: Control) -> Dictionary:
	await _present(window, SHORT, _grouped())
	var why := _wrong(window, 5, 1)
	if why != "":
		return _fail("the list: " + why)
	window.call(&"_on_option", &"rp_talk_group:FIRST")
	window.call(&"_finish_typing")
	await _wait()
	why = _wrong(window, 3, 2)
	if why == "" and String((window.get(&"text_label") as Label).text) != "The first lot.":
		why = "the line is \"%s\"" % (window.get(&"text_label") as Label).text
	if why != "":
		return _fail("in a group: " + why)
	window.call(&"_on_option", &"rp_talk_back")
	await _wait()
	why = _wrong(window, 5, 1)
	if why != "":
		return _fail("after Back: " + why)
	await _present(window, SHORT, _options(2))   # a new sheet from the server starts at its own list
	why = _wrong(window, 2, 1)
	return _fail("a new talk: " + why) if why != "" else _pass("opened, read and left a group; the game's reply stayed")


func _trees() -> Dictionary:
	var bankers: Node = get_tree().root.find_child("Parts_selftest_bankers", true, false)
	if bankers == null:
		return _fail("no selftest_bankers piece")
	var said: Array[String] = []
	for kind: String in ["bank", "lucky14"]:
		var root: Array = (await bankers.tree(kind)).get("root", [])
		if root.is_empty():
			return _fail("no replies for %s from the server" % kind)
		var l: Dictionary = _menu.layout(root, "")
		if (l["rows"] as Array).size() > 4 or _ids(l["foot"]) != ["leave"]:
			return _fail("%s: %d rows, under them %s" % [kind, l["rows"].size(), _ids(l["foot"])])
		var reached := 1
		for o: Dictionary in l["rows"]:
			var id := String(o["id"])
			reached += (_menu.layout(root, id.trim_prefix("rp_talk_group:"))["rows"] as Array).size() \
				if id.begins_with("rp_talk_group:") else 1
		if reached != root.size():
			return _fail("%s: %d of %d replies can be reached" % [kind, reached, root.size()])
		said.append("%s %s" % [kind, (l["rows"] as Array).map(func(o: Dictionary) -> String: return String(o["label"]))])
	return _pass("; ".join(said))


static func _pass(detail: String) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": {}}


static func _fail(detail: String) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": {}}
