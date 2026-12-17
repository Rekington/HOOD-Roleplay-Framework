extends Node
## Medical records, treatment and the EMS call history, client side (J50, feature switch `medical`; server: hood_rp_server
## modules/medical.gd, design in docs/medical.md). By Rekington. All rights reserved (private test build, see LICENSE). Keeps the server's answers and turns them into rows;
## it draws nothing itself and decides nothing. Engine meta `hood_rp_medical`.
##
## Used by views/stats.gd (the patient's own record: patient_rows), views/ems.gd (a medic's patients, their record and past
## calls: ems_rows and ems_screen, modes ems_patients, ems_patient, ems_file, ems_calls) and views/admin.gd (staff:
## staff_lines). A row is {title, value, colour, action, detail}, the shape of views/police.gd screen().
##
## Requests: `medical` {op: mine | ward | read {ref} | treat {ref, id} | calls}. Bills are paid in Economy (views/bank_app.gd).

## An answer came: the page that shows it draws again.
signal changed

const FEATURE := "medical"
const WARD_EVERY_MS := 1500
const ASK_EVERY_MS := 8000
## Rows shown before the rest goes behind Older.
const FIRST := 6
## The calls a medic can look back on.
const CALLS_SHOWN := 24
const GOOD := Color(0.36, 0.86, 0.46)
const BAD := Color(0.86, 0.33, 0.30)
const YELLOW := Color(0.98, 0.80, 0.16)
const PLAIN := Color(0.92, 0.92, 0.86)
const DIM := Color(0.62, 0.62, 0.58)

var hood
var net: Node
var frozen := false        # parts/selftest_medical.gd: keep what is shown, ask and take nothing
var _mine: Variant = null  # the last medical_record rows, null = none came yet
var _ward: Array = []      # the last medical_ward patients
var _ward_ms := 0
var _file := {}            # the last medical_file, or {ref, why}
var _calls: Variant = null # the last medical_calls rows
var _ref := ""             # the patient whose page is open
var _asked := {}           # op -> ticks ms


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	Engine.set_meta(&"hood_rp_medical", self)
	net.on("medical_record", func(d: Variant) -> void:
		if _takes(d, "rows"):
			_mine = d["rows"]
			changed.emit())
	net.on("medical_ward", func(d: Variant) -> void:
		if _takes(d, "patients"):
			_ward = d["patients"]
			_ward_ms = Time.get_ticks_msec()
			_tell_ems())
	net.on("medical_file", func(d: Variant) -> void:
		if _takes(d, "rows"):
			_file = d
			_tell_ems())
	net.on("medical_calls", func(d: Variant) -> void:
		if _takes(d, "calls"):
			_calls = d["calls"]
			_tell_ems())
	net.on("medical_result", _on_result)
	net.active_changed.connect(func(_on_now: bool) -> void:
		_mine = null
		_ward = []
		_file = {}
		_calls = null
		_asked = {}
		changed.emit())


func _exit_tree() -> void:
	if Engine.has_meta(&"hood_rp_medical") and Engine.get_meta(&"hood_rp_medical") == self:
		Engine.remove_meta(&"hood_rp_medical")


func on() -> bool:
	return net.active and net.feature_on(FEATURE) and net.feature_on("downed") and net.feature_on("ems")


func _takes(d: Variant, key: String) -> bool:
	return not frozen and d is Dictionary and (d as Dictionary).get(key) is Array


func _on_result(d: Variant) -> void:
	if frozen or not d is Dictionary:
		return
	var reason := str((d as Dictionary).get("reason", ""))
	if reason == "":
		return
	hood.ui.toast(hood.t(reason), 1 if bool((d as Dictionary).get("ok", false)) else 2)
	if _file.is_empty() and _ref != "":
		_file = {"ref": _ref, "why": reason}
	_tell_ems()


func _ask(op: String, every_ms: int, extra := {}) -> void:
	var now := Time.get_ticks_msec()
	if frozen or not on() or now - int(_asked.get(op, -100000)) < every_ms:
		return
	_asked[op] = now
	var data := {"op": op}
	data.merge(extra)
	net.request("medical", data)


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _tell_ems() -> void:
	var police := _meta(&"hood_rp_police_view")
	if police != null:
		police.call(&"refresh")


func _go(mode: String) -> void:
	var police := _meta(&"hood_rp_police_view")
	if police != null:
		police.call(&"go", mode)


# ------------------------------------------------------------------ a record as rows

## Real seconds as words.
func ago(seconds: int) -> String:
	if seconds < 60:
		return hood.t("Just now")
	if seconds < 3600:
		return hood.t("%d min ago") % (seconds / 60)
	if seconds < 172800:
		return hood.t("%d h ago") % (seconds / 3600)
	return hood.t("%d days ago") % (seconds / 86400)


