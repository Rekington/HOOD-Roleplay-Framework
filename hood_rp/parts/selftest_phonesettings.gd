extends Node
## Tester checks for SETTINGS AND STATISTICS (F12.1; server modules/phone_settings.gd, client parts/phone_settings.gd and
## views/stats.gd, views/bank_app.gd, views/contacts.gd), run by parts/selftest.gd (prefix phoneset_). MIT, by Rekington.
## Docs: docs/phone_settings.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. It never sends a change: the
## pages are drawn from a made up answer and the real one is put back after.
##
## Checks:
##   phoneset_engine  phone_settings_selftest: the server's own checks pass (the list, hide and show and a restart,
##                    the refusals: never hidden parts, unknown parts, no bool).
##   phoneset_state   the server's answer: every part has an app it starts with, nothing that reaches the player is on
##                    it, and shown() follows the hidden list. Switch off: refused with a reason.
##   phoneset_hidden  with parts hidden: Services has no Taxi and no Careers, Economy's search no Stock market, Contacts
##                    no KASTEL Network (but it comes back while a message waits); with the switch off nothing hides.
##   phoneset_page    SETTINGS AND STATISTICS, Your phone and one app's parts open in Services; every row is visible,
##                    has a size and is on the screen; Back goes one screen at a time.

const CHECKS := ["phoneset_engine", "phoneset_state", "phoneset_hidden", "phoneset_page"]
const ENGINE_CHECKS := ["phone_settings_list", "phone_settings_set", "phone_settings_refused"]
## Never on the list of parts (server modules/phone_settings.gd NEVER).
const MUST_SHOW := ["services_panic", "services_dispatch", "services_report", "contacts_messages", "contacts_dial",
	"contacts_police", "economy_banking", "economy_agreements"]
