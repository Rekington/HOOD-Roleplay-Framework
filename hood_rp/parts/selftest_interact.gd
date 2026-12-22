extends Node
## Tester checks for the RP menus (views/interact.gd: the Z ring and its INTERACT actions, and no second home for "self" rows since they folded
## into the F5 menu; views/jobs_levels.gd: the courier's cases and hires pages in the phone's Jobs app), run by
## parts/selftest.gd. MIT, by Rekington. Design:
## docs/interact_menu.md, docs/research/menus_voice_hud_and_kastel_quest.md sections 2 and 3. Same shape as
## parts/selftest_economy.gd.
##
## Inert for players: it does anything only when the game was started with --hood-rp-selftest, and only answers
## run_check(). It reads the menu through Engine meta hood_rp_interact (entries) and the Jobs view through main.gd
## `views` (piece "jobs_levels": case_rows, open_page, page), so it adds no listener of its own.
##
## Checks (CHECKS, normal mode):
##   interact_z_bind         the InputMap action hood_rp_quick exists and has a key (Z unless binds.json moved it).
##   interact_radial_player  the INTERACT ring lists the player actions: introduce (feature intros), show_id,
##                           show_licences (careers), give_number (feature messages), case_access (cargo_cases; hire_courier went with J22),
##                           search, rob, give_item, and no "self" entry; on a police phone no ILLEGAL action (rob,
##                           grab, ...). The radial opens on INTERACT (aimed at ourselves, as no other player is near)
##                           with one Action_<id> row per action on that ring, then closes.
##   interact_ring_top       (H2) the Z ring for this role: INTERACT, PHONE, HOOD RP MENU, ID CARD always, RADIO while
##                           voice_radio is on, POLICE APP only on a police phone, MORE when anything is left; at most
##                           MAX_SLICES; the window draws exactly those slices, each with the game's key cap for its
##                           key (InputHints.make_keycap on a real InputMap action) except INTERACT and MORE.
##   interact_ring_more      (H2) MORE: MY CHARACTER, REPORT, ADMIN only for staff; the window draws it with no BACK
##                           button (J18), and a right click (pushed into the viewport) goes to the top ring.
##   interact_ring_frameless (J18) the Z ring has no frame: the window's backdrop is see-through, its panel has an
##                           empty style, its title and BACK are hidden and no BACK button shows anywhere; a right
##                           click on the top ring keeps it open; letting go of Z (held) closes it.
##   interact_ring_rules     (H2) the slice registry: an illegal slice and an illegal action never show on a police
##                           phone (and do show on a citizen's); ten extra slices keep the ring at MAX_SLICES with MORE
##                           last and put the rest on the MORE ring. The test slices are removed again.
##   interact_no_self        F5's old "You" window is gone (no window hood_rp_interact), entries("self") is empty, and
##                           add() refuses a "self" entry and the moved-out ids (keys, describe, my_id, hands_up, radio,
##                           my_cases, my_hires), so nothing gets a second home. (F5 opening on ME is the menu
##                           tester's menu_f5_me.)
##   interact_phone_rows     the phone's Jobs app, on the Courier page (or under the game's list while job_levels is
##                           off), shows My cases while cargo_cases is on and Hires while courier_hire is on; each
##                           opens its page (back row page_cases / page_hires) inside the Jobs list; skip while both
##                           features are off.
##   interact_search_live    (J73) SEARCH on the INTERACT ring is pressable (not "coming soon", a valid run) while
##                           `robbery` or `downed` is on, and greyed as coming soon while both are off.
##   interact_loot_engine    (J73) loot_selftest: the server's own checks on scratch inventories all pass
##                           (hood_rp_server modules/robbery.gd: move_whole, move_partial, move_no_room,
##                           move_keeps_state, not_takeable, phone_takeable, loot_rules, loot_still; logout_rules: who
##                           logged out of a robbery; robbery_seen: police.gd answers, only a live call near counts).
##                           Runs whether or not the features are on (the take is shared with ROB).
##   interact_ring_tied      (J98) downed, cuffed, surrendered or held: Z doesn't open the ring and an open one closes;
##                           with free hands it opens. The keys that go quiet name hood_rp_quick and no key that is gone.
##                           The server refuses the ring's asks in each state and lets every other ask through
##                           (tied_selftest: tied_table, tied_asks).
##   interact_ring_walk      (F1.3) with the ring open the movement keys work and no other game key; a slice runs when the
##                           mouse button comes up; the INTERACT ring closes when its player is out of reach; after it
##                           the game has its focus back.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["interact_z_bind", "interact_radial_player", "interact_no_self", "interact_phone_rows",
	"interact_ring_top", "interact_ring_more", "interact_ring_rules", "interact_ring_frameless", "interact_search_live",
	"interact_loot_engine", "interact_ring_tied", "interact_ring_walk"]
