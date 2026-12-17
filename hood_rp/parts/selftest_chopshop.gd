extends Node
## Tester checks for the chop shop (J47; server modules/chop_shop.gd, client views/chop_shop.gd, docs/chop_shop.md),
## run by parts/selftest.gd through its has_check and run_check (prefix chop_). By Rekington. All rights reserved (private test build, see LICENSE). Same shape as
## parts/selftest_storerob.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## No car is touched: the window is shown with a made-up car and its buttons send nothing.
##
## Checks (CHECKS), in this order:
##   chop_engine         the server's own checks (chop_shop_selftest, ENGINE lists them) on scratch plate rows, a scratch
##                       shelf and scratch facts: stolen only, once per car, strip or dispose never both, levels,
##                       refusals, stock use, history without names, save and reload, real materials, values, the place.
##   chop_refused_away   chop_shop open and strip away from the shop are answered {ok: false, reason}.
##   chop_slice          the CHOP SHOP slice is registered on the Quick menu ring and left out away from the shop.
##   chop_window         a stolen car: its name, STRIP, DISPOSE, GETAWAY TUNE, SHOP PARTS and CLOSE are truly on screen
##                       and can be pressed (every node up to the window visible, opaque enough, with a size).
##   chop_window_refuse  a stripped car: the three choices are greyed, each with its reason on screen; with no car the
##                       window says so and shows no choice.
##   chop_dispose_sure   the first press on DISPOSE only asks; SHOP PARTS unfolds the shelf; CLOSE closes the window.

const CHECKS := ["chop_engine", "chop_refused_away", "chop_slice", "chop_window", "chop_window_refuse",
	"chop_dispose_sure"]
