extends Node
## Tester checks for front cards, a shop's business cards and the ARE YOU SURE? screen (server modules/front_cards.gd, views/front_cards.gd,
## views/contacts.gd ask_sure, phone_row.gd question), run by parts/selftest.gd. MIT License, Copyright (c) 2026 Rekington.
## Docs: docs/front_cards.md.
##
## Inert for players: it listens only when the game was started with --hood-rp-selftest, and only answers run_check().
## The switches may be off, so the screens are drawn with them switched on in this client only, from made-up answers, and
## put back after. Where a button is pressed, the views talk to a stand-in that writes down what they would send.
##
## Checks (CHECKS, normal mode, in game with RP on):
##   fcards_engine    front_cards_selftest: the server's checks on made-up gangs (SERVER_CHECKS), also with the switch off.
##   fcards_item      the item is known, one to a slot, legal, and says nothing about gangs; the item menu's two entries
##                    are there for a card only, and with the switch on only.
##   fcards_window    the card for a holder, for an officer, a dead one and a blank one: exactly the lines they may see, whole
##                    and on screen; tearing asks first and then asks the server for exactly that slot.
##   fcards_phone     the Front cards and Business cards screens with the longest names: whole, Back one at a time; nothing of it
##                    without a card, with the switch off, or on a police phone.
##   fcards_question  going public, disbanding, handing over, war, breaking a pact, giving up a building, cancelling a card: one
##                    press only opens the question, NO and Back send nothing and go back, YES sends exactly the request.
##   fcards_shop      Economy, a shop's Business cards: every screen whole, also with many cards and long names; printing and
##                    cancelling send exactly the request, NO nothing; staff without the list don't get it; no button without
##                    the right or with the switch off.
##   fcards_refused   the real server refuses the tester: a card we don't carry, an empty slot, printing without a gang.

const CHECKS := ["fcards_engine", "fcards_item", "fcards_window", "fcards_phone", "fcards_question", "fcards_shop", "fcards_refused"]
const SERVER_CHECKS := ["cards_key_patch", "cards_name_refused", "cards_name_leader_cooldown", "cards_views", "cards_state_holder",
	"cards_state_police", "cards_holder_joins_police", "cards_never_the_gang", "cards_item_is_plain", "cards_who_prints",
	"cards_list_says_no_holder", "cards_only_while_carried", "cards_made_up_id", "cards_cancelled", "cards_contact_left",
	"cards_number_gone", "cards_torn", "cards_disbanded", "cards_caps", "cards_introduce", "cards_shop_who_prints", "cards_shop_parts", "cards_shop_caps",
	"cards_shop_names", "cards_police_same", "cards_holder_same", "cards_intro_same", "cards_shop_dead"]
const SELFTEST_ARG := "--hood-rp-selftest="
const CONTACTS := "hood_rp_contacts"
const WINDOW := &"hood_rp_business_card"
const ITEM := &"hood_rp_business_card"
const ANSWER_WAIT := 6.0
const NAME24 := "WWWWWWWWWWWWWWWWWWWWWWWW"
const NICK20 := "WWWWWWWWWWWWWWWWWWWW"
const NUMBER := "555-0142"
const SWITCHES := ["gangs", "gang_front_cards", "gang_pacts", "gang_heists", "businesses"]
const CONTACTS_STATE := [&"_gang", &"_people", &"_recent", &"_recent_asked", &"_recent_reason", &"_friends", &"_kastel",
	&"_firmware", &"_directory", &"_file", &"_file_from", &"_member", &"_question", &"_confirm", &"_status", &"_draft"]
const FRONTS_STATE := [&"_state", &"_who", &"_no", &"_card", &"_print_ends", &"_print_seconds", &"_print_shop",
	&"_shop_no", &"_shop_who"]
const DEALS_STATE := [&"_state", &"_rival", &"_status_in"]
const HQ_STATE := [&"_state", &"_site"]


