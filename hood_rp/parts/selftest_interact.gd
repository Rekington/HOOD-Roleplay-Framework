extends Node
## Tester checks for the RP menus (views/interact.gd: the Z radial, and no second home for "self" rows since F5 folded
## into the F3 menu; views/jobs_levels.gd: the courier's cases and hires pages in the phone's Jobs app), run by
## parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Design:
## docs/interact_menu.md, docs/research/menus_voice_hud_and_kastel_quest.md sections 2 and 3. Same shape as
## parts/selftest_economy.gd.
##
## Inert for players: it does anything only when the game was started with --hood-rp-selftest, and only answers
## run_check(). It reads the menu through Engine meta hood_rp_interact (entries) and the Jobs view through main.gd
## `views` (piece "jobs_levels": case_rows, open_page, page), so it adds no listener of its own.
##
## Checks (CHECKS, normal mode):
##   interact_z_bind         the InputMap action hood_rp_quick exists and has a key (Z unless binds.json moved it).
##   interact_radial_player  the Z radial lists the player actions: introduce (feature intros), show_id, give_number
##                           (feature messages), hire_courier (courier_hire), case_access (cargo_cases), search, rob,
##                           give_item, and no "self" entry; the radial window opens (aimed at ourselves, as no other
##                           player is near) with one Action_<id> row per entry, then closes.
##   interact_no_self        F5's old "You" window is gone (no window hood_rp_interact), entries("self") is empty, and
##                           add() refuses a "self" entry and the moved-out ids (keys, describe, my_id, hands_up, radio,
##                           my_cases, my_hires), so nothing gets a second home. (F5 opening F3 on ME is the menu
##                           tester's menu_f5_me.)
##   interact_phone_rows     the phone's Jobs app, on the Courier page (or under the game's list while job_levels is
##                           off), shows My cases while cargo_cases is on and Hires while courier_hire is on; each
##                           opens its page (back row page_cases / page_hires) inside the Jobs list; skip while both
##                           features are off.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["interact_z_bind", "interact_radial_player", "interact_no_self", "interact_phone_rows"]
const SELFTEST_ARG := "--hood-rp-selftest="
const MENU_META := &"hood_rp_interact"
const OLD_F5_WINDOW := &"hood_rp_interact"
const RADIAL := &"hood_rp_quick"
const JOBS_PIECE := "jobs_levels"
## Player actions the radial must list, with the feature each needs ("" = always).
const PLAYER_IDS := {"introduce": "intros", "show_id": "", "give_number": "messages", "hire_courier": "courier_hire",
	"case_access": "cargo_cases", "search": "", "rob": "", "give_item": ""}
## Ids with a home elsewhere: add() must refuse them (KEYS: F3 CONTROLS; describe: F3 ME; my_id: F7; hands_up: H;
## radio: F2; cases and hires: Jobs > Courier).
const MOVED_OUT := ["keys", "describe", "my_id", "hands_up", "radio", "my_cases", "my_hires"]

var hood
var net: Node
var _on := false


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"interact_z_bind":
			return _check_z_bind()
		"interact_radial_player":
			return await _check_radial()
		"interact_no_self":
			return _check_no_self()
		"interact_phone_rows":
			return await _check_phone_rows()
	return _fail("no interact check named " + check)


# ------------------------------------------------------------------ checks

func _check_z_bind() -> Dictionary:
	var binds: Object = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds == null:
		return _fail("parts/binds.gd is not loaded")
	if not InputMap.has_action(&"hood_rp_quick"):
		return _fail("no InputMap action hood_rp_quick")
	var key: int = int(binds.call(&"key_of", "quick"))
	if key == KEY_NONE:
		return _fail("hood_rp_quick has no key")
	var clashes: Dictionary = binds.call(&"clashes")
	var data := {"key": OS.get_keycode_string(key), "default": key == KEY_Z, "clash": clashes.get("quick", [])}
	return _pass("quick (the Z radial) on %s%s" % [OS.get_keycode_string(key),
		"" if not clashes.has("quick") else ", clashes with %s" % str(clashes["quick"])], data)


func _check_radial() -> Dictionary:
	var menu: Object = _menu()
	if menu == null:
		return _fail("views/interact.gd is not running (no hood_rp_interact meta)")
	var listed := _ids(menu.call(&"entries", "player"))
	var problems: Array = []
	for id: String in PLAYER_IDS:
		var feature: String = PLAYER_IDS[id]
		if (feature == "" or net.feature_on(feature)) and not listed.has(id):
			problems.append("%s missing" % id)
	for e: Dictionary in menu.call(&"entries", "player"):
		if String(e.get("who", "")) != "player":
			problems.append("%s is not a player entry" % String(e.get("id", "")))
	# open the radial (aimed at ourselves: the tester stands alone) and read its rows
	menu.set(&"_target", multiplayer.get_unique_id())
	hood.ui.open(RADIAL)
	await _frames(8)
	var w: Object = UIManager.find_window(RADIAL)
	var opened: bool = w != null and bool(w.get(&"is_open"))
	var rows := _action_rows(w)
	hood.ui.close(RADIAL)
	await _frames(4)
	menu.set(&"_target", 0)
	if not opened:
		problems.append("the radial window did not open")
	elif rows != listed:
		problems.append("radial rows %s, entries %s" % [str(rows), str(listed)])
	var data := {"entries": listed, "rows": rows, "opened": opened}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("radial lists %s" % ", ".join(PackedStringArray(listed)), data)


