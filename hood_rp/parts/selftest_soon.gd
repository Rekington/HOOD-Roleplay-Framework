extends Node
## Tester check for the Coming soon app (J55: views/phone_layout.gd, roadmap.gd), run by parts/selftest.gd. All rights reserved (private test build, see LICENSE).,
## Copyright (c) 2026 Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
##
## Checks (CHECKS, normal mode, in game with RP on):
##   soon_walk   every entry is in a category; the categories, every category and every entry's page open, each with its
##               header, and everything on them has a size and is inside the phone's width with no text cut; the game's
##               Back goes one screen back at a time and then home; quick search lists the categories; a police phone has
##               no gang category and lists no illegal entry. No title is longer than 40 characters. The phone is put
##               back after. (That nothing listed is live, and that the bot can read the list, is checked offline by
##               discord_bot/hood_bot/modules/maintenance/comingsoon_selftest.py.)
##   soon_long   a worst case long title and state on the kit's row stay inside the screen.

const CHECKS := ["soon_walk", "soon_long"]
const SELFTEST_ARG := "--hood-rp-selftest="
const APP := "hood_rp_soon"
const WIDTH := 320.0

var hood
var net: Node
var _on := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if check == "soon_long":
		return await _check_long()
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	var layout := _meta(&"hood_rp_phone")
	if phone == null or layout == null or not layout.has_method(&"open_soon"):
		return _fail("no phone window, or views/phone_layout.gd has no open_soon")
	if not bool(layout.call(&"can_open", phone, APP)):
		return _skip("Coming soon is locked now (police on duty)")
	var was_open := bool(phone.get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(phone.get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var result := await _check_walk(phone, layout)
	if not was_open:
		UIManager.close(&"phone")
	return result


func _check_walk(phone: Object, layout: Object) -> Dictionary:
	var bad: Array[String] = []
	var was_police := bool(layout.get(&"_police_phone"))
	layout.call(&"set_police_phone", false)
	layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	await _frames(3)
	layout.call(&"open_app", phone, APP)
	await _frames(6)
	var groups: Array = layout.call(&"soon_groups")
	var entries := 0
	for g: Dictionary in groups:
		entries += (g["entries"] as Array).size()
		for e: Dictionary in g["entries"]:
			if String(e["title"]).length() > 40:
				bad.append("the title '%s' is longer than 40 characters" % e["title"])
	if entries != (layout.call(&"_soon_entries") as Array).size():
		bad.append("an entry is in no category")
	_look(layout, "", bad)
	var last := ""
	for g: Dictionary in groups:
		var id := String(g["id"])
		layout.call(&"open_soon", id)
		await _frames(4)
		_look(layout, id, bad)
		for e: Dictionary in g["entries"]:
			layout.call(&"open_soon", id, String(e["title"]))
			await _frames(4)
			last = id + "/" + String(e["title"])
			_look(layout, last, bad)
	for want: String in [last.get_slice("/", 0), ""]:
		phone.call(&"_back_step")
		await _frames(4)
		_look(layout, want, bad)
	if not _in_app(layout):
		bad.append("Back left the app before its first screen")
	phone.call(&"_back_step")
	await _frames(4)
	if _in_app(layout):
		bad.append("Back on the first screen did not leave the app")
	var search := _meta(&"hood_rp_phone_search")
	if search != null:
		var ids: Array = (search.call(&"destinations", phone) as Array).map(func(r: Dictionary) -> String: return String(r["id"]))
		for g: Dictionary in groups:
			if not ids.has("soon_" + String(g["id"])):
				bad.append("quick search doesn't list '%s'" % g["title"])
	layout.call(&"set_police_phone", true)
	await _frames(4)
	var police: Array = layout.call(&"soon_groups")
	for g: Dictionary in police:
		if String(g["id"]) == "gangs":
			bad.append("a police phone shows the gang category")
		for e: Dictionary in g["entries"]:
			if not bool(e.get("police", true)):
				bad.append("a police phone lists '%s'" % e["title"])
	layout.call(&"set_police_phone", was_police)
	phone.call(&"show_page", &"menu")
	await _frames(4)
	return _done(bad, "%d categories and %d entries open and fit; Back goes one at a time" % [groups.size(), entries],
		{"categories": groups.size(), "entries": entries, "police_categories": police.size()})


## The screen that shows: is it the one, with a header and rows that fit?
func _look(layout: Object, want: String, bad: Array[String]) -> void:
	var page := String(layout.call(&"soon_page"))
	if page != want:
		bad.append("page '%s' shows, want '%s'" % [page, want])
	var screen := _screen(layout)
	if screen.is_empty():
		bad.append("'%s': no Coming soon page shows" % want)
		return
	var title := (screen["head"] as Node).get_node_or_null(^"Pad/Title") as Label
	if title == null or title.text == "" or not title.is_visible_in_tree() or title.size.y < 10.0:
		bad.append("'%s' has no header" % want)
	var rows := 0
	for child: Node in (screen["list"] as Node).get_children():
		var c := child as Control
		if c == null or c.is_queued_for_deletion():
			continue
		rows += 1
		if not c.is_visible_in_tree() or c.size.x < 100.0 or c.size.y < 10.0 or c.get_global_rect().end.x > WIDTH + 0.5:
			bad.append("'%s': %s is %s at %s" % [want, c.name, c.size, c.global_position])
		_whole(c, want, bad)
	if rows == 0:
		bad.append("'%s' is empty" % want)


## No text in this row is cut or runs off it.
func _whole(row: Control, where: String, bad: Array[String]) -> void:
	var labels: Array = row.find_children("*", "Label", true, false)
	if row is Label:
		labels.append(row)
	for l: Label in labels:
		if l.get_line_count() > l.get_visible_line_count() or l.get_global_rect().end.x > WIDTH + 0.5 \
				or l.get_global_rect().end.y > row.get_global_rect().end.y + 0.5:
			bad.append("'%s': '%s' is cut" % [where, l.text])


func _check_long() -> Dictionary:
	var kit: GDScript = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("views/phone_row.gd"))
	var layer := CanvasLayer.new()
	var holder := VBoxContainer.new()
	holder.position = Vector2(-2000, 0)
	holder.custom_minimum_size = Vector2(float(kit.CONTENT_W), 0)
	layer.add_child(holder)
	add_child(layer)
	holder.add_child(kit.row("A very long name for something that is still to come in the city one day", "In development",
		Color.WHITE, func() -> void: pass))
	await _frames(4)
	var row := holder.get_child(0) as Control
	var bad: Array[String] = []
	if row.size.x > float(kit.CONTENT_W) + 0.5:
		bad.append("the row is %s px wide" % row.size.x)
	for l: Label in row.find_children("*", "Label", true, false):
		if l.get_line_count() > l.get_visible_line_count() or not row.get_global_rect().grow(0.5).encloses(l.get_global_rect()):
			bad.append("'%s' is cut" % l.text)
	layer.queue_free()
	return _done(bad, "a long name and state fit", {"size": str(row.size)})


# ------------------------------------------------------------------ helpers

## The Coming soon page that is on the screen now ({} when none is).
func _screen(layout: Object) -> Dictionary:
	for entry: Dictionary in layout.get(&"_soon_pages"):
		if is_instance_valid(entry["list"]) and (entry["list"] as Control).is_visible_in_tree():
			return entry
	return {}


func _in_app(layout: Object) -> bool:
	return not _screen(layout).is_empty()


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _done(bad: Array[String], good: String, data: Dictionary) -> Dictionary:
	return _pass(good, data) if bad.is_empty() else _fail("; ".join(bad), data)


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