## Takes the place of the views' `net` while buttons are pressed: nothing reaches the server.
class _StandIn extends Node:
	var real: Node
	var sent: Array = []       # [[channel, data]], without the asks for a screen's state
	var active := true

	func feature_on(feature: String) -> bool:
		return bool(real.call(&"feature_on", feature))

	func shared(key: String, fallback: Variant = null) -> Variant:
		return real.call(&"shared", key, fallback)

	func request(channel: String, data: Variant = null) -> bool:
		if not data is Dictionary or String((data as Dictionary).get("op", "")) != "state":
			sent.append([channel, data])
		return true


var hood
var net: Node
var _on := false
var _answers := {}   # channel -> every answer on it


func setup(api, net_in: Node) -> void:
	hood = api
	net = net_in
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SELFTEST_ARG):
			_on = true
	if not _on:
		return
	for channel: String in ["front_cards", "front_cards_result", "front_cards_selftest_result"]:
		_answers[channel] = []
		net.on(channel, func(d: Variant) -> void:
			if d is Dictionary:
				(_answers[channel] as Array).append(d))


func has_check(check: String) -> bool:
	return CHECKS.has(check)


func run_check(check: String) -> Dictionary:
	if not _on:
		return _skip("not a selftest run")
	if not net.active:
		return _skip("RP is not active")
	if _meta(&"hood_rp_front_cards") == null:
		return _fail("views/front_cards.gd is not running")
	match check:
		"fcards_engine":
			return await _check_engine()
		"fcards_refused":
			return await _check_refused()
		"fcards_item":
			return _with_switches(_check_item)
		"fcards_window":
			return await _check_window()
		"fcards_shop":
			return await _check_shop()
	return await _check_on_phone(check == "fcards_question")


# ------------------------------------------------------------------ checks

func _check_engine() -> Dictionary:
	var got := await _ask("front_cards_selftest", {}, "front_cards_selftest_result")
	if got.is_empty():
		return _fail("no front_cards_selftest_result (old server?)")
	var names: Array = []
	var bad: Array[String] = []
	for row: Variant in got.get("results", []):
		if row is Dictionary:
			names.append(String((row as Dictionary).get("name", "")))
			if not bool((row as Dictionary).get("ok", false)):
				bad.append("%s: %s" % [(row as Dictionary).get("name"), (row as Dictionary).get("detail")])
	for want: String in SERVER_CHECKS:
		if not names.has(want):
			bad.append("the server did not run %s" % want)
	return _done(bad, "all %d pass" % names.size(), got)


func _check_refused() -> Dictionary:
	var bad: Array[String] = []
	await _wait(0.8)
	var state := await _ask("front_cards", {"op": "state"}, "front_cards")
	if state.is_empty() or not (state.get("cards", [1]) as Array).is_empty():
		bad.append("the state answers %s" % str(state))
	var in_gang := not (state.get("gang", {}) as Dictionary).is_empty()
	for ask: Dictionary in [{"op": "use", "card": "c0made0up", "how": "call"}, {"op": "look", "slot": 999}, {"op": "look", "slot": "x"},
			{"op": "tear", "slot": -1}, {"op": "show", "slot": 999}, {"op": "cancel", "no": 1}, {"op": "print", "key": ""},
			{"op": "print", "shop": "nowhere"}, {"op": "cancel", "shop": "nowhere", "no": 1}]:
		if in_gang and not ask.has("shop") and String(ask["op"]) in ["cancel", "print"]:
			continue
		await _wait(0.8)
		var got := await _ask("front_cards", ask, "front_cards_result")
		if got.is_empty() or bool(got.get("ok", true)) or got.has("card") or got.has("number"):
			bad.append("%s answers %s" % [ask, got])
	return _done(bad, "a card we don't carry, an empty slot and printing are refused")


