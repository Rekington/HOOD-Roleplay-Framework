extends Node
## Tester checks for snapping a phone (server modules/phones.gd, client views/contacts.gd and views/texts.gd), run by
## parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/phones.md "Snapping".
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Nothing here snaps the tester's phone: a real snap is a hand check (docs/TESTING_handchecks.md
## PHONE-SNAP), because the tester would lose its phone for every later run.
##
## Checks (CHECKS, normal mode):
##   phonesnap_entry   Contacts' home list has the THIS PHONE row (id myphone, chip SNAP) while phones and messages
##                     are on. Skips while either is off.
##   phonesnap_confirm the first tap on Snap in My phone only arms it (views/texts.gd _snap: SURE?, no phone_snap
##                     sent); the tester puts it back unarmed.
##   phonesnap_server  phone_selftest: the server's own checks all pass on scratch tables: wipe_own_data (the
##                     snapped line's saved numbers, blocks and Recent are wiped and counted), wipe_others_kept (the
##                     other side and the shared thread stay), fried_meta (number, how, when, gang, owner and serial
##                     stay on the fried phone).
##   phoneitem_escape_order  after a phone is opened from the inventory the inventory is the topmost window, so the first
##                     Escape closes it and leaves the phone (phone_item.gd inventory_on_top). Checked on a fake stack.
##   phoneitem_build_prompt  the build mode refusal toast (B outside your own place) is "Rent a place in the Leases app (M)",
##                           with the player's real phone key (M since 2026-12-14, was Q)
##                     (patches/build_prompt_lease.gd on UIManager.toast): the check sends the game's refusal text with a
##                     short toast and reads back what the patch showed.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["phonesnap_entry", "phonesnap_confirm", "phonesnap_server", "phoneitem_escape_order", "phoneitem_build_prompt"]
const SELFTEST_ARG := "--hood-rp-selftest="
const PHONES := "phones"
const MESSAGES := "messages"
const TEXTS_META := &"hood_rp_texts"
const WAIT := 8.0
const SERVER_CHECKS := ["wipe_own_data", "wipe_others_kept", "fried_meta"]

