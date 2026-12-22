extends Node
## Tester checks for longer leases (J31: server modules/leases.gd DEALS, views/lease_window.gd), run by parts/selftest.gd.
## MIT License, Copyright (c) 2026 Rekington. Docs: docs/leases.md.
##
## Inert for players: it works only when the game was started with --hood-rp-selftest, and only answers run_check().
##
## Checks (CHECKS, normal mode, in game with RP on; all run with `lease_deals` on or off):
##   leasedeal_engine    the server's own checks on scratch prices (leases.gd run_selftest): SERVER_CHECKS all passed.
##   leasedeal_refused   asking for 2 days, and for 3 while the switch is off, is refused and nothing is leased; every
##                       listing carries `deals` exactly while the switch is on, with the right totals.
##   leasedeal_view      the Leases app on made up places: one button without deals; 1, 3 and 7 days with the server's
##                       totals on a free and on your own place, all whole and on the screen; a tap asks for those days; a
##                       renewal past 28 days can't be pressed. It borrows the stand-in and the looking of
##                       parts/selftest_phone_places.gd, so nothing reaches the server.

const CHECKS := ["leasedeal_engine", "leasedeal_refused", "leasedeal_view"]
const SERVER_CHECKS := ["flats_to_the_ceiling", "deals_prices", "deals_rounded", "deals_off", "deals_days", "deals_no_gain", "deals_one_day"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "lease_deals"
const LEASES := "hood_rp_leases"
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _answers: Array = []
var _replies: Array = []   # every lease_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("lease_deals_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_answers.append((d as Dictionary).duplicate(true)))
	net.on("lease_result", func(d: Variant) -> void:
		if d is Dictionary:
			_replies.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _result("skip", "not a selftest run")
	if not net.active:
		return _result("skip", "RP is not active")
	match check:
		"leasedeal_engine":
			return await _check_engine()
		"leasedeal_refused":
			return await _check_refused()
		"leasedeal_view":
			return await _check_view()
	return _result("fail", "no lease deals check named " + check)


func _check_engine() -> Dictionary:
	var from := _answers.size()
	net.request("lease_deals_selftest", {})
	if not await _more(_answers, from):
		return _result("fail", "no lease_deals_selftest_result within %.0f s" % WAIT)
	var d: Dictionary = _answers[from]
	var seen := {}
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			seen[String((r as Dictionary).get("name", ""))] = r
	for want: String in SERVER_CHECKS:
		if not seen.has(want):
			return _result("fail", "the server did not run %s" % want, d)
		if not bool((seen[want] as Dictionary).get("ok", false)):
			return _result("fail", "%s: %s" % [want, (seen[want] as Dictionary).get("detail", "")], d)
	return _result("pass", "all pass: %s" % ", ".join(PackedStringArray(SERVER_CHECKS)), d)


func _check_refused() -> Dictionary:
	var deals_on: bool = net.feature_on(FEATURE)
	var listings: Variant = net.shared("listings", {})
	if not listings is Dictionary or (listings as Dictionary).is_empty():
		return _result("fail", "the server lists no places")
	var pid := ""
	for key: Variant in listings:
		pid = String(key)
		var row: Dictionary = (listings as Dictionary)[key]
		if row.has("deals") != deals_on:
			return _result("fail", "%s %s deals while the switch is %s" % [pid, "has" if row.has("deals") else "has no",
				"on" if deals_on else "off"], row)
		if deals_on:
			var price := int(row.get("price_per_day", 0))
			var got: Array = []
			for deal: Dictionary in row["deals"]:
				got.append([int(deal["days"]), int(deal["price"])])
			if got != [[1, price], [3, roundi(price * 2.7)], [7, roundi(price * 5.6)]]:
				return _result("fail", "%s at $%d a day costs %s" % [pid, price, got], row)
	var before := str(net.shared("leases", {}))
	for days: int in ([2] if deals_on else [2, 3]):
		var from := _replies.size()
		net.request("lease", {"property_id": pid, "days": days})
		if not await _more(_replies, from):
			return _result("fail", "no answer to a lease of %d days" % days)
		var said := String((_replies[from] as Dictionary).get("reason", ""))
		if bool((_replies[from] as Dictionary).get("ok", true)) or not said.contains("day"):
			return _result("fail", "a lease of %d days got: %s" % [days, said])
	if str(net.shared("leases", {})) != before:
		return _result("fail", "the leases changed")
	return _result("pass", "refused, and every listing has the right totals" if deals_on else "refused, no deals listed")


func _check_view() -> Dictionary:
	var views: Dictionary = get_parent().get(&"views")
	var places: Variant = views.get("selftest_phone_places")
	var app: Variant = views.get("lease_window")
	var phone: Object = UIManager.find_window(&"phone") if UIManager != null else null
	if not places is Object or not app is Object or phone == null:
		return _result("fail", "no phone, lease_window or selftest_phone_places")
	var was_open := bool(phone.get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await get_tree().create_timer(0.8).timeout
	if not bool(phone.get(&"is_open")):
		return _result("skip", "the phone does not open (no phone carried?)")
	var held: Dictionary = (places as Object).call(&"_take_leases")
	var bad: Array[String] = []
	await _walk(places, app, held["fake"], bad)
	(app as Object).set(&"_pay_ready_ms", 0)
	(places as Object).call(&"_put_leases", held)
	phone.call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	if not bad.is_empty():
		return _result("fail", "; ".join(PackedStringArray(bad)))
	return _result("pass", "1, 3 and 7 days with their totals, one button without deals, none past 28 days")


func _walk(places: Object, app: Object, fake: Object, bad: Array[String]) -> void:
	var walked: Array = []
	var tables: Dictionary = fake.get(&"tables")
	await places.call(&"_open_app", LEASES)
	app.set(&"_pay_ready_ms", 0)
	app.call(&"_open_kind", "garage")
	app.call(&"_open_place", "t_garage")
	await places.call(&"_look", LEASES, ["Lease 1 day", "$1000"], "no deals", bad, walked)
	if _button(places, "Pay3") != null or _button(places, "Pay7") != null:
		bad.append("3 or 7 days show without deals")
	tables["listings"]["t_garage"]["deals"] = _deals(1000, 2700, 5600)
	tables["listings"]["t_own"]["deals"] = _deals(500, 1350, 2800)
	app.call(&"_refresh")
	await places.call(&"_look", LEASES, ["Lease 1 day", "Lease 3 days", "Lease 7 days", "$1000", "$2700", "$5600", "-10%",
		"-20%"], "a free place with deals", bad, walked)
	await _press(places, app, fake, "Pay7", ["lease", {"property_id": "t_garage", "days": 7}], bad)
	app.call(&"_open_kind", "flat")
	app.call(&"_open_place", "t_own")
	await places.call(&"_look", LEASES, ["Unlock doors", "Renew 1 day", "Renew 3 days", "Renew 7 days", "$500", "$1350",
		"$2800"], "your place with deals", bad, walked)
	await _press(places, app, fake, "Pay3", ["renew", {"property_id": "t_own", "days": 3}], bad)
	await _press(places, app, fake, "Pay", ["renew", {"property_id": "t_own", "days": 1}], bad)
	tables["leases"]["t_own"]["ends_at"] = int(GameState.clock() * 86400.0) + 22 * 86400
	app.call(&"_refresh")
	await places.call(&"_look", LEASES, ["Renew 7 days"], "nearly 28 days ahead", bad, walked)
	for row: Array in [["Pay", false], ["Pay3", false], ["Pay7", true]]:
		var btn := _button(places, row[0])
		if btn == null or btn.disabled != bool(row[1]):
			bad.append("22 days ahead, %s %s" % [row[0], "is missing" if btn == null else "is disabled: %s" % btn.disabled])
	for pid: String in ["t_own", "t_garage"]:   # the dearest place there could be
		tables["listings"][pid]["deals"] = _deals(1234567, 3333331, 6913575)
		app.call(&"_open_place", pid)
		await places.call(&"_look", LEASES, ["$6913575"], "long prices", bad, walked)


func _deals(one: int, three: int, seven: int) -> Array:
	return [{"days": 1, "off": 0, "price": one}, {"days": 3, "off": 10, "price": three},
		{"days": 7, "off": 20, "price": seven}]


## The button is on the screen and a tap asks for exactly this; then the 3 s wait is lifted again.
func _press(places: Object, app: Object, fake: Object, id: String, want: Array, bad: Array[String]) -> void:
	var btn := _button(places, id)
	if btn == null or not btn.is_visible_in_tree() or btn.size.x < 40.0 or btn.size.y < 30.0 \
			or btn.get_global_rect().end.x > 320.5:
		bad.append("%s is %s" % [id, "missing" if btn == null else "%s at %s" % [btn.size, btn.global_position]])
		return
	var asked: Array = fake.get(&"asked")
	var from := asked.size()
	btn.pressed.emit()
	await get_tree().process_frame
	var sent: Array = asked.slice(from).filter(func(a: Array) -> bool: return a[0] == "lease" or a[0] == "renew")
	if sent != [want]:
		bad.append("%s asked for %s, want %s" % [id, sent, want])
	app.set(&"_pay_ready_ms", 0)
	app.set(&"_status", "")
	app.call(&"_refresh")
	await get_tree().process_frame


func _button(places: Object, id: String) -> Button:
	var list: Control = places.call(&"_list", LEASES)
	for grid: Node in list.get_children():
		if grid is GridContainer and not grid.is_queued_for_deletion():
			var btn := grid.get_node_or_null(NodePath(id)) as Button
			if btn != null:
				return btn
	return null


func _more(list: Array, from: int) -> bool:
	var until := Time.get_ticks_msec() + int(WAIT * 1000.0)
	while list.size() <= from:
		if Time.get_ticks_msec() > until:
			return false
		await get_tree().create_timer(0.1, true, false, true).timeout
	return true


func _result(status: String, detail: String, data: Variant = {}) -> Dictionary:
	return {"status": status, "detail": detail, "data": data}
