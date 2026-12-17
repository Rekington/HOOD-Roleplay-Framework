extends Node
## Tester checks for the key redesign (J81; parts/binds.gd, hood_rp/keys.json, patches/aim_toggle.gd; docs/keys.md),
## run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as parts/selftest_menu.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Every check that changes keys puts the player's own binds.json back afterwards.
##
## Checks (CHECKS):
##   keys_table       ACTIONS is the J81 table: the menu on F5, no ME key (interact), no miner coin key (C) and no kit
##                    key (K); every action in the InputMap; Mouse 4 and Mouse 5 the alternative binds of V and Caps
##                    Lock (in the InputMap too); every action has a CONTEXT in PRIORITY (ui, combat, interact,
##                    character, job); no default on F12, the Windows key or Tab; RESERVED keys are never bound; lean
##                    (J76) is Q and E, no longer reserved.
##   keys_game_moves  the game's interact is on F, drag body and customise store on C, none of them in a game clash,
##                    binds.json has a mark for every move, and none of our keys clash.
##   keys_phone_m     the phone (toggle_phone) is on M, the map (toggle_map) has no key, M has no other use in the game,
##                    and the phone's layout still has the Map app.
##   keys_move_marks  a player from before (binds.json "_game_keys": 1, interact put back on E, the phone on Q, the map
##                    on M): only the phone and the map move, interact stays on E and lean right then does nothing
##                    while lean left works; a phone key of their own stays; run again, nothing moves; with one of our
##                    own keys on M the phone stays on Q. Their keys, settings and binds.json are put back.
##   keys_mouse       mouse binds: Mouse 3 (the game's ping) and another action's Mouse 4 are refused; CHANGE then
##                    Backspace clears V's Mouse 4; CHANGE then Mouse 4 puts radio push to talk there; binds.json says
##                    so and a reload keeps it; the InputMap holds the mouse event. RESET ALL afterwards.
##   keys_priority    two of our actions on one test key: the combat one (give up) owns the press, not the character
##                    one (hands up); with a game window open only "ui" actions answer.
##   keys_modes       push to talk set to TOGGLE: a press turns it on, the next off, saved as voice_ptt_mode; aim set
##                    to TOGGLE is off without a gun; back to HOLD.
##   keys_aim_patch   your own Player has __hood_rp_aim_held (patches/aim_toggle.gd) and it answers the game's own
##                    right mouse in HOLD.
##   keys_guide       keys.json is read; every bind row names an action of ours with its default key, every game row a
##                    bindable game action with its default (after the moves), every reserved row a RESERVED id; every
##                    action of ours is in it; no long dashes; the KEY GUIDE window opens.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["keys_table", "keys_game_moves", "keys_phone_m", "keys_move_marks", "keys_mouse", "keys_priority",
	"keys_modes", "keys_aim_patch", "keys_guide"]
const SELFTEST_ARG := "--hood-rp-selftest="
const KEYS_WINDOW := &"hood_rp_keys"
const GUIDE_WINDOW := &"hood_rp_key_guide"
const GONE := ["interact", "miner_coin", "kit"]
const WANT_PRIORITY := ["ui", "combat", "interact", "character", "job"]
const TEST_KEY := KEY_KP_9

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
	var binds := _binds()
	if binds == null:
		return _fail("parts/binds.gd is not loaded")
	match check:
		"keys_table":
			return _check_table(binds)
		"keys_game_moves":
			return _check_game_moves(binds)
		"keys_phone_m":
			return _check_phone_m(binds)
		"keys_move_marks":
			return _check_move_marks(binds)
		"keys_mouse":
			return await _check_mouse(binds)
		"keys_priority":
			return await _check_priority(binds)
		"keys_modes":
			return _check_modes(binds)
		"keys_aim_patch":
			return _check_aim_patch(binds)
		"keys_guide":
			return await _check_guide(binds)
	return _fail("no keys check named " + check)