func record_rows(rows: Array) -> Array:
	var out: Array = []
	for r: Variant in rows:
		if not r is Dictionary:
			continue
		var d: Dictionary = r
		var lines := PackedStringArray()
		var end := str(d.get("end", ""))
		var by := str(d.get("by", ""))
		if end == "":
			lines.append(hood.t("Down now"))
		else:
			lines.append(hood.t("%s by %s") % [hood.t(end), by] if by != "" else hood.t(end))
		var treat := str(d.get("treat", ""))
		if treat != "":
			lines.append(hood.t("%s by %s") % [hood.t(treat), str(d.get("treat_by", ""))])
		lines.append(ago(int(d.get("ago", 0))))
		var value := ""
		var colour := PLAIN
		match str(d.get("state", "")):
			"open":
				value = hood.t("%s due") % GameState.format_money(int(d.get("price", 0)))
				colour = YELLOW
			"paid":
				value = hood.t("%s paid") % GameState.format_money(int(d.get("price", 0)))
				colour = GOOD
			"free":
				value = hood.t("No charge")
				colour = DIM
		out.append(_row(hood.t(str(d.get("what", ""))), value, colour, Callable(), ", ".join(lines)))
	return out


func _row(title: String, value := "", colour := PLAIN, action := Callable(), detail := "") -> Dictionary:
	return {"title": title, "value": value, "colour": colour, "action": action, "detail": detail}


func _para(text: String) -> Dictionary:
	return {"style": "para", "title": hood.t(text)}


## F9 (views/admin.gd): a player's record, or the calls, one line each.
func staff_lines(op: String, rows: Array) -> Array:
	var made := record_rows(rows) if op == "medical" else call_rows(rows)
	return made.map(func(r: Dictionary) -> String:
		return "%s   %s%s" % [r["title"], String(r["value"]) + "   " if String(r["value"]) != "" else "", r["detail"]])


# ------------------------------------------------------------------ the patient (views/stats.gd, Services)

func open_mine() -> void:
	_asked.erase("mine")
	_ask("mine", 0)


## The rows of the Medical record page: the newest first; `older`: what is behind the Older button.
func patient_rows(older: bool) -> Array:
	_ask("mine", ASK_EVERY_MS)
	if not _mine is Array:
		return []
	var rows := record_rows(_mine)
	return rows.slice(FIRST) if older else rows.slice(0, FIRST)


## "" or the line the page shows over or instead of its rows.
func patient_note() -> String:
	if not _mine is Array:
		return "Asking for your record..."
	if (_mine as Array).is_empty():
		return "Nothing on your record."
	if (_mine as Array).any(func(r: Variant) -> bool: return r is Dictionary and str(r.get("state", "")) == "open"):
		return "Pay in Economy, Bills."
	return ""


func older_count() -> int:
	return maxi((_mine as Array).size() - FIRST, 0) if _mine is Array else 0


# ------------------------------------------------------------------ the medic (views/ems.gd, in the Police app)

## The two rows on the EMS screen while on duty.
func ems_rows() -> Array:
	if not on():
		return []
	_ask("ward", WARD_EVERY_MS * 2)
	return [_row(hood.t("Patients"), str(_ward.size()) if not _ward.is_empty() else "", BAD, _go.bind("ems_patients")),
		_row(hood.t("Past calls"), "", PLAIN, _open_calls)]


func handles(mode: String) -> bool:
	return mode in ["ems_patients", "ems_patient", "ems_file", "ems_calls"]


## Where the phone's back button goes from one of our screens.
func back(mode: String) -> String:
	return String({"ems_patient": "ems_patients", "ems_file": "ems_patient"}.get(mode, "ems"))


func ems_screen(mode: String) -> Dictionary:
	if not on():
		return {"title": hood.t("EMS"), "rows": [_para("There are no medical records on this server.")]}
	match mode:
		"ems_patient":
			return _patient_page()
		"ems_file":
			return _file_page()
		"ems_calls":
			return _calls_page()
	return _ward_page()


func _ward_page() -> Dictionary:
	_ask("ward", WARD_EVERY_MS)
	var rows: Array = []
	for p: Dictionary in _ward:
		var down := bool(p.get("down", false))
		rows.append(_row(str(p.get("name", "?")), hood.t("Down") if down else hood.t("Treat"), BAD if down else GOOD,
			_open_patient.bind(str(p.get("ref", ""))), hood.t(str(p.get("what", "")))))
	if rows.is_empty():
		rows.append(_para("No patients. Get someone up, then treat them here."))
	return {"title": hood.t("Patients"), "rows": rows}


func _patient() -> Dictionary:
	for p: Dictionary in _ward:
		if str(p.get("ref", "")) == _ref:
			return p
	return {}


