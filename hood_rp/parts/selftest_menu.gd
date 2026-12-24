extends Node
## Tester checks for the HOOD RP menu (views/main_menu.gd, parts/binds.gd), run by parts/selftest.gd. MIT, by
## Rekington. Same shape as parts/selftest_cases.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check().
##
## Checks (CHECKS):
##   menu_bind    binds.gd has main_menu, the action hood_rp_main_menu is in the InputMap with a key (F5 since J81
##                unless binds.json moved it), with no clash (F3, if moved back there, may share the debug menu).
##   menu_opens   the menu opens on every tab (ME, CONTROLS, GUIDE, REPORT) without engine errors, and there is no
##                RADIO tab any more (the radio window, F2, is the one home of radio settings); CONTROLS lists every
##                bind in binds.gd ACTIONS; GUIDE has every topic in GUIDE_TOPICS, and
##                each is drawn on exactly one of its pages. Closed again afterwards.
##   menu_f5_me   F5 (the action hood_rp_main_menu) opens this menu, and on ME when ME was the page left open; F5
##                again closes it. The old ME key (hood_rp_interact) is gone: ME is a page of the menu.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["menu_bind", "menu_opens", "menu_f5_me"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WINDOW := &"hood_rp_main_menu"
const TABS := ["me", "controls", "guide", "report"]
## Tabs that must not come back (each had a home elsewhere).
const GONE_TABS := ["radio"]
## The systems the guide must explain (the menu design, section 1, and the v0.2.103 brief).
const GUIDE_TOPICS := ["Jobs", "Leases", "Police", "EMS", "Gangs", "Dark web", "Taxi", "Phone", "Vault at the bank",
	"Duty at the bank", "Surrender", "Radio", "Courier work", "First steps", "House keys", "Neighbours", "Computers",
	"Network and internet", "Shops and bars", "Cars", "The Herald", "Other work",
	"Bills and loans", "Buying and selling", "Making things", "Clothes and health"]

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
	match check:
		"menu_bind":
			return _check_bind()
		"menu_opens":
			return await _check_opens()
		"menu_f5_me":
			return await _check_f5_me()
	return _fail("no menu check named " + check)


func _check_bind() -> Dictionary:
	var binds: Object = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds == null:
		return _fail("parts/binds.gd is not loaded")
	var ids := _bind_ids(binds)
	var key := int(binds.call(&"key_of", "main_menu"))
	var clashes: Dictionary = binds.call(&"clashes")
	var data := {"ids": ids, "key": OS.get_keycode_string(key), "key_text": String(binds.call(&"key_text", "main_menu")),
		"clash": clashes.get("main_menu", []), "debug_menu_events": _events_of(&"debug_menu")}
	if not ids.has("main_menu"):
		return _fail("binds.gd ACTIONS has no main_menu", data)
	if not InputMap.has_action(&"hood_rp_main_menu"):
		return _fail("no InputMap action hood_rp_main_menu", data)
	if key == KEY_NONE:
		return _fail("hood_rp_main_menu has no key", data)
	if clashes.has("main_menu"):
		return _fail("%s is shown as a clash: %s" % [data["key_text"], str(clashes["main_menu"])], data)
	return _pass("hood_rp_main_menu on %s%s" % [data["key_text"], "" if key == KEY_F5 else " (moved from F5 by binds.json)"], data)