func _check_no_self() -> Dictionary:
	var menu: Object = _menu()
	if menu == null:
		return _fail("views/interact.gd is not running (no hood_rp_interact meta)")
	var problems: Array = []
	for id: String in MOVED_OUT:
		menu.call(&"add", id, {"label": id.to_upper(), "who": "self", "order": 90, "run": func(_p: int) -> void: pass})
	menu.call(&"add", "selftest_self", {"label": "TEST", "who": "self", "run": func(_p: int) -> void: pass})
	var listed := _ids(menu.call(&"entries", "self"))
	var player := _ids(menu.call(&"entries", "player"))
	menu.call(&"remove", "selftest_self")
	if not listed.is_empty():
		problems.append("self entries still listed: %s" % str(listed))
	for id: String in MOVED_OUT:
		if player.has(id):
			problems.append("%s is on the radial" % id)
	var old_window: Object = UIManager.find_window(OLD_F5_WINDOW)
	if old_window != null:
		problems.append("the old F5 window hood_rp_interact still exists")
	var data := {"self": listed, "player": player, "old_window": old_window != null}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("no self entries, no F5 window; %d moved-out ids refused" % MOVED_OUT.size(), data)


func _check_phone_rows() -> Dictionary:
	if not net.feature_on("cargo_cases") and not net.feature_on("courier_hire"):
		return _skip("features cargo_cases and courier_hire are off")
	var jobs: Object = _view(JOBS_PIECE)
	var phone: Object = _phone()
	var layout: Object = _layout()
	if jobs == null or phone == null or layout == null:
		return _fail("no Jobs view, built phone or phone layout")
	if not jobs.has_method(&"open_page"):
		return _fail("views/jobs_levels.gd has no open_page")
	var want: Array = jobs.call(&"case_rows")
	if layout.has_method(&"clear_came_from"):
		layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	await _frames(2)
	layout.call(&"open_app", phone, "jobs")
	await _frames(6)
	jobs.call(&"open_page", "courier", "", false)
	await _frames(10)
	var found := _rp_rows(phone)
	var courier_page := String(jobs.call(&"page"))
	var pages := {}
	for sub: String in ["cases", "hires"]:
		if not net.feature_on("cargo_cases" if sub == "cases" else "courier_hire"):
			continue
		jobs.call(&"open_page", "courier", sub, false)
		await _frames(10)
		pages[sub] = {"page": String(jobs.call(&"page")), "rows": _rp_rows(phone)}
	jobs.call(&"open_page", "", "", false)
	phone.call(&"show_page", &"menu")
	var data := {"want": want, "found": found, "courier_page": courier_page, "pages": pages}
	var problems: Array = []
	if want.is_empty():
		problems.append("case_rows() lists nothing while a feature is on")
	var missing: Array = want.filter(func(id: String) -> bool: return not found.has(id))
	if not missing.is_empty():
		problems.append("the Courier page has no %s row" % ", ".join(PackedStringArray(missing)))
	for sub: String in pages:
		var p: Dictionary = pages[sub]
		if String(p["page"]) != "courier/" + sub:
			problems.append("page %s did not open (page() says %s)" % [sub, String(p["page"])])
		elif not (p["rows"] as Array).has("page_" + sub):
			problems.append("page %s has no back row" % sub)
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("Courier shows %s; pages %s open in the phone" % [", ".join(PackedStringArray(found)),
		", ".join(PackedStringArray(pages.keys()))], data)


## The rp_row metas in the phone's Jobs list now.
func _rp_rows(phone: Object) -> Array:
	var out: Array = []
	var list: Variant = phone.get(&"_jobs_list")
	if list is Node:
		for child: Node in (list as Node).get_children():
			if child.has_meta(&"rp_row") and not child.is_queued_for_deletion():
				out.append(String(child.get_meta(&"rp_row")))
	return out


# ------------------------------------------------------------------ helpers

func _ids(entries: Variant) -> Array:
	var out: Array = []
	if entries is Array:
		for e: Variant in entries:
			if e is Dictionary:
				out.append(String((e as Dictionary).get("id", "")))
	return out


## The ids of the Action_<id> rows in a window, in tree order.
func _action_rows(w: Object) -> Array:
	var out: Array = []
	if w == null or not w is Node:
		return out
	for b: Node in (w as Node).find_children("Action_*", "Button", true, false):
		if not b.is_queued_for_deletion():
			out.append(String(b.name).trim_prefix("Action_"))
	return out


func _menu() -> Object:
	var m: Object = Engine.get_meta(MENU_META) if Engine.has_meta(MENU_META) else null
	return m if m != null and is_instance_valid(m) else null


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _phone() -> Object:
	return UIManager.find_window(&"phone") if UIManager != null else null


func _layout() -> Object:
	return Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null


func _view(piece: String) -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var node: Variant = (views as Dictionary).get(piece) if views is Dictionary else null
	return node if node is Object else null


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
