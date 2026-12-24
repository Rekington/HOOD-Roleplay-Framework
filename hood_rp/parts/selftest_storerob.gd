extends Node
## Tester checks for the store robbery (J68; server modules/store_robbery.gd, client views/store_robbery.gd,
## docs/store_robbery.md), run by parts/selftest.gd through its has_check and run_check (prefix storerob_). MIT, by
## Rekington. Same shape as parts/selftest_surrender.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Nobody is robbed: the questions shown are made up here and never answered.
##
## Checks (CHECKS), in this order:
##   storerob_engine          the server's own checks (store_rob_selftest, ENGINE lists them) on scratch clerks, holds,
##                            stock and a scratch protecting gang; units of a real default shop's shelf go off and straight
##                            back, one as a shoplifted pile found outside after a robbery of the same stock (J20).
##   storerob_start_refused   store_rob {op: "start"} with no gun on a clerk: the server answers phase "" with a reason
##                            and no hold-up starts. Skipped while the feature is off.
##   storerob_choice_window   the gang question: ROB can be pressed, EXTORT is there, says coming soon and can't be; both
##                            are truly on screen (every node up to the window visible, opaque enough, with a size).
##   storerob_sure_window     the protected shop question names the gang, with YES and BACK OFF truly on screen; a
##                            message with phase "" closes it.
##   storerob_hint_key        the HUD hint is on screen and starts with the interact key as it is bound now.

const CHECKS := ["storerob_engine", "storerob_start_refused", "storerob_choice_window", "storerob_sure_window",
	"storerob_hint_key"]