func _open_patient(ref: String) -> void:
	_ref = ref
	_file = {}
	_go("ems_patient")


func _patient_page() -> Dictionary:
	_ask("ward", WARD_EVERY_MS)
	var p := _patient()
	if p.is_empty():
		return {"title": hood.t("Patient"), "rows": [_para("All done with this patient.")]}
	var rows: Array = [_row(hood.t(str(p.get("what", ""))), hood.t("Down") if bool(p.get("down", false)) else "", BAD)]
	var doing: Dictionary = p.get("doing", {})
	if bool(p.get("down", false)):
		rows.append(_para("Help them up first."))
	elif not doing.is_empty():
		var left := maxf(float(doing.get("left", 0.0)) - (Time.get_ticks_msec() - _ward_ms) / 1000.0, 0.0)
		rows.append(_row(hood.t(str(doing.get("name", ""))), hood.t("%d s") % ceili(left), YELLOW, Callable(), hood.t("Stay next to them")))
	elif not bool(p.get("near", false)):
		rows.append(_para("Get closer to treat them."))
	else:
		rows.append({"style": "head", "title": hood.t("Treatment")})
		for t: Dictionary in p.get("options", []):
			var price := int(t.get("price", 0))
			var free_now: bool = price <= 0 or bool(p.get("free", false))
			rows.append(_row(hood.t(str(t.get("name", ""))), hood.t("No charge") if free_now else GameState.format_money(price),
				DIM if free_now else YELLOW, _treat.bind(str(t.get("id", ""))), hood.t("Takes %d s") % int(t.get("seconds", 0))))
		if not bool(p.get("free", false)):
			rows.append(_para("The city bills them. Nobody has to pay to be helped."))
	if bool(p.get("near", false)):
		rows.append(_row(hood.t("Medical record"), "", PLAIN, _read))
	return {"title": str(p.get("name", "?")), "rows": rows}


func _treat(id: String) -> void:
	_asked.erase("treat")
	_ask("treat", 0, {"ref": _ref, "id": id})


func _read() -> void:
	_file = {}
	_asked.erase("read")
	_ask("read", 0, {"ref": _ref})
	_go("ems_file")


func _file_page() -> Dictionary:
	if str(_file.get("ref", "-")) != _ref:
		return {"title": hood.t("Medical record"), "rows": [_para("Asking for the record...")]}
	if _file.has("why"):
		return {"title": hood.t("Medical record"), "rows": [_para(str(_file["why"]))]}
	var rows := record_rows(_file.get("rows", []))
	for r: Dictionary in rows:
		r["group"] = r["title"]
	if rows.is_empty():
		rows.append(_para("Nothing on their record."))
	return {"title": str(_file.get("name", "")), "rows": _grouped(rows)}


func _open_calls() -> void:
	_asked.erase("calls")
	_ask("calls", 0)
	_go("ems_calls")


func call_rows(rows: Array) -> Array:
	var out: Array = []
	for c: Variant in rows:
		if not c is Dictionary:
			continue
		var d: Dictionary = c
		var end := str(d.get("end", ""))
		var by := str(d.get("by", ""))
		var bag := str(d.get("kind", "")) == "bag"
		var good := end in ["Revived", "Handed in"]
		var lines := PackedStringArray()
		if by != "":
			lines.append(hood.t("By %s") % by)
		if end != "" and int(d.get("seconds", 0)) > 0:
			lines.append(hood.t("after %d s") % int(d["seconds"]) if int(d["seconds"]) < 120 \
				else hood.t("after %d min") % (int(d["seconds"]) / 60))
		lines.append(ago(int(d.get("ago", 0))))
		var r := _row(hood.t("Body bag") if bag else str(d.get("name", "?")), hood.t(end) if end != "" else hood.t("Open"),
			GOOD if good else (YELLOW if end == "" else BAD), Callable(), ", ".join(lines))
		r["group"] = hood.t("Body bags") if bag else (hood.t("Open") if end == "" else (hood.t("Revived") if good else hood.t("Not helped")))
		out.append(r)
	return out


func _calls_page() -> Dictionary:
	_ask("calls", ASK_EVERY_MS)
	if not _calls is Array:
		return {"title": hood.t("Past calls"), "rows": [_para("Calling the station...")]}
	var rows := call_rows((_calls as Array).slice(0, CALLS_SHOWN))
	if rows.is_empty():
		rows.append(_para("No calls yet."))
	return {"title": hood.t("Past calls"), "rows": _grouped(rows)}


## Long lists: one button per group first (views/police.gd).
func _grouped(rows: Array) -> Array:
	var police := _meta(&"hood_rp_police_view")
	return police.call(&"_grouped", rows) if police != null else rows
