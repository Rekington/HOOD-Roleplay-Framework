extends Node
## Tester checks for the Herald's Small Ads (row 8; server hood_rp_server modules/herald_smallads.gd,
## data/herald_smallads.gd, data/herald_smallads_words.gd, data/herald_smallads_checks.gd; client
## views/herald_smallads.gd, views/herald_key.gd, views/newspaper.gd layout), run by parts/selftest.gd. MIT, by Rekington.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest. Nothing is paid or printed.
##
## Checks:
##   smallads_engine  smallads_selftest: the server's own checks all pass (seed, generations, flood, boxes, objects,
##                    the codebook, the weekly deal, decoys, holders, free text, events, sources, contact, privacy,
##                    the share, no moves, the leak sweep, the note, look alikes, the round trip).
##   smallads_window  the composer, a value page, the preview, reply, close and replies pages of
##                    views/herald_smallads.gd drawn into a scratch box from a made up message: visible, sized, on screen.
##   smallads_note    the note item is registered, and views/herald_key.gd draws a made up note; a Small Ads cell in
##                    views/newspaper.gd layout prints as one line under its section.

const CHECKS := ["smallads_engine", "smallads_window", "smallads_note"]
const ENGINE_CHECKS := ["smallads_seed", "smallads_generations", "smallads_flood", "smallads_boxes", "smallads_objects",
	"codebook_meanings", "codebook_disjoint", "week_deal", "decoys", "compose_only_holders", "free_text", "no_events",
	"sources", "contact", "box_privacy", "share_cap", "no_moves", "leak_sweep", "key_item", "smallads_lookalike",
	"smallads_roundtrip"]
const SELFTEST_ARG := "--hood-rp-selftest="
const WAIT := 10.0
const OFFER := {"open": true, "page": "compose", "price": 40, "deals": ["selling", "buying", "crew", "service"],
	"values": {"goods": ["guns", "ammo"], "qty": ["one", "few", "lot"], "price": ["m0", "m1", "offer"],
		"where": ["Midtown"], "when": ["mornings"], "work": ["driver"], "trust": ["strangers", "known"]},
	"says": {"guns": "guns", "ammo": "ammunition", "selling": "selling"},
	"slots": {"selling": [["goods", "qty", "price"], ["where", "when"]], "buying": [["goods"], ["qty", "price"]],
		"crew": [["work", "trust"], ["qty", "when"]], "service": [["goods"], ["when"]]},
	"boxes": [412], "reply_max": 200}

var net: Node
var _on := false
var _engine: Array = []


func setup(_hood, net_in: Node) -> void:
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		_on = _on or arg.begins_with(SELFTEST_ARG)
	if _on:
		net.on("smallads_selftest_result", func(d: Variant) -> void:
			if d is Dictionary:
				_engine.append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	match check:
		"smallads_engine":
			return await _check_engine()
		"smallads_window":
			return await _check_window()
		"smallads_note":
			return await _check_note()
	return _done(["no such check"], "")


func _view(id: String) -> Node:
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	return (views as Dictionary).get(id) if views is Dictionary else null


func _check_engine() -> Dictionary:
	_engine.clear()
	if not net.request("smallads_selftest", {}):
		return _done(["RP is not active"], "")
	var waited := 0.0
	while _engine.is_empty() and waited < WAIT:
		await get_tree().create_timer(0.2, true, false, true).timeout
		waited += 0.2
	if _engine.is_empty():
		return _done(["no answer within %.0f s" % WAIT], "")
	var answer: Dictionary = _engine.back()
	var bad: Array = []
	var seen: Array = []
	for r: Variant in answer.get("results", []):
		if not r is Dictionary:
			continue
		seen.append(str((r as Dictionary).get("name", "")))
		if not bool((r as Dictionary).get("ok", false)):
			bad.append("%s: %s" % [(r as Dictionary).get("name"), (r as Dictionary).get("detail")])
	for want: String in ENGINE_CHECKS:
		if not seen.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "%d checks, switch %s" % [seen.size(), "on" if bool(answer.get("on", false)) else "off"])


## Draws `view` into a scratch box after `prepare` and returns what is wrong with its controls.
func _drawn(view: Node, name: String, prepare: Callable, want: Array) -> Array:
	var bad: Array = []
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(560, 0)
	var layer := CanvasLayer.new()
	layer.add_child(box)
	get_tree().root.add_child(layer)
	view.set(&"_box", box)
	prepare.call()
	view.call(&"_draw")
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := box.get_viewport_rect()
	var names: Array = []
	for c: Node in box.find_children("*", "", true, false):
		if not (c is Button or c is LineEdit or (c is Label and (c as Label).text != "")):
			continue
		var control := c as Control
		names.append(String(control.name))
		if not control.is_visible_in_tree() or control.size.x < 4.0 or control.size.y < 4.0:
			bad.append("%s: %s has the size %s" % [name, control.name, control.size])
		elif not screen.encloses(control.get_global_rect()):
			bad.append("%s: %s is off the screen" % [name, control.name])
	for id: String in want:
		if not names.has(id):
			bad.append("%s has no %s" % [name, id])
	layer.queue_free()
	return bad


