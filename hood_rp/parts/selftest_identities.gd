extends Node
## Tester checks for the citizens with a name and a home (J70; server modules/npc_identities.gd, docs/npc_identities.md),
## run by parts/selftest.gd. MIT, by Rekington. Same shape as parts/selftest_witnesses.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The server's checks use scratch data and change nothing, so they also run while `npc_identities` is off. The window
## checks draw the phone from made up answers, tap nothing, and put back what the two views held.
##
## Checks:
##   citizen_engine    npc_identities_selftest: names, the day, moving in, what they text back, the talk's replies,
##                     who_to_call, and that nothing runs while the switch is off.
##   citizen_city      the same answer's look at the citizens there are: whole rows, one name each, one body each, nobody
##                     in a player's flat.
##   citizen_homes     the list of homes and garages (server modules/city_homes.gd): a garage, The Crib, a shop and a flat
##                     that can be leased are never a resident's; a flat that is leasable later: they move out and keep
##                     their name.
##   citizen_contacts  Your Friends has one Citizens row, it opens their list, a citizen's file has Text and no Call, and
##                     Back goes one screen at a time.
##   citizen_thread    a citizen's thread has its questions as buttons, whole and on the screen; another thread has none.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["citizen_engine", "citizen_city", "citizen_homes", "citizen_contacts", "citizen_thread", "citizen_services"]
const ENGINE_CHECKS := ["names", "day", "moving_in", "replies", "talk", "who_to_call", "switch", "regard", "own_door", "trip", "hospital"]
const CITY_CHECK := "city"
const HOMES_CHECKS := ["homes_list", "moving_out"]   # the first is run by modules/city_homes.gd
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 6.0
const GAP := 3.2   # the server answers one ask per 3 s
const SCREEN_W := 320.0
const CITIZEN := "555-0142"
const FRIEND := "555-0143"
const CITIZEN_NAME := "Hassan Castell"
const ASKS := ["Where are you?", "When are you home?", "Seen anything?"]   # modules/npc_identities.gd ASKS
const CONTACTS_STATE := [&"_friends", &"_file", &"_file_from", &"_mode", &"_status"]
const TEXTS_STATE := [&"_thread", &"_draft", &"_mode", &"_status"]

