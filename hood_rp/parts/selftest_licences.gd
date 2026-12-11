extends Node
## Tester checks for the weapon and tool licences (server modules/careers.gd, data/weapon_licences.gd; design in
## docs/careers.md "Weapon and tool licences"), run by parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as
## parts/selftest_jobcore.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Skips while `careers` is off (and the Dark web ones while `darkweb` is off).
##
## Checks:
##   weapons_careers_rows        (normal) careers_state `weapons` holds pistol, shotgun, rifle at levels 1, 2, 3 on
##                               the legal line, and nothing of the illegal line shows in Careers.
##   weapons_ladder              (normal) a legal level is never `available` while the one before it is not held
##                               (setting `ladder`, default on; a staff give can break the order, then it skips).
##   weapons_illegal_not_city    (normal) licence_buy {licence: "terror"} in Careers is refused ("isn't sold by the
##                               city"), no money taken.
##   weapons_darkweb_rows        (normal) weapon_licences_get answers explosives, terror, safecracking at levels 4-6.
##   weapons_police_refused      (officer) weapon_licences_get is refused for police ("Police can't buy here.").
##   weapons_radio_perk          (both) the street radio perk of the top illegal level (server modules/radio.gd):
##                               normal: the Dark web's Safecracking row names the radio perk (skipped with darkweb
##                               off). Both: radio_state `street` says whether the server lets this character use a
##                               street radio; police never (officer mode must say false), and no radio that is not
##                               a street radio ever lists the CREW channel, nor a street radio anything but CREW.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["weapons_careers_rows", "weapons_ladder", "weapons_illegal_not_city", "weapons_darkweb_rows",
	"weapons_police_refused", "weapons_radio_perk"]
const MODE_ARG := "--hood-rp-selftest-mode="
const CREW := "crew"
const SELFTEST_ARG := "--hood-rp-selftest="
const LEGAL := ["pistol", "shotgun", "rifle"]
const ILLEGAL := ["explosives", "terror", "safecracking"]
const WAIT := 10.0