func _check_opens() -> Dictionary:
	var menu: Object = Engine.get_meta(&"hood_rp_main_menu") if Engine.has_meta(&"hood_rp_main_menu") else null
	var binds: Object = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if menu == null:
		return _fail("views/main_menu.gd is not loaded (no hood_rp_main_menu meta)")
	if binds == null:
		return _fail("parts/binds.gd is not loaded")
	var c: Dictionary = (menu.get_script() as Script).get_script_constant_map()
	var tab_ids: Array = []
	for t: Array in c.get("TABS", []):
		tab_ids.append(String(t[0]))
	var opened := {}
	for t: String in TABS:
		menu.call(&"open_tab", t)
		await _frames(6)
		var w: Object = UIManager.find_window(WINDOW)
		opened[t] = w != null and bool(w.get(&"is_open")) and String(menu.get(&"tab")) == t
	# CONTROLS again, last, so binds.drawn is the menu's list
	menu.call(&"open_tab", "controls")
	await _frames(6)
	var drawn: Array = (binds.get(&"drawn") as Array).duplicate() if binds.get(&"drawn") is Array else []
	var ids := _bind_ids(binds)
	var missing_binds: Array = ids.filter(func(id: String) -> bool: return not drawn.has(id))
	var titles: Array = menu.call(&"guide_titles") if menu.has_method(&"guide_titles") else []
	var missing_topics: Array = GUIDE_TOPICS.filter(func(t: String) -> bool: return not titles.has(t))
	var on_pages: Array = []
	menu.call(&"open_tab", "guide")
	for one: Array in c.get("GUIDE_PAGES", []):
		on_pages.append_array(menu.call(&"guide_show", String(one[0])))
		await _frames(2)
	var lost_topics: Array = titles.filter(func(t: String) -> bool: return on_pages.count(t) != 1)
	hood.ui.close(WINDOW)
	await _frames(4)
	var w_after: Object = UIManager.find_window(WINDOW)
	var closed: bool = w_after == null or not bool(w_after.get(&"is_open"))
	var data := {"tabs": tab_ids, "opened": opened, "binds": ids, "listed": drawn, "missing_binds": missing_binds,
		"guide": titles, "missing_topics": missing_topics, "lost_topics": lost_topics, "closed": closed}
	var problems: Array = []
	for t: String in TABS:
		if not bool(opened.get(t, false)):
			problems.append("tab %s did not open" % t)
	for t: String in GONE_TABS:
		if tab_ids.has(t):
			problems.append("tab %s is back" % t)
	if not missing_binds.is_empty():
		problems.append("CONTROLS does not list: %s" % ", ".join(PackedStringArray(missing_binds)))
	if not missing_topics.is_empty():
		problems.append("GUIDE has no: %s" % ", ".join(PackedStringArray(missing_topics)))
	if not lost_topics.is_empty():
		problems.append("GUIDE topics not on exactly one page: %s" % ", ".join(PackedStringArray(lost_topics)))
	if not closed:
		problems.append("the menu did not close")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("all %d tabs open; CONTROLS lists all %d binds; GUIDE has %d topics" % [TABS.size(), ids.size(),
		titles.size()], data)


func _check_f5_me() -> Dictionary:
	var menu: Object = Engine.get_meta(&"hood_rp_main_menu") if Engine.has_meta(&"hood_rp_main_menu") else null
	var binds: Object = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if menu == null or binds == null:
		return _fail("views/main_menu.gd or parts/binds.gd is not loaded")
	if InputMap.has_action(&"hood_rp_interact"):
		return _fail("the old ME key hood_rp_interact is still in the InputMap (ME is a page of the F5 menu now)")
	if not InputMap.has_action(&"hood_rp_main_menu") or int(binds.call(&"key_of", "main_menu")) == KEY_NONE:
		return _fail("hood_rp_main_menu (F5) is not bound")
	hood.ui.close(WINDOW)
	menu.set(&"tab", "me")   # the page left open last
	var waited := 0
	while not UIManager.gameplay_has_focus() and waited < 120:   # an earlier check's window still closing
		await _frames(1)
		waited += 1
	if not UIManager.gameplay_has_focus():
		var open: Array = []
		for ow: Variant in UIManager.get(&"open_stack"):
			if ow is Object:
				open.append(String((ow as Object).get(&"window_id")) if (ow as Object).get(&"window_id") != null 					else str(ow))
		return _skip("gameplay has no focus before F5 (open windows: %s), nothing to test" % ", ".join(open))
	var press := InputEventAction.new()
	press.action = &"hood_rp_main_menu"
	press.pressed = true
	menu.call(&"_unhandled_input", press)
	await _frames(6)
	var w: Object = UIManager.find_window(WINDOW)
	var opened: bool = w != null and bool(w.get(&"is_open"))
	var tab := String(menu.get(&"tab"))
	menu.call(&"_unhandled_input", press)
	await _frames(4)
	var w_after: Object = UIManager.find_window(WINDOW)
	var closed: bool = w_after == null or not bool(w_after.get(&"is_open"))
	if not closed:
		hood.ui.close(WINDOW)
	var data := {"key": String(binds.call(&"key_text", "main_menu")), "opened": opened, "tab": tab, "closed": closed,
		"chat": UIManager.is_chat_composing(), "focus": UIManager.gameplay_has_focus()}
	if not opened:
		return _fail("F5 did not open the menu (chat %s, gameplay focus %s)" % [str(data["chat"]), str(data["focus"])], data)
	if tab != "me":
		return _fail("F5 opened the menu on %s, not ME" % tab, data)
	if not closed:
		return _fail("F5 again did not close the menu", data)
	return _pass("%s opens the HOOD RP menu on ME and closes it" % data["key"], data)


func _bind_ids(binds: Object) -> Array:
	var out: Array = []
	var c: Dictionary = (binds.get_script() as Script).get_script_constant_map()
	for row: Array in c.get("ACTIONS", []):
		out.append(String(row[0]))
	return out


func _events_of(action: StringName) -> Array:
	var out: Array = []
	if InputMap.has_action(action):
		for e: InputEvent in InputMap.action_get_events(action):
			out.append(e.as_text())
	return out


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
