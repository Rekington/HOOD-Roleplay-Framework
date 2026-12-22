extends Node
## Tester checks for medical records, treatment and the EMS call history (J50; server modules/medical.gd, client
## parts/medical.gd), run by parts/selftest.gd through has_check and run_check (prefix medical_). MIT, by Rekington.
## Docs: docs/medical.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check(). The
## windows are drawn from made up answers (parts/medical.gd `frozen`); nothing is treated, charged or paid.
##
## Checks (CHECKS):
##   medical_engine    the server's own checks (medical_selftest, ENGINE lists them) on scratch data.
##   medical_refused   live: our own record comes with only the allowed keys; another patient's record, the call history, a
##                     treatment and a bill that isn't ours are refused.
##   medical_window    Services, Medical record: an open bill, a paid and a free one, the Older page, an empty record; every
##                     row is on the screen and whole, Back goes one page at a time.
##   medical_bill      Economy, Bills: a treatment is a bill to press, and bills may be paid on our channel.
##   medical_staff     the F9 panel: the EMS CALLS part shows its lines inside the window.
##   medical_ems       (officer mode) the medic's pages in the Police app: patients, a patient down, up, being treated, their
##                     record, past calls; uses the walk of parts/selftest_phone_police.gd.

const CHECKS := ["medical_engine", "medical_refused", "medical_window", "medical_bill", "medical_staff", "medical_ems"]
## The server's checks (hood_rp_server modules/medical.gd run_selftest), all required.
const ENGINE := ["seen", "stored", "cap", "readers", "prices", "time", "farm", "pay", "restart", "calls"]
const ROW_KEYS := ["id", "what", "end", "by", "ago", "treat", "treat_by", "price", "state"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "medical"
const SCREEN := Vector2(320, 426)
const ADMIN_WINDOW := &"hood_rp_admin"
const POLICE_APP := "hood_rp_police"
const NAME := "Maximilian Featherstonehaugh of Brookhatten"
const WAIT := 10.0
const GAP := 0.6
const PART_VARS := ["_mine", "_ward", "_ward_ms", "_file", "_calls", "_ref"]

var hood
var net: Node
var _on := false
var _got := {"medical_selftest_result": [], "medical_record": [], "medical_result": []}


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	for channel: String in _got:
		var into: Array = _got[channel]
		net.on(channel, func(d: Variant) -> void:
			if d is Dictionary:
				into.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if _part() == null:
		return _fail("parts/medical.gd is not loaded")
	if not bool(_part().call(&"on")):
		return _skip("medical, ems or downed is off on the server")
	match check:
		"medical_engine":
			return await _check_engine()
		"medical_refused":
			return await _check_refused()
		"medical_bill":
			return await _check_bill()
	var kept := _keep()
	var out := {}
	match check:
		"medical_window":
			out = await _check_window()
		"medical_staff":
			out = await _check_staff()
		_:
			out = await _check_ems()
	_put_back(kept)
	return out


# ------------------------------------------------------------------ the server

func _check_engine() -> Dictionary:
	var answer := await _ask("medical_selftest", {}, "medical_selftest_result")
	if answer.is_empty():
		return _fail("no medical_selftest_result (server without modules/medical.gd?)")
	var seen: Array = []
	var bad := PackedStringArray()
	for r: Variant in answer.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(str((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			bad.append("%s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")])
	for want: String in ENGINE:
		if not seen.has(want):
			bad.append("the server did not run " + want)
	if not bad.is_empty():
		return _fail("; ".join(bad), answer)
	return _pass("the server's medical checks all pass: %s" % ", ".join(PackedStringArray(seen)), answer)


func _check_refused() -> Dictionary:
	var bad := PackedStringArray()
	var mine := await _ask("medical", {"op": "mine"}, "medical_record")
	if not mine.get("rows") is Array:
		bad.append("our own record did not come")
	else:
		for r: Dictionary in mine["rows"]:
			for key: String in r:
				if not ROW_KEYS.has(key):
					bad.append("a row has '%s'" % key)
	for ask: Dictionary in [{"op": "read", "ref": "m1"}, {"op": "read"}, {"op": "treat", "ref": "m1", "id": "gunshot"}, {"op": "calls"},
			{"op": "pay", "id": "m0"}]:
		var answer := await _ask("medical", ask, "medical_result")
		if answer.is_empty() or bool(answer.get("ok", true)) or str(answer.get("reason", "")) == "":
			bad.append("%s was not refused: %s" % [str(ask), str(answer)])
	if not bad.is_empty():
		return _fail("; ".join(bad), mine)
	return _pass("our own record came, everybody else's is refused", mine)


## One request and the next answer on `channel`, or {}.
func _ask(request: String, data: Dictionary, channel: String) -> Dictionary:
	await _wait(GAP)
	var into: Array = _got[channel]
	var since := into.size()
	if not net.request(request, data):
		return {}
	await _wait_for(func() -> bool: return into.size() > since, WAIT)
	return into[since] if into.size() > since else {}


# ------------------------------------------------------------------ the patient

func _check_window() -> Dictionary:
	var services := _piece("selftest_phone_services")
	var view := _meta(&"hood_rp_services")
	if services == null or view == null or _phone() == null:
		return _fail("no phone, or views/stats.gd or parts/selftest_phone_services.gd is not running")
	var part := _part()
	part.set(&"frozen", true)
	part.set(&"_mine", _record(12))
	var was_open := bool(_phone().get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(_phone().get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var bad: Array[String] = []
	var walked: Array = []
	await services.call(&"_open_app")
	if (services.call(&"_entry") as Dictionary).is_empty():
		return _fail("the Services app did not open")
	if (services.call(&"_list") as Node).get_node_or_null(^"Open_medical") == null:
		bad.append("no Medical record row on the first page")
	view.call(&"_show", "medical")
	await _frames(6)
	services.call(&"_look", "medical", bad, walked)
	_has(services.call(&"_list"), ["Pay in Economy, Bills.", "Gunshot wound", "$150 due", "$40 paid", "No charge", "Older"], "record", bad)
	if (services.call(&"_list") as Node).get_node_or_null(^"Older") == null:
		bad.append("no Older button")
	else:
		view.call(&"_show", "medical/older")
		await _frames(6)
		services.call(&"_look", "medical/older", bad, walked)
		_phone().call(&"_back_step")
		await _frames(6)
		services.call(&"_look", "medical", bad, walked)
	part.set(&"_mine", [])
	view.call(&"_refresh")
	await _frames(6)
	_has(services.call(&"_list"), ["Nothing on your record."], "empty", bad)
	_phone().call(&"_back_step")
	await _frames(6)
	services.call(&"_look", "", bad, walked)
	_phone().call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return _done(bad, "the record, Older and an empty record show, Back goes one page at a time", {"walked": walked})


func _check_bill() -> Dictionary:
	var app := _piece("bank_app")
	if app == null:
		return _fail("views/bank_app.gd is not loaded")
	var bad: Array[String] = []
	var channels: Array = (app.get_script() as Script).get_script_constant_map().get("PAY_CHANNELS", [])
	if not channels.has("medical"):
		bad.append("Bills does not send on our channel")
	var layer := CanvasLayer.new()
	var holder := VBoxContainer.new()
	holder.position = Vector2(8, 60)
	holder.custom_minimum_size = Vector2(300, 0)
	layer.add_child(holder)
	add_child(layer)
	var line: Control = app.call(&"_invoice_row", {"kind": "medical", "id": "selftest", "title": "EMS: Gunshot care",
		"sub": "The city gets this", "owed": 150, "left": 0, "warrant": false, "pay": {"channel": "medical", "data": {"op": "pay", "id": "m0"}}})
	holder.add_child(line)
	await _frames(4)
	if not line is Button or (line as Button).disabled:
		bad.append("the bill can't be pressed")
	if not line.is_visible_in_tree() or line.size.x < 100.0 or line.size.y < 30.0 or line.get_global_rect().end.x > SCREEN.x:
		bad.append("the bill is %s at %s" % [line.size, line.global_position])
	_has(holder, ["EMS: Gunshot care", "$150", "The city gets this"], "bill", bad)
	layer.queue_free()
	return _done(bad, "a treatment is a bill with its price, who gets it, and a press to pay")


# ------------------------------------------------------------------ staff

func _check_staff() -> Dictionary:
	var view := _piece("admin")
	if view == null:
		return _fail("views/admin.gd is not loaded")
	var was := [view.get(&"role"), view.get(&"ops"), view.get(&"_medical"), view.get(&"page")]
	view.set(&"role", "mod")
	view.set(&"ops", ["announce", "ems_calls"])
	view.set(&"held", true)
	hood.ui.open(ADMIN_WINDOW)
	await _wait(0.5)
	view.set(&"role", "mod")
	view.set(&"ops", ["announce", "ems_calls"])
	view.set(&"_medical", {"ems_calls": {"peer": 0, "rows": _call_list()}})
	view.call(&"show_page", "server")
	await _frames(8)
	var bad: Array[String] = []
	var window := UIManager.find_window(ADMIN_WINDOW) as Object
	if window == null or not bool(window.get(&"is_open")):
		bad.append("the F9 window did not open")
	else:
		var box := view.get(&"_box") as Control
		_has(box, ["EMS CALLS", "REFRESH"], "F9", bad)
		var lines := 0
		for l: Node in box.find_children("*", "Label", true, false):
			var label := l as Label
			if label.text.contains(NAME) or label.text.contains("Body bag"):
				lines += 1
				if label.size.x < 100.0 or label.size.y < 8.0 or label.get_global_rect().end.x > box.get_global_rect().end.x + 1.0:
					bad.append("'%s' is %s" % [label.text.left(30), label.size])
		if lines != _call_list().size():
			bad.append("%d of %d calls show" % [lines, _call_list().size()])
		var room := box.get_viewport_rect()
		if box.get_global_rect().end.y > room.end.y + 1.0 or box.get_global_rect().end.x > room.end.x + 1.0:
			bad.append("the window is off the screen: %s in %s" % [box.get_global_rect(), room])
	view.set(&"role", was[0])
	view.set(&"ops", was[1])
	view.set(&"_medical", was[2])
	view.set(&"page", was[3])
	hood.ui.close(ADMIN_WINDOW)
	view.set(&"held", false)
	return _done(bad, "the EMS calls show in the F9 panel")


# ------------------------------------------------------------------ the medic (officer mode)

func _check_ems() -> Dictionary:
	var police := _piece("selftest_phone_police")
	var view := _meta(&"hood_rp_police_view")
	var layout := _meta(&"hood_rp_phone")
	if police == null or view == null or layout == null or _phone() == null or not net.feature_on("police"):
		return _fail("no phone, or the Police app or its tester part is not running")
	var was_open := bool(_phone().get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(_phone().get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	layout.call(&"clear_came_from")
	_phone().call(&"show_page", &"menu")
	await _wait(0.1)
	layout.call(&"open_app", _phone(), POLICE_APP)
	await _wait(0.8)
	var kept: Array = police.call(&"_keep")
	var part := _part()
	var options := [{"id": "first_aid", "name": "First aid", "price": 0, "seconds": 4.0},
		{"id": "gunshot", "name": "Gunshot care", "price": 150, "seconds": 12.0}]
	var up := {"ref": "t1", "name": NAME, "what": "Gunshot wound", "down": false, "near": true, "left": 500, "options": options,
		"free": false, "doing": {}}
	var down: Dictionary = up.merged({"ref": "t2", "down": true, "options": []}, true)
	var busy: Dictionary = up.merged({"ref": "t3", "doing": {"name": "Gunshot care", "left": 12.0}}, true)
	var away: Dictionary = up.merged({"ref": "t4", "near": false}, true)
	var no_charge: Dictionary = up.merged({"ref": "t5", "free": true}, true)
	var bad: Array[String] = []
	var walked: Array = []
	part.set(&"frozen", true)
	part.set(&"_ward", [up, down, busy, away, no_charge])
	part.set(&"_calls", _call_list())
	for row: Array in [
			["ems", "", ["Patients", "Past calls"], "home"],
			["ems_patients", "", [NAME, "Treat", "Down"], "ems"],
			["ems_patient", "t1", ["Treatment", "First aid", "No charge", "Gunshot care", "$150", "Takes 12 s", "Medical record"], "ems_patients"],
			["ems_patient", "t2", ["Help them up first.", "Medical record"], "ems_patients"],
			["ems_patient", "t3", ["Gunshot care", "Stay next to them"], "ems_patients"],
			["ems_patient", "t4", ["Get closer to treat them."], "ems_patients"],
			["ems_patient", "t5", ["Gunshot care", "No charge"], "ems_patients"],
			["ems_patient", "gone", ["All done with this patient."], "ems_patients"],
			["ems_file", "t1", ["Gunshot wound"], "ems_patient"],
			["ems_calls", "", ["Revived", "Body bags", "Not helped"], "ems"]]:
		var what := "%s %s" % [row[0], row[1]]
		walked.append(what)
		part.set(&"_ref", row[1])
		part.set(&"_ward_ms", Time.get_ticks_msec())
		part.set(&"_file", {"ref": row[1], "name": NAME, "rows": _record(4)})
		if not bool(await police.call(&"_show", view, row[0], {})):
			bad.append("%s: real answers kept replacing the made up ones" % what)
			continue
		police.call(&"_fits", view, what, row[2], bad)
		_phone().call(&"_back_step")
		if String(view.get(&"_mode")) != String(row[3]):
			bad.append("Back on %s goes to '%s', want '%s'" % [what, view.get(&"_mode"), row[3]])
	police.call(&"_put_back", kept)
	view.call(&"go", "home")
	_phone().call(&"show_page", &"menu")
	net.request("police", {"op": "state"})
	if not was_open:
		UIManager.close(&"phone")
	return _done(bad, "%d medic screens show, fit and go back one at a time" % walked.size(), {"walked": walked})


# ------------------------------------------------------------------ made up answers

## n rows of a record, newest first: one open bill, one paid, the rest free or untreated.
func _record(n: int) -> Array:
	var out: Array = []
	for i in n:
		var r := {"id": "t%d" % i, "what": ["Gunshot wound", "Blow or cut", "Burns", "Collapsed"][i % 4], "end": "Revived", "by": NAME,
			"ago": 40 + i * 5000, "treat": "", "treat_by": ""}
		if i < 3:
			r.merge({"treat": ["Gunshot care", "Bandages", "First aid"][i], "treat_by": NAME, "price": [150, 40, 0][i],
				"state": ["open", "paid", "free"][i]}, true)
		elif i == 3:
			r.merge({"end": "Not treated", "by": ""}, true)
		out.append(r)
	return out


func _call_list() -> Array:
	var out: Array = []
	for i in 8:
		out.append({"kind": "bag" if i % 3 == 2 else "down", "name": NAME, "by": NAME if i % 3 != 1 else "",
			"end": ["Revived", "Nobody came", "Handed in"][i % 3], "seconds": 95 + i * 60, "ago": i * 4000})
	return out


# ------------------------------------------------------------------ helpers

## Every text of `wants` is on a label or a button under `root` that shows.
func _has(root: Node, wants: Array, what: String, bad: Array[String]) -> void:
	var texts: Array = []
	for kind: String in ["Label", "Button"]:
		for n: Node in root.find_children("*", kind, true, false):
			if (n as Control).is_visible_in_tree():
				texts.append(String(n.get(&"text")))
	for want: String in wants:
		if not texts.has(want) and not texts.has(hood.t(want)):
			bad.append("%s: no '%s'" % [what, want])


func _keep() -> Array:
	var out: Array = []
	for key: String in PART_VARS:
		out.append(_part().get(StringName(key)))
	return out


func _put_back(kept: Array) -> void:
	for i in PART_VARS.size():
		_part().set(StringName(PART_VARS[i]), kept[i])
	_part().set(&"frozen", false)
	_part().emit_signal(&"changed")


func _part() -> Object:
	return _meta(&"hood_rp_medical")


func _piece(piece: String) -> Object:
	var views: Variant = get_parent().get(&"views")
	return (views as Dictionary).get(piece) if views is Dictionary else null


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _phone() -> Object:
	return UIManager.find_window(&"phone") if UIManager != null else null


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait_for(ready: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if bool(ready.call()):
			return true
		await _wait(0.1)
	return bool(ready.call())


func _done(bad: Array[String], detail: String, data: Variant = {}) -> Dictionary:
	return _pass(detail, data) if bad.is_empty() else _fail("; ".join(PackedStringArray(bad)), data)


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