## The server's checks (hood_rp_server modules/chop_shop.gd run_selftest), all required.
const ENGINE := ["stolen_only", "trunk_and_pound", "once_strip", "once_dispose", "tune_levels", "tune_refusals",
	"stock_use", "history", "save_reload", "real_materials", "values", "place"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WINDOW := &"hood_rp_chop_shop"
const SLICE := "chop_shop"
const CHOICES := ["Strip", "Dispose", "Tune"]
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _engine: Array = []   # every chop_shop_selftest_result, in order
var _states: Array = []   # every chop_shop_state, in order


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("chop_shop_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))
		net.on("chop_shop_state", func(d: Variant) -> void:
			if d is Dictionary:
				_states.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"chop_engine":
			return await _check_engine()
		"chop_refused_away":
			return await _check_away()
		"chop_slice":
			return _check_slice()
		"chop_window":
			return await _check_window()
		"chop_window_refuse":
			return await _check_refuse()
		"chop_dispose_sure":
			return await _check_sure()
	return _fail("no chop shop check named " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("chop_shop_selftest", {}):
		return _fail("could not ask chop_shop_selftest (RP not active)")
	if not await _wait_for(func() -> bool: return _engine.size() > since, WAIT):
		return _fail("no chop_shop_selftest_result within %.0f s (server without modules/chop_shop.gd?)" % WAIT)
	var d: Dictionary = _engine[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String(r.get("name", "")))
		if not bool(r.get("ok", false)):
			return _fail("%s: %s" % [r.get("name", "?"), r.get("detail", "")], d)
	for want: String in ENGINE:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's chop shop checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_away() -> Dictionary:
	var view := _view()
	if view != null and bool(view.call(&"is_near")):
		return _skip("the tester stands at the chop shop")
	var reasons := PackedStringArray()
	for op: String in ["open", "strip"]:
		var since := _states.size()
		if not net.request("chop_shop", {"op": op, "car": "nothing"}):
			return _fail("could not send chop_shop (RP not active)")
		if not await _wait_for(func() -> bool: return _states.size() > since, WAIT):
			return _fail("no answer to chop_shop %s within %.0f s" % [op, WAIT])
		var d: Dictionary = _states[since]
		if bool(d.get("ok", true)) or String(d.get("reason", "")) == "":
			return _fail("chop_shop %s away from the shop was not refused" % op, d)
		reasons.append(String(d["reason"]))
	return _pass("open and strip away from the shop are refused (%s)" % ", ".join(reasons))


func _check_slice() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/chop_shop.gd is not loaded")
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if not menu is Object:
		return _fail("views/interact.gd is not loaded")
	var slices: Variant = (menu as Object).get(&"_slice_reg")
	if not slices is Dictionary or not (slices as Dictionary).has(SLICE):
		return _fail("no CHOP SHOP slice on the Quick menu")
	if bool(view.call(&"is_near")):
		return _skip("the tester stands at the chop shop")
	var shown: Array = []
	for depth: int in [0, 1]:
		shown.append_array((menu as Object).call(&"ring_ids", "top", depth))
	if shown.has(SLICE):
		return _fail("the CHOP SHOP slice shows away from the shop", {"shown": shown})
	return _pass("the CHOP SHOP slice is there, and hidden away from the shop", {"shown": shown})


func _check_window() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/chop_shop.gd is not loaded")
	var w: Variant = await _show(view, _made_up("", true))
	var data := {}
	var bad := PackedStringArray()
	for id: String in ["Car", "Strip", "StripLine", "Dispose", "DisposeLine", "Tune", "TuneLine", "Shelf", "Close"]:
		data[id] = _shown(w, id)
		if not bool(data[id]["ok"]):
			bad.append("%s: %s" % [id, data[id]["why"]])
		elif bool(data[id]["disabled"]):
			bad.append("%s can't be pressed" % id)
	await _hide(view)
	if not bad.is_empty():
		return _fail("not on screen: %s" % "; ".join(bad), data)
	if String(data["Car"]["text"]).to_lower() != "tester's sedan" or not String(data["StripLine"]["text"]).contains("3 Sheet Metal"):
		return _fail("the car or its parts are not named", data)
	return _pass("STRIP, DISPOSE, GETAWAY TUNE, SHOP PARTS and CLOSE are on screen", data)


func _check_refuse() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/chop_shop.gd is not loaded")
	var w: Variant = await _show(view, _made_up("Already stripped.", true))
	var data := {}
	var bad := PackedStringArray()
	for id: String in CHOICES:
		data[id] = _shown(w, id)
		data[id + "Line"] = _shown(w, id + "Line")
		if not bool(data[id]["ok"]) or not bool(data[id]["disabled"]):
			bad.append("%s is not greyed on screen %s" % [id, data[id]["why"]])
		if not bool(data[id + "Line"]["ok"]) or String(data[id + "Line"]["text"]) != hood.t("Already stripped."):
			bad.append("%s shows no reason %s" % [id, data[id + "Line"]["why"]])
	view.call(&"preview", _made_up("", false))
	await _wait(0.3)
	var empty := _shown(w, "Car")
	data["empty"] = empty
	if not bool(empty["ok"]) or w is Node and (w as Node).find_child("Strip", true, false) != null:
		bad.append("without a car the choices still show, or nothing says so %s" % empty["why"])
	await _hide(view)
	if not bad.is_empty():
		return _fail("; ".join(bad), data)
	return _pass("a stripped car greys the choices and says why; no car says so", data)


func _check_sure() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/chop_shop.gd is not loaded")
	var w: Variant = await _show(view, _made_up("", true))
	_press(w, "Dispose")
	await _wait(0.3)
	var dispose := _shown(w, "Dispose")
	_press(w, "Shelf")
	await _wait(0.3)
	var stock := _shown(w, "Stock")
	var still := _open()
	_press(w, "Close")
	var closed: bool = await _wait_for(func() -> bool: return not _open(), 3.0)
	await _hide(view)
	var data := {"dispose": dispose, "stock": stock, "closed": closed}
	if not still or not bool(dispose["ok"]) or not String(dispose["text"]).contains("SURE"):
		return _fail("the first press on DISPOSE does not ask", data)
	if not bool(stock["ok"]) or not String(stock["text"]).contains("4 Gear"):
		return _fail("SHOP PARTS does not show the shelf: %s" % stock["why"], data)
	if not closed:
		return _fail("CLOSE left the window open", data)
	return _pass("DISPOSE asks first, SHOP PARTS unfolds, CLOSE closes", data)


# ------------------------------------------------------------------ helpers

## A chop_shop_state with a made-up car (`why`: every choice refused with it), or with no car.
func _made_up(why: String, car: bool) -> Dictionary:
	var parts := [{"id": "sheet_metal", "name": "Sheet Metal", "count": 3}, {"id": "gear", "name": "Gear", "count": 2}]
	var tune := {"price": 750, "minutes": 10.0, "tier": 2, "driving": 3, "engineering": 2, "parts": parts}
	var d := {"ok": true, "reason": "" if car else "Park a stolen car in the bay.", "car": {}, "tune": tune,
		"stock": [{"id": "gear", "name": "Gear", "count": 4}]}
	if car:
		d["car"] = {"key": "selftest", "name": "Tester's Sedan", "how": "strip" if why != "" else "", "player_car": false}
		d["strip"] = {"why": why, "parts": parts}
		d["dispose"] = {"why": why, "pay": 30}
		tune["why"] = why
	return d


## Shows a made-up state and gives the window time to lay out and fade in. The window, or null.
func _show(view: Object, state: Dictionary) -> Variant:
	view.call(&"preview", state)
	await _wait_for(_open, 3.0)
	await _wait(0.8)
	return UIManager.find_window(WINDOW)


func _hide(view: Object) -> void:
	view.call(&"preview", {})
	await _wait_for(func() -> bool: return not _open(), 3.0)


func _press(w: Variant, id: String) -> void:
	var button: Node = (w as Node).find_child(id, true, false) if w is Node else null
	if button is BaseButton:
		(button as BaseButton).pressed.emit()


func _open() -> bool:
	var w: Variant = UIManager.find_window(WINDOW)
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


## Whether the button `id` is really drawn: every node from it up to the window is visible, not faded out and not zero
## sized, and it sits inside the screen (as _ring_shown in parts/selftest_interact.gd).
func _shown(w: Variant, id: String) -> Dictionary:
	var out := {"ok": false, "why": "", "text": "", "disabled": false, "chain": []}
	if not w is Node:
		out["why"] = "no window"
		return out
	var found := (w as Node).find_child(id, true, false) as Control
	if found == null:
		out["why"] = "no control named " + id
		return out
	out["text"] = str(found.get(&"text"))
	out["disabled"] = found is BaseButton and (found as BaseButton).disabled
	var why := ""
	var n: Node = found
	while n != null:
		if n is CanvasItem:
			var c := n as CanvasItem
			var size := str((n as Control).size) if n is Control else ""
			(out["chain"] as Array).append("%s visible=%s a=%.2f size=%s" % [n.name, c.visible, c.modulate.a, size])
			if why == "" and (not c.visible or c.modulate.a < 0.05):
				why = "%s hidden" % n.name
			if why == "" and n is Control and ((n as Control).size.x < 1.0 or (n as Control).size.y < 1.0):
				why = "%s has no size" % n.name
		if n == w:
			break
		n = n.get_parent()
	if why == "" and not get_viewport().get_visible_rect().intersects(found.get_global_rect()):
		why = "off screen at %s" % str(found.get_global_rect())
	out["ok"] = why == ""
	out["why"] = why
	return out


func _view() -> Object:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var view: Variant = (views as Dictionary).get("chop_shop") if views is Dictionary else null
	return view as Object if view is Object and (view as Object).has_method(&"preview") else null


func _wait_for(done: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not bool(done.call()):
		if Time.get_ticks_msec() > end:
			return false
		await _wait(0.1)
	return true


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
