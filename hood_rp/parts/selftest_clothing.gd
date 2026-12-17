extends Node
## Tester checks for the clothing price rule (J12; server modules/clothing_prices.gd, docs/economy.md), run by
## parts/selftest.gd. By Rekington. All rights reserved (private test build, see LICENSE). Same shape as parts/selftest_skate.gd.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check(). Skips while `clothing_prices` is off.
##
## Checks:
##   clothing_rule        (both) clothing_prices_selftest: the server's engine checks on a scratch rule all pass
##                        (rule_scales, rule_minimum, rule_override, rule_not_clothing, rule_other_vendor,
##                        table_matches, mask_not_sold, mask_not_ordered).
##   clothing_no_mask     (both) this client knows the robber mask and the camo ski mask are off the clothing shop's
##                        stock (J85): no shelf gives one, and a loaded clerk's list has none but still has the glasses.
##   clothing_table       (both) the shared clothing_prices lists every piece of the game's clothing catalog, and each
##                        price is max(minimum, game price x multiplier rounded to round_to) or its override, worked
##                        out here from this client's own Npc.shop_price; with the default figures (x10, $50, $10)
##                        a hoodie must be $800.
##   clothing_shop_price  (both) the game's own price at a loaded clothing shop clerk (npc.gd price_of through
##                        patches/clothing_price.gd) is the shared RP price for every catalog piece, and a non-clothing
##                        item at that clerk keeps the game's price; skipped while no clothing clerk is loaded near
##                        the tester.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["clothing_rule", "clothing_table", "clothing_shop_price", "clothing_no_mask"]
const SELFTEST_ARG := "--hood-rp-selftest="
const FEATURE := "clothing_prices"
const ENGINE_CHECKS := ["rule_scales", "rule_minimum", "rule_override", "rule_not_clothing", "rule_other_vendor",
	"table_matches", "mask_not_sold",
	"mask_not_ordered"]
## What the clothing shop must not sell (hood_rp_server modules/clothing_prices.gd NOT_SOLD), and what it still must.
const MASKS := [&"robber_mask", &"ski_mask_camo"]
const STILL_SOLD := [&"sunglasses", &"visor_green"]
const VENDOR := &"clothing_vendor"
const WAIT := 8.0