func _check_item() -> Dictionary:
	var fronts := _meta(&"hood_rp_front_cards")
	var item := ItemDB.get_item(ITEM)
	if item == null:
		return _fail("this client does not know the business card")
	var bad: Array[String] = []
	if item.max_stack != 1 or item.illegal:
		bad.append("it stacks to %d, illegal %s" % [item.max_stack, item.illegal])
	if item.display_name != "Business card" or item.description.to_lower().contains("gang"):
		bad.append("it reads '%s', '%s'" % [item.display_name, item.description])
	var labels: Array = (fronts.call(&"menu_entries", 3, ITEM) as Array).map(func(e: Array) -> String: return String(e[0]))
	if labels != ["Look at card", "Tear up card"]:
		bad.append("its menu has %s" % [labels])
	if not (fronts.call(&"menu_entries", 3, &"whisky") as Array).is_empty():
		bad.append("another item gets the card's menu")
	_switch(false)
	if not (fronts.call(&"menu_entries", 3, ITEM) as Array).is_empty():
		bad.append("switched off, the menu still has them")
	return _done(bad, "one to a slot, legal, plain words, its menu has %s" % ", ".join(PackedStringArray(labels)))


func _check_window() -> Dictionary:
	var fronts := _meta(&"hood_rp_front_cards")
	var bad: Array[String] = []
	if UIManager.has_blocking_window():
		UIManager.close(&"phone")
	var stand := _stand_in([fronts])
	var full := {"front": NAME24, "nick": NICK20, "number": NUMBER, "no": 14, "dead": false}
	var dead := full.duplicate()
	dead["dead"] = true
	# [what the server sends, who shows it, the lines on the card]
	for case: Array in [[full, "", [NAME24, "Ask for " + NICK20, NUMBER, "No. 014"]], [{"front": NAME24}, "", [NAME24]],
			[full, "Ann", [NAME24, "Ask for " + NICK20, NUMBER, "No. 014"]],
			[dead, "", [NAME24, "Ask for " + NICK20, NUMBER, "Out of service", "No. 014"]], [{"front": ""}, "", ["The print has worn off."]]]:
		fronts.call(&"_open_card", case[0], case[1])
		await _wait(0.4)
		var box := fronts.get(&"_box") as Control
		if box == null or not box.is_visible_in_tree():
			bad.append("the window does not open for %s" % str(case[0]))
			continue
		var card := box.find_child("Card", true, false) as Control
		var lines: Array = []
		for l: Node in card.find_children("*", "Label", true, false):
			lines.append((l as Label).text)
			_on_screen(l as Control, bad)
		if lines != case[2]:
			bad.append("the card reads %s, want %s" % [lines, case[2]])
		_on_screen(card, bad)
		var buttons := box.find_children("*", "Button", true, false).filter(func(b: Node) -> bool: return not b.is_queued_for_deletion())
		for b: Node in buttons:
			_on_screen(b as Control, bad)
		if buttons.size() != (2 if String(case[1]) == "" else 0):
			bad.append("%d buttons, shown by '%s'" % [buttons.size(), case[1]])
	# tearing: TEAR UP only asks, KEEP IT goes back, TEAR IT UP asks the server for that slot
	stand.sent.clear()
	fronts.set(&"_slot", 5)
	fronts.call(&"_open_card", full, "")
	await _wait(0.3)
	for step: Array in [["Tear", "sure", []], ["Keep", "look", []], ["Tear", "sure", []], ["Tear", "sure", [["front_cards", {"op": "tear", "slot": 5}]]]]:
		var btn := (fronts.get(&"_box") as Node).find_child(step[0], true, false) as Button
		if btn == null:
			bad.append("no button %s" % step[0])
			break
		btn.pressed.emit()
		await _frames(3)
		if String(fronts.get(&"_step")) != step[1] or stand.sent != step[2]:
			bad.append("%s: on '%s', sent %s" % [step[0], fronts.get(&"_step"), stand.sent])
	fronts.call(&"_on_result", {"ok": true, "op": "tear", "reason": "", "seconds": 30.0})
	await _wait(0.5)
	var bar := fronts.get(&"_bar") as Control
	if String(fronts.get(&"_step")) != "tearing" or bar == null or not bar.is_visible_in_tree() or bar.size.x <= 0.0:
		bad.append("tearing shows no progress")
	stand.sent.clear()
	UIManager.close(WINDOW)
	await _wait(0.4)
	if stand.sent != [["front_cards", {"op": "stop"}]]:
		bad.append("closing the window while tearing sends %s" % str(stand.sent))
	_put_back(stand, [fronts])
	fronts.set(&"_slot", -1)
	return _done(bad, "a holder sees four lines, an officer only the name; tearing asks first and closing the window stops it")


