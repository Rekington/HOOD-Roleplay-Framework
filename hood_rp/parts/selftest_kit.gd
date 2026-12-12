extends Node
## Tester checks for civilian and kitted modes (server modules/kit.gd, client views/kit.gd, feature `kit`), run by
## parts/selftest.gd. Copyright (c) 2026 Rekington. Docs: docs/kit.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Every check but kit_bind skips while the server has `kit` off.
##
## Checks (CHECKS, normal mode):
##   kit_bind        hood_rp_kit is in the InputMap and on K (parts/binds.gd); views/kit.gd is loaded and answers
##                   menu_label() with KIT UP while civilian (what the Z radial shows)
##   kit_patch_live  your own Player has the kit helpers (hood_rp patches/kit_helpers.gd), and a stow meta on your
##                   selected slot makes is_weapon_holstered() true and drawn_weapon() null (put back at once); the
##                   WANTED label made from your name tag says WANTED in the wanted meter's red; the HUD has the
##                   wanted meter helper (hood_rp patches/kit_hud_helpers.gd) when a HUD is up; the view's sound
##                   cues fit the kitting time (a 1.2 s kit is one zip and a click, a 9 s kit rummages); the
##                   inventory window has the Kit and Disguise helpers (patches/kit_inventory_helpers.gd), its Kit
##                   (gear glyph) and Disguise (face glyph) tiles show, and Mask, Chest armor and Legs armor are
##                   hidden on the Character tab
##   kit_server      kit_selftest: the server's own checks all pass on scratch rows and a fake clock:
##                   default_civilian, kit_timers, kit_weights, early_unkit_refused, heat_resets_lock,
##                   cancel_on_move_hit, relog_keeps_kitted, stowed_gear_rules, armour_stowed, kit_sets,
##                   stowed_gear_unusable
##                   (on your own body)
##   kit_round_trip  for real: K (kit {op: toggle}) starts kitting up for `seconds` (the weights of your gear; when
##                   that is 3 s or more it is checked to be still kitting part way), then you are
##                   kitted and listed WANTED in the shared `kit` table; a kit down right away is refused (still
##                   kitted, lock_left above 0). Leaves the tester kitted (the server forgets it after relog_keep).
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["kit_bind", "kit_patch_live", "kit_server", "kit_round_trip"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "kit"
const WAIT := 8.0
const SERVER_CHECKS := ["default_civilian", "kit_timers", "kit_weights", "early_unkit_refused", "heat_resets_lock",
	"cancel_on_move_hit", "relog_keeps_kitted", "stowed_gear_rules", "armour_stowed", "kit_sets", "stowed_gear_unusable"]

var hood
var net: Node
var _on := false
var _engine: Array = []
var _states: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("kit_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))
	net.on("kit_state", func(d: Variant) -> void:
		if d is Dictionary:
			_states.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if check == "kit_bind":
		return _check_bind()
	if not net.feature_on(FEATURE):
		return _skip("the server has %s off" % FEATURE)
	match check:
		"kit_patch_live":
			return _check_patch()
		"kit_server":
			return await _check_server()
		"kit_round_trip":
			return await _check_round_trip()
	return _fail("no check named %s" % check)


func _view() -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	return (views as Dictionary).get("kit") if views is Dictionary else null


func _check_bind() -> Dictionary:
	var binds = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if not InputMap.has_action(&"hood_rp_kit") or binds == null:
		return _fail("hood_rp_kit is not in the InputMap")
	var key := int(binds.call(&"key_of", "kit"))
	if key != KEY_K:
		return _fail("hood_rp_kit is on %s, not K" % OS.get_keycode_string(key))
	var view := _view()
	if view == null or not view.has_method(&"toggle") or not Engine.has_meta(&"hood_rp_kit"):
		return _fail("views/kit.gd is not loaded (no toggle or no Engine meta hood_rp_kit)")
	var label := String(view.call(&"menu_label"))
	if String(view.call(&"mode")) == "civ" and label != "KIT UP":
		return _fail("menu_label says %s while civilian" % label)
	return _pass("K kits up; the menu entry reads %s" % label)


func _check_patch() -> Dictionary:
	var me: Variant = UIManager.local_player
	if not me is Player:
		return _fail("no local player")
	var p: Player = me
	if not p.has_method(&"__hood_rp_kit_hid") or not p.has_method(&"__hood_rp_kit_shown"):
		return _fail("player.gd has no kit helpers: hood_rp patches/kit_helpers.gd is not live")
	if String(p.call(&"__hood_rp_kit_shown", "a,b")) != "a,b" and not p.has_meta(&"hood_rp_stow_hide"):
		return _fail("__hood_rp_kit_shown changes the list with no hide meta")
	var data := {}
	var id := String(p.inventory.selected_item_id()) if p.inventory != null else ""
	if id != "":
		var had := p.has_meta(&"hood_rp_stow")
		var old: Variant = p.get_meta(&"hood_rp_stow") if had else null
		p.set_meta(&"hood_rp_stow", {str(p.inventory.selected_index): id})
		var stowed := p.is_weapon_holstered()
		var drawn: Variant = p.drawn_weapon()
		if had:
			p.set_meta(&"hood_rp_stow", old)
		else:
			p.remove_meta(&"hood_rp_stow")
		data = {"item": id, "holstered": stowed, "drawn": drawn != null}
		if not stowed or drawn != null:
			return _fail("a stowed %s still counts as drawn" % id, data)
	var view := _view()
	if view != null and p.name_tag != null:
		var label: Label3D = view.call(&"make_wanted_label", p.name_tag)
		var ok: bool = label.text == "WANTED" and label.modulate.r > 0.8 and label.modulate.g < 0.4
		data["label"] = label.text
		label.free()
		if not ok:
			return _fail("the WANTED label is not a red WANTED", data)
	if view != null:
		var short: Array = view.call(&"cues", "up", 1.2)
		var long: Array = view.call(&"cues", "up", 9.0)
		data["cues"] = [short.size(), long.size()]
		var fits: bool = short.size() == 2 and long.size() >= 5 and float((long.back() as Array)[0]) < 9.0
		if not fits:
			return _fail("the kitting sounds do not fit the time (1.2 s: %d cues, 9 s: %d)" % [short.size(),
				long.size()], data)
	var inv: Variant = UIManager.find_window(&"inventory") if UIManager.has_method(&"find_window") else null
	if inv is Node and is_instance_valid(inv):
		var w: Node = inv
		if not w.has_method(&"__hood_rp_kit_tabs"):
			return _fail("inventory_window.gd has no kit tab helpers: hood_rp patches/kit_inventory_helpers.gd is not live", data)
		w.call(&"__hood_rp_kit_sync")
		var ui: Variant = w.get(&"__hood_rp_kit_ui")
		var tiles_ok: bool = ui is Dictionary and (ui as Dictionary).has("kit") and (ui as Dictionary).has("disguise")
		var shown := 0
		var hidden_ok := true
		if tiles_ok:
			for set_name: String in ["kit", "disguise"]:
				var tile: Variant = ((ui as Dictionary)[set_name] as Dictionary).get("tile")
				if tile is Control and (tile as Control).visible:
					shown += 1
			for slot: Variant in w.get(&"_worn_slots"):
				if slot is Control and [9, 5, 6].has(int((slot as Control).get(&"slot_index"))):
					hidden_ok = hidden_ok and not ((slot as Control).get_parent() as Control).visible
		data["inventory_tabs"] = {"built": tiles_ok, "shown": shown, "kit_slots_hidden": hidden_ok}
		var want_shown: int = 2 if view != null and bool(view.call(&"sets_on")) else 0
		if not tiles_ok or shown != want_shown or (want_shown == 2 and not hidden_ok):
			return _fail("the inventory's Kit and Disguise tabs are not right: %s" % JSON.stringify(data["inventory_tabs"]), data)
	var hud: Variant = UIManager.hud_node() if UIManager != null and UIManager.has_method(&"hud_node") else null
	if hud is Node and is_instance_valid(hud) and (hud as Node).has_method(&"_update_police_hud"):
		data["hud_helper"] = (hud as Node).has_method(&"__hood_rp_kit_wanted")
		if not bool(data["hud_helper"]):
			return _fail("hud.gd has no kit wanted helper: hood_rp patches/kit_hud_helpers.gd is not live", data)
	return _pass("helpers live; %s" % ("a stowed %s reads as holstered" % id if id != "" else "selected slot empty"), data)


func _check_server() -> Dictionary:
	var from := _engine.size()
	net.request("kit_selftest", {})
	var t := 0.0
	while _engine.size() <= from and t < WAIT:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	if _engine.size() <= from:
		return _fail("no kit_selftest_result within %.0f s (server without modules/kit.gd?)" % WAIT)
	var d: Dictionary = _engine.back()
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


func _check_round_trip() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/kit.gd is not loaded")
	var first := await _ask_state()
	if first.is_empty():
		return _fail("no kit_state within %.0f s" % WAIT)
	if String(first.get("mode", "")) != "civ":
		return _skip("the tester is not civilian (%s): kitted from an earlier run within relog_keep" % first.get("mode", ""))
	view.call(&"toggle")
	var started := await _wait_mode("up", 3.0)
	if started.is_empty():
		return _fail("kitting up did not start", first)
	var up_s := float(started.get("seconds", first.get("up_next", 7.0)))
	var mid := started
	if up_s >= 3.0:
		await get_tree().create_timer(maxf(up_s - 2.0, 0.5)).timeout
		mid = await _ask_state()
		if String(mid.get("mode", "")) != "up":
			return _fail("kitting up ended too early or stopped: %s" % mid.get("mode", ""), mid)
	var done := await _wait_mode("kitted", up_s + 6.0)
	if done.is_empty():
		return _fail("not kitted %.0f s after a %.1f s kit" % [up_s + 6.0, up_s], mid)
	var row: Variant = (net.shared("kit", {}) as Dictionary).get(str(multiplayer.get_unique_id()))
	if not row is Dictionary or String((row as Dictionary).get("s", "")) != "kitted":
		return _fail("not WANTED in the shared kit table", {"table": net.shared("kit", {})})
	await get_tree().create_timer(0.6).timeout
	view.call(&"toggle")
	await get_tree().create_timer(1.5).timeout
	var after := await _ask_state()
	if String(after.get("mode", "")) != "kitted" or float(after.get("lock_left", 0.0)) <= 0.0:
		return _fail("an early kit down was not refused: %s, lock_left %s" % [after.get("mode", ""),
			after.get("lock_left", 0)], after)
	return _pass("kitted after %.1f s, WANTED shared, early kit down refused (%.0f s left)" % [up_s,
		float(after.get("lock_left", 0.0))], after)


func _ask_state() -> Dictionary:
	var from := _states.size()
	net.request("kit", {"op": "state"})
	var t := 0.0
	while _states.size() <= from and t < WAIT:
		await get_tree().create_timer(0.2).timeout
		t += 0.2
	return _states.back() if _states.size() > from else {}


func _wait_mode(want: String, seconds: float) -> Dictionary:
	var t := 0.0
	while t < seconds:
		if not _states.is_empty() and String((_states.back() as Dictionary).get("mode", "")) == want:
			return _states.back()
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	var last := await _ask_state()
	return last if String(last.get("mode", "")) == want else {}


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