var hood
var net: Node
var _on := false
var _mode := "normal"
var _radio: Array = []       # every radio_state
var _careers: Array = []     # every careers_state
var _results: Array = []     # every careers_result
var _dark: Array = []        # every weapon_licences


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
		elif arg.begins_with(MODE_ARG):
			_mode = arg.trim_prefix(MODE_ARG).strip_edges()
	if not _on:
		return
	net.on("radio_state", func(d: Variant) -> void:
		if d is Dictionary:
			_radio.append((d as Dictionary).duplicate(true)))
	net.on("careers_state", func(d: Variant) -> void:
		if d is Dictionary:
			_careers.append((d as Dictionary).duplicate(true)))
	net.on("careers_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append((d as Dictionary).duplicate(true)))
	net.on("weapon_licences", func(d: Variant) -> void:
		if d is Dictionary:
			_dark.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on("careers"):
		return _skip("careers is off on the server")
	match check:
		"weapons_careers_rows":
			return await _check_rows()
		"weapons_ladder":
			return await _check_ladder()
		"weapons_illegal_not_city":
			return await _check_not_city()
		"weapons_darkweb_rows":
			return await _check_dark(false)
		"weapons_police_refused":
			return await _check_dark(true)
		"weapons_radio_perk":
			return await _check_radio_perk()
	return _fail("no licence check named " + check)


func _check_rows() -> Dictionary:
	var state := await _ask(_careers, "careers_get")
	if state.is_empty():
		return _fail("no careers_state within %d s" % int(WAIT))
	var rows: Variant = state.get("weapons")
	if not rows is Array:
		return _fail("careers_state has no weapons list (old server?)", state)
	var ids: Array = []
	for i in (rows as Array).size():
		var row: Dictionary = rows[i] if rows[i] is Dictionary else {}
		ids.append(String(row.get("id", "")))
		if int(row.get("level", 0)) != i + 1 or String(row.get("line", "")) != "legal":
			return _fail("weapons row %d is %s, expected level %d on the legal line" % [i, row, i + 1], rows)
	if ids != LEGAL:
		return _fail("weapons rows are %s, expected %s" % [ids, LEGAL], rows)
	var text := JSON.stringify(state)
	for id: String in ILLEGAL:
		if text.contains("\"%s\"" % id):
			return _fail("the illegal %s licence shows in Careers" % id, state)
	return _pass("Careers lists Pistol, Shotgun, Rifle; no illegal licence", {"weapons": rows})


func _check_ladder() -> Dictionary:
	var state := await _ask(_careers, "careers_get")
	var rows: Variant = state.get("weapons")
	if not rows is Array or (rows as Array).size() != 3:
		return _fail("no weapons rows in careers_state", state)
	for i in range(1, 3):
		var row: Dictionary = rows[i]
		var before: Dictionary = rows[i - 1]
		if String(before.get("state", "")) == "owned":
			continue
		if String(row.get("state", "")) == "owned":
			return _skip("%s held without %s (a staff give)" % [row.get("id"), before.get("id")], rows)
		if String(row.get("state", "")) == "available":
			return _fail("%s is available without %s" % [row.get("id"), before.get("id")], rows)
	return _pass("no legal level is available before the one below it", {"states": (rows as Array).map(
		func(r) -> String: return "%s %s" % [r.get("id"), r.get("state")])})


func _check_not_city() -> Dictionary:
	await get_tree().create_timer(3.2, true, false, true).timeout   # past the buy gap of an earlier check
	var before := _results.size()
	if not net.request("licence_buy", {"licence": "terror"}):
		return _fail("not connected")
	if not await _wait(func() -> bool: return _results.size() > before):
		return _fail("no careers_result within %d s" % int(WAIT))
	var res: Dictionary = _results[-1]
	if bool(res.get("ok", false)):
		return _fail("Careers sold the illegal Terror licence", res)
	if not String(res.get("reason", "")).contains("city"):
		return _fail("refused, but not as an illegal licence: %s" % res.get("reason"), res)
	return _pass("Careers refuses the illegal line: %s" % res.get("reason"), res)


func _check_dark(police: bool) -> Dictionary:
	if not net.feature_on("darkweb"):
		return _skip("darkweb is off on the server")
	var state := await _ask(_dark, "weapon_licences_get")
	if state.is_empty():
		return _fail("no weapon_licences within %d s" % int(WAIT))
	if police:
		if bool(state.get("ok", false)):
			return _fail("police got the illegal licence list", state)
		return _pass("refused for police: %s" % state.get("reason"), state)
	if not bool(state.get("ok", false)):
		return _fail("refused: %s" % state.get("reason"), state)
	var ids: Array = []
	for row: Variant in state.get("rows", []):
		if row is Dictionary:
			ids.append(String((row as Dictionary).get("id", "")))
			if String((row as Dictionary).get("line", "")) != "illegal":
				return _fail("a non illegal row in the Dark web: %s" % row, state)
	if ids != ILLEGAL:
		return _fail("Dark web licences are %s, expected %s" % [ids, ILLEGAL], state)
	return _pass("Dark web lists Explosives, Terror, Safecracking (where: %s)" % state.get("where"), state)


func _check_radio_perk() -> Dictionary:
	var data := {"mode": _mode}
	if _mode != "officer" and net.feature_on("darkweb"):
		var dark := await _ask(_dark, "weapon_licences_get")
		if not bool(dark.get("ok", false)):
			return _fail("no Dark web licence list: %s" % dark.get("reason", "no answer"), dark)
		var top := {}
		for row: Variant in dark.get("rows", []):
			if row is Dictionary and String((row as Dictionary).get("id", "")) == "safecracking":
				top = row
		if not String(top.get("perk", "")).contains("radio") or not String(top.get("reason", "")).contains("radio"):
			return _fail("the Safecracking row does not name the radio perk", top)
		data["perk"] = top.get("perk")
	if not net.feature_on("voice_radio") or not net.feature_on("voice"):
		return _skip("radios are off on the server (Dark web perk text checked)", data)
	var before := _radio.size()
	if not net.request("radio", {"op": "state"}):
		return _fail("not connected")
	if not await _wait(func() -> bool: return _radio.size() > before):
		return _fail("no radio_state within %d s" % int(WAIT), data)
	var st: Dictionary = _radio[-1]
	data["state"] = st
	if not st.has("street"):
		return _fail("radio_state has no street field (old server?)", data)
	var street := bool(st["street"])
	if _mode == "officer" and street:
		return _fail("the server lets a police officer use a street radio", data)
	var ids: Array = []
	for row: Variant in st.get("channels", []):
		if row is Dictionary:
			ids.append(String((row as Dictionary).get("id", "")))
	var kind := String(st.get("kind", ""))
	if kind == "street" and ids != [CREW]:
		return _fail("a street radio lists %s, expected only %s" % [ids, CREW], data)
	if kind != "street" and ids.has(CREW):
		return _fail("a %s radio lists the crew channel" % kind, data)
	if kind == "street" and not street:
		return _fail("a working street radio without the Safecracking licence", data)
	return _pass("street radio perk: allowed %s, radio '%s', channels %s" % [street, kind, ids], data)


## Sends `channel` {} and waits for a new entry in `into`: the newest one, or {}.
func _ask(into: Array, channel: String) -> Dictionary:
	var before := into.size()
	if not net.request(channel, {}):
		return {}
	if not await _wait(func() -> bool: return into.size() > before):
		return {}
	return into[-1]


func _wait(done: Callable) -> bool:
	var waited := 0.0
	while not done.call() and waited < WAIT:
		await get_tree().create_timer(0.25, true, false, true).timeout
		waited += 0.25
	return bool(done.call())


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
