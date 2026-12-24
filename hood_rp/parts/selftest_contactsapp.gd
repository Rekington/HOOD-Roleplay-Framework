extends Node
## Tester checks for Contacts and Texts on the phone kit and the gang directory (J55: views/contacts.gd, views/texts.gd,
## server modules/gangs.gd), run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/contacts.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The screens are drawn from made-up server answers with the longest names and texts the server allows, and nothing on
## them is tapped; what the two views held is put back after. The only thing sent that is kept on the server is our own
## directory switch, which contactsapp_switch puts back.
##
## Checks (CHECKS, normal mode, in game with RP on):
##   contactsapp_home       the rows and their ids; a citizen has My police record and the gang directory, a police phone has
##                          neither, nor the gang and KASTEL rows; the quick search lists each row once, under its old id.
##   contactsapp_screens    every Contacts screen: a header, rows that fit the screen, no cut text, nothing under 14 px; the
##                          game's Back goes one screen back at a time.
##   contactsapp_texts      the inbox, a conversation with 280 letters without a space, New text, Save contact and My phone;
##                          the box shows the end of a full draft and stays above the bottom bar; no My phone in the inbox.
##   contactsapp_directory  gang_selftest: the server's checks on scratch gangs (off until the boss turns it on, name and
##                          number only, no police, each player's switch, private again, a new phone, a handover, a restart).
##   contactsapp_switch     gang_directory for real: off gives no gangs, on again gives the list, rows with name and number
##                          only.

const CHECKS := ["contactsapp_home", "contactsapp_screens", "contactsapp_texts", "contactsapp_directory", "contactsapp_switch"]
const SERVER_CHECKS := ["directory_off_first", "directory_boss_only", "directory_name_and_number", "directory_no_police",
	"directory_own_switch", "directory_restart", "directory_private", "directory_new_phone", "directory_handover",
	"gang_invite_blind", "gang_counts_after_a_day", "gang_stash_right", "gang_boss_away", "gang_lead_taken"]
const SELFTEST_ARG := "--hood-rp-selftest="
const CONTACTS := "hood_rp_contacts"
const TEXTS := "hood_rp_texts"
const SCREEN := Vector2(320, 426)
const ANSWER_WAIT := 6.0
const NAME24 := "WWWWWWWWWWWWWWWWWWWWWWWW"
const NAME20 := "Maximilian von Westf"
const NUMBER := "555-0142"
## What the two views hold that the checks overwrite.
const CONTACTS_STATE := [&"_gang", &"_people", &"_recent", &"_recent_asked", &"_recent_reason", &"_friends", &"_kastel",
	&"_firmware", &"_directory", &"_file", &"_file_from", &"_member", &"_peer", &"_rank", &"_naming", &"_nick_for",
	&"_gang_draft", &"_friend_step", &"_friend_number", &"_draft"]
const TEXTS_STATE := [&"_threads", &"_thread", &"_contacts", &"_phone", &"_draft", &"_snap_armed", &"_status"]