func _check_table(binds: Object) -> Dictionary:
	var c := _consts(binds)
	var mouse := int(c["MOUSE"])
	var ids: Array = []
	var problems: Array = []
	for row: Array in c["ACTIONS"]:
		var id := String(row[0])
		ids.append(id)
		if not InputMap.has_action(StringName("hood_rp_" + id)):
			problems.append("hood_rp_%s not in the InputMap" % id)
		if (c["NEVER"] as Array).has(int(row[1])):
			problems.append("%s defaults to %s, a key we never bind" % [id, OS.get_keycode_string(int(row[1]))])
		var ctx := String((c["CONTEXT"] as Dictionary).get(id, ""))
		if not WANT_PRIORITY.has(ctx):
			problems.append("%s has no context in PRIORITY (%s)" % [id, ctx])
	for gone: String in GONE:
		if ids.has(gone) or InputMap.has_action(StringName("hood_rp_" + gone)):
			problems.append("the old %s key is still a HOOD RP key" % gone)
	if c["PRIORITY"] != WANT_PRIORITY:
		problems.append("PRIORITY is %s" % str(c["PRIORITY"]))
	if _default_of(c, "main_menu") != KEY_F5:
		problems.append("the menu defaults to %s, not F5" % OS.get_keycode_string(_default_of(c, "main_menu")))
	var alts := {"voice_ptt": mouse | MOUSE_BUTTON_XBUTTON1, "radio_ptt": mouse | MOUSE_BUTTON_XBUTTON2}
	for id: String in alts:
		if int((c["ALTS"] as Dictionary).get(id, 0)) != int(alts[id]):
			problems.append("%s's alternative is not Mouse %d" % [id, 4 if id == "voice_ptt" else 5])
		elif int(binds.call(&"alt_of", id)) == int(alts[id]) and not _has_mouse(StringName("hood_rp_" + id),
				int(alts[id]) - mouse):
			problems.append("hood_rp_%s has no mouse event in the InputMap" % id)
	var reserved: Array = []
	for row: Array in c["RESERVED"]:
		reserved.append(String(row[0]))
		if InputMap.has_action(StringName("hood_rp_" + String(row[0]))):
			problems.append("reserved %s is bound" % row[0])
	for lean: Array in [["lean_left", KEY_Q], ["lean_right", KEY_E]]:
		if _default_of(c, lean[0]) != int(lean[1]):
			problems.append("%s defaults to %s" % [lean[0], OS.get_keycode_string(_default_of(c, lean[0]))])
		if reserved.has(lean[0]):
			problems.append("%s is still reserved" % lean[0])
	var data := {"ids": ids, "reserved": reserved, "phone_key": OS.get_keycode_string(int(c["PHONE_KEY"])),
		"voice_alt": String(binds.call(&"alt_text", "voice_ptt")), "radio_alt": String(binds.call(&"alt_text", "radio_ptt"))}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("%d keys (menu F5, V + %s, Caps Lock + %s), %d reserved, lean Q and E, phone %s" % [
		ids.size(), data["voice_alt"], data["radio_alt"], reserved.size(), data["phone_key"]], data)


func _check_game_moves(binds: Object) -> Dictionary:
	var c := _consts(binds)
	var want := {"interact": KEY_F, "drag_body": KEY_C, "customize_store": KEY_C}
	var now := {}
	var problems: Array = []
	for a: String in want:
		var code := _game_key(a)
		now[a] = OS.get_keycode_string(code)
		if code != int(want[a]):
			problems.append("%s is on %s, not %s" % [a, OS.get_keycode_string(code), OS.get_keycode_string(int(want[a]))])
	var game_clash: Dictionary = GameConfig.bind_clashes(false) if GameConfig.has_method(&"bind_clashes") else {}
	for a: String in want:
		if game_clash.has(a):
			problems.append("%s clashes in the game's Controls" % a)
	var file := _read_file(String(c["FILE"]))
	var done: Array = binds.call(&"moves_done", file)
	for move: Array in c["GAME_MOVES"]:
		if not done.has(move[0]):
			problems.append("binds.json has no mark for %s" % move[0])
	var ours: Dictionary = binds.call(&"clashes")
	if not ours.is_empty():
		problems.append("our keys clash: %s" % str(ours))
	var data := {"game_keys": now, "moved_at_start": binds.get(&"game_moved"), "game_clashes": game_clash.keys(),
		"our_clashes": ours}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("interact F, drag body and customise C; every move marked; no clash in the game or ours", data)


