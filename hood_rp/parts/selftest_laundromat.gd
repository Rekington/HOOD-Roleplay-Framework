extends Node
## Tester checks for the laundromat (J37; server modules/laundromat.gd, client views/laundromat.gd, docs/laundromat.md),
## run by parts/selftest.gd (prefix laundry_). By Rekington. All rights reserved (private test build, see LICENSE).
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Nothing is washed or paid: the rules run on scratch books and a scratch world save, the window shows made-up states and
## its buttons send nothing.
##
## Checks:
##   laundry_engine   laundry_selftest: the server's rules all pass (ENGINE). Also with the switches off.
##   laundry_refused  every request from outside the laundromat, or with a made-up bag, is refused and costs nothing.
##                    Off: the server says so.
##   laundry_clothes  the tint goes on the soiled piece only, comes off again, and leaves a piece with its own colour alone.
##   laundry_window   home: clothes, WASH, FOLD, a bag, the offer. Every control is on the screen and asks for the right thing.
##   laundry_run      the staff page: prices within their limits, linen.
##   laundry_back     the back room: amounts stop at the room that is left; it rests, needs books, or is full, and says so.

const CHECKS := ["laundry_engine", "laundry_refused", "laundry_clothes", "laundry_window", "laundry_run", "laundry_back"]
const ENGINE := ["shares", "cap", "friends", "turnover", "refused", "dirty_only", "crash", "chaos", "rest", "trace", "soil", "linen",
	"books", "config", "wired"]
const FEATURE := "laundromat"
const VIEW_META := &"hood_rp_laundromat"
const WINDOW := &"hood_rp_laundromat"
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 10.0
const LONG := "Alexandria Wolfeschlegelstein"

