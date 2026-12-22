extends Node
## Tester checks for blueprints and crafting (J91; server modules/blueprints.gd, client views/blueprints.gd,
## docs/blueprints.md), run by parts/selftest.gd through its has_check and run_check (prefix blueprint_). MIT, by
## Rekington. Same shape as parts/selftest_chopshop.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## Nothing is bought or made: the windows are shown with made-up recipes and their buttons send nothing.
##
## Checks (CHECKS), in this order:
##   blueprint_engine        the server's own checks (blueprints_selftest, ENGINE lists them) on scratch rows and
##                           scratch pockets: buying, no second charge, every refusal, all or nothing, unpaid goods,
##                           full pockets, save and load, real items, no profit, ammo illegal, one row a recipe, the
##                           bench's own list and the Recycler, every gun closed there, and a crafted gun without a
##                           serial that a police search lists as illegal.
##   blueprint_refused_away  buy away from the cashier, and craft without the blueprint or a bench, are refused.
##   blueprint_slice         the BLUEPRINTS slice is registered on the Quick menu ring and left out away from a bench.
##   blueprint_banker        the Lucky 14 cashier offers BLUEPRINTS (not to police).
##   blueprint_bench_list    the client knows what the bench's own list leaves out (guns too), its patch is in the
##                           game, and the bench's own recipes ask for the server's extra parts.
##   blueprint_shop_window   the shop: categories, a recipe's price, materials and skills, BUY, BACK and CLOSE are truly
##                           on screen and can be pressed; an owned one is greyed and says why; BUY asks the server.
##   blueprint_bench_window  the bench: CRAFT, the missing materials greyed with the reason, a running craft with its
##                           seconds and STOP; with no blueprint the window says where to get one.

const CHECKS := ["blueprint_engine", "blueprint_refused_away", "blueprint_slice", "blueprint_banker",
	"blueprint_bench_list", "blueprint_shop_window", "blueprint_bench_window"]