func _check_phone_m(binds: Object) -> Dictionary:
	var c := _consts(binds)
	var phone := _game_key("toggle_phone")
	var map := _game_key("toggle_map")
	var problems: Array = []
	if int(c["PHONE_KEY"]) != KEY_M or phone != KEY_M:
		problems.append("the phone is on %s" % OS.get_keycode_string(phone))
	if map != KEY_NONE:
		problems.append("the map still has %s" % OS.get_keycode_string(map))
	var press := _key(KEY_M)
	var others: Array = Array(GameConfig.bind_conflicts("toggle_phone", press)) if GameConfig.has_method(&"bind_conflicts") else []
	if not others.is_empty():
		problems.append("M is also %s" % ", ".join(PackedStringArray(others)))
	var layout: Variant = Engine.get_meta(&"hood_rp_phone") if Engine.has_meta(&"hood_rp_phone") else null
	var order: Variant = null
	if layout is Object:
		order = ((layout as Object).get_script() as Script).get_script_constant_map().get("ORDER")
	if not order is Array or not (order as Array).has("map"):
		problems.append("the phone's layout has no Map app")
	var data := {"phone": OS.get_keycode_string(phone), "map": OS.get_keycode_string(map), "others_on_m": others}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("phone on M, the map has no key and sits on the phone", data)


func _check_move_marks(binds: Object) -> Dictionary:
	var file := String(_consts(binds)["FILE"])
	var had := FileAccess.file_exists(file)
	var old := FileAccess.get_file_as_string(file) if had else ""
	var actions := ["interact", "drag_body", "customize_store", "toggle_phone", "toggle_map"]
	var events := {}
	for a: String in actions:
		events[a] = InputMap.action_get_events(StringName(a))
	var moved_before: Array = (binds.get(&"game_moved") as Array).duplicate()
	var problems: Array = []
	if not (binds.call(&"moves_done", {}) as Array).is_empty() or (binds.call(&"moves_done", {"_game_keys": 1}) as Array).size() != 3:
		problems.append("the marks of an old or missing file are read wrong")
	# played before, put interact back on E
	_put_game_keys({"interact": KEY_E, "toggle_phone": KEY_Q, "toggle_map": KEY_M})
	_write(file, {"_game_keys": 1, "_defaults": 2})
	binds.call(&"_move_game_keys")
	var first: Array = (binds.get(&"game_moved") as Array).duplicate()
	var now := [_game_key("interact"), _game_key("toggle_phone"), _game_key("toggle_map")]
	if now != [KEY_E, KEY_M, KEY_NONE]:
		problems.append("interact %s, phone %s, map %s (want E, M, none)" % [OS.get_keycode_string(now[0]),
			OS.get_keycode_string(now[1]), OS.get_keycode_string(now[2])])
	binds.call(&"load_binds")
	var lean_default: bool = int(binds.call(&"key_of", "lean_left")) == KEY_Q and int(binds.call(&"key_of", "lean_right")) == KEY_E
	var left := bool(binds.call(&"lean_free", "lean_left"))
	var right := bool(binds.call(&"lean_free", "lean_right"))
	if not lean_default or not left or right:
		problems.append("with interact on E lean left is %s and lean right %s (want on, off)" % [left, right])
	if not (binds.call(&"clashes") as Dictionary).has("lean_right"):
		problems.append("lean right is not shown red")
	binds.call(&"_move_game_keys")
	if not (binds.get(&"game_moved") as Array).is_empty():
		problems.append("a second start moved %s" % str(binds.get(&"game_moved")))
	# a phone key of their own
	_put_game_keys({"toggle_phone": KEY_KP_8, "toggle_map": KEY_M})
	_write(file, {"_game_keys": 1, "_defaults": 2})
	binds.call(&"_move_game_keys")
	var own := _game_key("toggle_phone")
	if own != KEY_KP_8:
		problems.append("the player's own phone key became %s" % OS.get_keycode_string(own))
	# one of our keys on M, chosen by the player
	_put_game_keys({"toggle_phone": KEY_Q, "toggle_map": KEY_NONE})
	_write(file, {"_game_keys": 1, "_defaults": 2, "door_lock": "M"})
	binds.call(&"_move_game_keys")
	var kept := _game_key("toggle_phone")
	if kept != KEY_Q:
		problems.append("the phone took M from the player's own door key")
	# put everything back
	for a: String in actions:
		InputMap.action_erase_events(StringName(a))
		for e: InputEvent in events[a]:
			InputMap.action_add_event(StringName(a), e)
	GameConfig.save_settings()
	_put_back(file, had, old)
	binds.set(&"game_moved", moved_before)
	binds.call(&"load_binds")
	var data := {"moved": first, "keys": now, "lean_left": left, "lean_right": right, "own_phone": own, "kept_phone": kept}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("from before: only phone and map moved, interact stayed on E and lean right gave way; own keys kept; once only", data)