var hood
var net: Node
var _on := false
var _results: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("phone_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	match check:
		"phonesnap_entry":
			return _check_entry()
		"phonesnap_confirm":
			return _check_confirm()
		"phonesnap_server":
			return await _check_server()
		"phoneitem_escape_order":
			return _check_escape_order()
		"phoneitem_build_prompt":
			return _check_build_prompt()
	return _fail("no check named %s" % check)


func _contacts() -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var view: Variant = (views as Dictionary).get("contacts") if views is Dictionary else null
	return view as Object if view is Object else null


func _texts() -> Object:
	var texts: Variant = Engine.get_meta(TEXTS_META) if Engine.has_meta(TEXTS_META) else null
	return texts as Object if texts is Object and is_instance_valid(texts) else null


func _check_escape_order() -> Dictionary:
	var item: Variant = Engine.get_meta(&"hood_rp_phone_item") if Engine.has_meta(&"hood_rp_phone_item") else null
	if item == null or not is_instance_valid(item) or not (item as Object).has_method(&"inventory_on_top"):
		return _fail("parts/phone_item.gd is not loaded or has no inventory_on_top")
	var inv: Object = UIManager.find_window(&"inventory")
	var phone: Object = UIManager.find_window(&"phone")
	if inv == null or phone == null:
		return _skip("no inventory or phone window")
	var saved: Array = UIManager.open_stack.duplicate()
	UIManager.open_stack.clear()
	UIManager.open_stack.append(inv)
	UIManager.open_stack.append(phone)   # inventory first, phone opened from it: phone on top
	(item as Object).call(&"inventory_on_top")
	var top: Object = UIManager.open_stack.back()
	var ok := top == inv and UIManager.open_stack.has(phone)
	UIManager.open_stack.clear()
	UIManager.open_stack.append_array(saved)
	if not ok:
		return _fail("the phone is still above the inventory, so Escape would close the phone first")
	return _pass("the inventory is on top of the phone: Escape closes it first, the phone stays")


func _check_entry() -> Dictionary:
	if not net.feature_on(PHONES) or not net.feature_on(MESSAGES):
		return _skip("the server has %s or %s off" % [PHONES, MESSAGES])
	var contacts := _contacts()
	if contacts == null or not contacts.has_method(&"_home_entries"):
		return _fail("views/contacts.gd is not loaded or has no _home_entries")
	var texts := _texts()
	if texts == null or not texts.has_method(&"open_my_phone"):
		return _fail("views/texts.gd is not loaded or has no open_my_phone")
	var ids: Array = []
	var found := {}
	for row: Variant in contacts.call(&"_home_entries"):
		if row is Dictionary:
			ids.append(String((row as Dictionary).get("id", "")))
			if String((row as Dictionary).get("id", "")) == "myphone":
				found = row as Dictionary
	var data := {"rows": ids}
	if found.is_empty():
		return _fail("Contacts has no THIS PHONE (myphone) row", data)
	data["chip"] = String(found.get("chip", ""))
	var press: Variant = found.get("press")
	if String(found.get("chip", "")) != "SNAP" or not press is Callable or not (press as Callable).is_valid():
		return _fail("the My phone row has no SNAP chip or does nothing", data)
	return _pass("Contacts shows My phone with SNAP", data)


func _check_confirm() -> Dictionary:
	if not net.feature_on(PHONES) or not net.feature_on(MESSAGES):
		return _skip("the server has %s or %s off" % [PHONES, MESSAGES])
	var texts := _texts()
	if texts == null or not texts.has_method(&"_snap"):
		return _fail("views/texts.gd is not loaded or has no _snap")
	var mode_was: Variant = texts.get(&"_mode")
	texts.set(&"_snap_armed", false)
	texts.call(&"_snap")
	var armed := bool(texts.get(&"_snap_armed"))
	var status := String(texts.get(&"_status"))
	texts.set(&"_snap_armed", false)
	texts.set(&"_status", "")
	texts.set(&"_mode", mode_was)
	var data := {"armed": armed, "status": status}
	if not armed:
		return _fail("one tap on Snap did not arm it (would it have snapped at once?)", data)
	if not status.begins_with("Sure?"):
		return _fail("the first tap does not ask to confirm", data)
	return _pass("the first tap only arms Snap and asks to confirm", data)


func _check_server() -> Dictionary:
	if not net.feature_on(PHONES):
		return _skip("the server has %s off" % PHONES)
	var from := _results.size()
	net.request("phone_selftest", {})
	var t := 0.0
	while _results.size() <= from and t < WAIT:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	if _results.size() <= from:
		return _fail("no phone_selftest_result within %.0f s (server older than this client?)" % WAIT)
	var d: Dictionary = _results.back()
	var names: Array = []
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			names.append(String((r as Dictionary).get("name", "")))
			if not bool((r as Dictionary).get("ok", false)):
				return _fail("server check %s: %s" % [(r as Dictionary).get("name", "?"),
					(r as Dictionary).get("detail", "")], d)
	for want: String in SERVER_CHECKS:
		if not names.has(want):
			return _fail("the server ran no %s check" % want, d)
	return _pass("server: %s all pass" % ", ".join(PackedStringArray(names)), d)


func _check_build_prompt() -> Dictionary:
	Engine.remove_meta(&"hood_rp_build_prompt")
	UIManager.toast("Build mode works in your own place: your flat, the garage, the crew HQ or a shop the crew owns.",
		UIManager.ToastKind.WARN, 0.2)
	var shown := String(Engine.get_meta(&"hood_rp_build_prompt", ""))
	var key: InputEvent = GameConfig.action_event("toggle_phone")
	var want := "Rent a place in the Leases app (%s)" % (GameConfig.format_event(key) if key != null else "phone")
	if shown != want:
		return _fail("the build mode refusal was not swapped (patches/build_prompt_lease.gd not live?): '%s', want '%s'"
			% [shown, want])
	return _pass("the build mode refusal says: %s" % want)


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
