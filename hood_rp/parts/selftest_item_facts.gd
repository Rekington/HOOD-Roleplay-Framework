extends Node
## Tester checks for item facts (server modules/item_facts.gd, client parts/item_facts.gd and the tooltip patches),
## run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington. Docs: docs/item_facts.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers
## run_check().
##
## Checks (CHECKS, normal mode):
##   itemfacts_server       item_facts_selftest: the server's own cases all pass (gun_no_serial, city_gear_civilian,
##                          gun_serial_unknown, printer, miner, drug, legal_item, blank_phone, reasons).
##   itemfacts_lines        the client asks through parts/item_facts.gd as a hover would and gets the server's
##                          classification lines: a gun without a serial red "No serial" and "Illegal: no serial",
##                          a printer red "Illegal: money printer" and "Black Market only", a circuit board green
##                          "Legal" with no red line. The cache keeps them exactly as the server sent them.
##   itemfacts_tooltip      the game's own item tooltip (ItemTooltip.present with an inventory row) shows those lines,
##                          red in UITheme.ERROR and green in UITheme.GOOD (needs the optional tooltip patches).
##   itemfacts_prompt_split the look prompt's split: facts in the detail line, the verdict in the status line, red
##                          when any line is red.
##
## Use from the selftest: `has_check(name)` and `await run_check(name)`, which returns {status, detail, data}.