func _check_mouse(binds: Object) -> Dictionary:
	var c := _consts(binds)
	var mouse := int(c["MOUSE"])
	var file := String(c["FILE"])
	var had := FileAccess.file_exists(file)
	var old := FileAccess.get_file_as_string(file) if had else ""
	binds.call(&"reset_all")
	var problems: Array = []
	var ping: PackedStringArray = binds.call(&"set_key", "case_open", mouse | MOUSE_BUTTON_MIDDLE, false)
	if not Array(ping).has("ping"):
		problems.append("Mouse 3 for case_open was not refused for the game's ping (%s)" % str(ping))
	var taken: PackedStringArray = binds.call(&"set_key", "radio_ptt", mouse | MOUSE_BUTTON_XBUTTON1, true)
	if not Array(taken).has("hood_rp_voice_ptt"):
		problems.append("Mouse 4 for radio was not refused while voice has it (%s)" % str(taken))
	# CHANGE on V's second key, then Backspace: cleared
	binds.set(&"_capturing", "voice_ptt_alt")
	binds.call(&"_input", _key(KEY_BACKSPACE))
	var voice_alt := int(binds.call(&"alt_of", "voice_ptt"))
	# CHANGE on the radio's second key, then Mouse 4
	binds.set(&"_capturing", "radio_ptt_alt")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_XBUTTON1
	click.pressed = true
	binds.call(&"_input", click)
	var radio_alt := int(binds.call(&"alt_of", "radio_ptt"))
	var saved := _read_file(file)
	binds.call(&"load_binds")
	var reloaded := int(binds.call(&"alt_of", "radio_ptt"))
	var in_map := _has_mouse(&"hood_rp_radio_ptt", MOUSE_BUTTON_XBUTTON1)
	if voice_alt != 0:
		problems.append("Backspace did not clear V's Mouse 4")
	if radio_alt != (mouse | MOUSE_BUTTON_XBUTTON1):
		problems.append("radio push to talk did not take Mouse 4")
	if String(saved.get("radio_ptt_alt", "")) != "Mouse 4" or String(saved.get("voice_ptt_alt", "")) != "None":
		problems.append("binds.json reads %s" % str(saved))
	if reloaded != (mouse | MOUSE_BUTTON_XBUTTON1) or not in_map:
		problems.append("after a reload radio is on %s (in the InputMap: %s)" % [String(binds.call(&"alt_text", "radio_ptt")), in_map])
	binds.call(&"reset_all")
	_put_back(file, had, old)
	binds.call(&"load_binds")
	var data := {"ping": Array(ping), "taken": Array(taken), "saved": saved, "after": String(binds.call(&"alt_text", "radio_ptt"))}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("Mouse 3 refused (ping), Mouse 4 refused while V has it, cleared and given to the radio, saved and reloaded", data)


func _check_priority(binds: Object) -> Dictionary:
	var c := _consts(binds)
	var test := InputEventKey.new()
	test.physical_keycode = TEST_KEY
	for id: String in ["hands_up", "give_up"]:
		InputMap.action_add_event(StringName("hood_rp_" + id), test.duplicate() as InputEvent)
	var press := _key(TEST_KEY)
	var waited := 0
	while not UIManager.gameplay_has_focus() and waited < 120:
		await _frames(1)
		waited += 1
	var focus := UIManager.gameplay_has_focus()
	var owner := String(binds.call(&"claims", press))
	var hands := bool(binds.call(&"pressed", press, "hands_up"))
	var give := bool(binds.call(&"pressed", press, "give_up"))
	hood.ui.open(KEYS_WINDOW)
	await _frames(6)
	var owner_ui := String(binds.call(&"claims", press))
	var menu := InputEventAction.new()
	menu.action = &"hood_rp_main_menu"
	menu.pressed = true
	var menu_ui := String(binds.call(&"claims", menu))
	hood.ui.close(KEYS_WINDOW)
	await _frames(4)
	binds.call(&"load_binds")   # the test key goes
	var data := {"focus": focus, "owner": owner, "hands_up": hands, "give_up": give, "owner_with_window": owner_ui,
		"menu_with_window": menu_ui, "priority": c["PRIORITY"]}
	if not focus:
		return _skip("gameplay has no focus, nothing to test", data)
	var problems: Array = []
	if owner != "give_up" or hands or not give:
		problems.append("the press went to %s (hands up %s, give up %s), not give up (combat over character)" % [owner, hands, give])
	if owner_ui != "":
		problems.append("with a window open %s still took the press" % owner_ui)
	if menu_ui != "main_menu":
		problems.append("with a window open the menu key went to '%s'" % menu_ui)
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("one key, one action: combat beat character; with a window open only the menu keys answer", data)