const LOOT_ENGINE := ["move_whole", "move_partial", "move_no_room", "move_keeps_state", "not_takeable",
	"phone_takeable", "loot_rules", "loot_still", "logout_rules", "robbery_seen"]
const LOOT_WAIT := 8.0
const SELFTEST_ARG := "--hood-rp-selftest="
const MENU_META := &"hood_rp_interact"
const OLD_F5_WINDOW := &"hood_rp_interact"
const RADIAL := &"hood_rp_quick"
const JOBS_PIECE := "jobs_levels"
## Player actions the radial must list, with the feature each needs ("" = always).
const PLAYER_IDS := {"introduce": "intros", "show_id": "", "show_licences": "careers", "give_number": "messages",
	"case_access": "cargo_cases", "case_gift": "cargo_cases", "card_reader": "", "search": "", "rob": "",
	"give_item": ""}
## Actions that are crimes: never on a police phone (views/interact.gd ILLEGAL).
const ILLEGAL := ["rob", "grab", "kidnap_shield", "kidnap_car"]
## Top ring slices every role sees, the MORE ring's for everyone, and slices with a key cap.
const TOP_ALWAYS := ["interact", "phone", "main_menu", "id_card"]
const MORE_ALWAYS := ["my_character", "report"]
const NO_KEYCAP := ["interact", "more", "kit", "chop_shop", "blueprints"]   # KIT has no key of its own since J81
const MAX_SLICES := 8
## Ids with a home elsewhere: add() must refuse them (KEYS: F5 CONTROLS; describe: F5 ME; my_id: F7; hands_up: H;
## radio: F2; cases and hires: Jobs > Courier).
const MOVED_OUT := ["keys", "describe", "my_id", "hands_up", "radio", "my_cases", "my_hires"]

