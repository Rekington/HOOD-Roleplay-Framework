extends Node
## Tester checks for couriers for businesses (J21) and the firms' headquarters (J26; server modules/business_couriers.gd and
## firm_hqs.gd, docs/business_couriers.md), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Nothing is asked for, taken or paid: the rules run on scratch deliveries, the screens on made-up answers.
##
## Checks:
##   bcour_engine    business_courier_selftest: the server's rules all pass (ENGINE_CHECKS), also with the switch off
##   bcour_refused   deliveries that aren't there, boxes of nobody's and pay for a shop that isn't yours are refused and cost
##                   nothing. While `business_couriers` is off: the answer says so
##   bcour_page      Jobs, Courier, Shop deliveries, with made-up answers: every row there, on the screen, with a size; a
##                   delivery is only taken or given up on the second press
##   bcour_deal      a contract in Economy: asking for a courier, the pay, the courier on the way; no Load button then
##   firm_engine     the same server run: which building a firm gets, and none while the switch is off
##   firm_depots     the courier and the taxi depot: on, both are headquarters with a place and bays; off, the depots of before
##
## Uses the walking helpers of parts/selftest_phone_economy.gd (_open_app, _look, _phone, _layout, _bank).

const CHECKS := ["bcour_engine", "bcour_refused", "bcour_page", "bcour_deal", "firm_engine", "firm_depots"]
const ENGINE_CHECKS := {"bcour_engine": ["courier_paid", "courier_stops", "courier_unpaid", "courier_clock", "courier_numbers", "courier_books", "courier_bond", "city_pool"],
	"firm_engine": ["firm_buildings", "firm_bays", "firm_switch"]}
const FEATURE := "business_couriers"
const FIRMS := "firm_hqs"
const VIEW_META := &"hood_rp_business_couriers"
const SHOPS_META := &"hood_rp_businesses"
const JOBS_META := &"hood_rp_jobs"
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0
const LONG := "Retired Corner Store of the Upper Heights"
const BIG := 99999999

var hood
var net: Node
var _on := false
var _engine: Array = []
var _states: Array = []
var _answers: Array = []
var _depots: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	for pair: Array in [["business_courier_selftest_result", _engine], ["business_courier_state", _states],
			["business_courier_result", _answers], ["job_depots_state", _depots]]:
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
		"bcour_engine", "firm_engine":
			return await _check_engine(check)
		"bcour_refused":
			return await _check_refused()
		"bcour_page", "bcour_deal":
			return await _on_phone(check)
		"firm_depots":
			return await _check_depots()
	return _fail("no courier check named " + check)


func _check_engine(check: String) -> Dictionary:
	if _engine.is_empty():   # one run answers both checks
		if not net.request("business_courier_selftest", {}):
			return _fail("could not ask business_courier_selftest (RP not active)")
		if not await _wait_for(_engine, 0):
			return _fail("no business_courier_selftest_result within %.0f s (server without modules/business_couriers.gd?)" % WAIT)
	var d: Dictionary = _engine[-1]
	var seen := {}
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			seen[String((r as Dictionary).get("name", ""))] = r
	var bad := PackedStringArray()
	for want: String in ENGINE_CHECKS[check]:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
		elif not bool((seen[want] as Dictionary).get("ok", false)):
			bad.append("%s: %s" % [want, (seen[want] as Dictionary).get("detail", "")])
	if not bad.is_empty():
		return _fail("; ".join(bad), d)
	return _pass("the server's checks all pass: %s" % ", ".join(PackedStringArray(ENGINE_CHECKS[check])), d)