const CHECKS := ["itemfacts_server", "itemfacts_lines", "itemfacts_tooltip", "itemfacts_prompt_split"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 8.0
const SERVER_CHECKS := ["gun_no_serial", "city_gear_civilian", "gun_serial_unknown", "printer", "miner", "drug",
	"legal_item", "blank_phone", "kind_lines", "reasons", "serial_in_hand"]
## [id, serial, red lines, green lines]
const CASES := [
	["pistol", 0, ["No serial", "Illegal: no serial"], []],
	["money_printer_small", 0, ["Illegal: money printer", "Black Market only"], ["Prints cash"]],
	["circuit_board", 0, [], ["Legal"]],
]

var hood
var net: Node
var _on := false
var _engine: Array = []
var _results: Array = []


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	net.on("item_facts_selftest_result", func(d: Variant) -> void:
		if d is Dictionary:
			_engine.append((d as Dictionary).duplicate(true)))
	net.on("item_facts_result", func(d: Variant) -> void:
		if d is Dictionary:
			_results.append((d as Dictionary).duplicate(true)))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if check == "itemfacts_prompt_split":
		return _check_split()
	if not net.active:
		return _skip("RP is not active")
	match check:
		"itemfacts_server":
			return await _check_server()
		"itemfacts_lines":
			return await _check_lines()
		"itemfacts_tooltip":
			return await _check_tooltip()
	return _fail("no check named %s" % check)


func _facts() -> Object:
	return Engine.get_meta(&"hood_rp_item_facts") if Engine.has_meta(&"hood_rp_item_facts") else null


func _check_server() -> Dictionary:
	var from := _engine.size()
	net.request("item_facts_selftest", {})
	var t := 0.0
	while _engine.size() <= from and t < WAIT:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	if _engine.size() <= from:
		return _fail("no item_facts_selftest_result within %.0f s (server without modules/item_facts.gd?)" % WAIT)
	var d: Dictionary = _engine.back()
	var names: Array = []
	for r: Variant in d.get("results", []):
		if r is Dictionary:
			names.append(String((r as Dictionary).get("name", "")))
			if not bool((r as Dictionary).get("ok", false)):
				return _fail("server case %s: %s" % [(r as Dictionary).get("name", "?"), (r as Dictionary).get("detail", "")], d)
	for want: String in SERVER_CHECKS:
		if not names.has(want):
			return _fail("the server ran no %s case" % want, d)
	return _pass("server: %s all pass" % ", ".join(PackedStringArray(names)), d)


## Asks for every case through the part (as a hover does) and waits until the cache has them all.
func _ask_all(facts: Object) -> Dictionary:
	var got := {}
	var t := 0.0
	while t < WAIT:
		got.clear()
		for c: Array in CASES:
			if ItemDB.get_item(StringName(String(c[0]))) == null:
				continue
			var lines: Array = facts.call(&"lines_of", String(c[0]), int(c[1]))
			if not lines.is_empty():
				got[String(c[0])] = lines
		if got.size() == _known_cases():
			return got
		await get_tree().create_timer(0.25).timeout
		t += 0.25
	return got


func _known_cases() -> int:
	var n := 0
	for c: Array in CASES:
		if ItemDB.get_item(StringName(String(c[0]))) != null:
			n += 1
	return n


func _check_lines() -> Dictionary:
	var facts := _facts()
	if facts == null:
		return _fail("parts/item_facts.gd is not loaded (no hood_rp_item_facts meta)")
	var from := _results.size()
	var got: Dictionary = await _ask_all(facts)
	if got.size() < _known_cases():
		return _fail("only %d of %d items answered within %.0f s" % [got.size(), _known_cases(), WAIT], got)
	for c: Array in CASES:
		var id := String(c[0])
		if not got.has(id):
			continue
		var bad := _check_case(got[id], c[2], c[3])
		if bad != "":
			return _fail("%s: %s" % [id, bad], got)
	# the cache holds what the server sent, unchanged (the client decides nothing)
	for i in range(from, _results.size()):
		for one: Variant in (_results[i] as Dictionary).get("items", []):
			var d := one as Dictionary
			var cached: Array = facts.call(&"lines_of", String(d.get("id", "")), int(d.get("serial", 0)))
			if JSON.stringify(cached) != JSON.stringify(d.get("lines", [])):
				return _fail("the cache changed the server's lines for %s: %s vs %s" % [d.get("id", ""),
					JSON.stringify(cached), JSON.stringify(d.get("lines", []))], got)
	return _pass("%d items: red and green lines as the server classifies them" % got.size(), got)


static func _check_case(lines: Array, red: Array, green: Array) -> String:
	for want: String in red:
		if not _has(lines, want, true):
			return "no red \"%s\" in %s" % [want, JSON.stringify(lines)]
	for want: String in green:
		if not _has(lines, want, false):
			return "no green \"%s\" in %s" % [want, JSON.stringify(lines)]
	if red.is_empty():
		for l: Variant in lines:
			if bool((l as Dictionary).get("bad", false)):
				return "a red line on a legal item: %s" % JSON.stringify(lines)
	return ""


static func _has(lines: Array, text: String, bad: bool) -> bool:
	for l: Variant in lines:
		if l is Dictionary and String((l as Dictionary).get("t", "")) == text and bool((l as Dictionary).get("bad", false)) == bad:
			return true
	return false


func _check_tooltip() -> Dictionary:
	var facts := _facts()
	var item: ItemData = ItemDB.get_item(&"pistol")
	if facts == null or item == null:
		return _skip("no item facts part or no pistol in this build")
	await _ask_all(facts)
	var tip := ItemTooltip.new()
	add_child(tip)
	tip.present(item, 1, {"id": "pistol", "count": 1})
	var box: Node = null
	if tip.get_child_count() > 0:
		box = tip.get_child(0).get_node_or_null(^"HoodRpItemFacts")
	var seen: Array = []
	var red_ok := false
	if box != null:
		for label: Node in box.get_children():
			if label is Label:
				var colour: Color = (label as Label).get_theme_color(&"font_color")
				seen.append({"t": (label as Label).text, "colour": colour.to_html(false)})
				if (label as Label).text == "Illegal: no serial" and colour.is_equal_approx(UITheme.ERROR):
					red_ok = true
	var visible_box: bool = box != null and (box as CanvasItem).visible
	tip.dismiss()
	tip.queue_free()
	if box == null:
		return _skip("the tooltip has no HOOD RP lines: the optional item_facts_tip patches are not live in this build")
	if not visible_box or not red_ok:
		return _fail("the tooltip does not show a red \"Illegal: no serial\" for a pistol without a serial", seen)
	return _pass("the game's tooltip shows %d HOOD RP lines, the illegal one in red" % seen.size(), seen)


func _check_split() -> Dictionary:
	var script := _facts()
	if script == null:
		return _fail("parts/item_facts.gd is not loaded (no hood_rp_item_facts meta)")
	var out: Array = script.call(&"split_for_prompt", [{"t": "Serial 300042", "bad": false},
		{"t": "Registered to Sam Doe", "bad": false}, {"t": "Illegal: registered to someone else", "bad": true},
		{"t": "Black Market only", "bad": true}])
	if out.size() != 3 or String(out[0]) != "Serial 300042  ·  Registered to Sam Doe" \
			or not String(out[1]).begins_with("Illegal: registered to someone else") \
			or not (out[2] as Color).is_equal_approx(UITheme.ERROR):
		return _fail("illegal split wrong: %s" % str(out))
	var legal: Array = script.call(&"split_for_prompt", [{"t": "Number 555-1234", "bad": false}, {"t": "Legal", "bad": false}])
	if legal.size() != 3 or String(legal[0]) != "Number 555-1234" or String(legal[1]) != "Legal" \
			or not (legal[2] as Color).is_equal_approx(UITheme.GOOD):
		return _fail("legal split wrong: %s" % str(legal))
	if not (script.call(&"split_for_prompt", []) as Array).is_empty():
		return _fail("no lines should give no prompt lines")
	return _pass("facts in the detail line, the verdict in the status line, red when illegal")


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