var hood
var net: Node
var _on := false
var _engine: Array = []   # every clothing_prices_selftest_result


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	set_process(false)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("clothing_prices_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.feature_on(FEATURE):
		return _skip("clothing_prices is off on the server")
	match check:
		"clothing_rule":
			return await _check_rule()
		"clothing_table":
			return _check_table(_state())
		"clothing_shop_price":
			return _check_shop_price(_state())
		"clothing_no_mask":
			return _check_no_mask(_state())
	return _fail("no clothing check named " + check)


func _check_rule() -> Dictionary:
	var since := _engine.size()
	if not net.request("clothing_prices_selftest", {}):
		return _fail("could not ask clothing_prices_selftest (RP not active)")
	var waited := 0.0
	while waited < WAIT and _engine.size() == since:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.size() == since:
		return _fail("no clothing_prices_selftest_result within %.0f s (server without modules/clothing_prices.gd?)" %
			WAIT)
	var d: Dictionary = _engine[since]
	var seen: Array = []
	for r: Variant in d.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(String(r.get("name", "")))
		if not bool(r.get("ok", false)):
			return _fail("%s: %s" % [r.get("name", "?"), r.get("detail", "")], d)
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			return _fail("the server did not run %s" % want, d)
	return _pass("the server's clothing price checks all pass: %s" % ", ".join(PackedStringArray(seen)), d)


func _check_table(st: Dictionary) -> Dictionary:
	if st.is_empty() or not bool(st.get("on", false)):
		return _fail("no shared clothing_prices from the server (or it says off while the feature is on)", st)
	var prices: Dictionary = st.get("prices", {})
	var overrides: Dictionary = st.get("overrides", {})
	var mult := float(st.get("multiplier", 1.0))
	var minimum := int(st.get("minimum", 0))
	var step := maxi(1, int(st.get("round_to", 10)))
	var bad: Array = []
	for id: StringName in ClothingCatalog.all_ids():
		var item := ItemDB.get_item(id)
		if item == null:
			continue
		var want := 0
		if overrides.has(String(id)):
			want = maxi(1, int(overrides[String(id)]))
		else:
			want = maxi(maxi(1, minimum), roundi(float(Npc.shop_price(item)) * mult / step) * step)
		if int(prices.get(String(id), -1)) != want:
			bad.append("%s: $%d, want $%d" % [id, int(prices.get(String(id), -1)), want])
	if not bad.is_empty():
		return _fail("%d pieces off the rule: %s" % [bad.size(), "; ".join(PackedStringArray(bad.slice(0, 5)))], st)
	var defaults := is_equal_approx(mult, 10.0) and minimum == 50 and step == 10 and not overrides.has("hoodie")
	if defaults and int(prices.get("hoodie", 0)) != 800:
		return _fail("default rule, but the hoodie is $%d (want $800)" % int(prices.get("hoodie", 0)), st)
	return _pass("%d catalog pieces follow x%s, at least $%d (hoodie $%d)" % [prices.size(), str(mult), minimum,
		int(prices.get("hoodie", 0))], {"multiplier": mult, "minimum": minimum, "vendors": st.get("vendors", [])})


func _check_no_mask(st: Dictionary) -> Dictionary:
	for mask: StringName in MASKS:
		if not (st.get("not_sold", []) as Array).has(String(mask)):
			return _fail("the server does not say %s is off the stock" % mask, st)
		if not bool(StoreShelf._tier_locked(mask)):
			return _fail("a store shelf would still give %s (patches/clothing_shelf.gd not live?)" % mask)
	for id: StringName in STILL_SOLD:
		if bool(StoreShelf._tier_locked(id)):
			return _fail("a store shelf no longer gives %s" % id)
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		var npc := node as Npc
		if npc == null or not is_instance_valid(npc) or npc.archetype != VENDOR:
			continue
		var sold: Array = npc.shop_stock()
		for id: StringName in MASKS + STILL_SOLD:
			if sold.has(id) == MASKS.has(id):
				return _fail("the clothing clerk's list is wrong about %s (patches/clothing_stock.gd not live?)" % id,
					{"pieces": sold.size()})
		return _pass("no masks among the clerk's %d pieces, and no shelf gives one" % sold.size())
	return _pass("no shelf gives a mask; no clothing clerk near to read the list from")


func _check_shop_price(st: Dictionary) -> Dictionary:
	if st.is_empty() or not bool(st.get("on", false)):
		return _fail("no shared clothing_prices from the server", st)
	var clerk: Npc = null
	for node: Node in get_tree().get_nodes_in_group(Npc.GROUP):
		var npc := node as Npc
		if npc != null and is_instance_valid(npc) and npc.archetype == VENDOR:
			clerk = npc
			break
	if clerk == null:
		return _skip("no clothing shop clerk is loaded near the tester")
	var prices: Dictionary = st.get("prices", {})
	var seen := {}
	for id: StringName in ClothingCatalog.all_ids():
		var item := ItemDB.get_item(id)
		if item == null:
			continue
		var shown := clerk.price_of(item)
		seen[String(id)] = shown
		if shown != int(prices.get(String(id), -1)):
			return _fail("the dressing room shows %s at $%d, the server says $%d (patches/clothing_price.gd not live?)"
				% [id, shown, int(prices.get(String(id), -1))], {"seen": seen})
	var water := ItemDB.get_item(&"water_bottle")
	if water != null and clerk.price_of(water) != Npc.vendor_price(water, VENDOR):
		return _fail("a non-clothing item at the clothing clerk moved off the game's price", {"seen": seen})
	return _pass("the clothing shop shows the RP price for all %d pieces" % seen.size(), {"seen": seen})


func _state() -> Dictionary:
	var st: Variant = net.shared("clothing_prices", {})
	return (st as Dictionary) if st is Dictionary else {}


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": data}