func _check_refused() -> Dictionary:
	var since := _states.size()
	if not net.feature_on(FEATURE) or not net.feature_on("businesses"):
		net.request("business_courier", {"op": "state"})
		if not await _wait_for(_states, since):
			return _fail("no business_courier_state within %.0f s" % WAIT)
		if bool((_states[since] as Dictionary).get("ok", true)):
			return _fail("shop deliveries are off and the server still answers", _states[since])
		return _pass("off: the server says there are no shop deliveries")
	var player = hood.player()
	var before: int = GameState.cash_count(player) if player != null else 0
	for ask: Dictionary in [{"op": "take", "id": "r0", "pay": 100}, {"op": "load", "id": "r0"}, {"op": "lost", "id": "r0"}, {"op": "drop", "id": 7},
			{"op": "ask", "shop": "selftest_shop", "contract": "b0", "pay": 100}, {"op": "ask", "shop": "selftest_shop", "contract": "b0", "pay": -100},
			{"op": "withdraw", "shop": "selftest_shop", "id": "r0"}]:
		await get_tree().create_timer(0.5, true, false, true).timeout   # one request of a kind per 0.3 s
		since = _answers.size()
		net.request("business_courier", ask)
		if not await _wait_for(_answers, since):
			return _fail("no business_courier_result for %s within %.0f s" % [ask, WAIT])
		if bool((_answers[since] as Dictionary).get("ok", true)):
			return _fail("%s was not refused" % str(ask), _answers[since])
	var after: int = GameState.cash_count(player) if player != null else 0
	if after != before:
		return _fail("the refusals changed the pocket cash from %d to %d" % [before, after])
	return _pass("deliveries that aren't there and shops that aren't yours are refused, and it costs nothing")


func _check_depots() -> Dictionary:
	if not net.feature_on("job_depots"):
		return _skip("feature job_depots is off")
	var since := _depots.size()
	net.request("job_depots_get", {})
	if not await _wait_for(_depots, since):
		return _fail("no job_depots_state within %.0f s" % WAIT)
	var depots: Dictionary = (_depots[since] as Dictionary).get("depots", {})
	var bad := PackedStringArray()
	for job: String in ["courier", "taxi"]:
		var d: Dictionary = depots.get(job, {})
		var name_now := String(d.get("name", ""))
		if not net.feature_on(FIRMS):
			if name_now.contains("headquarters"):
				bad.append("firm_hqs is off and the %s depot is %s" % [job, name_now])
			continue
		if not name_now.contains("headquarters"):
			bad.append("the %s depot is still %s (the server's log, 'firm hqs', says why)" % [job, name_now])
		if (d.get("at", []) as Array).size() != 3 or int(d.get("bays", 0)) < 1:
			bad.append("%s has no place or no bay" % name_now)
	if not bad.is_empty():
		return _fail("; ".join(bad), depots)
	return _pass("the courier and taxi depots are %s" % ("headquarters" if net.feature_on(FIRMS) else "where they were"), depots)


# ------------------------------------------------------------------ on the phone