var hood
var net: Node
var _on := false
var _loot: Array = []   # every loot_selftest_result
var _tied: Array = []   # every tied_selftest_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("loot_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_loot.append((d as Dictionary).duplicate(true)))
		net.on("tied_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_tied.append((d as Dictionary).duplicate(true)))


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
		"interact_ring_top":
			return await _check_ring_top()
		"interact_ring_more":
			return await _check_ring_more()
		"interact_ring_rules":
			return _check_ring_rules()
		"interact_ring_frameless":
			return await _check_ring_frameless()
		"interact_search_live":
			return _check_search_live()
		"interact_loot_engine":
			return await _check_loot_engine()
		"interact_ring_tied":
			return await _check_ring_tied()
		"interact_ring_walk":
			return await _check_ring_walk()
	return _fail("no interact check named " + check)


# ------------------------------------------------------------------ checks

func _check_ring_tied() -> Dictionary:
	var menu: Object = Engine.get_meta(MENU_META) if Engine.has_meta(MENU_META) else null
	if menu == null:
		return _fail("views/interact.gd is not running (no hood_rp_interact meta)")
	if String(menu.call(&"tied_by", menu.call(&"facts"))) != "":
		return _skip("the tester is %s now" % menu.call(&"tied_by", menu.call(&"facts")))
	var problems: Array = []
	menu.call(&"_press_z")
	await _ring_frames()
	var free := _ring_open()
	if not free:
		problems.append("Z didn't open the ring with free hands")
	menu.set(&"test_facts", {"cuffed": true})
	await _ring_frames()
	if _ring_open():
		problems.append("the open ring stayed when cuffed")
	for fact: String in ["downed", "cuffed", "surrendered", "held"]:
		menu.set(&"test_facts", {fact: true})
		menu.call(&"_press_z")
		await _ring_frames()
		if _ring_open():
			problems.append("the ring opened while %s" % fact)
			hood.ui.close(RADIAL)
			await _ring_frames()
	menu.set(&"test_facts", {})
	var consts := (menu.get_script() as Script).resource_path.get_base_dir()
	for row: Array in [["hands_up", "FROZEN_OURS"], ["kidnap", "FROZEN"], ["cuffs", "BLOCKED"]]:
		var script := load(consts.path_join(String(row[0]) + ".gd")) as Script
		var list: Array = script.get_script_constant_map().get(row[1], []) if script != null else []
		for key: String in ["hood_rp_quick", "hood_rp_lean_left", "hood_rp_lean_right"]:
			if not list.has(StringName(key)):
				problems.append("%s.gd %s leaves %s on" % [row[0], row[1], key])
		for key: StringName in list:
			if String(key).begins_with("hood_rp_") and not InputMap.has_action(key):
				problems.append("%s.gd %s names %s, which is gone" % [row[0], row[1], key])
	var from := _tied.size()
	net.request("tied_selftest", {})
	var until := Time.get_ticks_msec() + int(LOOT_WAIT * 1000.0)
	while _tied.size() == from and Time.get_ticks_msec() < until:
		await get_tree().create_timer(0.2).timeout
	var engine: Dictionary = _tied[_tied.size() - 1] if _tied.size() > from else {}
	if engine.is_empty():
		problems.append("no tied_selftest_result within %d s" % int(LOOT_WAIT))
	for r: Variant in engine.get("results", []):
		if r is Dictionary and not bool((r as Dictionary).get("ok", false)):
			problems.append("%s: %s" % [r["name"], r.get("detail", "")])
	if not problems.is_empty():
		return _fail("; ".join(problems), {"engine": engine})
	return _pass("the ring opens with free hands only, closes when cuffed, and the server refuses its asks then", {"engine": engine})


## What keeps the movement keys from the player now, "" when nothing does (the game's UIManager.movement_has_focus, taken apart).
func _holding() -> String:
	if UIManager.movement_has_focus():
		return ""
	for w: Node in UIManager.open_stack:
		if bool(w.get(&"blocks_gameplay")) and not bool(w.get(&"allows_movement")):
			return "the window %s" % w.name
	return "gameplay off" if not UIManager.gameplay_active else ("a scene" if UIManager.cinematic else "the chat or the controller")


func _check_ring_walk() -> Dictionary:
	var menu: Object = _menu()
	if menu == null:
		return _fail("views/interact.gd is not running (no hood_rp_interact meta)")
	if String(menu.call(&"tied_by", menu.call(&"facts"))) != "":
		return _skip("the tester is tied now")
	var problems: Array = []
	var waited := 0.0   # a window of the check before this one may still be closing
	while _holding() != "" and waited < 4.0:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	if _holding() != "":
		return _fail("before the ring opened, %s held the player still" % _holding())
	menu.set(&"_target", 0)
	menu.call(&"open_page", "top")
	await _ring_frames()
	if not _ring_open():
		return _fail("the ring did not open")
	if not UIManager.movement_has_focus():
		problems.append("the open ring holds the player still: %s" % _holding())
	if UIManager.gameplay_has_focus():
		problems.append("the open ring lets the other game keys through")
	# a slice runs when the button comes up, not when it goes down
	var ran := [0]
	menu.call(&"add_slice", "selftest_walk", {"label": "TEST", "order": 1, "stays": true,
		"run": func() -> void: ran[0] += 1})
	menu.set_process(false)   # the mouse would pick another slice
	for pressed: bool in [true, false]:
		menu.call(&"_pick", "selftest_walk")
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		menu.call(&"_input", click)
		if int(ran[0]) != (0 if pressed else 1):
			problems.append("a slice ran %d times after the button went %s" % [ran[0], "down" if pressed else "up"])
	menu.set_process(true)
	menu.call(&"remove_slice", "selftest_walk")
	hood.ui.close(RADIAL)
	await _ring_frames()
	# aimed at a player who is not there: the INTERACT ring closes by itself
	menu.set(&"_target", 999999999)
	menu.call(&"open_page", "player")
	await get_tree().create_timer(1.0).timeout
	if _ring_open():
		problems.append("the INTERACT ring stayed open with its player out of reach")
		hood.ui.close(RADIAL)
	menu.set(&"_target", 0)
	await get_tree().create_timer(0.5).timeout
	if not UIManager.gameplay_has_focus():
		problems.append("the game did not get its keys and mouse back after the ring")
	if not problems.is_empty():
		return _fail("; ".join(PackedStringArray(problems)))
	return _pass("you walk with the ring open, a slice runs on release, and it closes when its player is gone")


func _ring_open() -> bool:
	var w: Object = UIManager.find_window(RADIAL)
	return w != null and bool(w.get(&"is_open"))


func _ring_frames() -> void:
	for i in 20:
		await get_tree().process_frame


func _check_search_live() -> Dictionary:
	var menu: Object = _menu()
	if menu == null:
		return _fail("views/interact.gd is not running (no hood_rp_interact meta)")
	var search := {}
	for e: Dictionary in menu.call(&"entries", "player"):
		if String(e.get("id", "")) == "search":
			search = e
	if search.is_empty():
		return _fail("no SEARCH on the INTERACT ring")
	var live: bool = net.feature_on("robbery") or net.feature_on("downed")
	var soon := bool(search.get("soon", false))
	var run: Variant = search.get("run")
	var runs := run is Callable and (run as Callable).is_valid()
	var data := {"robbery": net.feature_on("robbery"), "downed": net.feature_on("downed"), "soon": soon, "run": runs}
	if live and (soon or not runs):
		return _fail("robbery or downed is on, but SEARCH is %s" % ("coming soon" if soon else "without a run"), data)
	if not live and not soon:
		return _fail("robbery and downed are off, but SEARCH is not greyed as coming soon", data)
	return _pass("SEARCH is %s" % ("live (loots someone who is down)" if live else "coming soon (robbery and downed off)"),
		data)


func _check_loot_engine() -> Dictionary:
	var since := _loot.size()
	if not net.request("loot_selftest", {}):
		return _fail("could not ask loot_selftest (RP not active)")
	var waited := 0.0
	while waited < LOOT_WAIT and _loot.size() == since:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _loot.size() == since:
		return _fail("no loot_selftest_result within %.0f s (server without the J73 robbery.gd?)" % LOOT_WAIT)
	var d: Dictionary = _loot[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String(r.get("name", "")))
		if not bool(r.get("ok", false)):
			return _fail("%s: %s" % [r.get("name", "?"), r.get("detail", "")], d)
	for want: String in LOOT_ENGINE:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's loot checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)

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
	var police := _police(menu)
	var problems: Array = []
	for id: String in PLAYER_IDS:
		var feature: String = PLAYER_IDS[id]
		if police and ILLEGAL.has(id):
			continue
		if (feature == "" or net.feature_on(feature)) and not listed.has(id):
			problems.append("%s missing" % id)
	if police:
		for id: String in ILLEGAL:
			if listed.has(id):
				problems.append("%s offered on a police phone" % id)
	for e: Dictionary in menu.call(&"entries", "player"):
		if String(e.get("who", "")) != "player":
			problems.append("%s is not a player entry" % String(e.get("id", "")))
	# open the radial on INTERACT (aimed at ourselves: the tester stands alone) and read its rows
	menu.set(&"_target", multiplayer.get_unique_id())
	var ring: Array = menu.call(&"ring_ids", "player", 0)
	menu.call(&"open_page", "player")
	await _frames(8)
	var w: Object = UIManager.find_window(RADIAL)
	var opened: bool = w != null and bool(w.get(&"is_open"))
	var rows := _action_rows(w)
	var shown := _ring_shown(w)
	hood.ui.close(RADIAL)
	await _frames(4)
	menu.set(&"_target", 0)
	var want: Array = ring.filter(func(id: String) -> bool: return id != "more")
	if ring.size() > MAX_SLICES:
		problems.append("the INTERACT ring has %d slices" % ring.size())
	if not opened:
		problems.append("the radial window did not open")
	elif rows != want:
		problems.append("radial rows %s, ring %s" % [str(rows), str(want)])
	if listed.size() > MAX_SLICES and not ring.has("more"):
		problems.append("%d actions and no MORE slice" % listed.size())
	if opened and not rows.is_empty() and not bool(shown.get("ok", false)):
		problems.append("the radial's slices are not on screen: %s" % String(shown.get("why", "")))
	var data := {"entries": listed, "ring": ring, "rows": rows, "opened": opened, "police": police, "shown": shown}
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


func _check_ring_top() -> Dictionary:
	var menu: Object = _menu()
	if menu == null:
		return _fail("views/interact.gd is not running (no hood_rp_interact meta)")
	if not menu.has_method(&"ring_ids"):
		return _fail("views/interact.gd has no ring_ids (the H2 Quick menu ring)")
	var police := _police(menu)
	var ring: Array = menu.call(&"ring_ids", "top", 0)
	var problems: Array = []
	for id: String in TOP_ALWAYS:
		if not ring.has(id):
			problems.append("%s missing" % id)
	if net.feature_on("voice_radio") != ring.has("radio"):
		problems.append("radio shown %s while voice_radio is %s" % [str(ring.has("radio")), str(net.feature_on("voice_radio"))])
	var want_police: bool = police and net.feature_on("police")
	if want_police != ring.has("police_app"):
		problems.append("police_app shown %s on a %s phone" % [str(ring.has("police_app")), "police" if police else "citizen's"])
	var want_kit: bool = not police and net.feature_on("kit") and Engine.has_meta(&"hood_rp_kit")
	if want_kit != ring.has("kit"):
		problems.append("kit shown %s on a %s phone" % [str(ring.has("kit")), "police" if police else "citizen's"])
	if ring.size() > MAX_SLICES:
		problems.append("%d slices on the ring" % ring.size())
	if not ring.has("more"):
		problems.append("no MORE slice (MY CHARACTER and REPORT live there)")
	elif ring[-1] != "more":
		problems.append("MORE is not the last slice")
	menu.set(&"_target", 0)
	menu.call(&"open_page", "top")
	await _frames(8)
	var w: Object = UIManager.find_window(RADIAL)
	var opened: bool = w != null and bool(w.get(&"is_open"))
	var shown: Array = menu.call(&"shown_ids")
	var caps := _keycaps(w)
	hood.ui.close(RADIAL)
	await _frames(4)
	if not opened:
		problems.append("the radial window did not open")
	elif shown != ring:
		problems.append("drawn %s, ring %s" % [str(shown), str(ring)])
	for id: String in ring:
		if NO_KEYCAP.has(id):
			continue
		var action := String(caps.get(id, ""))
		if action == "":
			problems.append("%s has no key cap" % id)
		elif not InputMap.has_action(StringName(action)):
			problems.append("%s key cap names %s, not an InputMap action" % [id, action])
	var data := {"ring": ring, "shown": shown, "caps": caps, "police": police, "opened": opened}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("%s ring: %s" % ["police" if police else "citizen", ", ".join(PackedStringArray(ring))], data)


func _check_ring_more() -> Dictionary:
	var menu: Object = _menu()
	if menu == null or not menu.has_method(&"ring_ids"):
		return _fail("views/interact.gd has no ring_ids (the H2 Quick menu ring)")
	var more: Array = menu.call(&"ring_ids", "top", 1)
	var problems: Array = []
	for id: String in MORE_ALWAYS:
		if not more.has(id):
			problems.append("%s missing" % id)
	var admin: Object = Engine.get_meta(&"hood_rp_admin") if Engine.has_meta(&"hood_rp_admin") else null
	var staff: bool = admin != null and String(admin.get(&"role")) != ""
	if staff != more.has("admin"):
		problems.append("admin shown %s for %s" % [str(more.has("admin")), "staff" if staff else "a player"])
	if more.size() > MAX_SLICES:
		problems.append("%d slices on the MORE ring" % more.size())
	menu.call(&"open_page", "more")
	await _frames(8)
	var w: Object = UIManager.find_window(RADIAL)
	var shown: Array = menu.call(&"shown_ids")
	var backs := _back_buttons(w)
	_right_click()
	await _frames(4)
	var after: Array = menu.call(&"shown_ids")
	var still_open: bool = w != null and bool(w.get(&"is_open"))
	hood.ui.close(RADIAL)
	await _frames(4)
	if shown != more:
		problems.append("drawn %s, MORE ring %s" % [str(shown), str(more)])
	if not backs.is_empty():
		problems.append("a BACK button still shows on the MORE ring (%s)" % ", ".join(PackedStringArray(backs)))
	if not still_open:
		problems.append("a right click closed the radial instead of going up")
	elif after != menu.call(&"ring_ids", "top", 0):
		problems.append("a right click did not return to the top ring (drawn %s)" % str(after))
	var data := {"more": more, "shown": shown, "after_back": after, "backs": backs, "staff": staff}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("MORE: %s; no BACK button, a right click returns" % ", ".join(PackedStringArray(more)), data)


func _check_ring_frameless() -> Dictionary:
	var menu: Object = _menu()
	if menu == null:
		return _fail("views/interact.gd is not running (no hood_rp_interact meta)")
	menu.set(&"_target", 0)
	menu.call(&"open_page", "top")
	await _frames(8)
	var w: Object = UIManager.find_window(RADIAL)
	if w == null or not bool(w.get(&"is_open")) or not w is Node:
		hood.ui.close(RADIAL)
		return _fail("the radial window did not open")
	var node := w as Node
	var problems: Array = []
	var backdrop := node.get_node_or_null(^"Backdrop") as CanvasItem
	var backdrop_a: float = backdrop.self_modulate.a if backdrop != null else -1.0
	if backdrop != null and backdrop_a > 0.0:
		problems.append("the backdrop still shows (alpha %.2f)" % backdrop_a)
	var panel := node.get_node_or_null(^"Center/Panel") as PanelContainer
	var style: StyleBox = panel.get_theme_stylebox(&"panel") if panel != null else null
	if panel != null and not style is StyleBoxEmpty:
		problems.append("the panel has a %s behind the ring" % (style.get_class() if style != null else "style"))
	var content: Variant = w.get(&"content")
	var framing: Array = []
	# the content's siblings in its own column (title, rule, BACK) are hidden; the column and the content show
	if panel != null and content is Node and panel.is_ancestor_of(content as Node):
		for part: Node in (content as Node).get_parent().get_children():
			if part != content and part is CanvasItem and (part as CanvasItem).visible:
				framing.append(String(part.name))
		var up: Node = (content as Node)
		while up != null and up != panel:
			if up is CanvasItem and not (up as CanvasItem).visible:
				problems.append("%s holds the ring and is hidden" % up.name)
			up = up.get_parent()
	if not framing.is_empty():
		problems.append("window parts still show: %s" % ", ".join(PackedStringArray(framing)))
	var backs := _back_buttons(w)
	if not backs.is_empty():
		problems.append("a BACK button shows (%s)" % ", ".join(PackedStringArray(backs)))
	var top_ids: Array = menu.call(&"shown_ids")
	_right_click()
	await _frames(4)
	var open_after_right: bool = bool(w.get(&"is_open"))
	if not open_after_right:
		problems.append("a right click on the top ring closed it")
	# let go of Z while it is held: the ring closes without running anything
	menu.set(&"_held", true)
	var up := InputEventAction.new()
	up.action = RADIAL
	up.pressed = false
	node.get_viewport().push_input(up)
	await _frames(6)
	var closed_on_release: bool = not bool(w.get(&"is_open"))
	if not closed_on_release:
		problems.append("letting go of Z did not close the ring")
		hood.ui.close(RADIAL)
		await _frames(4)
	var data := {"backdrop_alpha": backdrop_a, "panel_style": style.get_class() if style != null else "",
		"framing": framing, "backs": backs, "top": top_ids, "open_after_right": open_after_right,
		"closed_on_release": closed_on_release}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("no backdrop, panel, title or BACK; letting go of Z closes it", data)


## Visible buttons in the radial window that read BACK or are named Back.
func _back_buttons(w: Object) -> Array:
	var out: Array = []
	if w == null or not w is Node:
		return out
	for b: Node in (w as Node).find_children("*", "BaseButton", true, false):
		if b.is_queued_for_deletion() or not (b as CanvasItem).is_visible_in_tree():
			continue
		var text := String(b.get(&"text")) if b is Button else ""
		if text.strip_edges().to_upper() == "BACK" or String(b.name) == "Back":
			out.append(String(b.get_path()))
	return out


## A right click, pushed into the viewport like the player's mouse (views/interact.gd reads it in _input).
func _right_click() -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_RIGHT
	down.pressed = true
	down.position = get_viewport().get_mouse_position()
	down.global_position = down.position
	get_viewport().push_input(down)
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	get_viewport().push_input(up)


func _check_ring_rules() -> Dictionary:
	var menu: Object = _menu()
	if menu == null or not menu.has_method(&"add_slice"):
		return _fail("views/interact.gd has no add_slice (the H2 Quick menu ring)")
	var police := _police(menu)
	var problems: Array = []
	var noop := func() -> void: pass
	menu.call(&"add_slice", "selftest_crime", {"label": "TEST CRIME", "illegal": true, "order": 5, "run": noop})
	menu.call(&"add", "selftest_crime", {"label": "TEST CRIME", "who": "player", "illegal": true, "order": 1,
		"run": func(_p: int) -> void: pass})
	var top: Array = menu.call(&"ring_ids", "top", 0)
	var actions := _ids(menu.call(&"entries", "player"))
	menu.call(&"remove_slice", "selftest_crime")
	menu.call(&"remove", "selftest_crime")
	if police and (top.has("selftest_crime") or actions.has("selftest_crime")):
		problems.append("an illegal slice or action shows on a police phone")
	if not police and (not top.has("selftest_crime") or not actions.has("selftest_crime")):
		problems.append("an illegal slice or action is missing on a citizen's phone")
	for i in 10:
		menu.call(&"add_slice", "selftest_%d" % i, {"label": "TEST %d" % i, "order": 200 + i, "run": noop})
	var full: Array = menu.call(&"ring_ids", "top", 0)
	var rest: Array = menu.call(&"ring_ids", "top", 1)
	var deeper: Array = menu.call(&"ring_ids", "top", 2)
	for i in 10:
		menu.call(&"remove_slice", "selftest_%d" % i)
	var placed: Array = full + rest + deeper
	if full.size() != MAX_SLICES or full[-1] != "more":
		problems.append("with ten extra slices the ring is %s" % str(full))
	if rest.size() > MAX_SLICES:
		problems.append("the MORE ring has %d slices" % rest.size())
	for i in 10:
		if not placed.has("selftest_%d" % i):
			problems.append("selftest_%d is on no ring" % i)
	for id: String in MORE_ALWAYS:
		if not placed.has(id):
			problems.append("%s lost in the overflow" % id)
	var left: Array = menu.call(&"ring_ids", "top", 0)
	if left.any(func(id: String) -> bool: return id.begins_with("selftest_")):
		problems.append("test slices were not removed")
	var data := {"police": police, "top": top, "actions": actions, "full": full, "rest": rest, "deeper": deeper}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("illegal %s on a %s phone; overflow keeps %d slices with MORE last" % [
		"hidden" if police else "shown", "police" if police else "citizen's", MAX_SLICES], data)


## Slice id -> the InputMap action its key cap names (InputHints.make_keycap keeps it as meta key_src).
func _keycaps(w: Object) -> Dictionary:
	var out := {}
	if w == null or not w is Node:
		return out
	for b: Node in (w as Node).find_children("Slice_*", "Button", true, false):
		if b.is_queued_for_deletion():
			continue
		for cap: Node in b.find_children("*", "PanelContainer", true, false):
			if cap.has_meta(&"key_src"):
				out[String(b.name).trim_prefix("Slice_")] = String(cap.get_meta(&"key_src"))
				break
	return out


func _police(menu: Object) -> bool:
	return menu.has_method(&"police_phone") and bool(menu.call(&"police_phone"))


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


## Whether the open ring is really drawn: every node from a slice up to the window is visible, not faded out and not
## zero sized, and the slice sits inside the screen. `chain` lists each step for the report.
func _ring_shown(w: Object) -> Dictionary:
	if w == null or not w is Node:
		return {"ok": false, "why": "no window"}
	var found: Array = (w as Node).find_children("Action_*", "Button", true, false)
	if found.is_empty():
		return {"ok": false, "why": "no slice"}
	var slice := found[0] as Control
	var chain: Array = []
	var why := ""
	var n: Node = slice
	while n != null:
		if n is CanvasItem:
			var c := n as CanvasItem
			var step := {"name": String(n.name), "visible": c.visible, "a": snappedf(c.modulate.a, 0.01),
				"self_a": snappedf(c.self_modulate.a, 0.01)}
			if n is Control:
				step["size"] = str((n as Control).size)
				step["pos"] = str((n as Control).global_position)
			chain.append(step)
			if why == "" and (not c.visible or c.modulate.a < 0.05):
				why = "%s hidden (visible %s, alpha %.2f)" % [n.name, str(c.visible), c.modulate.a]
			if why == "" and n is Control and ((n as Control).size.x < 1.0 or (n as Control).size.y < 1.0):
				why = "%s has no size %s" % [n.name, str((n as Control).size)]
		if n == w:
			break
		n = n.get_parent()
	var screen := get_viewport().get_visible_rect()
	if why == "" and not screen.intersects(slice.get_global_rect()):
		why = "the slice is off screen at %s (screen %s)" % [str(slice.get_global_rect()), str(screen)]
	return {"ok": why == "", "why": why, "chain": chain}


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