var hood
var net: Node
var _on := false
var _directories: Array = []   # every gang_directory
var _results: Array = []       # every gang_selftest_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("gang_directory", func(d: Variant) -> void:
		if d is Dictionary:
			_directories.append(d))
	net.on("gang_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	match check:
		"contactsapp_directory":
			return await _check_directory()
		"contactsapp_switch":
			return await _check_switch()
	if _phone() == null or _layout() == null or _contacts() == null or _texts() == null:
		return _fail("no phone window, or views/phone_layout.gd, contacts.gd or texts.gd is not running")
	if check == "contactsapp_home":
		return await _check_home()
	var was_open := bool(_phone().get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(_phone().get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var view := _contacts() if check == "contactsapp_screens" else _texts()
	var held := {}
	for key: StringName in (CONTACTS_STATE if check == "contactsapp_screens" else TEXTS_STATE):
		var value: Variant = view.get(key)
		held[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	var result: Dictionary
	if check == "contactsapp_screens":
		result = await _check_screens()
	else:
		result = await _check_texts()
	for key: StringName in held:
		view.set(key, held[key])
	view.set(&"_mode", "home" if check == "contactsapp_screens" else "inbox")
	view.call(&"_refresh")
	_layout().call(&"clear_came_from")
	_phone().call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return result


# ------------------------------------------------------------------ checks

func _check_home() -> Dictionary:
	var contacts := _contacts()
	var layout := _layout()
	var was := bool(layout.get(&"_police_phone"))
	var bad: Array[String] = []
	layout.call(&"set_police_phone", false)
	await _frames(3)
	var citizen := _ids(contacts.call(&"_home_entries"))
	layout.call(&"set_police_phone", true)
	await _frames(3)
	var police := _ids(contacts.call(&"_home_entries"))
	var police_found := _ids(contacts.call(&"_search_rows"))
	layout.call(&"set_police_phone", was)
	await _frames(3)
	for id: String in ["recent", "friends", "gang", "kastel", "firmware"]:
		if not citizen.has(id):
			bad.append("a citizen's Contacts misses %s" % id)
	if net.feature_on("gangs") and not citizen.has("directory"):
		bad.append("a citizen's Contacts misses the gang directory")
	if bool(layout.call(&"app_ready", "hood_rp_police")) and not citizen.has("police"):
		bad.append("a citizen has no way to the Police app (tickets, record, joining)")
	var quests := bool(net.feature_on("questlines"))   # then the firmware goes from a police phone (parts/selftest_questlines.gd)
	if citizen.has("guide") != quests:
		bad.append("The Guide's row shows %s with questlines %s" % [citizen.has("guide"), quests])
	if police.has("firmware") == quests:
		bad.append("a police phone's firmware row shows %s with questlines %s" % [police.has("firmware"), quests])
	for id: String in ["kastel", "guide", "gang", "directory", "police"]:
		if police.has(id):
			bad.append("a police phone's Contacts shows %s" % id)
	for id: String in ["contacts_kastel", "contacts_guide", "contacts_gang", "contacts_directory"]:
		if police_found.has(id):
			bad.append("a police phone's search lists %s" % id)
	var search: Object = _meta(&"hood_rp_phone_search")
	if search == null:
		bad.append("no quick search")
	else:
		var found := _ids(search.call(&"destinations", _phone()))
		for id: String in _ids(contacts.call(&"_search_rows")):
			if found.count(id) != 1 and bool(layout.call(&"can_open", _phone(), CONTACTS)):
				bad.append("the search lists %s %d times" % [id, found.count(id)])
	return _done(bad, "rows: %s" % ", ".join(PackedStringArray(citizen)), {"citizen": citizen, "police": police})


## Longest of everything: the server's limits are 24 for names, 20 for nicknames and 16 for ranks.
func _fill_contacts(view: Object) -> void:
	var members: Array = []
	for i in 12:
		members.append({"key": "m%d" % i, "name": NAME20 if i % 2 == 0 else "Ace", "rank": "r1", "rank_name": "WWWWWWWWWWWWWWWW",
			"level": mini(i, 2), "online": i % 3 == 0, "me": i == 0, "kick": i > 0, "promote": i > 1, "demote": i == 1, "nick": true})
	view.set(&"_gang", {"gang": {"id": "gtest", "name": NAME24, "size": 12, "max": 0, "traitor_left": 520000, "public": true},
		"nick": NAME20, "nick_auto": true, "key": "m0", "rank": "leader", "rank_name": "WWWWWWWWWWWWWWWW", "level": 0,
		"leader_name": "WWWWWWWWWWWWWWWW", "can": {"invite": true, "kick": true, "promote": true, "ranks": true, "radio": true,
		"directory": true}, "leader": {"name": "Boss", "people": [NAME20]}, "ranks_max": 5, "members": members, "invite": {},
		"marked_left": 604800, "price": 5000, "police": false, "ranks": [
			{"id": "r1", "name": "Consigliere", "level": 1, "invite": true, "kick": true, "promote": true, "machines": true, "size": 1, "people": [NAME20]},
			{"id": "r2", "name": "WWWWWWWWWWWWWWWW", "level": 2, "invite": false, "kick": false, "promote": false, "size": 0, "people": []}]})
	view.set(&"_people", [{"peer": 991, "name": NAME24 + " " + NAME24, "known": true, "gang": ""},
		{"peer": 992, "name": "???", "known": false, "gang": ""}])
	var recent: Array = []
	for i in 10:
		recent.append({"kind": "call" if i % 2 == 0 else "text", "dir": "out" if i % 3 == 0 else "in", "with": NUMBER, "gang": "",
			"name": NAME24 if i % 2 == 0 else NUMBER, "saved": i % 2 == 0, "code": "missed" if i == 2 else "", "at": 1, "gt": 999999})
	view.set(&"_recent", recent)
	view.set(&"_recent_asked", true)
	view.set(&"_recent_reason", "")
	view.set(&"_friends", [{"number": NUMBER, "name": NAME24, "out": false}, {"number": "555-0143", "name": "Ann", "out": true}])
	view.set(&"_directory", {"ok": true, "on": true, "reason": "", "gangs": [{"name": NAME24, "number": NUMBER},
		{"name": "The Docks", "number": "555-0144"}]})
	view.set(&"_firmware", {"text": "Forty two phones on the lines tonight. The city is wide awake.", "count": 42})
	view.set(&"_kastel", {"ok": true, "owner": true, "unread": 0, "msgs": [{"mine": false, "body": _long_text(), "gt": 999999},
		{"mine": true, "body": "Yes.", "gt": 999999}], "options": [{"id": "x", "label": "Tell me how the whole of this city works, please"}],
		"topics": [{"id": "g", "label": "Getting around", "asks": [{"id": "q", "label": "How do I lock the door of my own car?"}]}],
		"settings": [{"id": "s", "label": "Stop calling me"}],
		"goal": {"label": "Deliver a case with the courier job in Midtown", "n": 1, "of": 3, "pay": 250}})


func _check_screens() -> Dictionary:
	var view := _contacts()
	var layout := _layout()
	var phone := _phone()
	var bad: Array[String] = []
	var walked: Array = []
	layout.call(&"clear_came_from")
	layout.call(&"open_app", phone, CONTACTS)
	# the first page is a thin strip until the phone has laid it out; one that stays thin still fails below
	await _until(func() -> bool:
		var entry := _entry(view)
		return not entry.is_empty() and (entry["list"] as Control).size.x > 100.0)
	await _frames(6)
	_fill_contacts(view)
	# [mode to open, what to set before it, the modes Back goes through from there]
	var walks := [["home", {}, []], ["recent", {}, ["home"]], ["friends", {}, ["home"]],
		["friend_add", {&"_friend_step": "number", &"_file": {}, &"_draft": ""}, ["friends", "home"]],
		["number", {&"_file": {"with": NUMBER, "name": NAME24, "saved": true}, &"_file_from": "directory"}, ["directory", "home"]],
		["friend_add", {&"_friend_step": "name", &"_friend_number": NUMBER, &"_draft": NAME24,
			&"_file": {"with": NUMBER, "name": NAME24, "saved": true}, &"_file_from": "friends"}, ["number", "friends", "home"]],
		["kastel", {}, ["home"]], ["firmware", {}, ["home"]], ["directory", {}, ["home"]], ["dial", {&"_draft": NUMBER}, ["home"]],
		["gang", {}, ["home"]], ["gang_member", {&"_member": "m1"}, ["gang_members", "gang", "home"]],
		["gang_rank", {&"_rank": "r2"}, ["gang_ranks", "gang", "home"]], ["gang_rank", {&"_rank": "leader"}, ["gang_ranks"]],
		["rank_name", {&"_naming": "", &"_draft": "WWWWWWWWWWWWWWWW"}, ["gang_ranks"]],
		["nick", {&"_nick_for": "create", &"_gang_draft": NAME24, &"_draft": NAME20}, ["gang_create"]],
		["nick", {&"_nick_for": "m1", &"_member": "m1"}, ["gang_member"]],
		["player", {&"_peer": 991}, ["players", "gang", "home"]], ["player", {&"_peer": 992}, ["players"]]]
	for walk: Array in walks:
		if not net.feature_on("gangs") and (String(walk[0]) in ["gang", "gang_member", "gang_rank", "rank_name", "nick", "player",
				"directory"] or (walk[2] as Array).has("directory")):
			continue
		_fill_contacts(view)   # a server answer may have come in between
		for key: StringName in walk[1]:
			view.set(key, (walk[1] as Dictionary)[key])
		view.call(&"_go", walk[0])
		await _frames(5)
		await _laid_out(view)
		_look(view, String(walk[0]), bad, walked)
		for want: String in walk[2]:
			phone.call(&"_back_step")
			await _frames(4)
			await _laid_out(view)
			_look(view, want, bad, walked)
	view.call(&"_go", "kastel")
	view.call(&"_kastel_open_menu", "ask:g")
	await _frames(4)
	await _laid_out(view)
	_look(view, "kastel", bad, walked)
	for menu: String in ["ask", ""]:
		phone.call(&"_back_step")
		await _frames(3)
		if String(view.get(&"_kastel_menu")) != menu:
			bad.append("Back from a question shows '%s', want '%s'" % [view.get(&"_kastel_menu"), menu])
	view.call(&"_go", "home")
	await _frames(2)
	phone.call(&"_back_step")
	await _frames(4)
	if StringName(phone.get(&"_page")) == StringName("mod:" + CONTACTS):
		bad.append("Back on the first screen did not leave the app")
	return _done(bad, "%d screens whole, Back goes one at a time" % walked.size(), {"walked": walked})


func _check_texts() -> Dictionary:
	if not net.feature_on("messages"):
		return _skip("messages is off")
	var view := _texts()
	var bad: Array[String] = []
	var walked: Array = []
	view.call(&"open_inbox")
	await _frames(6)
	var msgs: Array = [{"id": 1, "mine": false, "body": "W".repeat(280), "at": 1, "gt": 999999},
		{"id": 2, "mine": true, "body": _long_text(), "at": 1, "gt": 999999}, {"id": 3, "mine": false, "body": "Ok", "at": 1, "gt": 999999}]
	view.set(&"_threads", [{"with": NUMBER, "name": NAME24, "unread": 12, "last": msgs[0]},
		{"with": "555-0143", "name": "555-0143", "unread": 0, "last": msgs[1], "out": true}])
	view.set(&"_contacts", [{"number": NUMBER, "name": NAME24, "out": false}, {"number": "555-0143", "name": "Ann", "out": true}])
	for step: Array in [["inbox", {}], ["new", {&"_draft": ""}],
			["thread", {&"_thread": {"with": NUMBER, "name": NAME24, "saved": true, "msgs": msgs}, &"_draft": _long_text()}],
			["save", {&"_draft": NAME24}],
			["phone", {&"_phone": {"in_hand": NUMBER, "own": "555-0199", "mine": true, "feature": true, "price": 250,
				"own_state": "lost"}, &"_draft": ""}],
			["phone", {&"_phone": {"in_hand": "", "own": "###", "mine": false, "owner_name": NAME24, "feature": true, "price": 250,
				"own_state": "snapped"}}]]:
		for key: StringName in step[1]:
			view.set(key, (step[1] as Dictionary)[key])
		view.set(&"_mode", step[0])
		view.set(&"_status", "")
		view.call(&"_refresh")
		await _frames(6)
		_look(view, String(step[0]), bad, walked)
		var entry := _entry(view)
		if entry.is_empty():
			continue
		var compose := entry["compose"] as Control
		if compose.is_visible_in_tree() != (String(step[0]) in ["new", "thread", "save"]):
			bad.append("'%s': the text box is %s" % [step[0], "shown" if compose.visible else "missing"])
		if not compose.is_visible_in_tree():
			continue
		for part: String in ["box", "send", "shown"]:
			var c := entry[part] as Control
			if c.size.x < 40.0 or c.size.y < 16.0 or not Rect2(Vector2.ZERO, Vector2(SCREEN.x, _bar_top())).grow(0.5).encloses(c.get_global_rect()):
				bad.append("'%s': the %s is at %s" % [step[0], part, c.get_global_rect()])
		if String(step[0]) == "thread":
			var shown := (entry["shown"] as Label)
			if not shown.text.strip_edges().trim_suffix("|").strip_edges().ends_with(_long_text().right(12).strip_edges()):
				bad.append("a full draft doesn't show its end")
			if shown.get_line_count() > 5:
				bad.append("a full draft takes %d lines" % shown.get_line_count())
			if (entry["scroll"] as Control).size.y < 80.0:
				bad.append("a full draft leaves %d px for the conversation" % int((entry["scroll"] as Control).size.y))
	if (view.call(&"inbox_rows") as Array).has(hood.t("My phone")):
		bad.append("My phone is still in the inbox")
	return _done(bad, "the inbox, a conversation, New text, Save contact and My phone are whole", {"walked": walked})


func _check_directory() -> Dictionary:
	if not net.feature_on("gangs"):
		return _skip("gangs is off")
	_results.clear()
	net.request("gang_selftest", {})
	if not await _until(func() -> bool: return not _results.is_empty()):
		return _fail("no gang_selftest_result (old server?)")
	var res: Dictionary = _results[-1]
	var names: Array = []
	var bad: Array[String] = []
	for row: Variant in res.get("results", []):
		if row is Dictionary:
			names.append(String((row as Dictionary).get("name", "")))
			if not bool((row as Dictionary).get("ok", false)):
				bad.append("%s: %s" % [row.get("name"), row.get("detail")])
	for want: String in SERVER_CHECKS:
		if not names.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "all pass: %s" % ", ".join(PackedStringArray(names)), res)


func _check_switch() -> Dictionary:
	if not net.feature_on("gangs"):
		return _skip("gangs is off")
	var first := await _ask({})
	if not bool(first.get("ok", false)):
		return _skip("no directory for us: %s" % first.get("reason", "no answer"))
	var was := bool(first.get("on", false))
	var bad: Array[String] = []
	var off := await _ask({"on": false})
	if bool(off.get("on", true)) or not (off.get("gangs", [1]) as Array).is_empty():
		bad.append("switched off, it still sends %s" % str(off))
	var on := await _ask({"on": true})
	if not bool(on.get("on", false)) or not on.get("gangs") is Array:
		bad.append("switched on, it sends %s" % str(on))
	for row: Variant in on.get("gangs", []):
		var keys: Array = (row as Dictionary).keys() if row is Dictionary else []
		keys.sort()
		if keys != ["name", "number"]:
			bad.append("an entry carries %s" % str(keys))
	await _ask({"on": was})
	return _done(bad, "off sends nothing, on sends %d public gangs" % (on.get("gangs", []) as Array).size(), {"was": was})


# ------------------------------------------------------------------ helpers

## A server answer fills the list again, and its new rows have no width until the end of that frame. Waits for that, at
## most half a second: rows that stay thin still fail in _look.
func _laid_out(view: Object) -> void:
	for i in 30:
		var thin := false
		var entry := _entry(view)
		for child: Node in ((entry["list"] as Node).get_children() if not entry.is_empty() else []):
			if child is Control and (child as Control).is_visible_in_tree() and (child as Control).size.x < 40.0:
				thin = true
		if not thin:
			return
		await get_tree().process_frame


## The screen that shows: is it the one, does it have a header and rows, is every text whole and big enough?
func _look(view: Object, want: String, bad: Array[String], walked: Array) -> void:
	var mode := String(view.get(&"_mode"))
	walked.append(mode)
	if mode != want:
		bad.append("'%s' shows, want '%s'" % [mode, want])
	var entry := _entry(view)
	if entry.is_empty():
		bad.append("'%s': the page is not on the screen" % want)
		return
	var head := entry["head"] as Control
	var title := head.get_node_or_null(^"Pad/Title") as Label
	if not head.is_visible_in_tree() or title == null or title.text == "":
		bad.append("'%s' has no header" % want)
	var rows := 0
	for child: Node in (entry["list"] as Node).get_children():
		if not child is Control or child.is_queued_for_deletion() or not (child as Control).is_visible_in_tree():
			continue
		rows += 1
		var c := child as Control
		var rect := c.get_global_rect()
		if rect.size.x < 20.0 or rect.size.y < 14.0 or rect.position.x < -0.5 or rect.end.x > SCREEN.x + 0.5:
			bad.append("'%s': %s is at %s" % [want, c.name, rect])
		for btn: Node in ([c] if c is Button else c.find_children("*", "Button", true, false)):
			if (btn as Control).size.x < 40.0 or (btn as Control).size.y < 30.0:
				bad.append("'%s': a button is only %s" % [want, (btn as Control).size])
		for l: Node in ([c] if c is Label else c.find_children("*", "Label", true, false)):
			_whole(l as Label, c, want, bad)
	if rows == 0:
		bad.append("'%s' is empty" % want)


func _whole(l: Label, row: Control, want: String, bad: Array[String]) -> void:
	if l.text == "":
		return
	if l.get_theme_font_size(&"font_size") < 14:
		bad.append("'%s': '%s' is smaller than 14 px" % [want, l.text.left(24)])
	var rect := l.get_global_rect()
	var around := row.get_global_rect().grow(0.75)
	if l.get_line_count() > l.get_visible_line_count() or not around.encloses(rect):
		bad.append("'%s': '%s' is cut (%d of %d lines, %s in %s)" % [want, l.text.left(24), l.get_visible_line_count(),
			l.get_line_count(), rect, around])


## The built page of a view that is on the screen now.
func _entry(view: Object) -> Dictionary:
	for entry: Dictionary in view.get(&"_pages"):
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return entry
	return {}


## Where the bottom bar starts (views/phone_frame.gd).
func _bar_top() -> float:
	var frame: Object = _meta(&"hood_rp_phone_frame")
	var e: Dictionary = frame.call(&"entry_of", _phone()) if frame != null else {}
	return (e["home"] as Control).get_global_rect().position.y if e.has("home") else SCREEN.y


## 280 characters, the most a text may have, with one very long word in it.
func _long_text() -> String:
	var text := "Meet me behind the hardware store in Midtown at nine and bring the " + "Q".repeat(40) + " "
	while text.length() < 280:
		text += "and do not be late this time "
	return text.left(276) + " end"


func _ask(data: Dictionary) -> Dictionary:
	await _wait(0.5)   # the server's gap between two requests
	var n := _directories.size()
	net.request("gang_directory", data)
	await _until(func() -> bool: return _directories.size() > n)
	return _directories[-1] if _directories.size() > n else {}


func _until(done: Callable) -> bool:
	var left := ANSWER_WAIT
	while left > 0.0:
		if bool(done.call()):
			return true
		await _wait(0.1)
		left -= 0.1
	return bool(done.call())


func _ids(rows: Array) -> Array:
	return rows.map(func(r: Dictionary) -> String: return String(r["id"]))


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _phone() -> Object:
	return UIManager.find_window(&"phone") if UIManager != null else null


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _layout() -> Object:
	return _meta(&"hood_rp_phone")


func _contacts() -> Object:
	return _meta(&"hood_rp_contacts")


func _texts() -> Object:
	return _meta(&"hood_rp_texts")


func _done(bad: Array[String], detail: String, data: Variant = {}) -> Dictionary:
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad.slice(0, 12))), data)
	return _pass(detail, data)


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