## The server's checks (hood_rp_server modules/blueprints.gd run_selftest), all required.
const ENGINE := ["buy", "no_second_charge", "buy_short", "refusals", "craft", "all_or_nothing", "unpaid_goods",
	"full_pockets", "save_load", "recipes_real", "values", "parts_worth", "rigs_worth", "bench_extra", "bench_profit", "bench_craftable",
	"legal_resale", "ammo_illegal", "one_row", "bench_list", "no_ammo_recycling", "guns_closed", "gun_unregistered"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WINDOW := &"hood_rp_blueprints"
const SLICE := "blueprints"
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _engine: Array = []    # every blueprints_selftest_result, in order
var _answers: Array = []   # every blueprints_state and blueprints_result, in order


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if _on:
		net.on("blueprints_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append((d as Dictionary).duplicate(true)))
		for channel: String in ["blueprints_state", "blueprints_result"]:
			net.on(channel, func(d: Variant) -> void:
				if d is Dictionary:
					_answers.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on("blueprints"):
		return _skip("blueprints are off on this server")
	match check:
		"blueprint_engine":
			return await _check_engine()
		"blueprint_refused_away":
			return await _check_away()
		"blueprint_slice":
			return _check_slice()
		"blueprint_banker":
			return await _check_banker()
		"blueprint_bench_list":
			return _check_bench_list()
		"blueprint_shop_window":
			return await _check_shop()
		"blueprint_bench_window":
			return await _check_bench()
	return _fail("no blueprint check named " + check)


func _check_engine() -> Dictionary:
	var since := _engine.size()
	if not net.request("blueprints_selftest", {}):
		return _fail("could not ask blueprints_selftest (RP not active)")
	if not await _wait_for(func() -> bool: return _engine.size() > since, WAIT):
		return _fail("no blueprints_selftest_result within %.0f s (server without modules/blueprints.gd?)" % WAIT)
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
	return _pass("the server's blueprint checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_away() -> Dictionary:
	var reasons := PackedStringArray()
	for op: String in ["buy", "craft"]:
		var since := _answers.size()
		if not net.request("blueprints", {"op": op, "recipe": "no_such_recipe"}):
			return _fail("could not send blueprints (RP not active)")
		if not await _wait_for(func() -> bool: return _answers.size() > since, WAIT):
			return _fail("no answer to blueprints %s within %.0f s" % [op, WAIT])
		var d: Dictionary = _answers[since]
		var why := String(d.get("reason", d.get("text", "")))
		if bool(d.get("ok", true)) or why == "":
			return _fail("blueprints %s was not refused" % op, d)
		reasons.append(why)
		await _wait(0.5)
	return _pass("buy and craft are refused here (%s)" % ", ".join(reasons))


func _check_slice() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/blueprints.gd is not loaded")
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	if not menu is Object:
		return _fail("views/interact.gd is not loaded")
	var slices: Variant = (menu as Object).get(&"_slice_reg")
	if not slices is Dictionary or not (slices as Dictionary).has(SLICE):
		return _fail("no BLUEPRINTS slice on the Quick menu")
	if bool(view.call(&"is_near")):
		return _skip("the tester stands at a bench")
	var shown: Array = []
	for depth: int in [0, 1]:
		shown.append_array((menu as Object).call(&"ring_ids", "top", depth))
	if shown.has(SLICE):
		return _fail("the BLUEPRINTS slice shows away from a bench", {"shown": shown})
	return _pass("the BLUEPRINTS slice is there, and hidden away from a bench", {"shown": shown})


func _check_banker() -> Dictionary:
	var main_node := get_parent()
	var views: Variant = main_node.get(&"views") if main_node != null else null
	var bankers: Variant = (views as Dictionary).get("selftest_bankers") if views is Dictionary else null
	if not bankers is Object or not (bankers as Object).has_method(&"tree"):
		return _fail("parts/selftest_bankers.gd is not loaded")
	var tree: Dictionary = await (bankers as Object).call(&"tree", "lucky14")
	if tree.is_empty():
		return _fail("no banker_lines_state for the Lucky 14")
	var nodes: Dictionary = tree.get("nodes", {})
	var menu: Variant = Engine.get_meta(&"hood_rp_interact") if Engine.has_meta(&"hood_rp_interact") else null
	var police: bool = menu is Object and bool((menu as Object).call(&"police_phone"))
	if police:
		if nodes.has("rpl_blueprints"):
			return _fail("the cashier offers an officer BLUEPRINTS", nodes["rpl_blueprints"])
		return _pass("no BLUEPRINTS for an officer")
	var node: Dictionary = nodes.get("rpl_blueprints", {})
	if String(node.get("label", "")) != "BLUEPRINTS" or String(node.get("action", "")) != "blueprints":
		return _fail("the cashier has no BLUEPRINTS", node)
	return _pass("the cashier offers BLUEPRINTS", node)


func _check_bench_list() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/blueprints.gd is not loaded")
	var data := {"rounds": view.call(&"needs_blueprint", "pistol_ammo"), "sheet": view.call(&"needs_blueprint", "sheet_metal")}
	for recipe: RecipeData in ItemDB.recipes_for_station(&"crafting_table"):
		var item: ItemData = ItemDB.get_item(recipe.output_id)
		if item != null and item.is_gun() and not bool(view.call(&"needs_blueprint", String(recipe.output_id))):
			return _fail("%s can be made without a blueprint" % recipe.output_id, data)
	var extra: Variant = net.shared("blueprint_bench_extra", {})
	if not extra is Dictionary or not (extra as Dictionary).has("lockpick"):
		return _fail("the server shared no extra parts for the bench's lockpick", data)
	for id: Variant in extra:
		var made: RecipeData = ItemDB.get_recipe(StringName(String(id)))
		var parts: Dictionary = made.get_all_inputs() if made != null else {}
		data[String(id)] = parts
		for mat: Variant in extra[id]:
			if int(parts.get(StringName(String(mat)), 0)) < int(extra[id][mat]):
				return _fail("this bench asks for %s for %s, the server for %s more" % [parts, id, extra[id]], data)
	if not bool(data["rounds"]) or bool(data["sheet"]):
		return _fail("the bench's own list should leave out rounds and keep sheet metal", data)
	var bench := CraftingTable.new()
	var patched := bench.has_method(&"__hood_rp_blueprint_list")
	var left_out := patched
	if patched:
		for recipe: RecipeData in bench.visible_recipes():
			if bool(view.call(&"needs_blueprint", String(recipe.output_id))):
				left_out = false
				data["still_listed"] = String(recipe.id)
	bench.free()
	if not left_out:
		return _fail("the bench's own list still shows blueprint goods (patch %s)" % ("live" if patched else "missing"), data)
	return _pass("the bench's own list leaves out blueprint goods only", data)


func _check_shop() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/blueprints.gd is not loaded")
	var w: Variant = await _show(view, _made_up("shop", false, {}))
	var data := {}
	var bad := PackedStringArray()
	_want(w, ["Group_AMMO", "Group_GUNS", "Group_TOOLS", "Close"], data, bad)
	await _tap(w, "Group_AMMO")
	_want(w, ["Title", "Recipe_rounds", "Back", "Close"], data, bad)
	await _tap(w, "Recipe_rounds")
	_want(w, ["Title", "Materials", "Skills", "Act", "Back", "Close"], data, bad)
	var act := _shown(w, "Act")
	if not String(act["text"]).contains("BUY") or not String(act["text"]).contains("15"):
		bad.append("the price is not on the BUY button: %s" % act["text"])
	if not String(_shown(w, "Materials")["text"]).contains("8 Metal Scrap") \
			or not String(_shown(w, "Skills")["text"]).contains("Engineering 2"):
		bad.append("the materials or the skill are not named")
	await _tap(w, "Act")
	var sent: Array = view.call(&"preview_sent")
	if sent.size() != 1 or String(sent[0].get("op", "")) != "buy" or String(sent[0].get("recipe", "")) != "rounds":
		bad.append("BUY would send %s" % [sent])
	await _tap(w, "Back")
	await _tap(w, "Back")
	await _tap(w, "Group_GUNS")
	_want(w, ["Recipe_gun"], data, bad)
	await _tap(w, "Back")
	await _tap(w, "Group_TOOLS")
	await _tap(w, "Recipe_pick")
	_want(w, ["Why"], data, bad)
	var owned := _shown(w, "Act")
	data["owned"] = owned
	if not bool(owned["ok"]) or not bool(owned["disabled"]) or not String(owned["text"]).contains("OWNED"):
		bad.append("an owned blueprint can still be bought")
	_press(w, "Close")
	if not await _wait_for(func() -> bool: return not _open(), 3.0):
		bad.append("CLOSE left the window open")
	await _hide(view)
	if not bad.is_empty():
		return _fail("; ".join(bad), data)
	return _pass("categories, recipe page, BUY, BACK and CLOSE work; an owned one is greyed", data)


func _check_bench() -> Dictionary:
	var view := _view()
	if view == null:
		return _fail("views/blueprints.gd is not loaded")
	var w: Variant = await _show(view, _made_up("bench", false, {}))
	var data := {}
	var bad := PackedStringArray()
	await _tap(w, "Group_AMMO")
	await _tap(w, "Recipe_rounds")
	_want(w, ["Materials", "Act", "Back", "Close"], data, bad)
	var act := _shown(w, "Act")
	if bool(act["disabled"]) or not String(act["text"]).contains("CRAFT"):
		bad.append("CRAFT can't be pressed")
	await _tap(w, "Act")
	var sent: Array = view.call(&"preview_sent")
	if sent.size() != 1 or String(sent[0].get("op", "")) != "craft" or String(sent[0].get("recipe", "")) != "rounds":
		bad.append("CRAFT would send %s" % [sent])
	view.call(&"preview", _made_up("bench", true, {}))
	await _wait(0.3)
	act = _shown(w, "Act")
	if not bool(act["disabled"]) or String(_shown(w, "Why")["text"]) != hood.t("Missing materials."):
		bad.append("missing materials are not greyed with the reason")
	_want(w, ["Why"], data, bad)
	view.call(&"preview", _made_up("bench", false, {"id": "rounds", "left": 9.0, "total": 12.0}))
	await _wait(0.3)
	_want(w, ["Job", "Stop"], data, bad)
	if not bool(_shown(w, "Act")["disabled"]):
		bad.append("CRAFT can be pressed twice")
	await _tap(w, "Stop")
	sent = view.call(&"preview_sent")
	if sent.size() != 1 or String(sent[0].get("op", "")) != "cancel":
		bad.append("STOP would send %s" % [sent])
	view.call(&"preview", {"ok": true, "mode": "bench", "recipes": [], "job": {}})
	await _wait(0.3)
	_want(w, ["Empty", "Where", "Close"], data, bad)
	await _hide(view)
	if not bad.is_empty():
		return _fail("; ".join(bad), data)
	return _pass("CRAFT, the reasons, STOP and the empty window are on screen", data)


# ------------------------------------------------------------------ helpers

## A blueprints_state with three made-up recipes; `short`: the rounds lack materials.
func _made_up(mode: String, short: bool, job: Dictionary) -> Dictionary:
	var shop := mode == "shop"
	return {"ok": true, "reason": "", "mode": mode, "job": job, "recipes": [
		{"id": "rounds", "name": "24 Pistol Rounds", "group": "AMMO", "price": 15000, "owned": not shop,
			"engineering": 2, "lockwork": 0, "seconds": 12, "why": "Missing materials." if short else "",
			"materials": [{"name": "Metal Scrap", "count": 8, "have": 0 if short else 9},
				{"name": "Spent Battery", "count": 1, "have": 1}]},
		{"id": "gun", "name": "Pistol", "group": "GUNS", "price": 40000, "owned": not shop, "engineering": 2,
			"lockwork": 0, "seconds": 40, "why": "", "materials": [{"name": "Gear", "count": 26, "have": 0}]},
		{"id": "pick", "name": "Advanced Lockpick", "group": "TOOLS", "price": 15000, "owned": true,
			"engineering": 2, "lockwork": 1, "seconds": 15, "why": "You already own it." if shop else "",
			"materials": [{"name": "Lockpick", "count": 1, "have": 1}]}]}


## Notes in `bad` every one of these controls that is not truly on screen.
func _want(w: Variant, ids: Array, data: Dictionary, bad: PackedStringArray) -> void:
	for id: String in ids:
		var seen := _shown(w, id)
		data[id] = seen
		if not bool(seen["ok"]):
			bad.append("%s: %s" % [id, seen["why"]])


func _tap(w: Variant, id: String) -> void:
	_press(w, id)
	await _wait(0.3)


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
	var view: Variant = (views as Dictionary).get("blueprints") if views is Dictionary else null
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