func _check_modes(binds: Object) -> Dictionary:
	var c := _consts(binds)
	var file := String(c["FILE"])
	var had := FileAccess.file_exists(file)
	var old := FileAccess.get_file_as_string(file) if had else ""
	var press := InputEventAction.new()
	press.action = &"hood_rp_voice_ptt"
	press.pressed = true
	binds.call(&"set_mode", "voice_ptt", "toggle")
	var saved := _read_file(file)
	binds.call(&"_input", press)
	var on := bool(binds.call(&"active", "voice_ptt"))
	binds.call(&"_input", press)
	var off := not bool(binds.call(&"active", "voice_ptt"))
	binds.call(&"set_mode", "aim", "toggle")
	var aim_off := not bool(binds.call(&"aim_held"))
	binds.call(&"set_mode", "voice_ptt", "hold")
	binds.call(&"set_mode", "aim", "hold")
	var hold := bool(binds.call(&"active", "voice_ptt")) == Input.is_action_pressed(&"hood_rp_voice_ptt")
	_put_back(file, had, old)
	binds.call(&"load_binds")
	var data := {"saved": saved, "on": on, "off": off, "aim_off": aim_off, "hold": hold}
	var problems: Array = []
	if String(saved.get("voice_ptt_mode", "")) != "toggle":
		problems.append("voice_ptt_mode was not saved")
	if not on or not off:
		problems.append("TOGGLE did not turn on then off (on %s, off %s)" % [on, off])
	if not aim_off:
		problems.append("aim toggle is on with no gun")
	if not hold:
		problems.append("HOLD does not follow the key")
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("push to talk toggles on and off and is saved; aim toggle stays off without a gun; HOLD follows the key", data)


func _check_aim_patch(binds: Object) -> Dictionary:
	var me: Variant = UIManager.local_player
	if not me is Player:
		return _fail("no local player")
	var p := me as Player
	if not p.has_method(&"__hood_rp_aim_held"):
		return _fail("Player has no __hood_rp_aim_held: patches/aim_toggle.gd is not in the game")
	var got := bool(p.call(&"__hood_rp_aim_held"))
	var want := bool(binds.call(&"aim_held"))
	if got != want:
		return _fail("__hood_rp_aim_held says %s, binds.aim_held %s" % [got, want])
	return _pass("the aim helper is in the game and asks binds.gd (%s, aiming %s)" % [binds.call(&"mode", "aim"), got])