var hood
var net: Node
var _on := false
var _answers: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("npc_identities_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))
	net.on("service_contacts_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"citizen_engine":
			return await _check(ENGINE_CHECKS)
		"citizen_city":
			await get_tree().create_timer(GAP, true, false, true).timeout
			return await _check([CITY_CHECK])
		"citizen_homes":
			await get_tree().create_timer(GAP, true, false, true).timeout
			return await _check(HOMES_CHECKS)
		"citizen_contacts":
			return await _in_phone(&"hood_rp_contacts", CONTACTS_STATE, _check_contacts)
		"citizen_thread":
			return await _in_phone(&"hood_rp_texts", TEXTS_STATE, _check_thread)
		"citizen_services":   # the cashier and the bank (modules/service_contacts.gd)
			return await _check(["no_contact", "service_words"], "service_contacts_selftest")
	return _fail("no citizen check named " + check)


# ------------------------------------------------------------------ the server's checks

func _check(wanted: Array, ask := "npc_identities_selftest") -> Dictionary:
	var since := _answers.size()
	if not net.request(ask, {}):
		return _fail("could not ask %s (RP not active)" % ask)
	if not await _wait_for(_answers, since):
		return _fail("no %s_result within %.0f s (an older server?)" % [ask, WAIT])
	var d: Dictionary = _answers[since]
	var found := {}
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			found[String((r as Dictionary).get("name", ""))] = r
	var details: Array = []
	for want: String in wanted:
		if not found.has(want):
			return _fail("the server did not run %s" % want, d)
		var row: Dictionary = found[want]
		if not bool(row.get("ok", false)):
			return _fail("%s: %s" % [want, row.get("detail", "")], d)
		details.append(String(row.get("detail", "")))
	return _pass(details[0] if details.size() == 1 else "the server's citizen checks all pass: %s" % ", ".join(
		PackedStringArray(wanted)), d)


func _wait_for(list: Array, since: int) -> bool:
	var waited := 0.0
	while list.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	return list.size() > since


# ------------------------------------------------------------------ the phone

## Opens the phone, runs one window check on this view and puts everything back.
func _in_phone(meta: StringName, state: Array, check: Callable) -> Dictionary:
	if not net.active:
		return _skip("RP is not active")
	if not net.feature_on("messages"):
		return _skip("messages is off")
	var view := _meta(meta)
	var phone: Object = UIManager.find_window(&"phone")
	if view == null or phone == null:
		return _fail("no phone window, or that view is not running")
	var was_open := bool(phone.get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(phone.get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var held := {}
	for key: StringName in state:
		var value: Variant = view.get(key)
		held[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	var bad: Array[String] = []
	var good: String = await check.call(view, phone, bad)
	for key: StringName in held:
		view.set(key, held[key])
	view.call(&"_refresh")
	phone.call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return _pass(good) if bad.is_empty() else _fail("; ".join(PackedStringArray(bad.slice(0, 10))))


func _check_contacts(view: Object, phone: Object, bad: Array[String]) -> String:
	var layout := _meta(&"hood_rp_phone")
	if layout == null:
		bad.append("views/phone_layout.gd is not running")
		return ""
	layout.call(&"clear_came_from")
	layout.call(&"open_app", phone, "hood_rp_contacts")
	await _wait(0.6)   # the server's own contacts have come in by now
	var people := [{"number": CITIZEN, "name": CITIZEN_NAME, "out": false, "citizen": true},
		{"number": FRIEND, "name": "Ann", "out": false, "citizen": false}]
	view.set(&"_friends", people)
	view.call(&"_go", "friends")
	await _settle()
	_look(view, "friends", [String(view.call(&"_citizens_word")), "Ann"], [CITIZEN_NAME], bad)
	view.set(&"_friends", people)
	view.call(&"_go", "citizens")
	await _settle()
	_look(view, "citizens", [CITIZEN_NAME], ["Ann"], bad)
	view.call(&"_open_file", CITIZEN, CITIZEN_NAME, true, "citizens")
	await _settle()
	_look(view, "number", ["Text"], ["Call", "Rename"], bad)
	for want: String in ["citizens", "friends"]:
		phone.call(&"_back_step")
		await _settle()
		if String(view.get(&"_mode")) != want:
			bad.append("Back shows '%s', want '%s'" % [view.get(&"_mode"), want])
	await _wait(0.6)   # Back asked the server for its list again
	view.set(&"_friends", people.slice(1))
	view.call(&"_go", "friends")
	await _settle()
	_look(view, "friends", ["Ann"], ["Citizens", "Locals"], bad)
	return "Citizens is a list of its own, with Text, no Call and no Rename"


func _check_thread(view: Object, _phone: Object, bad: Array[String]) -> String:
	view.call(&"open_inbox")
	await _wait(0.6)
	var msgs: Array = [{"id": 1, "mine": false, "body": "It's Hassan.", "at": 1, "gt": 999999}]
	for asks: Array in [ASKS, []]:
		view.set(&"_thread", {"with": CITIZEN, "name": CITIZEN_NAME, "saved": true, "local": true, "msgs": msgs, "asks": asks})
		view.set(&"_draft", "")
		view.set(&"_mode", "thread")
		view.call(&"_refresh")
		await _settle()
		_look(view, "thread", asks, ["Rename"] if not asks.is_empty() else ASKS + ["Rename"], bad)
	return "the three questions are buttons under a citizen's thread, and only there"


## The screen that shows: it is `mode`, every text of `want` is on it, whole and inside the screen, none of `never` is.
func _look(view: Object, mode: String, want: Array, never: Array, bad: Array[String]) -> void:
	if String(view.get(&"_mode")) != mode:
		bad.append("'%s' shows, want '%s'" % [view.get(&"_mode"), mode])
		return
	var found := {}
	for entry: Dictionary in view.get(&"_pages"):
		if not is_instance_valid(entry["page"]) or not (entry["page"] as Control).is_visible_in_tree():
			continue
		for node: Node in (entry["list"] as Node).find_children("*", "Control", true, false):
			var shown: Variant = node.get(&"text")
			if shown is String and (node as Control).is_visible_in_tree() and not node.is_queued_for_deletion():
				found[shown] = node
	if found.is_empty():
		bad.append("'%s' is not on the screen" % mode)
		return
	for text: String in want:
		var said := String(hood.t(text))
		if not found.has(said):
			bad.append("'%s' has no '%s'" % [mode, said])
			continue
		var rect := (found[said] as Control).get_global_rect()
		if rect.size.x < 8.0 or rect.size.y < 8.0 or rect.position.x < -0.5 or rect.end.x > SCREEN_W + 0.5:
			bad.append("'%s': '%s' is at %s" % [mode, said, rect])
	for text: String in never:
		if found.has(String(hood.t(text))):
			bad.append("'%s' shows '%s'" % [mode, hood.t(text)])


func _settle() -> void:
	for i in 6:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