## The server's checks (hood_rp_server modules/store_robbery.gd run_selftest), all required.
const ENGINE := ["start_rules", "talk_closes", "hostage_lines", "clerk_released", "protector_none", "protector_asks",
	"protector_ping", "stock_moves", "stock_out", "stock_shelf", "stock_walkout", "witness"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "store_robbery"
const WINDOW := &"hood_rp_store_rob"
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _engine: Array = []     # every store_rob_selftest_result, in order
var _messages: Array = []   # every store_rob from the server, in order


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("store_rob_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))
		net.on("store_rob", func(d: Variant) -> void:
			if d is Dictionary:
				_messages.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"storerob_engine":
			return await _check_engine()
		"storerob_start_refused":
			return await _check_start_refused()
		"storerob_choice_window":
			return await _check_choice()
		"storerob_sure_window":
			return await _check_sure()
		"storerob_hint_key":
			return await _check_hint()
	return _fail("unknown check " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("store_rob_selftest", {}):
		return _fail("could not ask store_rob_selftest (RP not active)")
	if not await _wait_for(func() -> bool: return _engine.size() > since, WAIT):
		return _fail("no store_rob_selftest_result within %.0f s" % WAIT)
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
	return _pass("the server's store robbery checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_start_refused() -> Dictionary:
	if not net.feature_on(FEATURE):
		return _skip("store_robbery is off on this server")
	var since := _messages.size()
	if not net.request("store_rob", {"op": "start"}):
		return _fail("could not ask store_rob (RP not active)")
	if not await _wait_for(func() -> bool: return _messages.size() > since, WAIT):
		return _fail("no answer to store_rob start within %.0f s" % WAIT)
	var d: Dictionary = _messages[since]
	if String(d.get("phase", "?")) != "" or String(d.get("why", "")) == "":
		return _fail("a hold-up started with no gun on a clerk", d)
	return _pass("no hold-up without a gun on a clerk (%s)" % d["why"], d)


func _check_choice() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/store_robbery.gd is not loaded")
	var w: Variant = await _show(view, {"phase": "choose", "ask": -1, "label": "Tester's shop", "gang": "", "seconds": 15.0})
	var rob := _shown(w, "Rob")
	var extort := _shown(w, "Extort")
	var data := {"rob": rob, "extort": extort}
	view.call(&"on_message", {"phase": ""})
	if not bool(rob["ok"]):
		return _fail("ROB is not on screen: %s" % rob["why"], data)
	if not bool(extort["ok"]):
		return _fail("EXTORT is not on screen: %s" % extort["why"], data)
	if bool(rob["disabled"]):
		return _fail("ROB can't be pressed", data)
	if net.feature_on("territory"):
		if bool(extort["disabled"]) or String(extort["text"]) != "EXTORT":
			return _fail("territory is on and EXTORT can't be pressed", data)
		return _pass("a gang member sees ROB and EXTORT", data)
	if not bool(extort["disabled"]) or not String(extort["text"]).to_lower().contains("coming soon"):
		return _fail("EXTORT is not greyed as coming soon", data)
	return _pass("a gang member sees ROB, and EXTORT greyed as coming soon", data)


func _check_sure() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/store_robbery.gd is not loaded")
	var w: Variant = await _show(view, {"phase": "sure", "ask": -1, "label": "Tester's shop", "gang": "Scratch Crew",
		"seconds": 15.0})
	var yes := _shown(w, "Yes")
	var no := _shown(w, "No")
	var named := false
	if w is Node:
		for l: Node in (w as Node).find_children("*", "Label", true, false):
			named = named or (l as Label).text.contains("Scratch Crew")
	# a pact with that gang: the window says what a yes costs, and that it is free once they are marked
	var plain := not bool(_shown(w, "Pact")["ok"])
	var costs: Array = []
	for free: bool in [false, true]:
		w = await _show(view, {"phase": "sure", "ask": -1, "label": "Tester's shop", "gang": "Scratch Crew", "seconds": 15.0,
			"pact": {"words": "alliance", "free": free}})
		var line: Node = (w as Node).find_child("Pact", true, false) if w is Node else null
		costs.append((line as Label).text if line is Label and bool(_shown(w, "Pact")["ok"]) else "")
	var data := {"yes": yes, "no": no, "named": named, "costs": costs}
	view.call(&"on_message", {"phase": ""})
	var closed: bool = await _wait_for(func() -> bool: return not _open(), 3.0)
	if not bool(yes["ok"]) or not bool(no["ok"]):
		return _fail("YES or BACK OFF is not on screen: %s %s" % [yes["why"], no["why"]], data)
	if not named:
		return _fail("the question does not name the protecting gang", data)
	if not plain or not String(costs[0]).contains("7 days") or not String(costs[1]).contains("for free"):
		return _fail("the pact line is wrong: %s" % [costs], data)
	if not closed:
		return _fail("the window stayed open after the hold-up was over", data)
	return _pass("a protected shop asks for a yes, names the gang, says what a pact costs, and closes when it is over", data)


func _check_hint() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/store_robbery.gd is not loaded")
	var binds: Object = Engine.get_meta(&"hood_rp_binds") if Engine.has_meta(&"hood_rp_binds") else null
	if binds == null:
		return _fail("parts/binds.gd is not loaded")
	var key := String(binds.call(&"guide_key", {"game": "interact"}))
	var label: Label = view.call(&"preview_hint", true)
	await _wait(0.5)
	var data := {"key": key, "text": label.text if label != null else "", "visible": label != null and label.visible,
		"size": str(label.size) if label != null else ""}
	view.call(&"preview_hint", false)
	if label == null or not bool(data["visible"]) or label.modulate.a < 0.05 or label.size.x < 1.0 or label.size.y < 1.0:
		return _fail("the hint is not on the HUD", data)
	if not String(data["text"]).begins_with(key + ":"):
		return _fail("the hint does not show the interact key %s" % key, data)
	return _pass("the hint reads \"%s\"" % data["text"], data)


# ------------------------------------------------------------------ helpers

## Shows a made-up question and gives the window time to lay out and fade in. The window, or null.
func _show(view: Object, message: Dictionary) -> Variant:
	view.call(&"on_message", message)
	await _wait_for(_open, 3.0)
	await _wait(0.8)
	return UIManager.find_window(WINDOW)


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
	var view: Variant = (views as Dictionary).get("store_robbery") if views is Dictionary else null
	return view as Object if view is Object and (view as Object).has_method(&"on_message") else null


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