func _on_phone(check: String) -> Dictionary:
	var eco := _eco()
	if eco == null or eco.call(&"_phone") == null or eco.call(&"_layout") == null or eco.call(&"_bank") == null:
		return _skip("the phone, its layout or the Economy app isn't here")
	var view := _view(VIEW_META)
	var other := _view(JOBS_META if check == "bcour_page" else SHOPS_META)
	if view == null or other == null:
		return _fail("views/business_couriers.gd or the app it belongs to is not loaded")
	var was_open: bool = bool(eco.call(&"_phone").get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await get_tree().create_timer(0.8).timeout
	if not bool(eco.call(&"_phone").get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var bad: Array[String] = []
	var walked: Array = []
	if check == "bcour_page":
		await _page(eco, view, other, bad, walked)
	else:
		await _deal(eco, view, other, bad, walked)
	view.call(&"preview", {})
	eco.call(&"_phone").call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	if not bad.is_empty():
		return _fail("; ".join(PackedStringArray(bad)), {"walked": walked})
	return _pass("%d screens, every control on the screen" % walked.size(), {"walked": walked})


func _page(eco: Object, view: Object, jobs: Object, bad: Array[String], walked: Array) -> void:
	var phone: Object = eco.call(&"_phone")
	phone.call(&"show_page", &"menu")
	await get_tree().process_frame
	eco.call(&"_layout").call(&"open_app", phone, "jobs")
	await get_tree().create_timer(0.3).timeout
	for step: Array in [["off duty", _state({}), ["On"]], ["too far", _state({"duty_why": "Start at the Courier headquarters."}), []],
			["few", _state({"duty": true, "jobs": _jobs(2)}), ["Take_r0", "Take_r1", "Off"]],
			["many", _state({"duty": true, "jobs": _jobs(9)}), ["From_" + LONG, "From_Other shop", "Off"]],
			["at the shop", _state({"duty": true, "run": _run(true)}), ["From", "To", "Load", "Lost", "Drop"]],
			["on the way", _state({"duty": true, "run": _run(false)}), ["From", "To", "Lost", "Drop"]]]:
		view.call(&"preview", step[1])
		jobs.call(&"open_page", "courier", "shops", false)
		await get_tree().create_timer(0.3).timeout
		walked.append(step[0])
		if String(jobs.call(&"page")) != "courier/shops":
			bad.append("%s: the Jobs app shows '%s'" % [step[0], jobs.call(&"page")])
			continue
		var rows := _rows(phone)
		for want: String in step[2]:
			if not rows.has("shops_" + want):
				bad.append("%s: no %s row" % [step[0], want])
		if String(step[0]) == "on the way" and rows.has("shops_Load"):
			bad.append("a box can be taken out away from the shop")
		for id: String in rows:
			await _seen(rows[id], "%s, %s" % [step[0], id], bad)
		if rows.has("shops_Drop") and rows["shops_Drop"] is Button:
			(rows["shops_Drop"] as Button).pressed.emit()
			if String(view.get(&"_confirm")) != "dropr1":
				bad.append("one press gives the delivery up")
	jobs.call(&"open_page", "", "", false)


func _deal(eco: Object, view: Object, shops: Object, bad: Array[String], walked: Array) -> void:
	await eco.call(&"_open_app")
	var bank: Object = eco.call(&"_bank")
	shops.call(&"preview", _shop(), _deals())
	bank.call(&"_open_business")
	shops.set(&"_shop", "selftest_shop")
	for step: Array in [["ask", {"asks": {"c1": {"pay": 320, "why": ""}}}, ["Courier", "Load"], ["CourierBack"]],
			["can't", {"asks": {"c1": {"pay": 320, "why": "Bring the boxes that are out first."}}}, ["Load"], ["Courier", "CourierBack"]],
			["asked for", {"posts": {"c1": _post("posted")}}, ["CourierBack"], ["Courier", "Load"]],
			["on the way", {"posts": {"c1": _post("active")}}, [], ["Courier", "CourierBack", "Load"]]]:
		view.call(&"preview", _state(step[1]))
		shops.call(&"go", "deal", {"_deal": "c1"})
		await eco.call(&"_look", "business", "", bad, walked)
		_want(bank, String(step[0]), step[2], step[3], bad)
		if String(step[0]) == "ask":
			_press(bank, "Courier")
			await eco.call(&"_look", "business", "", bad, walked)
			_want(bank, "the pay", ["CourierAsk"], ["Courier"], bad)
			_press(bank, "CourierAsk")
			await eco.call(&"_look", "business", "", bad, walked)
			if not String(eco.call(&"_all_text")).contains("Pay $320?"):
				bad.append("one press asks for the courier")
	shops.call(&"preview", {}, {})
	bank.call(&"_go", "home")


func _want(bank: Object, at: String, there: Array, gone: Array, bad: Array[String]) -> void:
	for id: String in there:
		if _button(bank, id) == null:
			bad.append("%s: no %s button" % [at, id])
	for id: String in gone:
		if _button(bank, id) != null:
			bad.append("%s: there is a %s button" % [at, id])


func _press(bank: Object, id: String) -> void:
	var btn := _button(bank, id)
	if btn != null:
		btn.pressed.emit()


func _button(bank: Object, id: String) -> Button:
	var list: Node = bank.call(&"shown_list")
	return list.find_child(id, true, false) as Button if list != null else null


## Our rows in the Jobs list now: {rp_row: the control}.
func _rows(phone: Object) -> Dictionary:
	var out := {}
	var list: Variant = phone.get(&"_jobs_list")
	if list is Node:
		for node: Node in (list as Node).get_children():
			var id := String(node.get_meta(&"rp_row", ""))
			if id.begins_with("shops_") and not node.is_queued_for_deletion():
				out[id] = node
	return out


## Scrolled to, a row is visible, has a size and is on the screen whole.
func _seen(row: Variant, what: String, bad: Array[String]) -> void:
	if not row is Control or not is_instance_valid(row):
		return
	var c: Control = row
	var up: Node = c.get_parent()
	while up != null and not up is ScrollContainer:
		up = up.get_parent()
	if up != null:
		(up as ScrollContainer).ensure_control_visible(c)
		await get_tree().process_frame
		await get_tree().process_frame
	if not is_instance_valid(c):
		return
	var box := c.get_global_rect()
	if not c.is_visible_in_tree() or box.size.x < 8.0 or box.size.y < 8.0:
		bad.append("%s is not visible or has no size (%s)" % [what, box])
	elif not c.get_viewport_rect().grow(2.0).encloses(box):
		bad.append("%s is off the screen (%s)" % [what, box])


func _state(more: Dictionary) -> Dictionary:
	var out := {"ok": true, "courier": true, "duty": false, "duty_why": "", "waiting": 3, "jobs": [], "run": {}, "shop": "selftest_shop", "posts": {},
		"asks": {}, "least": 50, "most": 5000}
	out.merge(more, true)
	return out


func _jobs(n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append({"id": "r%d" % i, "title": "960 x " + LONG, "boxes": 16, "from": LONG if i % 2 == 0 else "Other shop", "to": LONG, "pay": BIG, "minutes": 240,
			"bond": 4800 if i % 3 != 0 else 0, "bond_why": "The bond is $4800, your bank has $120." if i % 3 == 2 else ""})
	return out


func _run(here: bool) -> Dictionary:
	return {"id": "r1", "title": "960 x " + LONG, "from": LONG, "to": LONG, "from_at": [0, 0, 0], "to_at": [9, 0, 9], "pay": BIG, "units": 960,
		"done": 60, "out": 60, "boxes_left": 14, "minutes": 240, "here": here, "bond": 4800, "depot": here, "counter": not here}


func _post(state: String) -> Dictionary:
	return {"id": "r1", "state": state, "pay": BIG, "units": 960, "done": 60, "minutes": 240, "ours": true}


func _shop() -> Dictionary:
	return {"ok": true, "here": "", "max": 1, "sale": [], "job": {}, "shops": [{"id": "selftest_shop", "name": LONG, "mine": true, "open": true, "till": BIG}],
		"detail": {"id": "selftest_shop", "name": LONG, "mine": true, "rights": ["stock", "prices", "till", "hire"], "open": true, "in": true,
			"stock": [], "staff": [], "near": [], "order": {}, "today": 0, "week": 0, "back": 0, "till": BIG, "moves": [], "sales": []}}


func _deals() -> Dictionary:
	return {"ok": true, "shop": "selftest_shop", "others": [], "city": {}, "max_boxes": 16, "work_most": 25000, "goods_most": 2.0, "works": [], "hours": [2, 6],
		"rows": [{"id": "c1", "side": "seller", "title": "960 x " + LONG, "with": LONG, "at": LONG, "kind": "goods", "state": "running", "mine": true,
			"units": 960, "delivered": 60, "out": 0, "box": 60, "price": BIG, "half": false, "asked": false, "minutes": 2880, "hours": 48, "live": true,
			"ended": 0, "may": true, "stock": true}]}


# ------------------------------------------------------------------ helpers

func _view(meta: StringName) -> Object:
	var v: Variant = Engine.get_meta(meta) if Engine.has_meta(meta) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _eco() -> Object:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	var node: Variant = (views as Dictionary).get("selftest_phone_economy") if views is Dictionary else null
	return node as Object if node is Object else null


func _wait_for(list: Array, since: int) -> bool:
	var waited := 0.0
	while list.size() <= since and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	return list.size() > since


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