func _check_on_phone(question: bool) -> Dictionary:
	var phone := _phone()
	var view := _meta(&"hood_rp_contacts")
	var layout := _meta(&"hood_rp_phone")
	var fronts := _meta(&"hood_rp_front_cards")
	var deals := _meta(&"hood_rp_gang_deals")
	var hq := _meta(&"hood_rp_gang_heists")
	if phone == null or view == null or layout == null or deals == null or hq == null:
		return _fail("no phone window, or a view of it is not running")
	if not net.get(&"_shared") is Dictionary or not (net.get(&"_shared") as Dictionary).get("features") is Dictionary:
		return _skip("the switches can't be set in this client")
	var was_open := bool(phone.get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(phone.get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var held := [_hold(view, CONTACTS_STATE), _hold(fronts, FRONTS_STATE), _hold(deals, DEALS_STATE), _hold(hq, HQ_STATE)]
	var features: Dictionary = (net.get(&"_shared") as Dictionary)["features"]
	_switch(true)
	var dir: String = (get_script() as Script).resource_path.get_base_dir()
	# parts/selftest_contactsapp.gd has the made-up Contacts data and the look at a screen; its own copy, never set up
	var kit: Node = (load(dir.path_join("selftest_contactsapp.gd")) as GDScript).new()
	layout.call(&"clear_came_from")
	layout.call(&"open_app", phone, CONTACTS)
	await _wait(1.5)   # opening the app asks the real server: its answers first, then ours
	var bad: Array[String] = []
	var detail := ""
	if question:
		var stand := _stand_in([view, fronts, deals, hq])
		detail = await _walk_questions(view, fronts, deals, hq, phone, kit, stand, bad)
		_put_back(stand, [view, fronts, deals, hq])
	else:
		detail = await _walk_screens(view, fronts, layout, phone, kit, bad)
	kit.free()
	(net.get(&"_shared") as Dictionary)["features"] = features
	_give_back(view, held[0])
	_give_back(fronts, held[1])
	_give_back(deals, held[2])
	_give_back(hq, held[3])
	view.set(&"_mode", "home")
	view.call(&"_refresh", true)
	layout.call(&"clear_came_from")
	phone.call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return _done(bad, detail)


func _walk_screens(view: Object, fronts: Object, layout: Object, phone: Object, kit: Node, bad: Array[String]) -> String:
	var walked: Array = []
	var few := _made_up(3)
	var many := _made_up(20)
	var none := _made_up(0)
	# [mode, the state, what to set on the view before it, the modes Back goes through]
	for walk: Array in [["gang", few, {}, ["home"]], ["fronts", none, {}, ["gang"]], ["fronts", few, {}, ["gang"]],
			["front_name", few, {}, ["fronts"]], ["front_print", few, {}, ["fronts"]],
			["front_print", few, {&"_print_ends": Time.get_ticks_msec() + 60000}, ["fronts"]],
			["front_list", few, {}, ["fronts"]], ["front_list", many, {}, ["fronts"]],
			["front_who", many, {&"_who": NICK20}, ["front_list"]], ["front_one", many, {&"_who": NICK20, &"_no": 3}, ["front_who"]],
			["front_one", few, {&"_no": 1}, ["front_list"]], ["cards", few, {}, ["home"]], ["card", few, {&"_card": "c1"}, ["cards", "home"]]]:
		kit.call(&"_fill_contacts", view)
		fronts.set(&"_state", (walk[1] as Dictionary).duplicate(true))
		fronts.set(&"_print_ends", 0)
		for key: StringName in walk[2]:
			fronts.set(key, (walk[2] as Dictionary)[key])
		view.call(&"_go", walk[0])
		await _frames(4)
		kit.call(&"_look", view, walk[0], bad, walked)
		for want: String in walk[3]:
			phone.call(&"_back_step")
			await _frames(4)
			kit.call(&"_look", view, want, bad, walked)
	# a row each on Home and on the gang screen, only when there is something to do
	var home := func() -> bool: return (view.call(&"_home_entries") as Array).any(
		func(r: Dictionary) -> bool: return String(r["id"]) == "cards")
	fronts.set(&"_state", few)
	if not bool(home.call()) or _button(kit, view, "gang", "Front cards") == null:
		bad.append("no Business cards on Home, or no Front cards in Your Gang")
	await _frames(2)
	fronts.set(&"_state", {"ok": true, "cards": [], "gang": {"front": NAME24, "can_name": false, "can_print": false}})
	if bool(home.call()) or _button(kit, view, "gang", "Front cards") != null:
		bad.append("without a card or a right there is still a row")
	for mode: String in ["cards", "card"]:
		view.call(&"_go", mode)
		await _frames(2)
		if String(view.get(&"_mode")) != "home":
			bad.append("without a card '%s' still opens" % mode)
	fronts.set(&"_state", few)
	_switch(false)
	if bool(home.call()) or _button(kit, view, "gang", "Front cards") != null:
		bad.append("switched off, it still shows")
	_switch(true)
	var was := bool(layout.get(&"_police_phone"))
	layout.call(&"set_police_phone", true)
	await _frames(3)
	if bool(home.call()):
		bad.append("a police phone's Home has Business cards")
	for mode: String in (fronts.get_script() as Script).get_script_constant_map()["MODES"] + ["sure"]:
		fronts.set(&"_state", few)
		view.call(&"_go", mode)
		await _frames(2)
		if String(view.get(&"_mode")) != "home":
			bad.append("a police phone opens %s" % mode)
	layout.call(&"set_police_phone", was)
	await _frames(3)
	return "%d screens whole, Back goes one at a time; nothing without a card, switched off or on a police phone" % walked.size()


func _walk_questions(view: Object, fronts: Object, deals: Object, hq: Object, phone: Object, kit: Node, stand: _StandIn,
		bad: Array[String]) -> String:
	var dir: String = (get_script() as Script).resource_path.get_base_dir()
	var deal_kit: Node = (load(dir.path_join("selftest_gangdeals.gd")) as GDScript).new()
	var hq_kit: Node = (load(dir.path_join("selftest_gangheists.gd")) as GDScript).new()
	var walked: Array = []
	# [the screen, the button, the channel, the request, what to set first]
	var cases := [["gang", "Gang directory", "gang", {"op": "public", "on": true}, {}], ["gang", "Disband the gang", "gang", {"op": "disband"}, {}],
		["gang_member", "", "gang", {"op": "leader", "key": "m1"}, {}],
		["rival", "Declare war", "gang_deals", {"op": "war", "gang": "g3", "sure": true}, {&"_rival": "g3"}],
		["rival", "Break the pact", "gang_deals", {"op": "break", "gang": "g1", "sure": true}, {&"_rival": "g1"}],
		["hqs", "Give it up", "gang_hq", {"op": "give_up", "sure": true}, {}],
		["front_one", "Cancel card", "front_cards", {"op": "cancel", "no": 1}, {}]]
	for case: Array in cases:
		var mode := String(case[0])
		for answer: String in ["No", "Back", "Yes"]:
			kit.call(&"_fill_contacts", view)
			((view.get(&"_gang") as Dictionary)["gang"] as Dictionary)["public"] = false
			view.set(&"_member", "m1")
			fronts.set(&"_state", _made_up(3))
			fronts.set(&"_no", 1)
			deals.set(&"_state", deal_kit.call(&"_made_up", 6))
			for key: StringName in case[4]:
				deals.set(key, (case[4] as Dictionary)[key])
			hq.set(&"_state", hq_kit.call(&"_made_up", "ours", true))
			stand.sent.clear()
			var title := String(case[1]) if String(case[1]) != "" else "Make %s" % String(view.call(&"_level_name", 0))
			var btn := _button(kit, view, mode, title)
			if btn == null:
				bad.append("'%s' has no button '%s'" % [mode, title])
				break
			btn.pressed.emit()
			await _frames(4)
			kit.call(&"_look", view, "sure", bad, walked)
			var entry: Dictionary = kit.call(&"_entry", view)
			var list := entry["list"] as Node
			var big := list.find_child("Question", true, false) as Label
			if big == null or big.text != "ARE YOU SURE?" or big.get_theme_font_size(&"font_size") < 24:
				bad.append("'%s' has no big question" % title)
			if not stand.sent.is_empty():
				bad.append("'%s' already sent %s" % [title, stand.sent])
			if title == "Gang directory" and _titled(list, "Rather stay quiet? Print front cards instead.") == null:
				bad.append("the question doesn't offer front cards")
			if answer == "Back":
				phone.call(&"_back_step")
			else:
				(list.find_child(answer, true, false) as Button).pressed.emit()
			await _frames(4)
			var want: Array = [[case[2], case[3]]] if answer == "Yes" else []
			if stand.sent != want:
				bad.append("'%s', %s: sent %s, want %s" % [title, answer, stand.sent, want])
			if String(view.get(&"_mode")) != mode:
				bad.append("'%s', %s: shows '%s', want '%s'" % [title, answer, view.get(&"_mode"), mode])
	deal_kit.free()
	hq_kit.free()
	return "%d questions: NO and Back send nothing, YES exactly the request" % cases.size()


## The shop's page, drawn in the Economy app with the shop checks' own made-up shop (parts/selftest_businesses.gd).
func _check_shop() -> Dictionary:
	var fronts := _meta(&"hood_rp_front_cards")
	var view := _meta(&"hood_rp_businesses")
	var phone := _phone()
	var views: Variant = get_parent().get(&"views") if get_parent() != null else null
	var eco: Variant = (views as Dictionary).get("selftest_phone_economy") if views is Dictionary else null
	if view == null or phone == null or not eco is Object or (eco as Object).call(&"_bank") == null:
		return _skip("the phone, the Economy app or its checks aren't here")
	if not net.get(&"_shared") is Dictionary or not (net.get(&"_shared") as Dictionary).get("features") is Dictionary:
		return _skip("the switches can't be set in this client")
	var was_open := bool(phone.get(&"is_open"))
	if not was_open:
		UIManager.open(&"phone")
		await _wait(0.8)
	if not bool(phone.get(&"is_open")):
		return _skip("the phone does not open (no phone carried?)")
	var held := _hold(fronts, FRONTS_STATE)
	var features: Dictionary = (net.get(&"_shared") as Dictionary)["features"]
	_switch(true)
	var biz_kit: Node = (load((get_script() as Script).resource_path.get_base_dir().path_join("selftest_businesses.gd")) as GDScript).new()
	await (eco as Object).call(&"_open_app")
	var bad: Array[String] = []
	var walked: Array = []
	var stand := _stand_in([fronts])
	view.call(&"preview", biz_kit.call(&"_state"), biz_kit.call(&"_deals"))
	((eco as Object).call(&"_bank") as Object).call(&"_open_business")
	await _walk_shop(eco, fronts, view, stand, bad, walked)
	view.call(&"preview", {}, {})
	_put_back(stand, [fronts])
	biz_kit.free()
	(net.get(&"_shared") as Dictionary)["features"] = features
	_give_back(fronts, held)
	((eco as Object).call(&"_bank") as Object).call(&"_go", "home")
	phone.call(&"show_page", &"menu")
	if not was_open:
		UIManager.close(&"phone")
	return _done(bad, "%d screens whole, printing and cancelling ask and send right" % walked.size())


func _walk_shop(eco: Object, fronts: Object, view: Object, stand: _StandIn, bad: Array[String], walked: Array) -> void:
	const SHOP := "selftest_shop"
	# [the screen, how many cards are out, being printed, what Back goes to]
	for step: Array in [["shop", 3, false, "front"], ["cards", 3, false, "shop"], ["card_print", 3, false, "cards"], ["card_print", 3, true, "cards"],
			["card_list", 0, false, "cards"], ["card_list", 3, false, "cards"], ["card_one", 3, false, "card_list"], ["card_list", 20, false, "cards"],
			["card_who", 20, false, "card_list"], ["card_one", 20, false, "card_who"], ["card_sure", 3, false, "card_one"]]:
		_set_shop(fronts, view, int(step[1]), true, bool(step[2]))
		view.call(&"go", step[0])
		await eco.call(&"_look", "business", "", bad, walked)
		if String(view.get(&"_screen")) != step[0]:
			bad.append("%s shows %s" % [step[0], view.get(&"_screen")])
		view.call(&"back")
		if String(view.get(&"_screen")) != step[3]:
			bad.append("Back from %s goes to %s" % [step[0], view.get(&"_screen")])
	var mine := {"op": "print", "shop": SHOP}
	for press: Array in [["card_print", "Print my card", [["front_cards", mine]], "card_print"],
			["card_print", "Maximiliana Featherstonehaugh", [["front_cards", {"op": "print", "shop": SHOP, "who": 1}]], "card_print"],
			["card_one", "Cancel card", [], "card_sure"], ["card_sure", "NO", [], "card_one"],
			["card_sure", "YES", [["front_cards", {"op": "cancel", "shop": SHOP, "no": 3}]], "card_one"]]:
		_set_shop(fronts, view, 3, true, false)
		view.call(&"go", press[0])
		await _frames(4)
		stand.sent.clear()
		var btn := _pressable(((eco.call(&"_bank") as Object).call(&"shown_list")) as Node, press[1])
		if btn == null:
			bad.append("%s has no button '%s'" % [press[0], press[1]])
			continue
		btn.pressed.emit()
		await _frames(4)
		if stand.sent != press[2] or String(view.get(&"_screen")) != press[3]:
			bad.append("'%s' sent %s and shows %s" % [press[1], stand.sent, view.get(&"_screen")])
	_set_shop(fronts, view, 3, false, false)   # staff who may hire: their own card, no list
	view.call(&"go", "cards")
	await eco.call(&"_look", "business", "", bad, walked)
	if _pressable(((eco.call(&"_bank") as Object).call(&"shown_list")) as Node, "Cards out") != null:
		bad.append("staff can open the list of cards")
	for off: bool in [false, true]:
		_set_shop(fronts, view, 3, true, false)
		if off:
			_switch(false)
		else:
			fronts.set(&"_state", {"ok": true, "cards": [], "gang": {}, "shops": []})
		view.call(&"go", "cards")
		await _frames(4)
		var list := (eco.call(&"_bank") as Object).call(&"shown_list") as Node
		if String(view.get(&"_screen")) != "shop" or (list != null and list.find_child("Cards", true, false) != null):
			bad.append("%s, the shop's page still has cards" % ("switched off" if off else "without the right"))
	_switch(true)


func _set_shop(fronts: Object, view: Object, count: int, owner: bool, printing: bool) -> void:
	view.set(&"_shop", "selftest_shop")
	var part := {"shop": "selftest_shop", "can_pick": owner, "price": 25, "live": count, "cap": 20, "today": mini(count, 10), "day_cap": 10,
		"job": {}}
	if owner:
		part["cards"] = (_made_up(count)["gang"] as Dictionary)["cards"]
	fronts.set(&"_state", {"ok": true, "reason": "", "cards": [], "gang": {}, "shops": [part]})
	fronts.set(&"_print_shop", "selftest_shop" if printing else "")
	fronts.set(&"_print_ends", Time.get_ticks_msec() + 60000 if printing else 0)
	fronts.set(&"_shop_no", 3)
	fronts.set(&"_shop_who", NICK20)


## A row (its title) or a full width button (its own text, or that of its label) that can be pressed.
func _pressable(list: Node, text: String) -> Button:
	if list == null:
		return null
	for btn: Node in list.find_children("*", "Button", true, false):
		if btn.is_queued_for_deletion() or (btn as Button).pressed.get_connections().is_empty():
			continue
		if (btn as Button).text == text:
			return btn as Button
		for l: Node in btn.find_children("*", "Label", true, false):
			if (l as Label).text == text:
				return btn as Button
	return null


# ------------------------------------------------------------------ made-up data

## `count` cards out (two names once there are many), and as many as three carried.
func _made_up(count: int) -> Dictionary:
	var out: Array = []
	var carried: Array = []
	for i in count:
		out.append({"no": count - i, "nick": NICK20 if count <= 6 or i % 2 == 1 else "Ace", "ago": i * 40000})
		if i < 3:
			carried.append({"card": "c%d" % i, "front": NAME24, "nick": NICK20, "number": NUMBER, "no": i + 1})
	return {"ok": true, "reason": "", "cards": carried, "gang": {"front": NAME24 if count > 0 else "", "can_name": true,
		"can_print": true, "can_pick": true, "wait": 0, "price": 25, "live": count, "cap": 20, "today": mini(count, 10), "day_cap": 10,
		"suggestions": ["Marlow Window Cleaning", "Weller and Sons Tiling", "Oakfield Garden Care", "Tilbury Furniture Care",
		"Green Leaf Landscaping", "Dalton Print and Copy"], "cards": out, "job": {}}}


## The switches, in this client only.
func _switch(on: bool) -> void:
	var shared: Dictionary = net.get(&"_shared")
	var features: Dictionary = (shared["features"] as Dictionary).duplicate()
	for key: String in SWITCHES:
		features[key] = on or key == "gangs"
	shared["features"] = features


func _with_switches(body: Callable) -> Dictionary:
	if not net.get(&"_shared") is Dictionary or not (net.get(&"_shared") as Dictionary).get("features") is Dictionary:
		return _skip("the switches can't be set in this client")
	var features: Dictionary = (net.get(&"_shared") as Dictionary)["features"]
	_switch(true)
	var result: Dictionary = body.call()
	(net.get(&"_shared") as Dictionary)["features"] = features
	return result


func _stand_in(views: Array) -> _StandIn:
	var stand := _StandIn.new()
	stand.real = net
	for view: Object in views:
		view.set(&"net", stand)
	return stand


func _put_back(stand: _StandIn, views: Array) -> void:
	for view: Object in views:
		view.set(&"net", net)
	stand.free()


# ------------------------------------------------------------------ helpers

## Opens `mode` and finds the button with this title on it.
func _button(kit: Node, view: Object, mode: String, text: String) -> Button:
	view.call(&"_go", mode)
	var entry: Dictionary = kit.call(&"_entry", view)
	return _titled(entry["list"], text) if not entry.is_empty() else null


func _titled(list: Node, text: String) -> Button:
	for btn: Node in list.find_children("*", "Button", true, false):
		var title := btn.find_child("Title", true, false) as Label
		if title != null and title.text == text and not btn.is_queued_for_deletion():
			return btn as Button
	return null


func _on_screen(c: Control, bad: Array[String]) -> void:
	var rect := c.get_global_rect()
	if not c.is_visible_in_tree() or rect.size.x < 8.0 or rect.size.y < 5.0 \
			or not get_viewport().get_visible_rect().grow(1.0).encloses(rect):
		bad.append("%s is at %s" % [c.name, rect])


func _hold(view: Object, keys: Array) -> Dictionary:
	var held := {}
	for key: StringName in keys:
		var value: Variant = view.get(key)
		held[key] = value.duplicate(true) if value is Dictionary or value is Array else value
	return held


func _give_back(view: Object, held: Dictionary) -> void:
	for key: StringName in held:
		view.set(key, held[key])


func _ask(channel: String, data: Dictionary, answer_on: String) -> Dictionary:
	var got: Array = _answers[answer_on]
	var n := got.size()
	net.request(channel, data)
	var left := ANSWER_WAIT
	while got.size() <= n and left > 0.0:
		await _wait(0.1)
		left -= 0.1
	return got[-1] if got.size() > n else {}


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _phone() -> Object:
	return UIManager.find_window(&"phone") if UIManager != null else null


func _meta(key: StringName) -> Object:
	var v: Variant = Engine.get_meta(key) if Engine.has_meta(key) else null
	return v as Object if v is Object and is_instance_valid(v) else null


func _done(bad: Array[String], detail: String, data: Variant = {}) -> Dictionary:
	return _pass(detail, data) if bad.is_empty() else _fail("; ".join(PackedStringArray(bad.slice(0, 12))), data)


func _pass(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "pass", "detail": detail, "data": data}


func _fail(detail: String, data: Variant = {}) -> Dictionary:
	return {"status": "fail", "detail": detail, "data": data}


func _skip(detail: String) -> Dictionary:
	return {"status": "skip", "detail": detail, "data": {}}