func _check_guide(binds: Object) -> Dictionary:
	var c := _consts(binds)
	var guide: Dictionary = binds.call(&"guide")
	if guide.is_empty():
		return _fail("hood_rp/keys.json was not read")
	var mouse := int(c["MOUSE"])
	var defaults := {}
	for row: Array in c["ACTIONS"]:
		defaults[String(row[0])] = int(row[1])
	var reserved: Array = []
	for row: Array in c["RESERVED"]:
		reserved.append(String(row[0]))
	var moved := {}
	for m: Array in c["GAME_MOVES"]:
		moved[String(m[0])] = int(m[2])
	var seen: Array = []
	var problems: Array = []
	var rows := 0
	for section: Variant in guide.get("sections", []):
		for row: Variant in (section as Dictionary).get("rows", []):
			rows += 1
			var r: Dictionary = row
			var shown := _norm(String(r.get("key", "")))
			if r.has("bind"):
				var id := String(r["bind"])
				seen.append(id)
				if not defaults.has(id):
					problems.append("bind row %s is not ours" % id)
					continue
				var want := _norm(OS.get_keycode_string(int(defaults[id])))
				var alt := int((c["ALTS"] as Dictionary).get(id, 0))
				if alt != 0:
					want += "/" + _norm(String((c["MOUSE_OK"] as Dictionary).get(alt - mouse, "")))
				if shown != want:
					problems.append("%s shows %s, default %s" % [id, r.get("key"), want])
			elif r.has("game"):
				var a := String(r["game"])
				if not GameConfig.BINDABLE.has(a):
					problems.append("game row %s is not a bindable game action" % a)
					continue
				var want := _norm(_game_default(a, moved))
				if shown != want:
					problems.append("%s shows %s, default %s" % [a, r.get("key"), want])
			elif r.has("reserved"):
				if not reserved.has(String(r["reserved"])):
					problems.append("reserved row %s is not in RESERVED" % r["reserved"])
	for id: String in defaults:
		if not seen.has(id):
			problems.append("%s is not in the guide" % id)
	var text := JSON.stringify(guide)
	if text.contains(String.chr(0x2014)) or text.contains(String.chr(0x2013)):
		problems.append("keys.json has a long dash")
	hood.ui.open(GUIDE_WINDOW)
	await _frames(6)
	var w: Object = UIManager.find_window(GUIDE_WINDOW)
	var opened: bool = w != null and bool(w.get(&"is_open"))
	hood.ui.close(GUIDE_WINDOW)
	await _frames(4)
	if not opened:
		problems.append("the KEY GUIDE window did not open")
	var data := {"rows": rows, "binds_seen": seen}
	if not problems.is_empty():
		return _fail("; ".join(problems), data)
	return _pass("key guide: %d rows, every key of ours with its default, game keys after the moves; window opens" % rows, data)


# ------------------------------------------------------------------ helpers

func _binds() -> Object:
	var b: Variant = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	return b if b is Object and is_instance_valid(b) else null


func _consts(binds: Object) -> Dictionary:
	return (binds.get_script() as Script).get_script_constant_map()


## The game actions' one keyboard key for a test (KEY_NONE: none); their pad binds stay.
func _put_game_keys(keys: Dictionary) -> void:
	for a: String in keys:
		for e: InputEvent in InputMap.action_get_events(StringName(a)):
			if e is InputEventKey or e is InputEventMouseButton:
				InputMap.action_erase_event(StringName(a), e)
		if int(keys[a]) != KEY_NONE:
			var key := InputEventKey.new()
			key.physical_keycode = int(keys[a]) as Key
			InputMap.action_add_event(StringName(a), key)


func _write(file: String, data: Dictionary) -> void:
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()


func _default_of(c: Dictionary, id: String) -> int:
	for row: Array in c["ACTIONS"]:
		if row[0] == id:
			return int(row[1])
	return KEY_NONE


func _game_key(a: String) -> int:
	if not InputMap.has_action(StringName(a)):
		return KEY_NONE
	for e: InputEvent in InputMap.action_get_events(StringName(a)):
		if e is InputEventKey:
			var k := e as InputEventKey
			return int(k.physical_keycode) if k.physical_keycode != KEY_NONE else int(k.keycode)
	return KEY_NONE


## The game's default for a bindable action, after our moves, as text ("F", "Right Mouse").
func _game_default(a: String, moved: Dictionary) -> String:
	if moved.has(a):
		return OS.get_keycode_string(int(moved[a]))
	var keys: Array = GameConfig.DEFAULT_KEYS.get(a, [])
	if not keys.is_empty():
		return OS.get_keycode_string(int(keys[0]))
	var buttons: Array = GameConfig.DEFAULT_MOUSE.get(a, [])
	if not buttons.is_empty():
		var m := InputEventMouseButton.new()
		m.button_index = int(buttons[0]) as MouseButton
		return String(GameConfig.format_event(m))
	return "?"


func _norm(text: String) -> String:
	return text.to_lower().replace(" ", "")


func _has_mouse(action: StringName, button: int) -> bool:
	if not InputMap.has_action(action):
		return false
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventMouseButton and int((e as InputEventMouseButton).button_index) == button:
			return true
	return false


func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code as Key
	e.pressed = true
	return e


func _read_file(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	return parsed if parsed is Dictionary else {}


func _put_back(file: String, had: bool, old: String) -> void:
	if had:
		var f := FileAccess.open(file, FileAccess.WRITE)
		if f != null:
			f.store_string(old)
			f.close()
	else:
		DirAccess.remove_absolute(file)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