const FAKE_PARTS := [
	{"id": "economy_stocks", "app": "economy", "title": "Stock market", "illegal": false},
	{"id": "contacts_kastel", "app": "contacts", "title": "KASTEL Network", "illegal": true},
	{"id": "services_taxi", "app": "services", "title": "Taxi", "illegal": false},
	{"id": "services_careers", "app": "services", "title": "Careers", "illegal": false},
]
const APP := "hood_rp_stats"
const SCREEN := Vector2(320, 426)
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _engine: Array = []
var _states: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("phone_settings_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))
		net.on("phone_settings_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if _prefs() == null:
		return _fail("parts/phone_settings.gd is not running")
	match check:
		"phoneset_engine":
			return await _check_engine()
		"phoneset_state":
			return await _check_state()
		"phoneset_hidden":
			return _check_hidden()
		"phoneset_page":
			return await _check_page()
	return _fail("no check named %s" % check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("phone_settings_selftest", {}):
		return _fail("could not ask (RP not active)")
	if not await _wait_for(_engine, since):
		return _fail("no answer within %.0f s" % WAIT)
	var bad: Array[String] = []
	var seen: Array = []
	for r: Variant in _engine[since].get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String(r.get("name", "")))
		if not bool(r.get("ok", false)):
			bad.append("%s: %s" % [r.get("name", ""), r.get("detail", "")])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks" % seen.size())


func _check_state() -> Dictionary:
	var since := _states.size()
	if not net.request("phone_settings", {"op": "state"}):
		return _fail("could not ask (RP not active)")
	if not await _wait_for(_states, since):
		return _fail("no answer within %.0f s" % WAIT)
	var d: Dictionary = _states[since]
	var bad: Array[String] = []
	if not net.feature_on("phone_settings"):
		if bool(d.get("ok", true)) or not d.get("reason") is String:
			bad.append("switch off, answered %s" % str(d))
		return _done(bad, "off: %s" % d.get("reason", ""))
	if not bool(d.get("ok", false)) or not d.get("parts") is Array or not d.get("hidden") is Array:
		return _fail("the answer is %s" % str(d))
	for p: Variant in d["parts"]:
		var id := String((p as Dictionary).get("id", "")) if p is Dictionary else ""
		var app := String((p as Dictionary).get("app", "")) if p is Dictionary else ""
		if id == "" or not id.begins_with(app + "_"):
			bad.append("a part is %s" % str(p))
		if MUST_SHOW.has(id):
			bad.append("%s can be hidden" % id)
		if bool(_prefs().call(&"shown", id)) == (d["hidden"] as Array).has(id):
			bad.append("shown(%s) does not follow the answer" % id)
	return _done(bad, "%d parts, %d hidden" % [(d["parts"] as Array).size(), (d["hidden"] as Array).size()])


## Hidden parts leave their apps, a waiting message brings a Contacts row back; the real state is put back after.
func _check_hidden() -> Dictionary:
	var prefs := _prefs()
	var kept := _keep()
	prefs.set(&"_parts", FAKE_PARTS.duplicate(true))
	prefs.set(&"_hidden", {"economy_stocks": true, "contacts_kastel": true, "services_taxi": true, "services_careers": true})
	prefs.set(&"_answered", true)
	var bad: Array[String] = []
	var on := bool(prefs.call(&"is_on"))
	for id: String in ["economy_stocks", "services_taxi"]:
		if bool(prefs.call(&"shown", id)) == on:
			bad.append("shown(%s) is %s with the switch %s" % [id, not on, on])
	if bool(prefs.call(&"shown", "economy_market")) != true:
		bad.append("a part nobody hid is hidden")
	var services := _meta(&"hood_rp_services")
	if services != null and on:
		for s: Variant in services.call(&"summons"):
			if s is Dictionary and String((s as Dictionary).get("id", "")) == "Taxi":
				bad.append("Services still offers a taxi")
		for row: Variant in services.call(&"_search_rows"):
			if String((row as Dictionary).get("id", "")) in ["services_taxi", "services_careers"]:
				bad.append("the search still has %s" % (row as Dictionary)["id"])
	var bank := _view("bank_app")
	if bank != null and on and bank.has_method(&"_search_rows"):
		for row: Variant in bank.call(&"_search_rows"):
			if String((row as Dictionary).get("id", "")) == "bank_stocks":
				bad.append("the Economy search still has the stock market")
	var contacts := _view("contacts")
	if contacts != null and on and contacts.has_method(&"_shown_row"):
		var thread: Variant = contacts.get(&"_kastel")
		contacts.set(&"_kastel", {"unread": 0})
		if bool(contacts.call(&"_shown_row", {"id": "kastel"})):
			bad.append("KASTEL Network shows while hidden")
		contacts.set(&"_kastel", {"unread": 2})
		if not bool(contacts.call(&"_shown_row", {"id": "kastel"})):
			bad.append("KASTEL Network stays hidden with 2 new messages")
		if not bool(contacts.call(&"_shown_row", {"id": "messages"})):
			bad.append("Messages can be hidden")
		contacts.set(&"_kastel", thread)
	_put_back(kept)
	return _done(bad, "switch %s: hidden parts %s" % ["on" if on else "off", "leave their apps" if on else "all show"])


func _check_page() -> Dictionary:
	if not net.feature_on("phone_settings"):
		return _skip("switch phone_settings is off")
	var services := _meta(&"hood_rp_services")
	var layout := _meta(&"hood_rp_phone")
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	if services == null or layout == null or phone == null:
		return _fail("no Services app, phone layout or phone window")
	if not bool(layout.call(&"can_open", phone, APP)):
		return _skip("Services can't be opened now (police on duty?)")
	var was_open := bool(phone.get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(phone.get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var kept := _keep()
	var prefs := _prefs()
	prefs.set(&"_parts", FAKE_PARTS.duplicate(true))
	prefs.set(&"_hidden", {"services_taxi": true})
	prefs.set(&"_answered", true)
	layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	await _frames(3)
	layout.call(&"open_app", phone, APP)
	await _wait(1.0)
	var bad: Array[String] = []
	var walked: Array = []
	for view: String in ["settings", "settings/phone", "settings/phone/services"]:
		services.call(&"_show", view)
		await _frames(4)
		_look(services, view, bad, walked)
	var list := _list(services)
	if list != null and list.get_node_or_null(^"Part_services_taxi") == null:
		bad.append("no row for the hidden Taxi")
	for want: String in ["settings/phone", "settings", ""]:
		phone.call(&"_back_step")   # the game's own back step, as the bar's Back and the right mouse button
		await _frames(6)
		if String(services.get(&"_view")) != want:
			bad.append("Back shows '%s', want '%s'" % [services.get(&"_view"), want])
			break
	_put_back(kept)
	services.call(&"_refresh")
	phone.call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return _done(bad, "walked %s" % ", ".join(PackedStringArray(walked)))


func _look(services: Object, want: String, bad: Array[String], walked: Array) -> void:
	walked.append(want)
	if String(services.get(&"_view")) != want:
		bad.append("page '%s' shows, want '%s'" % [services.get(&"_view"), want])
		return
	var list := _list(services)
	if list == null:
		bad.append("'%s': the app is not on the screen" % want)
		return
	var rows := 0
	for child: Node in list.get_children():
		var c := child as Control
		if c == null or not c.is_visible_in_tree():
			continue
		rows += 1
		var r := c.get_global_rect()
		if c.size.x < 100.0 or c.size.y < 10.0 or r.end.x > SCREEN.x + 0.5 or r.position.x < -0.5:
			bad.append("'%s': %s is %s at %s" % [want, c.name, c.size, c.global_position])
	if rows == 0:
		bad.append("'%s' is empty" % want)


func _list(services: Object) -> VBoxContainer:
	for entry: Dictionary in services.get(&"_pages"):
		if is_instance_valid(entry["page"]) and (entry["page"] as Control).is_visible_in_tree():
			return entry["list"]
	return null


func _keep() -> Dictionary:
	var prefs := _prefs()
	var out := {}
	for field: StringName in [&"_parts", &"_hidden", &"_answered", &"_reason", &"_sent"]:
		var v: Variant = prefs.get(field)
		out[field] = v.duplicate(true) if v is Dictionary or v is Array else v
	return out


func _put_back(kept: Dictionary) -> void:
	var prefs := _prefs()
	for field: Variant in kept:
		prefs.set(field, kept[field])
	prefs.emit_signal(&"changed")


func _prefs() -> Object:
	return _meta(&"hood_rp_phone_settings")


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _view(name_of: String) -> Object:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	var v: Variant = (views as Dictionary).get(name_of) if views is Dictionary else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _wait_for(list: Array, since: int) -> bool:
	var waited := 0.0
	while list.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	return list.size() > since


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _done(bad: Array[String], detail: String) -> Dictionary:
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)))
	return {"status": "pass", "detail": detail, "data": {}}


func _fail(detail: String) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": {}}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