func _check_window() -> Dictionary:
	var view := _view("herald_smallads")
	if view == null:
		return _done(["views/herald_smallads.gd is not there"], "")
	var held := {}
	for key: StringName in [&"_box", &"_offer", &"_page", &"_meaning", &"_slot", &"_shown", &"_replies", &"_preview_only"]:
		held[key] = view.get(key)
	var bad: Array = []
	view.set(&"_preview_only", true)
	view.set(&"_offer", OFFER.duplicate(true))
	var pages := {
		"compose": [{"deal": "selling", "contact": "box", "box": "new", "goods": "guns", "qty": "one", "price": "m1"},
			["Deal_selling", "Slot_goods", "Slot_where", "Contact_new", "Contact_412", "Contact_board", "SmallAdsSee"]],
		"pick": [{"deal": "selling", "contact": "board"}, ["Value_guns", "Value_ammo", "SmallAdsBack"]],
		"preview": [{"deal": "selling", "contact": "board"}, ["SmallAdsCell", "SmallAdsHandIn", "SmallAdsBack"]],
		"reply": [{}, ["SmallAdsBoxNumber", "SmallAdsReplyText", "SmallAdsSend"]],
		"close": [{}, ["SmallAdsCloseBox_412"]],
		"replies": [{}, ["SmallAdsReply"]],
	}
	for page: String in pages:
		bad += await _drawn(view, page, func() -> void:
			view.set(&"_page", page)
			view.set(&"_slot", "goods")
			view.set(&"_meaning", (pages[page][0] as Dictionary).duplicate())
			view.set(&"_shown", {"ok": true, "label": "FOR SALE", "text": "Upright piano, walnut, $40. Box 412.", "price": 40})
			view.set(&"_replies", [{"box": 412, "text": "Still for sale?"}]), pages[page][1])
	for key: StringName in held:
		view.set(key, held[key])
	bad += await _one_way_out(view)
	return _done(bad, "compose, pick, preview, reply, close and replies pages")


## In the real window: one button to leave with, ours, and not the window's own BACK under it.
func _one_way_out(view: Node) -> Array:
	view.call(&"preview", {"open": true, "page": "replies", "replies": [{"box": 412, "text": "Still for sale?"}]})
	await get_tree().create_timer(0.6).timeout
	var w: Node = UIManager.find_window(&"hood_rp_herald_smallads")
	if w == null or not bool(view.call(&"is_open")):
		return ["the window did not open"]
	var seen := PackedStringArray()
	for n: Node in w.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and ["BACK", "CLOSE"].has(b.text.to_upper()):
			seen.append(String(b.name))
	UIManager.close(&"hood_rp_herald_smallads")
	await get_tree().create_timer(0.4).timeout
	return [] if seen.size() == 1 and seen[0] == "SmallAdsClose" else ["the ways out of the window are %s" % ", ".join(seen)]


func _check_note() -> Dictionary:
	var bad: Array = []
	if not ItemDB.has_item(&"hood_rp_herald_key"):
		bad.append("the note item is not registered")
	elif ItemDB.get_item(&"hood_rp_herald_key").illegal:
		bad.append("the note is contraband")
	var view := _view("herald_key")
	if view == null:
		bad.append("views/herald_key.gd is not there")
	else:
		var held := [view.get(&"_box"), view.get(&"_note")]
		bad += await _drawn(view, "note", func() -> void:
			view.set(&"_note", {"ok": true, "title": "Words for the week of 21 December",
				"lines": ["Labels. FOR SALE: selling. WANTED: buying.", "Goods. Piano: guns."]}), ["NoteTitle", "NoteLine", "NoteFold"])
		view.set(&"_box", held[0])
		view.set(&"_note", held[1])
	var paper: GDScript = load((get_script() as Script).resource_path.get_base_dir().get_base_dir().path_join("views/newspaper.gd"))
	var edition := {"n": 1, "date": "2026-12-22", "sections": [
		{"id": "front", "title": "Front", "articles": [{"story": "a", "head": "Lead", "body": ["Text."]}]},
		{"id": "smallads", "title": "Small Ads", "articles": [{"story": "smallads-1", "stage": "", "head": "FOR SALE",
			"body": ["Upright piano, walnut, $40. Box 412."], "cell": true}]}]}
	var printed := JSON.stringify(paper.layout(edition, ""))
	if not printed.contains("FOR SALE. Upright piano, walnut, $40. Box 412."):
		bad.append("the cell is not one line in the paper")
	if not printed.contains("SMALL ADS"):
		bad.append("the Small Ads heading is missing")
	return _done(bad, "the note and a printed cell")


func _done(bad: Array, detail: String) -> Dictionary:
	return {"status": "pass" if bad.is_empty() else "fail", "data": {}, "detail": detail if bad.is_empty() else "; ".join(PackedStringArray(bad.slice(0, 6).map(func(v: Variant) -> String: return str(v))))}