var hood
var net: Node
var _on := false
var _engine: Array = []
var _states: Array = []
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
	for pair: Array in [["laundry_selftest_result", _engine], ["laundry_state", _states], ["laundry_result", _answers]]:
		var list: Array = pair[1]
		net.on(String(pair[0]), func(d: Variant) -> void:
			if d is Dictionary:
				list.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	match check:
		"laundry_engine":
			return await _check_engine()
		"laundry_refused":
			return await _check_refused()
		"laundry_clothes":
			return _check_clothes()
		"laundry_window":
			return await _check_window()
		"laundry_run":
			return await _check_run()
		"laundry_back":
			return await _check_back()
	return _fail("no laundry check named " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("laundry_selftest", {}):
		return _fail("could not ask laundry_selftest (RP not active)")
	if not await _wait_for(func() -> bool: return _engine.size() > since, WAIT):
		return _fail("no laundry_selftest_result within %.0f s (server without modules/laundromat.gd?)" % WAIT)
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
	return _pass("the laundromat's rules all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_refused() -> Dictionary:
	var since := _states.size()
	if not net.request("laundry", {"op": "state"}):
		return _fail("could not ask laundry (RP not active)")
	if not await _wait_for(func() -> bool: return _states.size() > since, WAIT):
		return _fail("no laundry_state within %.0f s" % WAIT)
	var first: Dictionary = _states[since]
	if not net.feature_on(FEATURE):
		if bool(first.get("ok", true)):
			return _fail("the laundromat is off and the server still answers", first)
		return _pass("off: the server says the machines are off")
	if bool(first.get("ok", false)):
		return _skip("the tester stands in the laundromat")
	var player = hood.player()
	var before: int = GameState.cash_count(player) if player != null else 0
	for ask: Dictionary in [{"op": "wash"}, {"op": "fold"}, {"op": "rate", "rate": 100}, {"op": "linen_buy", "amount": -5}, {"op": "linen_load"},
			{"op": "linen_fold"}, {"op": "offer", "to": 1, "amount": 2000}, {"op": "agree"}, {"op": "fetch", "id": "w1"},
			{"op": "fetch", "id": 7}]:
		await _wait(0.5)
		since = _answers.size()
		net.request("laundry", ask)
		var from := since
		if not await _wait_for(func() -> bool: return _answers.size() > from, WAIT):
			return _fail("no laundry_result for %s" % str(ask))
		if bool((_answers[from] as Dictionary).get("ok", true)):
			return _fail("%s was not refused" % str(ask), _answers[from])
	var after: int = GameState.cash_count(player) if player != null else 0
	if after != before:
		return _fail("the refusals changed the pocket cash from %d to %d" % [before, after])
	return _pass("nothing can be washed, offered or fetched from outside")


func _check_clothes() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/laundromat.gd is not loaded")
	var pieces := [{"slot": &"2", "tint": Color.WHITE}, {"slot": &"3", "tint": Color.WHITE}, {"slot": &"5", "tint": Color.RED}]
	var on: Array = view.call(&"tinted", pieces, {"2": 3, "5": 1})
	var off: Array = view.call(&"tinted", on, {})
	var data := {"on": on, "off": off}
	if on[0]["tint"] == Color.WHITE or on[1]["tint"] != Color.WHITE or on[2]["tint"] != Color.RED:
		return _fail("the wrong piece is tinted", data)
	if off != pieces:
		return _fail("washing leaves a tint", data)
	var shared: Variant = net.shared("laundry_soil", {})
	if not net.feature_on(FEATURE) and shared is Dictionary and not (shared as Dictionary).is_empty():
		return _fail("off, and the server still says who is dirty", shared)
	return _pass("only the soiled piece is tinted, and it comes off", data)


func _check_window() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/laundromat.gd is not loaded")
	var data := {}
	var bad := PackedStringArray()
	var w: Variant = await _show(view, _made_up({}), "home")
	_want(w, ["Machines", "Piece0", "Piece1", "DoWash", "Run", "BackRoom", "Close"], data, bad)
	if not String(_shown(w, "DoWash")["text"]).contains("85") or not String(_shown(w, "Piece0")["text"]).contains(hood.t("blood on it")):
		bad.append("the price or the state of the clothes is not shown")
	await _sends(view, w, "DoWash", {"op": "wash"}, bad)
	await _again(view, {"wash": {"ready": true, "left": 0}, "step": {}}, "home")
	_want(w, ["Fold"], data, bad)
	await _sends(view, w, "Fold", {"op": "fold"}, bad)
	await _again(view, {"wash": {"ready": false, "left": 200}, "step": {"op": "fetch", "left": 5.0}}, "home")
	_want(w, ["Step", "Stop", "Wash"], data, bad)
	if not String(_shown(w, "Wash")["text"]).contains("4 min"):
		bad.append("200 s left reads: %s" % _shown(w, "Wash")["text"])
	await _sends(view, w, "Stop", {"op": "stop"}, bad)
	await _again(view, {"ask": {"amount": 2000, "back": 1300, "left": 30}, "bags": [{"id": "w1", "ready": true, "left": 0, "amount": 500},
		{"id": "w2", "ready": false, "left": 600, "amount": 650}]}, "home")
	_want(w, ["Ask", "Agree", "Refuse", "Bag_w1", "Bag_w2"], data, bad)
	await _sends(view, w, "Bag_w1", {"op": "fetch", "id": "w1"}, bad)
	await _sends(view, w, "Agree", {"op": "agree"}, bad)
	await _sends(view, w, "Refuse", {"op": "refuse"}, bad)
	view.call(&"preview", {"ok": true, "open_now": false, "clothes": [], "busy": 0, "machines": 4}, "back")
	await _wait(0.3)
	_want(w, ["Nothing", "Closed", "Close"], data, bad)
	for id: String in ["Run", "BackRoom", "Amount"]:
		if bool(_shown(w, id)["ok"]):
			bad.append("a customer sees %s" % id)
	_press(w, "Close")
	if not await _wait_for(func() -> bool: return not _open(), 3.0):
		bad.append("CLOSE left the window open")
	return await _end(view, bad, data, "washing, folding, the offer and the bags are on screen and ask for the right thing")


func _check_run() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/laundromat.gd is not loaded")
	var data := {}
	var bad := PackedStringArray()
	var w: Variant = await _show(view, _made_up({}), "home")
	_press(w, "Run")
	await _wait(0.3)
	_want(w, ["Rate", "Lower", "Higher", "Linen", "LinenRuns", "LinenFold", "LinenLoad", "LinenBuy", "Back", "Close"], data, bad)
	await _sends(view, w, "Higher", {"op": "rate", "rate": 110}, bad)
	await _sends(view, w, "Lower", {"op": "rate", "rate": 90}, bad)
	await _sends(view, w, "LinenFold", {"op": "linen_fold"}, bad)
	await _sends(view, w, "LinenLoad", {"op": "linen_load"}, bad)
	await _sends(view, w, "LinenBuy", {"op": "linen_buy", "amount": 1}, bad)
	var staff: Dictionary = (_made_up({})["staff"] as Dictionary).duplicate()
	staff.merge({"rate": 150, "coming": 1, "till": false, "stock": false}, true)
	await _again(view, {"staff": staff}, "run")
	_want(w, ["Coming", "Back"], data, bad)
	if not bool(_shown(w, "Higher")["disabled"]):
		bad.append("the price goes over its limit")
	for id: String in ["LinenBuy", "LinenLoad", "LinenFold"]:
		if bool(_shown(w, id)["ok"]):
			bad.append("without the right %s still shows" % id)
	return await _end(view, bad, data, "prices stop at their limits, linen shows only to who may")


func _check_back() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/laundromat.gd is not loaded")
	var data := {}
	var bad := PackedStringArray()
	var w: Variant = await _show(view, _made_up({}), "back")
	_want(w, ["Turnover", "Room", "Amount", "Less", "More", "Ask_7", "Ask_8", "Back", "Close"], data, bad)
	if not bool(_shown(w, "Less")["disabled"]):
		bad.append("LESS goes under the smallest bag")
	for i in 12:
		_press(w, "More")
		await _wait(0.1)
	await _sends(view, w, "Ask_7", {"op": "offer", "to": 7, "amount": 740}, bad)   # $750 of room, in steps of $20
	if not bool(_shown(w, "More")["disabled"]):
		bad.append("MORE goes over the room that is left")
	var back: Dictionary = _made_up({})["back"]
	for row: Array in [["Rests", {"rests": true}], ["Needs", {"turnover": 100, "left": 0}], ["Full", {"left": 0}]]:
		var b: Dictionary = back.duplicate()
		b.merge(row[1], true)
		await _again(view, {"back": b}, "back")
		_want(w, [String(row[0]), "Back"], data, bad)
		if bool(_shown(w, "Ask_7")["ok"]):
			bad.append("%s: an offer can still be made" % row[0])
	return await _end(view, bad, data, "amounts stay in the room that is left, and it says why when there is none")


# ------------------------------------------------------------------ helpers

## A laundry_state with everything in it, and `more` over it.
func _made_up(more: Dictionary) -> Dictionary:
	var out := {"ok": true, "open_now": true, "owned": true, "busy": 2, "machines": 4,
		"clothes": [{"name": "Retired Corner Store Jacket", "level": 3}, {"name": "Jeans", "level": 1}],
		"job": {"kind": "blood", "price": 85, "minutes": 10},
		"staff": {"stock": true, "prices": true, "till": true, "rate": 100, "low": 80, "high": 150, "clean": 40, "dirty": 30, "load": 10,
			"soap": 50, "ready": 1, "running": 1, "pack_sets": 10, "pack_price": 400, "coming": 0},
		"back": {"left": 750, "turnover": 3000, "needs": 2000, "rests": false, "low": 200, "high": 2000, "step": 20, "own": 25, "cust": 65,
			"near": [{"peer": 7, "name": LONG}, {"peer": 8, "name": "???"}]}}
	out.merge(more, true)
	return out


func _again(view: Object, more: Dictionary, page: String) -> void:
	view.call(&"preview", _made_up(more), page)
	await _wait(0.3)


## Presses a button: it must ask the server for exactly this, once.
func _sends(view: Object, w: Variant, id: String, want: Dictionary, bad: PackedStringArray) -> void:
	var before: int = (view.call(&"preview_sent") as Array).size()
	_press(w, id)
	await _wait(0.1)
	var sent: Array = view.call(&"preview_sent")
	if sent.size() != before + 1 or sent[-1] != want:
		bad.append("%s sends %s" % [id, str(sent.slice(before))])


func _end(view: Object, bad: PackedStringArray, data: Dictionary, good: String) -> Dictionary:
	view.call(&"preview", {})
	await _wait_for(func() -> bool: return not _open(), 3.0)
	return _pass(good, data) if bad.is_empty() else _fail("; ".join(bad), data)


func _want(w: Variant, ids: Array, data: Dictionary, bad: PackedStringArray) -> void:
	for id: String in ids:
		var seen := _shown(w, id)
		data[id] = seen
		if not bool(seen["ok"]):
			bad.append("%s: %s" % [id, seen["why"]])


func _show(view: Object, state: Dictionary, page: String) -> Variant:
	view.call(&"preview", state, page)
	await _wait_for(_open, 3.0)
	await _wait(0.8)
	return UIManager.find_window(WINDOW)


func _press(w: Variant, id: String) -> void:
	var button: Node = (w as Node).find_child(id, true, false) if w is Node else null
	if button is BaseButton and not (button as BaseButton).disabled:
		(button as BaseButton).pressed.emit()


func _open() -> bool:
	var w: Variant = UIManager.find_window(WINDOW)
	return w is Object and is_instance_valid(w) and bool((w as Object).get(&"is_open"))


## Is the control really drawn: visible up to the window, not faded out, not zero sized, wholly inside the screen?
func _shown(w: Variant, id: String) -> Dictionary:
	var out := {"ok": false, "why": "", "text": "", "disabled": false}
	if not w is Node:
		out["why"] = "no window"
		return out
	var found := (w as Node).find_child(id, true, false) as Control
	if found == null:
		out["why"] = "not there"
		return out
	out["text"] = str(found.get(&"text"))
	out["disabled"] = found is BaseButton and (found as BaseButton).disabled
	var why := ""
	var n: Node = found
	while n != null and why == "":
		if n is CanvasItem and (not (n as CanvasItem).visible or (n as CanvasItem).modulate.a < 0.05):
			why = "%s hidden" % n.name
		elif n is Control and ((n as Control).size.x < 1.0 or (n as Control).size.y < 1.0):
			why = "%s has no size" % n.name
		if n == w:
			break
		n = n.get_parent()
	if why == "" and not get_viewport().get_visible_rect().encloses(found.get_global_rect()):
		why = "off screen at %s" % str(found.get_global_rect())
	out["ok"] = why == ""
	out["why"] = why
	return out


func _view() -> Object:
	var view: Variant = Engine.get_meta(VIEW_META) if Engine.has_meta(VIEW_META) else null
	return view as Object if view is Object and is_instance_valid(view) else null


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
